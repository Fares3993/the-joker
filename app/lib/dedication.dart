import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

// The dedication of the owner's book, word for word. It is content, so it stays in Arabic; its two fonts hold only what it needs.
const _thanks = ['كنت أكثر من معلم، بل ملهما ومرشدا.', 'نجاحي اليوم شهادة على إخلاصك', 'وأمل أن أكون جزءًا من الأثر الذي تركته في حياتي.'];
const _poem = [
  ('يا معلمًا زرَعتَ فينا الأملَ', 'وأضَأتَ بالعلم دربَنا الأجملَ'),
  ('أنتَ الذي حملَ الرسالةَ عزَّةً', 'وبنيتَ فينا الفكرَ والعقلَ السَّمْحا'),
  ('نهلتُ من علمِك يا بحرَ الكرم', 'فكنَّا كالغرس تحتَ ظلِّ العلمِ'),
  ('أنتَ النبراسُ في ظلمةِ الدروبْ', 'يا من جعلتَنا للمعرفة نجوبُ'),
  ('فالشكرُ لكَ معلِّمَ الأجيال', 'يا من تغرسُ في القلوبِ الوصال'),
  ('لولاك ما بلغَتِ العقولُ مداها', 'وما عرَف الفكرُ طريق سناها'),
];
const _photo = AssetImage('assets/images/teacher.webp');

/// The way to the dedication, on the student's first page.
class DedicationCard extends StatelessWidget {
  const DedicationCard({super.key});
  @override
  Widget build(BuildContext context) => Material(
    color: card, clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: Color(0xFF9C7440))),
    child: InkWell(
      onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const DedicationScreen())),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        child: Row(children: [
          Container(
            width: 58, height: 58, padding: const EdgeInsets.all(2),
            decoration: const BoxDecoration(shape: BoxShape.circle, color: gold),
            // Only the face: the drawing is made larger than the circle.
            child: const ClipOval(child: OverflowBox(
              maxWidth: 86, maxHeight: 164.5, alignment: Alignment(.42, -1),
              child: Image(image: _photo, width: 86, height: 164.5, fit: BoxFit.cover),
            )),
          ),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Dedication', style: title(20)),
            const SizedBox(height: 4),
            const Text('A word of thanks to a teacher', style: TextStyle(fontSize: 14, color: soft)),
          ])),
          const Icon(Icons.chevron_right, color: gold),
        ]),
      ),
    ),
  );
}

class DedicationScreen extends StatelessWidget {
  const DedicationScreen({super.key});

  static Widget _arabic(String text, {double size = 21, Color color = cream, bool bold = false}) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(text, textDirection: TextDirection.rtl, textAlign: TextAlign.center,
      style: TextStyle(fontFamily: 'Amiri', fontSize: size, height: 1.75, color: color, fontWeight: bold ? FontWeight.w700 : FontWeight.w400)),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SingleChildScrollView(
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 36),
      child: Column(children: [
        const StageTop('Dedication', back: true),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(children: [
            _arabic('إلى', size: 28, color: soft),
            const SizedBox(height: 4),
            const FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [
              _Leaf(), SizedBox(width: 14),
              Text('老虎老师', style: TextStyle(fontFamily: 'TigerSC', fontSize: 46, height: 1.25, letterSpacing: 4, color: gold)),
              SizedBox(width: 10), _Leaf(flip: true),
            ])),
            const _Line(),
            for (final l in _thanks) _arabic(l, size: 22),
            const SizedBox(height: 26),
            const _Portrait(),
            const SizedBox(height: 28),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
              width: double.infinity,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFF9C7440)),
                gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF3A1522), card]),
              ),
              child: Column(children: [
                for (final (i, (a, b)) in _poem.indexed) ...[
                  if (i > 0) const Padding(padding: EdgeInsets.symmetric(vertical: 9), child: _Gem()),
                  _arabic(a, size: 23, bold: true),
                  _arabic(b, size: 23, color: gold, bold: true),
                ],
              ]),
            ),
            const _Line(),
          ]),
        ),
      ]),
    ),
  );
}

