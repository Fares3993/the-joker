import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'backend.dart';
import 'course.dart';
import 'student.dart' show latinDigits;
import 'theme.dart';

/// The student progress record of one level, one lecture at a time.
/// An admin's edits are saved at once; a student's go to an admin first.
class SheetScreen extends StatefulWidget {
  const SheetScreen({super.key, required this.api, required this.level, required this.userId, required this.name, this.studentNo, this.next, this.admin = false});
  final Backend api;
  final Level level;

  /// The level after this one, which enough points here may open.
  final Level? next;
  final String userId, name;
  final int? studentNo;
  final bool admin;
  @override
  State<SheetScreen> createState() => _SheetScreenState();
}

class _SheetScreenState extends State<SheetScreen> {
  Map<String, dynamic>? _data;
  String? _error;
  int? _lecture;
  bool _editing = false, _busy = false;
  final _grades = {for (final a in activities) a.key: TextEditingController()};
  final _notes = {for (final a in activities) a.key: TextEditingController()};
  late final StreamSubscription<void> _sub;

  Backend get api => widget.api;
  Map<String, dynamic> get _where => {'p_user_id': widget.userId, 'p_level': widget.level.id, 'p_lecture': _lecture};
  Map get _saved => _data!['lectures']['$_lecture'] as Map? ?? const {};
  Map get _savedGrades => _saved['grades'] as Map? ?? const {};
  Map get _savedNotes => _saved['notes'] as Map? ?? const {};
  Map? get _change => _data!['changes']['$_lecture'] as Map?;
  bool get _pending => _change?['status'] == 'pending';

  @override
  void initState() {
    super.initState();
    _sub = api.authChanges.listen((_) => _load(), onError: (Object _) {});
    _load();
  }

