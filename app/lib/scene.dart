import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import 'backend.dart';
import 'cartoon.dart';
import 'places.dart';
import 'script.dart';
import 'theme.dart';
import 'whole.dart';

/// The two people in a scene, and in a song both together.
const voiceColors = [gold, Color(0xFFD3D9E2), Color(0xFFF0A3B4)];

/// The video of a scene on this phone, downloaded the first time.
Future<String> Function(Backend api, int level, String id, Map scene, void Function(double) progress) sceneFile = _sceneFile;

Future<String> _sceneFile(Backend api, int level, String id, Map scene, void Function(double) progress) async {
  final dir = await Directory('${(await getApplicationSupportDirectory()).path}/scenes').create();
  return fetchMedia(api, level, id, File('${dir.path}/$id.mp4'), 0, scene['parts'], scene['size'], progress);
}

/// The music of a song without its singing: its pieces come after those of the video.
Future<String> Function(Backend api, int level, String id, Map scene) musicFile = _musicFile;

Future<String> _musicFile(Backend api, int level, String id, Map scene) async {
  final dir = await Directory('${(await getApplicationSupportDirectory()).path}/scenes').create();
  return fetchMedia(api, level, id, File('${dir.path}/$id.m4a'), scene['parts'], scene['music']['parts'], scene['music']['size'], (_) {});
}

/// Puts a file of a lecture together from its pieces, and keeps it on this phone.
Future<String> fetchMedia(Backend api, int level, String id, File file, int first, int parts, int size, void Function(double) progress) async {
  if (await file.exists()) return file.path;
  final tmp = File('${file.path}.part'), out = tmp.openWrite();
  try {
    for (var i = 0; i < parts; i++) {
      out.add(await api.call('media', {'p_level': level, 'p_id': id, 'p_part': first + i}) as Uint8List);
      progress((i + 1) / parts);
    }
  } finally {
    await out.close();
  }
  if (await tmp.length() != size) throw const FileSystemException('incomplete');
  return (await tmp.rename(file.path)).path;
}

