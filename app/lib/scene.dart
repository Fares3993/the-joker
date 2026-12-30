import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import 'backend.dart';
import 'cartoon.dart';
import 'script.dart';
import 'theme.dart';

/// The two people in a scene.
const voiceColors = [gold, Color(0xFFD3D9E2)];

/// The video of a scene on this phone, downloaded the first time.
Future<String> Function(Backend api, int level, String id, Map scene, void Function(double) progress) sceneFile = _sceneFile;

Future<String> _sceneFile(Backend api, int level, String id, Map scene, void Function(double) progress) async {
  final dir = await Directory('${(await getApplicationSupportDirectory()).path}/scenes').create();
  final file = File('${dir.path}/$id.mp4'), parts = scene['parts'] as int;
  if (await file.exists()) return file.path;
  final tmp = File('${file.path}.part'), out = tmp.openWrite();
  try {
    for (var i = 0; i < parts; i++) {
      out.add(await api.call('media', {'p_level': level, 'p_id': id, 'p_part': i}) as Uint8List);
      progress((i + 1) / parts);
    }
  } finally {
    await out.close();
  }
  if (await tmp.length() != scene['size']) throw const FileSystemException('incomplete');
  return (await tmp.rename(file.path)).path;
}

/// Plays a video and knows, frame by frame, where it is.
class ScenePlayer extends ChangeNotifier {
  ScenePlayer(String path, TickerProvider vsync, this._lines) : video = VideoPlayerController.file(File(path)) {
    _ticker = vsync.createTicker((t) {
      _clock += max(0, t.inMilliseconds - _ticked);
      _ticked = t.inMilliseconds;
      _tick();
    });
    ready = video.initialize().then((_) => notifyListeners());
  }

  final VideoPlayerController video;
  final List<Line> Function() _lines;
  late final Ticker _ticker;
  late final Future<void> ready;

  /// Milliseconds this has been running, at the last frame, at the last report, and when a hold began.
  int _clock = 0, _ticked = 0, _reported = 0;
  int? _held;

  /// Whose words the student says: 0, 1, or null to just watch.
  int? me;

  /// Whether the other person waits a little after the student's line.
  bool extraTime = false;

  bool playing = false;
  int _seen = -1, _clipEnd = -1, _done = -1;
  bool _busy = false, _closed = false;

  int get length => video.value.duration.inMilliseconds;
  bool get clip => _clipEnd >= 0;
  bool get holding => _held != null;
  int get _holding => _held == null ? 0 : _clock - _held!;

  /// The player only reports about ten times a second; between those, the clock goes on.
  int get position {
    final p = video.value.position.inMilliseconds;
    return video.value.isPlaying ? min(length, p + min(150, _clock - _reported)) : p;
  }

  int _line(int at) {
    final l = _lines();
    for (var i = l.length - 1; i >= 0; i--) {
      if (at >= l[i].start - 40) return i;
    }
    return -1;
  }

  int _room(Line l) => extraTime ? 600 + (l.end - l.start) : 0;

  /// The line now, and where in it. While the other person waits, all of it is said.
  (int, int) get now {
    final at = position, i = _line(at);
    if (i < 0) return (-1, at);
    return (i, holding ? _lines()[i].end + 200 : at);
  }

  bool get myTurn {
    if (me == null || clip || !playing) return false;
    final i = _line(position), l = _lines();
    return i >= 0 && l[i].who == me && (holding || position <= l[i].end + 60);
  }

