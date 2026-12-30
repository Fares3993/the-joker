import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'celebrate.dart';
import 'scene.dart' show loadParts, saveParts;
import 'theme.dart';

/// A word search: [rows] of letters, and the [words] hidden in them, in any straight direction.
class Puzzle {
  const Puzzle(this.rows, this.words, this.pictures);
  final List<String> rows, words;

  /// The words with a picture in assets/images/puzzle.
  final List<String> pictures;
}

/// By level ID and lecture. The first has the words of page 9 of the book, with letters of its own: five words across, five down, five diagonal.
const _puzzles = {
  (1, 1): Puzzle(
    ['VKCAFRAIDRDR', 'AWMBCRUELFCC', 'TLOOUPOGFYLD', 'TTGTPROMISEU', 'AAKTAWTENSVF', 'CRKOBNLSATEH', 'KRSMUDGELMRB', 'HIWHDMLRLOLF', 'OVGIDPNDYTTM', 'SEMAGREEHIDE'],
    ['Afraid', 'Agree', 'Angry', 'Arrive', 'Attack', 'Bottom', 'Clever', 'Cruel', 'Finally', 'Hide', 'Hunt', 'Lot', 'Middle', 'Pleased', 'Promise'],
    ['Afraid', 'Agree', 'Angry', 'Arrive', 'Attack', 'Bottom', 'Clever', 'Hide', 'Hunt'],
  ),
};
Puzzle? puzzleOf(int level, int lecture) => _puzzles[(level, lecture)];

typedef Cell = Point<int>;

/// The letters from [a] towards [b], in the nearest of the eight directions.
List<Cell> lineOf(Cell a, Point<double> b, int width, int height) {
  final dx = b.x - a.x, dy = b.y - a.y, far = max(dx.abs(), dy.abs());
  if (far < .5) return [a];
  final turn = (atan2(dy, dx) / (pi / 4)).round() * pi / 4, sx = cos(turn).round(), sy = sin(turn).round();
  final steps = ((dx * sx + dy * sy) / (sx * sx + sy * sy)).round();
  return [
    for (var i = 0; i <= steps; i++)
      if (Cell(a.x + sx * i, a.y + sy * i) case final c when c.x >= 0 && c.y >= 0 && c.x < width && c.y < height) c,
  ];
}

class PuzzleScreen extends StatefulWidget {
  const PuzzleScreen(this.puzzle, this.id, {super.key});
  final Puzzle puzzle;

  /// The found words are kept on this phone under it.
  final String id;
  @override
  State<PuzzleScreen> createState() => _PuzzleScreenState();
}

