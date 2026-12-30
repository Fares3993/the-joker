import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'places.dart';
import 'script.dart';

/// How a cartoon person looks. A scene keeps two numbers from [looks].
class Look {
  const Look({required this.skin, required this.hair, required this.style, required this.top, required this.trousers, this.scarf, this.lashes = false, this.stubble = false, this.glasses = false, this.collar = false});
  final Color skin, hair, top, trousers;
  final Hair style;
  final Color? scarf;
  final bool lashes, stubble, glasses, collar;
}

enum Hair { tied, short, long, curls, covered, side }

/// Only add at the end: scenes are saved with these positions.
const looks = [
  Look(skin: Color(0xFFC98B62), hair: Color(0xFF231A1C), style: Hair.tied, top: Color(0xFF25304F), trousers: Color(0xFFB9AFA3), scarf: Color(0xFFF7F3EC), lashes: true),
  Look(skin: Color(0xFFF0BE98), hair: Color(0xFF4A2F22), style: Hair.short, top: Color(0xFF2B2B33), trousers: Color(0xFF6B6459), stubble: true),
  Look(skin: Color(0xFFE8B48C), hair: Color(0xFF8E3B52), style: Hair.covered, top: Color(0xFFB4586E), trousers: Color(0xFF4B4A63), lashes: true),
  Look(skin: Color(0xFF8A5638), hair: Color(0xFF1D1614), style: Hair.curls, top: Color(0xFF2F7F6B), trousers: Color(0xFF3B4664), collar: true),
  Look(skin: Color(0xFFF5C9A6), hair: Color(0xFFD39A45), style: Hair.long, top: Color(0xFFE2725B), trousers: Color(0xFF47618C), lashes: true),
  Look(skin: Color(0xFFE3A87F), hair: Color(0xFFB9B7B5), style: Hair.side, top: Color(0xFF55719E), trousers: Color(0xFF55483F), glasses: true, collar: true),
];

/// The mouth while a word is said, read from its spelling: how far open, and how wide.
(double, double) mouthAt(Word w, int at) {
  final letters = w.text.toLowerCase().replaceAll(RegExp('[^a-z]'), '');
  if (letters.isEmpty || at < w.start || at >= w.end) return (0, .5);
  // Nobody holds a sound over a long pause that follows it.
  final length = min(w.end - w.start, 130 * letters.length), i = (at - w.start) * letters.length ~/ max(1, length);
  if (i >= letters.length) return (0, .5);
  return switch (letters[i]) {
    'a' => (1, .7),
    'i' || 'y' => (.55, .95),
    'e' => (.5, .9),
    'o' => (.85, .25),
    'u' || 'w' => (.45, .05),
    'm' || 'b' || 'p' => (0, .5),
    'f' || 'v' => (.12, .7),
    _ => (.28, .6),
  };
}

/// Two cartoon people. The one whose words are said speaks. In a conversation they sit on a park
/// bench; in a [song] they hold microphones, and the place around them follows the words.
class Cartoon extends StatefulWidget {
  const Cartoon({super.key, required this.people, required this.lines, required this.now, this.song = false});
  final bool song;
  final List<int> people;
  final List<Line> Function() lines;

  /// Milliseconds into the sound, or null while nothing is said.
  final int? Function() now;
  @override
  State<Cartoon> createState() => _CartoonState();
}

class _CartoonState extends State<Cartoon> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _pose = _Pose();
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((t) {
      _pose.move((t - _last).inMicroseconds / 1e6, widget.lines(), widget.now(), song: widget.song);
      _last = t;
    })..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _pose.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 16 / 10,
    child: ClipRect(child: RepaintBoundary(child: CustomPaint(painter: _ScenePainter(widget.people, _pose, widget.song), size: Size.infinite))),
  );
}

/// Everything that moves. Values glide to where they should be, so nothing jumps.
class _Pose extends ChangeNotifier {
  double time = 0, focus = 0, zoom = 0;
  final open = [0.0, 0.0], wide = [.5, .5], talk = [0.0, 0.0], brow = [0.0, 0.0];

  /// In a song: where they are, where they were before it, and how far the change is.
  Place place = Place.stage, before = Place.stage;
  double change = 1, groove = 0, much = 0;
  Thing thing = Thing.note;

  void _song(double dt, List<Line> lines, int? at) {
    final playing = at != null, i = !playing ? -1 : lines.lastIndexWhere((l) => at >= l.start - 500);
    // Before it plays, the first line shows where it begins.
    final now = lines.isEmpty ? Place.stage : playing && i < 0 ? place : placesOf(lines)[max(0, i)];
    if (_first) {
      place = before = now;
    } else if (now != place && change >= 1 && (playing || i < 0 && at == null)) {
      before = place;
      place = now;
      change = 0;
    }
    _first = false;
    change = min(1, change + dt * 1.6);
    groove += ((playing ? 1 : 0) - groove) * (1 - exp(-dt * 3));
    final wanted = i < 0 || at! > lines[i].end + 700 ? null : thingIn(lines[i]) ?? (place == Place.stage ? Thing.note : null);
    // One kind goes before another comes.
    final show = wanted == thing;
    if (wanted != null && !show && much < .05) thing = wanted;
    much += ((show ? 1 : 0) - much) * (1 - exp(-dt * 3));
  }

