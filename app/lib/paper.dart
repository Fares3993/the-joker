import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'course.dart';
import 'theme.dart';

/// The printed progress record, filled in by pen, with a hole where marks were lost.
/// Everything is placed in the pixels of the picture, 1024 by 1536.
const _paper = Size(1024, 1536);
const _rows = [560.0, 658.0, 760.0, 864.0, 966.0, 1067.0, 1166.0, 1266.0];
const _pen = Color(0xFF1B2F7E), _redPen = Color(0xFFB01E23);

/// The holes for [points] lost: 5 small, 10 medium, 15 large, 20 small and large, 30 two large...
/// A hole that takes nothing off is a medium one.
List<int> holesFor(int points) => points == 0 ? [10] : [if (points % 15 > 0) points % 15, for (var i = 0; i < points ~/ 15; i++) 15];

/// From the middle of a hole to where its tears end.
double _reach(int hole) => switch (hole) { 5 => 28, 10 => 43, _ => 60 };

Rect _gradeCell(int row) => Rect.fromLTRB(388, _rows[row] + 6, 550, _rows[row + 1] - 6);
Rect _noteCell(int row) => Rect.fromLTRB(568, _rows[row] + 6, 966, _rows[row + 1] - 6);

TextStyle _ink(double size, Color color) => TextStyle(fontFamily: 'Caveat', fontSize: size, height: 1, fontWeight: FontWeight.w700, color: color, decoration: TextDecoration.none);

TextDirection _direction(String s) => RegExp('[\u0590-\u08FF]').hasMatch(s) ? TextDirection.rtl : TextDirection.ltr;

/// The largest writing that keeps a note inside its cell.
double _noteSize(String text, Size cell, void Function(TextPainter)? then) {
  for (var size = 42.0;; size -= 2) {
    final p = TextPainter(text: TextSpan(text: text, style: _ink(size, _redPen)), textDirection: _direction(text), textScaler: TextScaler.noScaling)..layout(maxWidth: cell.width);
    if (p.height <= cell.height || size <= 12) {
      then?.call(p);
      p.dispose();
      return size;
    }
    p.dispose();
  }
}

/// Where new holes go: spots of the paper with no writing, print or other hole.
/// Gives x and y for each of [sizes], one after the other.
List<double> freeSpots(List<int> sizes, Map lecture, Random random) {
  final grades = lecture['grades'] as Map? ?? const {}, notes = lecture['notes'] as Map? ?? const {};
  final written = <Rect>[];
  for (final (i, a) in activities.indexed) {
    if (grades[a.key] != null) written.add(_gradeCell(i).deflate(8));
    if (notes[a.key] case final String n) {
      final cell = _noteCell(i);
      _noteSize(n, cell.size, (p) {
        final w = p.computeLineMetrics().fold(0.0, (m, l) => max(m, l.width));
        written.add(Rect.fromLTWH(_direction(n) == TextDirection.rtl ? cell.right - w : cell.left, cell.center.dy - p.height / 2, w, p.height));
      });
    }
  }
  final taken = <(Offset, double)>[
    for (final h in (lecture['holes'] as Map? ?? const {}).values) ...holesIn(h as Map),
  ];
  // The table without its printed column, then the blank parts between the ornaments.
  const table = Rect.fromLTRB(392, 566, 970, 1260);
  const rest = [Rect.fromLTRB(320, 1285, 440, 1360), Rect.fromLTRB(590, 1285, 710, 1360), Rect.fromLTRB(320, 1430, 430, 1500), Rect.fromLTRB(590, 1430, 710, 1500)];
  final out = <double>[];
  for (final size in sizes) {
    final r = _reach(size);
    var best = Offset.zero, room = double.negativeInfinity;
    for (var i = 0; i < 2000; i++) {
      final area = i < 1500 ? table : rest[random.nextInt(rest.length)];
      final o = Offset(area.left + r + random.nextDouble() * (area.width - 2 * r), area.top + r + random.nextDouble() * (area.height - 2 * r));
      var free = double.infinity;
      for (final w in written) {
        final dx = max(max(w.left - o.dx, 0), o.dx - w.right), dy = max(max(w.top - o.dy, 0), o.dy - w.bottom);
        free = min(free, sqrt(dx * dx + dy * dy) - r);
      }
      for (final (at, other) in taken) {
        free = min(free, (at - o).distance - (r + other));
      }
      if (free > room) (best, room) = (o, free);
      // Any clear spot will do: a pen does not aim for the middle of the paper.
      if (free > 4) break;
    }
    taken.add((best, r));
    out.addAll([best.dx.roundToDouble(), best.dy.roundToDouble()]);
  }
  return out;
}

