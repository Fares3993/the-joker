import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'backend.dart';
import 'course.dart';
import 'level.dart';
import 'sheet.dart';
import 'student.dart';
import 'theme.dart';
import 'rush.dart' show tidyRush;
import 'update.dart';

typedef Json = Map<String, dynamic>;
List<Json> _list(dynamic v) => [for (final x in v as List) Json.from(x as Map)];

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key, required this.levels, required this.api, required this.isOwner, required this.email, this.update});
  final List<Level> levels;
  final Backend api;
  final bool isOwner;
  final String email;
  final Json? update;
  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  int _tab = 0;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(children: [
      if (widget.update != null) UpdateBanner(update: widget.update!, top: true),
      Expanded(
        child: MediaQuery.removePadding(context: context, removeTop: widget.update != null, child: switch (_tab) {
          0 => _Requests(widget.api, widget.levels),
          1 => _Students(widget.api, widget.levels),
          2 => _Levels(widget.api),
          3 => _Updates(widget.api),
          _ => _Settings(widget.api, widget.isOwner, widget.email),
        }),
      ),
    ]),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _tab, onDestinationSelected: (i) => setState(() => _tab = i),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.notifications_outlined), label: 'Requests'),
        NavigationDestination(icon: Icon(Icons.people_outline), label: 'Students'),
        NavigationDestination(icon: Icon(Icons.layers_outlined), label: 'Levels'),
        NavigationDestination(icon: Icon(Icons.system_update_outlined), label: 'Updates'),
        NavigationDestination(icon: Icon(Icons.settings_outlined), label: 'Settings'),
      ],
    ),
  );
}

/// Loading, error and pull-to-refresh, shared by the tabs.
abstract class _TabState<W extends StatefulWidget, T> extends State<W> {
  T? data;
  String? error;
  bool working = false;
  StreamSubscription<void>? _changes;
  Backend get api;
  String get name;

  /// Off where the page is full of pictures already.
  bool get curtains => true;
  Future<T> fetch();
  Widget content(T data);

  @override
  void initState() {
    super.initState();
    _changes = api.authChanges.listen((_) => load(), onError: (Object _) {});
    load();
  }

  @override
  void dispose() {
    _changes?.cancel();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final d = await fetch();
      if (mounted) setState(() { data = d; error = null; });
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    }
  }

  /// Runs a change, reports it, reloads.
  Future<bool> act(Future<dynamic> Function() f, [String? done]) async {
    if (working) return false;
    setState(() => working = true);
    try {
      await f();
      if (mounted && done != null) toast(context, done);
      await load();
      return true;
    } catch (e) {
      if (mounted) toast(context, errorText(e));
      return false;
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    if (d == null) {
      return ListView(padding: EdgeInsets.zero, children: [
        _top(),
        const SizedBox(height: 60),
        if (error == null) const Center(child: CircularProgressIndicator()) else ...[
          Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: Text(error!, textAlign: TextAlign.center)),
          Center(child: TextButton(onPressed: load, child: const Text('Try again'))),
        ],
      ]);
    }
    return RefreshIndicator(onRefresh: load, child: content(d));
  }

  Widget _top() => curtains
      ? StageTop(name)
      : Padding(padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 20, 20, 12), child: Text(name, style: title(30)));

  Widget page(List<Widget> children) => CustomScrollView(
    physics: const AlwaysScrollableScrollPhysics(),
    slivers: [
      SliverToBoxAdapter(child: _top()),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        sliver: SliverList.list(children: [
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(error!, style: const TextStyle(color: gold))),
          ...children,
        ]),
      ),
    ],
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.children, this.color = card, this.onTap});
  final VoidCallback? onTap;
  final List<Widget> children;
  final Color color;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Material(
      color: color, clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: color == wine ? wineLine : cardLine)),
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(18), width: double.infinity,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
        ),
      ),
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty(this.head, this.body);
  final String head, body;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 50, 20, 40),
    child: Column(children: [
      Text(head, style: title(26), textAlign: TextAlign.center),
      const SizedBox(height: 8),
      Text(body, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, height: 1.5)),
    ]),
  );
}

