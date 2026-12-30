import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'script.dart';

/// Where a song is sung in its cartoon. Only add at the end: lines are saved with these positions.
enum Place {
  stage('Stage', Icons.theater_comedy_outlined, 'stage show crowd concert theater theatre curtain spotlight microphone band'),
  garden('Garden', Icons.park_outlined, 'garden park tree flower rose grass spring green leaf forest wood field sun sunny sunshine shine morning day summer'),
  night('Night', Icons.nightlight_outlined, 'night tonight midnight moon moonlight star starlight dark darkness dream sleep shadow'),
  rain('Rain', Icons.umbrella_outlined, 'rain rainy raining storm thunder lightning umbrella tear cry crying cried'),
  sea('Sea', Icons.waves, 'sea ocean beach wave water river sand island ship boat sail swim shore lake fish'),
  snow('Snow', Icons.ac_unit, 'snow snowy snowman winter cold ice frozen freeze christmas santa'),
  city('City', Icons.location_city, 'city town street road car drive driving bus train taxi building traffic light highway'),
  home('Home', Icons.home_outlined, 'home house room door window kitchen table chair bed family mother father mama papa mom dad'),
  sky('Sky', Icons.cloud_outlined, 'sky cloud fly flying flew wing bird high heaven angel wind air rainbow balloon free');

  const Place(this.label, this.icon, this.words);
  final String label, words;
  final IconData icon;
}

/// Small things that rise while a line is sung.
enum Thing {
  heart('love loved loving lover heart kiss baby darling honey sweetheart'),
  star('star wish dream magic shine shining wonder bright'),
  note('sing singing sang song music dance dancing danced play melody guitar piano party'),
  flower('flower rose spring bloom garden beautiful'),
  balloon('happy birthday smile fun party child children celebrate laugh');

  const Thing(this.words);
  final String words;
}

final _places = {for (final p in Place.values) for (final w in p.words.split(' ')) w: p};
final _things = {for (final t in Thing.values.reversed) for (final w in t.words.split(' ')) w: t};

T? _named<T>(Map<String, T> all, String word) {
  final w = word.toLowerCase().replaceAll(RegExp("[’']s\$"), '').replaceAll(RegExp('[^a-z]'), '');
  // "in'" and "ing", "s" and "es": the same word.
  for (final v in [w, for (final end in const ['s', 'es', 'ing', 'in', 'ed', 'd']) if (w.length > end.length + 2 && w.endsWith(end)) w.substring(0, w.length - end.length)]) {
    if (all[v] case final found?) return found;
  }
  return null;
}

/// The place the words of [line] speak of, if they do: the one named most, the first of those.
Place? placeIn(Line line) {
  final count = <Place, int>{};
  for (final w in line.words) {
    if (_named(_places, w.text) case final p?) count[p] = (count[p] ?? 0) + 1;
  }
  if (count.isEmpty) return null;
  final most = count.values.reduce(max);
  return count.entries.firstWhere((e) => e.value == most).key;
}

Thing? thingIn(Line line) {
  for (final w in line.words) {
    if (_named(_things, w.text) case final t?) return t;
  }
  return null;
}

/// The place of every line: what an admin chose, or what its words say, or the same as before it.
List<Place> placesOf(List<Line> lines) {
  var now = Place.stage;
  return [for (final l in lines) now = l.place != null && l.place! < Place.values.length ? Place.values[l.place!] : placeIn(l) ?? now];
}

Paint _fill(Color c) => Paint()..color = c;
Paint _line(Color c, double width) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round;
const _all = Rect.fromLTWH(-160, -120, 1280, 840);
Paint _down(List<Color> colors, double from, double to) => Paint()
  ..shader = ui.Gradient.linear(Offset(0, from), Offset(0, to), colors, [for (var i = 0; i < colors.length; i++) i / (colors.length - 1)]);
double _any(int i, [int k = 0]) => (sin(i * 127.1 + k * 311.7) * 43758.5453).abs() % 1;

/// Paints [place] on 960 x 600. [layer] moves what is drawn in it with the camera: 0 stays, 1 is where the people are.
void paintPlace(Canvas c, Place place, double t, void Function(double depth, void Function() draw) layer) {
  switch (place) {
    case Place.stage:
      _stage(c, t, layer);
    case Place.night:
      _night(c, t, layer);
    case Place.rain:
      _rain(c, t, layer);
    case Place.sea:
      _sea(c, t, layer);
    case Place.snow:
      _snow(c, t, layer);
    case Place.city:
      _city(c, t, layer);
    case Place.home:
      _home(c, t, layer);
    case Place.sky || Place.garden:
      _sky(c, t, layer);
  }
}

