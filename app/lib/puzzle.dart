import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'backend.dart';
import 'celebrate.dart';
import 'course.dart';
import 'scene.dart' show loadParts, saveParts;
import 'theme.dart';

/// A word search: [rows] of letters, and the [words] hidden in them, in any straight direction.
class Puzzle {
  const Puzzle(this.rows, this.words);
  Puzzle.of(Map m) : rows = [for (final r in m['rows'] as List) '$r'], words = [for (final w in m['words'] as List) '$w'];
  final List<String> rows, words;

  /// The words with a picture in assets/images/puzzle.
  List<String> get pictures => [for (final w in words) if (_drawn.contains(lettersOf(w))) w];
}

const _drawn = {'AFRAID', 'AGREE', 'ANGRY', 'ARRIVE', 'ATTACK', 'BOTTOM', 'CLEVER', 'HIDE', 'HUNT'};

/// A word as it stands in the puzzle: ice-cream is ICECREAM.
String lettersOf(String word) => word.toUpperCase().replaceAll(RegExp('[^A-Z]'), '');

/// By level ID and lecture. The first has the words of page 9 of the book, with letters of its own: five words across, five down, five diagonal.
const _puzzles = {
  (1, 1): Puzzle(
    ['VKCAFRAIDRDR', 'AWMBCRUELFCC', 'TLOOUPOGFYLD', 'TTGTPROMISEU', 'AAKTAWTENSVF', 'CRKOBNLSATEH', 'KRSMUDGELMRB', 'HIWHDMLRLOLF', 'OVGIDPNDYTTM', 'SEMAGREEHIDE'],
    ['Afraid', 'Agree', 'Angry', 'Arrive', 'Attack', 'Bottom', 'Clever', 'Cruel', 'Finally', 'Hide', 'Hunt', 'Lot', 'Middle', 'Pleased', 'Promise'],
  ),
};
Puzzle? puzzleOf(int level, int lecture) => _puzzles[(level, lecture)];

typedef Cell = Point<int>;

const _across = [(1, 0)], _down = [(0, 1)], _diagonal = [(1, 1), (1, -1)];
const _all = [(1, 0), (0, 1), (1, 1), (1, -1), (-1, 0), (0, -1), (-1, -1), (-1, 1)];

/// Everywhere [letters] can be read in [rows].
Iterable<List<Cell>> wordPlaces(List<String> rows, String letters) sync* {
  final wide = rows.first.length, last = letters.length - 1;
  for (var y = 0; y < rows.length; y++) {
    for (var x = 0; x < wide; x++) {
      if (rows[y][x] != letters[0]) continue;
      for (final (dx, dy) in _all) {
        final ex = x + dx * last, ey = y + dy * last;
        if (ex < 0 || ey < 0 || ex >= wide || ey >= rows.length) continue;
        var i = 1;
        while (i <= last && rows[y + dy * i][x + dx * i] == letters[i]) {
          i++;
        }
        if (i > last) yield [for (var k = 0; k <= last; k++) Cell(x + dx * k, y + dy * k)];
      }
    }
  }
}

const mostWords = 20, longestWord = 12;

/// Never by chance in the letters between the words.
const _never = ['ASS', 'SEX', 'TIT', 'CUM', 'FAG', 'DIE', 'KILL', 'DAMN', 'HELL', 'FUCK', 'SHIT', 'DICK', 'COCK', 'CUNT', 'SLUT', 'PISS', 'ANAL', 'RAPE', 'NAZI', 'GAY', 'BOOB', 'BUM', 'ARSE', 'HOE', 'WHORE', 'BITCH'];

