import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import 'backend.dart';
import 'course.dart';
import 'picture.dart';
import 'scene.dart';
import 'theme.dart';

const _partSize = 900 * 1024, _mostSound = 5 * 1024 * 1024;

/// A picture from this phone, or null.
Future<Uint8List?> Function() choosePicture = () async => (await ImagePicker().pickImage(source: ImageSource.gallery))?.readAsBytes();
Future<List<({String path, String name})>> Function() chooseSounds = Device.pickSounds;

/// Makes a picture ready, in the background.
Future<CardPage?> Function(Uint8List bytes) makePage = (bytes) => Isolate.run(() => readPicture(bytes));

/// A picture or a sound of a page on this phone, downloaded the first time.
Future<String> Function(Backend api, int level, Map file) jokerFile = (api, level, f) async {
  final dir = await Directory('${(await getApplicationSupportDirectory()).path}/scenes').create();
  return fetchMedia(api, level, f['id'], File('${dir.path}/${f['id']}'), 0, f['parts'], f['size'], (_) {});
};

List<Spot> spotsOf(Map page) => [for (final s in page['spots'] as List) (number: s['number'] as int, at: (s['at'] as List).cast<int>())];

/// Plays one sound at a time.
class SoundPlayer extends ChangeNotifier {
  VideoPlayerController? _now;
  Object? playing;
  bool _closed = false;

  /// Told when a sound starts to be heard, for `tool/try_joker.dart`.
  static void Function(VideoPlayerController) onPlaying = (_) {};

  /// [what] is what [playing] says until the sound is over.
  Future<void> play(Object what, Future<String> Function() file) async {
    _end();
    playing = what;
    notifyListeners();
    try {
      final path = await file();
      if (_closed || playing != what) return;
      final v = _now = VideoPlayerController.file(File(path));
      await v.initialize();
      if (_now != v) return;
      v.addListener(() {
        if (_now == v && (v.value.isCompleted || v.value.hasError)) {
          _end();
          notifyListeners();
        }
      });
      await v.play();
      onPlaying(v);
    } catch (_) {
      if (playing == what) {
        _end();
        if (!_closed) notifyListeners();
      }
      rethrow;
    }
  }

  void stop() {
    _end();
    notifyListeners();
  }

  void _end() {
    final old = _now;
    _now = playing = null;
    // Not while it is still telling its listeners.
    if (old != null) scheduleMicrotask(old.dispose);
  }

  @override
  void dispose() {
    _closed = true;
    _end();
    super.dispose();
  }
}

/// The third part of a lecture: a picture with numbered cards. A tap on a card plays its sound. Admins ([edit]) put it together.
class JokerScreen extends StatefulWidget {
  const JokerScreen(this.api, this.level, this.lecture, {super.key, this.edit = false});
  final Backend api;
  final Level level;
  final int lecture;
  final bool edit;
  @override
  State<JokerScreen> createState() => _JokerScreenState();
}