List<Widget> _person(Json p) => [
  if (p['student_no'] != null) Text('ID ${p['student_no']}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: gold)),
  Text(p['full_name'] ?? '', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
  const SizedBox(height: 4),
  ..._contact(p),
];

List<Widget> _contact(Json p) => [
  SelectableText(p['email'], style: const TextStyle(fontSize: 15, color: gold)),
  if (p['phone'] != null) Text(p['phone'], style: const TextStyle(fontSize: 15, height: 1.6)),
  if (p['device_name'] != null) Text(p['device_name'], style: const TextStyle(fontSize: 14, height: 1.6, color: soft)),
];

String _date(dynamic iso) {
  final d = DateTime.tryParse('$iso')?.toLocal();
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return d == null ? '' : '${d.day} ${m[d.month - 1]} ${d.year}';
}

/// 010… is an Egyptian number; anything with a country code is kept.
String whatsappNumber(String phone) {
  var p = phone.replaceAll(RegExp('[^0-9]'), '');
  if (p.startsWith('00')) return p.substring(2);
  if (!phone.startsWith('+') && p.startsWith('01') && p.length == 11) p = '2$p';
  return p;
}

// ---------- requests ----------

class _Requests extends StatefulWidget {
  const _Requests(this.api, this.levels);
  final List<Level> levels;
  final Backend api;
  @override
  State<_Requests> createState() => _RequestsState();
}

class _RequestsState extends _TabState<_Requests, Json> {
  @override
  String get name => 'Requests';
  final _clock = Stopwatch()..start();
  Timer? _tick;
  bool _loading = false;
  int _fetchedAt = 0;

  @override
  Backend get api => widget.api;

  @override
  Future<Json> fetch() async {
    final d = Json.from(await api.call('admin_requests').timeout(const Duration(seconds: 15)));
    _fetchedAt = _clock.elapsedMilliseconds;
    return d;
  }

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) async {
      // Codes rotate only while an admin is looking, which also keeps within the free limits.
      final life = WidgetsBinding.instance.lifecycleState;
      if (!mounted || (life != null && life != AppLifecycleState.resumed)) return;
      final since = _clock.elapsedMilliseconds - _fetchedAt;
      final items = data == null ? const <Json>[] : _list(data!['items']);
      final expired = items.any((r) => r['ms_left'] != null && (r['ms_left'] as int) <= since);
      if ((expired || since > 4000) && !_loading && !working) {
        _loading = true;
        await load();
        _loading = false;
      } else if (items.any((r) => r['ms_left'] != null)) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    unawaited(api.call('admin_requests_stop'));
    super.dispose();
  }

  Future<void> _decide(Json r, bool approve) => act(() async {
    final done = await api.call('admin_decide', {'p_user_id': r['user_id'], 'p_device_id': r['device_id'], 'p_approve': approve});
    if (done != true && mounted) toast(context, 'This request has changed. Check it again.');
  });

  @override
  Widget content(Json data) {
    final items = _list(data['items']), grades = _list(data['grades'] ?? const []);
    final open = items.where((r) => r['status'] != 'rejected'), declined = items.where((r) => r['status'] == 'rejected');
    return page([
      if (open.isEmpty && grades.isEmpty) const _Empty('No requests waiting', 'New students and grade changes show up here.'),
      for (final r in open) _request(r, data['period']),
      if (grades.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(4, 12, 4, 12), child: Text('Grade changes', style: title(22))),
      for (final g in grades) _gradeChange(g),
      if (declined.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(4, 20, 4, 12), child: Text('Declined', style: title(22))),
      for (final r in declined)
        _Card(children: [
          ..._person(r),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: working ? null : () => _decide(r, true), child: const Text('Approve after all')),
        ]),
    ]);
  }

  Widget _gradeChange(Json g) {
    final level = widget.levels.where((l) => l.id == g['level']).firstOrNull, change = g['grades'] as Map, old = g['old'] as Map;
    Future<void> decide(bool approve) => act(() async {
      final done = await api.call('admin_decide_grades', {
        'p_user_id': g['user_id'], 'p_level': g['level'], 'p_lecture': g['lecture'], 'p_grades': change, 'p_approve': approve,
      });
      if (done != true && mounted) toast(context, 'This request has changed. Check it again.');
    });
    return _Card(children: [
      ..._person({'full_name': g['full_name'], 'student_no': g['student_no'], 'email': g['email']}),
      const SizedBox(height: 8),
      Text('${level == null ? 'A deleted level' : 'Level ${level.number}: ${level.name}'}, lecture ${g['lecture']}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
      const SizedBox(height: 8),
      for (final a in activities)
        if (change.containsKey(a.key))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Icon(a.icon, color: gold, size: 20),
              const SizedBox(width: 10),
              Expanded(child: Text(a.name, style: const TextStyle(fontSize: 15))),
              Text(gradeText(old[a.key]), style: title(16, soft)),
              const Padding(padding: EdgeInsets.symmetric(horizontal: 6), child: Icon(Icons.arrow_forward, size: 15, color: soft)),
              Text(gradeText(change[a.key]), style: title(20, gold)),
            ]),
          ),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: FilledButton(onPressed: working ? null : () => decide(true), child: const Text('Approve'))),
        const SizedBox(width: 10),
        Expanded(child: OutlinedButton(onPressed: working ? null : () => decide(false), child: const Text('Decline'))),
      ]),
    ]);
  }

  Widget _request(Json r, int period) {
    final code = r['code'] as String?;
    final left = code == null ? 0 : ((r['ms_left'] as int) - (_clock.elapsedMilliseconds - _fetchedAt)).clamp(0, period * 1000);
    return _Card(
      color: code == null ? card : wine,
      children: [
        if (r['new_device'] == true) const Padding(padding: EdgeInsets.only(bottom: 6), child: Text('Wants to change phone', style: TextStyle(color: gold, fontWeight: FontWeight.w700))),
        ..._person(r),
        const SizedBox(height: 14),
        if (code == null && r['status'] == 'approved')
          Text(r['waiting'] == true ? 'Approved. The code appears here when the internet is back.' : 'Making a code…')
        else if (code == null)
          Row(children: [
            Expanded(child: FilledButton(onPressed: working ? null : () => _decide(r, true), child: const Text('Approve'))),
            const SizedBox(width: 10),
            Expanded(child: OutlinedButton(onPressed: working ? null : () => _decide(r, false), child: const Text('Decline'))),
          ])
        else ...[
          Row(children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
                child: Opacity(
                  opacity: left == 0 ? .3 : 1,
                  child: Text('${code.substring(0, 3)} ${code.substring(3)}', style: title(44, gold).copyWith(fontFeatures: const [FontFeature.liningFigures(), FontFeature.tabularFigures()])),
                ),
              ),
            ),
            const SizedBox(width: 12),
            SizedBox.square(
              dimension: 50,
              child: Stack(alignment: Alignment.center, children: [
                Positioned.fill(child: CircularProgressIndicator(value: left / (period * 1000), strokeWidth: 5, backgroundColor: Colors.black26)),
                Text('${(left / 1000).ceil()}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (r['phone'] != null)
              FilledButton(
                onPressed: () async {
                  final text = Uri.encodeComponent('Your The Joker code is $code. It changes every $period seconds, so enter it now.');
                  if (!await launchUrl(Uri.parse('https://wa.me/${whatsappNumber(r['phone'])}?text=$text'), mode: LaunchMode.externalApplication) && mounted) {
                    toast(context, 'WhatsApp could not be opened.');
                  }
                },
                child: const Text('WhatsApp'),
              ),
            OutlinedButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: code));
                if (mounted) toast(context, 'Code copied');
              },
              child: const Text('Copy code'),
            ),
            TextButton(onPressed: working ? null : () => _decide(r, false), child: const Text('Cancel approval')),
          ]),
        ],
      ],
    );
  }
}