/// Hides [words] in letters: a third of them across, a third down and a third diagonal, in the smallest square that holds them well.
/// Null if they do not fit.
Puzzle? makePuzzle(List<String> words, Random random) {
  final letters = [for (final w in words) lettersOf(w)], longest = letters.map((w) => w.length).reduce(max), sum = letters.fold(0, (n, w) => n + w.length);
  // How often each word can be read inside the words themselves, from both ends.
  String back(String w) => w.split('').reversed.join();
  int inside(String w, String o) => [for (var i = 0; i + w.length <= o.length; i++) for (final v in [w, back(w)]) if (o.startsWith(v, i)) 1].length;
  final own = {for (final w in letters) w: letters.fold(0, (n, o) => n + inside(w, o))};
  // The best so far; a larger square is tried until every word goes its own way.
  List<List<String>>? best;
  var least = 1 << 20;
  for (final (wide, high) in const [(8, 8), (9, 9), (10, 10), (12, 10), (12, 12), (12, 14)]) {
    if (longest > wide || sum > wide * high * (high < 14 ? .62 : .9)) continue;
    if (least == 0) break;
    for (var attempt = 0; attempt < 40 && least > 0; attempt++) {
      final order = [for (var i = 0; i < letters.length; i++) i]..shuffle(random)..sort((a, b) => letters[b].length - letters[a].length);
      // Longest first, each goes the way that has the fewest words and room for it.
      final ways = <int, int>{}, used = [0, 0, 0];
      for (final n in order) {
        final long = letters[n].length, can = [0, if (long <= high) 1, if (long <= min(wide, high)) 2]..shuffle(random);
        final way = can.reduce((a, b) => used[b] < used[a] ? b : a);
        ways[n] = way;
        used[way]++;
      }
      final grid = [for (var y = 0; y < high; y++) List.filled(wide, ' ')];
      var others = 0, fits = true; // words that could not go their own way
      for (final n in order) {
        final w = letters[n];
        (double, int, int, int, int)? to;
        for (var turn = 0; turn < 3 && to == null; turn++) {
          if (turn == 1) others++;
          for (final (dx, dy) in const [_across, _down, _diagonal][(ways[n]! + turn) % 3]) {
            for (var y = 0; y < high; y++) {
              for (var x = 0; x < wide; x++) {
                final ex = x + dx * (w.length - 1), ey = y + dy * (w.length - 1);
                if (ex >= wide || ey < 0 || ey >= high) continue;
                var shared = 0, i = 0;
                for (; i < w.length; i++) {
                  final there = grid[y + dy * i][x + dx * i];
                  if (there == w[i]) { shared++; } else if (there != ' ') { break; }
                }
                // Crossing is good; lying over another word is not.
                if (i < w.length || shared > w.length ~/ 2) continue;
                final good = shared + random.nextDouble() * 1.5;
                if (to == null || good > to.$1) to = (good, x, y, dx, dy);
              }
            }
          }
        }
        if (to == null) { fits = false; break; }
        for (var i = 0; i < w.length; i++) {
          grid[to.$3 + to.$5 * i][to.$2 + to.$4 * i] = w[i];
        }
      }
      if (!fits) continue;
      // Two words side by side can make a short one a second time.
      final rows = [for (final row in grid) row.join()];
      for (final w in letters) {
        others += max(0, wordPlaces(rows, w).length - own[w]!);
      }
      if (others < least) { least = others; best = grid; }
    }
  }
  if (best == null) return null;
  final rows = [for (final row in best) row.join()], once = {...letters, ..._never};
  final before = {for (final w in once) w: wordPlaces(rows, w).length};
  var full = true;
  // Letter by letter, so that none of them makes a word a second time by chance.
  for (var y = 0; y < rows.length && full; y++) {
    for (var x = 0; x < rows[y].length && full; x++) {
      if (rows[y][x] != ' ') continue;
      final old = rows[y];
      full = ('AABCCDDEEFGGHHIKLLMMNNOOPPRRSSTTUUVWY'.split('')..shuffle(random)).any((c) {
        rows[y] = old.replaceRange(x, x + 1, c);
        return once.every((w) => !w.contains(c) || wordPlaces(rows, w).length == before[w]);
      });
    }
  }
  if (full) return Puzzle(rows, words);
  return null;
}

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