/// Plays a video and knows, frame by frame, where it is.
class ScenePlayer extends ChangeNotifier {
  ScenePlayer(String path, TickerProvider vsync, this._lines, {String? music})
    : video = VideoPlayerController.file(File(path), videoPlayerOptions: VideoPlayerOptions(mixWithOthers: music != null)),
      music = music == null ? null : VideoPlayerController.file(File(music), videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true)) {
    _ticker = vsync.createTicker((t) {
      _clock += max(0, t.inMilliseconds - _ticked);
      _ticked = t.inMilliseconds;
      _tick();
    });
    ready = Future.wait([video.initialize(), ?this.music?.initialize().then((_) => this.music!.setVolume(0))]).then((_) => notifyListeners());
  }

  final VideoPlayerController video;

  /// The same song without singing. It runs along unheard, and is heard in the student's lines.
  final VideoPlayerController? music;
  final List<Line> Function() _lines;
  late final Ticker _ticker;
  late final Future<void> ready;

  /// Milliseconds this has been running, at the last frame, and at the last report.
  int _clock = 0, _ticked = 0, _reported = 0;

  /// Whose words the student says: 0, 1, in a song also 2 for all of it, or null to just watch.
  int? me;
  bool _mine(Line l) => me != null && (me == 2 || l.who == me || l.who == 2);

  bool playing = false;
  int _seen = -1, _clipEnd = -1, _done = -1;
  bool _busy = false, _closed = false, _goOn = false;

  int get length => video.value.duration.inMilliseconds;
  bool get clip => _clipEnd >= 0;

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

  /// The line now, and where in it.
  (int, int) get now {
    final at = position;
    return (_line(at), at);
  }

  bool get myTurn {
    if (me == null || clip || !playing) return false;
    final i = _line(position), l = _lines();
    return i >= 0 && _mine(l[i]) && position <= l[i].end + 60;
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
      if (at >= _clipEnd && !_goOn) {
        pause();
      } else if (at >= _clipEnd) {
        _clipEnd = -1; // and the rest is heard as always
      }
    } else if (me != null) {
      final l = i < 0 ? null : lines[i], mine = l != null && _mine(l) && i > _done;
      if (mine && at >= l.end) _done = i;
      final next = i + 1 < lines.length ? lines[i + 1] : null;
      final quiet = me == 2 || (mine && at < l.end + 40) || (next != null && _mine(next) && next.start - at < 130 && (l == null || at >= l.end - 20));
      _volume(quiet ? 0 : 1);
    }
    if (!clip && playing && length > 0 && (at >= length - 30 || video.value.isCompleted) && !video.value.isPlaying) {
      playing = false;
      unawaited(music?.pause());
      _stop();
    }
    notifyListeners();
  }

  void _stop() {
    _ticker.stop();
    _ticked = 0;
  }

  void _volume(double v) {
    if (video.value.volume == v) return;
    unawaited(video.setVolume(v));
    final m = music;
    if (m == null) return;
    unawaited(m.setVolume(1 - v));
    // They may have drifted apart; it is only put right while it starts to be heard.
    if (v == 0 && (m.value.position - video.value.position).inMilliseconds.abs() > 300) unawaited(m.seekTo(video.value.position));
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
    await _run(() async {
      if (jump) await Future.wait([for (final v in [video, ?music]) v.seekTo(Duration(milliseconds: max(0, from)))]);
      final l = _lines(), i = _line(from);
      _done = i >= 0 && from >= l[i].end - 60 ? i : i - 1;
      if (clip || me == null) _volume(1);
      await Future.wait([for (final v in [video, ?music]) v.play()]);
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

  /// From [from] to [to], always with sound. After that it goes on when it was already playing, or with [goOn].
  Future<void> say(int from, int to, {bool goOn = false}) {
    _goOn = goOn || playing && (!clip || _goOn);
    _clipEnd = min(length, to + 60);
    return _start(from - 30);
  }

  void pause() {
    playing = false;
    _stop();
    unawaited(video.pause());
    unawaited(music?.pause());
    notifyListeners();
  }

  Future<void> choose(int? who) {
    me = who;
    return restart();
  }

  @override
  void dispose() {
    _closed = true;
    _ticker.dispose();
    video.dispose();
    music?.dispose();
    super.dispose();
  }
}

/// The two cartoon people of a scene, or null when its own video is shown.
List<int>? cartoonOf(Map scene) => (scene['cartoon'] as List?)?.cast<int>();

/// What is seen of a scene: its video, or cartoon people saying the same words.
class SceneStage extends StatelessWidget {
  const SceneStage(this.player, this.cartoon, this.lines, {super.key, this.height = 250, this.song = false});
  final bool song;
  final ScenePlayer player;
  final List<int>? cartoon;
  final List<Line> Function() lines;
  final double height;
  @override
  Widget build(BuildContext context) => cartoon == null
      ? SceneVideo(player, height: height)
      : ConstrainedBox(
          constraints: BoxConstraints(maxHeight: height),
          child: Center(heightFactor: 1, child: Cartoon(song: song, people: cartoon!, lines: lines, now: () => player.playing ? player.position : null)),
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

/// Who sings each line, as the students of this phone chose it.
Future<List<int>?> Function(String id) loadParts = _loadParts;
Future<void> Function(String id, List<int> who) saveParts = _saveParts;

Future<File> _partsFile(String id) async => File('${(await Directory('${(await getApplicationSupportDirectory()).path}/scenes').create()).path}/$id.json');
Future<List<int>?> _loadParts(String id) async {
  try {
    return (jsonDecode(await (await _partsFile(id)).readAsString()) as List).cast<int>();
  } catch (_) {
    return null;
  }
}

Future<void> _saveParts(String id, List<int> who) async => (await _partsFile(id)).writeAsString(jsonEncode(who));

/// The two students who sing, as they wrote their names on this phone. An empty name: the teacher's.
Future<List<String>?> Function(String id) loadSingers = _loadSingers;
Future<void> Function(String id, List<String> names) saveSingers = _saveSingers;

Future<List<String>?> _loadSingers(String id) async {
  try {
    return (jsonDecode(await (await _partsFile('$id-singers')).readAsString()) as List).cast<String>();
  } catch (_) {
    return null;
  }
}

Future<void> _saveSingers(String id, List<String> names) async => (await _partsFile('$id-singers')).writeAsString(jsonEncode(names));

/// Asks for the names of the two singers.
class _SingersDialog extends StatefulWidget {
  const _SingersDialog(this.now, this.usual);
  final List<String> now, usual;
  @override
  State<_SingersDialog> createState() => _SingersDialogState();
}

class _SingersDialogState extends State<_SingersDialog> {
  late final _names = [for (final n in widget.now) TextEditingController(text: n)];

  @override
  void dispose() {
    for (final c in _names) { c.dispose(); }
    super.dispose();
  }

  void _done() => Navigator.pop(context, [for (final c in _names) c.text.trim()]);

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Who is singing?'), scrollable: true,
    content: Column(mainAxisSize: MainAxisSize.min, children: [
      for (final (i, c) in _names.indexed) Padding(
        padding: const EdgeInsets.only(top: 10),
        child: TextField(
          controller: c, autofocus: i == 0, maxLength: 20, textCapitalization: TextCapitalization.words,
          textInputAction: i == 0 ? TextInputAction.next : TextInputAction.done, onSubmitted: i == 0 ? null : (_) => _done(),
          decoration: InputDecoration(labelText: widget.usual[i], counterText: '', prefixIcon: Icon(Icons.mic, color: voiceColors[i])),
        ),
      ),
    ]),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(onPressed: _done, child: const Text('Save')),
    ],
  );
}

/// A scene for students: watch it, hear any word again, or play one of the two people.
class SceneScreen extends StatefulWidget {
  const SceneScreen(this.api, this.level, this.id, this.scene, {super.key, this.song = false});

  /// Two students sing it together, and choose who sings which lines.
  final bool song;
  final Backend api;
  final int level;
  final String id;
  final Map scene;
  @override
  State<SceneScreen> createState() => _SceneScreenState();
}

class _SceneScreenState extends State<SceneScreen> with TickerProviderStateMixin {
  late final lines = [for (final l in widget.scene['lines'] as List) Line.fromMap(l as Map)];
  late final _written = [...lines];
  final _list = GlobalKey<WholeListState>();
  /// As the teacher wrote them, and as the students did.
  late final List<String> _usual = [for (final n in widget.scene['names'] as List) '$n'];
  List<String> _own = const ['', ''];
  List<String> get names => [for (var i = 0; i < 2; i++) _own[i].isEmpty ? _usual[i] : _own[i]];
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
      final music = widget.scene['music'] == null ? null : await musicFile(widget.api, widget.level, widget.id, widget.scene);
      final who = widget.song ? await loadParts(widget.id) : null;
      final own = widget.song ? await loadSingers(widget.id) : null;
      if (!mounted) return;
      if (widget.song) {
        if (own != null && own.length == 2) _own = own;
        // Nobody has a line until the students give it to someone.
        for (var i = 0; i < _written.length; i++) {
          lines[i] = _written[i].by(who != null && who.length == lines.length ? who[i] : -1);
        }
      }
      final p = ScenePlayer(path, this, () => lines, music: music);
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
    _list.currentState?.show(i + 1); // after what is written over the lines
  }

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
  }

  /// The student gives line [i] to a singer; a second tap takes it back.
  void _give(int i, int who) {
    setState(() => lines[i] = lines[i].by(lines[i].who == who ? -1 : who));
    _keep();
  }

  void _keep() => saveParts(widget.id, [for (final l in lines) l.who]).ignore();

  Future<void> _name() async {
    final own = await showDialog<List<String>>(context: context, builder: (_) => _SingersDialog(_own, _usual));
    if (own == null || !mounted) return;
    setState(() => _own = own);
    saveSingers(widget.id, own).ignore();
  }

  /// The cartoon still sings a line nobody chose yet.
  List<Line> _sung() => [for (final (i, l) in lines.indexed) l.who < 0 ? _written[i] : l];

  Widget _choices(int i, Line l) => Row(children: [
    for (final (who, name) in [(0, names[0]), (1, names[1]), (2, 'Both')]) ...[
      if (who > 0) const SizedBox(width: 6),
      Expanded(child: Semantics(
        button: true, selected: l.who == who, label: '$name sings line ${i + 1}', excludeSemantics: true,
        child: Material(
          key: ValueKey('line-$i-$who'), color: l.who == who ? voiceColors[who] : Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11), side: BorderSide(color: voiceColors[who].withValues(alpha: l.who == who ? 1 : .5))),
          child: InkWell(
            borderRadius: BorderRadius.circular(11),
            onTap: () => _give(i, who),
            child: Container(
              height: 40, alignment: Alignment.center, padding: const EdgeInsets.symmetric(horizontal: 6),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(name, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: l.who == who ? ink : voiceColors[who]))),
            ),
          ),
        ),
      )),
    ],
  ]);

  /// How far the two are with choosing.
  Widget _chosen() {
    final n = lines.where((l) => l.who >= 0).length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(children: [
        Semantics(
          button: true, label: 'Write your names. ${names[0]} and ${names[1]}', excludeSemantics: true,
          child: Material(
            color: card, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: cardLine)),
            child: InkWell(
              key: const ValueKey('singers'), borderRadius: BorderRadius.circular(18), onTap: _name,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Row(children: [
                  for (var i = 0; i < 2; i++) ...[
                    if (i > 0) const SizedBox(width: 10),
                    Icon(Icons.mic, size: 20, color: voiceColors[i]),
                    const SizedBox(width: 6),
                    Expanded(child: Text(names[i], maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: voiceColors[i]))),
                  ],
                  const Icon(Icons.edit_outlined, size: 20, color: cream),
                ]),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (_own.every((n) => n.isEmpty)) const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Text('Tap the singers to write your names.', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: soft)),
        ),
        Text(n == lines.length ? 'Every line has a singer. Choose who you are below and sing.' : 'Choose together who sings each line.', textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, height: 1.4, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
          Text('$n of ${lines.length} lines chosen', style: const TextStyle(fontSize: 14, color: soft)),
          if (n > 0) TextButton(
            onPressed: () {
              setState(() { for (var i = 0; i < lines.length; i++) { lines[i] = lines[i].by(-1); } });
              _keep();
            },
            child: const Text('Start over'),
          ),
        ]),
      ]),
    );
  }

  bool get _two => widget.song && lines.isNotEmpty || lines.any((l) => l.who == 0) && lines.any((l) => l.who == 1);

  @override
  Widget build(BuildContext context) {
    final p = _player;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: stage, surfaceTintColor: Colors.transparent, foregroundColor: cream,
        title: FittedBox(child: Text('${widget.scene['title']}', style: title(22))),
        actions: [if (_player != null && widget.song && lines.isNotEmpty) IconButton(tooltip: 'Write your names', icon: const Icon(Icons.group_outlined), onPressed: _name)],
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
              SceneStage(p, cartoonOf(widget.scene), _sung, song: widget.song, height: MediaQuery.sizeOf(context).height * .34),
              const SizedBox(height: 12),
              Expanded(child: WholeList(key: _list, padding: const EdgeInsets.symmetric(horizontal: 16), children: [
                if (lines.isNotEmpty && widget.song) _chosen()
                else if (lines.isNotEmpty) const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: Text('Tap a word to go on from there.', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: soft)),
                ),
                for (final (i, l) in lines.indexed) _line(p, i, l),
              ])),
              _controls(p),
            ])),
    );
  }

  Widget _line(ScenePlayer p, int i, Line l) {
    final (current, at) = p.now;
    final live = i == current && (p.playing || p.clip) && at < l.end + 400, right = l.who == 1, mine = p._mine(l);
    final color = l.who < 0 ? soft : voiceColors[l.who], name = widget.song ? '' : names[l.who];
    final label = Text(
      mine ? (live && p.myTurn ? '$name: your turn' : '$name (you)') : name, overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: color),
    );
    return Padding(
      padding: EdgeInsets.only(bottom: 12, left: !widget.song && right ? 30 : 0, right: widget.song || right ? 0 : 30),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: double.infinity, padding: EdgeInsets.fromLTRB(14, widget.song ? 10 : 6, 6, 12),
        decoration: BoxDecoration(
          color: mine ? const Color(0xFF4A1828) : card,
          borderRadius: BorderRadius.only(topLeft: const Radius.circular(18), topRight: const Radius.circular(18), bottomLeft: Radius.circular(right ? 18 : 4), bottomRight: Radius.circular(right ? 4 : 18)),
          border: Border.all(color: live ? color : cardLine, width: live ? 1.5 : 1),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: widget.song ? _choices(i, l) : label),
            if (widget.song) const SizedBox(width: 4),
            IconButton(
              tooltip: 'Hear this line', visualDensity: VisualDensity.compact, icon: Icon(Icons.volume_up_outlined, size: 21, color: color),
              onPressed: () => p.say(l.start, l.end),
            ),
          ]),
          if (widget.song) const SizedBox(height: 6),
          Wrap(spacing: 1, runSpacing: 2, children: [
            for (final (k, w) in l.words.indexed)
              Semantics(
                button: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => p.say(w.start, w.end, goOn: true),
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
            for (final (who, name) in [(null, widget.song ? 'Listen' : 'Watch'), (0, 'Be ${names[0]}'), (1, 'Be ${names[1]}'), if (widget.song) (2, 'Together')]) ...[
              if (who != null) const SizedBox(width: 8),
              Expanded(child: Material(
                color: p.me == who ? gold : card,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: p.me == who ? gold : cardLine)),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: !ready ? null : () {
                    if (widget.song && who != null && who < 2 && !lines.any((l) => l.who == who || l.who == 2)) return toast(context, 'First choose the lines of ${names[who]}.');
                    p.choose(who);
                  },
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
            child: LinearProgressIndicator(value: p.length == 0 ? 0 : p.position / p.length, minHeight: 5, borderRadius: BorderRadius.circular(3), color: gold, backgroundColor: cardLine),
          ),
        ]),
      ]),
    );
  }
}