// ---------- students ----------

class _Students extends StatefulWidget {
  const _Students(this.api, this.levels);
  final List<Level> levels;
  final Backend api;
  @override
  State<_Students> createState() => _StudentsState();
}

class _StudentsState extends _TabState<_Students, (List<Json>, List<Json>)> {
  @override
  String get name => 'Students';
  String _query = '';
  String? _open;
  @override
  Backend get api => widget.api;
  @override
  Future<(List<Json>, List<Json>)> fetch() async => (_list(await api.call('admin_users')), _list(await api.call('admin_blocks')));

  /// Without levels that were deleted.
  Set<int> _openOf(Json u) => {for (final l in widget.levels) l.id}.intersection(openLevels(u));

  Future<void> _openRecord(Json u) async {
    final level = await showModalBottomSheet<Level>(
      context: context, isScrollControlled: true, backgroundColor: card, useSafeArea: true,
      builder: (c) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Padding(padding: EdgeInsets.fromLTRB(22, 22, 22, 10), child: Text('Progress record: choose a level', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
        Flexible(
          child: Material(
            color: card,
            child: ListView(shrinkWrap: true, padding: EdgeInsets.only(bottom: 12 + MediaQuery.paddingOf(c).bottom), children: [
              for (final l in widget.levels)
                ListTile(
                  dense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 22), leading: _Thumb(l.picture),
                  title: Text('${l.number}. ${l.name}', style: const TextStyle(fontSize: 16)),
                  trailing: Icon(_openOf(u).contains(l.id) ? Icons.chevron_right : Icons.lock_outline, color: soft),
                  onTap: () => Navigator.pop(c, l),
                ),
            ]),
          ),
        ),
      ]),
    );
    if (level == null || !mounted) return;
    await Navigator.push(context, MaterialPageRoute<void>(
      builder: (_) => SheetScreen(api: api, level: level, userId: u['user_id'], name: u['full_name'], studentNo: u['student_no'], next: widget.levels.elementAtOrNull(level.number), admin: true),
    ));
  }

  Future<void> _editLevels(Json u) async {
    final chosen = await showModalBottomSheet<Set<int>>(
      context: context, isScrollControlled: true, backgroundColor: card, useSafeArea: true,
      builder: (_) => _LevelPicker(levels: widget.levels, name: u['full_name'], open: _openOf(u)),
    );
    if (chosen == null) return;
    await act(() => api.call('admin_set_levels', {'p_user_id': u['user_id'], 'p_levels': chosen.toList()..sort()}), 'Levels saved');
  }

  @override
  Widget content((List<Json>, List<Json>) data) {
    bool match(Json u) => '${u['student_no'] ?? ''} ${u['full_name']} ${u['email']} ${u['phone'] ?? ''}'.toLowerCase().contains(_query.toLowerCase().trim());
    final users = data.$1.where(match), blocks = data.$2.where(match);
    return page([
      TextField(
        style: inputStyle, onChanged: (v) => setState(() => _query = v),
        decoration: const InputDecoration(hintText: 'Search by ID, name, email or phone', prefixIcon: Icon(Icons.search, color: gold)),
      ),
      const SizedBox(height: 14),
      if (_query.isEmpty && users.isNotEmpty) ...[
        OutlinedButton.icon(
          onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => RankingScreen(api, null, admin: true))),
          icon: const Icon(Icons.leaderboard_outlined, color: gold), label: const Text('Ranking of all students'),
        ),
        const SizedBox(height: 14),
      ],
      if (users.isEmpty && blocks.isEmpty)
        _Empty(_query.isEmpty ? 'No students yet' : 'No match', _query.isEmpty ? 'Students appear here once they register.' : 'Try another name or email.'),
      for (final u in users)
        _Card(onTap: () => setState(() => _open = _open == u['user_id'] ? null : u['user_id']), children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(u['full_name'], style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(u['student_no'] == null ? 'No ID yet' : 'ID ${u['student_no']}', style: const TextStyle(fontSize: 15, color: gold)),
              ]),
            ),
            Icon(_open == u['user_id'] ? Icons.expand_less : Icons.expand_more, color: gold, semanticLabel: _open == u['user_id'] ? 'Hide details' : 'Show details'),
          ]),
          if (_open == u['user_id']) ...[
          const SizedBox(height: 12),
          ..._contact(u),
          const SizedBox(height: 4),
          Text(
            u['activated_at'] == null ? 'Has not entered a code yet' : 'Joined ${_date(u['activated_at'])}, last seen ${_date(u['last_seen'])}',
            style: const TextStyle(fontSize: 14),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(
              onPressed: () => _openRecord(u),
              icon: const Icon(Icons.fact_check_outlined, color: ink), label: const Text('Grades'),
            ),
            OutlinedButton.icon(
              onPressed: working ? null : () => _editLevels(u),
              icon: const Icon(Icons.lock_open, color: gold), label: Text('Levels: ${_openOf(u).length} of ${widget.levels.length} open'),
            ),
          ]),
          SwitchListTile(
            contentPadding: EdgeInsets.zero, title: const Text('Allow screenshots'), value: u['screenshots'] == true,
            onChanged: working ? null : (on) => act(() => api.call('admin_set_screenshots', {'p_user_id': u['user_id'], 'p_allow': on})),
          ),
          const SizedBox(height: 4),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton(
              onPressed: () async {
                if (await confirm(context, 'Block ${u['full_name']}?', 'They are locked out now, on this Gmail and this phone, until you unblock them.', 'Block')) {
                  await act(() => api.call('admin_block_user', {'p_user_id': u['user_id']}), 'Blocked');
                }
              },
              child: const Text('Block'),
            ),
            OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: warn),
              onPressed: () async {
                if (await confirm(context, 'Delete ${u['full_name']}?', 'The account and all its data are erased for good. They can register again from the start.', 'Delete')) {
                  await act(() => api.call('admin_delete_user', {'p_user_id': u['user_id']}), 'Account deleted');
                }
              },
              child: const Text('Delete account'),
            ),
          ]),
          ],
        ]),
      if (blocks.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(4, 20, 4, 12), child: Text('Blocked', style: title(22))),
      for (final b in blocks)
        _Card(children: [
          ..._person(b),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: () => act(() => api.call('admin_unblock', {'p_email': b['email']}), 'Unblocked'), child: const Text('Unblock')),
        ]),
    ]);
  }
}