  @override
  void dispose() {
    _sub.cancel();
    for (final c in [..._grades.values, ..._notes.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = Map<String, dynamic>.from(await api.call('sheet', {'p_user_id': widget.userId, 'p_level': widget.level.id}));
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
        _lecture ??= [1, for (final k in [...(d['lectures'] as Map).keys, ...(d['changes'] as Map).keys]) int.parse('$k')].reduce((a, b) => a > b ? a : b);
      });
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  void _edit() {
    for (final a in activities) {
      final change = _pending && !widget.admin ? _change!['grades'] as Map : const {};
      final g = change.containsKey(a.key) ? change[a.key] : _savedGrades[a.key];
      _grades[a.key]!.text = g == null ? '' : gradeText(g);
      _notes[a.key]!.text = _savedNotes[a.key] ?? '';
    }
    setState(() { _editing = true; _error = null; });
  }

  Future<void> _run(String fn, Map<String, dynamic> p, String done) async {
    setState(() { _busy = true; _error = null; });
    try {
      final r = await api.call(fn, {..._where, ...p});
      await _load();
      if (!mounted) return;
      setState(() => _editing = false);
      toast(context, r == false ? 'This change is not the same any more. Check it again.' : done);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final grades = <String, dynamic>{}, notes = <String, dynamic>{};
    for (final a in activities) {
      final t = latinDigits(_grades[a.key]!.text.trim()).replaceAll(RegExp('[,\u066B]'), '.');
      final g = num.tryParse(t);
      if (t.isNotEmpty && (g == null || !g.isFinite || g < 0 || g > (a.max ?? 1000))) {
        return setState(() => _error = '${a.name} must be a number from 0 to ${a.max ?? 1000}.');
      }
      if (g != _savedGrades[a.key]) grades[a.key] = g;
      final n = _notes[a.key]!.text.trim();
      if (n != (_savedNotes[a.key] ?? '')) notes[a.key] = n;
    }
    FocusScope.of(context).unfocus();
    if (widget.admin) {
      if (grades.isEmpty && notes.isEmpty) return setState(() => _editing = false);
      return _run('admin_save_sheet', {'p_grades': grades, 'p_notes': notes}, 'Saved');
    }
    if (grades.isNotEmpty) return _run('suggest_grades', {'p_grades': grades}, 'Sent to the admin');
    if (_change != null) return _run('withdraw_grades', {}, 'Change withdrawn');
    setState(() => _editing = false);
  }

  Future<void> _decide(bool approve) => _run(
    'admin_decide_grades', {'p_grades': _change!['grades'], 'p_approve': approve}, approve ? 'Approved and saved' : 'Declined');

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(backgroundColor: stage, foregroundColor: cream, title: Text('Progress record', style: title(22))),
    body: _data == null
        ? Center(
            child: _error == null
                ? const CircularProgressIndicator()
                : Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(_error!, textAlign: TextAlign.center),
                      TextButton(onPressed: _load, child: const Text('Try again')),
                    ]),
                  ),
          )
        : Column(children: [
            Expanded(
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 20), children: [
                _head(),
                const SizedBox(height: 12),
                if (_change != null && !_editing) _banner(),
                _table(),
                const SizedBox(height: 12),
                _total(),
              ]),
            ),
            _bottom(),
          ]),
  );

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
      const Divider(color: cardLine, height: 24),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        IconButton(tooltip: 'Previous lecture', color: gold, onPressed: _editing || _lecture == 1 ? null : () => setState(() => _lecture = _lecture! - 1), icon: const Icon(Icons.chevron_left)),
        Flexible(child: FittedBox(child: Text('Lecture $_lecture', style: title(22)))),
        IconButton(tooltip: 'Next lecture', color: gold, onPressed: _editing || _lecture == 99 ? null : () => setState(() => _lecture = _lecture! + 1), icon: const Icon(Icons.chevron_right)),
      ]),
    ]),
  );

  Widget _banner() {
    final text = _pending
        ? (widget.admin ? 'The student asked for these changes.' : 'Your changes are waiting for the admin to approve them.')
        : (widget.admin ? 'You declined the last change.' : 'The admin did not approve your last change.');
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: _Box(
        color: wine, line: wineLine,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(text, style: const TextStyle(fontSize: 15, height: 1.4)),
          if (widget.admin && _pending)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(children: [
                Expanded(child: FilledButton(onPressed: _busy ? null : () => _decide(true), child: const Text('Approve'))),
                const SizedBox(width: 10),
                Expanded(child: OutlinedButton(onPressed: _busy ? null : () => _decide(false), child: const Text('Decline'))),
              ]),
            )
          else if (!widget.admin)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: _busy ? null : () => _run('withdraw_grades', {}, _pending ? 'Change withdrawn' : 'Done'), child: Text(_pending ? 'Withdraw' : 'OK')),
            ),
        ]),
      ),
    );
  }

  Widget _total() {
    final points = pointsIn(_data!['lectures'] as Map);
    return _Box(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Expanded(child: Text('Total, all lectures', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
          Text(gradeText(points), style: title(24, gold)),
        ]),
        if (widget.level.goal != null) Padding(padding: const EdgeInsets.only(top: 12), child: GoalBar(widget.level, widget.next, points)),
      ]),
    );
  }

  Widget _table() => _Box(
    padding: EdgeInsets.zero,
    child: Column(children: [
      Container(
        color: const Color(0xFF3A1D29), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(children: [
          Expanded(child: Text('Activity', style: title(15, gold))),
          Text('Grade', style: title(15, gold)),
        ]),
      ),
      for (final (i, a) in activities.indexed) ...[
        if (i > 0) const Divider(color: cardLine, height: 1),
        Padding(padding: const EdgeInsets.fromLTRB(16, 13, 16, 13), child: _row(a)),
      ],
    ]),
  );

  Widget _row(Activity a) {
    final change = _pending ? _change!['grades'] as Map : const {}, changed = change.containsKey(a.key);
    final note = _savedNotes[a.key] as String?;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Icon(a.icon, color: gold, size: 26),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            if (a.max != null) Text('out of ${a.max}', style: const TextStyle(fontSize: 13, color: soft)),
          ]),
        ),
        const SizedBox(width: 10),
        if (_editing)
          SizedBox(
            width: 92,
            child: TextField(
              controller: _grades[a.key], textAlign: TextAlign.center, style: inputStyle.copyWith(fontWeight: FontWeight.w700),
              keyboardType: const TextInputType.numberWithOptions(decimal: true), textInputAction: TextInputAction.next, maxLength: 6,
              decoration: InputDecoration(counterText: '', hintText: '–', isDense: true, semanticCounterText: '${a.name} grade'),
            ),
          )
        else ...[
          Text(gradeText(_savedGrades[a.key]), style: title(changed ? 17 : 24, changed ? soft : cream)),
          if (changed) ...[
            const Padding(padding: EdgeInsets.symmetric(horizontal: 6), child: Icon(Icons.arrow_forward, size: 16, color: soft)),
            Text(gradeText(change[a.key]), style: title(24, gold)),
          ],
        ],
      ]),
      if (_editing && widget.admin)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: TextField(
            controller: _notes[a.key], style: inputStyle.copyWith(fontSize: 15), minLines: 1, maxLines: 4, maxLength: 300,
            decoration: const InputDecoration(hintText: 'Teacher note', counterText: '', isDense: true),
          ),
        )
      else if (note != null)
        Padding(
          padding: const EdgeInsets.only(top: 8, left: 40),
          child: Text(note, style: const TextStyle(fontSize: 14, height: 1.45, color: soft)),
        ),
    ]);
  }

  Widget _bottom() => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: warn, fontWeight: FontWeight.w600))),
        if (_editing)
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: _busy ? null : () => setState(() { _editing = false; _error = null; }), child: const Text('Cancel'))),
            const SizedBox(width: 10),
            Expanded(flex: 2, child: FilledButton(onPressed: _busy ? null : _save, child: Text(widget.admin ? 'Save' : 'Send for approval'))),
          ])
        else
          FilledButton(onPressed: _busy ? null : _edit, child: Text(widget.admin ? 'Edit grades and notes' : 'Edit grades')),
      ]),
    ),
  );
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
    final left = goal - points;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: LinearProgressIndicator(value: (points / goal).clamp(0, 1).toDouble(), minHeight: 6, color: gold, backgroundColor: cardLine),
      ),
      const SizedBox(height: 8),
      Text('${gradeText(points)} of $goal points', style: const TextStyle(fontSize: 14, height: 1.35, fontWeight: FontWeight.w600)),
      Text(
        left <= 0 ? 'Goal reached' : '${gradeText(left)} more to ${next == null ? 'finish the course' : 'open ${next!.name}'}',
        style: const TextStyle(fontSize: 14, height: 1.35, color: gold),
      ),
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
