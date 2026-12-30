import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'backend.dart';
import 'course.dart';
import 'paper.dart';
import 'student.dart' show latinDigits;
import 'theme.dart';

/// The student progress record of one level: a card for each lecture, then the total.
/// An admin's edits are saved at once; a student's go to an admin first.
class SheetScreen extends StatefulWidget {
  const SheetScreen({super.key, required this.api, required this.level, required this.userId, required this.name, this.studentNo, this.next, this.admin = false, this.closed = false});
  final Backend api;
  final Level level;

  /// The level after this one, which enough points here open.
  final Level? next;
  final String userId, name;
  final int? studentNo;

  /// [closed]: a level the student has finished. They can look, but not suggest changes.
  final bool admin, closed;
  @override
  State<SheetScreen> createState() => _SheetScreenState();
}

/// What the level page, the list and one lecture share: loading the record and keeping it fresh.
abstract class RecordState<T extends StatefulWidget> extends State<T> {
  SheetScreen get sheet;
  Backend get api => sheet.api;
  Map<String, dynamic>? data;
  String? error;
  bool _busy = false;
  late final StreamSubscription<void> _sub;

  @override
  void initState() {
    super.initState();
    _sub = api.authChanges.listen((_) => load(), onError: (Object _) {});
    load();
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }

  Map lecture(int n) => data!['lectures']['$n'] as Map? ?? const {};
  Map gradesIn(int n) => lecture(n)['grades'] as Map? ?? const {};
  bool isEmpty(int n) => gradesIn(n).isEmpty && (lecture(n)['notes'] as Map? ?? const {}).isEmpty && lostIn(lecture(n)) == 0 && !(data!['changes'] as Map).containsKey('$n');

  /// The lectures an admin added, and any that already have something in them.
  int get count => [
    data!['count'] as int? ?? 0,
    for (final k in [...(data!['lectures'] as Map).keys, ...(data!['changes'] as Map).keys])
      if (!isEmpty(int.parse('$k'))) int.parse('$k'),
  ].reduce(max);

  Future<void> load() async {
    try {
      final d = Map<String, dynamic>.from(await api.call('sheet', {'p_user_id': sheet.userId, 'p_level': sheet.level.id}));
      if (mounted) setState(() { data = d; error = null; });
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    }
  }

  /// Runs [action]; true if it went through.
  Future<bool> _do(Future<void> Function() action) async {
    setState(() { _busy = true; error = null; });
    try {
      await action();
      await load();
      return true;
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _page(String name, List<Widget> Function() children, Widget? Function() bottom) {
    final bar = data == null ? null : bottom();
    final top = StageTop(name, back: true);
    return Scaffold(
      body: data == null
          ? ListView(padding: EdgeInsets.zero, children: [
              top,
              const SizedBox(height: 50),
              if (error == null) const Center(child: CircularProgressIndicator()) else ...[
                Padding(padding: const EdgeInsets.symmetric(horizontal: 28), child: Text(error!, textAlign: TextAlign.center)),
                Center(child: TextButton(onPressed: load, child: const Text('Try again'))),
              ],
            ])
          : Column(children: [
              Expanded(
                child: ListView(padding: EdgeInsets.only(bottom: 20 + (bar == null ? MediaQuery.paddingOf(context).bottom : 0)), children: [
                  top,
                  for (final c in children()) Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: c),
                ]),
              ),
              if (error != null) Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 4), child: Text(error!, textAlign: TextAlign.center, style: const TextStyle(color: warn, fontWeight: FontWeight.w600))),
              if (bar != null) SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 14), child: SizedBox(width: double.infinity, child: bar))),
            ]),
    );
  }
}

class _SheetScreenState extends RecordState<SheetScreen> {
  @override
  SheetScreen get sheet => widget;

  Future<void> _setCount(int n) => _do(() => api.call('admin_set_lectures', {'p_level': widget.level.id, 'p_count': n}));

  Future<void> _remove(int n) async {
    if (!await confirm(context, 'Remove lecture $n?', 'It goes for every student in ${widget.level.name}. A student who already has grades in it keeps them.', 'Remove')) return;
    await _setCount(n - 1);
  }

