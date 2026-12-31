import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'course.dart';
import 'sounds.dart';
import 'theme.dart';

/// Fireworks behind [child]. Drawn once and still when not [moving], or when the phone asks for less motion.
class Fireworks extends StatefulWidget {
  const Fireworks({super.key, this.child, this.moving = true, this.bursts = 6, this.sound = true});
  final Widget? child;
  final bool moving, sound;
  final int bursts;
  @override
  State<Fireworks> createState() => _FireworksState();
}

class _FireworksState extends State<Fireworks> with SingleTickerProviderStateMixin {
  late final _time = AnimationController(vsync: this, duration: const Duration(seconds: 5), value: .3);

  @override
  void initState() {
    super.initState();
    if (widget.sound) play(Sound.win);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _run();
  }

  @override
  void didUpdateWidget(Fireworks old) {
    super.didUpdateWidget(old);
    _run();
  }

  void _run() {
    final move = widget.moving && !MediaQuery.disableAnimationsOf(context);
    if (move && !_time.isAnimating) _time.repeat();
    if (!move) _time..stop()..value = .3;
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(child: CustomPaint(painter: _Sky(_time, widget.bursts), child: widget.child));
}

class _Sky extends CustomPainter {
  _Sky(this.time, this.bursts) : super(repaint: time);
  final Animation<double> time;
  final int bursts;
  static const _colors = [gold, Color(0xFFFF6B7D), Color(0xFF7FD6E8), cream, Color(0xFFC79BFF)];

  @override
  void paint(Canvas canvas, Size size) {
    final reach = min(size.width, size.height) * .3;
    for (var i = 0; i < bursts; i++) {
      final r = Random(i * 7 + 3), color = _colors[i % _colors.length];
      final center = Offset(size.width * (.12 + .76 * ((i * .37 + .15) % 1)), size.height * (.12 + .26 * r.nextDouble()));
      final t = (time.value + i / bursts) % 1;
      if (t < .22) {
        // The rocket on its way up.
        final p = Curves.easeOut.transform(t / .22), y = size.height + (center.dy - size.height) * p;
        canvas.drawLine(Offset(center.dx, y), Offset(center.dx, min(size.height, y + reach * .28)), Paint()..color = color.withValues(alpha: .7)..strokeWidth = 2..strokeCap = StrokeCap.round);
        continue;
      }
      if (t > .85) continue;
      final p = (t - .22) / .63, spread = Curves.easeOutCubic.transform(p) * reach, fade = (1 - p * p).clamp(0.0, 1.0);
      for (var k = 0; k < 22; k++) {
        final angle = k / 22 * 2 * pi, far = spread * (k.isEven ? 1 : .62), way = Offset(cos(angle), sin(angle)), fall = Offset(0, reach * .3 * p * p);
        final end = center + way * far + fall, start = center + way * far * .78 + fall;
        final paint = Paint()..color = (k.isEven ? color : cream).withValues(alpha: fade)..strokeWidth = 2.2..strokeCap = StrokeCap.round;
        canvas.drawLine(start, end, paint);
        canvas.drawCircle(end, 1.8, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Sky old) => old.bursts != bursts;
}

/// Shown once when a student reaches a level's goal, and again when they tap that level.
class CelebrationScreen extends StatelessWidget {
  const CelebrationScreen(this.level, this.next, this.points, this.record, this.certificate, {super.key});
  final Level level;
  final Level? next;
  final num points;
  final Widget Function() record, certificate;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Fireworks(
      bursts: 8,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  child: Column(children: [
                    Container(
                      width: 176, height: 176,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle, border: Border.all(color: gold, width: 4),
                        boxShadow: [BoxShadow(color: gold.withValues(alpha: .35), blurRadius: 50)],
                        image: DecorationImage(image: AssetImage(level.image), fit: BoxFit.cover),
                      ),
                    ),
                    const SizedBox(height: 30),
                    FittedBox(child: Text('Congratulations!', style: title(38, gold))),
                    const SizedBox(height: 14),
                    Text('You finished ${level.name} with ${gradeText(points)} points.', textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, height: 1.5)),
                    const SizedBox(height: 4),
                    Text(next == null ? 'That was the last level. Well done!' : '${next!.name} is open for you now.', textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, height: 1.5, color: soft)),
                  ]),
                ),
              ),
            ),
            OutlinedButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => certificate())),
              icon: const Icon(Icons.workspace_premium_outlined), label: const Text('My certificate'),
            ),
            const SizedBox(height: 10),
            FilledButton(onPressed: () => Navigator.pop(context), child: Text(next == null ? 'Back to my levels' : 'Continue')),
            const SizedBox(height: 6),
            TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => record())), child: Text('See my grades in ${level.name}')),
          ]),
        ),
      ),
    ),
  );
}