  void _tick() {
    if (_closed || _busy) return;
    final p = video.value.position.inMilliseconds;
    if (p != _seen) {
      _seen = p;
      _reported = _clock;
    }
    final at = position, i = _line(at), lines = _lines();
    if (clip) {
      if (at >= _clipEnd) pause();
    } else if (me != null) {
      final l = i < 0 ? null : lines[i], mine = l != null && l.who == me && i > _done;
      if (holding) {
        if (_holding >= _room(lines[i])) {
          _done = i;
          _held = null;
          // Playing from the very end would start the video again.
          if (at < length - 60) {
            _run(video.play);
          } else {
            pause();
            return;
          }
        }
      } else if (mine && at >= l.end) {
        if (extraTime) {
          _held = _clock;
          _run(video.pause);
        } else {
          _done = i;
        }
      }
      final next = i + 1 < lines.length ? lines[i + 1] : null;
      final quiet = holding || (mine && at < l.end + 40) || (next != null && next.who == me && next.start - at < 130 && (l == null || at >= l.end - 20));
      _volume(quiet ? 0 : 1);
    }
    if (!clip && !holding && playing && length > 0 && (at >= length - 30 || video.value.isCompleted) && !video.value.isPlaying) {
      playing = false;
      _stop();
    }
    notifyListeners();
  }

  void _stop() {
    _ticker.stop();
    _ticked = 0;
  }

  void _volume(double v) {
    if (video.value.volume != v) unawaited(video.setVolume(v));
  }

  Future<void> _run(Future<void> Function() f) async {
    _busy = true;
    try {
      await f();
    } finally {
      _busy = false;
    }
  }

  Future<void> _start(int from, {bool jump = true}) async {
    _held = null;
    await _run(() async {
      if (jump) await video.seekTo(Duration(milliseconds: max(0, from)));
      final l = _lines(), i = _line(from);
      _done = i >= 0 && from >= l[i].end - 60 ? i : i - 1;
      if (clip || me == null) await video.setVolume(1);
      await video.play();
    });
    if (_closed) return;
    playing = true;
    if (!_ticker.isActive) unawaited(_ticker.start());
    notifyListeners();
  }

  Future<void> play() {
    final wasClip = clip;
    _clipEnd = -1;
    final at = position, end = at >= length - 100;
    if (end) return _start(0);
    // After hearing one word, go on from the start of its line.
    if (wasClip) return _start(_line(at) < 0 ? 0 : _lines()[_line(at)].start - 40);
    return _start(at, jump: false);
  }

  Future<void> restart() {
    _clipEnd = -1;
    return _start(0);
  }

  /// Only from [from] to [to], always with sound.
  Future<void> say(int from, int to) {
    _clipEnd = min(length, to + 60);
    return _start(from - 30);
  }

  void pause() {
    playing = false;
    _held = null;
    _stop();
    unawaited(video.pause());
    notifyListeners();
  }

  Future<void> choose(int? who) {
    me = who;
    return restart();
  }

  void setExtraTime(bool on) {
    extraTime = on;
    notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    _ticker.dispose();
    video.dispose();
    super.dispose();
  }
}

/// The two cartoon people of a scene, or null when its own video is shown.
List<int>? cartoonOf(Map scene) => (scene['cartoon'] as List?)?.cast<int>();

/// What is seen of a scene: its video, or cartoon people saying the same words.
class SceneStage extends StatelessWidget {
  const SceneStage(this.player, this.cartoon, this.lines, {super.key, this.height = 250});
  final ScenePlayer player;
  final List<int>? cartoon;
  final List<Line> Function() lines;
  final double height;
  @override
  Widget build(BuildContext context) => cartoon == null
      ? SceneVideo(player, height: height)
      : ConstrainedBox(
          constraints: BoxConstraints(maxHeight: height),
          child: Center(heightFactor: 1, child: Cartoon(people: cartoon!, lines: lines, now: () => player.playing && !player.holding ? player.position : null)),
        );
}

class SceneVideo extends StatelessWidget {
  const SceneVideo(this.player, {super.key, this.height = 250});
  final ScenePlayer player;
  final double height;
  @override
  Widget build(BuildContext context) => Container(
    color: Colors.black, width: double.infinity, alignment: Alignment.center,
    constraints: BoxConstraints(maxHeight: height),
    child: ListenableBuilder(
      listenable: player.video,
      builder: (_, _) => player.video.value.isInitialized
          ? AspectRatio(aspectRatio: player.video.value.aspectRatio, child: VideoPlayer(player.video))
          : const SizedBox(height: 200, child: Center(child: CircularProgressIndicator())),
    ),
  );
}