class _JokerScreenState extends State<JokerScreen> {
  Map? _page;
  String? _picture, _error;
  bool _loaded = false;
  final _player = SoundPlayer();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final all = await widget.api.call('lecture', {'p_level': widget.level.id, 'p_lecture': widget.lecture});
      final page = all['joker']?['page'] as Map?;
      final picture = page == null ? null : await jokerFile(widget.api, widget.level.id, page['picture']);
      if (!mounted) return;
      setState(() { _page = page; _picture = picture; _loaded = true; });
      // The sounds too, so a tap is heard at once, and without internet the next time.
      for (final s in page?['sounds'] as List? ?? const []) {
        await jokerFile(widget.api, widget.level.id, s);
        if (!mounted) return;
      }
    } catch (e) {
      if (mounted && !_loaded) setState(() => _error = isOffline(e) ? errorText(e) : 'This page did not load. Try again.');
    }
  }

  Future<void> _edit() async {
    _player.stop();
    final saved = await Navigator.push(context, MaterialPageRoute<bool>(builder: (_) => JokerEditor(widget.api, widget.level, widget.lecture, _page, _picture)));
    if (saved == true && mounted) await _load();
  }

  Map? _soundOf(Object? number) => (_page!['sounds'] as List).cast<Map>().where((s) => s['number'] == number).firstOrNull;

  Future<void> _tap(int number) async {
    final s = _soundOf(number);
    if (s == null) return toast(context, 'Card $number has no sound yet.');
    if (_player.playing == number) return _player.stop();
    try {
      await _player.play(number, () => jokerFile(widget.api, widget.level.id, s));
    } catch (e) {
      if (mounted) toast(context, isOffline(e) ? errorText(e) : 'This sound did not play. Try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: stage, surfaceTintColor: Colors.transparent, foregroundColor: cream, title: Text('The Joker', style: title(24)),
        actions: [if (widget.edit && page != null) IconButton(tooltip: 'Edit the page', icon: const Icon(Icons.edit_outlined, color: gold), onPressed: _edit), const SizedBox(width: 8)],
      ),
      body: SafeArea(
        child: _error != null
            ? Center(child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(mainAxisSize: MainAxisSize.min, children: [Text(_error!, textAlign: TextAlign.center), TextButton(onPressed: _load, child: const Text('Try again'))]),
              ))
            : !_loaded ? const Center(child: CircularProgressIndicator())
            : page == null
            ? Center(child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Hat(width: 120),
                  const SizedBox(height: 22),
                  Text(widget.edit ? 'No picture yet. Add one with numbered cards, and a sound for each card.' : 'Nothing here yet.', textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, height: 1.55, color: soft)),
                  if (widget.edit) ...[
                    const SizedBox(height: 22),
                    FilledButton.icon(onPressed: _edit, icon: const Icon(Icons.add_photo_alternate_outlined, color: ink), label: const Text('Add picture')),
                  ],
                ]),
              ))
            : ListenableBuilder(listenable: _player, builder: (_, _) {
                final s = _player.playing == null ? null : _soundOf(_player.playing);
                return Column(children: [
                  Expanded(child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: InteractiveViewer(
                      maxScale: 4,
                      child: Center(child: JokerPicture(
                        FileImage(File(_picture!)), page['picture']['width'] / page['picture']['height'], spotsOf(page), lit: _player.playing as int?, onTap: _tap,
                      )),
                    ),
                  )),
                  Container(
                    constraints: const BoxConstraints(minHeight: 54), alignment: Alignment.center, padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
                    child: s == null
                        ? const Text('Tap a card to hear it.', style: TextStyle(fontSize: 16, color: soft))
                        : Row(mainAxisSize: MainAxisSize.min, children: [
                            const Icon(Icons.volume_up, color: gold, size: 22),
                            const SizedBox(width: 10),
                            Flexible(child: Text('${s['number']}. ${s['name']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600))),
                          ]),
                  ),
                ]);
              }),
      ),
    );
  }
}

/// The page, as large as there is room for. [marks]: the cards are outlined with their numbers, for admins.
class JokerPicture extends StatelessWidget {
  const JokerPicture(this.image, this.aspect, this.spots, {super.key, this.lit, required this.onTap, this.marks = false, this.box});
  final ImageProvider image;
  final double aspect;
  final List<Spot> spots;

  /// The card whose sound is heard.
  final int? lit;
  final void Function(int number) onTap;
  final bool marks;

  /// Being drawn by an admin, in thousandths.
  final Rect? box;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: aspect,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: LayoutBuilder(builder: (_, c) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) {
          final n = spotAt(spots, d.localPosition.dx * 1000 / c.maxWidth, d.localPosition.dy * 1000 / c.maxHeight);
          if (n != null) onTap(n);
        },
        child: Stack(fit: StackFit.expand, children: [
          Image(image: image, fit: BoxFit.fill, gaplessPlayback: true, semanticLabel: 'Picture with ${spots.length} cards'),
          CustomPaint(painter: _SpotPainter(spots, lit, marks, box)),
          // For screen readers: each card is a button of its own.
          for (final s in spots)
            Positioned.fromRect(
              rect: _bounds(s, Size(c.maxWidth, c.maxHeight)),
              child: Semantics(button: true, label: 'Card ${s.number}', onTap: () => onTap(s.number)),
            ),
        ]),
      )),
    ),
  );
}

