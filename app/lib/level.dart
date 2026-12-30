import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'backend.dart';
import 'celebrate.dart';
import 'course.dart';
import 'conversation.dart';
import 'joker.dart';
import 'sheet.dart';
import 'theme.dart';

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

  int? _place;

  @override
  Future<void> load() async {
    await super.load();
    try {
      final all = places([...await sheet.api.call('ranking', {'p_level': level.id}) as List]);
      final mine = all.where((p) => p.$2.any((s) => s['user_id'] == sheet.userId)).firstOrNull?.$1;
      if (mounted) setState(() => _place = mine);
    } catch (_) {
      // The page is fine without it.
    }
  }

  Future<void> _open(Widget page) async {
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) await load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: CustomScrollView(slivers: [
      LevelTop(level),
      SliverPadding(
        padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.paddingOf(context).bottom + 24),
        sliver: SliverList.list(children: [
          _Progress(
            level, sheet.next, data == null ? widget.points : pointsIn(data!['lectures'] as Map), _place,
            grades: () => _open(sheet), ranking: () => _open(RankingScreen(sheet.api, level)),
          ),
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
            for (var n = 1; n <= count; n++) LectureCard(n, onTap: () => _open(LessonScreen(sheet.api, level, n))),
        ]),
      ),
    ]),
  );
}

/// A page's top with the level's picture; the way back stays when it scrolls.
class LevelTop extends StatelessWidget {
  const LevelTop(this.level, {super.key});
  final Level level;
  @override
  Widget build(BuildContext context) =>
      SliverAppBar(
        pinned: true, expandedHeight: 210, backgroundColor: stage, surfaceTintColor: Colors.transparent, leadingWidth: 68,
        leading: const Center(child: RoundBack()),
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
      );
}

class LectureCard extends StatelessWidget {
  const LectureCard(this.number, {super.key, required this.onTap, this.onRemove});
  final int number;
  final VoidCallback onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Material(
      color: card, clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: cardLine)),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
          child: Row(children: [
            Container(
              width: 52, height: 52, padding: const EdgeInsets.all(9), alignment: Alignment.center,
              decoration: BoxDecoration(color: gold.withValues(alpha: .14), borderRadius: BorderRadius.circular(14)),
              child: FittedBox(child: Text('$number', style: title(25, gold))),
            ),
            const SizedBox(width: 16),
            Expanded(child: Text('Lecture $number', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600))),
            if (onRemove != null) IconButton(tooltip: 'Remove lecture $number', icon: const Icon(Icons.delete_outline, color: warn), onPressed: onRemove),
            const Icon(Icons.chevron_right, color: soft),
          ]),
        ),
      ),
    ),
  );
}

/// The one card on the page that stands out: the total so far, and the way to the grades and the ranking.
class _Progress extends StatelessWidget {
  const _Progress(this.level, this.next, this.points, this.place, {required this.grades, required this.ranking});
  final Level level;
  final Level? next;
  final num points;
  final int? place;
  final VoidCallback grades, ranking;