class _LevelPicker extends StatefulWidget {
  const _LevelPicker({required this.levels, required this.name, required this.open});
  final List<Level> levels;
  final String name;
  final Set<int> open;
  @override
  State<_LevelPicker> createState() => _LevelPickerState();
}

class _LevelPickerState extends State<_LevelPicker> {
  late final _open = {...widget.open};
  List<Level> get levels => widget.levels;

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Padding(
      padding: const EdgeInsets.fromLTRB(22, 22, 12, 6),
      child: Row(children: [
        Expanded(child: Text('Levels for ${widget.name}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
        TextButton(
          onPressed: () => setState(() => _open.length == levels.length ? _open.clear() : _open.addAll([for (final l in levels) l.id])),
          child: Text(_open.length == levels.length ? 'Close all' : 'Open all'),
        ),
      ]),
    ),
    Flexible(
      child: Material(
        color: card,
        child: ListView(shrinkWrap: true, children: [
          for (final l in levels)
            SwitchListTile(
              dense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 22),
              secondary: _Thumb(l.picture),
              title: Text('${l.number}. ${l.name}', style: const TextStyle(fontSize: 16)),
              value: _open.contains(l.id),
              onChanged: (on) => setState(() => on ? _open.add(l.id) : _open.remove(l.id)),
            ),
        ]),
      ),
    ),
    Padding(
      padding: EdgeInsets.fromLTRB(22, 10, 22, 16 + MediaQuery.paddingOf(context).bottom),
      child: FilledButton(onPressed: () => Navigator.pop(context, _open), child: const Text('Save')),
    ),
  ]);
}

