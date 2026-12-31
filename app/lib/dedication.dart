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

  static Widget _arabic(String text, {required double size, required double height, Color color = cream, bool bold = false}) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(text, textDirection: TextDirection.rtl, textAlign: TextAlign.center,
      style: TextStyle(fontFamily: 'Amiri', fontSize: size, height: height, color: color, fontWeight: bold ? FontWeight.w700 : FontWeight.w400)),
  );

  // One screen without scrolling: drawn 390 wide, and made smaller where the phone is short.
  @override
  Widget build(BuildContext context) => MediaQuery.withNoTextScaling(child: DecoratedBox(
    decoration: const BoxDecoration(gradient: RadialGradient(center: Alignment(0, -.56), radius: 1.25, colors: [Color(0xFF5A1326), Color(0xFF250D18), stage], stops: [0, .62, 1])),
    child: SafeArea(bottom: false, child: LayoutBuilder(builder: (_, box) => FittedBox(child: SizedBox(
      width: 390, height: max(676, box.maxHeight * 390 / box.maxWidth),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          const _Medal(),
          Column(children: [
            _arabic('إلى', size: 20, height: 1.3, color: soft),
            const Text('老虎老师', style: TextStyle(fontFamily: 'TigerSC', fontSize: 44, height: 1.2, letterSpacing: 4, color: gold)),
          ]),
          Column(children: [for (final l in _thanks) _arabic(l, size: 18.5, height: 1.7)]),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 7),
            decoration: const BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: Color(0xFF9C7440)))),
            // A verse on each line, its first half on the right.
            child: Column(children: [
              for (final (a, b) in _poem) SizedBox(height: 34, child: Row(textDirection: TextDirection.rtl, children: [
                Expanded(child: Center(child: _arabic(a, size: 16, height: 1.7, bold: true))),
                const SizedBox(width: 14, child: Center(child: _Gem(5))),
                Expanded(child: Center(child: _arabic(b, size: 16, height: 1.7, color: gold, bold: true))),
              ])),
            ]),
          ),
        ]),
      ),
    )))),
  ));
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

/// The teacher on a gold medal, inside a wreath of laurel.
class _Medal extends StatelessWidget {
  const _Medal();
  @override
  Widget build(BuildContext context) => Semantics(
    image: true, label: 'Drawing of the teacher',
    child: SizedBox(width: 270, height: 252, child: Stack(alignment: Alignment.center, children: [
      const Positioned.fill(child: CustomPaint(painter: _WreathPainter())),
      ClipOval(child: SizedBox.square(
        dimension: 168,
        child: OverflowBox(maxWidth: 200, maxHeight: 383, alignment: const Alignment(-.12, -1), child: Image(image: _photo, width: 200, height: 383, fit: BoxFit.cover)),
      )),
      const Positioned(bottom: 0, child: _Gem(14)),
    ])),
  );
}

class _WreathPainter extends CustomPainter {
  const _WreathPainter();
  @override
  void paint(Canvas c, Size size) {
    c.translate(size.width / 2, size.height / 2);
    Paint shiny(Rect r) => Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFBE6AE), Color(0xFFB07A2B)]).createShader(r);
    final all = Rect.fromCircle(center: Offset.zero, radius: 95);
    c
      ..drawCircle(const Offset(0, 5), 95, Paint()..color = const Color(0x88000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12))
      ..drawCircle(Offset.zero, 95, shiny(all))
      ..drawCircle(Offset.zero, 90, Paint()..color = const Color(0xFF7A4D18))
      ..drawCircle(Offset.zero, 87, shiny(all));
    final leaf = shiny(const Rect.fromLTWH(0, -9, 24, 18));
    final pair = Path()
      ..moveTo(0, 0)..quadraticBezierTo(9, -9, 24, -7)..quadraticBezierTo(14, 3, 0, 0)
      ..moveTo(0, 0)..quadraticBezierTo(9, 9, 24, 9)..quadraticBezierTo(13, -2, 0, 0);
    // From the foot of the medal up on both sides, open at the top.
    for (final side in const [1.0, -1.0]) {
      for (var i = 0; i < 13; i++) {
        final a = (100 + i * 12.2) * pi / 180;
        c
          ..save()
          ..scale(side, 1)
          ..translate(cos(a) * 108, sin(a) * 108)
          ..rotate(a + pi / 2)
          ..drawPath(pair, leaf)
          ..restore();
      }
    }
  }

  @override
  bool shouldRepaint(_WreathPainter old) => false;
}

class _Gem extends StatelessWidget {
  const _Gem(this.size);
  final double size;
  @override
  Widget build(BuildContext context) => Transform.rotate(angle: pi / 4, child: Container(width: size, height: size, color: wineLine));
}