/// A scene for students: watch it, hear any word again, or play one of the two people.
class SceneScreen extends StatefulWidget {
  const SceneScreen(this.api, this.level, this.id, this.scene, {super.key});
  final Backend api;
  final int level;
  final String id;
  final Map scene;
  @override
  State<SceneScreen> createState() => _SceneScreenState();
}

class _SceneScreenState extends State<SceneScreen> with TickerProviderStateMixin {
  late final lines = [for (final l in widget.scene['lines'] as List) Line.fromMap(l as Map)];
  late final _keys = [for (final _ in lines) GlobalKey()];
  late final List<String> names = [for (final n in widget.scene['names'] as List) '$n'];
  ScenePlayer? _player;
  String? _error;
  double _part = 0;
  int _shown = -1;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    setState(() => _error = null);
    try {
      final path = await sceneFile(widget.api, widget.level, widget.id, widget.scene, (p) { if (mounted) setState(() => _part = p); });
      if (!mounted) return;
      final p = ScenePlayer(path, this, () => lines);
      setState(() => _player = p);
      p.addListener(_follow);
      await p.ready;
    } catch (e) {
      if (mounted) setState(() => _error = isOffline(e) ? errorText(e) : 'This video cannot play on this phone. Tell your teacher.');
    }
  }

  void _follow() {
    final p = _player!, i = p.now.$1;
    if (i == _shown || !p.playing || p.clip || i < 0) return;
    _shown = i;
    final at = _keys[i].currentContext;
    if (at != null) Scrollable.ensureVisible(at, alignment: .35, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
  }

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
  }

  bool get _two => lines.any((l) => l.who == 0) && lines.any((l) => l.who == 1);

  @override
  Widget build(BuildContext context) {
    final p = _player;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: stage, surfaceTintColor: Colors.transparent, foregroundColor: cream,
        title: FittedBox(child: Text('${widget.scene['title']}', style: title(22))),
      ),
      body: _error != null
          ? Center(child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(mainAxisSize: MainAxisSize.min, children: [Text(_error!, textAlign: TextAlign.center), TextButton(onPressed: _open, child: const Text('Try again'))]),
            ))
          : p == null
          ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
              CircularProgressIndicator(value: _part == 0 ? null : _part), const SizedBox(height: 18), const Text('Getting the video. Next time it opens without internet.'),
            ]))
          : ListenableBuilder(listenable: p, builder: (_, _) => Column(children: [
              SceneStage(p, cartoonOf(widget.scene), () => lines, height: MediaQuery.sizeOf(context).height * .34),
              Expanded(child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
                child: Column(children: [
                  if (lines.isNotEmpty) const Padding(
                    padding: EdgeInsets.only(bottom: 14),
                    child: Text('Tap a word to hear it again.', style: TextStyle(fontSize: 14, color: soft)),
                  ),
                  for (final (i, l) in lines.indexed) _line(p, i, l),
                ]),
              )),
              _controls(p),
            ])),
    );
  }

  Widget _line(ScenePlayer p, int i, Line l) {
    final (current, at) = p.now;
    final live = i == current && (p.playing || p.clip) && at < l.end + 400, right = l.who == 1, mine = p.me == l.who;
    final color = voiceColors[l.who];
    return Padding(
      key: _keys[i],
      padding: EdgeInsets.only(bottom: 12, left: right ? 30 : 0, right: right ? 0 : 30),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: double.infinity, padding: const EdgeInsets.fromLTRB(14, 6, 6, 12),
        decoration: BoxDecoration(
          color: mine ? const Color(0xFF4A1828) : card,
          borderRadius: BorderRadius.only(topLeft: const Radius.circular(18), topRight: const Radius.circular(18), bottomLeft: Radius.circular(right ? 18 : 4), bottomRight: Radius.circular(right ? 4 : 18)),
          border: Border.all(color: live ? color : cardLine, width: live ? 1.5 : 1),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(
              mine ? (live && p.myTurn ? '${names[l.who]}: your turn' : '${names[l.who]} (you)') : names[l.who],
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: color),
            )),
            IconButton(
              tooltip: 'Hear this line', visualDensity: VisualDensity.compact, icon: Icon(Icons.volume_up_outlined, size: 21, color: color),
              onPressed: () => p.say(l.start, l.end),
            ),
          ]),
          Wrap(spacing: 1, runSpacing: 2, children: [
            for (final (k, w) in l.words.indexed)
              Semantics(
                button: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => p.say(w.start, w.end),
                  child: () {
                    final on = live && at >= w.start - 40 && (k + 1 == l.words.length ? at < w.end + 150 : at < l.words[k + 1].start - 40);
                    final said = live && !on && at >= w.start;
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                      decoration: BoxDecoration(color: on ? color : said ? color.withValues(alpha: .2) : null, borderRadius: BorderRadius.circular(7)),
                      child: Text(w.text, style: TextStyle(fontSize: 20, height: 1.25, fontWeight: FontWeight.w500, color: on ? ink : cream)),
                    );
                  }(),
                ),
              ),
          ]),
        ]),
      ),
    );
  }

  Widget _controls(ScenePlayer p) {
    final ready = p.video.value.isInitialized;
    return Container(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + MediaQuery.paddingOf(context).bottom),
      decoration: const BoxDecoration(color: Color(0xFF24111A), border: Border(top: BorderSide(color: cardLine))),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (_two) ...[
          Row(children: [
            for (final (who, name) in [(null, 'Watch'), (0, 'Be ${names[0]}'), (1, 'Be ${names[1]}')]) ...[
              if (who != null) const SizedBox(width: 8),
              Expanded(child: Material(
                color: p.me == who ? gold : card,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: p.me == who ? gold : cardLine)),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: ready ? () => p.choose(who) : null,
                  child: Container(
                    height: 46, alignment: Alignment.center, padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: FittedBox(child: Text(name, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: p.me == who ? ink : cream))),
                  ),
                ),
              )),
            ],
          ]),
          const SizedBox(height: 10),
        ],
        Row(children: [
          IconButton(tooltip: 'From the start', icon: const Icon(Icons.replay, color: cream), onPressed: ready ? p.restart : null),
          const SizedBox(width: 4),
          IconButton.filled(
            tooltip: p.playing ? 'Pause' : 'Play', iconSize: 32, style: IconButton.styleFrom(backgroundColor: gold, foregroundColor: ink, disabledBackgroundColor: cardLine),
            icon: Icon(p.playing ? Icons.pause_rounded : Icons.play_arrow_rounded), onPressed: !ready ? null : p.playing ? p.pause : p.play,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: p.me == null
                ? LinearProgressIndicator(value: p.length == 0 ? 0 : p.position / p.length, minHeight: 5, borderRadius: BorderRadius.circular(3), color: gold, backgroundColor: cardLine)
                : Row(children: [
                    const Expanded(child: Text('Extra time for my lines', style: TextStyle(fontSize: 15))),
                    Switch(value: p.extraTime, onChanged: p.setExtraTime),
                  ]),
          ),
        ]),
      ]),
    );
  }
}

