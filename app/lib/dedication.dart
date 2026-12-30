import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'backend.dart';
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

/// A tab of the student's first page.
class DedicationTab extends StatelessWidget {
  const DedicationTab({super.key});

  static Widget _arabic(String text, {double size = 21, Color color = cream, bool bold = false}) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(text, textDirection: TextDirection.rtl, textAlign: TextAlign.center,
      style: TextStyle(fontFamily: 'Amiri', fontSize: size, height: 1.75, color: color, fontWeight: bold ? FontWeight.w700 : FontWeight.w400)),
  );

  // One screen without scrolling: drawn 372 wide, and made smaller where the phone is short.
  @override
  Widget build(BuildContext context) => MediaQuery.withNoTextScaling(child: Stack(fit: StackFit.expand, children: [
    Positioned(top: 0, left: 0, right: 0, child: Curtains(height: MediaQuery.paddingOf(context).top + 92)),
    SafeArea(bottom: false, child: Column(children: [
      SizedBox(height: 62, child: Center(child: Text('Dedication', style: title(25)))),
      Expanded(child: LayoutBuilder(builder: (_, box) => FittedBox(child: SizedBox(
        width: 372, height: max(600, box.maxHeight * 372 / box.maxWidth),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 16),
          child: Column(children: [
            _arabic('إلى', size: 23, color: soft),
            const Row(mainAxisSize: MainAxisSize.min, children: [
              _Leaf(), SizedBox(width: 14),
              Text('老虎老师', style: TextStyle(fontFamily: 'TigerSC', fontSize: 40, height: 1.2, letterSpacing: 4, color: gold)),
              SizedBox(width: 10), _Leaf(flip: true),
            ]),
            const _Line(),
            for (final l in _thanks) _arabic(l, size: 20),
            const SizedBox(height: 14),
            Expanded(child: Row(children: [
              const _Portrait(158),
              const SizedBox(width: 10),
              Expanded(child: Container(
                height: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFF9C7440)),
                  gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF3A1522), card]),
                ),
                // All verses in one size.
                child: FittedBox(child: Column(children: [
                  for (final (i, (a, b)) in _poem.indexed) ...[
                    if (i > 0) const Padding(padding: EdgeInsets.symmetric(vertical: 11), child: _Gem()),
                    _arabic(a, size: 23, bold: true),
                    _arabic(b, size: 23, color: gold, bold: true),
                  ],
                ])),
              )),
            ])),
          ]),
        ),
      )))),
    ])),
  ]));
}

/// The dedication by itself, once: after a student gets into the app for the first time.
/// It stays long enough to be read, then leaves; from the tenth second a button does the same.
class DedicationWelcome extends StatefulWidget {
  const DedicationWelcome({super.key});
  static const time = Duration(seconds: 25), least = Duration(seconds: 10);
  @override
  State<DedicationWelcome> createState() => _DedicationWelcomeState();
}

class _DedicationWelcomeState extends State<DedicationWelcome> with SingleTickerProviderStateMixin {
  // Keeps its real length on phones where animations are turned off.
  late final AnimationController _time = AnimationController(vsync: this, duration: DedicationWelcome.time, animationBehavior: AnimationBehavior.preserve)
    ..addListener(() { if (!_read && _time.value >= DedicationWelcome.least.inSeconds / DedicationWelcome.time.inSeconds) setState(() => _read = true); })
    ..addStatusListener((s) { if (s == AnimationStatus.completed) _leave(); });
  bool _read = false, _left = false;

  @override
  void initState() {
    super.initState();
    Device.stayAwake(true).ignore();
    _time.forward();
  }

  @override
  void dispose() {
    _time.dispose();
    Device.stayAwake(false).ignore();
    super.dispose();
  }

  void _leave() {
    if (_left || !mounted) return;
    _left = true;
    final route = ModalRoute.of(context)!;
    // An update may have opened on top of it.
    route.isCurrent ? Navigator.pop(context) : Navigator.removeRoute(context, route);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _read,
    child: Scaffold(body: Column(children: [
      const Expanded(child: DedicationTab()),
      SizedBox(height: 56, child: Center(child: _read
          ? TextButton(onPressed: _leave, child: const Text('Continue'))
          : SizedBox(width: 180, child: AnimatedBuilder(animation: _time, builder: (_, _) => ExcludeSemantics(child: LinearProgressIndicator(
              value: (_time.value * DedicationWelcome.time.inSeconds / DedicationWelcome.least.inSeconds).clamp(0, 1),
              minHeight: 4, borderRadius: BorderRadius.circular(2), color: gold, backgroundColor: cardLine)))),
      )),
      SizedBox(height: MediaQuery.paddingOf(context).bottom + 10),
    ])),
  );
}

/// The teacher in an arched gold frame, like a door on a stage.
class _Portrait extends StatelessWidget {
  const _Portrait(this.width);
  final double width;
  static BorderRadius _arch(double r) => BorderRadius.vertical(top: Radius.circular(r), bottom: const Radius.circular(12));
  @override
  Widget build(BuildContext context) {
    final w = width - 17; // without the frame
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
    padding: EdgeInsets.symmetric(vertical: 8),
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