  bool _first = true;

  void move(double dt, List<Line> lines, int? at, {bool song = false}) {
    time += dt;
    dt = min(dt, .1);
    if (song) _song(dt, lines, at);
    final i = at == null ? -1 : lines.lastIndexWhere((l) => at >= l.start - 60 && at <= l.end + 250);
    final word = i < 0 ? null : lines[i].words.where((w) => at! >= w.start && at < w.end).firstOrNull;
    void glide(List<double> v, int k, double to, double speed) => v[k] += (to - v[k]) * (1 - exp(-dt * speed));
    for (final who in [0, 1]) {
      final speaks = i >= 0 && (lines[i].who == who || lines[i].who == 2);
      final (o, w) = speaks && word != null ? mouthAt(word, at!) : (0.0, .5);
      glide(open, who, o, 26);
      glide(wide, who, w, 20);
      glide(talk, who, speaks ? 1 : 0, 5);
      glide(brow, who, speaks && lines[i].text.endsWith('?') ? 1 : 0, 7);
    }
    final camera = [focus, zoom];
    glide(camera, 0, i < 0 || lines[i].who == 2 ? 0 : lines[i].who == 0 ? -1 : 1, 2.6);
    glide(camera, 1, i < 0 ? 0 : 1, 2.6);
    focus = camera[0];
    zoom = camera[1];
    notifyListeners();
  }
}

