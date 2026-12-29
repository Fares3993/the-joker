import 'package:material_ui/material_ui.dart';
import 'package:youtube_player/youtube_player.dart';

import 'backend.dart';
import 'course.dart';
import 'theme.dart';

/// The video ID in any kind of YouTube link, or null.
String? youtubeId(String link) => RegExp(
  r'^(?:https?://)?(?:(?:www|m|music)\.)?(?:youtu\.be/|youtube(?:-nocookie)?\.com/(?:watch\?(?:[^#\s]*&)?v=|(?:shorts|embed|live|v)/))([\w-]{11})(?![\w-])',
  caseSensitive: false,
).firstMatch(link.trim())?.group(1);

/// The performance part of one lecture: its videos. Admins ([edit]) add and remove them here.
class PerformanceScreen extends StatefulWidget {
  const PerformanceScreen(this.api, this.level, this.lecture, {super.key, this.edit = false});
  final Backend api;
  final Level level;
  final int lecture;
  final bool edit;
  @override
  State<PerformanceScreen> createState() => _PerformanceScreenState();
}

class _PerformanceScreenState extends State<PerformanceScreen> {
  /// By ID, which is the time it was added.
  List<(String, Map)>? _videos;
  String? _error;
  bool _busy = false;

  Map<String, dynamic> get _where => {'p_level': widget.level.id, 'p_lecture': widget.lecture};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final all = (await widget.api.call('lecture', _where))['videos'] as Map? ?? {};
      final list = [for (final e in all.entries) ('${e.key}', e.value as Map)]..sort((a, b) => a.$1.compareTo(b.$1));
      if (mounted) setState(() { _videos = list; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  Future<void> _change(String fn, Map<String, dynamic> p) async {
    setState(() => _busy = true);
    try {
      await widget.api.call(fn, {..._where, ...p});
      await _load();
    } catch (e) {
      if (mounted) toast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _form([String? id, Map? old]) async {
    final made = await showModalBottomSheet<(String, String)>(
      context: context, isScrollControlled: true, backgroundColor: card, useSafeArea: true, builder: (_) => _VideoForm(old),
    );
    if (made == null) return;
    await _change('admin_save_video', {'p_id': id ?? '${DateTime.now().millisecondsSinceEpoch}', 'p_title': made.$1, 'p_youtube': made.$2});
  }

  Future<void> _remove(String id, Map v) async {
    if (await confirm(context, 'Remove ${v['title']}?', 'Students no longer see it here. The video itself stays on YouTube.', 'Remove')) await _change('admin_delete_video', {'p_id': id});
  }

  @override
  Widget build(BuildContext context) {
    final all = _videos;
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 24), children: [
          StageTop('Performance', above: 'Level ${widget.level.number}: ${widget.level.name}, lecture ${widget.lecture}', back: true),
          const SizedBox(height: 14),
          if (_error != null) Padding(
            padding: const EdgeInsets.all(20),
            child: Column(children: [Text(_error!, textAlign: TextAlign.center), TextButton(onPressed: _load, child: const Text('Try again'))]),
          ) else if (all == null) const Center(child: CircularProgressIndicator())
          else if (all.isEmpty) Padding(
            padding: const EdgeInsets.fromLTRB(36, 40, 36, 24),
            child: Text(widget.edit ? 'No videos yet. Add the first one.' : 'No videos here yet.', textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, height: 1.55, color: soft)),
          ) else for (final (id, v) in all) Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), child: _card(id, v)),
        ]),
      ),
      bottomNavigationBar: !widget.edit || all == null ? null : SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 10, 20, 16),
        child: FilledButton.icon(onPressed: _busy ? null : _form, icon: const Icon(Icons.add, color: ink), label: const Text('Add video')),
      ),
    );
  }

  Widget _card(String id, Map v) => Material(
    color: card, clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: Color(0xFF9C7440))),
    child: InkWell(
      onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => VideoScreen(v['title'], v['youtube']))),
      child: Column(children: [
        AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(fit: StackFit.expand, children: [
            const ColoredBox(color: Color(0xFF3D1220)),
            Image.network('https://i.ytimg.com/vi/${v['youtube']}/hqdefault.jpg', fit: BoxFit.cover, excludeFromSemantics: true, errorBuilder: (_, _, _) => const SizedBox()),
            const Center(child: CircleAvatar(radius: 30, backgroundColor: gold, child: Icon(Icons.play_arrow_rounded, color: ink, size: 40))),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 8, 8),
          child: Row(children: [
            Expanded(child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text('${v['title']}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)))),
            if (widget.edit) ...[
              IconButton(tooltip: 'Edit ${v['title']}', icon: const Icon(Icons.edit_outlined, color: gold), onPressed: _busy ? null : () => _form(id, v)),
              IconButton(tooltip: 'Remove ${v['title']}', icon: const Icon(Icons.delete_outline, color: warn), onPressed: _busy ? null : () => _remove(id, v)),
            ],
          ]),
        ),
      ]),
    ),
  );
}