  @override
  Widget build(BuildContext context) {
    final goal = level.goal, part = goal == null ? 0.0 : (points / goal).clamp(0, 1).toDouble();
    return Material(
      clipBehavior: Clip.antiAlias, color: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: const BorderSide(color: Color(0xFF9C7440))),
      child: Ink(
        decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF4A1828), Color(0xFF26121C)])),
        child: Column(children: [
          InkWell(
            onTap: grades,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
              child: Row(children: [
                SizedBox.square(
                  dimension: 112,
                  child: TweenAnimationBuilder(
                    tween: Tween<double>(begin: 0, end: part), duration: const Duration(milliseconds: 900), curve: Curves.easeOutCubic,
                    builder: (_, v, _) => CustomPaint(
                      painter: _RingPainter(v),
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: goal == null
                            ? const FittedBox(child: Icon(Icons.insights, color: gold))
                            // Rounded down: never 100 before the goal is really reached.
                            : FittedBox(child: Text('${(v * 100 + 1e-9).floor()}%', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700))),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 22),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Total progress', style: TextStyle(fontSize: 15, color: soft)),
                    const SizedBox(height: 4),
                    FittedBox(fit: BoxFit.scaleDown, child: Text(gradeText(points), style: title(36))),
                    Text(goal == null ? 'points so far' : 'of $goal points', style: const TextStyle(fontSize: 15, height: 1.5, color: soft)),
                    if (goal != null) ...[
                      const SizedBox(height: 8),
                      Text(goalText(level, next, points), style: const TextStyle(fontSize: 15, height: 1.35, fontWeight: FontWeight.w600, color: gold)),
                    ],
                  ]),
                ),
              ]),
            ),
          ),
          const Divider(height: 1, color: Color(0xFF6B4636)),
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: _action(const Icon(Icons.fact_check_outlined, color: gold, size: 22), 'Grades', grades)),
              const VerticalDivider(width: 1, color: Color(0xFF6B4636)),
              Expanded(
                child: _action(
                  place != null && place! <= 3 ? Crown(place!, size: 27) : const Icon(Icons.leaderboard_outlined, color: gold, size: 22),
                  place == null ? 'Ranking' : placeText(place!), ranking,
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _action(Widget icon, String name, VoidCallback onTap) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 16),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        icon,
        const SizedBox(width: 10),
        Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)))),
      ]),
    ),
  );
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.part);
  final double part;
  @override
  void paint(Canvas canvas, Size size) {
    const width = 9.0;
    final box = (Offset.zero & size).deflate(width / 2 + 1);
    final paint = Paint()..style = PaintingStyle.stroke..strokeWidth = width..strokeCap = StrokeCap.round;
    canvas.drawArc(box, 0, 2 * pi, false, paint..color = const Color(0x22FFF3E0));
    if (part <= 0) return;
    paint.shader = const SweepGradient(colors: [Color(0xFFC98F35), Color(0xFFF7DE9F), Color(0xFFC98F35)], transform: GradientRotation(-pi / 2)).createShader(box);
    canvas.drawArc(box, -pi / 2, 2 * pi * part, false, paint..color = gold);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.part != part;
}

/// The first three places for students, with their own; for admins every student.
class RankingScreen extends StatefulWidget {
  const RankingScreen(this.api, this.level, {super.key, this.admin = false});
  final Backend api;

  /// All levels together if null.
  final Level? level;
  final bool admin;
  @override
  State<RankingScreen> createState() => _RankingScreenState();
}

class _RankingScreenState extends State<RankingScreen> {
  List<(int, List<Map>)>? _places;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final level = widget.level?.id;
    try {
      final students = <Map>[...await widget.api.call('ranking', {'p_level': level}) as List];
      if (widget.admin) {
        final ranked = {for (final s in students) s['user_id']};
        for (final u in await widget.api.call('admin_users') as List) {
          // Someone still waiting for a code is not a student yet.
          if (u['activated_at'] == null || ranked.contains(u['user_id']) || (level != null && !openLevels(u).contains(level))) continue;
          students.add({'user_id': u['user_id'], 'name': u['full_name'], 'points': 0});
        }
      }
      final all = places(students);
      if (!widget.admin) all.removeWhere((p) => p.$1 > 3 && !p.$2.any((s) => s['user_id'] == widget.api.userId));
      if (mounted) setState(() { _places = all; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = _places, level = widget.level;
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 24), children: [
          StageTop('Ranking', above: level == null ? 'All levels' : 'Level ${level.number}: ${level.name}', back: true),
          const SizedBox(height: 14),
          if (_error != null) Padding(padding: const EdgeInsets.all(20), child: Column(children: [Text(_error!, textAlign: TextAlign.center), TextButton(onPressed: _load, child: const Text('Try again'))]))
          else if (all == null) const Center(child: CircularProgressIndicator())
          else if (all.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Text(widget.admin ? 'No students yet.' : 'No one has points in this level yet.', textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, color: soft)))
          else for (final (n, who) in all) Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            // Everyone without points is last, not in a place.
            child: PlaceCard(who.first['points'] == 0 ? null : n, _onlyOwn(n, who), me: widget.api.userId),
          ),
        ]),
      ),
    );
  }

  /// Below the third place a student sees their own name only.
  List<Map> _onlyOwn(int n, List<Map> who) => widget.admin || n <= 3 ? who : [for (final s in who) if (s['user_id'] == widget.api.userId) s];
}

