import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'backend.dart';
import 'student.dart';
import 'theme.dart';
import 'update.dart';

typedef Json = Map<String, dynamic>;
List<Json> _list(dynamic v) => [for (final x in v as List) Json.from(x as Map)];

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key, required this.api, required this.isOwner, required this.email, this.update});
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
    appBar: AppBar(
      backgroundColor: stage, foregroundColor: cream, toolbarHeight: 68,
      title: Text(const ['Requests', 'Students', 'Updates', 'Settings'][_tab], style: title(30)),
      actions: [
        TextButton(
          onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => HomeScreen(name: 'Teacher', open: {for (final l in levels) l.number}))),
          child: const Text('View course'),
        ),
        const SizedBox(width: 8),
      ],
    ),
    body: Column(children: [
      if (widget.update != null) UpdateBanner(update: widget.update!),
      Expanded(
        child: switch (_tab) {
          0 => _Requests(widget.api),
          1 => _Students(widget.api),
          2 => _Updates(widget.api),
          _ => _Settings(widget.api, widget.isOwner, widget.email),
        },
      ),
    ]),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _tab, onDestinationSelected: (i) => setState(() => _tab = i),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.notifications_outlined), label: 'Requests'),
        NavigationDestination(icon: Icon(Icons.people_outline), label: 'Students'),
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
      return Center(
        child: error == null
            ? const CircularProgressIndicator()
            : Column(mainAxisSize: MainAxisSize.min, children: [
                Text(error!, textAlign: TextAlign.center),
                TextButton(onPressed: load, child: const Text('Try again')),
              ]),
      );
    }
    return RefreshIndicator(onRefresh: load, child: content(d));
  }

  Widget page(List<Widget> children) => ListView(
    physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
    children: [
      if (error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(error!, style: const TextStyle(color: gold))),
      ...children,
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
    padding: const EdgeInsets.fromLTRB(20, 90, 20, 40),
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
  const _Requests(this.api);
  final Backend api;
  @override
  State<_Requests> createState() => _RequestsState();
}

class _RequestsState extends _TabState<_Requests, Json> {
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
    final items = _list(data['items']);
    final open = items.where((r) => r['status'] != 'rejected'), declined = items.where((r) => r['status'] == 'rejected');
    return page([
      if (open.isEmpty) const _Empty('No requests waiting', 'When someone tries to get in, they show up here.'),
      for (final r in open) _request(r, data['period']),
      if (declined.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(4, 20, 4, 12), child: Text('Declined', style: title(22))),
      for (final r in declined)
        _Card(children: [
          ..._person(r),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: working ? null : () => _decide(r, true), child: const Text('Approve after all')),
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
  const _Students(this.api);
  final Backend api;
  @override
  State<_Students> createState() => _StudentsState();
}

class _StudentsState extends _TabState<_Students, (List<Json>, List<Json>)> {
  String _query = '';
  String? _open;
  @override
  Backend get api => widget.api;
  @override
  Future<(List<Json>, List<Json>)> fetch() async => (_list(await api.call('admin_users')), _list(await api.call('admin_blocks')));

  Future<void> _editLevels(Json u) async {
    final chosen = await showModalBottomSheet<Set<int>>(
      context: context, isScrollControlled: true, backgroundColor: card, useSafeArea: true,
      builder: (_) => _LevelPicker(name: u['full_name'], open: openLevels(u)),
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
          FilledButton.icon(
            onPressed: working ? null : () => _editLevels(u),
            icon: const Icon(Icons.lock_open, color: ink), label: Text('Levels: ${openLevels(u).length} of ${levels.length} open'),
          ),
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
  const _LevelPicker({required this.name, required this.open});
  final String name;
  final Set<int> open;
  @override
  State<_LevelPicker> createState() => _LevelPickerState();
}

class _LevelPickerState extends State<_LevelPicker> {
  late final _open = {...widget.open};

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Padding(
      padding: const EdgeInsets.fromLTRB(22, 22, 12, 6),
      child: Row(children: [
        Expanded(child: Text('Levels for ${widget.name}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
        TextButton(
          onPressed: () => setState(() => _open.length == levels.length ? _open.clear() : _open.addAll([for (final l in levels) l.number])),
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
              secondary: ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.asset(l.image, width: 52, height: 38, fit: BoxFit.cover, excludeFromSemantics: true)),
              title: Text('${l.number}. ${l.name}', style: const TextStyle(fontSize: 16)),
              value: _open.contains(l.number),
              onChanged: (on) => setState(() => on ? _open.add(l.number) : _open.remove(l.number)),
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

// ---------- updates ----------

class _Updates extends StatefulWidget {
  const _Updates(this.api);
  final Backend api;
  @override
  State<_Updates> createState() => _UpdatesState();
}

class _UpdatesState extends _TabState<_Updates, List<Json>> {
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