class _Thumb extends StatelessWidget {
  const _Thumb(this.picture);
  final String picture;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(8),
    child: Image.asset(pictureAsset(picture), width: 52, height: 52 * 260 / 360, fit: BoxFit.cover, excludeFromSemantics: true),
  );
}

// ---------- levels ----------

class _Levels extends StatefulWidget {
  const _Levels(this.api);
  final Backend api;
  @override
  State<_Levels> createState() => _LevelsState();
}

class _LevelsState extends _TabState<_Levels, Json> {
  @override
  String get name => 'Levels';
  @override
  bool get curtains => false;
  @override
  Backend get api => widget.api;
  @override
  Future<Json> fetch() async => Json.from(await api.call('course'));

  Future<void> _save(Json course, String done) => act(() async {
    await api.call('admin_set_course', {'p_course': course});
    // Levels that come, go or move change which lecture has a word first.
    tidyRush(api).ignore();
  }, done);

  /// Adds a level, or changes [old].
  Future<void> _edit(Json data, [Json? old]) async {
    final made = await showModalBottomSheet<Json>(
      context: context, isScrollControlled: true, backgroundColor: card, useSafeArea: true, builder: (_) => _LevelForm(old),
    );
    if (made == null) return;
    final items = _list(data['items']);
    if (old != null) return _save({...data, 'items': [for (final l in items) l['id'] == old['id'] ? {...l, ...made} : l]}, 'Level saved');
    // A deleted level's ID is never used again, or its old grades would come back.
    final id = (data['last'] as int) + 1;
    await _save({...data, 'last': id, 'items': [...items, {'id': id, ...made}]}, 'Level added. Open it for students in Students.');
  }

  Future<void> _delete(Json data, Level l) async {
    if (!await confirm(context, 'Delete ${l.name}?', 'It disappears for every student, with the grades in it. The levels after it move up by one. For ${keepDeleted.inDays} days you can bring it back with everything in it.', 'Delete')) return;
    await _save(withoutLevel(data, l.id, DateTime.now()), 'Level deleted. You can bring it back for ${keepDeleted.inDays} days.');
  }

