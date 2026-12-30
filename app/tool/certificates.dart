// Draws the five ideas for the certificate of a level. Needs Great Vibes (Google Fonts) as build/GreatVibes.ttf: flutter test --update-goldens tool/certificates.dart
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:the_joker/opening.dart';
import 'package:the_joker/theme.dart';

const name = 'Omar Ahmed Hassan', levelNo = 'Level 1', levelName = 'Roots', points = '92', date = '30 December 2026', teacher = 'Moustafa Abu El-Majd';
const W = 1414.0, H = 1000.0;
const goldFill = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFBE7B0), Color(0xFFE0AC4C), Color(0xFFB57E2C)]);

Widget golden(Widget w, [Gradient g = goldFill]) => ShaderMask(blendMode: BlendMode.srcIn, shaderCallback: g.createShader, child: w);
Widget t(String s, double size, Color c, {String f = 'Plex', double sp = 0, FontWeight w = FontWeight.w400, double h = 1.25, TextAlign a = TextAlign.center}) =>
    Text(s, textAlign: a, style: TextStyle(fontFamily: f, fontSize: size, color: c, letterSpacing: sp, fontWeight: w, height: h));
Widget paint(void Function(Canvas, Size) f) => Positioned.fill(child: CustomPaint(painter: P(f)));

class P extends CustomPainter {
  P(this.f);
  final void Function(Canvas, Size) f;
  @override
  void paint(Canvas c, Size s) => f(c, s);
  @override
  bool shouldRepaint(P old) => true;
}

Widget signs(Color text, Color faint, Color line, {double gap = 330, MainAxisAlignment at = MainAxisAlignment.center}) {
  Widget one(Widget top, String under) => SizedBox(width: 290, child: Column(children: [
    SizedBox(height: 62, child: Center(child: FittedBox(child: top))), Container(height: 1.5, color: line), const SizedBox(height: 9), t(under, 19, faint, sp: 1),
  ]));
  return Row(mainAxisAlignment: at, children: [one(t(date, 27, text, w: FontWeight.w500), 'Date'), SizedBox(width: gap), one(t(teacher, 40, text, f: 'Vibes', h: 1.1), 'Teacher')]);
}

/// A star-edged medal with the hat.
void medal(Canvas c, Offset o, double r, Color a, Color b, {Color ribbon = wine}) {
  for (final s in [-1.0, 1.0]) {
    c..save()..translate(o.dx, o.dy)..rotate(s * .32);
    c.drawPath(Path()..moveTo(-r * .34, 0)..lineTo(r * .34, 0)..lineTo(r * .34, r * 1.95)..lineTo(0, r * 1.62)..lineTo(-r * .34, r * 1.95)..close(), Paint()..color = s < 0 ? ribbon : Color.lerp(ribbon, Colors.black, .18)!);
    c.restore();
  }
  final star = Path();
  for (var i = 0; i < 48; i++) {
    final q = i * pi / 24, d = i.isEven ? r : r * .9;
    i == 0 ? star.moveTo(o.dx + d * cos(q), o.dy + d * sin(q)) : star.lineTo(o.dx + d * cos(q), o.dy + d * sin(q));
  }
  star.close();
  final box = Rect.fromCircle(center: o, radius: r);
  c
    ..drawCircle(o + const Offset(0, 5), r, Paint()..color = const Color(0x77000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9))
    ..drawPath(star, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [a, b, a, b]).createShader(box))
    ..drawCircle(o, r * .74, Paint()..color = const Color(0xFF6B0F20))
    ..drawCircle(o, r * .74, Paint()..color = a..style = PaintingStyle.stroke..strokeWidth = r * .05);
  c..save()..translate(o.dx - r * .5, o.dy - r * .4);
  const HatPainter().paint(c, Size(r, r * .75));
  c.restore();
}