/// What an admin checks before students see a scene.
typedef Draft = ({String title, List<String> names, List<Line> lines, List<int>? cartoon});

class SceneEditor extends StatefulWidget {
  const SceneEditor(this.path, this.draft, {super.key, required this.save, this.song = false});
  final bool song;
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
  static const _lookWidth = 64.0;

  /// The rows of people, each starting where the chosen one can be seen.
  late final _looks = [for (final p in _people) ScrollController(initialScrollOffset: max(0, (p - 2) * _lookWidth))];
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
    for (final c in _looks) {
      c.dispose();
    }
    _player.dispose();
    _tabs.dispose();
    for (final c in [_title, ..._names, for (final r in _rows) r.$2, ..._old]) {
      c.dispose();
    }
    super.dispose();
  }

  String _name(int who) => who == 2 ? 'Together' : _names[who].text.trim().isEmpty ? '$_person ${who + 1}' : _names[who].text.trim();
  String get _person => widget.song ? 'Singer' : 'Person';

  /// The lines as they are written now.
  late List<Line> _now = _written();
  List<Line> _written() => [for (final (l, c) in _rows) retext(l, c.text) ?? l];

  Future<void> _paste() async {
    final text = await Navigator.push(context, MaterialPageRoute<String>(builder: (_) => const _LyricsScreen()));
    if (text == null || text.trim().isEmpty || !mounted) return;
    // With nothing heard, the words share the whole song.
    final heard = _rows.isEmpty ? [Line(0, [Word('', 0, max(1000, _player.length))])] : [for (final r in _rows) r.$1];
    setState(() {
      _changed = true;
      _old.addAll([for (final r in _rows) r.$2]);
      _rows.replaceRange(0, _rows.length, [for (final l in fit(heard, text)) (l, TextEditingController(text: l.text))]);
    });
  }

  /// Enter inside a line cuts it in two there.
  void _typed(int i, String text) {
    _changed = true;
    final cut = text.indexOf('\n');
    if (cut < 0) {
      if (widget.song) setState(() {});
      return;
    }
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
        (title: _title.text.trim().isEmpty ? (widget.song ? 'Song' : 'Video') : _title.text.trim(), names: [_name(0), _name(1)], lines: lines, cartoon: _drawn ? _people : null),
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
    _now = _written();
    final screen = MediaQuery.sizeOf(context), typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      appBar: AppBar(backgroundColor: stage, surfaceTintColor: Colors.transparent, scrolledUnderElevation: 0, foregroundColor: cream, title: Text(widget.song ? 'Edit song' : 'Edit conversation', style: title(22))),
      body: Column(children: [
        // The keyboard needs the room.
        if (!typing) SceneStage(_player, _drawn ? [..._people] : null, () => _now, song: widget.song, height: min(screen.width * .625, screen.height * .295)),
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
    TextField(controller: _title, maxLength: 80, onChanged: (_) => _changed = true, decoration: InputDecoration(labelText: 'Title', hintText: widget.song ? 'Name of the song' : 'Jane and Chris', counterText: '')),
    const SizedBox(height: 12),
    Row(children: [
      for (final who in [0, 1]) ...[
        if (who == 1) const SizedBox(width: 12),
        Expanded(
          child: TextField(
            controller: _names[who], maxLength: 20, onChanged: (_) => setState(() => _changed = true),
            decoration: InputDecoration(labelText: '${who == 0 ? 'First' : 'Second'} ${_person.toLowerCase()}', labelStyle: TextStyle(color: voiceColors[who]), hintText: '$_person ${who + 1}', counterText: ''),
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
      SizedBox(
        height: 66,
        child: ListView.builder(
          controller: _looks[who], scrollDirection: Axis.horizontal, itemExtent: _lookWidth, itemCount: looks.length,
          itemBuilder: (_, i) => Semantics(
            button: true, selected: _people[who] == i, label: '${_name(who)}, look ${i + 1}',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() { _changed = true; _people[who] = i; }),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(width: 3, color: _people[who] == i ? gold : Colors.transparent)),
                  child: RepaintBoundary(child: LookPicture(i, size: 50, flip: who == 1)),
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  ]);

  Widget _wordsTab() {
    final places = widget.song ? placesOf(_now) : const <Place>[];
    return ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 14), children: [
    if (widget.song) Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: OutlinedButton.icon(onPressed: _paste, icon: const Icon(Icons.content_paste), label: const Text('Paste the right lyrics')),
    ),
    Text(
      _rows.isEmpty && widget.song ? 'No words were found. Paste the lyrics, and they are spread over the song.'
          : _rows.isEmpty ? 'No English speech was found. Students can still watch the video.'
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
              onPressed: () => setState(() { _changed = true; _rows[i] = (l.by((l.who + 1) % (widget.song ? 3 : 2)), c); }),
              icon: const Icon(Icons.swap_horiz), label: Text(_name(l.who), overflow: TextOverflow.ellipsis),
            )),
            const SizedBox(width: 8),
            IconButton(tooltip: 'Hear this line', icon: Icon(Icons.volume_up_outlined, color: voiceColors[l.who]), onPressed: () => _player.say(l.start, l.end)),
            if (widget.song && _drawn) PopupMenuButton<int>(
              tooltip: 'Place of line ${i + 1}', color: card,
              onSelected: (p) => setState(() { _changed = true; _rows[i] = (l.at(p < 0 ? null : p), c); }),
              itemBuilder: (_) => [
                const PopupMenuItem(value: -1, child: Text('From the words')),
                for (final p in Place.values) PopupMenuItem(value: p.index, child: Row(children: [Icon(p.icon, size: 21, color: gold), const SizedBox(width: 12), Text(p.label)])),
              ],
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(places[i].icon, size: 21, color: soft), const SizedBox(width: 5), Text(places[i].label, style: const TextStyle(fontSize: 14, color: soft))]),
              ),
            ),
          ]),
          TextField(controller: c, maxLines: null, textInputAction: TextInputAction.newline, keyboardType: TextInputType.multiline, onChanged: (t) => _typed(i, t)),
        ]),
      ),
    ]);
  }
}

/// The words of a song, pasted from anywhere. Gives the text.
class _LyricsScreen extends StatefulWidget {
  const _LyricsScreen();
  @override
  State<_LyricsScreen> createState() => _LyricsScreenState();
}

class _LyricsScreenState extends State<_LyricsScreen> {
  final _text = TextEditingController();
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(backgroundColor: stage, surfaceTintColor: Colors.transparent, foregroundColor: cream, title: Text('Lyrics', style: title(22))),
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Paste all the words in the order they are sung, one line under the other. They replace what the app wrote.', style: TextStyle(fontSize: 15, height: 1.45, color: soft)),
          const SizedBox(height: 14),
          Expanded(child: TextField(controller: _text, expands: true, maxLines: null, minLines: null, textAlignVertical: TextAlignVertical.top, decoration: const InputDecoration(hintText: 'Lyrics'))),
          const SizedBox(height: 14),
          FilledButton(onPressed: () => Navigator.pop(context, _text.text), child: const Text('Use these words')),
        ]),
      ),
    ),
  );
}
