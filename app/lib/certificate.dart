import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import 'backend.dart';
import 'celebrate.dart';
import 'course.dart';
import 'opening.dart';
import 'scene.dart' show loadParts, saveParts;
import 'theme.dart';

const teacher = 'Moustafa Abu El-Majd';
const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

/// The day this phone first congratulated the student, so the certificate never changes its date.
Future<DateTime> certificateDay(String userId, int level) async {
  final id = 'certificate-$userId-$level', kept = await loadParts(id);
  if (kept != null && kept.length == 3) return DateTime(kept[0], kept[1], kept[2]);
  final now = DateTime.now();
  saveParts(id, [now.year, now.month, now.day]).ignore();
  return now;
}

/// Takes the certificate as a picture. Replaced in tests, which have no phone.
Future<bool> Function(ui.Image picture, String name, bool send) keepCertificate = _keep;
Future<bool> _keep(ui.Image picture, String name, bool send) async {
  final png = await picture.toByteData(format: ui.ImageByteFormat.png);
  return Device.certificate(png!.buffer.asUint8List(), name, send: send);
}

/// The certificate of a finished level. Students cannot take screenshots, so it is saved or sent from here.
class CertificateScreen extends StatefulWidget {
  const CertificateScreen({super.key, required this.userId, required this.name, required this.level, required this.points});
  final String userId, name;
  final Level level;
  final num points;
  @override
  State<CertificateScreen> createState() => _CertificateScreenState();
}

class _CertificateScreenState extends State<CertificateScreen> {
  final _paper = GlobalKey();
  DateTime? _day;
  bool _busy = false, _saved = false;

  @override
  void initState() {
    super.initState();
    certificateDay(widget.userId, widget.level.id).then((d) { if (mounted) setState(() => _day = d); });
  }

  Future<void> _take(bool send) async {
    if (_busy || _day == null) return;
    setState(() => _busy = true);
    try {
      final picture = await (_paper.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
      final file = 'The Joker ${widget.level.name}'.replaceAll(RegExp(r'[^A-Za-z0-9 ]'), '').trim();
      final saved = await keepCertificate(picture, file, send);
      picture.dispose();
      if (mounted && saved) setState(() => _saved = true);
    } catch (_) {
      if (mounted) toast(context, 'The certificate was not saved. Try again.');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Fireworks(
      sound: false, // heard on the page before
      bursts: 5,
      child: SafeArea(child: Column(children: [
        const Padding(padding: EdgeInsets.fromLTRB(12, 10, 12, 0), child: Align(alignment: Alignment.centerLeft, child: RoundBack())),
        Expanded(child: Center(child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: InteractiveViewer(
            clipBehavior: Clip.none, maxScale: 4,
            child: DecoratedBox(
              decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x55F0C067), blurRadius: 40)]),
              child: FittedBox(child: RepaintBoundary(key: _paper, child: Certificate(name: widget.name, level: widget.level, points: widget.points, day: _day))),
            ),
          ),
        ))),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            FilledButton.icon(onPressed: _busy || _saved ? null : () => _take(false), icon: Icon(_saved ? Icons.check_rounded : Icons.download_rounded), label: Text(_saved ? 'Saved in your photos' : 'Save to my photos')),
            const SizedBox(height: 10),
            OutlinedButton.icon(onPressed: _busy ? null : () => _take(true), icon: const Icon(Icons.send_rounded), label: const Text('Send it')),
          ]),
        ),
      ])),
    ),
  );
}

const _width = 1414.0, _height = 1000.0;
const _goldFill = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFBE7B0), Color(0xFFE0AC4C), Color(0xFFB57E2C)]);

Widget _golden(Widget child) => ShaderMask(blendMode: BlendMode.srcIn, shaderCallback: _goldFill.createShader, child: child);
Widget _text(String s, double size, Color color, {String font = 'Plex', double space = 0, FontWeight weight = FontWeight.w400, double height = 1.25}) =>
    Text(s, textAlign: TextAlign.center, maxLines: 1, style: TextStyle(fontFamily: font, fontSize: size, color: color, letterSpacing: space, fontWeight: weight, height: height));

/// The paper itself, a stage, always drawn 1414 × 1000.
class Certificate extends StatelessWidget {
  const Certificate({super.key, required this.name, required this.level, required this.points, this.day});
  final String name;
  final Level level;
  final num points;
  final DateTime? day;

  Widget _signed(Widget top, String under) => SizedBox(width: 290, child: Column(children: [
    SizedBox(height: 62, child: Center(child: FittedBox(child: top))),
    Container(height: 1.5, color: gold),
    const SizedBox(height: 9),
    _text(under, 19, soft, space: 1),
  ]));