class _VideoForm extends StatefulWidget {
  const _VideoForm(this.old);
  final Map? old;
  @override
  State<_VideoForm> createState() => _VideoFormState();
}

class _VideoFormState extends State<_VideoForm> {
  late final _title = TextEditingController(text: widget.old?['title']),
      _link = TextEditingController(text: widget.old == null ? '' : 'https://youtu.be/${widget.old!['youtube']}');
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _link.dispose();
    super.dispose();
  }

  void _save() {
    final id = youtubeId(_link.text), name = _title.text.trim();
    if (id == null) return setState(() => _error = 'That is not a YouTube video link. In YouTube, use Share, then Copy link.');
    Navigator.pop(context, (name.isEmpty ? 'Video' : name, id));
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(22, 24, 22, 20 + MediaQuery.viewInsetsOf(context).bottom + MediaQuery.paddingOf(context).bottom),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(widget.old == null ? 'Add video' : 'Edit video', style: title(26)),
      const SizedBox(height: 18),
      const Text('YouTube link'),
      const SizedBox(height: 8),
      TextField(controller: _link, keyboardType: TextInputType.url, autocorrect: false, decoration: const InputDecoration(hintText: 'https://youtu.be/...')),
      const SizedBox(height: 8),
      const Text('Upload the video to YouTube as Unlisted first, not Private.', style: TextStyle(fontSize: 14, color: soft)),
      const SizedBox(height: 16),
      const Text('Title'),
      const SizedBox(height: 8),
      TextField(controller: _title, maxLength: 80, decoration: const InputDecoration(hintText: 'Video', counterText: '')),
      if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: const TextStyle(color: warn, fontWeight: FontWeight.w600))),
      const SizedBox(height: 20),
      FilledButton(onPressed: _save, child: Text(widget.old == null ? 'Add' : 'Save')),
    ]),
  );
}

class VideoScreen extends StatefulWidget {
  const VideoScreen(this.name, this.youtube, {super.key});
  final String name, youtube;
  @override
  State<VideoScreen> createState() => _VideoScreenState();
}

class _VideoScreenState extends State<VideoScreen> {
  late final _player = YoutubePlayerController.fromVideoId(
    videoId: widget.youtube,
    params: const YoutubePlayerParams(strictRelatedVideos: true),
  );

  @override
  void dispose() {
    _player.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: ListView(padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 24), children: [
      StageTop(widget.name, back: true),
      const SizedBox(height: 14),
      YoutubePlayer(controller: _player),
      YoutubeValueBuilder(
        controller: _player,
        builder: (_, v) => !v.hasError ? const SizedBox() : const Padding(
          padding: EdgeInsets.all(22),
          child: Text('This video cannot play. Check your internet. If it still does not play, tell your teacher.', textAlign: TextAlign.center, style: TextStyle(fontSize: 16, height: 1.5)),
        ),
      ),
    ]),
  );
}