/// A curl of leaves for a corner, from the corner inwards.
void corner(Canvas c, Offset o, double sx, double sy, double s, Color color) {
  c..save()..translate(o.dx, o.dy)..scale(sx * s, sy * s);
  final pen = Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 4..strokeCap = StrokeCap.round, fill = Paint()..color = color;
  for (final flip in [false, true]) {
    c.save();
    if (flip) c.transform(Float64List.fromList([0, 1, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]));
    c
      ..drawPath(Path()..moveTo(6, 6)..cubicTo(60, -2, 120, 10, 128, 44)..cubicTo(132, 70, 98, 76, 94, 54)..cubicTo(92, 42, 106, 38, 110, 48), pen)
      ..drawPath(Path()..moveTo(70, 8)..cubicTo(130, -6, 190, 2, 214, 22)..cubicTo(222, 34, 202, 40, 200, 28), pen..strokeWidth = 3)
      ..drawPath(Path()..moveTo(210, 6)..lineTo(262, 3)..lineTo(210, 0)..close(), fill);
    for (final (x, y, q, l) in const [(44.0, 6.0, .9, 34.0), (88.0, 10.0, .75, 30.0), (150.0, 2.0, .6, 26.0), (128.0, 40.0, -.4, 24.0), (112.0, 18.0, 1.5, 22.0)]) {
      c..save()..translate(x, y)..rotate(q)..drawPath(Path()..moveTo(0, 0)..quadraticBezierTo(l * .5, -l * .34, l, 0)..quadraticBezierTo(l * .5, l * .34, 0, 0), fill)..restore();
    }
    pen.strokeWidth = 4;
    c.restore();
  }
  c..drawCircle(const Offset(8, 8), 9, fill)..restore();
}

void rule(Canvas c, Offset m, double half, Color color) {
  final f = Paint()..color = color;
  for (final s in [-1.0, 1.0]) {
    c.drawPath(Path()..moveTo(m.dx + s * 22, m.dy - 1.6)..lineTo(m.dx + s * half, m.dy)..lineTo(m.dx + s * 22, m.dy + 1.6)..close(), f);
    c.drawCircle(m + Offset(s * 26, 0), 4, f);
  }
  c..save()..translate(m.dx, m.dy)..rotate(pi / 4)..drawRect(Rect.fromCenter(center: Offset.zero, width: 14, height: 14), f)..restore();
}

/// 1. The stage of the app.
Widget stageOne() => Stack(children: [
  paint((c, s) {
    final all = Offset.zero & s;
    c.drawRect(all, Paint()..shader = const RadialGradient(center: Alignment(0, -.1), radius: .85, colors: [Color(0xFF4A1526), Color(0xFF210C15), Color(0xFF12070C)]).createShader(all));
    for (final (x, q) in [(420.0, .16), (994.0, -.16), (707.0, 0.0)]) {
      c..save()..translate(x, 0)..rotate(-q);
      final beam = Path()..moveTo(-26, 0)..lineTo(26, 0)..lineTo(230, 1050)..lineTo(-230, 1050)..close();
      c..drawPath(beam, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x30FFE9B0), Color(0x00FFE9B0)]).createShader(const Rect.fromLTWH(-230, 0, 460, 1000)))..restore();
    }
    final floor = Rect.fromLTWH(0, 900, W, 100);
    c.drawRect(floor, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF6A3A20), Color(0xFF2A130A)]).createShader(floor));
    for (var i = -12; i <= 12; i++) {
      c.drawLine(Offset(W / 2 + i * 70, 900), Offset(W / 2 + i * 105, 1000), Paint()..color = const Color(0x55140603)..strokeWidth = 3);
    }
    c.drawLine(const Offset(0, 900), const Offset(W, 900), Paint()..color = gold..strokeWidth = 3);
    for (final r in [false, true]) {
      c..save()..translate(r ? W - 175 : 0, 0);
      DrapePainter(right: r, folds: 5).paint(c, const Size(175, 1000));
      c.restore();
    }
    const ValancePainter(bows: 7).paint(c, const Size(W, 170));
  }),
  Positioned.fill(top: 168, child: Column(children: [
    const Hat(width: 122), const SizedBox(height: 12),
    golden(t('CERTIFICATE', 86, Colors.white, f: 'Cinzel', sp: 12, w: FontWeight.w700, h: 1)),
    const SizedBox(height: 10), t('OF ACHIEVEMENT', 25, cream, sp: 9), const SizedBox(height: 28),
    t('This certificate is proudly given to', 25, soft), 
    SizedBox(height: 124, width: 940, child: FittedBox(fit: BoxFit.scaleDown, child: golden(Padding(padding: const EdgeInsets.symmetric(horizontal: 30), child: t(name, 96, Colors.white, f: 'Vibes', h: 1.3))))),
    t('for finishing $levelNo, $levelName, with $points points.', 28, cream, w: FontWeight.w500),
  ])),
  Positioned(left: 0, right: 0, bottom: 112, child: signs(cream, soft, gold, gap: 250)),
  paint((c, s) => medal(c, const Offset(W / 2, 800), 62, const Color(0xFFFBE7B0), const Color(0xFFC48D36))),
]);