typedef _Layer = void Function(double, void Function());

void _cloud(Canvas c, double x, double y, double s, Color color) {
  c.save();
  c..translate(x, y)..scale(s);
  final p = _fill(color);
  c..drawRRect(RRect.fromLTRBR(-78, 0, 82, 30, const Radius.circular(15)), p)..drawCircle(const Offset(-28, 2), 28, p)..drawCircle(const Offset(18, -8), 36, p)..drawCircle(const Offset(52, 6), 22, p);
  c.restore();
}

void _stage(Canvas c, double t, _Layer layer) {
  c.drawRect(_all, _down(const [Color(0xFF2A0B1B), Color(0xFF5A1730), Color(0xFF2A0B1B)], 0, 600));
  layer(.35, () {
    for (var i = 0; i < 22; i++) {
      final x = -150 + i * 60.0;
      c.drawRect(Rect.fromLTWH(x, -120, 60, 660), Paint()..shader = ui.Gradient.linear(Offset(x, 0), Offset(x + 60, 0), const [Color(0xFF6E1630), Color(0xFFA32A45), Color(0xFF5B1027)], const [0, .45, 1]));
    }
    // A row of bulbs that take turns.
    for (var i = 0; i < 16; i++) {
      final o = Offset(-30 + i * 68.0, 40 + sin(i * .42) * 14), on = .45 + .55 * (.5 + .5 * sin(t * 3 + i * 1.6));
      c..drawCircle(o, 20, _fill(const Color(0xFFFFD98A).withValues(alpha: .16 * on)))..drawCircle(o, 6.5, _fill(Color.lerp(const Color(0xFFB07A3A), const Color(0xFFFFF0C2), on)!));
    }
  });
  layer(.8, () {
    c.drawRect(const Rect.fromLTWH(-160, 500, 1280, 260), _down(const [Color(0xFF7A4528), Color(0xFF3B1D14)], 500, 640));
    for (var i = -8; i <= 8; i++) {
      c.drawLine(Offset(480 + i * 72.0, 500), Offset(480 + i * 130.0, 700), _line(const Color(0x552A130C), 3));
    }
  });
  layer(.6, () {
    for (final (x, to, color, k) in const [(60.0, 300.0, Color(0xFFFFE3A0), 0.0), (900.0, 660.0, Color(0xFFFFC7D4), 2.0), (480.0, 480.0, Color(0xFFBFD6FF), 4.0)]) {
      final sway = sin(t * .9 + k) * 46;
      c.drawPath(Path()..moveTo(x - 12, -60)..lineTo(x + 12, -60)..lineTo(to + 150 + sway, 640)..lineTo(to - 150 + sway, 640)..close(),
          Paint()..shader = ui.Gradient.linear(Offset(x, -60), Offset(to, 640), [color.withValues(alpha: .34), color.withValues(alpha: .03)]));
    }
  });
}

void _stars(Canvas c, double t, int n, double below) {
  for (var i = 0; i < n; i++) {
    c.drawCircle(Offset(_any(i) * 960, _any(i, 1) * below), 1.2 + _any(i, 2) * 2, _fill(Colors.white.withValues(alpha: .35 + .6 * (.5 + .5 * sin(t * (1 + _any(i, 3) * 2) + i)))));
  }
}

void _hills(Canvas c, double y, Color color, double wave) =>
    c.drawPath(Path()..moveTo(-160, y)..quadraticBezierTo(60, y - wave, 300, y - 20)..quadraticBezierTo(540, y + wave * .4, 740, y - 30)..quadraticBezierTo(920, y - wave, 1120, y)..lineTo(1120, 760)..lineTo(-160, 760)..close(), _fill(color));

