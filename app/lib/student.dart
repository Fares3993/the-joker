import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'backend.dart';
import 'celebrate.dart';
import 'course.dart';
import 'sheet.dart';
import 'theme.dart';
import 'update.dart';

const _body = TextStyle(fontSize: 16, height: 1.55, color: cream);

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key, required this.api});
  final Backend api;

  @override
  Widget build(BuildContext context) {
    return StageScreen(
      photo: true,
      bottom: FilledButton(
              onPressed: () async {
                try {
                  await api.signIn();
                } catch (e) {
                  if (context.mounted) toast(context, errorText(e));
                }
              },
              child: const Text('Continue with Google'),
            ),
      children: [
        Text('The Joker', style: title(44, gold)),
        const SizedBox(height: 6),
        Text('Fluent Future', style: title(18)),
      ],
    );
  }
}

class NameScreen extends StatefulWidget {
  const NameScreen({super.key, required this.api, required this.device, required this.email, required this.onDone});
  final Backend api;
  final Device device;
  final String email;
  final VoidCallback onDone;
  @override
  State<NameScreen> createState() => _NameScreenState();
}

class _NameScreenState extends State<NameScreen> {
  final _names = [for (var i = 0; i < 3; i++) TextEditingController()];
  final _phone = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _names) {
      c.dispose();
    }
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final names = [for (final c in _names) c.text.trim()];
    if (names.any((n) => n.isEmpty || n.contains(RegExp('[0-9]')))) {
      setState(() => _error = 'Fill in all three names, without numbers.');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await widget.api.call('register_name', {
        'p_full_name': names.join(' '), 'p_phone': latinDigits(_phone.text), ...widget.device.params,
      });
      widget.onDone();
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => StageScreen(
    hat: 120,
    bottom: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Saving…' : 'Continue')),
      TextButton(onPressed: widget.api.signOut, child: const Text('Use another Google account')),
    ]),
    children: [
      Text('Your name', style: title(31, gold), textAlign: TextAlign.center),
      const SizedBox(height: 10),
      Text(widget.email, style: const TextStyle(fontSize: 15, color: gold)),
      const SizedBox(height: 24),
      for (final (i, hint) in const ['First name', 'Middle name', 'Last name'].indexed) ...[
        TextField(
          controller: _names[i], style: inputStyle, textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next, maxLength: 32,
          decoration: InputDecoration(hintText: hint, counterText: ''),
        ),
        const SizedBox(height: 12),
      ],
      TextField(
        controller: _phone, style: inputStyle, keyboardType: TextInputType.phone, maxLength: 16,
        decoration: const InputDecoration(hintText: 'WhatsApp number (optional)', counterText: '', helperText: 'So the admin can send you the code'),
      ),
      if (_error != null) _Notice(_error!),
    ],
  );
}

class _Notice extends StatelessWidget {
  const _Notice(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, height: 1.4, fontWeight: FontWeight.w600, color: warn)),
  );
}

/// Arabic and Persian keyboards type other digits; the code must still match.
String latinDigits(String s) => s.replaceAllMapped(RegExp('[\u0660-\u0669\u06F0-\u06F9]'), (m) {
  final c = m[0]!.codeUnitAt(0);
  return '${c - (c >= 0x06F0 ? 0x06F0 : 0x0660)}';
});

