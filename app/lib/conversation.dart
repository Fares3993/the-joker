import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'backend.dart';
import 'cartoon.dart';
import 'course.dart';
import 'listen.dart';
import 'scene.dart';
import 'script.dart';
import 'theme.dart';

/// A video made ready on this phone, before it is saved for students.
typedef Prepared = ({String path, int size, Uint8List? picture, List<Line> lines});

/// Picks a video and gets it ready. Null: the person changed their mind.
Future<Prepared?> Function(BuildContext context) addVideo = _addVideo;

Future<Prepared?> _addVideo(BuildContext context) async {
  final picked = await ImagePicker().pickVideo(source: ImageSource.gallery);
  if (picked == null || !context.mounted) return null;
  if (!await canListen()) {
    if (!context.mounted) return null;
    if (!await confirm(context, 'One download first', 'To write the words, this phone needs a 160 MB download. It happens once, Wi-Fi is better.', 'Download')) return null;
  }
  if (!context.mounted) return null;
  return Navigator.push(context, MaterialPageRoute<Prepared>(builder: (_) => PrepareScreen(picked.path)));
}

/// 1 MB is the most one document holds.
const _partSize = 900 * 1024;
const _most = Duration(minutes: 5);

class PrepareScreen extends StatefulWidget {
  const PrepareScreen(this.path, {super.key});
  final String path;
  @override
  State<PrepareScreen> createState() => _PrepareScreenState();
}

class _PrepareScreenState extends State<PrepareScreen> {
  String _step = 'Looking at the video';
  double? _part;
  String? _error;

  @override
  void initState() {
    super.initState();
    _work();
  }

  void _show(String step, [double? part]) {
    if (mounted) setState(() { _step = step; _part = part; });
  }

  Future<void> _work() async {
    setState(() => _error = null);
    try {
      final tmp = await Directory('${(await getTemporaryDirectory()).path}/scene').create();
      final about = await Device.poster(widget.path);
      if (about.length > _most.inMilliseconds) throw const _Problem('Choose a video of up to 5 minutes.');
      if (!await canListen()) {
        _show('Downloading, only this once', 0);
        await prepareToListen((p) => _show('Downloading, only this once', p));
      }
      _show('Making a small copy');
      var path = '${tmp.path}/small.mp4';
      try {
        await Device.shrinkVideo(widget.path, path);
      } catch (_) {
        // This phone cannot convert it. Small ones are fine as they are.
        path = widget.path;
      }
      final size = await File(path).length();
      if (size > 25 * 1024 * 1024) throw const _Problem('This phone cannot make the video small enough. Try a shorter one.');
      _show('Writing the words');
      final pcm = File('${tmp.path}/sound.pcm'), rate = await Device.readSound(path, pcm.path);
      final lines = rate == null ? <Line>[] : await listenTo(pcm.path, rate);
      if (await pcm.exists()) await pcm.delete();
      if (mounted) Navigator.pop(context, (path: path, size: size, picture: about.picture, lines: lines));
    } on _Problem catch (e) {
      if (mounted) setState(() => _error = e.text);
    } catch (e) {
      final text = isOffline(e) ? errorText(e)
          : e is HttpException ? 'The download did not work (${e.message}). Try again in a few minutes.'
          : 'This video could not be read. Try another one.';
      if (mounted) setState(() => _error = text);
    }
  }

  @override
  Widget build(BuildContext context) => StageScreen(hat: 140, children: [
    Text(_error == null ? 'Getting the video ready' : 'It did not work', textAlign: TextAlign.center, style: title(28)),
    const SizedBox(height: 14),
    Text(_error ?? '$_step. Keep the app open.', textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, height: 1.5)),
    const SizedBox(height: 26),
    if (_error == null) LinearProgressIndicator(value: _part, minHeight: 6, color: gold, backgroundColor: cardLine)
    else FilledButton(onPressed: _work, child: const Text('Try again')),
    const SizedBox(height: 10),
    TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
  ]);
}

class _Problem implements Exception {
  const _Problem(this.text);
  final String text;
}