/// What an admin checks before students see a scene.
typedef Draft = ({String title, List<String> names, List<Line> lines, List<int>? cartoon});

class SceneEditor extends StatefulWidget {
  const SceneEditor(this.path, this.draft, {super.key, required this.save});
  final String path;
  final Draft draft;

  /// Throws if it could not be saved.
  final Future<void> Function(Draft draft, void Function(double) progress) save;
  @override
  State<SceneEditor> createState() => _SceneEditorState();
}

class _SceneEditorState extends State<SceneEditor> with TickerProviderStateMixin {
  late final _title = TextEditingController(text: widget.draft.title);
  late final _names = [for (final n in widget.draft.names) TextEditingController(text: n)];
  late final List<(Line, TextEditingController)> _rows = [for (final l in widget.draft.lines) (l, TextEditingController(text: l.text))];
  final _old = <TextEditingController>[];
  late bool _drawn = widget.draft.cartoon != null;
  late final List<int> _people = [...widget.draft.cartoon ?? const [0, 1]];
  late final _player = ScenePlayer(widget.path, this, () => const []);
  late final _tabs = TabController(length: 2, vsync: this)..addListener(() => setState(() {}));
  double? _part;
  String? _error;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _player.ready.catchError((Object _) {});
  }

  @override
  void dispose() {
    _player.dispose();
    _tabs.dispose();
    for (final c in [_title, ..._names, for (final r in _rows) r.$2, ..._old]) {
      c.dispose();
    }
    super.dispose();
  }

  String _name(int who) => _names[who].text.trim().isEmpty ? 'Person ${who + 1}' : _names[who].text.trim();

  /// Enter inside a line cuts it in two there.
  void _typed(int i, String text) {
    _changed = true;
    final cut = text.indexOf('\n');
    if (cut < 0) return;
    final before = text.substring(0, cut).trim(), after = text.substring(cut + 1).replaceAll('\n', ' ').trim();
    final (line, field) = _rows[i];
    final words = before.isEmpty ? 0 : before.split(RegExp(r'\s+')).length, whole = retext(line, '$before $after');
    if (before.isEmpty || after.isEmpty || whole == null) {
      field.text = '$before $after'.trim();
      return;
    }
    final (a, b) = split(whole, words);
    setState(() {
      _old.add(field);
      _rows.replaceRange(i, i + 1, [(a, TextEditingController(text: a.text)), (b, TextEditingController(text: b.text))]);
    });
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (_player.playing) _player.pause();
    final lines = [for (final (l, c) in _rows) ?retext(l, c.text)];
    setState(() { _part = 0; _error = null; });
    try {
      await widget.save(
        (title: _title.text.trim().isEmpty ? 'Video' : _title.text.trim(), names: [_name(0), _name(1)], lines: lines, cartoon: _drawn ? _people : null),
        (p) { if (mounted) setState(() => _part = p); },
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() { _part = null; _error = errorText(e); });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (done, _) async {
      if (done || _part != null) return;
      final leave = !_changed && widget.draft.title.isNotEmpty || await confirm(context, 'Leave without saving?', 'What you did on this page is lost.', 'Leave');
      if (leave && context.mounted) Navigator.pop(context);
    },
    child: _page(context),
  );

  Widget _page(BuildContext context) {
    final screen = MediaQuery.sizeOf(context), typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      appBar: AppBar(backgroundColor: stage, surfaceTintColor: Colors.transparent, scrolledUnderElevation: 0, foregroundColor: cream, title: Text('Edit conversation', style: title(22))),
      body: Column(children: [
        // The keyboard needs the room.
        if (!typing) SceneStage(_player, _drawn ? [..._people] : null, () => [for (final r in _rows) r.$1], height: min(screen.width * .625, screen.height * .295)),
        TabBar(
          controller: _tabs, indicatorColor: gold, indicatorSize: TabBarIndicatorSize.tab, labelColor: gold, unselectedLabelColor: soft, dividerColor: cardLine,
          labelStyle: const TextStyle(fontFamily: 'Plex', fontSize: 16, fontWeight: FontWeight.w700),
          onTap: (_) => FocusScope.of(context).unfocus(),
          tabs: const [Tab(text: 'People'), Tab(text: 'Words')],
        ),
        Expanded(child: IndexedStack(index: _tabs.index, sizing: StackFit.expand, children: [_peopleTab(), _wordsTab()])),
        DecoratedBox(
          decoration: const BoxDecoration(color: card, border: Border(top: BorderSide(color: cardLine))),
          child: SafeArea(
            top: false, minimum: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: warn, fontWeight: FontWeight.w600))),
              if (_part != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: LinearProgressIndicator(value: _part, color: gold, backgroundColor: cardLine)),
              SizedBox(width: double.infinity, child: FilledButton(onPressed: _part != null ? null : _save, child: Text(_part != null ? 'Saving, keep the app open' : 'Save for students'))),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _peopleTab() => ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 14), children: [
    TextField(controller: _title, maxLength: 80, onChanged: (_) => _changed = true, decoration: const InputDecoration(labelText: 'Title', hintText: 'Jane and Chris', counterText: '')),
    const SizedBox(height: 12),
    Row(children: [
      for (final who in [0, 1]) ...[
        if (who == 1) const SizedBox(width: 12),
        Expanded(
          child: TextField(
            controller: _names[who], maxLength: 20, onChanged: (_) => setState(() => _changed = true),
            decoration: InputDecoration(labelText: who == 0 ? 'First person' : 'Second person', labelStyle: TextStyle(color: voiceColors[who]), hintText: 'Person ${who + 1}', counterText: ''),
          ),
        ),
      ],
    ]),
    const SizedBox(height: 14),
    SegmentedButton<bool>(
      showSelectedIcon: false,
      segments: const [
        ButtonSegment(value: false, label: Text('Real video')),
        ButtonSegment(value: true, label: Text('Cartoon')),
      ],
      selected: {_drawn},
      onSelectionChanged: (v) => setState(() { _changed = true; _drawn = v.first; }),
    ),
    if (_drawn) for (final who in [0, 1]) ...[
      const SizedBox(height: 10),
      Text('${_name(who)} looks like', style: TextStyle(fontSize: 15, color: voiceColors[who])),
      const SizedBox(height: 4),
      Row(children: [
        for (var i = 0; i < looks.length; i++)
          Expanded(
            child: Semantics(
              button: true, selected: _people[who] == i, label: '${_name(who)}, look ${i + 1}',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() { _changed = true; _people[who] = i; }),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(width: 3, color: _people[who] == i ? gold : Colors.transparent)),
                    child: LookPicture(i, size: 44, flip: who == 1),
                  ),
                ),
              ),
            ),
          ),
      ]),
    ],
  ]);

  Widget _wordsTab() => ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 14), children: [
    Text(
      _rows.isEmpty ? 'No English speech was found. Students can still watch the video.'
          : 'Correct what is wrong. Tap the name to change who says the line. Press Enter inside a line to cut it in two. Empty a line to remove it.',
      style: const TextStyle(fontSize: 15, height: 1.45, color: soft),
    ),
    const SizedBox(height: 14),
    for (final (i, (l, c)) in _rows.indexed)
      Container(
        key: ObjectKey(c),
        margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
        decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(16), border: Border.all(color: voiceColors[l.who].withValues(alpha: .55))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Flexible(child: TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: voiceColors[l.who]),
              onPressed: () => setState(() { _changed = true; _rows[i] = (l.by(1 - l.who), c); }),
              icon: const Icon(Icons.swap_horiz), label: Text(_name(l.who), overflow: TextOverflow.ellipsis),
            )),
            const SizedBox(width: 8),
            IconButton(tooltip: 'Hear this line', icon: Icon(Icons.volume_up_outlined, color: voiceColors[l.who]), onPressed: () => _player.say(l.start, l.end)),
          ]),
          TextField(controller: c, maxLines: null, textInputAction: TextInputAction.newline, keyboardType: TextInputType.multiline, onChanged: (t) => _typed(i, t)),
        ]),
      ),
  ]);
}