/// 2. Old paper, as in the book.
Widget book() => Stack(children: [
  paint((c, s) {
    const dark = Color(0xFF3B1D0E);
    final all = Offset.zero & s, r = Random(4);
    c.drawRect(all, Paint()..shader = const RadialGradient(radius: .95, colors: [Color(0xFFF9E8BE), Color(0xFFEFD08C), Color(0xFFC8923F), Color(0xFF7A4715)], stops: [0, .55, .86, 1]).createShader(all));
    for (var i = 0; i < 5200; i++) {
      c.drawCircle(Offset(r.nextDouble() * W, r.nextDouble() * H), .5 + r.nextDouble() * 1.5, Paint()..color = (r.nextBool() ? const Color(0xFF7A4715) : Colors.white).withValues(alpha: .03 + r.nextDouble() * .1));
    }
    for (var i = 0; i < 90; i++) {
      final o = Offset(r.nextDouble() * W, r.nextDouble() * H);
      c.drawCircle(o, 20 + r.nextDouble() * 70, Paint()..color = const Color(0xFF9A6424).withValues(alpha: .035)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18));
    }
    final pen = Paint()..color = dark..style = PaintingStyle.stroke;
    c..drawRect(all.deflate(38), pen..strokeWidth = 5)..drawRect(all.deflate(50), pen..strokeWidth = 1.6);
    for (final (x, y) in [(1.0, 1.0), (-1.0, 1.0), (1.0, -1.0), (-1.0, -1.0)]) {
      corner(c, Offset(x > 0 ? 62 : W - 62, y > 0 ? 62 : H - 62), x, y, 1.05, dark);
    }
    rule(c, const Offset(W / 2, 292), 330, const Color(0xFF7D1428));
    rule(c, const Offset(W / 2, 528), 380, dark);
  }),
  Positioned.fill(top: 100, child: Column(children: [
    t('Certificate', 118, const Color(0xFF6B0F20), f: 'Cinzel', w: FontWeight.w700, h: 1),
    const SizedBox(height: 10), t('The Joker  ·  Fluent Future', 25, const Color(0xFF5A3216), sp: 3, w: FontWeight.w500), const SizedBox(height: 62),
    t('This is to say that', 27, const Color(0xFF4A2A12)),
    SizedBox(height: 146, width: 1040, child: FittedBox(fit: BoxFit.scaleDown, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 30), child: t(name, 108, const Color(0xFF2B1308), f: 'Vibes', h: 1.3)))),
    const SizedBox(height: 62),
    t('has finished', 27, const Color(0xFF4A2A12)), const SizedBox(height: 4),
    t('$levelNo: $levelName', 52, const Color(0xFF6B0F20), f: 'Cinzel', w: FontWeight.w700),
    t('with $points points', 27, const Color(0xFF4A2A12)),
  ])),
  Positioned(left: 0, right: 0, bottom: 92, child: signs(const Color(0xFF2B1308), const Color(0xFF5A3216), const Color(0xFF5A3216), gap: 290)),
  paint((c, s) {
    // Red wax.
    const o = Offset(W / 2, 838);
    final wax = Path();
    for (var i = 0; i <= 60; i++) {
      final q = i * pi / 30, d = 78 + 6 * sin(q * 5) + 4 * sin(q * 3 + 1);
      i == 0 ? wax.moveTo(o.dx + d * cos(q), o.dy + d * sin(q)) : wax.lineTo(o.dx + d * cos(q), o.dy + d * sin(q));
    }
    c
      ..drawShadow(wax, Colors.black, 8, false)
      ..drawPath(wax, Paint()..shader = const RadialGradient(center: Alignment(-.4, -.5), radius: 1.1, colors: [Color(0xFFD8364A), Color(0xFF9C1326), Color(0xFF5E0815)]).createShader(Rect.fromCircle(center: o, radius: 84)))
      ..drawCircle(o, 56, Paint()..color = const Color(0x55400008)..style = PaintingStyle.stroke..strokeWidth = 5)
      ..drawCircle(o + const Offset(1.5, 2), 56, Paint()..color = const Color(0x44FFB0B0)..style = PaintingStyle.stroke..strokeWidth = 2);
    c.saveLayer(Rect.fromCircle(center: o, radius: 60), Paint()..colorFilter = const ColorFilter.mode(Color(0xFFF0A0A0), BlendMode.srcIn)..color = const Color(0x99FFFFFF));
    c.translate(o.dx - 40, o.dy - 32);
    const HatPainter().paint(c, const Size(80, 60));
    c.restore();
  }),
]);

