import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'dedication.dart';
import 'theme.dart';

/// Off in tests of other things.
bool showOpening = true;

/// The app has something to show behind the curtain.
final stageReady = ValueNotifier(false);

/// What everyone sees when the app starts: a curtain opens on the dedication, which stays while the app loads
/// and then gives way to the first page.
class OpeningCurtain extends StatefulWidget {
  const OpeningCurtain({super.key, required this.child});
  final Widget child;
  @override
  State<OpeningCurtain> createState() => _OpeningCurtainState();
}

class _OpeningCurtainState extends State<OpeningCurtain> with TickerProviderStateMixin {
  late final _open = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
  late final _leave = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
  bool _gone = !showOpening, _seen = false, _raised = false;

  @override
  void initState() {
    super.initState();
    if (_gone) return;
    stageReady.addListener(_try);
    _open.addStatusListener((s) { if (s == AnimationStatus.completed) setState(() => _raised = true); });
    _leave.addStatusListener((s) { if (s == AnimationStatus.completed) setState(() => _gone = true); });
    Future.delayed(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      MediaQuery.disableAnimationsOf(context) ? setState(() => _raised = true) : _open.forward();
    });
    // Long enough to be seen; never so long that a slow network hides what the app says about it.
    Future.delayed(const Duration(milliseconds: 4200), _enough);
    Future.delayed(const Duration(seconds: 9), _go);
  }

  void _enough() { _seen = true; _try(); }
  void _try() { if (_seen && stageReady.value) _go(); }

  void _go() {
    if (!mounted || _gone || _leave.isAnimating || _leave.isCompleted) return;
    if (MediaQuery.disableAnimationsOf(context)) return setState(() => _gone = true);
    _leave.forward();
  }

  @override
  void dispose() {
    stageReady.removeListener(_try);
    _open.dispose();
    _leave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
    // Always at the same place in the tree, so the app keeps its state when the curtain is gone.
    KeyedSubtree(key: const ValueKey('stage'), child: widget.child),
    if (!_gone) FadeTransition(
      key: const ValueKey('opening'),
      opacity: Tween(begin: 1.0, end: 0.0).animate(CurvedAnimation(parent: _leave, curve: Curves.easeInOut)),
      child: Stack(fit: StackFit.expand, children: [
        // Whoever has read it goes on with a tap.
        GestureDetector(
          behavior: HitTestBehavior.opaque, onTap: _enough,
          child: Material(
            color: stage,
            child: Column(children: [
              const Expanded(child: DedicationTab()),
              Padding(
                padding: EdgeInsets.fromLTRB(90, 4, 90, 22 + MediaQuery.paddingOf(context).bottom),
                child: Semantics(label: 'Loading', child: const LinearProgressIndicator(minHeight: 4, borderRadius: BorderRadius.all(Radius.circular(2)), color: gold, backgroundColor: cardLine)),
              ),
            ]),
          ),
        ),
        if (!_raised) _curtain(),
      ]),
    ),
  ]);

  Widget _curtain() => AnimatedBuilder(
    animation: _open,
      builder: (context, _) {
        final t = Curves.easeInOutCubic.transform(_open.value), size = MediaQuery.sizeOf(context);
        final words = 1 - Curves.easeOut.transform((_open.value / .28).clamp(0, 1));
        final up = Curves.easeIn.transform(((_open.value - .55) / .45).clamp(0, 1));
        Widget half(bool right) => Positioned(
          top: 0, bottom: 0, left: right ? null : 0, right: right ? 0 : null, width: size.width / 2 + 5,
          child: Transform(
            // Gathered to the side, then out of the picture.
            transform: Matrix4.translationValues((right ? 1 : -1) * size.width * .16 * up, 0, 0)..scaleByDouble(1 - .8 * t, 1, 1, 1),
            alignment: right ? Alignment.centerRight : Alignment.centerLeft,
            child: RepaintBoundary(child: CustomPaint(painter: DrapePainter(right: right))),
          ),
        );
        return AbsorbPointer(
          absorbing: t < .5,
          child: ExcludeSemantics(child: Stack(fit: StackFit.expand, children: [
            half(false), half(true),
            Positioned(
              top: -size.width * .34 * up, left: 0, right: 0, height: size.width * .3,
              child: const RepaintBoundary(child: CustomPaint(painter: ValancePainter())),
            ),
            if (words > 0) Opacity(
              opacity: words,
              child: Material(
                type: MaterialType.transparency,
                child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Hat(width: size.width * .42),
                  const SizedBox(height: 22),
                  Text('The Joker', style: title(42, gold).copyWith(shadows: const [Shadow(color: Color(0xAA000000), blurRadius: 14)])),
                  const SizedBox(height: 8),
                  const Text('Fluent Future', style: TextStyle(fontSize: 18, letterSpacing: 3, color: cream, shadows: [Shadow(color: Color(0xAA000000), blurRadius: 10)])),
                ])),
              ),
            ),
          ])),
        );
      },
  );
}