  @override
  Widget build(BuildContext context) => MediaQuery.withNoTextScaling(
    child: Material(
      type: MaterialType.transparency,
      child: SizedBox(width: _width, height: _height, child: Stack(children: [
        const Positioned.fill(child: CustomPaint(painter: _StagePainter())),
        Positioned.fill(top: 170, child: Column(children: [
          const Hat(width: 122),
          const SizedBox(height: 12),
          _golden(_text('CERTIFICATE', 86, Colors.white, font: 'Cinzel', space: 12, weight: FontWeight.w700, height: 1)),
          const SizedBox(height: 10),
          _text('OF ACHIEVEMENT', 25, cream, space: 9),
          const SizedBox(height: 30),
          _text('This certificate is proudly given to', 27, soft),
          SizedBox(
            height: 136, width: 960,
            child: FittedBox(fit: BoxFit.scaleDown, child: _golden(Padding(padding: const EdgeInsets.symmetric(horizontal: 30), child: _text(name, 104, Colors.white, font: 'Vibes', height: 1.3)))),
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: 960, height: 46,
            child: FittedBox(fit: BoxFit.scaleDown, child: _text('for finishing Level ${level.number}, ${level.name}, with ${gradeText(points)} points.', 32, cream, weight: FontWeight.w500)),
          ),
        ])),
        Positioned(left: 0, right: 0, bottom: 112, child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          _signed(_text(day == null ? ' ' : '${day!.day} ${_months[day!.month - 1]} ${day!.year}', 27, cream, weight: FontWeight.w500), 'Date'),
          const SizedBox(width: 250),
          _signed(_text(teacher, 40, cream, font: 'Vibes', height: 1.1), 'Teacher'),
        ])),
        const Positioned.fill(child: CustomPaint(painter: _MedalPainter())),
      ])),
    ),
  );
}

class _StagePainter extends CustomPainter {
  const _StagePainter();
  @override
  void paint(Canvas c, Size s) {
    c.clipRect(Offset.zero & s);
    final all = Offset.zero & s;
    c.drawRect(all, Paint()..shader = const RadialGradient(center: Alignment(0, -.1), radius: .85, colors: [Color(0xFF4A1526), Color(0xFF210C15), Color(0xFF12070C)]).createShader(all));
    for (final (x, q) in [(420.0, .16), (994.0, -.16), (707.0, 0.0)]) {
      c..save()..translate(x, 0)..rotate(-q);
      final beam = Path()..moveTo(-26, 0)..lineTo(26, 0)..lineTo(230, 1050)..lineTo(-230, 1050)..close();
      c..drawPath(beam, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x30FFE9B0), Color(0x00FFE9B0)]).createShader(const Rect.fromLTWH(-230, 0, 460, 1000)))..restore();
    }
    final floor = Rect.fromLTWH(0, 900, _width, 100);
    c.drawRect(floor, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF6A3A20), Color(0xFF2A130A)]).createShader(floor));
    for (var i = -12; i <= 12; i++) {
      c.drawLine(Offset(_width / 2 + i * 70, 900), Offset(_width / 2 + i * 105, 1000), Paint()..color = const Color(0x55140603)..strokeWidth = 3);
    }
    c.drawLine(const Offset(0, 900), const Offset(_width, 900), Paint()..color = gold..strokeWidth = 3);
    for (final r in [false, true]) {
      c..save()..translate(r ? _width - 175 : 0, 0);
      DrapePainter(right: r, folds: 5).paint(c, const Size(175, 1000));
      c.restore();
    }
    const ValancePainter(bows: 7).paint(c, const Size(_width, 170));
  }

  @override
  bool shouldRepaint(_StagePainter old) => false;
}

class _MedalPainter extends CustomPainter {
  const _MedalPainter();
  @override
  void paint(Canvas c, Size s) => _medal(c, const Offset(_width / 2, 800), 62, const Color(0xFFFBE7B0), const Color(0xFFC48D36));
  @override
  bool shouldRepaint(_MedalPainter old) => false;
}

/// A star-edged medal with the hat.
void _medal(Canvas c, Offset o, double r, Color a, Color b) {
  for (final s in [-1.0, 1.0]) {
    c..save()..translate(o.dx, o.dy)..rotate(s * .32);
    c.drawPath(Path()..moveTo(-r * .34, 0)..lineTo(r * .34, 0)..lineTo(r * .34, r * 1.95)..lineTo(0, r * 1.62)..lineTo(-r * .34, r * 1.95)..close(), Paint()..color = s < 0 ? wine : Color.lerp(wine, Colors.black, .18)!);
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