/// The best three of all levels together, on every student's first page.
class HonorBoard extends StatefulWidget {
  const HonorBoard(this.api, {super.key});
  final Backend api;
  @override
  State<HonorBoard> createState() => HonorBoardState();
}

class HonorBoardState extends State<HonorBoard> {
  List<(int, List<Map>)> _top = [];
  DateTime _next = DateTime(0);

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(HonorBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    load();
  }

  /// The first page is drawn again often; the board is read at most every two minutes.
  Future<void> load() async {
    if (DateTime.now().isBefore(_next)) return;
    _next = DateTime.now().add(const Duration(minutes: 2));
    try {
      final all = places([...await widget.api.call('ranking', {'p_level': null}) as List]);
      if (mounted) setState(() => _top = [...all.take(3)]);
    } catch (_) {
      _next = DateTime(0); // the page is fine without it
    }
  }

  @override
  Widget build(BuildContext context) => _top.isEmpty ? const SizedBox.shrink() : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Text('Honor board', style: title(27)),
    const SizedBox(height: 14),
    Material(
      color: card, clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: Color(0xFF9C7440))),
      child: Column(children: [
        for (final (n, who) in _top) ...[
          if (n > 1) const Divider(height: 1, color: cardLine),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(children: [
              Crown(n, size: 34),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final s in who)
                    Text.rich(TextSpan(text: '${s['name']}', children: [
                      if (s['user_id'] == widget.api.userId) const TextSpan(text: '  You', style: TextStyle(fontSize: 14, color: gold)),
                    ]), style: const TextStyle(fontSize: 16, height: 1.4, fontWeight: FontWeight.w600)),
                ]),
              ),
              const SizedBox(width: 12),
              Text(gradeText(who.first['points']), style: title(20, crownColors[n - 1])),
            ]),
          ),
        ],
      ]),
    ),
    const SizedBox(height: 28),
  ]);
}

/// One place of a ranking and who shares it. [place] is null for no points yet.
class PlaceCard extends StatelessWidget {
  const PlaceCard(this.place, this.who, {super.key, this.me});
  final int? place;
  final List<Map> who;
  final String? me;

  @override
  Widget build(BuildContext context) {
    final n = place;
    final top = n != null && n <= 3, color = top ? crownColors[n - 1] : soft;
    return Material(
      color: card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: top ? color : cardLine, width: top ? 1.5 : 1)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Row(children: [
          SizedBox(width: 50, child: Center(child: top ? Crown(n, size: 46) : Text(n == null ? '–' : '$n', style: title(23, soft)))),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(n == null ? 'No points yet' : placeText(n), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: color)),
              for (final s in who)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text.rich(TextSpan(text: '${s['name']}', children: [
                    if (s['user_id'] == me) const TextSpan(text: '  You', style: TextStyle(fontSize: 14, color: gold)),
                  ]), style: const TextStyle(fontSize: 17, height: 1.3, fontWeight: FontWeight.w600)),
                ),
            ]),
          ),
          const SizedBox(width: 12),
          Column(children: [
            Text(gradeText(who.first['points']), style: title(22, color)),
            const Text('points', style: TextStyle(fontSize: 13, color: soft)),
          ]),
        ]),
      ),
    );
  }
}

