import 'dart:math';

import 'package:material_ui/material_ui.dart';

const stage = Color(0xFF170B12);
const card = Color(0xFF2A1620);
const cardLine = Color(0xFF5E3A3E);
const wine = Color(0xFF7D1428);
const wineLine = Color(0xFFC0485A);
const gold = Color(0xFFF0C067);
const cream = Color(0xFFFFF3E0);
const soft = Color(0xFFE3CFC0);
const ink = Color(0xFF1D1204);
const warn = Color(0xFFFFB4A8);

const serif = 'Cinzel';

ThemeData jokerTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: gold, brightness: Brightness.dark).copyWith(
    primary: gold, onPrimary: ink, surface: stage, onSurface: cream,
    secondaryContainer: wine, onSecondaryContainer: cream, error: const Color(0xFFFF9C8F),
  );
  OutlineInputBorder field(Color c, [double w = 1]) => OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c, width: w));
  return ThemeData(
    colorScheme: scheme,
    fontFamily: 'Plex',
    scaffoldBackgroundColor: stage,
    textTheme: ThemeData.dark().textTheme.apply(fontFamily: 'Plex', bodyColor: cream, displayColor: cream),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 54),
        backgroundColor: Colors.transparent, foregroundColor: ink, disabledForegroundColor: const Color(0xFFA8987C),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontFamily: 'Plex', fontSize: 17, fontWeight: FontWeight.w700),
      ).copyWith(
        backgroundBuilder: (_, states, child) => Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: LinearGradient(
              begin: Alignment.topCenter, end: Alignment.bottomCenter,
              colors: states.contains(WidgetState.disabled) ? const [Color(0xFF3A2D1C), Color(0xFF2E2317)] : const [Color(0xFFF3D58F), Color(0xFFC98F35)],
            ),
          ),
          child: child,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: cream, minimumSize: const Size(64, 48), side: const BorderSide(color: Color(0x99E3B45B)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: gold, minimumSize: const Size(48, 48))),
    inputDecorationTheme: InputDecorationTheme(
      filled: true, fillColor: const Color(0xFF241019),
      border: field(const Color(0xFF8A6D3B)), enabledBorder: field(const Color(0xFF8A6D3B)), focusedBorder: field(gold, 2),
      hintStyle: const TextStyle(color: Color(0xFFA8987C)),
      helperStyle: const TextStyle(color: soft), errorMaxLines: 3,
    ),
    snackBarTheme: const SnackBarThemeData(backgroundColor: cream, contentTextStyle: TextStyle(fontFamily: 'Plex', color: ink, fontSize: 15), behavior: SnackBarBehavior.floating),
    dialogTheme: const DialogThemeData(backgroundColor: card),
    navigationBarTheme: const NavigationBarThemeData(backgroundColor: Color(0xFF22111A), indicatorColor: wine),
  );
}

const inputStyle = TextStyle(color: cream, fontSize: 17);

TextStyle title(double size, [Color color = cream]) =>
    TextStyle(fontFamily: serif, fontSize: size, height: 1.12, fontWeight: FontWeight.w700, color: color);

Path _path(void Function(Path) draw) {
  final p = Path();
  draw(p);
  return p;
}

/// Theatre curtains, drawn on a 390x300 grid and scaled to the width, or squeezed into [height].
class Curtains extends StatelessWidget {
  const Curtains({super.key, this.height});
  final double? height;
  @override
  Widget build(BuildContext context) => height == null
      ? const AspectRatio(aspectRatio: 390 / 300, child: CustomPaint(painter: _CurtainPainter()))
      : SizedBox(width: double.infinity, height: height, child: const CustomPaint(painter: _CurtainPainter()));
}