/// The puzzle of a lecture: the one an admin made, or the one of the book.
class LecturePuzzle extends StatefulWidget {
  const LecturePuzzle(this.api, this.level, this.lecture, {super.key, this.edit = false});
  final Backend api;
  final Level level;
  final int lecture;
  final bool edit;
  @override
  State<LecturePuzzle> createState() => _LecturePuzzleState();
}

class _LecturePuzzleState extends State<LecturePuzzle> {
  Map? _made;
  bool _loaded = false;
  String? _error;
  late final _book = puzzleOf(widget.level.id, widget.lecture);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final all = await widget.api.call('lecture', {'p_level': widget.level.id, 'p_lecture': widget.lecture});
      if (mounted) setState(() { _made = all['puzzle']?['page'] as Map?; _loaded = true; });
    } catch (e) {
      if (!mounted || _loaded) return;
      // The one of the book is in the app, and needs no internet.
      setState(() { if (_book != null && !widget.edit) { _loaded = true; } else { _error = errorText(e); } });
    }
  }

  Future<void> _edit() async {
    final made = _made, now = made == null ? _book : Puzzle.of(made);
    final saved = await Navigator.push(context, MaterialPageRoute<bool>(builder: (_) => PuzzleEditor(widget.api, widget.level, widget.lecture, now, canRemove: made != null)));
    if (saved == true && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final made = _made, puzzle = made == null ? _book : Puzzle.of(made);
    if (_loaded && puzzle != null) {
      final id = 'puzzle-${widget.level.id}-${widget.lecture}${made == null ? '' : '-${made['made']}'}';
      return PuzzleScreen(puzzle, id, key: ValueKey(id), onEdit: widget.edit ? _edit : null);
    }
    return Scaffold(
      appBar: AppBar(backgroundColor: stage, surfaceTintColor: Colors.transparent, foregroundColor: cream, title: Text('Puzzle time', style: title(22))),
      body: Center(child: Padding(
        padding: const EdgeInsets.all(32),
        child: _error != null
            ? Column(mainAxisSize: MainAxisSize.min, children: [Text(_error!, textAlign: TextAlign.center), TextButton(onPressed: _load, child: const Text('Try again'))])
            : !_loaded ? const CircularProgressIndicator()
            : Column(mainAxisSize: MainAxisSize.min, children: [
                const Hat(width: 120),
                const SizedBox(height: 22),
                Text(widget.edit ? 'No puzzle yet. Write the words, and the app hides them in the letters.' : 'Nothing here yet.', textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, height: 1.55, color: soft)),
                if (widget.edit) ...[
                  const SizedBox(height: 22),
                  FilledButton.icon(onPressed: _edit, icon: const Icon(Icons.extension_outlined, color: ink), label: const Text('Make a puzzle')),
                ],
              ]),
      )),
    );
  }
}

/// An admin writes the words; the app makes the puzzle.
class PuzzleEditor extends StatefulWidget {
  const PuzzleEditor(this.api, this.level, this.lecture, this.puzzle, {super.key, this.canRemove = false});
  final Backend api;
  final Level level;
  final int lecture;
  final Puzzle? puzzle;
  final bool canRemove;
  @override
  State<PuzzleEditor> createState() => _PuzzleEditorState();
}

class _PuzzleEditorState extends State<PuzzleEditor> {
  final _text = TextEditingController(), _focus = FocusNode(), _random = Random();
  late final _words = [...?widget.puzzle?.words];
  late Puzzle? _puzzle = widget.puzzle;
  String? _wrong, _error;
  bool _changed = false, _busy = false;

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _mix() {
    _changed = true;
    _puzzle = _words.isEmpty ? null : makePuzzle(_words, _random);
    _error = _words.isNotEmpty && _puzzle == null ? 'These words are too many for one puzzle. Remove some.' : null;
  }