void _night(Canvas c, double t, _Layer layer) {
  c.drawRect(_all, _down(const [Color(0xFF0D1238), Color(0xFF2B2B68), Color(0xFF6B4A84)], 0, 520));
  _stars(c, t, 70, 380);
  const moon = Offset(480, 116);
  c..drawCircle(moon, 170, Paint()..shader = ui.Gradient.radial(moon, 170, const [Color(0x66FFF3C4), Color(0x00FFF3C4)]))..drawCircle(moon, 56, _fill(const Color(0xFFFFF1C9)));
  for (final (x, y, r) in const [(-18.0, -14.0, 11.0), (16.0, 10.0, 14.0), (-10.0, 24.0, 7.0)]) {
    c.drawCircle(moon + Offset(x, y), r, _fill(const Color(0xFFF0DCA4)));
  }
  // A star falls now and then.
  final f = (t / 5) % 1 * 5;
  if (f < 1) c.drawLine(Offset(140 + f * 300, 50 + f * 110), Offset(90 + f * 300, 31 + f * 110), _line(Colors.white.withValues(alpha: 1 - f), 3));
  layer(.3, () => _hills(c, 430, const Color(0xFF2A2E5E), 90));
  layer(.6, () => _hills(c, 490, const Color(0xFF1C2147), 60));
  layer(1, () {
    for (var i = 0; i < 12; i++) {
      final o = Offset(_any(i, 5) * 960 + sin(t * .8 + i) * 24, 400 + _any(i, 6) * 170 + cos(t + i * 2) * 14), on = .5 + .5 * sin(t * 2.2 + i * 1.9);
      c..drawCircle(o, 11, _fill(const Color(0xFFFFE98A).withValues(alpha: .22 * on)))..drawCircle(o, 3, _fill(const Color(0xFFFFF4B8).withValues(alpha: on)));
    }
  });
}

void _rain(Canvas c, double t, _Layer layer) {
  c.drawRect(_all, _down(const [Color(0xFF4A5A70), Color(0xFF7D8FA3), Color(0xFFA8B4BE)], 0, 520));
  for (final (x, y, s, v) in const [(80.0, 70.0, 1.6, 7.0), (420.0, 50.0, 1.9, 5.0), (760.0, 84.0, 1.7, 6.0), (1010.0, 40.0, 1.5, 8.0)]) {
    _cloud(c, (x + t * v) % 1260 - 130, y, s, const Color(0xFF5D6C80));
  }
  layer(.35, () => _hills(c, 420, const Color(0xFF63798A), 70));
  layer(.7, () {
    _hills(c, 500, const Color(0xFF4B6A5E), 30);
    for (final (x, y, w) in const [(140.0, 560.0, 190.0), (480.0, 580.0, 240.0), (830.0, 556.0, 180.0)]) {
      c.drawOval(Rect.fromCenter(center: Offset(x, y), width: w, height: w * .16), _fill(const Color(0xFF8FA9B8)));
      final k = (t * .9 + x) % 1;
      c.drawOval(Rect.fromCenter(center: Offset(x, y), width: w * k * .8, height: w * k * .12), _line(Colors.white.withValues(alpha: .7 * (1 - k)), 2.5));
    }
  });
}

void _sea(Canvas c, double t, _Layer layer) {
  c.drawRect(_all, _down(const [Color(0xFF58B7E6), Color(0xFFA9E0F0), Color(0xFFFFF0CF)], 0, 340));
  const sun = Offset(470, 92);
  c..drawCircle(sun, 150, Paint()..shader = ui.Gradient.radial(sun, 150, const [Color(0xAAFFF4CF), Color(0x00FFF4CF)]))..drawCircle(sun, 42, _fill(const Color(0xFFFFF3C6)));
  _cloud(c, (150 + t * 5) % 1160 - 100, 86, .8, const Color(0xE6FFFFFF));
  _cloud(c, (760 + t * 4) % 1160 - 100, 130, .7, const Color(0xE6FFFFFF));
  layer(.3, () {
    c.drawRect(const Rect.fromLTWH(-160, 320, 1280, 300), _down(const [Color(0xFF2E93BE), Color(0xFF35B3C4)], 320, 520));
    c.save();
    c..translate((t * 9 + 620) % 1200 - 120, 322 + sin(t * 1.4) * 3)..rotate(sin(t * 1.2) * .04);
    c..drawPath(Path()..moveTo(-44, 0)..lineTo(44, 0)..lineTo(28, 20)..lineTo(-30, 20)..close(), _fill(const Color(0xFFB4483E)))
      ..drawPath(Path()..moveTo(2, -84)..lineTo(2, -6)..lineTo(46, -6)..close(), _fill(const Color(0xFFFFFBF2)))
      ..drawPath(Path()..moveTo(-4, -70)..lineTo(-4, -6)..lineTo(-34, -6)..close(), _fill(const Color(0xFFF2E3CF)));
    c.restore();
  });
  layer(.55, () {
    for (final (y, k, color) in const [(366.0, 0.0, Color(0xFF49BACD)), (412.0, 1.7, Color(0xFF63CBD4)), (456.0, 3.1, Color(0xFF8ADDDD))]) {
      final p = Path()..moveTo(-160, y);
      for (var x = -160.0; x < 1120; x += 80) {
        p.quadraticBezierTo(x + 40, y - 15 + sin(t * 1.5 + x * .01 + k) * 9, x + 80, y);
      }
      c.drawPath(p..lineTo(1120, 640)..lineTo(-160, 640)..close(), _fill(color));
    }
  });
  layer(.9, () {
    final y = 520 + sin(t * 1.1) * 8;
    c.drawPath(Path()..moveTo(-160, y - 12)..quadraticBezierTo(300, y - 34, 560, y - 6)..quadraticBezierTo(860, y + 14, 1120, y - 16)..lineTo(1120, 760)..lineTo(-160, 760)..close(), _fill(const Color(0xCCFFFFFF)));
    c.drawPath(Path()..moveTo(-160, y)..quadraticBezierTo(300, y - 22, 560, y + 6)..quadraticBezierTo(860, y + 26, 1120, y - 4)..lineTo(1120, 760)..lineTo(-160, 760)..close(), _fill(const Color(0xFFF2D7A0)));
  });
}

