import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'cartoon.dart';
import 'theme.dart';

/// The parts of a lecture, each with a picture of what happens in it.
enum Skill {
  conversation('Conversation', 'Take a part and talk', [Color(0xFF123F55), Color(0xFF2F8C93)]),
  performance('Performance', 'Choose your lines and sing', [Color(0xFF3A0F4A), Color(0xFFA62A63)]),
  joker('The Joker', 'Tap a card and hear it', [Color(0xFF5A1010), Color(0xFFC9632B)]),
  rush('Joker Rush', 'Say the meaning in 3 seconds', [Color(0xFF14235A), Color(0xFF3F6FC4)]),
  puzzle('Puzzle', 'Collect the hidden words', [Color(0xFF1D3B2A), Color(0xFF5E9A56)]);

  const Skill(this.label, this.about, this.colors);
  final String label, about;
  final List<Color> colors;
}

/// The way into one part of a lecture.
class SkillCard extends StatelessWidget {
  const SkillCard(this.skill, {super.key, required this.height, required this.onTap});
  final Skill skill;
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Material(
      color: card, clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: gold, width: 1.5)),
      child: InkWell(
        onTap: onTap,
        child: LayoutBuilder(
          builder: (_, box) => Stack(children: [
            // The picture fills the right side and melts into the card.
            Positioned(
              top: 0, bottom: 0, right: 0, width: box.maxWidth * .54,
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (r) => const LinearGradient(colors: [Colors.transparent, Colors.black], stops: [0, .3]).createShader(r),
                child: RepaintBoundary(child: CustomPaint(painter: SkillPainter(skill))),
              ),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: height),
              child: Padding(
                padding: EdgeInsets.fromLTRB(18, 14, box.maxWidth * .485, 14),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(skill.label, style: title(23, cream))),
                  const SizedBox(height: 6),
                  Text(skill.about, style: const TextStyle(fontSize: 14.5, height: 1.4, color: soft)),
                ]),
              ),
            ),
          ]),
        ),
      ),
    ),
  );
}

/// Drawn on 240 x 160. On a high card the left third is cut off, so nothing important is there.
class SkillPainter extends CustomPainter {
  const SkillPainter(this.skill);
  final Skill skill;