  @override
  Widget build(BuildContext context) => _page('Progress record', () => [
    _head(),
    const SizedBox(height: 18),
    if (count == 0)
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 34),
        child: Text(widget.admin ? 'No lectures yet. Add the first one.' : 'No lectures yet. Your teacher adds them.', textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, color: soft)),
      ),
    for (var n = 1; n <= count; n++) Padding(padding: const EdgeInsets.only(bottom: 12), child: _card(n)),
    const SizedBox(height: 6),
    _total(),
  ], () => !widget.admin || count >= 99
      ? null
      : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FilledButton.icon(
            onPressed: _busy ? null : () => _setCount(count + 1),
            icon: const Icon(Icons.add, color: ink), label: const Text('Add lecture'),
          ),
          const SizedBox(height: 8),
          Text('Added for every student in ${widget.level.name}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: soft)),
        ]));

  Widget _head() => _Box(
    child: Column(children: [
      Row(children: [
        const Icon(Icons.person_outline, color: gold),
        const SizedBox(width: 12),
        Expanded(child: Text(widget.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
        if (widget.studentNo != null) Text('ID ${widget.studentNo}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: gold)),
      ]),
      const SizedBox(height: 12),
      Row(children: [
        const Icon(Icons.emoji_events_outlined, color: gold),
        const SizedBox(width: 12),
        Expanded(child: Text('Level ${widget.level.number}: ${widget.level.name}', style: const TextStyle(fontSize: 16))),
      ]),
    ]),
  );

  Widget _card(int n) {
    final grades = gradesIn(n), waiting = data!['changes']['$n']?['status'] == 'pending';
    return Material(
      color: card, clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: waiting ? gold : cardLine)),
      child: InkWell(
        onTap: () async {
          await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => LectureScreen(widget, n)));
          if (mounted) await load();
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 10, 16),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Lecture $n', style: title(20)),
                const SizedBox(height: 9),
                if (grades.isEmpty)
                  const Text('Not graded yet', style: TextStyle(fontSize: 14, color: soft))
                else
                  Wrap(spacing: 14, runSpacing: 7, children: [
                    for (final a in activities)
                      if (grades[a.key] != null)
                        Semantics(
                          label: '${a.name} ${gradeText(grades[a.key])}', excludeSemantics: true,
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(a.icon, size: 17, color: soft),
                            const SizedBox(width: 5),
                            Text(gradeText(grades[a.key]), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                          ]),
                        ),
                    if (lostIn(lecture(n)) > 0) Text('Holes −${lostIn(lecture(n))}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: warn)),
                  ]),
                if (waiting) const Padding(padding: EdgeInsets.only(top: 9), child: Text('Change waiting for approval', style: TextStyle(fontSize: 14, color: gold))),
              ]),
            ),
            const SizedBox(width: 10),
            if (grades.isNotEmpty)
              Column(children: [
                Text(gradeText(pointsIn({'$n': lecture(n)})), style: title(25, gold)),
                const Text('points', style: TextStyle(fontSize: 13, color: soft)),
              ])
            else if (widget.admin && n == count && isEmpty(n))
              IconButton(tooltip: 'Remove lecture $n', icon: const Icon(Icons.delete_outline, color: warn), onPressed: _busy ? null : () => _remove(n)),
            const Icon(Icons.chevron_right, color: soft),
          ]),
        ),
      ),
    );
  }

  Widget _total() {
    final points = pointsIn(data!['lectures'] as Map);
    return _Box(
      line: gold,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text('Level total', style: title(19))),
          Text(gradeText(points), style: title(28, gold)),
        ]),
        if (widget.level.goal != null) Padding(padding: const EdgeInsets.only(top: 14), child: GoalBar(widget.level, widget.next, points)),
      ]),
    );
  }
}

/// The grades and notes of one lecture.
class LectureScreen extends StatefulWidget {
  const LectureScreen(this.sheet, this.lecture, {super.key});
  final SheetScreen sheet;
  final int lecture;
  @override
  State<LectureScreen> createState() => _LectureScreenState();
}

class _LectureScreenState extends RecordState<LectureScreen> {
  @override
  SheetScreen get sheet => widget.sheet;
  bool _editing = false;

  /// The hole being made, while the pen moves.
  String? _fresh;

  /// Holes on the paper already but still on their way to the server.
  final _making = <String, dynamic>{};
  Map get _shown => _making.isEmpty ? _saved : {..._saved, 'holes': {...?_saved['holes'] as Map?, ..._making}};
  final _pen = PaperEdit();
  late final _grades = _pen.grades, _notes = _pen.notes;
  final _page1 = GlobalKey(), _paper = GlobalKey();

  /// How far the page is moved up, so the keyboard does not hide the cell.
  double _up = 0;