void _snow(Canvas c, double t, _Layer layer) {
  c.drawRect(_all, _down(const [Color(0xFF8FB4D9), Color(0xFFC9DDF0), Color(0xFFF3F1F7)], 0, 460));
  layer(.3, () {
    for (final (x, h) in const [(120.0, 230.0), (400.0, 290.0), (700.0, 250.0), (960.0, 300.0)]) {
      c..drawPath(Path()..moveTo(x - 260, 460)..lineTo(x, 460 - h)..lineTo(x + 260, 460)..close(), _fill(const Color(0xFF9FB3CF)))
        ..drawPath(Path()..moveTo(x - 80, 460 - h * .69)..lineTo(x, 460 - h)..lineTo(x + 80, 460 - h * .69)..lineTo(x + 34, 460 - h * .74)..lineTo(x, 460 - h * .62)..lineTo(x - 36, 460 - h * .74)..close(), _fill(Colors.white));
    }
  });
  layer(.6, () {
    for (final (x, s) in const [(60.0, 1.2), (190.0, .8), (480.0, .7), (800.0, .9), (915.0, 1.25)]) {
      for (var k = 0; k < 3; k++) {
        final y = 480 - k * 58 * s, w = (86 - k * 20) * s;
        c..drawPath(Path()..moveTo(x - w, y)..lineTo(x, y - 96 * s)..lineTo(x + w, y)..close(), _fill(const Color(0xFF39705D)))
          ..drawPath(Path()..moveTo(x - w * .42, y - 56 * s)..lineTo(x, y - 96 * s)..lineTo(x + w * .42, y - 56 * s)..quadraticBezierTo(x, y - 40 * s, x - w * .42, y - 56 * s)..close(), _fill(const Color(0xFFF7FAFF)));
      }
    }
    _hills(c, 490, const Color(0xFFF4F7FD), 34);
  });
}