/// The place of each hole of one deduction, and how far it reaches.
List<(Offset, double)> holesIn(Map deduction) {
  final at = deduction['at'] as List, sizes = holesFor(deduction['points'] as int);
  return [for (final (i, s) in sizes.indexed) if (2 * i + 1 < at.length) (Offset((at[2 * i] as num).toDouble(), (at[2 * i + 1] as num).toDouble()), _reach(s))];
}

/// Writing on the paper: what is typed in each cell. Without [notes] only the grades can change.
class PaperEdit {
  final grades = {for (final a in activities) a.key: TextEditingController()};
  final notes = {for (final a in activities) a.key: TextEditingController()};
  final _focus = {for (final a in activities) for (final note in [false, true]) (a.key, note): FocusNode()};
  bool withNotes = false;

  Listenable get moves => Listenable.merge(_focus.values);
  void write(String key, bool note) => _focus[(key, note)]!.requestFocus();

  /// The cell being written in, in parts of the paper's height.
  double? get bottom {
    for (final (i, a) in activities.indexed) {
      if (_focus[(a.key, false)]!.hasFocus || _focus[(a.key, true)]!.hasFocus) return _rows[i + 1] / _paper.height;
    }
    return null;
  }

  void dispose() {
    for (final c in [...grades.values, ...notes.values]) {
      c.dispose();
    }
    for (final f in _focus.values) {
      f.dispose();
    }
  }
}

class RecordPaper extends StatefulWidget {
  const RecordPaper({super.key, required this.name, required this.studentNo, required this.level, required this.number, required this.lecture, this.change = const {}, this.fresh, this.onDone, this.zoom = true, this.edit, this.onCell, this.onHole});
  final String name;
  final int? studentNo;
  final int level, number;

  /// Its 'grades', 'notes' and 'holes'.
  final Map lecture;

  /// Grades the student asked for.
  final Map change;

  /// The deduction being made right now: a pen comes and makes its holes.
  final String? fresh;
  final VoidCallback? onDone;
  final bool zoom;

  /// While it is being written on.
  final PaperEdit? edit;

  /// A tap on a grade or a note; null where it cannot be changed.
  final void Function(String key, bool note)? Function(bool note)? onCell;

  /// A tap on a hole, with the ID of its deduction.
  final void Function(String id)? onHole;
  @override
  State<RecordPaper> createState() => _RecordPaperState();
}

class _RecordPaperState extends State<RecordPaper> with SingleTickerProviderStateMixin {
  late final _stab = AnimationController(vsync: this);
  int _struck = 0;

  /// The deductions whose holes the pen is making now, how many holes, and the wait before, in holes.
  Set<String> _now = const {};
  int _count = 0;
  double _wait = 0;

  @override
  void initState() {
    super.initState();
    _stab.addListener(() {
      final n = (_stab.value * (_count + _wait) - _wait + 1 - _hit).floor();
      if (n > _struck) {
        _struck = n;
        HapticFeedback.heavyImpact();
      }
    });
    // Each time the paper is opened, the pen makes all of its holes again.
    if (widget.zoom) _start({...?(widget.lecture['holes'] as Map?)?.keys.cast<String>()}, 500);
  }

  @override
  void didUpdateWidget(RecordPaper old) {
    super.didUpdateWidget(old);
    final fresh = widget.fresh;
    if (fresh != null && (old.fresh != fresh || old.lecture['holes']?[fresh] == null)) _start({fresh}, 0);
  }

