import 'package:material_ui/material_ui.dart';

import 'course.dart';
import 'sheet.dart';
import 'theme.dart';

class Skill {
  const Skill(this.name, this.icon);
  final String name;
  final IconData icon;
}

const skills = [
  Skill('Speaking', Icons.sms_outlined),
  Skill('Listening', Icons.headphones_outlined),
  Skill('Reading', Icons.menu_book_outlined),
  Skill('Writing', Icons.edit_outlined),
  Skill('Grammar', Icons.article_outlined),
];

/// One level: its picture, the student's progress, then its lectures.
class LevelScreen extends StatefulWidget {
  const LevelScreen(this.record, this.points, {super.key});
  final SheetScreen record;

  /// Known already from the home page, so the circle is right before the record has loaded.
  final num points;
  @override
  State<LevelScreen> createState() => _LevelScreenState();
}

class _LevelScreenState extends RecordState<LevelScreen> {
  @override
  SheetScreen get sheet => widget.record;
  Level get level => sheet.level;

  Future<void> _open(Widget page) async {
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) await load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: CustomScrollView(slivers: [
      SliverAppBar(
        pinned: true, expandedHeight: 210, backgroundColor: stage, surfaceTintColor: Colors.transparent, leadingWidth: 68,
        leading: const Center(child: CircleAvatar(radius: 22, backgroundColor: Color(0xCC170B12), child: BackButton(color: cream))),
        flexibleSpace: FlexibleSpaceBar(
          background: Stack(fit: StackFit.expand, children: [
            Image.asset(level.image, fit: BoxFit.cover, excludeFromSemantics: true),
            const DecoratedBox(decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x88170B12), Color(0x00170B12), Color(0xD9170B12), stage], stops: [0, .3, .72, 1]),
            )),
            Align(
              alignment: Alignment.bottomLeft,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Level ${level.number}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: gold)),
                  FittedBox(fit: BoxFit.scaleDown, child: Text(level.name, style: title(38))),
                ]),
              ),
            ),
          ]),
        ),
      ),
      SliverPadding(
        padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.paddingOf(context).bottom + 24),
        sliver: SliverList.list(children: [
          _Progress(level, sheet.next, data == null ? widget.points : pointsIn(data!['lectures'] as Map), () => _open(sheet)),
          const SizedBox(height: 28),
          Text('Lectures', style: title(23)),
          const SizedBox(height: 14),
          if (data == null)
            Center(
              child: error == null
                  ? const Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())
                  : Column(children: [Text(error!, textAlign: TextAlign.center), TextButton(onPressed: load, child: const Text('Try again'))]),
            )
          else if (count == 0)
            const Text('No lectures yet. Your teacher adds them.', style: TextStyle(fontSize: 16, height: 1.5, color: soft))
          else
            for (var n = 1; n <= count; n++) _lectureCard(n),
        ]),
      ),
    ]),
  );

  Widget _lectureCard(int n) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Material(
      color: card, clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: cardLine)),
      child: InkWell(
        onTap: () => _open(LessonScreen(level, n)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
          child: Row(children: [
            Container(
              width: 52, height: 52, padding: const EdgeInsets.all(9), alignment: Alignment.center,
              decoration: BoxDecoration(color: gold.withValues(alpha: .14), borderRadius: BorderRadius.circular(14)),
              child: FittedBox(child: Text('$n', style: title(25, gold))),
            ),
            const SizedBox(width: 16),
            Expanded(child: Text('Lecture $n', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600))),
            const Icon(Icons.chevron_right, color: soft),
          ]),
        ),
      ),
    ),
  );
}