void _city(Canvas c, double t, _Layer layer) {
  c.drawRect(_all, _down(const [Color(0xFF38306B), Color(0xFFA85A7E), Color(0xFFFFB57A)], 0, 500));
  _stars(c, t, 22, 160);
  void houses(int n, double width, double top, Color color, double lit, int seed) {
    for (var i = 0; i < n; i++) {
      final x = -170 + i * width, y = top + _any(i, seed) * 130, w = width - 8;
      c.drawRect(Rect.fromLTRB(x, y, x + w, 640), _fill(color));
      for (var wy = y + 18; wy < 520; wy += 34) {
        for (var wx = x + 13; wx < x + w - 18; wx += 27) {
          final on = _any((wx + wy * 3).round(), seed) + .08 * sin(t * .4 + wx) > .5;
          c.drawRect(Rect.fromLTWH(wx, wy, 13, 18), _fill(on ? const Color(0xFFFFDC8C).withValues(alpha: lit) : const Color(0x22000000)));
        }
      }
    }
  }

  layer(.25, () => houses(15, 86, 190, const Color(0xFF6A4478), .55, 11));
  layer(.5, () => houses(11, 118, 280, const Color(0xFF3C2C58), .95, 12));
  layer(.85, () {
    c..drawRect(const Rect.fromLTWH(-160, 500, 1280, 260), _fill(const Color(0xFF2C2440)))..drawRect(const Rect.fromLTWH(-160, 496, 1280, 12), _fill(const Color(0xFF8A7A95)));
    for (var i = 0; i < 9; i++) {
      c.drawRect(Rect.fromLTWH(-140 + i * 150.0, 574, 74, 8), _fill(const Color(0xFFF2D9A0)));
    }
    c.save();
    c.translate((t * 90) % 1500 - 260, 540);
    c..drawRRect(RRect.fromLTRBR(-74, -34, 74, 4, const Radius.circular(14)), _fill(const Color(0xFFF0B93F)))..drawPath(Path()..moveTo(-44, -32)..lineTo(-26, -62)..lineTo(24, -62)..lineTo(46, -32)..close(), _fill(const Color(0xFFF0B93F)))
      ..drawPath(Path()..moveTo(-33, -34)..lineTo(-20, -55)..lineTo(20, -55)..lineTo(34, -34)..close(), _fill(const Color(0xFFBFE0E4)))
      ..drawCircle(const Offset(-42, 4), 14, _fill(const Color(0xFF1B1626)))..drawCircle(const Offset(42, 4), 14, _fill(const Color(0xFF1B1626)))..drawCircle(const Offset(74, -17), 5, _fill(const Color(0xFFFFF6D8)));
    c.restore();
    for (final x in const [40.0, 480.0, 920.0]) {
      c..drawLine(Offset(x, 500), Offset(x, 250), _line(const Color(0xFF1B1626), 8))..drawCircle(Offset(x, 240), 60, Paint()..shader = ui.Gradient.radial(Offset(x, 240), 60, const [Color(0x99FFE3A0), Color(0x00FFE3A0)]))..drawCircle(Offset(x, 240), 15, _fill(const Color(0xFFFFF0C2)));
    }
  });
}

void _home(Canvas c, double t, _Layer layer) {
  layer(.45, () {
    c.drawRect(_all, _down(const [Color(0xFFF3D9B5), Color(0xFFE9BE93)], 0, 560));
    for (var i = 0; i < 17; i++) {
      c.drawRect(Rect.fromLTWH(-160 + i * 80.0, -120, 34, 700), _fill(const Color(0x18FFFFFF)));
    }
    // The window, with the evening outside.
    const w = Rect.fromLTWH(365, 90, 230, 210);
    c..drawRect(w.inflate(14), _fill(const Color(0xFFFFFBF2)))..drawRect(w, _down(const [Color(0xFF5BA9D6), Color(0xFFFFD9A8)], 90, 300))..drawCircle(const Offset(530, 210), 24, _fill(const Color(0xFFFFF1C9)));
    c..save()..clipRect(w);
    _cloud(c, 330 + (t * 6) % 340, 150, .5, const Color(0xDDFFFFFF));
    c..restore()..drawRect(const Rect.fromLTWH(475, 90, 10, 210), _fill(const Color(0xFFFFFBF2)))..drawRect(const Rect.fromLTWH(365, 190, 230, 10), _fill(const Color(0xFFFFFBF2)));
    for (final s in const [-1.0, 1.0]) {
      final x = 480 + s * 160;
      c.drawPath(Path()..moveTo(x, 62)..lineTo(x - s * 74, 62)..quadraticBezierTo(x - s * (52 + sin(t) * 3), 220, x + s * 8, 330)..close(), _fill(const Color(0xFFB4485A)));
    }
    c.drawLine(const Offset(295, 60), const Offset(665, 60), _line(const Color(0xFF7A4528), 9));
    for (final (x, y, a) in const [(90.0, 130.0, Color(0xFF6FAF9A)), (190.0, 190.0, Color(0xFFE2725B)), (770.0, 180.0, Color(0xFF7C8FC0)), (870.0, 120.0, Color(0xFFF0B93F))]) {
      c..drawRect(Rect.fromCenter(center: Offset(x, y), width: 78, height: 96), _fill(const Color(0xFF7A4528)))..drawRect(Rect.fromCenter(center: Offset(x, y), width: 60, height: 78), _fill(const Color(0xFFFFFBF2)))
        ..drawCircle(Offset(x, y - 8), 14, _fill(a))..drawArc(Rect.fromCenter(center: Offset(x, y + 34), width: 46, height: 46), pi, pi, true, _fill(a));
    }
  });
  layer(.75, () {
    c.drawRect(const Rect.fromLTWH(-160, 520, 1280, 240), _fill(const Color(0xFF9A5F3B)));
    // A lamp and a plant.
    c..drawLine(const Offset(42, 540), const Offset(42, 330), _line(const Color(0xFF5A3A2A), 9))..drawCircle(const Offset(42, 320), 120, Paint()..shader = ui.Gradient.radial(const Offset(42, 320), 120, const [Color(0x88FFE9B0), Color(0x00FFE9B0)]))
      ..drawPath(Path()..moveTo(12, 280)..lineTo(72, 280)..lineTo(96, 344)..lineTo(-12, 344)..close(), _fill(const Color(0xFFFFE3A0)));
    for (var k = -3; k <= 3; k++) {
      c.save();
      c..translate(912, 470)..rotate(k * .3 + sin(t + k) * .03);
      c.drawPath(Path()..moveTo(0, 0)..quadraticBezierTo(-24, -70, 0, -140)..quadraticBezierTo(24, -70, 0, 0)..close(), _fill(k.isEven ? const Color(0xFF3B7F53) : const Color(0xFF2F6E49)));
      c.restore();
    }
    c.drawPath(Path()..moveTo(872, 462)..lineTo(952, 462)..lineTo(938, 550)..lineTo(886, 550)..close(), _fill(const Color(0xFFC4643F)));
  });
}