class OtpScreen extends StatefulWidget {
  const OtpScreen({super.key, required this.api, required this.device, required this.status, required this.onDone});
  final Backend api;
  final Device device;
  final Map<String, dynamic> status;
  final VoidCallback onDone;
  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final _code = TextEditingController();
  final _focus = FocusNode();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || _code.text.length != 6) return;
    setState(() { _busy = true; _error = null; });
    try {
      final Map r = await widget.api.call('submit_otp', {'p_code': _code.text, ...widget.device.params});
      if (!mounted) return;
      final message = switch (r['result']) {
        'ok' || 'refresh' => null,
        'expired' => 'That code has expired. Ask for the new one and type it here.',
        'not_approved' => 'The admin has not approved your request yet.',
        'locked' => 'Too many wrong codes. Try again in ${r['seconds']} seconds.',
        _ => 'Wrong code. ${r['left']} tries left.',
      };
      if (message == null) {
        widget.onDone();
      } else {
        _code.clear();
        setState(() => _error = message);
        _focus.requestFocus();
      }
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final request = widget.status['request'], api = widget.api;
    if (request == 'rejected') {
      return StageScreen(
        bottom: OutlinedButton(onPressed: api.signOut, child: const Text('Sign out')),
        children: [
          Text('Request declined', style: title(29, gold), textAlign: TextAlign.center),
          const SizedBox(height: 14),
          const Text('The admin did not approve this phone. If you think this is a mistake, talk to your teacher.', textAlign: TextAlign.center, style: _body),
        ],
      );
    }
    final approved = request == 'approved';
    return StageScreen(
      bottom: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FilledButton(onPressed: _busy || _code.text.length != 6 ? null : _submit, child: Text(_busy ? 'Checking…' : 'Enter')),
        TextButton(onPressed: api.signOut, child: const Text('Use another Google account')),
      ]),
      children: [
        Text('Enter your code', style: title(31, gold), textAlign: TextAlign.center),
        const SizedBox(height: 12),
        Text(
          widget.status['waiting'] == true
              ? 'Your name is saved. Your request goes to the admin when the internet is back.'
              : approved
              ? 'The admin approved you and will send you a code. If it expires, type the new one here.'
              : widget.status['new_device'] == true
              ? 'This is a new phone. We asked the admin to approve it. Keep this page open.'
              : 'We sent your request to the admin. Keep this page open; your code comes from them.',
          textAlign: TextAlign.center, style: _body,
        ),
        const SizedBox(height: 26),
        _boxes(),
        if (_error != null) _Notice(_error!),
      ],
    );
  }

  // One real text field over six drawn boxes, so paste and backspace just work.
  Widget _boxes() => SizedBox(
    height: 64,
    child: Stack(children: [
      ExcludeSemantics(
        child: Row(children: [
          for (var i = 0; i < 6; i++)
            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0xFF241019), borderRadius: BorderRadius.circular(12),
                  border: Border.all(width: i == _code.text.length ? 3 : 1.5, color: gold),
                ),
                child: Text(i < _code.text.length ? _code.text[i] : '', style: title(28).copyWith(fontFeatures: const [FontFeature.liningFigures()])),
              ),
            ),
        ]),
      ),
      Positioned.fill(
        child: TextField(
          controller: _code, focusNode: _focus, autofocus: true, expands: true, maxLines: null,
          keyboardType: TextInputType.number, showCursor: false, enableInteractiveSelection: true,
          style: const TextStyle(color: Colors.transparent, fontSize: 28),
          decoration: const InputDecoration(filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, semanticCounterText: 'Six digit code'),
          inputFormatters: [
            TextInputFormatter.withFunction((_, v) {
              var t = latinDigits(v.text).replaceAll(RegExp('[^0-9]'), '');
              if (t.length > 6) t = t.substring(0, 6);
              return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
            }),
          ],
          onChanged: (t) {
            setState(() => _error = null);
            if (t.length == 6) _submit();
          },
        ),
      ),
    ]),
  );
}