Rect _bounds(Spot s, Size size) {
  final xs = [for (var i = 0; i < s.at.length; i += 2) s.at[i]], ys = [for (var i = 1; i < s.at.length; i += 2) s.at[i]];
  return Rect.fromLTRB(xs.reduce(min) * size.width / 1000, ys.reduce(min) * size.height / 1000, xs.reduce(max) * size.width / 1000, ys.reduce(max) * size.height / 1000);
}

class _SpotPainter extends CustomPainter {
  const _SpotPainter(this.spots, this.lit, this.marks, this.box);
  final List<Spot> spots;
  final int? lit;
  final bool marks;
  final Rect? box;

  @override
  void paint(Canvas canvas, Size size) {
    Paint line(Color c, double w) => Paint()..style = PaintingStyle.stroke..strokeWidth = w..strokeJoin = StrokeJoin.round..color = c;
    for (final s in spots) {
      if (!marks && s.number != lit) continue;
      final path = Path()..addPolygon([for (var i = 0; i < s.at.length; i += 2) Offset(s.at[i] * size.width / 1000, s.at[i + 1] * size.height / 1000)], true);
      if (s.number == lit) {
        canvas.drawPath(path, Paint()..color = const Color(0x33E2A93B));
        canvas.drawPath(path, line(const Color(0x66FFC23D), 9)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
        canvas.drawPath(path, line(gold, 3));
      }
      if (!marks) continue;
      if (s.number != lit) canvas.drawPath(path, line(const Color(0xCCD02A3A), 1.6));
      final t = TextPainter(text: TextSpan(text: '${s.number}', style: const TextStyle(fontFamily: 'Plex', fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white)), textDirection: TextDirection.ltr)..layout();
      final at = _bounds(s, size).center;
      canvas.drawCircle(at, 13, Paint()..color = const Color(0xFFD02A3A));
      t.paint(canvas, at - Offset(t.width / 2, t.height / 2));
    }
    if (box case final b?) {
      final r = Rect.fromLTRB(b.left * size.width / 1000, b.top * size.height / 1000, b.right * size.width / 1000, b.bottom * size.height / 1000);
      canvas.drawRect(r, Paint()..color = const Color(0x40D02A3A));
      canvas.drawRect(r, line(const Color(0xFFD02A3A), 2));
    }
  }

  @override
  bool shouldRepaint(_SpotPainter old) => true;
}

class _Sound {
  _Sound(this.id, String name, int? number, {this.path, this.saved}) : name = TextEditingController(text: name), number = TextEditingController(text: '${number ?? ''}');
  final String id;
  final TextEditingController name, number;

  /// On this phone, for one that was just chosen.
  final String? path;