/// The teacher in an arched gold frame, like a door on a stage.
class _Portrait extends StatelessWidget {
  const _Portrait();
  static BorderRadius _arch(double r) => BorderRadius.vertical(top: Radius.circular(r), bottom: const Radius.circular(12));
  @override
  Widget build(BuildContext context) {
    final w = min(230.0, MediaQuery.sizeOf(context).width * .62);
    return Semantics(
      image: true, label: 'Drawing of the teacher',
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          borderRadius: _arch(w / 2 + 9), border: Border.all(color: gold, width: 2.5),
          boxShadow: const [BoxShadow(color: Color(0x40F0C067), blurRadius: 40, spreadRadius: 2)], color: stage,
        ),
        child: ClipRRect(
          borderRadius: _arch(w / 2),
          child: Stack(children: [
            Image(image: _photo, width: w, height: w * 765 / 400, fit: BoxFit.cover),
            // The paper goes dark towards the edges, as the light of the stage does.
            const Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(
              gradient: RadialGradient(center: Alignment(.05, -.35), radius: 1.15, stops: [.5, 1], colors: [Color(0x00170B12), Color(0xB33A0F1C)]),
            ))),
          ]),
        ),
      ),
    );
  }
}

class _Gem extends StatelessWidget {
  const _Gem();
  @override
  Widget build(BuildContext context) => Transform.rotate(angle: pi / 4, child: Container(width: 6, height: 6, color: wineLine));
}

/// A line with a flower in the middle.
class _Line extends StatelessWidget {
  const _Line();
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 18),
    child: SizedBox(width: 250, height: 22, child: CustomPaint(painter: _LinePainter())),
  );
}

class _LinePainter extends CustomPainter {
  const _LinePainter();
  @override
  void paint(Canvas c, Size size) {
    final m = size.center(Offset.zero), fill = Paint()..color = gold;
    final line = Paint()..color = gold..style = PaintingStyle.stroke..strokeWidth = 1.4..strokeCap = StrokeCap.round;
    for (final s in [-1.0, 1.0]) {
      c
        ..save()
        ..translate(m.dx, m.dy)
        ..scale(s, 1)
        ..drawPath(Path()..moveTo(38, -.9)..lineTo(m.dx, 0)..lineTo(38, .9)..close(), fill)
        ..drawPath(Path()..moveTo(12, 2)..cubicTo(18, 10, 32, 8, 30, 0)..cubicTo(29, -5, 21, -5, 22, 1), line)
        ..drawCircle(const Offset(38, 0), 2.4, fill)
        ..restore();
    }
    for (var i = 0; i < 4; i++) {
      c
        ..save()
        ..translate(m.dx, m.dy)
        ..rotate(i * pi / 2)
        ..drawPath(Path()..moveTo(0, 0)..quadraticBezierTo(4.5, -5, 0, -11)..quadraticBezierTo(-4.5, -5, 0, 0), fill)
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) => false;
}

/// Leaves beside the name.
class _Leaf extends StatelessWidget {
  const _Leaf({this.flip = false});
  final bool flip;
  @override
  Widget build(BuildContext context) => Transform.flip(flipX: flip, child: const SizedBox(width: 38, height: 40, child: CustomPaint(painter: _LeafPainter())));
}

class _LeafPainter extends CustomPainter {
  const _LeafPainter();
  @override
  void paint(Canvas c, Size size) {
    final fill = Paint()..color = wineLine;
    // From its foot, next to the name, outwards.
    c.translate(size.width, size.height / 2);
    for (final (x, turn, long) in const [(-4.0, 0.0, 34.0), (-6.0, .75, 22.0), (-6.0, -.75, 22.0), (-13.0, .55, 20.0), (-13.0, -.55, 20.0)]) {
      c
        ..save()
        ..translate(x, 0)
        ..rotate(turn)
        ..drawPath(Path()..moveTo(0, 0)..quadraticBezierTo(-long * .45, -6, -long, 0)..quadraticBezierTo(-long * .45, 6, 0, 0), fill)
        ..restore();
    }
    c.drawCircle(const Offset(-1, 0), 2.2, fill);
  }

  @override
  bool shouldRepaint(_LeafPainter old) => false;
}