  void _start(Set<String> ids, int wait) {
    final holes = widget.lecture['holes'] as Map? ?? const {};
    final count = [for (final id in ids) if (holes[id] case final Map h) ...holesIn(h)].length;
    if (count == 0) return;
    // Many holes come faster, so nobody waits long.
    final each = (4000 / count).clamp(260, 850).toDouble();
    _now = ids;
    _count = count;
    _wait = wait / each;
    _struck = 0;
    _stab.duration = Duration(milliseconds: (each * count + wait).round());
    _stab.forward(from: 0).then((_) {
      if (_now.contains(widget.fresh)) widget.onDone?.call();
    }, onError: (Object _) {});
  }

  @override
  void dispose() {
    _stab.dispose();
    super.dispose();
  }

  List<Widget> _holes() {
    final out = <Widget>[], holes = widget.lecture['holes'] as Map? ?? const {};
    Widget? pen;
    var turn = 0;
    for (final e in holes.entries) {
      final fresh = _now.contains(e.key), all = holesIn(e.value as Map);
      for (final (i, (at, reach)) in all.indexed) {
        // Until the pen has been there, the paper is whole.
        final own = fresh ? _stab.value * (_count + _wait) - _wait - turn++ : 1.0;
        if (own >= _hit) {
          final size = fresh ? Curves.easeOut.transform(((own - _hit) / .14).clamp(0, 1)) * .7 + .3 : 1.0;
          out.add(Positioned.fromRect(rect: Rect.fromCircle(center: at, radius: reach * 1.25), child: Transform.scale(scale: size, child: _Hole(holesFor(e.value['points'] as int)[i], reach, (at.dx * 7919 + at.dy * 104729).round()))));
        }
        if (own > 0 && own < 1) pen = Positioned.fill(child: CustomPaint(painter: _PenPainter(at, _penAway(own))));
      }
    }
    return [...out, ?pen];
  }