  Future<T?> _sheet<T>(String name, List<Widget> Function(BuildContext) children) => showModalBottomSheet<T>(
    context: context, isScrollControlled: true, backgroundColor: card, useSafeArea: true,
    builder: (c) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(name, style: title(24, gold)),
          const SizedBox(height: 10),
          ...children(c),
        ]),
      ),
    ),
  );

  /// What a long press on a level offers.
  Future<void> _options(Json data, Level l) async {
    final delete = await _sheet<bool>(l.name, (c) => [
      for (final (text, icon, color, value) in [('Edit level', Icons.edit_outlined, gold, false), ('Delete level', Icons.delete_outline, warn, true)])
        ListTile(
          contentPadding: EdgeInsets.zero, leading: Icon(icon, color: color), title: Text(text, style: const TextStyle(fontSize: 17)),
          onTap: () => Navigator.pop(c, value),
        ),
    ]);
    if (delete == null || !mounted) return;
    await (delete ? _delete(data, l) : _edit(data, _list(data['items'])[l.number - 1]));
  }

  Future<void> _bin(Json data) async {
    final now = DateTime.now();
    final back = await _sheet<Json>('Deleted levels', (c) => [
      const Text('Bring a level back with its lectures and grades.', style: TextStyle(fontSize: 15, height: 1.5, color: soft)),
      const SizedBox(height: 8),
      for (final l in deletedLevels(data, now))
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.asset(pictureAsset(l['picture'] ?? ''), width: 62, height: 46, fit: BoxFit.cover, excludeFromSemantics: true)),
          title: Text(l['name'], style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
          subtitle: Text(switch (daysLeft(l, now)) { 1 => 'Last day', final n => '$n days left' }, style: const TextStyle(color: soft)),
          trailing: TextButton(onPressed: () => Navigator.pop(c, l), child: const Text('Restore')),
        ),
    ]);
    if (back != null && mounted) await _save(withLevelBack(data, back['id']), '${back['name']} is back');
  }

  @override
  Widget content(Json data) {
    final levels = levelsOf(data), deleted = deletedLevels(data, DateTime.now()).length;
    return page([
      if (levels.isEmpty)
        const _Empty('No levels', 'Add the first one.')
      else
        const Padding(
          padding: EdgeInsets.only(bottom: 14),
          child: Text('Press and hold a level to edit or delete it.', style: TextStyle(fontSize: 14, color: soft)),
        ),
      for (final l in levels)
        LevelCard(
          l,
          onTap: () async {
            await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => _LevelPage(api, l)));
            if (mounted) await load();
          },
          onLongPress: working ? null : () => _options(data, l),
          goal: Text(
            [if (l.goal != null) '${l.goal} points to pass', switch (lectureCount(data, l.id)) { 0 => 'No lectures yet', 1 => '1 lecture', final n => '$n lectures' }].join('\n'),
            style: const TextStyle(fontSize: 14, height: 1.5, color: soft),
          ),
        ),
      FilledButton.icon(onPressed: working ? null : () => _edit(data), icon: const Icon(Icons.add, color: ink), label: const Text('Add level')),
      if (deleted > 0)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: TextButton.icon(onPressed: working ? null : () => _bin(data), icon: const Icon(Icons.restore), label: Text('Deleted levels ($deleted)')),
        ),
    ]);
  }
}

/// Inside a level, for admins: its lectures and its ranking.
class _LevelPage extends StatefulWidget {
  const _LevelPage(this.api, this.level);
  final Backend api;
  final Level level;
  @override
  State<_LevelPage> createState() => _LevelPageState();
}

class _LevelPageState extends _TabState<_LevelPage, Json> {
  @override
  String get name => widget.level.name;
  @override
  Backend get api => widget.api;
  @override
  Future<Json> fetch() async => Json.from(await api.call('course'));

  Future<void> _setCount(int n) => act(() async {
    await api.call('admin_set_lectures', {'p_level': widget.level.id, 'p_count': n});
    tidyRush(api).ignore();
  });

  Future<void> _remove(int n) async {
    if (await confirm(context, 'Remove lecture $n?', 'It goes for every student in $name. A student who already has grades in it keeps them.', 'Remove')) await _setCount(n - 1);
  }

  void _open(Widget page) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) => Scaffold(
    body: super.build(context),
    bottomNavigationBar: data == null
        ? null
        : SafeArea(
            minimum: const EdgeInsets.fromLTRB(20, 10, 20, 16),
            child: FilledButton.icon(
              onPressed: working || lectureCount(data!, widget.level.id) >= 99 ? null : () => _setCount(lectureCount(data!, widget.level.id) + 1),
              icon: const Icon(Icons.add, color: ink), label: const Text('Add lecture'),
            ),
          ),
  );

  @override
  Widget content(Json data) {
    final count = lectureCount(data, widget.level.id);
    return CustomScrollView(physics: const AlwaysScrollableScrollPhysics(), slivers: [
      LevelTop(widget.level),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        sliver: SliverList.list(children: [
          Material(
            color: card, clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: Color(0xFF9C7440))),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8), leading: const Crown(1, size: 38),
              title: const Text('Ranking', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)), trailing: const Icon(Icons.chevron_right, color: gold),
              onTap: () => _open(RankingScreen(api, widget.level, admin: true)),
            ),
          ),
          const SizedBox(height: 26),
          Text('Lectures', style: title(23)),
          const SizedBox(height: 14),
          if (count == 0) const Text('No lectures yet. Add the first one, for every student in this level.', style: TextStyle(fontSize: 16, height: 1.5, color: soft)),
          for (var n = 1; n <= count; n++)
            LectureCard(n, onTap: () => _open(LessonScreen(api, widget.level, n, edit: true)), onRemove: n == count && !working ? () => _remove(n) : null),
        ]),
      ),
    ]);
  }
}

class _LevelForm extends StatefulWidget {
  const _LevelForm(this.old);
  final Json? old;
  @override
  State<_LevelForm> createState() => _LevelFormState();
}

class _LevelFormState extends State<_LevelForm> {
  late final _name = TextEditingController(text: widget.old?['name']), _subtitle = TextEditingController(text: widget.old?['subtitle']),
      _goal = TextEditingController(text: '${widget.old?['goal'] ?? ''}');
  String? _error;
  late String _picture = widget.old?['picture'] ?? pictures.first;