Color _dark(Color c, [double by = .14]) => Color.lerp(c, const Color(0xFF1A0E1E), by)!;
Color _light(Color c, [double by = .16]) => Color.lerp(c, const Color(0xFFFFF3DC), by)!;
Paint _fill(Color c) => Paint()..color = c;
Paint _line(Color c, double width) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.people, this.pose, this.song) : super(repaint: pose);
  final bool song;
  final List<int> people;
  final _Pose pose;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 960, size.height / 600);
    final zoom = 1 + .13 * pose.zoom;
    // Things far away move less than the people do.
    void layer(double depth, void Function() draw) {
      canvas.save();
      final z = 1 + (zoom - 1) * depth;
      canvas..translate(480 - pose.focus * 95 * depth, 330)..scale(z)..translate(-480, -330);
      draw();
      canvas.restore();
    }

    if (song) {
      _sung(canvas, layer);
      return;
    }
    _sky(canvas);
    layer(.25, () => _far(canvas));
    layer(.55, () => _garden(canvas));
    layer(1, () {
      _bench(canvas);
      for (final who in [0, 1]) {
        canvas.save();
        canvas.translate(who == 0 ? 292 : 668, 322);
        if (who == 1) canvas.scale(-1, 1);
        paintPerson(canvas, looks[people[who] % looks.length], time: pose.time + who * 1.7, open: pose.open[who], wide: pose.wide[who], talk: pose.talk[who], brow: pose.brow[who]);
        canvas.restore();
      }
    });
    layer(1.7, () => _near(canvas));
    canvas.drawRect(const Rect.fromLTWH(0, 0, 960, 600), Paint()..shader = ui.Gradient.radial(const Offset(480, 280), 640, [const Color(0x00180810), const Color(0x00180810), const Color(0x59180810)], [0, .62, 1]));
  }

  void _place(Canvas c, Place p, void Function(double, void Function()) layer) {
    if (p != Place.garden) return paintPlace(c, p, pose.time, layer);
    _sky(c);
    layer(.25, () => _far(c));
    layer(.55, () => _garden(c));
  }

  void _sung(Canvas c, void Function(double, void Function()) layer) {
    const all = Rect.fromLTWH(0, 0, 960, 600);
    final k = Curves.easeInOut.transform(pose.change);
    if (k < 1) _place(c, pose.before, layer);
    if (k > 0) {
      if (k < 1) c.saveLayer(all, Paint()..color = Color.fromRGBO(0, 0, 0, k));
      _place(c, pose.place, layer);
      if (k < 1) c.restore();
    }
    if (pose.much > .02) layer(.8, () => paintThings(c, pose.thing, pose.time, pose.much));
    final (a, x) = lightOf(pose.before);
    final (b, y) = lightOf(pose.place);
    // The light of the place falls on the people too.
    c.saveLayer(all, Paint()..colorFilter = ColorFilter.mode(Color.lerp(a, b, k)!.withValues(alpha: x + (y - x) * k), BlendMode.srcATop));
    layer(1, () {
      for (final who in [0, 1]) {
        final t = pose.time + who * 1.7, beat = pose.time * 5.2;
        c.save();
        c.translate(who == 0 ? 300 : 660, 410 - pose.groove * (4 + 5 * sin(beat).abs()));
        c.scale(who == 1 ? -1.14 : 1.14, 1.14);
        c.rotate(sin(beat / 2 + who * pi) * .028 * pose.groove);
        paintPerson(c, looks[people[who] % looks.length], time: t, open: pose.open[who], wide: pose.wide[who], talk: pose.talk[who], mic: true);
        c.restore();
      }
    });
    c.restore();
    for (final (p, part) in [if (k < 1) (pose.before, 1 - k), (pose.place, k)]) {
      if (p != Place.rain && p != Place.snow) continue;
      if (part < 1) c.saveLayer(all, Paint()..color = Color.fromRGBO(0, 0, 0, part));
      paintWeather(c, p, pose.time);
      if (part < 1) c.restore();
    }
    c.drawRect(all, Paint()..shader = ui.Gradient.radial(const Offset(480, 280), 640, [const Color(0x00180810), const Color(0x00180810), const Color(0x59180810)], [0, .62, 1]));
  }

  void _sky(Canvas c) {
    c.drawRect(const Rect.fromLTWH(0, 0, 960, 600), Paint()..shader = ui.Gradient.linear(Offset.zero, const Offset(0, 420), const [Color(0xFF7FC4E8), Color(0xFFCDE9EE), Color(0xFFFFE9C4)], const [0, .6, 1]));
    const sun = Offset(742, 96);
    c.drawCircle(sun, 190, Paint()..shader = ui.Gradient.radial(sun, 190, const [Color(0xB3FFF4CF), Color(0x00FFF4CF)]));
    c.drawCircle(sun, 38, _fill(const Color(0xFFFFF6D8)));
    for (final (x, y, s, v) in const [(120.0, 92.0, 1.0, 5.0), (520.0, 60.0, .7, 3.5), (860.0, 150.0, .85, 4.2)]) {
      c.save();
      c..translate((x + pose.time * v) % 1160 - 100, y)..scale(s);
      final p = _fill(const Color(0xE6FFFFFF));
      c..drawRRect(RRect.fromLTRBR(-78, 0, 82, 30, const Radius.circular(15)), p)..drawCircle(const Offset(-28, 2), 28, p)..drawCircle(const Offset(18, -8), 36, p)..drawCircle(const Offset(52, 6), 22, p);
      c.restore();
    }
  }

  void _far(Canvas c) {
    c.drawPath(Path()..moveTo(-120, 330)..quadraticBezierTo(80, 220, 300, 300)..quadraticBezierTo(520, 210, 720, 290)..quadraticBezierTo(880, 230, 1100, 310)..lineTo(1100, 620)..lineTo(-120, 620)..close(), _fill(const Color(0xFFA9D3A0)));
    c.drawPath(Path()..moveTo(-120, 360)..quadraticBezierTo(180, 290, 460, 345)..quadraticBezierTo(760, 290, 1100, 350)..lineTo(1100, 620)..lineTo(-120, 620)..close(), _fill(const Color(0xFF8CC184)));
    for (final (x, r) in const [(-20.0, 40.0), (52.0, 52.0), (380.0, 34.0), (440.0, 44.0), (505.0, 32.0), (890.0, 50.0), (965.0, 42.0)]) {
      c.drawCircle(Offset(x, 316), r, _fill(const Color(0xFF6FAF74)));
    }
  }

  void _tree(Canvas c, double x, double y, double s, double phase) {
    c.save();
    c..translate(x, y)..scale(s);
    c.drawPath(Path()..moveTo(-20, 0)..quadraticBezierTo(-10, -90, -14, -190)..lineTo(16, -190)..quadraticBezierTo(14, -90, 26, 0)..close(), _fill(const Color(0xFF7A5238)));
    c.drawPath(Path()..moveTo(6, 0)..quadraticBezierTo(8, -90, 4, -190)..lineTo(16, -190)..quadraticBezierTo(14, -90, 26, 0)..close(), _fill(const Color(0xFF654230)));
    c.translate(0, -190);
    c.rotate(sin(pose.time * .7 + phase) * .012);
    const blobs = [(-72.0, 10.0, 62.0), (70.0, 14.0, 60.0), (0.0, 26.0, 62.0), (-44.0, -58.0, 66.0), (46.0, -56.0, 68.0), (0.0, -104.0, 58.0)];
    for (final (color, dx, dy, k) in const [(Color(0xFF3E8655), 0.0, 8.0, 1.0), (Color(0xFF55A263), -8.0, -8.0, .88), (Color(0xFF66AE69), -16.0, -20.0, .62)]) {
      for (final (bx, by, r) in blobs) {
        c.drawCircle(Offset(bx + dx, by + dy), r * k, _fill(color));
      }
    }
    c.restore();
  }

  void _garden(Canvas c) {
    _tree(c, 96, 440, 1.18, 0);
    _tree(c, 868, 440, 1.28, 2);
    _tree(c, 486, 412, .74, 4);
    // Fence.
    final white = _fill(const Color(0xFFFFFBF2)), shade = _fill(const Color(0xFFDCD8D3));
    for (final y in [352.0, 398.0]) {
      c..drawRect(Rect.fromLTWH(-120, y, 1200, 12), white)..drawRect(Rect.fromLTWH(-120, y + 8, 1200, 4), shade);
    }
    for (var x = -110.0; x < 1080; x += 38) {
      Path post(double l, double r) => Path()..moveTo(x + l, 440)..lineTo(x + l, 334)..lineTo(x + 11, 320)..lineTo(x + r, 334)..lineTo(x + r, 440)..close();
      c..drawPath(post(0, 22), white)..drawRect(Rect.fromLTWH(x + 17, 334, 5, 106), shade);
    }
    c.drawRect(const Rect.fromLTWH(-120, 428, 1200, 260), Paint()..shader = ui.Gradient.linear(const Offset(0, 428), const Offset(0, 600), const [Color(0xFF7DBB62), Color(0xFF4F9150)]));
    for (var i = 0; i < 34; i++) {
      final x = -90 + i * 34.0 + (i * 37 % 19), y = 438.0 + i * 53 % 34;
      final sway = sin(pose.time * 1.1 + i) * 1.6;
      final g = _line(const Color(0xFF5FA154), 3);
      c..drawLine(Offset(x, y), Offset(x - 5 + sway, y - 13), g)..drawLine(Offset(x, y), Offset(x + 4 + sway, y - 15), g);
      if (i % 4 == 1) {
        final o = Offset(x + 14 + sway, y - 8), petal = _fill(i % 8 == 1 ? const Color(0xFFFFF7E6) : const Color(0xFFF29CA8));
        for (var k = 0; k < 5; k++) {
          c.drawCircle(o + Offset.fromDirection(k * 2 * pi / 5, 4.4), 3.6, petal);
        }
        c.drawCircle(o, 2.8, _fill(const Color(0xFFF2B63C)));
      }
    }
  }

  void _bench(Canvas c) {
    const wood = Color(0xFF9A5F3B);
    for (final x in [92.0, 846.0]) {
      c.drawRRect(RRect.fromLTRBR(x, 376, x + 22, 640, const Radius.circular(8)), _fill(const Color(0xFF3B3338)));
    }
    for (final (y, k) in const [(388.0, .0), (434.0, .06), (480.0, .12)]) {
      c.drawRRect(RRect.fromLTRBR(62, y, 898, y + 36, const Radius.circular(9)), _fill(_dark(wood, k)));
      c.drawRRect(RRect.fromLTRBR(62, y, 898, y + 9, const Radius.circular(9)), _fill(_light(wood, .2)));
      for (final (x, w) in const [(130.0, 90.0), (420.0, 130.0), (730.0, 70.0)]) {
        c.drawLine(Offset(x, y + 22), Offset(x + w, y + 22), _line(_dark(wood, .22), 2));
      }
    }
    c.drawRect(const Rect.fromLTWH(40, 548, 880, 90), _fill(_dark(wood, .1)));
    c.drawRect(const Rect.fromLTWH(40, 548, 880, 9), _fill(_light(wood, .2)));
  }

  void _near(Canvas c) {
    for (final (x, y, a, r) in const [(-30.0, 610.0, -.9, 1.0), (1000.0, 612.0, -2.25, 1.1)]) {
      for (var k = -3; k <= 3; k++) {
        c.save();
        c..translate(x, y)..rotate(a + k * .27 + sin(pose.time * .9 + k) * .025)..scale(r);
        c.drawPath(Path()..moveTo(0, -9)..quadraticBezierTo(90, -28, 170, 0)..quadraticBezierTo(90, 22, 0, 9)..close(), _fill(k.isEven ? const Color(0xFF2F6E49) : const Color(0xFF3B7F53)));
        c.drawLine(const Offset(8, 0), const Offset(150, 0), _line(const Color(0xFF27603F), 2.5));
        c.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_ScenePainter old) => old.people != people || old.song != song;
}

/// A person sitting and looking to the right, the middle of the collar at the origin.
void paintPerson(Canvas c, Look k, {double time = 0, double open = 0, double wide = .5, double talk = 0, double brow = 0, bool mic = false}) {
  final breath = sin(time * 1.7) * 1.6, topShade = _dark(k.top, .22), skinShade = _dark(k.skin, .17), hairShade = _light(k.hair, .1);
  // A raised hand while speaking, moving a little with the words.
  final lift = Curves.easeInOut.transform(talk.clamp(0, 1)), beat = sin(time * 4.3) * 7 * lift;

  // Lap.
  c.drawPath(Path()..moveTo(-84, 190)..lineTo(110, 186)..quadraticBezierTo(182, 190, 186, 246)..lineTo(186, 330)..lineTo(-92, 330)..close(), _fill(k.trousers));
  c.drawPath(Path()..moveTo(-70, 250)..quadraticBezierTo(60, 226, 150, 252)..quadraticBezierTo(166, 280, 164, 330)..lineTo(-90, 330)..close(), _fill(_dark(k.trousers, .16)));

  void hand(Offset at, double turn, {bool spread = false}) {
    c.save();
    c..translate(at.dx, at.dy)..rotate(turn);
    final p = _line(k.skin, 10.5);
    if (spread) {
      for (final (a, l) in const [(-.42, 38.0), (-.13, 43.0), (.16, 41.0), (.46, 33.0)]) {
        c.drawLine(Offset.zero, Offset.fromDirection(a, l), p);
      }
      c.drawLine(const Offset(-4, -4), const Offset(9, -30), p);
    } else {
      for (final y in const [-9.0, -3.0, 3.0, 9.0]) {
        c.drawLine(Offset(4, y), Offset(23 - y.abs() * .3, y), p);
      }
      for (final y in const [-6.0, 0.0, 6.0]) {
        c.drawLine(Offset(12, y), Offset(23, y), _line(skinShade, 1.6));
      }
    }
    c.drawOval(Rect.fromCenter(center: const Offset(-1, 0), width: 31, height: 29), _fill(k.skin));
    c.restore();
  }

  void arm(Offset shoulder, Offset elbow, Offset wrist, Color color, {bool spread = false}) {
    final d = wrist - elbow;
    hand(wrist + d / d.distance * (spread ? 22 : 15), d.direction, spread: spread);
    final p = Path()..moveTo(shoulder.dx, shoulder.dy)..quadraticBezierTo(elbow.dx - 4, elbow.dy - 34, elbow.dx, elbow.dy)..lineTo(wrist.dx, wrist.dy);
    c.drawPath(p, _line(color, 40));
    c.drawLine(wrist - d / d.distance * 2, wrist, _line(_dark(color, .2), 34));
    c.drawLine(wrist - d / d.distance * 9, wrist - d / d.distance * 9, _line(color, 39));
  }

  c.save();
  c.translate(0, breath);
  // The far arm.
  arm(const Offset(66, 58), Offset.lerp(const Offset(94, 168), const Offset(100, 158), lift)!, Offset.lerp(const Offset(70, 214), const Offset(142, 92), lift)! + Offset(0, beat), topShade, spread: lift > .4);

  if (k.style == Hair.long) {
    c.drawPath(Path()..moveTo(-52, -140)..cubicTo(-104, -80, -84, 10, -96, 66)..quadraticBezierTo(-40, 92, 34, 58)..lineTo(30, -90)..close(), _fill(_dark(k.hair, .18)));
  }
  // Body.
  final body = Path()..moveTo(-32, -6)..cubicTo(-60, 10, -92, 14, -98, 58)..cubicTo(-100, 110, -84, 160, -88, 222)..lineTo(84, 222)..cubicTo(84, 160, 98, 100, 88, 54)..cubicTo(82, 16, 56, 8, 30, -6)..close();
  c.drawPath(body, _fill(k.top));
  c.save();
  c.clipPath(body);
  c.drawPath(Path()..moveTo(-110, 20)..cubicTo(-60, 60, -62, 150, -40, 230)..lineTo(-120, 230)..close(), _fill(topShade));
  c.drawPath(Path()..moveTo(-20, 226)..quadraticBezierTo(20, 196, 78, 204), _line(topShade, 3));
  c.drawPath(Path()..moveTo(36, 128)..quadraticBezierTo(58, 134, 78, 122), _line(topShade, 3));
  c.restore();

  // Neck, with the shadow of the chin.
  final neck = Path()..moveTo(-25, -52)..lineTo(-27, -4)..quadraticBezierTo(2, 24, 29, -4)..lineTo(25, -52)..close();
  c.drawPath(neck, _fill(k.skin));
  c.save();
  c.clipPath(neck);
  c.drawOval(const Rect.fromLTRB(-44, -92, 60, -16), _fill(skinShade));
  c.restore();
  if (k.collar) {
    c.drawPath(Path()..moveTo(-34, -14)..lineTo(-2, 14)..lineTo(-22, 36)..lineTo(-46, 2)..close(), _fill(_light(k.top, .3)));
    c.drawPath(Path()..moveTo(34, -14)..lineTo(6, 14)..lineTo(26, 36)..lineTo(46, 2)..close(), _fill(_light(k.top, .3)));
    c.drawLine(const Offset(3, 18), const Offset(4, 220), _line(topShade, 2.5));
    for (final y in const [48.0, 92.0, 136.0]) {
      c.drawCircle(Offset(4, y), 3.6, _fill(_light(k.top, .5)));
    }
  } else if (k.style != Hair.covered) {
    c.drawPath(Path()..moveTo(-33, -8)..quadraticBezierTo(2, 32, 35, -8), _line(topShade, 8));
  }
  if (k.scarf case final s?) {
    // A shawl over the shoulder nearer to us, falling to the lap.
    final shawl = Path()..moveTo(-36, -14)..cubicTo(-80, -2, -112, 26, -108, 74)..cubicTo(-70, 122, -30, 164, 4, 214)..lineTo(62, 200)..cubicTo(44, 130, 4, 60, -14, -2)..close();
    c.drawPath(shawl, _fill(s));
    c.save();
    c.clipPath(shawl);
    for (final (x, w) in const [(-24.0, 4.0), (-2.0, 4.0)]) {
      c.drawPath(Path()..moveTo(x - 20, 0)..quadraticBezierTo(x - 24, 90, x + 48, 216), _line(_dark(s, .13), w));
    }
    c.drawPath(Path()..moveTo(-112, 70)..cubicTo(-74, 118, -34, 160, 2, 214), _line(_dark(s, .2), 9));
    c.restore();
  }

  _head(c, k, time: time, open: open, wide: wide, talk: talk, brow: brow, skinShade: skinShade, hairShade: hairShade);

  if (mic) {
    // Up to the mouth to sing, at the chest to wait.
    final to = Offset.lerp(const Offset(34, 60), const Offset(46, -34), lift)!, from = to + const Offset(-14, 66);
    c..drawLine(to, from, _line(const Color(0xFF2B2630), 13))..drawLine(to + const Offset(-1, 12), to + const Offset(-3, 18), _line(const Color(0xFFF0C26B), 15))
      ..drawCircle(to, 15, _fill(const Color(0xFF8D8A96)))..drawCircle(to + const Offset(-4, -5), 5, _fill(const Color(0xFFC9C7D1)));
    final wrist = from + const Offset(-26, 14);
    arm(const Offset(-78, 62), Offset.lerp(const Offset(-74, 180), const Offset(-66, 158), lift)!, wrist, k.scarf == null ? _light(k.top, .05) : k.top);
  } else {
    // The near arm rests on the lap.
    arm(const Offset(-78, 62), const Offset(-98, 166), const Offset(-18, 212), k.scarf == null ? _light(k.top, .05) : k.top);
  }
  if (k.scarf case final s?) {
    c.drawPath(Path()..moveTo(-52, 14)..cubicTo(-88, 14, -110, 40, -106, 84)..cubicTo(-88, 100, -70, 96, -54, 80)..close(), _fill(s));
  }
  c.restore();
}

void _head(Canvas c, Look k, {required double time, required double open, required double wide, required double talk, required double brow, required Color skinShade, required Color hairShade}) {
  c.save();
  c..translate(0, -44)..rotate(sin(time * 1.1) * .014 + sin(time * 3.4) * .03 * talk - .03 * brow)..translate(0, -56);
  final face = Path()..moveTo(-50, -30)..cubicTo(-52, -84, 58, -88, 60, -26)..cubicTo(62, 4, 58, 30, 42, 48)..cubicTo(30, 62, 10, 64, -4, 54)..cubicTo(-30, 40, -48, 14, -50, -30)..close();

  // Hair behind the head.
  final hair = _fill(k.hair), shine = _line(hairShade, 5);
  switch (k.style) {
    case Hair.tied:
      c.drawCircle(const Offset(-68, -28), 27, hair);
      c.drawPath(Path()..moveTo(-84, -36)..quadraticBezierTo(-70, -48, -56, -40), _line(hairShade, 3.5));
      c.drawPath(Path()..moveTo(-58, 6)..cubicTo(-76, -60, -44, -100, 8, -96)..lineTo(10, -20)..lineTo(-34, 22)..close(), hair);
    case Hair.short || Hair.side:
      c.drawPath(Path()..moveTo(-46, 24)..cubicTo(-74, -30, -62, -92, 6, -98)..cubicTo(56, -98, 68, -66, 61, -34)..lineTo(14, -20)..close(), hair);
    case Hair.long:
      c.drawPath(Path()..moveTo(-60, 46)..cubicTo(-88, -40, -60, -108, 12, -106)..cubicTo(72, -104, 74, -50, 66, 0)..lineTo(0, 10)..close(), hair);
    case Hair.curls:
      for (final (x, y, r) in const [(-54.0, -8.0, 22.0), (-60.0, -38.0, 25.0), (-46.0, -68.0, 27.0), (-14.0, -88.0, 29.0), (22.0, -90.0, 28.0), (50.0, -68.0, 23.0)]) {
        c.drawCircle(Offset(x, y), r, hair);
      }
    case Hair.covered:
      c.drawPath(Path()..moveTo(-34, 44)..cubicTo(-92, 0, -80, -106, 8, -106)..cubicTo(80, -106, 82, -20, 58, 34)..cubicTo(56, 62, 66, 84, 62, 116)..quadraticBezierTo(0, 156, -76, 112)..cubicTo(-64, 90, -50, 70, -34, 44)..close(), hair);
  }

  // Ear.
  if (k.style != Hair.covered && k.style != Hair.long) {
    c.drawOval(Rect.fromCenter(center: const Offset(-44, 0), width: 23, height: 33), _fill(k.skin));
    c.drawArc(Rect.fromCenter(center: const Offset(-43, 0), width: 10, height: 18), 1.6, 3.4, false, _line(skinShade, 3));
    if (k.lashes) c.drawCircle(const Offset(-46, 19), 4, _fill(const Color(0xFFF0C067)));
  }

  c.drawPath(face, _fill(k.skin));
  c.save();
  c.clipPath(face);
  c.drawPath(Path()..moveTo(-60, -40)..cubicTo(-34, -10, -30, 34, 8, 68)..lineTo(-60, 70)..close(), _fill(skinShade.withValues(alpha: .55)));
  final cheek = Color.lerp(k.skin, const Color(0xFFE0554F), .3)!.withValues(alpha: .55);
  c..drawOval(Rect.fromCenter(center: const Offset(-13, 22), width: 25, height: 15), _fill(cheek))..drawOval(Rect.fromCenter(center: const Offset(50, 22), width: 19, height: 14), _fill(cheek));
  if (k.stubble) {
    c.drawPath(Path()..moveTo(-48, 4)..cubicTo(-28, 26, -10, 26, 2, 24)..quadraticBezierTo(22, 17, 46, 24)..lineTo(66, 10)..lineTo(50, 72)..lineTo(-20, 72)..close(), _fill(k.hair.withValues(alpha: .2)));
  }
  c.restore();

  // Eyes: they meet the other person's, and blink now and then.
  final t = (time * .27 + .4) % 1, shut = t > .965 ? 1 - ((t - .9825).abs() / .0175) : 0.0, eye = 1 - .92 * shut, look = sin(time * .5) * 1.1;
  for (final (x, w) in const [(1.0, 24.0), (42.0, 20.0)]) {
    c.save();
    c..translate(x, -10)..scale(1, eye);
    final white = Rect.fromCenter(center: Offset.zero, width: w, height: 25);
    c.drawOval(white, _fill(Colors.white));
    c..save()..clipPath(Path()..addOval(white));
    c.drawOval(const Rect.fromLTWH(-20, -20, 40, 13), _fill(const Color(0x24301820)));
    c..drawCircle(Offset(4 + look, 1), 8.8, _fill(const Color(0xFF5A3522)))..drawCircle(Offset(4.5 + look, 1), 5, _fill(const Color(0xFF1B1012)))..drawCircle(Offset(7 + look, -3), 2.6, _fill(Colors.white));
    c.restore();
    c.drawArc(white, pi + .15, pi - .3, false, _line(const Color(0xFF2A1A1C), k.lashes ? 4.4 : 3.2));
    if (k.lashes) {
      final side = x < 20 ? -1.0 : 1.0;
      c.drawLine(Offset(side * (w / 2 - 1), -5), Offset(side * (w / 2 + 6), -11), _line(const Color(0xFF2A1A1C), 3.2));
    }
    c.restore();
    final up = -34 - 5 * brow - 1.5 * talk, thick = k.lashes ? 4.4 : 6.6;
    c.drawPath(Path()..moveTo(x - w / 2, up + 3)..quadraticBezierTo(x + 1, up - 6, x + w / 2 + 1, up + (x < 20 ? 0 : 3)), _line(k.style == Hair.covered ? const Color(0xFF4A2C22) : _dark(k.hair, .1), thick));
  }
  if (k.glasses) {
    final g = _line(const Color(0xFF3A3036), 3.6);
    c..drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: const Offset(1, -9), width: 38, height: 35), const Radius.circular(13)), g)..drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: const Offset(43, -9), width: 32, height: 35), const Radius.circular(13)), g)
      ..drawLine(const Offset(20, -12), const Offset(27, -12), g)..drawLine(const Offset(-18, -12), const Offset(-42, -8), g);
  }

  // Nose.
  c.drawPath(Path()..moveTo(26, -6)..quadraticBezierTo(37, 9, 31, 13)..quadraticBezierTo(25, 16, 20, 13), _line(skinShade, 3.6));

  // Mouth.
  final half = 9 + 9 * wide, gap = 21 * open, lip = Color.lerp(k.skin, const Color(0xFFA82F3C), k.lashes ? .72 : .42)!;
  c..save()..translate(22, 32);
  if (open < .07) {
    c.drawPath(Path()..moveTo(-half, -1)..quadraticBezierTo(1, 9, half - 1, -3), _line(k.lashes ? lip : _dark(lip, .25), k.lashes ? 4.8 : 3.8));
  } else {
    final m = Path()..moveTo(-half, 0)..quadraticBezierTo(0, -4 - gap * .22, half, -1)..quadraticBezierTo(half * .75, gap, 0, gap + 2)..quadraticBezierTo(-half * .85, gap, -half, 0)..close();
    c.drawPath(m, _fill(const Color(0xFF5B1722)));
    c..save()..clipPath(m);
    c..drawRect(Rect.fromLTRB(-half, -10, half, max(1.5, gap * .2)), _fill(Colors.white))..drawOval(Rect.fromCenter(center: Offset(0, gap + 3), width: half * 1.6, height: gap * .9), _fill(const Color(0xFFD9606A)));
    c.restore();
    c.drawPath(m, _line(lip, k.lashes ? 4 : 2.6));
  }
  c.restore();

  // Hair in front.
  switch (k.style) {
    case Hair.tied:
      c.drawPath(Path()..moveTo(-50, -6)..cubicTo(-64, -70, -30, -104, 18, -100)..cubicTo(56, -96, 68, -62, 62, -28)..cubicTo(54, -54, 34, -66, 8, -66)..cubicTo(-22, -64, -44, -42, -50, -6)..close(), hair);
      c.drawPath(Path()..moveTo(-46, -56)..quadraticBezierTo(-20, -88, 22, -86), shine);
    case Hair.short:
      c.drawPath(Path()..moveTo(-48, 0)..cubicTo(-66, -56, -44, -106, 14, -106)..cubicTo(52, -108, 74, -76, 61, -32)..cubicTo(58, -48, 50, -58, 40, -62)..cubicTo(18, -52, -14, -54, -30, -58)..cubicTo(-36, -44, -36, -26, -40, -8)..close(), hair);
      c.drawPath(Path()..moveTo(-34, -78)..quadraticBezierTo(0, -98, 36, -86), shine);
      c.drawPath(Path()..moveTo(-20, -68)..quadraticBezierTo(12, -76, 40, -70), _line(hairShade, 3));
    case Hair.side:
      c.drawPath(Path()..moveTo(-48, 0)..cubicTo(-64, -60, -40, -102, 12, -102)..cubicTo(50, -102, 68, -72, 61, -36)..cubicTo(46, -66, 8, -62, -22, -78)..cubicTo(-38, -52, -36, -28, -40, -8)..close(), hair);
      c.drawPath(Path()..moveTo(-14, -84)..quadraticBezierTo(18, -78, 48, -72), shine);
    case Hair.long:
      c.drawPath(Path()..moveTo(-52, 44)..cubicTo(-72, -50, -44, -106, 14, -106)..cubicTo(62, -104, 72, -56, 62, -16)..cubicTo(56, -50, 28, -70, -2, -76)..cubicTo(-34, -52, -40, -10, -34, 42)..close(), hair);
      c.drawPath(Path()..moveTo(-50, -30)..quadraticBezierTo(-44, -80, 2, -94), shine);
    case Hair.curls:
      for (final (x, y, r) in const [(-40.0, -46.0, 17.0), (-22.0, -66.0, 20.0), (6.0, -74.0, 21.0), (34.0, -70.0, 19.0), (54.0, -52.0, 14.0)]) {
        c.drawCircle(Offset(x, y), r, hair);
      }
      for (final (x, y) in const [(-40.0, -74.0), (-8.0, -92.0), (26.0, -90.0)]) {
        c.drawArc(Rect.fromCircle(center: Offset(x, y), radius: 11), 3.6, 1.9, false, _line(hairShade, 3.5));
      }
    case Hair.covered:
      // The scarf frames the face and folds under the chin.
      c.drawPath(Path()..fillType = PathFillType.evenOdd..addPath(Path()..moveTo(-56, 30)..cubicTo(-80, -40, -54, -104, 10, -104)..cubicTo(72, -102, 78, -30, 58, 36)..quadraticBezierTo(20, 86, -30, 66)..close(), Offset.zero)..addOval(const Rect.fromLTRB(-37, -66, 62, 59)), hair);
      c.drawPath(Path()..moveTo(-36, 40)..quadraticBezierTo(4, 96, 58, 38)..quadraticBezierTo(62, 76, 56, 102)..quadraticBezierTo(0, 128, -58, 98)..close(), hair);
      c.drawPath(Path()..moveTo(-44, 62)..quadraticBezierTo(4, 112, 56, 60), _line(hairShade, 4));
      c.drawPath(Path()..moveTo(-56, 86)..quadraticBezierTo(0, 124, 56, 88), _line(_dark(k.hair, .2), 4));
      c.drawPath(Path()..moveTo(-52, -40)..quadraticBezierTo(-36, -84, 12, -92), shine);
  }
  c.restore();
}

/// Head and shoulders, to choose a look.
class LookPicture extends StatelessWidget {
  const LookPicture(this.look, {super.key, this.size = 60, this.flip = false});
  final int look;
  final double size;
  final bool flip;
  @override
  Widget build(BuildContext context) => ClipOval(child: CustomPaint(size: Size.square(size), painter: _LookPainter(look, flip)));
}

class _LookPainter extends CustomPainter {
  _LookPainter(this.look, this.flip);
  final int look;
  final bool flip;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPaint(_fill(const Color(0xFFBFE0E4)));
    canvas..translate(size.width / 2, size.height * .8)..scale((flip ? -1 : 1) * size.width / 260, size.width / 260);
    paintPerson(canvas, looks[look % looks.length]);
  }

  @override
  bool shouldRepaint(_LookPainter old) => old.look != look || old.flip != flip;
}