  @override
  Widget build(BuildContext context) {
    final grades = widget.lecture['grades'] as Map? ?? const {}, notes = widget.lecture['notes'] as Map? ?? const {};
    Widget at(Rect r, Widget child, [Alignment align = Alignment.center]) => Positioned.fromRect(rect: r, child: Align(alignment: align, child: child));
    Widget pass(Rect r, Widget child) => Positioned.fromRect(rect: r, child: IgnorePointer(child: Center(child: child)));
    Widget written(String s, double size, [Color color = _pen]) =>
        FittedBox(fit: BoxFit.scaleDown, child: Text(s, textScaler: TextScaler.noScaling, maxLines: 1, textDirection: _direction(s), style: _ink(size, color)));
    final paper = AspectRatio(
      aspectRatio: _paper.width / _paper.height,
      child: FittedBox(
        child: SizedBox.fromSize(
          size: _paper,
          child: Stack(children: [
            Positioned.fill(child: Image.asset('assets/images/record.jpg', fit: BoxFit.fill, filterQuality: FilterQuality.medium, semanticLabel: 'Student progress record')),
            at(const Rect.fromLTRB(262, 382, 484, 428), written(widget.name, 42), Alignment.bottomCenter),
            at(const Rect.fromLTRB(742, 382, 960, 428), written('${widget.studentNo ?? ''}', 46), Alignment.bottomCenter),
            at(const Rect.fromLTRB(172, 1408, 254, 1441), written('${widget.number}', 44), Alignment.bottomCenter),
            at(const Rect.fromLTRB(766, 1408, 848, 1441), written('${widget.level}', 44), Alignment.bottomCenter),
            for (final (i, a) in activities.indexed) ...[
              if (widget.edit case final edit?) ...[
                Positioned.fromRect(rect: _gradeCell(i), child: _Field(a, edit, false)),
                if (edit.withNotes) Positioned.fromRect(rect: _noteCell(i), child: _Field(a, edit, true)),
              ] else
                for (final note in [false, true])
                  if (widget.onCell?.call(note) case final tap?)
                    Positioned.fromRect(
                      rect: note ? _noteCell(i) : _gradeCell(i),
                      child: Semantics(
                        button: true, label: note ? 'Change the note for ${a.name}' : 'Change the ${a.name} grade',
                        child: GestureDetector(key: ValueKey('${a.key}${note ? '-note' : ''}'), behavior: HitTestBehavior.opaque, onTap: () => tap(a.key, note)),
                      ),
                    ),
              if (widget.edit == null && widget.change.containsKey(a.key))
                pass(_gradeCell(i), Semantics(
                  label: '${a.name}: ${gradeText(grades[a.key])}, asked for ${gradeText(widget.change[a.key])}', excludeSemantics: true,
                  child: FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (grades[a.key] != null) ...[
                      Text(gradeText(grades[a.key]), textScaler: TextScaler.noScaling, style: _ink(44, _pen).copyWith(decoration: TextDecoration.lineThrough, decorationColor: _redPen, decorationThickness: 2)),
                      const SizedBox(width: 14),
                    ],
                    Text(gradeText(widget.change[a.key]), textScaler: TextScaler.noScaling, style: _ink(64, _redPen)),
                  ])),
                ))
              else if (widget.edit == null && grades[a.key] != null)
                pass(_gradeCell(i), Semantics(label: a.name, child: Transform.rotate(angle: -.05, child: written(gradeText(grades[a.key]), 72)))),
              if (notes[a.key] case final String n when widget.edit?.withNotes != true)
                pass(_noteCell(i), SizedBox(
                  width: double.infinity,
                  child: Text(n, textScaler: TextScaler.noScaling, textDirection: _direction(n), style: _ink(_noteSize(n, _noteCell(i).size, null), _redPen)),
                )),
            ],
            Positioned.fill(child: IgnorePointer(child: AnimatedBuilder(animation: _stab, builder: (_, _) => Stack(children: _holes())))),
            if (widget.onHole case final tap? when widget.edit == null)
              for (final e in (widget.lecture['holes'] as Map? ?? const {}).entries)
                for (final (at, reach) in holesIn(e.value as Map))
                  Positioned.fromRect(
                    rect: Rect.fromCircle(center: at, radius: max(reach, 44)),
                    child: Semantics(
                      button: true, label: e.value['points'] == 0 ? 'Hole, no points. Remove' : 'Hole, ${e.value['points']} points. Remove',
                      child: GestureDetector(key: ValueKey('hole-${e.key}'), behavior: HitTestBehavior.opaque, onTap: () => tap('${e.key}')),
                    ),
                  ),
          ]),
        ),
      ),
    );
    final shown = DecoratedBox(
      decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x99000000), blurRadius: 18, offset: Offset(0, 8))]),
      child: paper,
    );
    if (!widget.zoom || widget.edit != null) return shown;
    return Semantics(
      button: true, hint: 'Opens the paper larger',
      child: GestureDetector(onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => _Large(widget))), child: shown),
    );
  }
}