  @override
  void dispose() {
    _name.dispose();
    _subtitle.dispose();
    _goal.dispose();
    super.dispose();
  }

  void _done() {
    final t = latinDigits(_goal.text.trim()), goal = int.tryParse(t);
    if (t.isNotEmpty && (goal == null || goal < 1 || goal > 100000)) return setState(() => _error = 'Points must be a whole number above 0.');
    Navigator.pop(context, <String, dynamic>{'name': _name.text.trim(), 'subtitle': _subtitle.text.trim(), 'picture': _picture, 'goal': goal});
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(22, 24, 22, 18 + MediaQuery.viewInsetsOf(context).bottom + MediaQuery.paddingOf(context).bottom),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Text(widget.old == null ? 'New level' : 'Edit level', style: title(24, gold)),
      const SizedBox(height: 18),
      TextField(controller: _name, style: inputStyle, maxLength: 24, textCapitalization: TextCapitalization.words, onChanged: (_) => setState(() {}), decoration: const InputDecoration(hintText: 'Level name', counterText: '')),
      const SizedBox(height: 10),
      TextField(controller: _subtitle, style: inputStyle, maxLength: 24, decoration: const InputDecoration(hintText: 'Small text under the name (optional)', counterText: '')),
      const SizedBox(height: 18),
      const Text('Points to pass this level', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
      const SizedBox(height: 4),
      const Text('The next level opens by itself at this total. Leave it empty to open it yourself.', style: TextStyle(fontSize: 14, height: 1.4, color: soft)),
      const SizedBox(height: 10),
      TextField(
        controller: _goal, style: inputStyle, keyboardType: TextInputType.number, maxLength: 6,
        decoration: InputDecoration(hintText: 'For example 150', counterText: '', errorText: _error),
      ),
      const SizedBox(height: 18),
      const Text('Picture', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
      const SizedBox(height: 10),
      GridView.count(
        crossAxisCount: 4, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing: 8, crossAxisSpacing: 8, childAspectRatio: 360 / 260,
        children: [
          for (final p in pictures)
            Semantics(
              button: true, selected: p == _picture, label: p,
              child: GestureDetector(
                onTap: () => setState(() => _picture = p),
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(width: 2.5, color: p == _picture ? gold : Colors.transparent)),
                  child: ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.asset(pictureAsset(p), fit: BoxFit.cover, excludeFromSemantics: true)),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 20),
      FilledButton(
        onPressed: _name.text.trim().isEmpty ? null : _done,
        child: Text(widget.old == null ? 'Add level' : 'Save'),
      ),
    ]),
  );
}

// ---------- updates ----------

class _Updates extends StatefulWidget {
  const _Updates(this.api);
  final Backend api;
  @override
  State<_Updates> createState() => _UpdatesState();
}

class _UpdatesState extends _TabState<_Updates, List<Json>> {
  @override
  String get name => 'Updates';
  double? _progress;
  Json? _build;

  @override
  Backend get api => widget.api;
  @override
  Future<List<Json>> fetch() async {
    final releases = _list(await api.call('admin_releases'));
    try {
      final b = await api.call('admin_latest_build') as Map?;
      _build = b == null ? null : Json.from(b);
    } catch (_) {
      _build = null; // the rest of the page still works without it
    }
    return releases;
  }

  Future<void> _require(Json build, bool known) async {
    if (!await confirm(context, 'Require version ${build['version_name']}?', 'Nobody can open the app until they install it. Try it on your own phone first.', 'Require') || !mounted) return;
    if (known) {
      await _setMandatory(build, true);
    } else {
      await _publish(build);
    }
  }

  Future<void> _setMandatory(Json r, bool on) => act(
    () => api.call('admin_set_mandatory', {'p_version_code': r['version_code'], 'p_mandatory': on}),
    on ? 'Now required for everyone' : 'Now optional',
  );

  Future<void> _publish(Json build) async {
    final url = build['url'] as String;
    // Fetch it exactly as a student's phone will, so a private or broken link is caught here.
    setState(() { _progress = 0; working = true; });
    Json? info;
    String? hash;
    try {
      final file = await downloadApk(url, onProgress: (p) {
        if (mounted) setState(() => _progress = p);
      });
      hash = await fileHash(file);
      info = await Device.apkInfo(file.path).catchError((Object _) => null);
    } catch (_) {
      if (mounted) toast(context, 'The new version did not download. Check your internet and try again.');
      return;
    } finally {
      if (mounted) setState(() { _progress = null; working = false; });
    }
    if (!mounted) return;
    // Any of these would lock every student out behind an update that cannot install.
    final problem = info == null
        ? 'That file is not an Android app (APK).'
        : info['samePackage'] != true
        ? 'That APK is a different app, not The Joker.'
        : info['sameSigner'] != true
        ? 'That APK was signed with a different key, so phones would refuse it.'
        : hash != build['sha256'] || info['versionCode'] != build['version_code']
        ? 'The file does not match this version. Nothing was published.'
        : null;
    if (problem != null) return toast(context, problem);

    await act(() => api.call('admin_publish', {
      'p_version_code': info!['versionCode'], 'p_version_name': info['versionName'], 'p_url': url, 'p_sha256': hash,
      'p_notes': build['notes'], 'p_mandatory': true,
    }), 'Now required for everyone');
  }