/// The conversation part of one lecture: its scenes. Admins ([edit]) add and remove them here.
class ConversationScreen extends StatefulWidget {
  const ConversationScreen(this.api, this.level, this.lecture, {super.key, this.edit = false});
  final Backend api;
  final Level level;
  final int lecture;
  final bool edit;
  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> {
  /// By ID, which is the time it was added.
  List<(String, Map)>? _scenes;
  String? _error;
  bool _busy = false;

  Backend get api => widget.api;
  Map<String, dynamic> get _where => {'p_level': widget.level.id, 'p_lecture': widget.lecture};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final all = (await api.call('lecture', _where))['scenes'] as Map? ?? {};
      final list = [for (final e in all.entries) ('${e.key}', e.value as Map)]..sort((a, b) => a.$1.compareTo(b.$1));
      if (mounted) setState(() { _scenes = list; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  Future<void> _do(Future<void> Function() f) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await f();
      await _load();
    } catch (e) {
      if (mounted) toast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static Map<String, dynamic> _words(Draft d) => {'title': d.title, 'names': d.names, 'cartoon': d.cartoon, 'lines': [for (final l in d.lines) l.toMap()]};

  Future<void> _add() => _do(() async {
    final made = await addVideo(context);
    if (made == null || !mounted) return;
    final id = '${DateTime.now().millisecondsSinceEpoch}', parts = (made.size / _partSize).ceil();
    await Navigator.push(context, MaterialPageRoute<bool>(builder: (_) => SceneEditor(
      made.path, (title: '', names: ['', ''], lines: made.lines, cartoon: null),
      save: (d, progress) async {
        final file = await File(made.path).open();
        try {
          for (var i = 0; i < parts; i++) {
            await file.setPosition(i * _partSize);
            await api.call('admin_add_media', {'p_level': widget.level.id, 'p_id': id, 'p_part': i, 'p_bytes': await file.read(_partSize)});
            progress((i + 1) / (parts + 1));
          }
        } finally {
          await file.close();
        }
        await api.call('admin_save_scene', {..._where, 'p_id': id, 'p_scene': {
          ..._words(d), 'parts': parts, 'size': made.size, if (made.picture != null) 'picture': base64Encode(made.picture!),
        }});
      },
    )));
  });

  Future<void> _edit(String id, Map s) => _do(() async {
    final path = await sceneFile(api, widget.level.id, id, s, (_) {});
    if (!mounted) return;
    await Navigator.push(context, MaterialPageRoute<bool>(builder: (_) => SceneEditor(
      path, (title: '${s['title']}', names: [for (final n in s['names'] as List) '$n'], lines: [for (final l in s['lines'] as List) Line.fromMap(l as Map)], cartoon: cartoonOf(s)),
      save: (d, _) async => api.call('admin_save_scene', {..._where, 'p_id': id, 'p_scene': {...Map<String, dynamic>.from(s), ..._words(d)}}),
    )));
  });

  Future<void> _remove(String id, Map s) async {
    if (!await confirm(context, 'Remove ${s['title']}?', 'It is deleted for everyone and stops taking space. This cannot be undone.', 'Remove')) return;
    await _do(() async => api.call('admin_delete_scene', {..._where, 'p_id': id, 'p_parts': s['parts']}));
  }

  @override
  Widget build(BuildContext context) {
    final all = _scenes;
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 24), children: [
          StageTop('Conversation', above: 'Level ${widget.level.number}: ${widget.level.name}, lecture ${widget.lecture}', back: true),
          const SizedBox(height: 14),
          if (_error != null) Padding(
            padding: const EdgeInsets.all(20),
            child: Column(children: [Text(_error!, textAlign: TextAlign.center), TextButton(onPressed: _load, child: const Text('Try again'))]),
          ) else if (all == null) const Center(child: CircularProgressIndicator())
          else if (all.isEmpty) Padding(
            padding: const EdgeInsets.fromLTRB(36, 40, 36, 24),
            child: Text(widget.edit ? 'No videos yet. Add one from this phone, and the app writes its words.' : 'No videos here yet.', textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, height: 1.55, color: soft)),
          ) else for (final (id, s) in all) Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), child: _card(id, s)),
        ]),
      ),
      bottomNavigationBar: !widget.edit || all == null ? null : SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 10, 20, 16),
        child: FilledButton.icon(onPressed: _busy ? null : _add, icon: const Icon(Icons.add, color: ink), label: const Text('Add video')),
      ),
    );
  }

  Widget _card(String id, Map s) => Material(
    color: card, clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: Color(0xFF9C7440))),
    child: InkWell(
      onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => SceneScreen(api, widget.level.id, id, s))),
      child: Column(children: [
        AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(fit: StackFit.expand, children: [
            const ColoredBox(color: Color(0xFF3D1220)),
            if (cartoonOf(s) case final people?) FittedBox(fit: BoxFit.cover, child: SizedBox(width: 480, height: 300, child: TickerMode(enabled: false, child: Cartoon(people: people, lines: () => const [], now: () => null))))
            else if (s['picture'] != null) Image.memory(base64Decode(s['picture']), fit: BoxFit.cover, gaplessPlayback: true, excludeFromSemantics: true, errorBuilder: (_, _, _) => const SizedBox()),
            const Center(child: CircleAvatar(radius: 30, backgroundColor: gold, child: Icon(Icons.play_arrow_rounded, color: ink, size: 40))),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 8, 8),
          child: Row(children: [
            Expanded(child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text('${s['title']}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)))),
            if (widget.edit) ...[
              IconButton(tooltip: 'Edit ${s['title']}', icon: const Icon(Icons.edit_outlined, color: gold), onPressed: _busy ? null : () => _edit(id, s)),
              IconButton(tooltip: 'Remove ${s['title']}', icon: const Icon(Icons.delete_outline, color: warn), onPressed: _busy ? null : () => _remove(id, s)),
            ],
          ]),
        ),
      ]),
    ),
  );
}