class _PuzzleScreenState extends State<PuzzleScreen> with SingleTickerProviderStateMixin {
  Puzzle get puzzle => widget.puzzle;
  late final _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));

  /// Where each found word is, by its number.
  final _found = <int, List<Cell>>{};
  List<Cell> _picked = [];
  int? _finger, _last;
  bool _wrong = false;

  int get _wide => puzzle.rows.first.length;
  String _letter(Cell c) => puzzle.rows[c.y][c.x];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  /// Three numbers for a word: which one, its first letter, its last letter.
  Future<void> _load() async {
    final kept = await loadParts(widget.id);
    if (!mounted || kept == null) return;
    setState(() {
      for (var i = 0; i + 2 < kept.length; i += 3) {
        final [word, from, to] = kept.sublist(i, i + 3);
        final end = Point<double>(to % _wide + .0, to ~/ _wide + .0);
        final cells = lineOf(Cell(from % _wide, from ~/ _wide), end, _wide, puzzle.rows.length);
        if (_wordOf(cells) == word) _found.putIfAbsent(word, () => cells);
      }
    });
  }

  void _keep() => saveParts(widget.id, [
    for (final MapEntry(:key, :value) in _found.entries) ...[key, value.first.y * _wide + value.first.x, value.last.y * _wide + value.last.x],
  ]).ignore();

  /// Read from either end.
  int? _wordOf(List<Cell> cells) {
    final text = cells.map(_letter).join(), back = text.split('').reversed.join();
    final i = puzzle.words.indexWhere((w) => w.toUpperCase() == text || w.toUpperCase() == back);
    return i < 0 ? null : i;
  }

  void _pick(List<Cell> cells) {
    if (cells.length == _picked.length && cells.last == _picked.last) return;
    HapticFeedback.selectionClick();
    setState(() => _picked = cells);
  }

  void _drop() {
    _finger = null;
    final cells = _picked;
    if (cells.isEmpty) return;
    final word = cells.length < 2 ? null : _wordOf(cells);
    if (word == null) {
      setState(() => _wrong = cells.length > 1);
      if (!_wrong) return setState(() => _picked = []);
      _shake.forward(from: 0).whenCompleteOrCancel(() {
        if (mounted && _finger == null && _wrong) setState(() { _picked = []; _wrong = false; });
      });
      return;
    }
    final fresh = !_found.containsKey(word);
    HapticFeedback.mediumImpact();
    setState(() {
      if (fresh) _found[word] = cells;
      _last = word;
      _picked = [];
    });
    if (fresh) _keep();
    if (fresh && _found.length == puzzle.words.length) _won();
  }

  Future<void> _won() async {
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    final again = await Navigator.push(context, MaterialPageRoute<bool>(builder: (_) => PuzzleWon(puzzle.words.length)));
    if (again == true && mounted) _again();
  }

  void _again() {
    setState(() { _found.clear(); _last = null; _picked = []; });
    _keep();
  }

  Widget _grid(double width) {
    final cell = width / _wide, high = cell * 1.06, rows = puzzle.rows.length;
    Point<double> at(Offset p) => Point(p.dx / cell - .5, p.dy / high - .5);
    return Listener(
      onPointerDown: (e) {
        if (_finger != null) return;
        _finger = e.pointer;
        _shake.stop();
        _wrong = false;
        final p = at(e.localPosition);
        _picked = [];
        _pick([Cell(p.x.round().clamp(0, _wide - 1), p.y.round().clamp(0, rows - 1))]);
      },
      onPointerMove: (e) { if (e.pointer == _finger && _picked.isNotEmpty) _pick(lineOf(_picked.first, at(e.localPosition), _wide, rows)); },
      onPointerUp: (e) { if (e.pointer == _finger) _drop(); },
      onPointerCancel: (e) { if (e.pointer == _finger) setState(() { _finger = null; _picked = []; }); },
      // The finger belongs to the letters, so the page does not move under it.
      child: RawGestureDetector(
        gestures: {EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(EagerGestureRecognizer.new, (_) {})},
        child: Semantics(
          label: 'Letters. Drag over them to collect a word.',
          child: Container(
            foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFF9C7440), width: 1.5)),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF3A1522), Color(0xFF24111A)]),
            ),
            child: RepaintBoundary(child: CustomPaint(
              size: Size(width, high * rows),
              painter: _GridPainter(puzzle.rows, [for (final e in _found.entries) (e.key, e.value)], _picked, _wrong),
            )),
          ),
        ),
      ),
    );
  }

  /// What the student is collecting, or the last word they found.
  Widget _collected() {
    final last = _last, picked = _picked.isNotEmpty;
    final text = picked ? _picked.map(_letter).join() : last == null ? '' : puzzle.words[last].toUpperCase();
    if (text.isEmpty) {
      return Center(child: FittedBox(fit: BoxFit.scaleDown, child: Text(_found.isEmpty ? 'Drag over the letters to collect a word.' : '${_found.length} of ${puzzle.words.length} words found', style: const TextStyle(fontSize: 16, color: soft))));
    }
    final color = _wrong ? warn : picked ? cream : gold;
    return AnimatedBuilder(
      animation: _shake,
      builder: (_, child) => Transform.translate(offset: Offset(_wrong ? sin(_shake.value * pi * 6) * 7 * (1 - _shake.value) : 0, 0), child: child),
      child: FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (final c in text.split(''))
          Container(
            width: 34, height: 42, margin: const EdgeInsets.symmetric(horizontal: 2), alignment: Alignment.center,
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8), boxShadow: const [BoxShadow(color: Color(0x66000000), offset: Offset(0, 3))]),
            child: Text(c, textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: ink)),
          ),
        if (!picked) const Padding(padding: EdgeInsets.only(left: 10), child: Icon(Icons.check_circle, color: gold, size: 28)),
      ])),
    );
  }

  Widget _word(int i) {
    final done = _found.containsKey(i);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(color: done ? foundColors[i % foundColors.length] : card, borderRadius: BorderRadius.circular(20), border: Border.all(color: done ? Colors.transparent : cardLine)),
      child: Text(puzzle.words[i], semanticsLabel: done ? '${puzzle.words[i]}, found' : null, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: done ? ink : cream)),
    );
  }

  Widget _picture(String word, double width) {
    final done = _found.containsKey(puzzle.words.indexOf(word));
    final image = AssetImage('assets/images/puzzle/${word.toLowerCase()}.webp');
    // Ovals, as on the page of the book.
    BorderRadius oval(double w) => BorderRadius.all(Radius.elliptical(w / 2, w / 2.9));
    return Semantics(
      button: true, label: done ? word : 'Picture of a word', excludeSemantics: true,
      child: GestureDetector(
        onTap: () => showDialog<void>(context: context, builder: (_) => Dialog(
          child: Padding(padding: const EdgeInsets.all(20), child: Column(mainAxisSize: MainAxisSize.min, children: [
            ClipOval(child: Image(image: image, width: 280, fit: BoxFit.cover)),
            const SizedBox(height: 16),
            Text(done ? word : 'Which word is it?', textAlign: TextAlign.center, style: title(24, done ? gold : cream)),
          ])),
        )),
        child: Container(
          width: width, height: width / 1.45,
          foregroundDecoration: BoxDecoration(borderRadius: oval(width), border: Border.all(color: done ? gold : cardLine, width: done ? 2.5 : 1)),
          decoration: BoxDecoration(borderRadius: oval(width), image: DecorationImage(image: image, fit: BoxFit.cover)),
          alignment: Alignment.bottomRight, padding: const EdgeInsets.all(4),
          child: done ? const CircleAvatar(radius: 9, backgroundColor: gold, child: Icon(Icons.check, size: 14, color: ink)) : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      backgroundColor: stage, surfaceTintColor: Colors.transparent, foregroundColor: cream,
      title: FittedBox(child: Text('Puzzle time', style: title(22))),
      actions: [if (_found.isNotEmpty) IconButton(tooltip: 'Start over', icon: const Icon(Icons.replay), onPressed: _again)],
    ),
    body: LayoutBuilder(builder: (_, box) {
      final width = min(box.maxWidth - 32, 560.0), small = (width - 4 * 8) / 5;
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.paddingOf(context).bottom + 16),
        child: Center(child: SizedBox(width: width, child: Column(children: [
          SizedBox(height: 58, child: _collected()),
          const SizedBox(height: 6),
          _grid(width),
          const SizedBox(height: 14),
          Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 7, children: [for (var i = 0; i < puzzle.words.length; i++) _word(i)]),
          const SizedBox(height: 14),
          Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [for (final w in puzzle.pictures) _picture(w, small)]),
        ]))),
      );
    }),
  );
}