  @override
  Widget content(List<Json> data) {
    final b = _build;
    final known = b == null ? null : data.where((r) => r['version_code'] == b['version_code']).firstOrNull;
    final required = known?['mandatory'] == true;
    final older = data.where((r) => r['mandatory'] == true && r['version_code'] != b?['version_code']);
    return page([
      if (b == null && older.isEmpty) const _Empty('No updates yet', 'New versions show up here by themselves.'),
      if (b != null)
        _Card(color: wine, children: [
          Text('Version ${b['version_name']}', style: title(28)),
          if ('${b['notes']}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(b['notes'], style: const TextStyle(fontSize: 15, height: 1.5))),
          const SizedBox(height: 10),
          SwitchListTile(
            contentPadding: EdgeInsets.zero, title: const Text('Required'),
            subtitle: Text(
              _progress != null ? 'Checking the file ${(_progress! * 100).round()}%'
                  : required ? 'Nobody can open the app without it.' : 'Optional. Everyone sees a bar offering it.',
            ),
            value: required,
            onChanged: working ? null : (on) => on ? _require(b, known != null) : _setMandatory(b, false),
          ),
        ]),
      for (final r in older)
        _Card(children: [
          Text('Version ${r['version_name']}', style: title(22)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero, title: const Text('Required'), subtitle: const Text('Anyone on an older version must update.'),
            value: true, onChanged: working ? null : (_) => _setMandatory(r, false),
          ),
        ]),
    ]);
  }
}

// ---------- settings ----------

class _Settings extends StatefulWidget {
  const _Settings(this.api, this.isOwner, this.email);
  final Backend api;
  final bool isOwner;
  final String email;
  @override
  State<_Settings> createState() => _SettingsState();
}

class _SettingsState extends _TabState<_Settings, Json> {
  @override
  String get name => 'Settings';
  final _admin = TextEditingController();
  @override
  Backend get api => widget.api;
  @override
  Future<Json> fetch() async => Json.from(await api.call('admin_settings'));

  @override
  void dispose() {
    _admin.dispose();
    super.dispose();
  }

  @override
  Widget content(Json data) {
    const periods = {30: '30 sec', 60: '1 min', 120: '2 min', 300: '5 min'};
    return page([
      _Card(children: [
        Text('Admins', style: title(22)),
        const SizedBox(height: 10),
        Text(data['owner_email'] == null ? 'You are an admin. Only the main admin can add or remove admins.' : '${data['owner_email']}\nMain admin', style: const TextStyle(fontSize: 15, height: 1.5)),
        for (final a in data['admins'] as List)
          Row(children: [
            Expanded(child: Text('$a', style: const TextStyle(fontSize: 15))),
            if (widget.isOwner)
              TextButton(
                onPressed: () async {
                  if (await confirm(context, 'Remove admin?', '$a will become a normal student.', 'Remove')) {
                    await act(() => api.call('owner_remove_admin', {'p_email': a}), 'Admin removed');
                  }
                },
                child: const Text('Remove'),
              ),
          ]),
        if (widget.isOwner) ...[
          const SizedBox(height: 14),
          TextField(controller: _admin, style: inputStyle, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(hintText: 'Gmail of the new admin')),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: working ? null : () async {
              if (await act(() => api.call('owner_add_admin', {'p_email': _admin.text}), 'Admin added')) _admin.clear();
            },
            child: const Text('Add admin'),
          ),
        ],
      ]),
      _Card(children: [
        Text('Code changes every', style: title(22)),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final p in periods.entries)
            ChoiceChip(
              label: Text(p.value), selected: data['otp_period'] == p.key,
              onSelected: working ? null : (_) => act(() => api.call('admin_set_period', {'p_seconds': p.key})),
            ),
        ]),
      ]),
      Padding(padding: const EdgeInsets.all(4), child: Text('Signed in as ${widget.email}', style: const TextStyle(fontSize: 14))),
      OutlinedButton(onPressed: api.signOut, child: const Text('Sign out')),
    ]);
  }
}