void _sky(Canvas c, double t, _Layer layer) {
  c.drawRect(_all, _down(const [Color(0xFF3F8FD6), Color(0xFF9AD0F0), Color(0xFFFFDCC4)], 0, 600));
  layer(.2, () {
    for (final (i, color) in const [Color(0xFFE76F6F), Color(0xFFF2A65A), Color(0xFFF7DC6F), Color(0xFF7DC98A), Color(0xFF6FA8E0), Color(0xFFA088D0)].indexed) {
      c.drawArc(Rect.fromCircle(center: const Offset(480, 560), radius: 470 - i * 15), pi, pi, false, _line(color.withValues(alpha: .55), 15));
    }
  });
  for (final (x, y, s, v, d) in const [(100.0, 120.0, 1.1, 9.0, .3), (480.0, 70.0, .8, 7.0, .2), (820.0, 170.0, 1.2, 10.0, .4), (300.0, 260.0, .9, 12.0, .5), (980.0, 300.0, 1.0, 13.0, .5)]) {
    layer(d, () => _cloud(c, (x + t * v) % 1200 - 120, y, s, const Color(0xEEFFFFFF)));
  }
  layer(.4, () {
    for (var i = 0; i < 6; i++) {
      final x = (i * 190 + t * (34 + i * 3)) % 1180 - 100, y = 150 + i * 29 % 130 + sin(t * 1.3 + i) * 16, w = 7 + sin(t * 8 + i) * 9;
      c.drawPath(Path()..moveTo(x - 22, y - w)..quadraticBezierTo(x - 9, y - 9, x, y)..quadraticBezierTo(x + 9, y - 9, x + 22, y - w), _line(const Color(0xFF2C3E5E), 4));
    }
  });
  layer(.9, () {
    for (final (x, y, s) in const [(0.0, 560.0, 2.2), (300.0, 580.0, 2.4), (640.0, 572.0, 2.5), (960.0, 560.0, 2.2)]) {
      _cloud(c, x + sin(t * .5 + x) * 10, y, s, Colors.white);
    }
  });
}

/// What falls in front of the people.
void paintWeather(Canvas c, Place place, double t) {
  if (place == Place.rain) {
    for (var i = 0; i < 90; i++) {
      final y = (_any(i, 1) * 760 + t * (700 + _any(i, 2) * 260)) % 760 - 80, x = _any(i) * 1060 - y * .12;
      c.drawLine(Offset(x, y), Offset(x - 4, y + 26), _line(const Color(0xFFDDEBF5).withValues(alpha: .3 + _any(i, 3) * .4), 2.4));
    }
  } else if (place == Place.snow) {
    for (var i = 0; i < 80; i++) {
      final y = (_any(i, 1) * 680 + t * (40 + _any(i, 2) * 60)) % 680 - 40, x = _any(i) * 1000 - 20 + sin(t * .9 + i) * 22;
      c.drawCircle(Offset(x, y), 2 + _any(i, 3) * 5, _fill(Colors.white.withValues(alpha: .9)));
    }
  }
}

