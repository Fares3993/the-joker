import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'places.dart';
import 'script.dart';

/// How a cartoon person looks. A scene keeps two numbers from [looks].
class Look {
  const Look({required this.skin, required this.hair, required this.style, required this.top, required this.trousers, this.scarf, this.lashes = false, this.stubble = false, this.glasses = false, this.collar = false, this.old = false, this.freckles = false, this.hood = false, this.child = false, this.beard = 0, this.face = 1, this.eyes = 1, this.iris, this.jacket});
  final Color skin, hair, top, trousers;
  final Hair style;
  final Color? scarf;
  final bool lashes, stubble, glasses, collar, old, freckles, hood, child;

  /// How thick the beard is, and how wide the face and how large the eyes are.
  final double beard, face, eyes;
  final Color? iris, jacket;
}

enum Hair { tied, short, long, curls, covered, side, wavy, messy, fade, bob, pony, none, tails }

/// Only add at the end: scenes are saved with these positions.
const looks = [
  Look(skin: Color(0xFFC98B62), hair: Color(0xFF231A1C), style: Hair.tied, top: Color(0xFF25304F), trousers: Color(0xFFB9AFA3), scarf: Color(0xFFF7F3EC), lashes: true),
  Look(skin: Color(0xFFF0BE98), hair: Color(0xFF4A2F22), style: Hair.short, top: Color(0xFF2B2B33), trousers: Color(0xFF6B6459), stubble: true),
  Look(skin: Color(0xFFE8B48C), hair: Color(0xFF8E3B52), style: Hair.covered, top: Color(0xFFB4586E), trousers: Color(0xFF4B4A63), lashes: true),
  Look(skin: Color(0xFF8A5638), hair: Color(0xFF1D1614), style: Hair.curls, top: Color(0xFF2F7F6B), trousers: Color(0xFF3B4664), collar: true),
  Look(skin: Color(0xFFF5C9A6), hair: Color(0xFFD39A45), style: Hair.long, top: Color(0xFFE2725B), trousers: Color(0xFF47618C), lashes: true),
  Look(skin: Color(0xFFE3A87F), hair: Color(0xFFB9B7B5), style: Hair.side, top: Color(0xFF55719E), trousers: Color(0xFF55483F), glasses: true, collar: true, old: true),
  Look(skin: Color(0xFFD9A074), hair: Color(0xFF1E1716), style: Hair.wavy, top: Color(0xFFF1ECE4), trousers: Color(0xFF3C4256), beard: .95, jacket: Color(0xFF5B6B4B)),
  Look(skin: Color(0xFFF2C6A2), hair: Color(0xFF8FB4CF), style: Hair.covered, top: Color(0xFFF3E6D3), trousers: Color(0xFF6E7E92), lashes: true, jacket: Color(0xFFC9AE8C), iris: Color(0xFF7A5A2E), eyes: 1.08),
  Look(skin: Color(0xFFF4CBAA), hair: Color(0xFF5A3322), style: Hair.bob, top: Color(0xFFE3AE3C), trousers: Color(0xFF47618C), lashes: true, eyes: 1.12, face: .98),
  Look(skin: Color(0xFF6E422B), hair: Color(0xFF14100F), style: Hair.fade, top: Color(0xFFD08A2C), trousers: Color(0xFF3B3B45), stubble: true, hood: true, face: 1.03),
  Look(skin: Color(0xFFF7D2B5), hair: Color(0xFFB4502A), style: Hair.pony, top: Color(0xFFF4EFE8), trousers: Color(0xFF4B4A63), lashes: true, freckles: true, jacket: Color(0xFF4F75A3), iris: Color(0xFF4E8A5C), eyes: 1.08),
  Look(skin: Color(0xFFE9BB95), hair: Color(0xFFC9C5C3), style: Hair.tied, top: Color(0xFF7A4C86), trousers: Color(0xFF55483F), lashes: true, glasses: true, old: true, eyes: .92),
  Look(skin: Color(0xFFEDB98F), hair: Color(0xFF6B4326), style: Hair.messy, top: Color(0xFFB8323E), trousers: Color(0xFF3B4664), hood: true, eyes: 1.2, face: .97),
  Look(skin: Color(0xFFD8A078), hair: Color(0xFF26242C), style: Hair.covered, top: Color(0xFFF4F1EC), trousers: Color(0xFF3B4664), lashes: true, glasses: true, jacket: Color(0xFF2F4468)),
  Look(skin: Color(0xFFC98F66), hair: Color(0xFF8D8884), style: Hair.none, top: Color(0xFFEFEAE2), trousers: Color(0xFF33343F), beard: 1, old: true, jacket: Color(0xFF3A3F55), collar: true, face: 1.03),
  // Children.
  Look(skin: Color(0xFFF3C7A3), hair: Color(0xFF3A241A), style: Hair.short, top: Color(0xFF3F8FC4), trousers: Color(0xFF4A5468), collar: true, child: true),
  Look(skin: Color(0xFFF6D0B1), hair: Color(0xFF8A5530), style: Hair.tails, top: Color(0xFFE27FA0), trousers: Color(0xFF8C6FB0), lashes: true, child: true),
  Look(skin: Color(0xFF8F5C3C), hair: Color(0xFF1B1412), style: Hair.curls, top: Color(0xFFE58A34), trousers: Color(0xFF3F5C7A), child: true, hood: true),
  Look(skin: Color(0xFFDDA57C), hair: Color(0xFF1F1A1C), style: Hair.bob, top: Color(0xFF6FB08A), trousers: Color(0xFF47618C), lashes: true, child: true, collar: true),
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

/// Light or shadow with no edge. Much cheaper than a blur, so it can be drawn for every frame.
void _soft(Canvas c, Offset at, double rx, double ry, Color color, [double turn = 0]) {
  c
    ..save()
    ..translate(at.dx, at.dy)
    ..rotate(turn)
    ..scale(rx, ry)
    ..drawCircle(Offset.zero, 1, Paint()..shader = ui.Gradient.radial(Offset.zero, 1, [color, color.withValues(alpha: color.a * .6), color.withValues(alpha: 0)], const [0, .45, 1]))
    ..restore();
}

Paint _across(Rect r, List<Color> colors, [List<double>? stops]) => Paint()..shader = ui.Gradient.linear(r.centerLeft, r.centerRight, colors, stops);

Color _skinShade(Color skin) => Color.lerp(skin, const Color(0xFF6A2418), .3)!;
Color _skinDeep(Color skin) => Color.lerp(skin, const Color(0xFF4A150F), .55)!;
Color _skinLight(Color skin) => Color.lerp(skin, const Color(0xFFFFEBD6), .42)!;

/// Fine lines that flow from curve [a] to curve [b] (four points each) inside [shape]: hair, or folds when [width] is large.
void _strands(Canvas c, Path shape, Color color, List<double> a, List<double> b, {int n = 18, double width = 1.7, double strength = 1}) {
  final light = _light(color, .24), dark = _dark(color, .38);
  // All of one tone in one stroke: this is drawn sixty times a second.
  final tones = [Path(), Path()];
  for (var i = 0; i < n; i++) {
    final t = (i + .5) / n, p = [for (var j = 0; j < 8; j++) a[j] + (b[j] - a[j]) * t];
    // Never two the same, but always the same ones: a picture that trembles is not hair.
    final wave = sin(i * 12.9898) * 2.2;
    tones[i % 2]..moveTo(p[0], p[1])..cubicTo(p[2] + wave, p[3] + wave, p[4] - wave, p[5] + wave, p[6], p[7]);
  }
  c
    ..save()
    ..clipPath(shape)
    ..drawPath(tones[1], _line(dark.withValues(alpha: .4 * strength), width * 1.15))
    ..drawPath(tones[0], _line(light.withValues(alpha: .34 * strength), width * .95))
    ..restore();
}

/// A person sitting and looking to the right, the middle of the collar at the origin.
void paintPerson(Canvas c, Look k, {double time = 0, double open = 0, double wide = .5, double talk = 0, double brow = 0, bool mic = false}) {
  final breath = sin(time * 1.7) * 1.6, topShade = _dark(k.top, .3), topLight = _light(k.top, .13);
  final skinShade = _skinShade(k.skin), skinDeep = _skinDeep(k.skin), skinLight = _skinLight(k.skin);
  // A raised hand while speaking, moving a little with the words.
  final lift = Curves.easeInOut.transform(talk.clamp(0, 1)), beat = sin(time * 4.3) * 7 * lift;

  c.save();
  // A child is smaller, on the same seat.
  if (k.child) c..translate(0, 262)..scale(.76)..translate(0, -262);
  // Lap.
  final lap = Path()..moveTo(-84, 190)..lineTo(110, 186)..quadraticBezierTo(182, 190, 186, 246)..lineTo(186, 330)..lineTo(-92, 330)..close();
  c
    ..drawPath(lap, Paint()..shader = ui.Gradient.linear(const Offset(0, 186), const Offset(0, 330), [_light(k.trousers, .06), _dark(k.trousers, .3)]))
    ..save()
    ..clipPath(lap);
  _soft(c, const Offset(20, 200), 110, 26, _dark(k.trousers, .55).withValues(alpha: .6));
  _soft(c, const Offset(120, 222), 60, 24, _light(k.trousers, .3).withValues(alpha: .4), .3);
  c.drawPath(Path()..moveTo(-70, 262)..quadraticBezierTo(60, 236, 168, 262), _line(_dark(k.trousers, .4).withValues(alpha: .7), 3));
  c.restore();

  void finger(Offset from, Offset to, double w) {
    c
      ..drawLine(from, to, _line(skinDeep.withValues(alpha: .55), w + 1.6))
      ..drawLine(from, to, _line(Color.lerp(k.skin, skinShade, .25)!, w))
      ..drawLine(from + const Offset(0, -1), to + const Offset(-1, -1), _line(Color.lerp(k.skin, skinLight, .35)!, w * .45));
    final d = to - from;
    // The nail.
    c.drawLine(to - d / d.distance * 1.5, to + d / d.distance * 1.6, _line(_light(k.skin, .35).withValues(alpha: .7), w * .42));
  }

  void hand(Offset at, double turn, {bool spread = false}) {
    c
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(turn);
    final palm = Rect.fromCenter(center: const Offset(-1, 0), width: 32, height: 27);
    if (spread) {
      for (final (a, l) in const [(.46, 32.0), (.17, 40.0), (-.11, 42.0), (-.39, 37.0)]) {
        final root = Offset.fromDirection(a * 1.5, 11);
        finger(root, root + Offset.fromDirection(a, l - 11), 8.2);
      }
      c.drawOval(palm, Paint()..shader = ui.Gradient.radial(const Offset(2, -4), 20, [Color.lerp(k.skin, skinLight, .4)!, k.skin, Color.lerp(k.skin, skinShade, .6)!], const [0, .55, 1]));
      finger(const Offset(-5, -7), const Offset(8, -27), 8.6);
      _soft(c, const Offset(-3, -5), 9, 9, k.skin);
      c.drawPath(Path()..moveTo(8, -8)..quadraticBezierTo(-2, -2, -4, 10), _line(skinShade.withValues(alpha: .6), 1.5));
    } else {
      for (final y in const [9.0, 3.2, -2.8, -8.6]) {
        finger(Offset(5, y), Offset(22 - y.abs() * .3, y + 1), 6.6);
      }
      c.drawOval(palm, Paint()..shader = ui.Gradient.radial(const Offset(0, -5), 21, [Color.lerp(k.skin, skinLight, .45)!, k.skin, Color.lerp(k.skin, skinShade, .7)!], const [0, .55, 1]));
      for (final y in const [-7.0, -1.0, 5.0]) {
        _soft(c, Offset(8, y), 3.4, 2.6, skinShade.withValues(alpha: .55));
      }
    }
    c.restore();
  }

  void arm(Offset shoulder, Offset elbow, Offset wrist, Color color, {bool spread = false}) {
    final d = wrist - elbow, u = d / d.distance;
    hand(wrist + u * (spread ? 20 : 14), d.direction, spread: spread);
    // Round like a sleeve: from dark at the edge to light along the top.
    final inner = Path()..moveTo(shoulder.dx, shoulder.dy)..quadraticBezierTo(elbow.dx - 4, elbow.dy - 34, elbow.dx, elbow.dy)..lineTo(wrist.dx - u.dx * 18, wrist.dy - u.dy * 18);
    for (final (w, by, tone) in [(41.0, 0.0, _dark(color, .34)), (37.0, .6, _dark(color, .24)), (32.0, 1.4, _dark(color, .13)), (26.0, 2.2, _dark(color, .04)), (18.0, 3.0, _light(color, .05)), (9.0, 3.8, _light(color, .1))]) {
      // At the shoulder it melts into the body.
      c.drawPath(inner.shift(Offset(by, -by)), _line(tone, w)..shader = ui.Gradient.linear(shoulder + const Offset(0, -14), shoulder + const Offset(0, 62), [_dark(color, .1), tone]));
    }
    // Folds inside the elbow, and the cuff.
    final side = Offset(-u.dy, u.dx);
    for (final (along, w) in const [(4.0, 2.6), (15.0, 2.0)]) {
      final m = elbow + u * along;
      c.drawPath(Path()..moveTo(m.dx - side.dx * 15, m.dy - side.dy * 15)..quadraticBezierTo(m.dx + u.dx * 7, m.dy + u.dy * 7, m.dx + side.dx * 8, m.dy + side.dy * 8), _line(_dark(color, .42).withValues(alpha: .55), w));
    }
    final cuff = wrist - u * 3;
    c.drawLine(cuff - side * 17, cuff + side * 17, _line(_dark(color, .42), 6)..strokeCap = StrokeCap.butt);
    c.drawLine(cuff - u * 5 - side * 18, cuff - u * 5 + side * 18, _line(_light(color, .1), 4)..strokeCap = StrokeCap.butt);
  }

  c.save();
  c.translate(0, breath);
  // The far arm.
  arm(const Offset(66, 58), Offset.lerp(const Offset(94, 168), const Offset(100, 158), lift)!, Offset.lerp(const Offset(70, 214), const Offset(142, 92), lift)! + Offset(0, beat), _dark(k.jacket ?? k.top, .12), spread: lift > .4);

  if (k.style == Hair.long) {
    final back = Path()..moveTo(-46, -140)..cubicTo(-96, -80, -78, 10, -88, 62)..quadraticBezierTo(-40, 88, 32, 56)..lineTo(30, -90)..close();
    c.drawPath(back, Paint()..shader = ui.Gradient.linear(const Offset(0, -140), const Offset(0, 70), [_dark(k.hair, .4), _dark(k.hair, .12)]));
    _strands(c, back, k.hair, const [-60, -130, -96, -60, -76, 10, -90, 70], const [10, -120, 0, -60, 20, 0, 24, 70], n: 26, width: 2);
  }
  // Body.
  final body = Path()..moveTo(-30, -6)..cubicTo(-54, 12, -92, 14, -98, 58)..cubicTo(-100, 110, -84, 160, -88, 222)..lineTo(84, 222)..cubicTo(84, 160, 98, 100, 88, 54)..cubicTo(82, 16, 52, 10, 28, -6)..close();
  c.drawPath(body, _across(const Rect.fromLTRB(-98, 0, 92, 222), [topShade, k.top, topLight, _dark(k.top, .1)], const [0, .4, .72, 1]));
  c
    ..save()
    ..clipPath(body);
  _soft(c, const Offset(-6, 226), 110, 60, _dark(k.top, .5).withValues(alpha: .6));
  _soft(c, const Offset(0, 2), 56, 30, _dark(k.top, .55).withValues(alpha: .7));
  _soft(c, const Offset(44, 72), 34, 46, _light(k.top, .3).withValues(alpha: .18), -.2);
  _soft(c, const Offset(-66, 96), 26, 80, _dark(k.top, .5).withValues(alpha: .45));
  for (final (x, y, to, bend, w) in const [(82.0, 150.0, 34.0, 26.0, 5.0), (80.0, 184.0, -8.0, 16.0, 5.0), (-62.0, 176.0, -14.0, 24.0, 5.0)]) {
    c
      ..drawPath(Path()..moveTo(x, y)..quadraticBezierTo((x + to) / 2, y + bend, to, y + bend * .7), _line(topShade.withValues(alpha: .4), w))
      ..drawPath(Path()..moveTo(x, y - w)..quadraticBezierTo((x + to) / 2, y + bend - w, to, y + bend * .7 - w), _line(_light(k.top, .25).withValues(alpha: .22), w * .6));
  }
  c.restore();

  // Neck, with the shadow of the chin.
  final slim = k.lashes ? 3.0 : 0.0;
  final neck = Path()..moveTo(-24 + slim, -56)..cubicTo(-22 + slim, -34, -24 + slim, -16, -31, -5)..quadraticBezierTo(2, 26, 30, -5)..cubicTo(23 - slim, -14, 22 - slim, -34, 24 - slim, -56)..close();
  c.drawPath(neck, _across(const Rect.fromLTRB(-28, -50, 28, 10), [_skinShade(k.skin), k.skin, Color.lerp(k.skin, skinLight, .3)!, Color.lerp(k.skin, skinShade, .5)!], const [0, .45, .75, 1]));
  c
    ..save()
    ..clipPath(neck);
  _soft(c, const Offset(4, -44), 46, 30, skinDeep.withValues(alpha: .85));
  c.drawPath(Path()..moveTo(-20, -30)..quadraticBezierTo(-10, -4, 2, 10), _line(skinShade.withValues(alpha: .55), 4));
  _soft(c, const Offset(4, 9), 7, 6, skinDeep.withValues(alpha: .5));
  c.restore();
  if (k.collar) {
    final cloth = _light(k.top, .2);
    for (final s in const [-1.0, 1.0]) {
      final flap = Path()..moveTo(s * 33, -15)..quadraticBezierTo(s * 16, 6, 2 + s * 3, 15)..lineTo(2 + s * 22, 38)..quadraticBezierTo(s * 40, 22, s * 46, 1)..close();
      c
        ..drawPath(flap.shift(const Offset(0, 4)), _fill(_dark(k.top, .5).withValues(alpha: .5)))
        ..drawPath(flap, _across(flap.getBounds(), s < 0 ? [_dark(cloth, .22), cloth] : [_light(cloth, .1), _dark(cloth, .08)]))
        ..drawPath(flap, _line(_dark(k.top, .3).withValues(alpha: .6), 1.4));
    }
    c
      ..drawLine(const Offset(4, 20), const Offset(5, 220), _line(topShade, 2.4))
      ..drawLine(const Offset(12, 34), const Offset(13, 220), _line(_light(k.top, .2).withValues(alpha: .4), 1.4));
    for (final y in const [48.0, 92.0, 136.0]) {
      c
        ..drawCircle(Offset(5, y + 1.4), 4, _fill(topShade))
        ..drawCircle(Offset(5, y), 3.6, _fill(_light(k.top, .55)))
        ..drawCircle(Offset(5, y), 1.4, _fill(topShade));
    }
  } else if (k.style != Hair.covered) {
    final band = Path()..moveTo(-33, -8)..quadraticBezierTo(2, 32, 33, -8);
    c
      ..drawPath(band.shift(const Offset(0, 4)), _line(_dark(k.top, .5), 7))
      ..drawPath(band, _line(_dark(k.top, .12), 7))
      ..drawPath(band.shift(const Offset(0, -2)), _line(_light(k.top, .2).withValues(alpha: .6), 1.6));
  }
  if (k.jacket case final j?) {
    c
      ..save()
      ..clipPath(body);
    for (final s in const [-1.0, 1.0]) {
      final side = Path()..moveTo(s * 34, -12)..cubicTo(s * 30, 40, s * 20 + 4, 100, s * 26 + 4, 230)..lineTo(s * 120, 230)..lineTo(s * 120, -12)..close();
      c
        ..drawPath(side.shift(Offset(-s * 4, 3)), _fill(_dark(k.top, .5).withValues(alpha: .4)))
        ..drawPath(side, _across(side.getBounds(), s < 0 ? [_dark(j, .4), _dark(j, .06)] : [_light(j, .1), _dark(j, .16)]));
      _soft(c, Offset(s * 60, 226), 60, 60, _dark(j, .5).withValues(alpha: .5));
    }
    c.restore();
    for (final s in const [-1.0, 1.0]) {
      final lapel = Path()..moveTo(s * 32, -14)..quadraticBezierTo(s * 26, 40, s * 15 + 4, 88)..lineTo(s * 48, 50)..lineTo(s * 40, 40)..lineTo(s * 56, 26)..quadraticBezierTo(s * 50, 4, s * 32, -14)..close();
      c
        ..drawPath(lapel.shift(const Offset(0, 3)), _fill(_dark(j, .55).withValues(alpha: .5)))
        ..drawPath(lapel, _across(lapel.getBounds(), s < 0 ? [_dark(j, .16), _light(j, .08)] : [_light(j, .18), j]));
    }
  }
  if (k.hood) {
    final h = _light(k.top, .05);
    for (final s in const [-1.0, 1.0]) {
      final part = Path()..moveTo(s * 26, -26)..cubicTo(s * 58, -24, s * 70, 2, s * 50, 22)..cubicTo(s * 34, 36, 14 * s, 38, 2, 32)..cubicTo(s * 18, 20, s * 28, 0, s * 26, -26)..close();
      c
        ..drawPath(part.shift(const Offset(0, 5)), _fill(_dark(k.top, .5).withValues(alpha: .5)))
        ..drawPath(part, _across(part.getBounds(), s < 0 ? [_dark(h, .25), h] : [_light(h, .1), _dark(h, .12)]));
      _strands(c, part, h, [s * 28, -24, s * 40, 0, s * 26, 22, 4, 32], [s * 58, -18, s * 72, 6, s * 40, 34, 6, 38], n: 4, width: 2.6, strength: .7);
      c
        ..drawLine(Offset(s * 13 + 2, 30), Offset(s * 15 + 2, 86), _line(const Color(0xFFF1E9DE), 2.6))
        ..drawLine(Offset(s * 15 + 2, 82), Offset(s * 15 + 2, 90), _line(const Color(0xFFB9AFA3), 3.6));
    }
  }
  if (k.scarf case final s?) {
    // A shawl over the shoulder nearer to us, falling to the lap.
    final shawl = Path()..moveTo(-34, -14)..cubicTo(-80, -2, -112, 26, -108, 74)..cubicTo(-70, 122, -30, 164, 4, 214)..lineTo(62, 200)..cubicTo(44, 130, 4, 60, -12, -2)..close();
    c
      ..drawPath(shawl.shift(const Offset(6, 5)), _fill(_dark(k.top, .5).withValues(alpha: .5)))
      ..drawPath(shawl, Paint()..shader = ui.Gradient.linear(const Offset(-90, 110), const Offset(20, 60), [_dark(s, .26), s, _dark(s, .08)], const [0, .55, 1]));
    _strands(c, shawl, _dark(s, .16), const [-40, -14, -120, 40, -60, 130, 6, 214], const [-14, -4, -4, 50, 40, 130, 60, 204], n: 9, width: 5, strength: .8);
  }

  _head(c, k, time: time, open: open, wide: wide, talk: talk, brow: brow);

  final near = k.scarf == null ? _light(k.jacket ?? k.top, .03) : k.top;
  if (mic) {
    // Up to the mouth to sing, at the chest to wait.
    final to = Offset.lerp(const Offset(34, 60), const Offset(48, -28), lift)!, from = to + const Offset(-14, 66);
    c
      ..drawLine(to, from, _line(const Color(0xFF1D1A22), 13))
      ..drawLine(to + const Offset(2, 0), from + const Offset(2, 0), _line(const Color(0xFF55505F), 3.5))
      ..drawLine(to + const Offset(-1, 12), to + const Offset(-3, 18), _line(const Color(0xFFD9A94E), 15))
      ..drawCircle(to, 15, Paint()..shader = ui.Gradient.radial(to + const Offset(4, -6), 20, const [Color(0xFFE9E7EF), Color(0xFF8D8A96), Color(0xFF45424D)], const [0, .5, 1]));
    for (var i = -2; i <= 2; i++) {
      final h = sqrt(196 - i * i * 25);
      c
        ..drawLine(to + Offset(i * 5, -h), to + Offset(i * 5, h), _line(const Color(0x55201C28), 1))
        ..drawLine(to + Offset(-h, i * 5), to + Offset(h, i * 5), _line(const Color(0x55201C28), 1));
    }
    arm(const Offset(-78, 62), Offset.lerp(const Offset(-74, 180), const Offset(-66, 158), lift)!, from + const Offset(-26, 14), near);
  } else {
    // The near arm rests on the lap.
    arm(const Offset(-78, 62), const Offset(-98, 166), const Offset(-18, 212), near);
  }
  if (k.scarf case final s?) {
    final over = Path()..moveTo(-50, 8)..cubicTo(-86, 8, -112, 36, -108, 84)..cubicTo(-88, 102, -70, 98, -52, 80)..close();
    c.drawPath(over, _across(const Rect.fromLTRB(-110, 10, -50, 90), [_dark(s, .24), _dark(s, .04)]));
    _strands(c, over, _dark(s, .16), const [-54, 8, -110, 20, -112, 60, -106, 90], const [-46, 10, -60, 40, -60, 60, -54, 90], n: 6, width: 4, strength: .7);
  }
  c
    ..restore()
    ..restore();
}

void _head(Canvas c, Look k, {required double time, required double open, required double wide, required double talk, required double brow}) {
  final shade = _skinShade(k.skin), deep = _skinDeep(k.skin), glow = _skinLight(k.skin);
  c
    ..save()
    ..translate(0, k.child ? -27 : -35)
    ..rotate(sin(time * 1.1) * .014 + sin(time * 3.4) * .03 * talk - .03 * brow)
    ..scale(k.child ? 1.2 : .9 * k.face, k.child ? 1.13 : .9)
    ..translate(0, -57);
  // The jaw goes down when the mouth opens.
  final jaw = 5 * open, wideJaw = k.child ? 3.5 : k.lashes ? 0.0 : 3.0, chin = k.child ? -4.0 : 0.0;
  final face = Path()
    ..moveTo(-48, -30)
    ..cubicTo(-50, -86, 52, -94, 55, -36)
    ..cubicTo(56, -28, 53, -22, 54, -13)
    ..cubicTo(60, 0, 57, 14, 51 + wideJaw * .4, 28 + jaw * .4)
    ..cubicTo(47 + wideJaw, 42 + jaw * .7, 41 + wideJaw, 57 + chin + jaw, 27, 61 + chin + jaw)
    ..cubicTo(15, 64 + chin + jaw, 3, 62 + chin + jaw, -8 - wideJaw, 54 + chin + jaw)
    ..cubicTo(-28 - wideJaw, 42 + jaw * .6, -44, 26, -47, 2)
    ..close();

  // Hair behind the head.
  final hair = Paint()..shader = ui.Gradient.linear(const Offset(-70, 20), const Offset(40, -100), [_dark(k.hair, .4), k.hair, _light(k.hair, .12)], const [0, .55, 1]);
  void back(Path p) => c.drawPath(p, hair);
  switch (k.style) {
    case Hair.tied:
      final bun = Path()..addOval(Rect.fromCircle(center: const Offset(-66, -32), radius: 25));
      back(bun);
      _strands(c, bun, k.hair, const [-44, -44, -60, -66, -96, -50, -90, -24], const [-44, -20, -60, -4, -80, -4, -92, -26], n: 12);
      back(Path()..moveTo(-52, 6)..cubicTo(-74, -60, -44, -100, 8, -98)..lineTo(10, -20)..lineTo(-34, 22)..close());
    case Hair.pony:
      final tail = Path()..moveTo(-44, -66)..cubicTo(-92, -78, -112, -20, -94, 40)..cubicTo(-88, 72, -92, 96, -108, 120)..cubicTo(-70, 112, -56, 70, -62, 30)..cubicTo(-68, -6, -64, -30, -40, -40)..close();
      back(tail);
      _strands(c, tail, k.hair, const [-44, -64, -110, -70, -108, 40, -106, 118], const [-40, -42, -74, -30, -60, 50, -92, 118], n: 16);
      back(Path()..moveTo(-52, 6)..cubicTo(-70, -60, -44, -100, 8, -98)..lineTo(10, -20)..lineTo(-34, 22)..close());
      c.drawLine(const Offset(-50, -70), const Offset(-54, -44), _line(const Color(0xFFD9A94E), 7));
    case Hair.tails:
      for (final (x, turn) in const [(56.0, -.35), (-58.0, .3)]) {
        c
          ..save()
          ..translate(x, -34)
          ..rotate(turn);
        final tail = Path()..moveTo(-5, -6)..cubicTo(-30, 4, -28, 50, -6, 82)..cubicTo(22, 56, 26, 6, 5, -6)..close();
        back(tail);
        _strands(c, tail, k.hair, const [-4, -6, -32, 14, -26, 50, -6, 82], const [4, -6, 28, 14, 20, 54, -4, 82], n: 12);
        c
          ..drawLine(const Offset(-6, -5), const Offset(6, -5), _line(const Color(0xFFE8475E), 8))
          ..restore();
      }
      back(Path()..moveTo(-52, 6)..cubicTo(-70, -60, -44, -100, 8, -98)..lineTo(10, -20)..lineTo(-34, 22)..close());
    case Hair.bob:
      back(Path()..moveTo(-60, 40)..cubicTo(-84, -40, -56, -108, 12, -106)..cubicTo(68, -104, 72, -50, 66, 10)..quadraticBezierTo(66, 34, 56, 44)..lineTo(-20, 58)..close());
    case Hair.none:
      final skull = Path()..moveTo(-47, 10)..cubicTo(-64, -40, -50, -92, 8, -93)..cubicTo(46, -93, 58, -62, 55, -30)..close();
      c.drawPath(skull, _across(const Rect.fromLTRB(-56, -90, 58, 10), [shade, Color.lerp(k.skin, shade, .28)!, k.skin, Color.lerp(k.skin, glow, .25)!, k.skin], const [0, .24, .5, .8, 1]));
    case Hair.fade:
      break;
    case Hair.short || Hair.side || Hair.wavy || Hair.messy:
      back(Path()..moveTo(-42, 26)..cubicTo(-66, -14, -64, -92, 6, -98)..cubicTo(52, -98, 62, -66, 56, -34)..lineTo(14, -20)..close());
    case Hair.long:
      final behind = Path()..moveTo(-58, 46)..cubicTo(-84, -40, -58, -106, 12, -104)..cubicTo(68, -102, 70, -50, 65, 14)..cubicTo(66, 52, 66, 84, 50, 108)..cubicTo(46, 80, 46, 50, 38, 24)..lineTo(0, 10)..close();
      back(behind);
      _strands(c, behind, _dark(k.hair, .2), const [36, -40, 42, 0, 46, 60, 48, 110], const [58, -60, 70, 0, 68, 60, 54, 110], n: 9);
    case Hair.curls:
      for (final (x, y, r) in const [(-50.0, -8.0, 19.0), (-57.0, -38.0, 23.0), (-46.0, -67.0, 25.0), (-16.0, -86.0, 27.0), (18.0, -88.0, 26.0), (44.0, -68.0, 20.0)]) {
        c.drawCircle(Offset(x, y), r, hair);
      }
    case Hair.covered:
      back(Path()..moveTo(-34, 44)..cubicTo(-88, 0, -78, -104, 8, -104)..cubicTo(76, -104, 78, -20, 56, 34)..cubicTo(56, 62, 68, 88, 66, 122)..quadraticBezierTo(0, 164, -80, 118)..cubicTo(-64, 92, -50, 70, -34, 44)..close());
  }

  // Ear.
  if (k.style != Hair.covered && k.style != Hair.long && k.style != Hair.bob) {
    final ear = Path()..moveTo(-40, -14)..cubicTo(-52, -22, -60, -8, -54, 4)..cubicTo(-52, 12, -48, 19, -41, 17)..close();
    c
      ..drawPath(ear, _across(const Rect.fromLTRB(-58, -20, -38, 18), [Color.lerp(k.skin, shade, .4)!, k.skin]))
      ..drawPath(Path()..moveTo(-43, -11)..cubicTo(-52, -14, -54, -4, -49, 2)..quadraticBezierTo(-46, 6, -48, 11), _line(shade, 2.4));
    _soft(c, const Offset(-44, 2), 5, 8, deep.withValues(alpha: .6));
    if (k.lashes) {
      c
        ..drawCircle(const Offset(-47, 20), 3.6, _fill(const Color(0xFFC98E35)))
        ..drawCircle(const Offset(-46.4, 19), 1.8, _fill(const Color(0xFFFFE9AE)));
    }
  }

  // The skin: light from in front, shadow towards the ear and under the jaw.
  c
    ..drawPath(face, _across(const Rect.fromLTRB(-48, -80, 58, 60), [shade, Color.lerp(k.skin, shade, .28)!, k.skin, Color.lerp(k.skin, glow, .25)!, Color.lerp(k.skin, shade, .35)!], const [0, .24, .5, .8, 1]))
    ..save()
    ..clipPath(face);
  _soft(c, const Offset(-34, 40), 34, 40, deep.withValues(alpha: .5), -.7);
  _soft(c, Offset(20, 74 + jaw), 48, 19, deep.withValues(alpha: .6));
  _soft(c, const Offset(24, -46), 34, 20, glow.withValues(alpha: .6));
  // Cheekbones, and a little blood under them.
  _soft(c, const Offset(-14, 13), 21, 14, const Color(0xFFD8483F).withValues(alpha: k.lashes ? .27 : .17 + (k.child ? .1 : 0)), -.2);
  _soft(c, const Offset(50, 13), 12, 13, const Color(0xFFD8483F).withValues(alpha: k.lashes ? .22 : .14));
  _soft(c, const Offset(-10, 4), 15, 8, glow.withValues(alpha: .5), -.15);
  _soft(c, Offset(25, 53 + jaw), 13, 8, glow.withValues(alpha: .5));
  // The hollows of the eyes.
  _soft(c, const Offset(4, -16), 21, 13, shade.withValues(alpha: .62));
  _soft(c, const Offset(43, -16), 15, 12, shade.withValues(alpha: .62));
  if (k.stubble) {
    final beard = Path()..moveTo(-50, -4)..cubicTo(-36, 22, -18, 26, 4, 25)..quadraticBezierTo(26, 20, 50, 26)..lineTo(66, 10)..lineTo(54, 76)..lineTo(-24, 76)..close();
    c.drawPath(beard, Paint()..shader = ui.Gradient.linear(const Offset(0, 8), const Offset(0, 54), [k.hair.withValues(alpha: .05), k.hair.withValues(alpha: .34)]));
    c
      ..save()
      ..clipPath(beard);
    final short = Path();
    for (var i = 0; i < 150; i++) {
      final x = -46 + (i * 37.7) % 102, y = 14 + (i * 23.3) % 52;
      short..moveTo(x, y)..relativeLineTo(.8, 2.2);
    }
    c
      ..drawPath(short, _line(_dark(k.hair, .3).withValues(alpha: .22), .7))
      ..restore();
  }
  if (k.freckles) {
    for (var i = 0; i < 26; i++) {
      final x = -18 + 72 * ((i * .618) % 1), y = 3 + 15 * ((sin(i * 78.233) * 43.7).abs() % 1);
      c.drawCircle(Offset(x, y), .7 + (i % 3) * .25, _fill(const Color(0xFF9A5230).withValues(alpha: .45)));
    }
  }
  if (k.beard > 0) {
    // Full at the jaw, thinner up the cheek.
    final beard = Path()..moveTo(-50, -14)..cubicTo(-36, 12, -22, 24, -2, 26)..cubicTo(10, 22, 20, 20, 28, 23)..cubicTo(38, 20, 48, 23, 62, 18)..lineTo(58, 80)..lineTo(-30, 80)..close();
    c.drawPath(beard, Paint()..shader = ui.Gradient.linear(const Offset(-8, 0), const Offset(8, 40), [k.hair.withValues(alpha: .1), _dark(k.hair, .1).withValues(alpha: .9 * k.beard)]));
    _strands(c, beard, k.hair, const [-46, -8, -44, 20, -30, 44, 4, 66], const [54, 22, 52, 34, 46, 52, 26, 68], n: 44, width: 1.2, strength: k.beard);
  }
  if (k.old) {
    // Some years.
    final fold = _line(deep.withValues(alpha: .4), 1.5);
    c
      ..drawPath(Path()..moveTo(12, 14)..quadraticBezierTo(5, 22, 6, 32), fold)
      ..drawPath(Path()..moveTo(-6, -54)..quadraticBezierTo(18, -60, 44, -54), fold)
      ..drawPath(Path()..moveTo(-2, -46)..quadraticBezierTo(20, -51, 42, -46), fold)
      ..drawPath(Path()..moveTo(-16, -12)..lineTo(-24, -16), fold)
      ..drawPath(Path()..moveTo(-16, -8)..lineTo(-24, -7), fold);
  }
  // What the hair or the scarf throws on the forehead.
  if (k.style == Hair.covered) {
    c.drawOval(const Rect.fromLTRB(-36, -64, 60, 62), _line(deep.withValues(alpha: .35), 9));
  } else if (k.style == Hair.none) {
    _soft(c, const Offset(20, -70), 30, 13, glow.withValues(alpha: .7));
  } else {
    _soft(c, const Offset(8, -72), 56, 22, deep.withValues(alpha: .75));
    _soft(c, const Offset(-46, -30), 14, 40, deep.withValues(alpha: .5));
  }
  c.restore();

  // Eyes: they meet the other person's, and blink now and then.
  final t = (time * .27 + .4) % 1, shut = t > .965 ? 1 - ((t - .9825).abs() / .0175) : 0.0, eye = 1 - .92 * shut, look = sin(time * .5) * .9;
  const ink = Color(0xFF21130F);
  final iris = k.iris ?? _light(Color.lerp(k.hair, const Color(0xFF6B4226), .7)!, k.style == Hair.long ? .22 : .06), tall = (k.child ? 21.0 : (k.lashes ? 17.0 : 14.0) * k.eyes);
  for (final (x, w) in [(3.0, k.child ? 28.0 : 26.0), (41.0, k.child ? 21.5 : 19.0)]) {
    final h = w / 2, near = x < 20;
    c
      ..save()
      ..translate(x, -12)
      ..scale(1, eye);
    final upper = Path()..moveTo(-h, 2)..cubicTo(-h * .55, -tall * .62, h * .35, -tall * .7, h, near ? .5 : 1.5);
    final white = Path.from(upper)..cubicTo(h * .45, tall * .46, -h * .4, tall * .5, -h, 2)..close();
    c
      ..drawPath(white, _fill(const Color(0xFFF4ECE6)))
      ..save()
      ..clipPath(white);
    final at = Offset(2.6 + look, -.6);
    c
      ..translate(at.dx, at.dy)
      ..scale(k.child ? 1.2 : 1)
      ..translate(-at.dx, -at.dy)
      ..drawCircle(at, 6.7, _fill(_dark(iris, .55)))
      ..drawCircle(at, 5.9, Paint()..shader = ui.Gradient.radial(at + const Offset(0, 2.4), 7, [_light(iris, .34), iris, _dark(iris, .35)], const [0, .55, 1]))
      ..drawCircle(at, 2.9, _fill(const Color(0xFF0E0807)));
    // The lid's shadow on the eye, and the light in it.
    c.drawPath(upper.shift(const Offset(0, 1.4)), _line(const Color(0x55301510), 4));
    c
      ..drawCircle(at + const Offset(2.3, -2.4), 1.7, _fill(Colors.white))
      ..drawCircle(at + const Offset(-2.2, 2.4), .8, _fill(const Color(0x99FFFFFF)));
    if (near) c.drawCircle(Offset(h - 1.5, 1.2), 2, _fill(const Color(0x88D98A7E)));
    c.restore();
    c
      ..drawPath(Path()..moveTo(-h + 1, 2.6)..cubicTo(-h * .4, tall * .52, h * .45, tall * .48, h - .5, 1.4), _line(deep.withValues(alpha: k.lashes ? .75 : .5), 1.3))
      ..drawPath(upper, _line(ink, k.lashes ? 3 : 2.1));
    if (k.lashes) {
      // Lashes at the outer corner.
      final out = near ? -1.0 : 1.0;
      for (final (from, len) in const [(1.0, 6.5), (.82, 6.0), (.6, 4.8)]) {
        final p = Offset(out * h * from, 2 - (1 - from) * tall * .95);
        c.drawLine(p, p + Offset(out * len * (near ? .85 : .4), -len * .62), _line(ink, 1.4));
      }
    }
    // The fold over the lid.
    c.drawPath(Path()..moveTo(-h - .5, -2.5)..cubicTo(-h * .5, -tall * .62 - 4.6, h * .4, -tall * .7 - 4, h, -3.2), _line(deep.withValues(alpha: .62), 1.6));
    c.restore();

    // Brows, thick at the nose and thin at the end.
    final up = (k.child ? -31.5 : -28.5) - 4.5 * brow - 1.5 * talk, m = k.child ? 2.2 : k.lashes ? 2.4 : 3.9, inner = x + (near ? h + .5 : -h + 1.5), outer = x + (near ? -h - 4.0 : h + 1.0);
    final color = k.style == Hair.covered ? const Color(0xFF3E261D) : _dark(k.hair, k.style == Hair.long ? .35 : .15), peak = inner + (outer - inner) * .62;
    final shape = Path()..moveTo(inner, up - 1.5 - m * .55)..quadraticBezierTo(peak, up - 8 - m * .5, outer, up + 3.5)..quadraticBezierTo(peak, up - 5.5 + m * .6, inner, up - 1.5 + m * .75)..close();
    c.drawPath(shape, _fill(color.withValues(alpha: .82)));
    for (var i = 0; i < 9; i++) {
      final s = i / 9, bx = inner + (outer - inner) * s, by = up - 1.5 - 4.6 * sin(pi * min(1, s / 1.2)) + 4 * s * s;
      c.drawLine(Offset(bx, by + m * .5 * (1 - s)), Offset(bx + (outer - inner).sign * 3.6, by - m * .8 * (1 - s * .6)), _line(color.withValues(alpha: .75), 1.1));
    }
  }

  // Nose: more light and shadow than line. A child's is small.
  c.save();
  if (k.child) c..translate(31, 13)..scale(.7, .62)..translate(-31, -11);
  _soft(c, const Offset(23, -2), 6, 17, shade.withValues(alpha: .5), -.16);
  _soft(c, const Offset(31, -4), 4.5, 16, glow.withValues(alpha: .75), -.2);
  _soft(c, const Offset(30, 20), 15, 6, deep.withValues(alpha: .45));
  _soft(c, const Offset(33, 9), 7.5, 6.5, glow.withValues(alpha: .7));
  c
    ..drawPath(Path()..moveTo(33, -14)..cubicTo(35, -4, 41, 4, 41.5, 10)..quadraticBezierTo(41, 14.5, 36.5, 15), _line(shade.withValues(alpha: .8), 1.8))
    ..drawPath(Path()..moveTo(22, 7)..cubicTo(17.5, 9, 18, 16, 23.5, 15.5), _line(deep.withValues(alpha: .6), 1.8))
    ..drawPath(Path()..moveTo(24, 15.6)..quadraticBezierTo(27, 12.8, 30, 15.8)..quadraticBezierTo(27, 17, 24, 15.6)..close(), _fill(deep))
    ..drawPath(Path()..moveTo(34.5, 15.6)..quadraticBezierTo(37, 13.4, 39, 14.8)..quadraticBezierTo(37, 16.6, 34.5, 15.6)..close(), _fill(deep));

  c.restore();
  if (k.beard > 0) {
    final tache = Path()..moveTo(28, 24)..cubicTo(16, 21, 9, 28, 6, 40)..cubicTo(14, 33, 22, 31, 28, 31)..cubicTo(35, 31, 42, 33, 47, 39)..cubicTo(47, 28, 40, 21, 28, 24)..close();
    c.drawPath(tache, _fill(_dark(k.hair, .1).withValues(alpha: .85 * k.beard)));
    _strands(c, tache, k.hair, const [28, 23, 18, 22, 10, 30, 6, 40], const [28, 31, 34, 30, 42, 32, 48, 40], n: 12, width: 1.1, strength: k.beard);
  }

  // Mouth.
  final half = (k.child ? .86 : 1) * (9.5 + 7.5 * wide), gap = open < .07 ? 0.0 : 16 * open, smile = 2.0 + 2.4 * (1 - open) * wide;
  final lip = Color.lerp(k.skin, k.lashes ? const Color(0xFFAE2F40) : const Color(0xFF9C4A42), k.child ? .3 : k.lashes ? .62 : .42)!, lipDark = Color.lerp(lip, const Color(0xFF4A1016), .32)!;
  c
    ..save()
    ..translate(27, k.child ? 34 : 36);
  _soft(c, Offset(0, 14 + gap), 13, 4.5, deep.withValues(alpha: .42));
  final left = Offset(-half, -smile), right = Offset(half - 2.5, -smile - .4);
  final top = Path()..moveTo(left.dx, left.dy)..quadraticBezierTo(-half * .35, -5.6, -1.6, -5.4)..quadraticBezierTo(.8, -4, 3.2, -5.6)..quadraticBezierTo(half * .5, -5, right.dx, right.dy)..quadraticBezierTo(1, 2.4 - gap * .16, left.dx, left.dy)..close();
  final bottom = Path()..moveTo(left.dx + 1, left.dy + .6)..quadraticBezierTo(-half * .7, gap + 1.4, 1, gap + 1.6)..quadraticBezierTo(half * .7, gap + 1.2, right.dx - .6, right.dy + .6)..quadraticBezierTo(half * .72, gap + 8.6, 1.4, gap + 8.8)..quadraticBezierTo(-half * .72, gap + 8.6, left.dx + 1, left.dy + .6)..close();
  if (gap > 0) {
    final m = Path()..moveTo(left.dx, left.dy)..quadraticBezierTo(1, 1 - gap * .16, right.dx, right.dy)..quadraticBezierTo(half * .74, gap + 2.4, 1, gap + 2.8)..quadraticBezierTo(-half * .74, gap + 2.4, left.dx, left.dy)..close();
    c
      ..drawPath(m, _fill(const Color(0xFF3A0D13)))
      ..save()
      ..clipPath(m)
      ..drawOval(Rect.fromCenter(center: Offset(0, gap + 3.4), width: half * 1.4, height: gap * .8), _fill(const Color(0xFFB9505A)))
      ..drawPath(Path()..moveTo(-half * .74, -4)..lineTo(half * .68, -4)..lineTo(half * .6, .4)..quadraticBezierTo(0, 7 + gap * .42, -half * .66, .4)..close(), _fill(const Color(0xFFF3EBE3)))
      ..restore();
  }
  c
    ..drawPath(bottom, Paint()..shader = ui.Gradient.linear(Offset(0, gap), Offset(0, gap + 9), [lip, _light(lip, .1), lipDark], const [0, .45, 1]))
    ..drawPath(top, _fill(lipDark));
  _soft(c, Offset(3, gap + 4.6), 6, 1.9, Colors.white.withValues(alpha: k.lashes ? .38 : .2));
  if (gap == 0) c.drawPath(Path()..moveTo(left.dx - .8, left.dy - .6)..quadraticBezierTo(1, 2.8, right.dx + .6, right.dy - .5), _line(const Color(0xFF4A1016).withValues(alpha: .8), 1.5));
  _soft(c, left + const Offset(-1.5, 0), 3.4, 3.4, deep.withValues(alpha: .5));
  c.restore();
  // The groove over the lip.
  _soft(c, const Offset(28, 25), 2.6, 5, shade.withValues(alpha: .5));

  if (k.glasses) {
    final g = _line(const Color(0xFF2B2226), 2.6);
    for (final r in [Rect.fromCenter(center: const Offset(4, -10), width: 36, height: 29), Rect.fromCenter(center: const Offset(43, -10), width: 29, height: 29)]) {
      final lens = RRect.fromRectAndRadius(r, const Radius.circular(11));
      c
        ..drawRRect(lens, Paint()..shader = ui.Gradient.linear(r.topRight, r.bottomLeft, const [Color(0x55FFFFFF), Color(0x10FFFFFF), Color(0x22FFFFFF)], const [0, .4, 1]))
        ..drawRRect(lens.shift(const Offset(0, 1.6)), _line(deep.withValues(alpha: .35), 2.6))
        ..drawRRect(lens, g);
    }
    c
      ..drawPath(Path()..moveTo(22, -13)..quadraticBezierTo(25.5, -16, 29, -13), g)
      ..drawLine(const Offset(-14, -13), const Offset(-44, -9), g);
  }

  // Hair in front.
  void front(Path p, List<double> a, List<double> b, {int n = 24}) {
    c.drawPath(p, hair);
    _strands(c, p, k.hair, a, b, n: n);
    c
      ..save()
      ..clipPath(p);
    _soft(c, const Offset(8, -88), 40, 9, _light(k.hair, .4).withValues(alpha: .42), -.08);
    c.restore();
  }

  switch (k.style) {
    case Hair.tied:
      front(
        Path()..moveTo(-48, 0)..cubicTo(-62, -68, -30, -102, 16, -99)..cubicTo(50, -95, 62, -64, 56, -30)..cubicTo(50, -54, 34, -66, 12, -68)..cubicTo(-18, -66, -38, -44, -44, -2)..close(),
        const [50, -40, 40, -110, -30, -110, -62, -36], const [16, -67, -10, -68, -36, -50, -50, 0],
      );
    case Hair.short:
      front(
        Path()..moveTo(-45, 4)..cubicTo(-62, -52, -44, -104, 12, -105)..cubicTo(50, -106, 66, -76, 56, -34)..cubicTo(54, -48, 49, -58, 42, -63)..cubicTo(20, -56, -10, -58, -28, -62)..cubicTo(-35, -46, -37, -24, -39, 2)..close(),
        const [58, -46, 52, -112, -36, -122, -56, -30], const [44, -58, 16, -66, -20, -66, -44, 4],
      );
    case Hair.side:
      front(
        Path()..moveTo(-45, 4)..cubicTo(-60, -58, -40, -101, 10, -101)..cubicTo(46, -101, 62, -72, 56, -38)..cubicTo(44, -66, 10, -64, -20, -78)..cubicTo(-35, -54, -37, -24, -39, 2)..close(),
        const [-20, -88, 6, -108, 52, -100, 58, -42], const [-20, -78, 4, -66, 36, -66, 54, -44],
      );
      _strands(c, Path()..moveTo(-45, 4)..cubicTo(-60, -58, -40, -101, -16, -96)..lineTo(-20, -78)..cubicTo(-35, -54, -37, -24, -39, 2)..close(), k.hair, const [-22, -90, -50, -80, -54, -40, -46, 4], const [-20, -78, -34, -60, -38, -30, -40, 2], n: 8);
    case Hair.none:
      break;
    case Hair.fade:
      final cut = Path()..moveTo(-46, 2)..cubicTo(-60, -50, -44, -98, 10, -98)..cubicTo(46, -98, 60, -70, 56, -36)..cubicTo(51, -54, 46, -60, 38, -64)..cubicTo(14, -70, -12, -68, -27, -60)..cubicTo(-35, -46, -39, -24, -40, 2)..close();
      c
        ..drawPath(cut, Paint()..shader = ui.Gradient.linear(const Offset(-46, 0), const Offset(-16, -76), [k.hair.withValues(alpha: .12), _dark(k.hair, .1)]))
        ..save()
        ..clipPath(cut);
      final dots = Path();
      for (var i = 0; i < 260; i++) {
        dots.addOval(Rect.fromCircle(center: Offset(-58 + (i * 37.7) % 118, -98 + (i * 17.9) % 62), radius: 1));
      }
      c
        ..drawPath(dots, _fill(_light(k.hair, .2).withValues(alpha: .45)))
        ..restore();
    case Hair.wavy:
      front(
        Path()..moveTo(-46, 8)..cubicTo(-66, -20, -62, -60, -52, -82)..cubicTo(-46, -112, -14, -122, 10, -114)..cubicTo(34, -126, 62, -108, 62, -80)..cubicTo(70, -64, 62, -46, 56, -36)..cubicTo(54, -50, 46, -56, 36, -60)..cubicTo(26, -70, 10, -56, -4, -66)..cubicTo(-16, -72, -30, -58, -32, -42)..cubicTo(-40, -30, -36, -12, -39, 8)..close(),
        const [60, -46, 70, -130, -40, -140, -58, -10], const [34, -60, 10, -84, -20, -56, -40, 8], n: 30,
      );
    case Hair.messy:
      front(
        Path()..moveTo(-46, 6)..cubicTo(-64, -40, -58, -84, -34, -98)..lineTo(-30, -112)..lineTo(-14, -106)..lineTo(-2, -118)..lineTo(10, -108)..lineTo(28, -114)..lineTo(34, -103)..cubicTo(60, -94, 66, -62, 57, -30)..lineTo(50, -52)..lineTo(42, -42)..lineTo(33, -58)..lineTo(20, -44)..lineTo(12, -60)..lineTo(-4, -46)..lineTo(-12, -62)..lineTo(-26, -44)..cubicTo(-37, -34, -37, -14, -39, 6)..close(),
        const [-46, 4, -70, -70, -30, -110, 0, -116], const [56, -34, 60, -60, 40, -90, 6, -112], n: 34, 
      );
    case Hair.bob:
      front(
        Path()..moveTo(-28, 58)..cubicTo(-50, 62, -62, 48, -62, 20)..cubicTo(-70, -60, -44, -107, 12, -107)..cubicTo(60, -105, 72, -56, 62, 6)..cubicTo(60, -16, 58, -26, 54, -34)..cubicTo(36, -30, 10, -34, -14, -36)..cubicTo(-34, -30, -38, 0, -36, 24)..cubicTo(-34, 40, -30, 50, -28, 58)..close(),
        const [10, -104, -60, -110, -74, -20, -44, 60], const [12, -104, 60, -100, 66, -60, 56, -30], n: 40,
      );
    case Hair.pony || Hair.tails:
      front(
        Path()..moveTo(-48, 0)..cubicTo(-62, -68, -30, -102, 16, -99)..cubicTo(50, -95, 62, -64, 57, -24)..cubicTo(50, -50, 38, -62, 20, -74)..cubicTo(-10, -66, -38, -44, -43, 14)..cubicTo(-46, 12, -48, 8, -48, 0)..close(),
        const [54, -34, 44, -110, -20, -110, -58, -56], const [20, -74, -10, -72, -36, -50, -45, 10],
      );
    case Hair.long:
      front(
        Path()..moveTo(-66, 132)..cubicTo(-52, 90, -66, 40, -62, -10)..cubicTo(-60, -66, -38, -104, 12, -104)..cubicTo(58, -102, 68, -56, 59, 2)..cubicTo(55, -44, 28, -68, 0, -77)..cubicTo(-32, -54, -44, -10, -38, 36)..cubicTo(-34, 72, -40, 104, -66, 132)..close(),
        const [0, -98, -76, -90, -64, 40, -68, 134], const [0, -78, -44, -50, -34, 40, -58, 128],
      );
      _strands(c, Path()..moveTo(0, -77)..lineTo(2, -104)..cubicTo(58, -104, 68, -56, 57, -12)..cubicTo(53, -48, 28, -68, 0, -77)..close(), k.hair, const [0, -100, 40, -106, 66, -60, 60, -10], const [0, -78, 30, -68, 50, -46, 56, -14], n: 12);
    case Hair.curls:
      for (final (x, y, r) in const [(-38.0, -44.0, 14.0), (-24.0, -62.0, 17.0), (2.0, -72.0, 18.0), (28.0, -70.0, 16.0), (47.0, -54.0, 11.0)]) {
        c.drawCircle(Offset(x, y), r, hair);
      }
      // Small rings of hair, lighter towards the top.
      final rings = [Path(), Path()];
      for (var i = 0; i < 70; i++) {
        final a = pi * (1.0 + .8 * ((i * .618) % 1)), r = 74 + 24 * ((i * .377) % 1);
        final p = Offset(-2 + cos(a) * r * .72, -22 + sin(a) * r * .92 + 4);
        rings[i % 2].addArc(Rect.fromCircle(center: p, radius: 4.2 + i % 3), i * 1.3, 4.2);
      }
      c
        ..drawPath(rings[1], _line(_dark(k.hair, .4).withValues(alpha: .55), 1.7))
        ..drawPath(rings[0], _line(_light(k.hair, .26).withValues(alpha: .5), 1.7));
    case Hair.covered:
      // The scarf frames the face and folds under the chin.
      final frame = Path()..fillType = PathFillType.evenOdd..addPath(Path()..moveTo(-54, 30)..cubicTo(-78, -40, -52, -103, 10, -103)..cubicTo(70, -101, 75, -30, 57, 36)..quadraticBezierTo(20, 88, -30, 66)..close(), Offset.zero)..addOval(const Rect.fromLTRB(-36, -66, 58, 62));
      c.drawPath(frame, hair);
      _strands(c, frame, k.hair, const [20, -106, -60, -112, -84, -20, -44, 60], const [14, -66, -26, -70, -44, -10, -26, 40], n: 11, width: 3.4, strength: .8);
      _strands(c, frame, k.hair, const [14, -106, 70, -110, 84, -20, 54, 50], const [16, -66, 50, -64, 64, -10, 50, 40], n: 7, width: 2.6, strength: .7);
      final wrap = Path()..moveTo(-36, 38)..quadraticBezierTo(8, 98, 55, 36)..quadraticBezierTo(66, 78, 62, 112)..quadraticBezierTo(0, 142, -66, 108)..quadraticBezierTo(-52, 70, -36, 38)..close();
      c.drawPath(wrap, Paint()..shader = ui.Gradient.linear(const Offset(-60, 90), const Offset(56, 60), [_dark(k.hair, .36), k.hair, _light(k.hair, .1)], const [0, .5, 1]));
      _strands(c, wrap, k.hair, const [-40, 40, 0, 96, 40, 90, 58, 34], const [-66, 104, -10, 138, 40, 134, 64, 104], n: 9, width: 4.4, strength: .9);
      _soft(c, const Offset(8, 74), 40, 7, _dark(k.hair, .6).withValues(alpha: .4));
      c.drawPath(Path()..moveTo(-36, 6)..cubicTo(-36, -44, -14, -66, 11, -66)..cubicTo(40, -66, 58, -40, 57, -2), _line(_light(k.hair, .25).withValues(alpha: .7), 1.8));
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
    if (looks[look % looks.length].child) canvas..scale(1.1)..translate(0, -48);
    paintPerson(canvas, looks[look % looks.length]);
  }

  @override
  bool shouldRepaint(_LookPainter old) => old.look != look || old.flip != flip;
}