/// One cell to write in, with the same pen.
class _Field extends StatelessWidget {
  const _Field(this.activity, this.edit, this.note);
  final Activity activity;
  final PaperEdit edit;
  final bool note;
  @override
  Widget build(BuildContext context) {
    final text = (note ? edit.notes : edit.grades)[activity.key]!, focus = edit._focus[(activity.key, note)]!;
    final i = activities.indexOf(activity), last = i == activities.length - 1;
    const pad = 10.0;
    return ListenableBuilder(
      listenable: Listenable.merge([text, focus]),
      builder: (context, _) {
        final cell = _noteCell(0).size;
        final size = note ? max(_noteSize(text.text.isEmpty ? 'A' : text.text, Size(cell.width - 2 * pad - 6, cell.height - 8), null), 18.0) : text.text.length > 4 ? 48.0 : 68.0;
        return MediaQuery.withNoTextScaling(
          child: GestureDetector(
            onTap: focus.requestFocus,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: focus.hasFocus ? const Color(0x66FFFFFF) : const Color(0x26FFFFFF), borderRadius: BorderRadius.circular(8),
                border: Border.all(color: focus.hasFocus ? _pen : const Color(0x55401824), width: focus.hasFocus ? 4 : 2),
              ),
              child: Center(
                child: TextField(
                  controller: text, focusNode: focus,
                  style: _ink(size, note ? _redPen : _pen), cursorColor: note ? _redPen : _pen, cursorWidth: 4,
                  textAlign: note ? TextAlign.start : TextAlign.center, textDirection: note ? _direction(text.text) : TextDirection.ltr,
                  keyboardType: note ? TextInputType.text : const TextInputType.numberWithOptions(decimal: true),
                  textCapitalization: note ? TextCapitalization.sentences : TextCapitalization.none,
                  minLines: 1, maxLines: note ? 5 : 1, maxLength: note ? 300 : 6,
                  textInputAction: last ? TextInputAction.done : TextInputAction.next,
                  onEditingComplete: () => last ? focus.unfocus() : edit.write(activities[i + 1].key, note),
                  decoration: InputDecoration(
                    counterText: '', isCollapsed: true, filled: false, contentPadding: EdgeInsets.symmetric(horizontal: note ? pad : 2),
                    border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none,
                    semanticCounterText: note ? 'Note for ${activity.name}' : '${activity.name} grade',
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The paper alone, to look at closely.
class _Large extends StatelessWidget {
  const _Large(this.paper);
  final RecordPaper paper;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Stack(fit: StackFit.expand, children: [
      Positioned.fill(
        child: InteractiveViewer(
          maxScale: 5,
          child: Center(child: RecordPaper(name: paper.name, studentNo: paper.studentNo, level: paper.level, number: paper.number, lecture: paper.lecture, change: paper.change, zoom: false)),
        ),
      ),
      Positioned(top: MediaQuery.paddingOf(context).top + 8, left: 12, child: const RoundBack()),
    ]),
  );
}

/// The moment in one stab when the pen goes through.
const _hit = .42;

/// How far the pen is from the paper in one stab, 0 to 1: in fast, a moment inside, then out.
double _penAway(double own) => own < _hit ? 1 - Curves.easeInCubic.transform(own / _hit) : Curves.easeInOutCubic.transform(((own - _hit - .14) / (1 - _hit - .14)).clamp(0, 1));

class _PenPainter extends CustomPainter {
  _PenPainter(this.at, this.away);
  final Offset at;
  final double away;
  @override
  void paint(Canvas canvas, Size size) => _paintPen(canvas, at, away);
  @override
  bool shouldRepaint(_PenPainter old) => old.at != at || old.away != away;
}

/// One hole: a picture of torn paper, one of five kinds. Which one, and how it is turned,
/// comes from its place, so it is random but the same on every phone.
class _Hole extends StatelessWidget {
  const _Hole(this.size, this.reach, this.seed);

  /// 5, 10 or 15.
  final int size;
  final double reach;
  final int seed;
  @override
  Widget build(BuildContext context) {
    final random = Random(seed), kind = 1 + random.nextInt(5);
    return Transform.rotate(
      angle: random.nextDouble() * 2 * pi,
      child: Image.asset(
        'assets/images/holes/${kind}_$size.webp',
        width: reach * 2.5, height: reach * 2.5, filterQuality: FilterQuality.medium, excludeFromSemantics: true, gaplessPlayback: true,
      ),
    );
  }
}

void _paintPen(Canvas c, Offset tip, double far) {
  c.save();
  c..translate(tip.dx + 260 * far, tip.dy - 330 * far)..rotate(.62);
  // Its shadow leaves the paper as the pen does.
  c.drawRRect(RRect.fromLTRBR(-12 + 46 * far, -300, 22 + 46 * far, -20, const Radius.circular(16)), Paint()
    ..color = Colors.black.withValues(alpha: .32 * (1 - far * .6))
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12));
  Paint metal(List<Color> colors) => Paint()..shader = ui.Gradient.linear(const Offset(-20, 0), const Offset(20, 0), colors, const [0, .35, 1]);
  final gold = metal(const [Color(0xFF8A5F1E), Color(0xFFFFE9AE), Color(0xFF9A6B24)]), black = metal(const [Color(0xFF120D12), Color(0xFF5C515C), Color(0xFF0C080C)]);
  c.drawPath(Path()..moveTo(0, 6)..lineTo(-9, -44)..lineTo(9, -44)..close(), gold);
  c.drawLine(const Offset(0, 0), const Offset(0, -30), Paint()..color = const Color(0xFF5A3A10)..strokeWidth = 1.6);
  c.drawPath(Path()..moveTo(-10, -42)..lineTo(10, -42)..lineTo(16, -110)..lineTo(-16, -110)..close(), black);
  c.drawRect(const Rect.fromLTRB(-17, -122, 17, -108), gold);
  c.drawRRect(RRect.fromLTRBAndCorners(-18, -300, 18, -122, topLeft: const Radius.circular(16), topRight: const Radius.circular(16)), black);
  c.drawRect(const Rect.fromLTRB(-18, -204, 18, -196), gold);
  c.drawRRect(RRect.fromLTRBR(8, -286, 14, -212, const Radius.circular(3)), gold);
  c.restore();
}

/// Choosing how many marks a student loses. Gives the number, or null.
/// [lost] is what the holes of this lecture take off already.
Future<int?> askHole(BuildContext context, int lost) => showModalBottomSheet<int>(
  context: context, backgroundColor: card, isScrollControlled: true, showDragHandle: true,
  builder: (_) => _HoleSheet(mostHoles - lost),
);

class _HoleSheet extends StatefulWidget {
  const _HoleSheet(this.left);
  final int left;
  @override
  State<_HoleSheet> createState() => _HoleSheetState();
}

class _HoleSheetState extends State<_HoleSheet> {
  int? _points;
  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Make a hole', style: title(23)),
        const SizedBox(height: 6),
        Text(widget.left <= 0 ? 'All $mostHoles points of this lecture are gone. A hole without points is still possible.' : widget.left < mostHoles ? 'Up to ${widget.left} more points can go from this lecture.' : 'Choose the points to take off this lecture.', style: const TextStyle(fontSize: 15, height: 1.4, color: soft)),
        const SizedBox(height: 16),
        SizedBox(height: 76, child: _choice(0)),
        const SizedBox(height: 10),
        GridView.count(
          crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 1.9,
          children: [
            for (var n = 5; n <= mostHoles; n += 5)
              _choice(n),
          ],
        ),
        const SizedBox(height: 18),
        FilledButton(onPressed: _points == null ? null : () => Navigator.pop(context, _points), child: Text((_points ?? 0) == 0 ? 'Make the hole' : 'Take off $_points points')),
      ]),
    ),
  );

  /// One size of hole; 0 is a hole that takes nothing off.
  Widget _choice(int n) => Semantics(
    button: true, enabled: n <= widget.left, selected: _points == n, label: n == 0 ? 'No points off' : '$n points', excludeSemantics: true,
    child: GestureDetector(
      onTap: n > widget.left ? null : () => setState(() => _points = n),
      child: Opacity(opacity: n > widget.left ? .28 : 1, child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12), color: const Color(0xFFF8E6C8),
          border: Border.all(width: 3, color: _points == n ? const Color(0xFFD02A3A) : const Color(0xFFF8E6C8)),
        ),
        child: Column(children: [
          Expanded(child: Center(child: _Sample(n))),
          FittedBox(child: Text(n == 0 ? 'No points off' : '−$n', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: ink))),
          const SizedBox(height: 4),
        ]),
      )),
    ),
  );
}

class _Sample extends StatelessWidget {
  const _Sample(this.points);
  final int points;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(6),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(children: [for (final (i, h) in holesFor(points).indexed) _Hole(h, _reach(h) * .5, points * 31 + i * 7)]),
    ),
  );
}
