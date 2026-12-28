import 'package:material_ui/material_ui.dart';

const night = Color(0xFF14223F);
const deep = Color(0xFF0D1629);
const burgundy = Color(0xFF5B1826);
const gold = Color(0xFFE3B45B);
const goldText = Color(0xFFF0C878);
const cream = Color(0xFFF4E9D2);
const ink = Color(0xFF1B1408);

const serif = 'Playfair';

ThemeData jokerTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: gold, brightness: Brightness.dark).copyWith(
    primary: gold, onPrimary: ink, surface: night, onSurface: cream,
    secondaryContainer: burgundy, onSecondaryContainer: cream, error: const Color(0xFFFF9C8F),
  );
  final field = OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none);
  return ThemeData(
    colorScheme: scheme,
    fontFamily: 'Plex',
    scaffoldBackgroundColor: night,
    textTheme: ThemeData.dark().textTheme.apply(fontFamily: 'Plex', bodyColor: cream, displayColor: cream),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 54),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontFamily: 'Plex', fontSize: 17, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: cream, minimumSize: const Size(64, 48), side: const BorderSide(color: Color(0x88F0C878)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: goldText, minimumSize: const Size(48, 48))),
    inputDecorationTheme: InputDecorationTheme(
      filled: true, fillColor: cream, border: field,
      hintStyle: const TextStyle(color: Color(0xFF75684F)),
      helperStyle: const TextStyle(color: cream), errorMaxLines: 3,
    ),
    snackBarTheme: const SnackBarThemeData(backgroundColor: cream, contentTextStyle: TextStyle(fontFamily: 'Plex', color: ink, fontSize: 15), behavior: SnackBarBehavior.floating),
    dialogTheme: const DialogThemeData(backgroundColor: Color(0xFF1C2D50)),
    navigationBarTheme: const NavigationBarThemeData(backgroundColor: deep, indicatorColor: burgundy),
  );
}

const inputStyle = TextStyle(color: ink, fontSize: 17);

TextStyle title(double size, [Color color = cream]) =>
    TextStyle(fontFamily: serif, fontSize: size, height: 1.12, fontWeight: FontWeight.w700, color: color);

/// London at night, drawn on a 390x420 grid and scaled to the width.
class City extends StatelessWidget {
  const City({super.key, this.towerLeft = false});
  final bool towerLeft;
  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 390 / 420,
    child: CustomPaint(painter: _CityPainter(towerLeft)),
  );
}

class _CityPainter extends CustomPainter {
  _CityPainter(this.towerLeft);
  final bool towerLeft;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final k = size.width / 390;
    canvas.scale(k);
    if (towerLeft) {
      canvas.translate(390, 0);
      canvas.scale(-1, 1);
    }
    Paint fill(int c) => Paint()..color = Color(c);
    void poly(int c, List<double> p) => canvas.drawPath(
      Path()..addPolygon([for (var i = 0; i < p.length; i += 2) Offset(p[i], p[i + 1])], true), fill(c));
    void box(int c, double l, double t, double r, double b) => canvas.drawRect(Rect.fromLTRB(l, t, r, b), fill(c));

    const sky = Rect.fromLTWH(0, 0, 390, 420);
    canvas.drawRect(sky, Paint()..shader = const LinearGradient(
      begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [night, Color(0xFF4A4468)]).createShader(sky));
    final moon = Path()..addOval(Rect.fromCircle(center: const Offset(92, 96), radius: 34));
    final bite = Path()..addOval(Rect.fromCircle(center: const Offset(106, 88), radius: 30));
    canvas.drawPath(Path.combine(PathOperation.difference, moon, bite), fill(0xFFF7DFA5));
    poly(0xFF2A3357, [0, 420, 0, 330, 34, 330, 34, 300, 70, 300, 70, 336, 112, 336, 112, 310, 150, 310, 150, 350, 200, 350, 200, 320, 238, 320, 238, 420]);
    box(0xFFC08A3E, 262, 170, 336, 420);
    box(0xFF8E5F2A, 310, 170, 336, 420);
    box(0xFFD9A552, 262, 96, 336, 158);
    box(0xFFA87432, 310, 96, 336, 158);
    box(0xFFD9A552, 254, 158, 344, 170);
    poly(0xFF5B2230, [256, 96, 342, 96, 318, 52, 280, 52]);
    poly(0xFF5B2230, [284, 52, 314, 52, 299, 6]);
    canvas.drawCircle(const Offset(299, 127), 25, fill(0xFFFFF3CF));
    final hand = Paint()..color = const Color(0xFF2A1A12)..strokeWidth = 3..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(299, 127), const Offset(299, 110), hand);
    canvas.drawLine(const Offset(299, 127), const Offset(311, 133), hand);
    for (final x in [274.0, 288.0, 302.0]) {
      box(0xFF8E5F2A, x, 190, x + 4, 420);
    }
  }

  @override
  bool shouldRepaint(_CityPainter old) => old.towerLeft != towerLeft;
}

/// City on top, burgundy panel below. Scrolls when the keyboard is open.
class CityScreen extends StatelessWidget {
  const CityScreen({super.key, required this.children, this.photo = false, this.bottom});
  final List<Widget> children;
  final bool photo;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(builder: (context, box) {
        final cityH = (box.maxHeight * .36).clamp(120.0, 330.0);
        const r = 100.0;
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            child: Stack(children: [
              const Positioned(top: 0, left: 0, right: 0, child: City()),
              Container(
                margin: EdgeInsets.only(top: cityH),
                constraints: BoxConstraints(minHeight: box.maxHeight - cityH),
                padding: EdgeInsets.fromLTRB(26, photo ? r + 22 : 36, 26, 28 + MediaQuery.paddingOf(context).bottom),
                decoration: const BoxDecoration(color: burgundy, borderRadius: BorderRadius.vertical(top: Radius.circular(36))),
                child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Column(children: children),
                  if (bottom != null) Padding(padding: const EdgeInsets.only(top: 28), child: SizedBox(width: double.infinity, child: bottom)),
                ]),
              ),
              if (photo)
                Positioned(
                  top: cityH - r, left: 0, right: 0,
                  child: const Center(child: CircleAvatar(radius: r, backgroundImage: AssetImage('assets/images/logo.jpg'))),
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