/// The light of a place on the people: (colour, how much).
(Color, double) lightOf(Place place) => switch (place) {
  Place.night => (const Color(0xFF1B2160), .2),
  Place.rain => (const Color(0xFF4A5A70), .22),
  Place.city => (const Color(0xFF5A2A5E), .18),
  Place.stage => (const Color(0xFFFFE3A0), .06),
  _ => (const Color(0xFFFFFFFF), 0),
};

/// [thing] rising from between the people. [part]: how much of it there is, 0 to 1.
void paintThings(Canvas c, Thing thing, double t, double part) {
  for (var i = 0; i < 16; i++) {
    final k = (t * (.16 + _any(i, 2) * .1) + _any(i, 1)) % 1, s = 11 + _any(i, 4) * 13;
    final alpha = part * min(1, min(k * 5, (1 - k) * 3)), side = i.isEven ? 90 + _any(i) * 130 : 740 + _any(i) * 130;
    c.save();
    c..translate((i % 5 == 0 ? 440 + _any(i) * 80 : side) + sin(t * 1.4 + i * 2) * 22, 560 - k * 560)..rotate(sin(t * 1.2 + i) * .25)..scale(s / 12);
    Paint p(Color color) => _fill(color.withValues(alpha: alpha));
    switch (thing) {
      case Thing.heart:
        c.drawPath(Path()..moveTo(0, 13)..cubicTo(-26, -6, -12, -22, 0, -9)..cubicTo(12, -22, 26, -6, 0, 13)..close(), p(i % 3 == 0 ? const Color(0xFFFFA3B5) : const Color(0xFFF0506E)));
      case Thing.star:
        final star = Path();
        for (var v = 0; v < 10; v++) {
          final o = Offset.fromDirection(-pi / 2 + v * pi / 5, v.isEven ? 14 : 6);
          v == 0 ? star.moveTo(o.dx, o.dy) : star.lineTo(o.dx, o.dy);
        }
        c.drawPath(star..close(), p(const Color(0xFFFFE07A)));
      case Thing.note:
        final color = [const Color(0xFFFFE9B8), const Color(0xFFF2B63C), const Color(0xFFFFB3C4)][i % 3], stroke = _line(color.withValues(alpha: alpha), 3.4);
        c..drawOval(Rect.fromCenter(center: const Offset(-6, 12), width: 13, height: 10), p(color))..drawLine(const Offset(-1, 11), const Offset(-1, -14), stroke);
        if (i.isEven) {
          c..drawOval(Rect.fromCenter(center: const Offset(12, 8), width: 13, height: 10), p(color))..drawLine(const Offset(17, 7), const Offset(17, -18), stroke)..drawLine(const Offset(-1, -13), const Offset(17, -17), stroke..strokeWidth = 6);
        } else {
          c.drawPath(Path()..moveTo(-1, -14)..quadraticBezierTo(12, -8, 9, 3), stroke);
        }
      case Thing.flower:
        for (var v = 0; v < 5; v++) {
          c.drawCircle(Offset.fromDirection(v * 2 * pi / 5, 8), 6.5, p(i % 3 == 0 ? const Color(0xFFFFF7E6) : const Color(0xFFF29CA8)));
        }
        c.drawCircle(Offset.zero, 5, p(const Color(0xFFF2B63C)));
      case Thing.balloon:
        final color = [const Color(0xFFF0506E), const Color(0xFF6FA8E0), const Color(0xFFF2B63C), const Color(0xFF7DC98A)][i % 4];
        c..drawPath(Path()..moveTo(0, 17)..quadraticBezierTo(-6, 28, 1, 40), _line(Colors.white.withValues(alpha: alpha * .7), 1.5))..drawOval(Rect.fromCenter(center: Offset.zero, width: 27, height: 33), p(color))
          ..drawOval(Rect.fromCenter(center: const Offset(-6, -7), width: 6, height: 9), p(const Color(0xCCFFFFFF)));
    }
    c.restore();
  }
}