class BlockedScreen extends StatelessWidget {
  const BlockedScreen({super.key, required this.onSignOut});
  final VoidCallback onSignOut;
  @override
  Widget build(BuildContext context) => StageScreen(
    bottom: OutlinedButton(onPressed: onSignOut, child: const Text('Sign out')),
    children: [
      Text('Account blocked', style: title(31, gold), textAlign: TextAlign.center),
      const SizedBox(height: 14),
      const Text('The admin has blocked this account. You cannot use the app.', textAlign: TextAlign.center, style: _body),
    ],
  );
}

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

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.name, required this.levels, required this.open, required this.api, required this.points, required this.onSignOut, this.studentNo, this.update});
  final String name;
  final List<Level> levels;

  /// IDs of the levels this person may open.
  final Set<int> open;

  final Backend api;

  /// The student's points in each level, by ID. Kept fresh on open pages, too.
  final ValueListenable<Map<int, num>> points;
  final int? studentNo;
  final Map<String, dynamic>? update;
  final VoidCallback onSignOut;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Level> get levels => widget.levels;
  Set<int> get open => widget.open;
  num _points(Level l) => widget.points.value[l.id] ?? 0;
  Level? _next(Level l) => levels.elementAtOrNull(l.number);

  /// Reached its goal, and closed behind the student (the last level stays open).
  bool _done(Level l) => l.goal != null && _points(l) >= l.goal! && (!open.contains(l.id) || _next(l) == null);

  @override
  void initState() {
    super.initState();
    _celebrate();
  }

  @override
  void didUpdateWidget(HomeScreen old) {
    super.didUpdateWidget(old);
    _celebrate();
  }

  Future<void> _celebrate() async {
    Level? latest;
    for (final l in levels.where(_done).toList()) {
      if (await widget.api.call('celebrate', {'p_level': l.id}) == true) latest = l;
    }
    if (latest == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _show(_congratulations(latest!));
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  void _show(Widget page) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  Widget _congratulations(Level l) => CelebrationScreen(l, _next(l), _points(l), () => _record(l));

  SheetScreen _record(Level l) => SheetScreen(
    api: widget.api, level: l, next: _next(l), userId: widget.api.userId!, name: widget.name, studentNo: widget.studentNo, closed: !open.contains(l.id));

  @override
  Widget build(BuildContext context) {
    final u = widget.update, lastDone = levels.where(_done).lastOrNull;
    return Scaffold(
      body: Column(children: [
        if (u != null) UpdateBanner(update: u, top: true),
        Expanded(child: MediaQuery.removePadding(context: context, removeTop: u != null, child: Builder(builder: (context) {
          final safe = MediaQuery.paddingOf(context);
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20, safe.top + 20, 20, safe.bottom + 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _header(context),
              const SizedBox(height: 28),
              Text('Your levels', style: title(27)),
              const SizedBox(height: 18),
              if (levels.isEmpty) const Text('No levels yet.', style: _body),
              for (final l in levels)
                _LevelCard(
                  l, open: open.contains(l.id), done: _done(l), newest: l == lastDone, goal: GoalBar(l, _next(l), _points(l)),
                  onTap: () => open.contains(l.id)
                      ? _show(LevelScreen(l, _next(l), widget.points, () => _record(l)))
                      : _done(l) ? _show(_congratulations(l)) : toast(context, '${l.name} is still locked.'),
                ),
            ]),
          );
        }))),
      ]),
    );
  }

  Widget _header(BuildContext context) => Row(children: [
    const CircleAvatar(radius: 36, backgroundImage: AssetImage('assets/images/logo.jpg')),
    const SizedBox(width: 14),
    Expanded(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Hello, ${widget.name.split(' ').first}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, color: soft)),
        const SizedBox(height: 2),
        FittedBox(fit: BoxFit.scaleDown, child: Text('The Joker', style: title(22, gold))),
        if (widget.studentNo != null) Text('ID ${widget.studentNo}', style: const TextStyle(fontSize: 14, height: 1.5, fontWeight: FontWeight.w600)),
      ]),
    ),
    const SizedBox(width: 8),
    const Hat(width: 60),
    IconButton(
        tooltip: 'Sign out', icon: const Icon(Icons.logout, color: soft),
        onPressed: () async {
          if (await confirm(context, 'Sign out?', 'You can sign in again on this phone without a new code.', 'Sign out')) widget.onSignOut();
        },
      ),
  ]);
}

class _LevelCard extends StatelessWidget {
  const _LevelCard(this.level, {required this.open, required this.done, required this.newest, required this.goal, required this.onTap});
  final Level level;