/// 3. White and modern.
Widget modern() => Stack(children: [
  paint((c, s) {
    c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFFFCF8F1));
    void poly(List<Offset> p, Gradient g) { final path = Path()..addPolygon(p, true); c..drawShadow(path, Colors.black, 6, false)..drawPath(path, Paint()..shader = g.createShader(path.getBounds())); }
    const red = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFA31A34), Color(0xFF560C1B)]);
    const night = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF3A1A27), Color(0xFF170B12)]);
    poly(const [Offset(W, 0), Offset(W, 620), Offset(960, 0)], goldFill);
    poly(const [Offset(W, 0), Offset(W, 585), Offset(985, 0)], red);
    poly(const [Offset(W, 0), Offset(W, 300), Offset(1130, 0)], night);
    poly(const [Offset(W, H), Offset(1010, H), Offset(W, 560)], goldFill);
    poly(const [Offset(W, H), Offset(1040, H), Offset(W, 592)], night);
    poly(const [Offset(0, H), Offset(0, 880), Offset(300, H)], goldFill);
    poly(const [Offset(0, H), Offset(0, 900), Offset(250, H)], red);
    medal(c, const Offset(1172, 470), 112, const Color(0xFFFBE7B0), const Color(0xFFC48D36));
  }),
  Positioned(left: 110, top: 92, width: 860, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const Row(mainAxisSize: MainAxisSize.min, children: [Hat(width: 78), SizedBox(width: 16), Text('THE JOKER', style: TextStyle(fontFamily: 'Cinzel', fontSize: 30, letterSpacing: 4, fontWeight: FontWeight.w700, color: Color(0xFF3A1A27)))]),
    const SizedBox(height: 50),
    t('CERTIFICATE', 92, wine, w: FontWeight.w700, sp: 3, h: 1), t('OF ACHIEVEMENT', 32, const Color(0xFF3A1A27), sp: 11, w: FontWeight.w500, h: 1.5),
    const SizedBox(height: 44),
    t('Presented to', 26, const Color(0xFF7A6660)),
    SizedBox(height: 118, child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: t(name, 82, const Color(0xFF1D1204), f: 'Cinzel', w: FontWeight.w700))),
    Container(width: 560, height: 4, decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFFC48D36), Color(0xFFFBE7B0)]))),
    const SizedBox(height: 26),
    Text.rich(const TextSpan(text: 'for finishing ', children: [TextSpan(text: '$levelNo: $levelName', style: TextStyle(fontWeight: FontWeight.w700, color: wine)), TextSpan(text: '\nwith '), TextSpan(text: '$points points', style: TextStyle(fontWeight: FontWeight.w700, color: wine)), TextSpan(text: '.')]), style: const TextStyle(fontFamily: 'Plex', fontSize: 30, height: 1.5, color: Color(0xFF3A1A27))),
  ])),
  Positioned(left: 110, bottom: 98, child: Padding(padding: const EdgeInsets.only(left: 0), child: signs(const Color(0xFF1D1204), const Color(0xFF7A6660), const Color(0xFFC48D36), gap: 80, at: MainAxisAlignment.start))),
]);