class _CurtainPainter extends CustomPainter {
  const _CurtainPainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / 390, size.height / 300);
    canvas.drawPath(_path((p) => p..lineTo(390, 0)..lineTo(390, 40)..cubicTo(330, 90, 260, 104, 195, 104)..cubicTo(130, 104, 60, 90, 0, 40)..close()), Paint()..color = wine);
    for (final right in [false, true]) {
      if (right) {
        canvas.translate(390, 0);
        canvas.scale(-1, 1);
      }
      canvas.drawPath(_path((p) => p..lineTo(120, 0)..cubicTo(110, 120, 70, 220, 0, 290)..close()), Paint()..color = const Color(0xFFA31A30));
      canvas.drawPath(_path((p) => p..moveTo(40, 0)..lineTo(75, 0)..cubicTo(70, 90, 45, 170, 0, 230)..lineTo(0, 190)..cubicTo(28, 130, 40, 70, 40, 0)..close()), Paint()..color = const Color(0xFF6B0F20));
      canvas.drawPath(_path((p) => p..moveTo(0, 290)..cubicTo(70, 220, 110, 120, 120, 0)), Paint()..color = gold..style = PaintingStyle.stroke..strokeWidth = 3);
    }
  }

  @override
  bool shouldRepaint(_CurtainPainter old) => false;
}

/// The joker's hat, on a 200x150 grid.
class Hat extends StatelessWidget {
  const Hat({super.key, required this.width, this.bells = const Color(0xFFF3D58F)});
  final double width;
  final Color bells;
  @override
  Widget build(BuildContext context) => SizedBox(width: width, height: width * .75, child: CustomPaint(painter: HatPainter(bells)));
}

class HatPainter extends CustomPainter {
  const HatPainter([this.bells = const Color(0xFFF3D58F)]);
  final Color bells;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 200);
    void fill(int c, void Function(Path) draw) => canvas.drawPath(_path(draw), Paint()..color = Color(c));
    fill(0xFFB3202C, (p) => p..moveTo(100, 122)..lineTo(50, 122)..cubicTo(50, 82, 42, 62, 16, 76)..cubicTo(22, 28, 80, 22, 100, 70)..close());
    fill(0xFF3A2A20, (p) => p..moveTo(100, 122)..lineTo(150, 122)..cubicTo(150, 82, 158, 62, 184, 76)..cubicTo(178, 28, 120, 22, 100, 70)..close());
    fill(0xFFD43A3F, (p) => p..moveTo(68, 122)..cubicTo(66, 74, 76, 42, 102, 14)..cubicTo(126, 46, 134, 78, 132, 122)..close());
    fill(0x38000000, (p) => p..moveTo(102, 14)..cubicTo(126, 46, 134, 78, 132, 122)..lineTo(104, 122)..cubicTo(112, 84, 110, 46, 102, 14)..close());
    fill(0xFFE3B45B, (p) => p..addPolygon(const [
      Offset(46, 118), Offset(154, 118), Offset(150, 136), Offset(134, 146), Offset(117, 136),
      Offset(100, 148), Offset(83, 136), Offset(66, 146), Offset(50, 136),
    ], true));
    for (final c in const [Offset(16, 80), Offset(184, 80), Offset(102, 13)]) {
      canvas.drawCircle(c, 9, Paint()..color = bells);
    }
  }

  @override
  bool shouldRepaint(HatPainter old) => old.bells != bells;
}

/// The top of a page with room for it: curtains, the hat, and the page's name.
class StageTop extends StatelessWidget {
  const StageTop(this.name, {super.key, this.above, this.back = false});
  final String name;

  /// A small line over the name.
  final String? above;
  final bool back;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Stack(children: [
      Curtains(height: top + 190),
      Padding(
        padding: EdgeInsets.fromLTRB(28, top + 42, 28, 18),
        child: Column(children: [
          const SizedBox(width: double.infinity),
          const Hat(width: 104),
          const SizedBox(height: 16),
          if (above != null) Text(above!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: gold)),
          // Between the curtains, not over them.
          Padding(padding: const EdgeInsets.symmetric(horizontal: 34), child: FittedBox(fit: BoxFit.scaleDown, child: Text(name, style: title(32)))),
        ]),
      ),
      if (back) Positioned(top: top + 8, left: 12, child: const RoundBack()),
    ]);
  }
}