  static Paint _fill(Color c) => Paint()..color = c;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    canvas
      ..clipRect(all)
      ..drawRect(all, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: skill.colors).createShader(all));
    final s = max(size.height / 160, size.width / 240);
    canvas
      ..translate(size.width - 240 * s, size.height - 160 * s)
      ..scale(s);
    switch (skill) {
      case Skill.conversation:
        _conversation(canvas);
      case Skill.performance:
        _performance(canvas);
      case Skill.joker:
        _joker(canvas);
      case Skill.rush:
        _rush(canvas);
      case Skill.puzzle:
        _puzzle(canvas);
    }
  }

  /// A stopwatch in a hurry, wearing the hat.
  void _rush(Canvas c) {
    c
      ..translate(166, 156)
      ..scale(.84)
      ..translate(-166, -146);
    const o = Offset(166, 96);
    c.drawCircle(o, 74, _fill(const Color(0x33FFE9B8)));
    for (final (y, long) in [(70.0, 26.0), (92.0, 40.0), (114.0, 30.0)]) {
      c.drawLine(Offset(112 - long, y), Offset(112, y), Paint()..color = cream.withValues(alpha: .75)..strokeWidth = 5..strokeCap = StrokeCap.round);
    }
    c
      ..drawCircle(o + const Offset(0, 4), 46, _fill(const Color(0x55000000)))
      ..drawCircle(o, 46, _fill(gold))
      ..drawCircle(o, 38, _fill(cream))
      // The three seconds that are left.
      ..drawArc(Rect.fromCircle(center: o, radius: 32), -pi / 2, pi * 1.35, true, _fill(const Color(0x40D9354B)));
    for (var i = 0; i < 12; i++) {
      final d = Offset(cos(i * pi / 6), sin(i * pi / 6));
      c.drawLine(o + d * 31, o + d * 35, Paint()..color = wine..strokeWidth = 2.4..strokeCap = StrokeCap.round);
    }
    final three = TextPainter(text: const TextSpan(text: '3', style: TextStyle(fontFamily: serif, fontSize: 40, height: 1, fontWeight: FontWeight.w700, color: wine)), textDirection: TextDirection.ltr)..layout();
    three.paint(c, o - Offset(three.width / 2, three.height / 2));
    three.dispose();
    c
      ..save()
      ..translate(132, 6)
      ..scale(.34);
    const HatPainter().paint(c, const Size(200, 150));
    c.restore();
  }

  void _puzzle(Canvas c) {
    c.drawCircle(const Offset(160, 84), 70, _fill(const Color(0x33FFE9B8)));
    const rows = ['KWGO', 'PLAY', 'EBUS'];
    for (var y = 0; y < 3; y++) {
      for (var x = 0; x < 4; x++) {
        final on = y == 1, r = RRect.fromRectAndRadius(Rect.fromLTWH(92 + x * 34, 30 + y * 34 - (on ? 3 : 0), 30, 30), const Radius.circular(7));
        c
          ..drawRRect(r.shift(const Offset(0, 3)), _fill(const Color(0x55000000)))
          ..drawRRect(r, _fill(on ? gold : cream));
        final t = TextPainter(text: TextSpan(text: rows[y][x], style: TextStyle(fontFamily: 'Plex', fontSize: 19, height: 1, fontWeight: FontWeight.w700, color: on ? ink : wine)), textDirection: TextDirection.ltr)..layout();
        t.paint(c, r.center - Offset(t.width / 2, t.height / 2));
        t.dispose();
      }
    }
    // The magnifying glass of the book's page.
    c
      ..drawLine(const Offset(205, 122), const Offset(224, 143), Paint()..color = const Color(0xFF6B3A1E)..strokeWidth = 10..strokeCap = StrokeCap.round)
      ..drawCircle(const Offset(188, 104), 24, _fill(const Color(0x40FFFFFF)))
      ..drawCircle(const Offset(188, 104), 24, Paint()..color = const Color(0xFFE8D9B0)..style = PaintingStyle.stroke..strokeWidth = 5)
      ..drawArc(Rect.fromCircle(center: const Offset(188, 104), radius: 16), 3.4, 1.1, false, Paint()..color = const Color(0xCCFFFFFF)..style = PaintingStyle.stroke..strokeWidth = 4..strokeCap = StrokeCap.round);
  }

  void _conversation(Canvas c) {
    c.drawCircle(const Offset(164, 96), 72, _fill(const Color(0x33FFE9B8)));
    for (final (x, look, turn, size) in [(126.0, 0, 1.0, .31), (201.0, 1, -1.0, .31)]) {
      c
        ..save()
        ..translate(x, 132)
        ..scale(turn * size, size);
      paintPerson(c, looks[look], open: look == 0 ? .5 : 0, talk: look == 0 ? 1 : 0);
      c.restore();
    }
    _bubble(c, const Rect.fromLTWH(102, 20, 60, 36), 124, cream, wine, 2);
    _bubble(c, const Rect.fromLTWH(174, 28, 52, 30), 202, gold, ink, 0);
  }

  /// Something said: [lines] of writing, or three dots when there are none.
  void _bubble(Canvas c, Rect r, double tail, Color color, Color text, int lines) {
    final shape = Path()..addRRect(RRect.fromRectAndRadius(r, const Radius.circular(12)));
    final point = Path()..moveTo(tail - 7, r.bottom - 2)..lineTo(tail + 1, r.bottom + 11)..lineTo(tail + 8, r.bottom - 2)..close();
    final whole = Path.combine(PathOperation.union, shape, point);
    c
      ..drawShadow(whole, Colors.black, 3, false)
      ..drawPath(whole, _fill(color));
    final pen = Paint()..color = text..strokeWidth = 4..strokeCap = StrokeCap.round;
    for (var i = 0; i < lines; i++) {
      c.drawLine(Offset(r.left + 13, r.top + 12 + i * 12), Offset(r.right - 13 - i * 14, r.top + 12 + i * 12), pen);
    }
    for (var i = -1; lines == 0 && i <= 1; i++) {
      c.drawCircle(Offset(r.center.dx + i * 12, r.center.dy), 3.4, _fill(text));
    }
  }

  void _performance(Canvas c) {
    c.translate(18, 0);
    // Two lights on one microphone.
    for (final (x, color) in [(66.0, 0x55FFE3A0), (226.0, 0x55FF9EC4)]) {
      final light = Path()..moveTo(x - 5, -6)..lineTo(x + 5, -6)..lineTo(190, 140)..lineTo(106, 140)..close();
      c.drawPath(light, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(color), Color(color).withValues(alpha: .08)]).createShader(const Rect.fromLTWH(0, 0, 240, 145)));
    }
    c
      ..drawRect(const Rect.fromLTWH(-200, 136, 640, 60), _fill(const Color(0xFF2B0B2E)))
      ..drawRect(const Rect.fromLTWH(-200, 136, 640, 2), _fill(gold.withValues(alpha: .7)))
      ..drawOval(const Rect.fromLTWH(98, 131, 100, 18), _fill(const Color(0x88FFE3A0)));
    // Its stand and head.
    final steel = Paint()..color = const Color(0xFFE9DFE8)..strokeWidth = 5..strokeCap = StrokeCap.round;
    c
      ..drawLine(const Offset(148, 84), const Offset(148, 138), steel)
      ..drawOval(const Rect.fromLTWH(124, 134, 48, 10), _fill(const Color(0xFFB9A7BA)));
    final head = RRect.fromRectAndRadius(const Rect.fromLTWH(126, 22, 44, 64), const Radius.circular(22));
    c
      ..save()
      ..translate(148, 86)
      ..rotate(-.1)
      ..translate(-148, -86)
      ..drawRRect(head.inflate(3), _fill(const Color(0xFF6B4A22)))
      ..drawRRect(head, Paint()..shader = const LinearGradient(colors: [Color(0xFFB9812F), Color(0xFFFFE7AC), Color(0xFFC48A35)]).createShader(head.outerRect));
    final grille = Paint()..color = const Color(0xFF6B4A22)..strokeWidth = 3;
    c
      ..save()
      ..clipRRect(head);
    for (var y = 30.0; y < 80; y += 8) {
      if ((y - 54).abs() > 5) c.drawLine(Offset(126, y), Offset(170, y), grille);
    }
    c
      ..drawRect(const Rect.fromLTWH(126, 49, 44, 10), _fill(const Color(0xFFD9354B)))
      ..drawRect(const Rect.fromLTWH(146.5, 22, 3, 64), _fill(const Color(0xFF6B4A22)))
      ..restore()
      ..restore();
    _note(c, const Offset(102, 72), .9, gold, false);
    _note(c, const Offset(187, 60), .95, cream, true);
    _note(c, const Offset(196, 112), .8, gold, false);
    _note(c, const Offset(108, 116), .7, cream, false);
  }

  /// A note standing on [at], or two joined ones.
  void _note(Canvas c, Offset at, double size, Color color, bool two) {
    c
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(size);
    final pen = Paint()..color = color..strokeWidth = 3..strokeCap = StrokeCap.round..style = PaintingStyle.stroke;
    for (final x in [0.0, if (two) 19.0]) {
      c
        ..save()
        ..translate(x, 0)
        ..rotate(-.35)
        ..drawOval(const Rect.fromLTWH(-6.5, -4.5, 13, 9), _fill(color))
        ..restore()
        ..drawLine(Offset(x + 5, -2), Offset(x + 5, -27), pen);
    }
    c.drawPath(
      two ? (Path()..moveTo(5, -27)..lineTo(24, -27)..moveTo(5, -21)..lineTo(24, -21)) : (Path()..moveTo(5, -27)..quadraticBezierTo(8, -19, 15, -16)),
      pen,
    );
    c.restore();
  }

  void _joker(Canvas c) {
    c
      ..translate(166, 84)
      ..scale(.84)
      ..translate(-150, -84);
    c.drawCircle(const Offset(150, 84), 82, _fill(const Color(0x30FFD98A)));
    // A hand of cards with their numbers; the one in front is speaking.
    for (final (turn, n) in [(-.46, 1), (.46, 3), (0.0, 2)]) {
      c
        ..save()
        ..translate(150, 178)
        ..rotate(turn)
        ..translate(0, -92);
      final paper = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 66, height: 94), const Radius.circular(8));
      c
        ..drawShadow(Path()..addRRect(paper), Colors.black, 5, false)
        ..drawRRect(paper, _fill(n == 2 ? const Color(0xFFF6E4C4) : const Color(0xFFE2C79C)))
        ..drawRRect(paper.deflate(4), Paint()..color = const Color(0xFF9C6B2A)..style = PaintingStyle.stroke..strokeWidth = 1.4)
        ..drawCircle(const Offset(0, -46), 12, _fill(gold))
        ..drawCircle(const Offset(0, -46), 10, _fill(wine));
      final number = TextPainter(text: TextSpan(text: '$n', style: const TextStyle(fontFamily: serif, fontSize: 14, fontWeight: FontWeight.w700, color: cream)), textDirection: TextDirection.ltr)..layout();
      number.paint(c, Offset(-number.width / 2, -46 - number.height / 2));
      number.dispose();
      if (n == 2) {
        c
          ..save()
          ..translate(-24, -28)
          ..scale(.24);
        const HatPainter().paint(c, const Size(200, 150));
        c.restore();
        // A loudspeaker, with the sound coming out.
        final horn = Path()..moveTo(-15, 20)..lineTo(-8, 20)..lineTo(1, 12)..lineTo(1, 36)..lineTo(-8, 28)..lineTo(-15, 28)..close();
        c.drawPath(horn, _fill(wine));
        final wave = Paint()..color = wine..style = PaintingStyle.stroke..strokeWidth = 2.6..strokeCap = StrokeCap.round;
        for (final r in [7.0, 13.0]) {
          c.drawArc(Rect.fromCircle(center: const Offset(1, 24), radius: r), -.75, 1.5, false, wave);
        }
      }
      c.restore();
    }
    for (final (x, y, r) in [(96.0, 20.0, 5.0), (216.0, 14.0, 6.0), (227.0, 46.0, 3.5), (84.0, 46.0, 3.0)]) {
      final star = Path()..moveTo(x, y - r)..quadraticBezierTo(x, y, x + r, y)..quadraticBezierTo(x, y, x, y + r)..quadraticBezierTo(x, y, x - r, y)..quadraticBezierTo(x, y, x, y - r);
      c.drawPath(star, _fill(gold));
    }
  }

  @override
  bool shouldRepaint(SkillPainter old) => old.skill != skill;
}