/// 4. A playing card.
Widget cardOne() {
  Widget index() => const Column(mainAxisSize: MainAxisSize.min, children: [Text('J', style: TextStyle(fontFamily: 'Cinzel', fontSize: 76, height: 1, fontWeight: FontWeight.w700, color: wine)), SizedBox(height: 6), Hat(width: 66)]);
  return Stack(children: [
    paint((c, s) {
      c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFF170B12));
      const w = 101.0, h = 125.0;
      for (var y = -1; y < 17; y++) {
        for (var x = -1; x < 16; x++) {
          final o = Offset(x * w + (y.isOdd ? w / 2 : 0), y * h / 2);
          c.drawPath(Path()..addPolygon([o + const Offset(0, -h / 2), o + const Offset(w / 2, 0), o + const Offset(0, h / 2), o + const Offset(-w / 2, 0)], true), Paint()..color = y.isOdd ? const Color(0xFF8E1529) : const Color(0xFF24111A));
        }
      }
      for (var y = 0; y < 17; y++) {
        for (var x = 0; x < 16; x++) {
          c.drawCircle(Offset(x * w + (y.isOdd ? w / 2 : 0), y * h / 2 + h / 2), 5, Paint()..color = gold);
        }
      }
      final card = RRect.fromLTRBR(92, 78, W - 92, H - 78, const Radius.circular(46));
      c
        ..drawShadow(Path()..addRRect(card), Colors.black, 18, false)
        ..drawRRect(card, Paint()..shader = const RadialGradient(radius: .9, colors: [Color(0xFFFFFBF0), Color(0xFFF6E6C4)]).createShader(card.outerRect))
        ..drawRRect(card, Paint()..shader = goldFill.createShader(card.outerRect)..style = PaintingStyle.stroke..strokeWidth = 8)
        ..drawRRect(card.deflate(22), Paint()..color = wine..style = PaintingStyle.stroke..strokeWidth = 2);
      rule(c, const Offset(W / 2, 334), 260, const Color(0xFFC48D36));
    }),
    Positioned(left: 146, top: 128, child: index()),
    Positioned(right: 146, bottom: 128, child: RotatedBox(quarterTurns: 2, child: index())),
    Positioned.fill(top: 132, child: Column(children: [
      const Hat(width: 128), const SizedBox(height: 14),
      t('Certificate', 74, wine, f: 'Cinzel', w: FontWeight.w700, h: 1), const SizedBox(height: 56),
      t('The winning card goes to', 27, const Color(0xFF6A4A3A)),
      SizedBox(height: 136, width: 940, child: FittedBox(fit: BoxFit.scaleDown, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 30), child: t(name, 100, const Color(0xFF1D1204), f: 'Vibes', h: 1.3)))),
      t('for finishing $levelNo', 27, const Color(0xFF6A4A3A)), const SizedBox(height: 14),
      Container(padding: const EdgeInsets.symmetric(horizontal: 42, vertical: 12), decoration: BoxDecoration(color: wine, borderRadius: BorderRadius.circular(40), border: Border.all(color: const Color(0xFFC48D36), width: 3)),
        child: t('$levelName  ·  $points points', 36, gold, f: 'Cinzel', w: FontWeight.w700)),
    ])),
    Positioned(left: 0, right: 0, bottom: 134, child: signs(const Color(0xFF1D1204), const Color(0xFF6A4A3A), const Color(0xFFC48D36), gap: 110)),
  ]);
}