/// Half of a closed curtain: velvet in folds, with a gold edge where it meets the other half.
class DrapePainter extends CustomPainter {
  const DrapePainter({this.right = false, this.folds = 7});
  final bool right;
  final int folds;

  @override
  void paint(Canvas c, Size size) {
    if (right) {
      c
        ..translate(size.width, 0)
        ..scale(-1, 1);
    }
    c.clipRect(Offset.zero & size);
    final w = size.width / folds;
    for (var i = 0; i < folds; i++) {
      final wide = w * (1 + .16 * sin(i * 2.4)), r = Rect.fromLTWH(i * w - .5, 0, max(wide, w) + 1, size.height);
      c.drawRect(r, Paint()..shader = const LinearGradient(
        colors: [Color(0xFF3E0713), Color(0xFF8E1529), Color(0xFFBE2A40), Color(0xFF93172C), Color(0xFF4A0917)], stops: [0, .28, .47, .7, 1],
      ).createShader(r));
    }
    final all = Offset.zero & size;
    // Darker where the light of the stage does not reach.
    c.drawRect(all, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x99100308), Color(0x00100308), Color(0x00100308), Color(0x88100308)], stops: [0, .3, .72, 1]).createShader(all));
    final edge = Rect.fromLTWH(size.width - w * .16, 0, w * .16, size.height);
    c.drawRect(edge, Paint()..shader = const LinearGradient(colors: [Color(0xFF8A5B1C), Color(0xFFF7DC98), Color(0xFFB98132)]).createShader(edge));
    final hem = Rect.fromLTWH(0, size.height - w * .55, size.width, w * .22);
    c.drawRect(hem, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFF7DC98), Color(0xFF9A6A24)]).createShader(hem));
  }

  @override
  bool shouldRepaint(DrapePainter old) => old.right != right || old.folds != folds;
}

/// The short curtain along the top, hanging in bows with a gold fringe.
class ValancePainter extends CustomPainter {
  const ValancePainter({this.bows = 4});
  final int bows;

  @override
  void paint(Canvas c, Size size) {
    final w = size.width / bows, h = size.height;
    for (var i = 0; i < bows; i++) {
      final l = i * w;
      Path bow(double down) => Path()..moveTo(l - .6, 0)..lineTo(l + w + .6, 0)..lineTo(l + w + .6, h * .5 + down)..cubicTo(l + w * .8, h * .95 + down, l + w * .2, h * .95 + down, l - .6, h * .5 + down)..close();
      c
        ..drawPath(bow(h * .1), Paint()..color = const Color(0x66000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8))
        ..drawPath(bow(h * .06), Paint()..color = const Color(0xFFE3B45B));
      c.drawPath(bow(0), Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF5A0D1C), Color(0xFFB0243A), Color(0xFF7D1428)], stops: [0, .62, 1]).createShader(Rect.fromLTWH(l, 0, w, h * .85)));
      for (var k = 1; k < 4; k++) {
        final y = h * .2 * k;
        c.drawPath(Path()..moveTo(l, y * .5)..cubicTo(l + w * .25, y * 1.25, l + w * .75, y * 1.25, l + w, y * .5), Paint()..color = const Color(0x55300008)..style = PaintingStyle.stroke..strokeWidth = 2.5);
      }
    }
    for (var i = 0; i <= bows; i++) {
      c
        ..drawCircle(Offset(i * w, h * .5), h * .07, Paint()..color = const Color(0xFFF3D58F))
        ..drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(i * w, h * .7), width: h * .1, height: h * .3), Radius.circular(h * .04)), Paint()..color = const Color(0xFFD9A648));
    }
  }

  @override
  bool shouldRepaint(ValancePainter old) => old.bows != bows;
}