/// The one card on the page that stands out: the total so far, and the way to the grades.
class _Progress extends StatelessWidget {
  const _Progress(this.level, this.next, this.points, this.onTap);
  final Level level;
  final Level? next;
  final num points;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final goal = level.goal, part = goal == null ? 0.0 : (points / goal).clamp(0, 1).toDouble();
    return Material(
      clipBehavior: Clip.antiAlias, color: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: const BorderSide(color: gold, width: 1.5)),
      child: Ink(
        decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF9A1B33), Color(0xFF4A1020)])),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 18),
            child: Column(children: [
              SizedBox.square(
                dimension: 176,
                child: TweenAnimationBuilder(
                  tween: Tween<double>(begin: 0, end: part), duration: const Duration(milliseconds: 900), curve: Curves.easeOutCubic,
                  builder: (_, v, _) => Stack(fit: StackFit.expand, children: [
                    CircularProgressIndicator(value: v, strokeWidth: 15, color: gold, backgroundColor: const Color(0x66170B12), strokeCap: StrokeCap.round),
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(30),
                        child: FittedBox(
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            // Rounded down: never 100 before the goal is really reached.
                            Text(goal == null ? gradeText(points) : '${(v * 100 + 1e-9).floor()}%', style: title(44)),
                            Text(goal == null ? 'points' : 'Total progress', style: const TextStyle(fontSize: 15, height: 1.5, color: soft)),
                          ]),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
              const SizedBox(height: 18),
              if (goal != null) ...[
                Text('${gradeText(points)} of $goal points', textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 3),
                Text(goalText(level, next, points), textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, height: 1.4, color: gold)),
                const SizedBox(height: 14),
              ],
              const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Flexible(child: Text('See all grades', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
                Icon(Icons.chevron_right, size: 22),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

/// What is in one lecture, by skill.
class LessonScreen extends StatelessWidget {
  const LessonScreen(this.level, this.lecture, {super.key});
  final Level level;
  final int lecture;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(backgroundColor: stage, surfaceTintColor: Colors.transparent, foregroundColor: cream),
    body: ListView(
      padding: EdgeInsets.fromLTRB(20, 4, 20, MediaQuery.paddingOf(context).bottom + 24),
      children: [
        Text('Level ${level.number}: ${level.name}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: gold)),
        const SizedBox(height: 4),
        Text('Lecture $lecture', style: title(34)),
        const SizedBox(height: 22),
        for (var i = 0; i < skills.length; i += 2)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(children: [
              Expanded(child: _SkillTile(level, lecture, skills[i], wide: i + 1 == skills.length)),
              if (i + 1 < skills.length) ...[const SizedBox(width: 12), Expanded(child: _SkillTile(level, lecture, skills[i + 1]))],
            ]),
          ),
      ],
    ),
  );
}

class _SkillTile extends StatelessWidget {
  const _SkillTile(this.level, this.lecture, this.skill, {this.wide = false});
  final Level level;
  final int lecture;
  final Skill skill;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final icon = Container(
      width: 46, height: 46,
      decoration: BoxDecoration(color: gold.withValues(alpha: .14), borderRadius: BorderRadius.circular(13)),
      child: Icon(skill.icon, color: gold, size: 25),
    );
    final name = FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(skill.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)));
    return Material(
      color: card, clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: cardLine)),
      child: InkWell(
        onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => SkillScreen(level, lecture, skill))),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: wide
              ? Row(children: [icon, const SizedBox(width: 16), Expanded(child: name), const Icon(Icons.chevron_right, color: soft)])
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [icon, const SizedBox(height: 14), name]),
        ),
      ),
    );
  }
}

class SkillScreen extends StatelessWidget {
  const SkillScreen(this.level, this.lecture, this.skill, {super.key});
  final Level level;
  final int lecture;
  final Skill skill;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(backgroundColor: stage, foregroundColor: cream, title: Text('Lecture $lecture: ${skill.name}', style: const TextStyle(fontSize: 17))),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 0, 32, 96),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(skill.icon, color: gold, size: 72),
          const SizedBox(height: 20),
          Text(skill.name, style: title(38, gold)),
          const SizedBox(height: 12),
          const Text('No lessons here yet. They will appear on this page as soon as your teacher adds them.', textAlign: TextAlign.center, style: TextStyle(fontSize: 16, height: 1.55)),
        ]),
      ),
    ),
  );
}