  /// [done]: the goal is reached. Only the [newest] such card moves, to spare the battery.
  final bool open, done, newest;
  final Widget goal;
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
                        ] else if (level.goal != null)
                          Padding(padding: const EdgeInsets.only(top: 10), child: goal),
                      ]),
                    ),
                    SizedBox(
                      width: 146,
                      child: done
                          ? const Center(child: CircleAvatar(radius: 26, backgroundColor: gold, child: Icon(Icons.emoji_events, color: ink, size: 28)))
                          : open ? null : const Center(child: CircleAvatar(radius: 23, backgroundColor: Color(0xCC170B12), child: Icon(Icons.lock_outline, color: cream, size: 23))),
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

/// One level: its picture, the student's performance and the five skills.
class LevelScreen extends StatelessWidget {
  const LevelScreen(this.level, this.next, this.points, this.record, {super.key});
  final Level level;
  final Level? next;
  final ValueListenable<Map<int, num>> points;
  final Widget Function() record;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: CustomScrollView(slivers: [
      SliverAppBar(
        pinned: true, expandedHeight: 236, backgroundColor: stage, surfaceTintColor: Colors.transparent, leadingWidth: 68,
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
          ValueListenableBuilder(valueListenable: points, builder: (_, p, _) => _Performance(level, next, p[level.id] ?? 0, record)),
          const SizedBox(height: 26),
          Text('Skills', style: title(22)),
          const SizedBox(height: 14),
          for (var i = 0; i < skills.length; i += 2)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(children: [
                Expanded(child: _SkillTile(level, skills[i], wide: i + 1 == skills.length)),
                if (i + 1 < skills.length) ...[const SizedBox(width: 12), Expanded(child: _SkillTile(level, skills[i + 1]))],
              ]),
            ),
        ]),
      ),
    ]),
  );
}

/// The one card on the page that stands out: where the student is, and the way to their grades.
class _Performance extends StatelessWidget {
  const _Performance(this.level, this.next, this.points, this.record);
  final Level level;
  final Level? next;
  final num points;
  final Widget Function() record;

  @override
  Widget build(BuildContext context) {
    final goal = level.goal, part = goal == null ? 0.0 : (points / goal).clamp(0, 1).toDouble();
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        boxShadow: [BoxShadow(color: gold.withValues(alpha: .16), blurRadius: 26, offset: const Offset(0, 6))],
      ),
      child: Material(
        clipBehavior: Clip.antiAlias, color: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: const BorderSide(color: gold, width: 1.5)),
        child: Ink(
          decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF9A1B33), Color(0xFF4A1020)])),
          child: InkWell(
            onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => record())),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 20, 12, 20),
              child: Row(children: [
                SizedBox.square(
                  dimension: 78,
                  child: Stack(fit: StackFit.expand, children: [
                    CircularProgressIndicator(value: goal == null ? 1 : part, strokeWidth: 7, color: gold, backgroundColor: const Color(0x55170B12), strokeCap: StrokeCap.round),
                    Center(
                      child: goal == null
                          ? const Icon(Icons.insights, color: gold, size: 32)
                          // Never 100 before the goal is really reached.
                          : Padding(padding: const EdgeInsets.all(14), child: FittedBox(child: Text('${(part * 100).floor()}%', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)))),
                    ),
                  ]),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text('Performance', style: title(24))),
                    const SizedBox(height: 7),
                    Text(goal == null ? '${gradeText(points)} points so far' : '${gradeText(points)} of $goal points', style: const TextStyle(fontSize: 15, height: 1.4, fontWeight: FontWeight.w600)),
                    Text(goal == null ? 'See your grades' : goalText(level, next, points), style: const TextStyle(fontSize: 15, height: 1.4, color: gold)),
                  ]),
                ),
                const Icon(Icons.chevron_right, color: gold, size: 28),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _SkillTile extends StatelessWidget {
  const _SkillTile(this.level, this.skill, {this.wide = false});
  final Level level;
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
        onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => SkillScreen(level, skill))),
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
  const SkillScreen(this.level, this.skill, {super.key});
  final Level level;
  final Skill skill;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(backgroundColor: stage, foregroundColor: cream, title: Text('Level ${level.number}: ${level.name}', style: const TextStyle(fontSize: 17))),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 0, 32, 96),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(skill.icon, color: gold, size: 72),
          const SizedBox(height: 20),
          Text(skill.name, style: title(38, gold)),
          const SizedBox(height: 12),
          const Text('No lessons here yet. They will appear on this page as soon as your teacher adds them.', textAlign: TextAlign.center, style: _body),
        ]),
      ),
    ),
  );
}
