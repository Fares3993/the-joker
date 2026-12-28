import 'package:material_ui/material_ui.dart';

const stage = Color(0xFF0B0807);
const card = Color(0xFF1D1512);
const cardLine = Color(0xFF4A3820);
const wine = Color(0xFF6E0F18);
const wineLine = Color(0xFFA5303A);
const gold = Color(0xFFE3B45B);
const cream = Color(0xFFF6EBD6);
const soft = Color(0xFFD9CBB2);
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
      filled: true, fillColor: const Color(0xFF1A1311),
      border: field(const Color(0xFF8A6D3B)), enabledBorder: field(const Color(0xFF8A6D3B)), focusedBorder: field(gold, 2),
      hintStyle: const TextStyle(color: Color(0xFFA8987C)),
      helperStyle: const TextStyle(color: soft), errorMaxLines: 3,
    ),
    snackBarTheme: const SnackBarThemeData(backgroundColor: cream, contentTextStyle: TextStyle(fontFamily: 'Plex', color: ink, fontSize: 15), behavior: SnackBarBehavior.floating),
    dialogTheme: const DialogThemeData(backgroundColor: card),
    navigationBarTheme: const NavigationBarThemeData(backgroundColor: Color(0xFF15100D), indicatorColor: wine),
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

/// Theatre curtains, drawn on a 390x300 grid and scaled to the width.
class Curtains extends StatelessWidget {
  const Curtains({super.key});
  @override
  Widget build(BuildContext context) => const AspectRatio(aspectRatio: 390 / 300, child: CustomPaint(painter: _CurtainPainter()));
}

class _CurtainPainter extends CustomPainter {
  const _CurtainPainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / 390);
    canvas.drawPath(_path((p) => p..lineTo(390, 0)..lineTo(390, 40)..cubicTo(330, 90, 260, 104, 195, 104)..cubicTo(130, 104, 60, 90, 0, 40)..close()), Paint()..color = wine);
    for (final right in [false, true]) {
      if (right) {
        canvas.translate(390, 0);
        canvas.scale(-1, 1);
      }
      canvas.drawPath(_path((p) => p..lineTo(120, 0)..cubicTo(110, 120, 70, 220, 0, 290)..close()), Paint()..color = const Color(0xFF8E1520));
      canvas.drawPath(_path((p) => p..moveTo(40, 0)..lineTo(75, 0)..cubicTo(70, 90, 45, 170, 0, 230)..lineTo(0, 190)..cubicTo(28, 130, 40, 70, 40, 0)..close()), Paint()..color = const Color(0xFF5A0B13));
      canvas.drawPath(_path((p) => p..moveTo(0, 290)..cubicTo(70, 220, 110, 120, 120, 0)), Paint()..color = gold..style = PaintingStyle.stroke..strokeWidth = 3);
    }
  }

  @override
  bool shouldRepaint(_CurtainPainter old) => false;
}

/// The joker's hat, on a 200x150 grid.
class Hat extends StatelessWidget {
  const Hat({super.key, required this.width});
  final double width;
  @override
  Widget build(BuildContext context) => SizedBox(width: width, height: width * .75, child: const CustomPaint(painter: _HatPainter()));
}

class _HatPainter extends CustomPainter {
  const _HatPainter();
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
      canvas.drawCircle(c, 9, Paint()..color = const Color(0xFFF3D58F));
    }
  }

  @override
  bool shouldRepaint(_HatPainter old) => false;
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
        final circle = (screen.height * .332).clamp(150.0, screen.width * .72);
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