  @override
  void initState() {
    super.initState();
    _pen.moves.addListener(_follow);
  }

  int get _lecture => widget.lecture;
  Map<String, dynamic> get _where => {'p_user_id': sheet.userId, 'p_level': sheet.level.id, 'p_lecture': _lecture};
  Map get _saved => data!['lectures']['$_lecture'] as Map? ?? const {};
  Map get _savedGrades => _saved['grades'] as Map? ?? const {};
  Map get _savedNotes => _saved['notes'] as Map? ?? const {};
  Map? get _change => data!['changes']['$_lecture'] as Map?;
  bool get _pending => _change?['status'] == 'pending';

  @override
  void dispose() {
    _pen.dispose();
    super.dispose();
  }

  /// After the page is laid out: moves it so the cell is above the keyboard.
  void _follow() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final page = _page1.currentContext?.findRenderObject() as RenderBox?, paper = _paper.currentContext?.findRenderObject() as RenderBox?;
    if (!mounted || page == null || paper == null) return;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom, cell = _pen.bottom;
    var up = 0.0;
    if (_editing && keyboard > 0 && cell != null) {
      final y = paper.localToGlobal(Offset(0, paper.size.height * cell), ancestor: page).dy;
      up = max(0, y - (page.size.height - keyboard - 96));
    }
    if ((up - _up).abs() > 1) setState(() => _up = up);
  });

  void _write(String key, bool note) {
    _edit();
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _pen.write(key, note); });
  }

  void _cancel() {
    FocusScope.of(context).unfocus();
    setState(() { _editing = false; error = null; _up = 0; });
  }

  void _edit() {
    _pen.withNotes = sheet.admin;
    for (final a in activities) {
      final change = _pending && !sheet.admin ? _change!['grades'] as Map : const {};
      final g = change.containsKey(a.key) ? change[a.key] : _savedGrades[a.key];
      _grades[a.key]!.text = g == null ? '' : gradeText(g);
      _notes[a.key]!.text = _savedNotes[a.key] ?? '';
    }
    setState(() { _editing = true; error = null; });
  }

  Future<void> _run(String fn, Map<String, dynamic> p, String done) async {
    dynamic r;
    if (!await _do(() async => r = await api.call(fn, {..._where, ...p})) || !mounted) return;
    setState(() { _editing = false; _up = 0; });
    toast(context, r == false ? 'This change is not the same any more. Check it again.' : done);
  }

  Future<void> _save() async {
    final grades = <String, dynamic>{}, notes = <String, dynamic>{};
    for (final a in activities) {
      final t = latinDigits(_grades[a.key]!.text.trim()).replaceAll(RegExp('[,\u066B]'), '.');
      final g = num.tryParse(t);
      if (t.isNotEmpty && (g == null || !g.isFinite || g < 0 || g > (a.max ?? 1000))) {
        return setState(() => error = '${a.name} must be a number from 0 to ${a.max ?? 1000}.');
      }
      if (g != _savedGrades[a.key]) grades[a.key] = g;
      final n = _notes[a.key]!.text.trim();
      if (n != (_savedNotes[a.key] ?? '')) notes[a.key] = n;
    }
    FocusScope.of(context).unfocus();
    if (sheet.admin) {
      if (grades.isEmpty && notes.isEmpty) return _cancel();
      return _run('admin_save_sheet', {'p_grades': grades, 'p_notes': notes}, 'Saved');
    }
    if (grades.isNotEmpty) return _run('suggest_grades', {'p_grades': grades}, 'Sent to the admin');
    if (_change != null) return _run('withdraw_grades', {}, 'Change withdrawn');
    _cancel();
  }

  Future<void> _decide(bool approve) => _run(
    'admin_decide_grades', {'p_grades': _change!['grades'], 'p_approve': approve}, approve ? 'Approved and saved' : 'Declined');

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_editing,
    onPopInvokedWithResult: (gone, _) { if (!gone) _cancel(); },
    child: data == null ? _page('Lecture $_lecture', () => const [], () => null) : _view(context),
  );

  /// Everything on one screen, without scrolling: the paper takes the room that is left.
  Widget _view(BuildContext context) {
    final bar = _bottom(), top = MediaQuery.paddingOf(context).top, keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final typing = _editing && keyboard > 0, canWrite = !_editing && !_busy && _fresh == null && (sheet.admin || !sheet.closed);
    if (typing || _up > 0) _follow();
    final wrong = error == null ? null : Text(error!, textAlign: TextAlign.center, style: const TextStyle(color: warn, fontWeight: FontWeight.w600));
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Stack(key: _page1, fit: StackFit.expand, children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 180), curve: Curves.easeOut, transform: Matrix4.translationValues(0, -_up, 0),
          child: Stack(fit: StackFit.expand, children: [
            Positioned(top: 0, left: 0, right: 0, child: Curtains(height: top + 96)),
            SafeArea(
              maintainBottomViewPadding: true,
              child: Column(children: [
                SizedBox(
                  height: 58,
                  child: Row(children: [
                    const SizedBox(width: 12),
                    const RoundBack(),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(children: [const Hat(width: 40), const SizedBox(width: 10), Text('Lecture $_lecture', style: title(26))]),
                        ),
                      ),
                    ),
                    const SizedBox(width: 56),
                  ]),
                ),
                if (_change != null && !_editing) Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 0), child: _banner()),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Center(
                      child: RecordPaper(
                        key: _paper,
                        name: sheet.name, studentNo: sheet.studentNo, level: sheet.level.number, number: _lecture, lecture: _shown,
                        change: _pending ? _change!['grades'] as Map : const {}, fresh: _fresh, onDone: () { if (mounted) setState(() => _fresh = null); },
                        edit: _editing ? _pen : null, onCell: (note) => canWrite && (sheet.admin || !note) ? _write : null,
                        onHole: canWrite && sheet.admin ? (id) => _repair(id, _saved['holes'][id]['points'] as int) : null,
                      ),
                    ),
                  ),
                ),
                if (sheet.admin || !sheet.closed)
                  Padding(
                    padding: const EdgeInsets.only(top: 6, left: 16, right: 16),
                    child: FittedBox(fit: BoxFit.scaleDown, child: Text(_editing ? '' : sheet.admin ? (_shown['holes'] as Map? ?? const {}).isNotEmpty ? 'Tap a grade or a note to change it, or a hole to remove it' : 'Tap a grade or a note to change it' : 'Tap a grade to change it', style: const TextStyle(fontSize: 13, color: soft))),
                  ),
                Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: _total()),
                if (wrong != null && !typing) Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: wrong),
                Padding(padding: EdgeInsets.fromLTRB(16, bar == null ? 0 : 10, 16, 12), child: bar == null ? null : SizedBox(width: double.infinity, child: typing ? const SizedBox(height: 52) : bar)),
              ]),
            ),
          ]),
        ),
        if (typing)
          Positioned(
            left: 0, right: 0, bottom: keyboard,
            child: Material(
              color: card,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (wrong != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: wrong),
                  bar!,
                ]),
              ),
            ),
          ),
      ]),
    );
  }

  Future<void> _makeHole() async {
    final points = await askHole(context, lostIn(_saved));
    if (points == null || !mounted) return;
    final id = '${DateTime.now().millisecondsSinceEpoch}', at = freeSpots(holesFor(points), _saved, Random());
    // The pen comes at once; it does not wait for the internet.
    final hole = {'points': points, 'at': at};
    setState(() { _fresh = id; _making[id] = hole; });
    await _holes({id: hole}, points == 0 ? 'Hole made' : '$points points taken off');
    if (!mounted) return;
    setState(() {
      _making.remove(id);
      if ((_saved['holes'] as Map?)?[id] == null) _fresh = null; // it was not saved
    });
  }

  Future<void> _holes(Map<String, dynamic> holes, String done) => _run('admin_save_sheet', {'p_grades': <String, dynamic>{}, 'p_notes': <String, dynamic>{}, 'p_holes': holes}, done);

  Widget _total() {
    final lost = lostIn(_shown);
    return _Box(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: SizedBox(
        height: 44,
        child: Row(children: [
          Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text('Lecture total', style: title(17)))),
          if (lost > 0)
            Expanded(
              child: Align(alignment: Alignment.centerRight, child: TextButton(
                onPressed: _busy ? null : _showHoles, style: TextButton.styleFrom(foregroundColor: warn, padding: const EdgeInsets.symmetric(horizontal: 8)),
                child: FittedBox(child: Row(children: [Text('Holes −$lost'), const Icon(Icons.expand_more, size: 20)])),
              )),
            ),
          const SizedBox(width: 8),
          FittedBox(child: Text(gradeText(pointsIn({'$_lecture': _shown})), style: title(26, gold))),
        ]),
      ),
    );
  }

  /// Each hole with its points; an admin can remove one.
  Future<void> _showHoles() async {
    const line = TextStyle(fontSize: 16);
    final gone = await showModalBottomSheet<MapEntry>(
      context: context, backgroundColor: card, isScrollControlled: true, showDragHandle: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Holes', style: title(22, gold)),
            const SizedBox(height: 14),
            Row(children: [const Expanded(child: Text('Grades', style: line)), Text(gradeText(gradesTotal(_saved)), style: line.copyWith(fontWeight: FontWeight.w700))]),
            for (final e in (_saved['holes'] as Map).entries)
              Padding(
                padding: EdgeInsets.only(top: sheet.admin ? 0 : 10),
                child: Row(children: [
                  const Expanded(child: Text('Hole', style: line)),
                  if (sheet.admin) TextButton(onPressed: () => Navigator.pop(c, e), child: const Text('Remove')),
                  const SizedBox(width: 8),
                  Text(e.value['points'] == 0 ? 'No points' : '−${e.value['points']}', style: line.copyWith(fontWeight: FontWeight.w700, color: e.value['points'] == 0 ? soft : warn)),
                ]),
              ),
          ]),
        ),
      ),
    );
    if (gone != null && mounted) await _repair('${gone.key}', gone.value['points'] as int);
  }

  Future<void> _repair(String id, int points) async {
    if (!await confirm(context, 'Remove this hole?', points == 0 ? 'It took no points off.' : 'The student gets the $points points back.', 'Remove')) return;
    await _holes({id: null}, 'Hole removed');
  }

  Widget _banner() {
    final text = _pending
        ? (sheet.admin ? 'The student asked for these changes.' : 'Your changes are waiting for the admin to approve them.')
        : (sheet.admin ? 'You declined the last change.' : 'The admin did not approve your last change.');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: _Box(
        color: wine, line: wineLine, padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(text, style: const TextStyle(fontSize: 15, height: 1.4)),
          if (sheet.admin && _pending)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(children: [
                Expanded(child: FilledButton(onPressed: _busy ? null : () => _decide(true), child: const Text('Approve'))),
                const SizedBox(width: 10),
                Expanded(child: OutlinedButton(onPressed: _busy ? null : () => _decide(false), child: const Text('Decline'))),
              ]),
            )
          else if (!sheet.admin)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: _busy ? null : () => _run('withdraw_grades', {}, _pending ? 'Change withdrawn' : 'Done'), child: Text(_pending ? 'Withdraw' : 'OK')),
            ),
        ]),
      ),
    );
  }

  Widget? _bottom() {
    if (!_editing) {
      if (!sheet.admin) return null;
      return OutlinedButton(onPressed: _busy || _fresh != null ? null : _makeHole, child: const Text('Make a hole'));
    }
    return Row(children: [
      Expanded(child: OutlinedButton(onPressed: _busy ? null : _cancel, child: const Text('Cancel'))),
      const SizedBox(width: 10),
      Expanded(flex: 2, child: FilledButton(onPressed: _busy ? null : _save, child: Text(sheet.admin ? 'Save' : 'Send for approval'))),
    ]);
  }
}