/// Light enough for dark letters on them.
const foundColors = [gold, Color(0xFFF2A3B3), Color(0xFF9FD8CB), Color(0xFFBFC8F0), Color(0xFFF3B27A), Color(0xFFCFE08A)];

class _GridPainter extends CustomPainter {
  _GridPainter(this.rows, this.found, this.picked, this.wrong);
  final List<String> rows;
  final List<(int, List<Cell>)> found;
  final List<Cell> picked;
  final bool wrong;

  @override
  void paint(Canvas c, Size size) {
    final wide = rows.first.length, w = size.width / wide, h = size.height / rows.length;
    Offset mid(Cell p) => Offset((p.x + .5) * w, (p.y + .5) * h);
    final line = Paint()..color = const Color(0x26F0C067)..strokeWidth = 1;
    for (var i = 1; i < wide; i++) {
      c.drawLine(Offset(i * w, 0), Offset(i * w, size.height), line);
    }
    for (var i = 1; i < rows.length; i++) {
      c.drawLine(Offset(0, i * h), Offset(size.width, i * h), line);
    }
    void band(List<Cell> cells, Color color) =>
        c.drawLine(mid(cells.first), mid(cells.last) + const Offset(.01, 0), Paint()..color = color..strokeWidth = w * .82..strokeCap = StrokeCap.round);
    final dark = <Cell>{};
    for (final (i, cells) in found) {
      band(cells, foundColors[i % foundColors.length]);
      dark.addAll(cells);
    }
    if (picked.isNotEmpty) {
      band(picked, wrong ? warn : cream);
      dark.addAll(picked);
    }
    for (var y = 0; y < rows.length; y++) {
      for (var x = 0; x < wide; x++) {
        final t = TextPainter(
          text: TextSpan(text: rows[y][x], style: TextStyle(fontFamily: 'Plex', fontSize: w * .62, height: 1, fontWeight: FontWeight.w600, color: dark.contains(Cell(x, y)) ? ink : cream)),
          textDirection: TextDirection.ltr,
        )..layout();
        t.paint(c, mid(Cell(x, y)) - Offset(t.width / 2, t.height / 2));
        t.dispose();
      }
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) => old.picked != picked || old.found.length != found.length || old.wrong != wrong;
}

/// Every word is found.
class PuzzleWon extends StatelessWidget {
  const PuzzleWon(this.words, {super.key});
  final int words;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Fireworks(child: SafeArea(child: Center(child: SingleChildScrollView(
      padding: const EdgeInsets.all(28),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: gold, width: 2.5)),
          clipBehavior: Clip.antiAlias,
          child: Image.asset('assets/images/puzzle/winner.webp', width: 290, fit: BoxFit.cover),
        ),
        const SizedBox(height: 28),
        Text('Well done!', textAlign: TextAlign.center, style: title(34, gold)),
        const SizedBox(height: 10),
        Text('You found all $words words.', textAlign: TextAlign.center, style: const TextStyle(fontSize: 19)),
        const SizedBox(height: 10),
        const Text('Learning new words every day makes you smarter!', textAlign: TextAlign.center, style: TextStyle(fontSize: 16, height: 1.5, color: soft)),
        const SizedBox(height: 32),
        SizedBox(width: double.infinity, child: FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))),
        const SizedBox(height: 6),
        TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Play again')),
      ]),
    )))),
  );
}