class RoundBack extends StatelessWidget {
  const RoundBack({super.key});
  @override
  Widget build(BuildContext context) => const CircleAvatar(radius: 22, backgroundColor: Color(0xCC170B12), child: BackButton(color: cream));
}

/// Gold, silver and bronze, for the first three places.
const crownColors = [gold, Color(0xFFD3D9E2), Color(0xFFD18F5F)];

class Crown extends StatelessWidget {
  const Crown(this.place, {super.key, this.size = 40});
  final int place;
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size * .8, child: CustomPaint(painter: _CrownPainter(crownColors[place - 1])));
}

class _CrownPainter extends CustomPainter {
  const _CrownPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    final dark = Color.lerp(color, Colors.black, .28)!, light = Color.lerp(color, Colors.white, .45)!;
    canvas.drawPath(_path((p) => p..addPolygon(const [Offset(14, 58), Offset(8, 22), Offset(31, 40), Offset(50, 10), Offset(69, 40), Offset(92, 22), Offset(86, 58)], true)), Paint()..color = color);
    canvas.drawPath(_path((p) => p..addPolygon(const [Offset(50, 10), Offset(69, 40), Offset(92, 22), Offset(86, 58), Offset(50, 58)], true)), Paint()..color = dark.withValues(alpha: .45));
    canvas.drawRRect(RRect.fromLTRBR(14, 62, 86, 75, const Radius.circular(4)), Paint()..color = dark);
    for (final c in const [Offset(8, 20), Offset(50, 9), Offset(92, 20)]) {
      canvas.drawCircle(c, 6.5, Paint()..color = light);
    }
  }

  @override
  bool shouldRepaint(_CrownPainter old) => old.color != color;
}

/// Curtains, then the photo or the hat, the text, and the buttons at the bottom.
/// Scrolls when the keyboard is open.
class StageScreen extends StatelessWidget {
  const StageScreen({super.key, required this.children, this.photo = false, this.hat = 190, this.bottom});
  final List<Widget> children;
  final bool photo;
  final double hat;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    return Scaffold(
      body: LayoutBuilder(builder: (context, box) {
        // Against the whole screen, so nothing shrinks when the keyboard opens.
        final screen = MediaQuery.sizeOf(context), small = screen.height < 700;
        final circle = (screen.height * .332).clamp(150.0, max(150.0, screen.width * .72)).toDouble();
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            child: Stack(children: [
              const Positioned(top: 0, left: 0, right: 0, child: Curtains()),
              Container(
                constraints: BoxConstraints(minHeight: box.maxHeight),
                padding: EdgeInsets.fromLTRB(26, small ? 48 : photo ? 96 : hat < 150 ? 72 : 120, 26, 28 + safe.bottom),
                child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Column(children: [
                    if (photo)
                      Container(
                        width: circle, height: circle,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          image: DecorationImage(image: AssetImage('assets/images/logo.jpg'), fit: BoxFit.cover),
                          boxShadow: [BoxShadow(color: Color(0x59E3B45B), blurRadius: 60, offset: Offset(0, 18))],
                        ),
                      )
                    else
                      Hat(width: small ? hat * .7 : hat),
                    SizedBox(height: photo ? 34 : 28),
                    ...children,
                  ]),
                  if (bottom != null) Padding(padding: const EdgeInsets.only(top: 28), child: SizedBox(width: double.infinity, child: bottom)),
                ]),
              ),
            ]),
          ),
        );
      }),
    );
  }
}

void toast(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));

Future<bool> confirm(BuildContext context, String title, String body, String action) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title), content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(action)),
        ],
      ),
    ) ?? false;