String goalText(Level level, Level? next, num points) {
  final left = (level.goal ?? 0) - points;
  return left <= 0 ? 'Goal reached' : '${gradeText(left)} more to ${next == null ? 'finish the course' : 'open ${next.name}'}';
}

/// How far a student is from the points that open the next level.
class GoalBar extends StatelessWidget {
  const GoalBar(this.level, this.next, this.points, {super.key});
  final Level level;
  final Level? next;
  final num points;

  @override
  Widget build(BuildContext context) {
    final goal = level.goal;
    if (goal == null) return const SizedBox();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: LinearProgressIndicator(value: (points / goal).clamp(0, 1).toDouble(), minHeight: 6, color: gold, backgroundColor: cardLine),
      ),
      const SizedBox(height: 8),
      Text('${gradeText(points)} of $goal points', style: const TextStyle(fontSize: 14, height: 1.35, fontWeight: FontWeight.w600)),
      Text(goalText(level, next, points), style: const TextStyle(fontSize: 14, height: 1.35, color: gold)),
    ]);
  }
}

class _Box extends StatelessWidget {
  const _Box({required this.child, this.color = card, this.line = cardLine, this.padding = const EdgeInsets.all(16)});
  final Widget child;
  final Color color, line;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Material(
    color: color, clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: line)),
    child: Padding(padding: padding, child: child),
  );
}