  /// Takes the good words out of the field and leaves the others there. False if some were left.
  bool _add() {
    final left = <String>[], added = <String>[];
    String? wrong;
    for (final w in _text.text.split(RegExp(r'[\s,;،.]+')).where((w) => w.isNotEmpty)) {
      final n = lettersOf(w).length;
      final no = !RegExp(r"^[A-Za-z'’-]+$").hasMatch(w) ? 'Use English letters only.'
          : n < 2 ? '“$w” is too short.'
          : n > longestWord ? '“$w” is longer than $longestWord letters.'
          : _words.length + added.length >= mostWords ? 'A puzzle has at most $mostWords words.' : null;
      if (no != null) {
        wrong ??= no;
        left.add(w);
      } else if (![..._words, ...added].any((o) => lettersOf(o) == lettersOf(w))) {
        added.add(w[0].toUpperCase() + w.substring(1));
      }
    }
    setState(() {
      _wrong = wrong;
      _words.addAll(added);
      if (added.isNotEmpty) _mix();
    });
    _text.text = left.join(' ');
    _text.selection = TextSelection.collapsed(offset: _text.text.length);
    return left.isEmpty;
  }

  Future<void> _send(String fn, Map<String, dynamic> more) async {
    setState(() { _busy = true; _error = null; });
    try {
      await widget.api.call(fn, {'p_level': widget.level.id, 'p_lecture': widget.lecture, 'p_kind': 'puzzle', 'p_id': 'page', ...more});
      _changed = false;
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() { _busy = false; _error = errorText(e); });
    }
  }

  Future<void> _save() async {
    // A word still in the field counts too.
    if (!_add()) return;
    final p = _puzzle;
    if (_words.length < 3) return setState(() => _wrong = 'Write at least 3 words.');
    if (p == null) return;
    await _send('admin_save_scene', {'p_scene': {'rows': p.rows, 'words': p.words, 'made': DateTime.now().millisecondsSinceEpoch}});
  }

  Future<void> _remove() async {
    if (await confirm(context, 'Remove this puzzle?', 'Students will not see it any more.', 'Remove')) await _send('admin_delete_scene', {'p_parts': 0});
  }

  @override
  Widget build(BuildContext context) {
    final p = _puzzle;
    return PopScope(
      canPop: !_changed,
      onPopInvokedWithResult: (gone, _) async {
        if (gone || _busy || !await confirm(context, 'Leave without saving?', 'The puzzle stays as it was.', 'Leave')) return;
        setState(() => _changed = false);
        WidgetsBinding.instance.addPostFrameCallback((_) { if (context.mounted) Navigator.pop(context); });
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: stage, surfaceTintColor: Colors.transparent, foregroundColor: cream, title: FittedBox(child: Text('Make a puzzle', style: title(22))),
          actions: [if (widget.canRemove) IconButton(tooltip: 'Remove the puzzle', icon: const Icon(Icons.delete_outline, color: warn), onPressed: _busy ? null : _remove), const SizedBox(width: 4)],
        ),
        body: Column(children: [
          Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 20), children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: TextField(
                controller: _text, focusNode: _focus, style: inputStyle, autocorrect: false, textInputAction: TextInputAction.done, minLines: 1, maxLines: 4, keyboardType: TextInputType.text,
                decoration: InputDecoration(labelText: 'Words', helperText: 'Put a space or a comma between the words.', helperMaxLines: 2, errorText: _wrong),
                onSubmitted: (_) { _add(); _focus.requestFocus(); },
              )),
              const SizedBox(width: 10),
              FilledButton(onPressed: _busy ? null : _add, child: const Text('Add')),
            ]),
            const SizedBox(height: 14),
            if (_words.isEmpty)
              const Padding(padding: EdgeInsets.only(top: 30), child: Text('The app hides your words across, down and diagonally.', textAlign: TextAlign.center, style: TextStyle(fontSize: 16, height: 1.5, color: soft)))
            else ...[
              Wrap(spacing: 7, runSpacing: 7, children: [
                for (final (i, w) in _words.indexed)
                  Material(
                    color: foundColors[i % foundColors.length], borderRadius: BorderRadius.circular(22),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const SizedBox(width: 13),
                      Text(w, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: ink)),
                      IconButton(
                        tooltip: 'Remove $w', visualDensity: VisualDensity.compact, icon: const Icon(Icons.close, size: 18, color: ink),
                        onPressed: _busy ? null : () => setState(() { _words.removeAt(i); _wrong = null; _mix(); }),
                      ),
                    ]),
                  ),
              ]),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: Text('${_words.length} ${_words.length == 1 ? 'word' : 'words'}. Students see the letters without colors.', style: const TextStyle(fontSize: 14, height: 1.4, color: soft))),
                TextButton.icon(onPressed: _busy ? null : () => setState(_mix), icon: const Icon(Icons.shuffle), label: const Text('Mix again')),
              ]),
              const SizedBox(height: 8),
              if (p != null) Center(child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: LayoutBuilder(builder: (_, box) => _Letters(
                  p, box.maxWidth, [for (final (i, w) in p.words.indexed) (i, wordPlaces(p.rows, lettersOf(w)).first)],
                )),
              )),
            ],
          ])),
          Container(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + MediaQuery.paddingOf(context).bottom),
            decoration: const BoxDecoration(color: Color(0xFF24111A), border: Border(top: BorderSide(color: cardLine))),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: warn))),
              SizedBox(width: double.infinity, child: FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Saving' : 'Save for students'))),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// The letters in their frame.
class _Letters extends StatelessWidget {
  const _Letters(this.puzzle, this.width, this.found, {this.picked = const [], this.wrong = false});
  final Puzzle puzzle;
  final double width;
  final List<(int, List<Cell>)> found;
  final List<Cell> picked;
  final bool wrong;
  @override
  Widget build(BuildContext context) => Container(
    foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFF9C7440), width: 1.5)),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF3A1522), Color(0xFF24111A)]),
    ),
    child: RepaintBoundary(child: CustomPaint(
      size: Size(width, width / puzzle.rows.first.length * 1.06 * puzzle.rows.length),
      painter: _GridPainter(puzzle.rows, found, picked, wrong),
    )),
  );
}