  /// What is on the server, for one that was there already.
  final Map? saved;
  int? get n => int.tryParse(number.text);
}

/// Where an admin puts the picture and the sounds, and says which sound is for which number.
class JokerEditor extends StatefulWidget {
  const JokerEditor(this.api, this.level, this.lecture, this.page, this.picture, {super.key});
  final Backend api;
  final Level level;
  final int lecture;
  final Map? page;
  final String? picture;
  @override
  State<JokerEditor> createState() => _JokerEditorState();
}

class _JokerEditorState extends State<JokerEditor> {
  /// A picture that was just chosen.
  CardPage? _new;
  late List<Spot> _spots = widget.page == null ? [] : spotsOf(widget.page!);
  late final List<_Sound> _sounds = [for (final s in widget.page?['sounds'] as List? ?? const []) _Sound(s['id'], s['name'], s['number'], saved: s as Map)];
  final _old = <_Sound>[];
  final _player = SoundPlayer();
  bool _working = false, _changed = false, _drawing = false;
  Offset? _from, _to;
  double? _part;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.page == null) WidgetsBinding.instance.addPostFrameCallback((_) => _picture(first: true));
  }

  @override
  void dispose() {
    _player.dispose();
    for (final s in [..._sounds, ..._old]) {
      s.name.dispose();
      s.number.dispose();
    }
    super.dispose();
  }

  Future<void> _picture({bool first = false}) async {
    CardPage? made;
    var chosen = false;
    try {
      final bytes = await choosePicture();
      if (!mounted) return;
      if (bytes != null) {
        chosen = true;
        setState(() => _working = true);
        made = await makePage(bytes);
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() => _working = false);
    if (made == null) {
      if (chosen) toast(context, 'This picture cannot be read. Try a JPG or PNG.');
      if (first) Navigator.pop(context);
      return;
    }
    setState(() { _new = made; _spots = made!.spots; _changed = true; });
  }

  /// The number in the file's name if a card has it, or the first card without a sound.
  int? _guess(String name) {
    final used = {for (final s in _sounds) s.n}, all = {for (final s in _spots) s.number};
    final said = int.tryParse(RegExp(r'\d+').firstMatch(name)?[0] ?? '');
    if (said != null && all.contains(said) && !used.contains(said)) return said;
    return (all.difference(used).toList()..sort()).firstOrNull;
  }

  Future<void> _add() async {
    try {
      final chosen = await chooseSounds();
      if (!mounted) return;
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final large = <String>[];
      // By name, so 1, 2, 3 come in that order.
      for (final (i, f) in (chosen..sort((a, b) => a.name.compareTo(b.name))).indexed) {
        final name = f.name.replaceFirst(RegExp(r'\.[A-Za-z0-9]{2,4}$'), '');
        if (File(f.path).lengthSync() > _mostSound) {
          large.add(name);
          continue;
        }
        _sounds.add(_Sound('j${stamp}s$i', name, _guess(name), path: f.path));
      }
      setState(() => _changed = _changed || chosen.isNotEmpty);
      if (large.isNotEmpty) toast(context, 'Too large, 5 MB at most: ${large.join(', ')}');
    } catch (_) {
      if (mounted) toast(context, 'The sounds could not be opened. Try again.');
    }
  }

  Future<void> _listen(_Sound s) async {
    if (_player.playing == s) return _player.stop();
    try {
      await _player.play(s, () async => s.path ?? await jokerFile(widget.api, widget.level.id, s.saved!));
    } catch (_) {
      if (mounted) toast(context, 'This sound does not play on this phone. Try another file.');
    }
  }

  Future<void> _card(int number) async {
    final field = TextEditingController(text: '$number');
    final to = await showDialog<int>(context: context, builder: (c) => AlertDialog(
      backgroundColor: card, title: Text('Card $number', style: title(22)),
      content: TextField(
        controller: field, autofocus: true, style: inputStyle, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(2)],
        decoration: const InputDecoration(labelText: 'Number on the card'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, 0), child: const Text('Remove', style: TextStyle(color: warn))),
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(c, int.tryParse(field.text)), child: const Text('OK')),
      ],
    ));
    if (to == null || to == number || !mounted) return;
    setState(() {
      _changed = true;
      // Two cards cannot have one number: the other takes this one's.
      _spots = [for (final s in _spots) if (s.number != number) (number: s.number == to ? number : s.number, at: s.at) else if (to > 0) (number: to, at: s.at)]..sort((a, b) => a.number - b.number);
    });
  }

  Rect? get _box => _from == null || _to == null ? null : Rect.fromPoints(_from!, _to!);

  void _drawn() {
    final b = _box;
    setState(() { _from = _to = null; });
    if (b == null || b.width < 30 || b.height < 20) return;
    var free = 1;
    while (_spots.any((s) => s.number == free)) {
      free++;
    }
    final [l, t, r, m] = [for (final v in [b.left, b.top, b.right, b.bottom]) v.round().clamp(0, 1000)];
    setState(() {
      _changed = true;
      _drawing = false;
      _spots = [..._spots, (number: free, at: [l, t, r, t, r, m, l, m])];
    });
    unawaited(_card(free));
  }

  String? get _wrong {
    final seen = <int>{};
    for (final s in _sounds) {
      if (s.n == null || s.n == 0) return 'Write the card number of "${s.name.text}".';
      if (!seen.add(s.n!)) return 'Two sounds have number ${s.n}.';
    }
    return null;
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    _player.stop();
    if (_wrong case final w?) return setState(() => _error = w);
    setState(() { _part = 0; _error = null; });
    final api = widget.api, where = {'p_level': widget.level.id, 'p_lecture': widget.lecture, 'p_kind': 'joker'};
    try {
      final send = <(String, Uint8List)>[
        if (_new != null) ('j${DateTime.now().millisecondsSinceEpoch}', _new!.jpg),
        for (final s in _sounds) if (s.path != null) (s.id, await File(s.path!).readAsBytes()),
      ];
      final all = send.fold(0, (n, f) => n + f.$2.length);
      var sent = 0;
      Map<String, dynamic> about(String id) {
        final size = send.firstWhere((f) => f.$1 == id).$2.length;
        return {'id': id, 'parts': (size / _partSize).ceil(), 'size': size};
      }

      for (final (id, bytes) in send) {
        for (var at = 0; at < bytes.length; at += _partSize) {
          final piece = Uint8List.fromList(Uint8List.sublistView(bytes, at, min(bytes.length, at + _partSize)));
          await api.call('admin_add_media', {'p_level': widget.level.id, 'p_id': id, 'p_part': at ~/ _partSize, 'p_bytes': piece});
          sent += piece.length;
          if (mounted) setState(() => _part = sent / (all + 1));
        }
      }
      final before = widget.page;
      await api.call('admin_save_scene', {...where, 'p_id': 'page', 'p_scene': {
        'picture': _new == null ? before!['picture'] : {...about(send.first.$1), 'width': _new!.width, 'height': _new!.height},
        'spots': [for (final s in _spots) {'number': s.number, 'at': s.at}],
        'sounds': [
          for (final s in _sounds) {...(s.saved?.cast<String, dynamic>() ?? about(s.id)), 'number': s.n, 'name': s.name.text.trim().isEmpty ? 'Card ${s.n}' : s.name.text.trim()},
        ]..sort((a, b) => (a['number'] as int) - (b['number'] as int)),
      }});
      // Only now: what the page does not use any more.
      final kept = {for (final s in _sounds) s.id};
      for (final f in [if (_new != null) ?before?['picture'] as Map?, for (final s in before?['sounds'] as List? ?? const []) if (!kept.contains(s['id'])) s as Map]) {
        await api.call('admin_delete_scene', {...where, 'p_id': f['id'], 'p_parts': f['parts']});
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() { _part = null; _error = errorText(e); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _working || _part != null, has = _new != null || widget.picture != null;
    return PopScope(
      canPop: !_changed && _part == null,
      onPopInvokedWithResult: (done, _) async {
        if (done || _part != null) return;
        final nav = Navigator.of(context);
        if (await confirm(context, 'Leave without saving?', 'What you changed here is lost.', 'Leave') && mounted) {
          setState(() => _changed = false);
          WidgetsBinding.instance.addPostFrameCallback((_) => nav.pop());
        }
      },
      child: Scaffold(
        appBar: AppBar(backgroundColor: stage, surfaceTintColor: Colors.transparent, scrolledUnderElevation: 0, foregroundColor: cream, title: Text('Edit The Joker', style: title(22))),
        body: !has
            ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [const CircularProgressIndicator(), const SizedBox(height: 18), if (_working) const Text('Finding the cards on the picture')]))
            : ListView(
                physics: _drawing ? const NeverScrollableScrollPhysics() : null,
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                children: [
                  _onPicture(),
                  const SizedBox(height: 10),
                  Text(
                    _drawing ? 'Draw a box around the card with your finger.'
                        : _spots.isEmpty ? 'No numbered cards were found. Tap "Add card" and draw a box around each one.'
                        : '${_spots.length} ${_spots.length == 1 ? 'card' : 'cards'} found. Check that each has its right number; tap one to change it.',
                    textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, height: 1.45, color: soft),
                  ),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: OutlinedButton(onPressed: busy ? null : () => setState(() => _drawing = !_drawing), child: FittedBox(child: Text(_drawing ? 'Cancel' : 'Add card')))),
                    const SizedBox(width: 10),
                    Expanded(child: OutlinedButton(onPressed: busy ? null : _picture, child: const FittedBox(child: Text('Other picture')))),
                  ]),
                  const SizedBox(height: 24),
                  Text('Sounds', style: title(23)),
                  const SizedBox(height: 6),
                  Text(_sounds.isEmpty ? 'Add a sound for each card. You can choose many at once.' : 'The number says which card plays the sound.', style: const TextStyle(fontSize: 15, height: 1.45, color: soft)),
                  const SizedBox(height: 12),
                  ListenableBuilder(listenable: _player, builder: (_, _) => Column(children: [for (final s in _sounds) _row(s, busy)])),
                  OutlinedButton.icon(onPressed: busy ? null : _add, icon: const Icon(Icons.library_music_outlined, color: gold), label: const Text('Add sounds')),
                ],
              ),
        bottomNavigationBar: !has ? null : SafeArea(
          minimum: const EdgeInsets.fromLTRB(20, 10, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: warn))),
            if (_part != null) ...[LinearProgressIndicator(value: _part, minHeight: 6, color: gold, backgroundColor: cardLine), const SizedBox(height: 10)],
            FilledButton(onPressed: busy ? null : _save, child: Text(_part != null ? 'Saving' : 'Save for students')),
          ]),
        ),
      ),
    );
  }

  Widget _onPicture() {
    final saved = widget.page?['picture'] as Map?;
    final picture = JokerPicture(
      _new != null ? MemoryImage(_new!.jpg) : FileImage(File(widget.picture!)) as ImageProvider,
      _new != null ? _new!.width / _new!.height : saved!['width'] / saved['height'], _spots,
      marks: true, onTap: (n) { if (!_drawing && _part == null) _card(n); }, box: _box,
    );
    if (!_drawing) return picture;
    return LayoutBuilder(builder: (_, c) {
      final h = c.maxWidth / picture.aspect;
      Offset at(Offset o) => Offset((o.dx * 1000 / c.maxWidth).clamp(0, 1000), (o.dy * 1000 / h).clamp(0, 1000));
      return GestureDetector(
        onPanDown: (d) => setState(() => _from = _to = at(d.localPosition)),
        onPanUpdate: (d) => setState(() => _to = at(d.localPosition)),
        onPanEnd: (_) => _drawn(),
        child: picture,
      );
    });
  }

  Widget _row(_Sound s, bool busy) {
    final n = s.n, lost = n != null && !_spots.any((x) => x.number == n);
    return Container(
      margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
      decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(16), border: Border.all(color: n == null || lost ? warn : cardLine)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          SizedBox(width: 68, child: TextField(
            controller: s.number, enabled: !busy, style: inputStyle, textAlign: TextAlign.center, keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(2)],
            decoration: const InputDecoration(labelText: 'Card', contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 14)),
            onChanged: (_) => setState(() { _changed = true; _error = null; }),
          )),
          const SizedBox(width: 8),
          Expanded(child: TextField(
            controller: s.name, enabled: !busy, style: inputStyle, maxLength: 80, onChanged: (_) => _changed = true,
            decoration: const InputDecoration(labelText: 'Name', counterText: '', contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 14)),
          )),
          IconButton(
            tooltip: _player.playing == s ? 'Stop' : 'Hear ${s.name.text}', visualDensity: VisualDensity.compact,
            icon: Icon(_player.playing == s ? Icons.stop_circle_outlined : Icons.play_circle_outline, color: gold), onPressed: () => _listen(s),
          ),
          IconButton(
            tooltip: 'Remove ${s.name.text}', visualDensity: VisualDensity.compact, icon: const Icon(Icons.delete_outline, color: warn),
            onPressed: busy ? null : () => setState(() { if (_player.playing == s) _player.stop(); _old.add(s); _sounds.remove(s); _changed = true; }),
          ),
        ]),
        if (lost) Padding(padding: const EdgeInsets.only(top: 8), child: Text('The picture has no card $n.', style: const TextStyle(fontSize: 14, color: warn))),
      ]),
    );
  }
}