/// A level in a list: its name on the left, its picture melting in from the right.
class LevelCard extends StatelessWidget {
  const LevelCard(this.level, {super.key, this.open = true, this.done = false, this.newest = false, this.goal, this.side, required this.onTap});
  final Level level;

  /// [done]: the goal is reached. Only the [newest] such card moves, to spare the battery.
  final bool open, done, newest;
  final Widget? goal;

  /// Over the picture, in place of the lock.
  final Widget? side;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bright = open || done;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Semantics(
        button: true, label: bright ? null : 'Locked',
        child: Material(
          color: card, clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: bright ? gold : cardLine, width: bright ? 1.5 : 1)),
          child: InkWell(
            onTap: onTap,
            child: Stack(children: [
              // The picture fills the right side and melts into the card.
              Positioned(
                top: 0, bottom: 0, right: 0, width: 184,
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (r) => const LinearGradient(colors: [Colors.transparent, Colors.black], stops: [0, .42]).createShader(r),
                  child: Opacity(opacity: done ? .6 : open ? 1 : .45, child: Image.asset(level.image, fit: BoxFit.cover, excludeFromSemantics: true)),
                ),
              ),
              if (done) Positioned(top: 0, bottom: 0, right: 0, width: 184, child: Fireworks(moving: newest, bursts: 5)),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 124),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Level ${level.number}', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: bright ? gold : soft)),
                        const SizedBox(height: 5),
                        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(level.name, style: title(26, bright ? cream : soft))),
                        if (level.subtitle.isNotEmpty) Text(level.subtitle, style: title(15, soft).copyWith(height: 1.5)),
                        if (done) ...[
                          const SizedBox(height: 10),
                          const FittedBox(fit: BoxFit.scaleDown, child: Text('Congratulations!', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: gold))),
                          const Text('Level completed', style: TextStyle(fontSize: 14, height: 1.5)),
                        ] else if (goal != null)
                          Padding(padding: const EdgeInsets.only(top: 10), child: goal),
                      ]),
                    ),
                    SizedBox(
                      width: 146,
                      child: side ?? (done
                          ? const Center(child: CircleAvatar(radius: 26, backgroundColor: gold, child: Icon(Icons.emoji_events, color: ink, size: 28)))
                          : open ? null : const Center(child: CircleAvatar(radius: 23, backgroundColor: Color(0xCC170B12), child: Icon(Icons.lock_outline, color: cream, size: 23)))),
                    ),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// What is in one lecture, by skill.
class LessonScreen extends StatelessWidget {
  const LessonScreen(this.api, this.level, this.lecture, {super.key, this.edit = false});
  final Backend api;

  /// For admins.
  final bool edit;
  final Level level;
  final int lecture;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: ListView(
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 24),
      children: [
        StageTop('Lecture $lecture', above: 'Level ${level.number}: ${level.name}', back: true),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: _Tile(
            'Conversation', Icons.forum_outlined,
            onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ConversationScreen(api, level, lecture, edit: edit))),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: _Tile(
            'Performance', Icons.mic_external_on_outlined,
            onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ConversationScreen(api, level, lecture, edit: edit, song: true))),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: _Tile(
            'The Joker', Icons.style_outlined,
            onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => JokerScreen(api, level, lecture, edit: edit))),
          ),
        ),
      ],
    ),
  );
}

/// One part of a lecture.
class _Tile extends StatelessWidget {
  const _Tile(this.name, this.icon, {required this.onTap});
  final String name;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: wine, clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: gold)),
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          Container(
            width: 46, height: 46,
            decoration: BoxDecoration(color: gold.withValues(alpha: .14), borderRadius: BorderRadius.circular(13)),
            child: Icon(icon, color: gold, size: 25),
          ),
          const SizedBox(width: 16),
          Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)))),
          const Icon(Icons.chevron_right, color: gold),
        ]),
      ),
    ),
  );
}