class PuzzleScreen extends StatefulWidget {
  const PuzzleScreen(this.puzzle, this.id, {super.key, this.onEdit});
  final Puzzle puzzle;

  /// For admins.
  final VoidCallback? onEdit;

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
    final all = [for (final w in puzzle.words) lettersOf(w)], i = all.indexOf(text);
    final found = i < 0 ? all.indexOf(back) : i;
    return found < 0 ? null : found;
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
          child: _Letters(puzzle, width, [for (final e in _found.entries) (e.key, e.value)], picked: _picked, wrong: _wrong),
        ),
      ),
    );
  }

  /// What the student is collecting, or the last word they found.
  Widget _collected() {
    final last = _last, picked = _picked.isNotEmpty;
    final text = picked ? _picked.map(_letter).join() : last == null ? '' : lettersOf(puzzle.words[last]);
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
    final image = AssetImage('assets/images/puzzle/${lettersOf(word).toLowerCase()}.webp');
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
      actions: [if (_found.isNotEmpty) IconButton(tooltip: 'Start over', icon: const Icon(Icons.replay), onPressed: _again), if (widget.onEdit != null) IconButton(tooltip: 'Edit the puzzle', icon: const Icon(Icons.edit_outlined, color: gold), onPressed: widget.onEdit), const SizedBox(width: 4)],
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
  bool shouldRepaint(_GridPainter old) => old.rows != rows || old.picked != picked || old.found.length != found.length || old.wrong != wrong;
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