/// 5. The picture of the level.
Widget picture() => Stack(children: [
  paint((c, s) {
    final all = Offset.zero & s;
    c.drawRect(all, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF32131F), Color(0xFF170B12)]).createShader(all));
    c..drawRect(all.deflate(30), Paint()..color = gold..style = PaintingStyle.stroke..strokeWidth = 3)..drawRect(all.deflate(40), Paint()..color = const Color(0x66F0C067)..style = PaintingStyle.stroke..strokeWidth = 1.2);
    for (final (x, y) in [(-1.0, 1.0), (-1.0, -1.0)]) {
      corner(c, Offset(W - 52, y > 0 ? 52 : H - 52), x, y, .8, gold);
    }
    rule(c, const Offset(973, 312), 270, gold);
  }),
  Positioned(left: 88, top: 88, bottom: 88, width: 430, child: Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(border: Border.all(color: gold, width: 4), borderRadius: const BorderRadius.vertical(top: Radius.circular(215), bottom: Radius.circular(20)), boxShadow: const [BoxShadow(color: Color(0x50F0C067), blurRadius: 50)], color: stage),
    child: ClipRRect(borderRadius: const BorderRadius.vertical(top: Radius.circular(200), bottom: Radius.circular(12)), child: Stack(fit: StackFit.expand, children: [
      Image.asset('assets/images/levels/roots.webp', fit: BoxFit.cover),
      const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00170B12), Color(0xE6170B12)], stops: [.6, .95]))),
      Positioned(left: 0, right: 0, bottom: 34, child: Column(children: [t(levelNo, 30, gold, w: FontWeight.w600, sp: 2), t(levelName, 66, cream, f: 'Cinzel', w: FontWeight.w700)])),
    ])),
  )),
  Positioned(left: 560, right: 88, top: 128, child: Column(children: [
    golden(t('CERTIFICATE', 76, Colors.white, f: 'Cinzel', sp: 8, w: FontWeight.w700, h: 1)), const SizedBox(height: 14),
    t('THE JOKER  ·  FLUENT FUTURE', 22, soft, sp: 5), const SizedBox(height: 110),
    t('Congratulations to', 26, soft),
    SizedBox(height: 132, child: FittedBox(fit: BoxFit.scaleDown, child: golden(Padding(padding: const EdgeInsets.symmetric(horizontal: 30), child: t(name, 98, Colors.white, f: 'Vibes', h: 1.3))))),
    t('for finishing this level with', 26, soft), const SizedBox(height: 12),
    Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [golden(t(points, 84, Colors.white, f: 'Cinzel', w: FontWeight.w700, h: 1)), const SizedBox(width: 16), t('points', 34, cream)]),
  ])),
  Positioned(left: 560, right: 88, bottom: 104, child: signs(cream, soft, gold, gap: 90)),
]);

void main() {
  setUpAll(() async {
    for (final (f, p) in [('Cinzel', 'assets/fonts/Cinzel.ttf'), ('Plex', 'assets/fonts/PlexVar.ttf'), ('Vibes', 'build/GreatVibes.ttf')]) {
      await (FontLoader(f)..addFont(Future.value(ByteData.sublistView(File(p).readAsBytesSync())))).load();
    }
  });
  for (final (i, w) in [stageOne, book, modern, cardOne, picture].indexed) {
    testWidgets('certificate ${i + 1}', (tester) async {
      tester.view..physicalSize = const Size(W, H)..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: jokerTheme(), home: Material(child: SizedBox(width: W, height: H, child: w()))));
      await tester.runAsync(() async { for (final e in find.byType(Image).evaluate()) { await precacheImage((e.widget as Image).image, e); } });
      await tester.pump();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('../build/certificate-${i + 1}.png'));
    });
  }
}
