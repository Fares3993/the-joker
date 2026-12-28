import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'backend.dart';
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
  const Skill(this.name, this.icon, {this.red = false});
  final String name;
  final IconData icon;
  final bool red;
}

const skills = [
  Skill('Speaking', Icons.sms_outlined),
  Skill('Listening', Icons.headphones_outlined, red: true),
  Skill('Reading', Icons.menu_book_outlined),
  Skill('Writing', Icons.edit_outlined, red: true),
  Skill('Grammar', Icons.article_outlined),
];

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.name, required this.levels, required this.open, this.api, this.points = const {}, this.studentNo, this.update, this.onSignOut});
  final String name;
  final List<Level> levels;

  /// IDs of the levels this person may open.
  final Set<int> open;

  /// For a student, whose record is shown. Null when an admin is only looking at the course.
  final Backend? api;

  /// The student's points in each level, by ID.
  final Map<int, num> points;
  final int? studentNo;
  final Map<String, dynamic>? update;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    final u = update;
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
                _LevelCard(l, open.contains(l.id), _goal(l), () => LevelScreen(l, record: api == null ? null : () => SheetScreen(api: api!, level: l, userId: api!.userId!, name: name, studentNo: studentNo, next: levels.elementAtOrNull(l.number)))),
            ]),
          );
        }))),
      ]),
    );
  }

  /// How far a closed level is from opening by itself.
  ({num have, int need, String from})? _goal(Level l) {
    if (l.need == null || open.contains(l.id)) return null;
    final before = levels[l.number - 2];
    return (have: points[before.id] ?? 0, need: l.need!, from: before.name);
  }

  Widget _header(BuildContext context) => Row(children: [
    if (onSignOut == null) const BackButton(color: cream),
    const CircleAvatar(radius: 36, backgroundImage: AssetImage('assets/images/logo.jpg')),
    const SizedBox(width: 14),
    Expanded(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Hello, ${name.split(' ').first}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, color: soft)),
        const SizedBox(height: 2),
        FittedBox(fit: BoxFit.scaleDown, child: Text('The Joker', style: title(22, gold))),
        if (studentNo != null) Text('ID $studentNo', style: const TextStyle(fontSize: 14, height: 1.5, fontWeight: FontWeight.w600)),
      ]),
    ),
    const SizedBox(width: 8),
    const Hat(width: 60),
    if (onSignOut != null)
      IconButton(
        tooltip: 'Sign out', icon: const Icon(Icons.logout, color: soft),
        onPressed: () async {
          if (await confirm(context, 'Sign out?', 'You can sign in again on this phone without a new code.', 'Sign out')) onSignOut!();
        },
      ),
  ]);
}

class _LevelCard extends StatelessWidget {
  const _LevelCard(this.level, this.open, this.goal, this.page);
  final ({num have, int need, String from})? goal;
  final Widget Function() page;
  final Level level;
  final bool open;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Semantics(
        button: true, label: open ? null : 'Locked',
        child: Material(
          color: card, clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: open ? gold : cardLine, width: open ? 1.5 : 1)),
          child: InkWell(
            onTap: () => open
                ? Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page()))
                : toast(context, goal == null ? '${level.name} is locked. Your teacher opens it for you.' : '${level.name} opens when you have ${goal!.need} points in ${goal!.from}.'),
            child: Stack(children: [
              // The picture fills the right side and melts into the card.
              Positioned(
                top: 0, bottom: 0, right: 0, width: 184,
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (r) => const LinearGradient(colors: [Colors.transparent, Colors.black], stops: [0, .42]).createShader(r),
                  child: Opacity(opacity: open ? 1 : .45, child: Image.asset(level.image, fit: BoxFit.cover, excludeFromSemantics: true)),
                ),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 124),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Level ${level.number}', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: open ? gold : soft)),
                        const SizedBox(height: 5),
                        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(level.name, style: title(26, open ? cream : soft))),
                        if (level.subtitle.isNotEmpty) Text(level.subtitle, style: title(15, soft).copyWith(height: 1.5)),
                        if (goal != null) ...[
                          const SizedBox(height: 10),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(3),
                            child: LinearProgressIndicator(value: (goal!.have / goal!.need).clamp(0, 1).toDouble(), minHeight: 5, color: gold, backgroundColor: cardLine),
                          ),
                          const SizedBox(height: 6),
                          Text('${gradeText(goal!.have)} of ${goal!.need} points in ${goal!.from}', style: const TextStyle(fontSize: 13, height: 1.35, color: soft)),
                        ],
                      ]),
                    ),
                    SizedBox(
                      width: 146,
                      child: open ? null : const Center(child: CircleAvatar(radius: 23, backgroundColor: Color(0xCC170B12), child: Icon(Icons.lock_outline, color: cream, size: 23))),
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

/// One level: its picture and the five skills.
class LevelScreen extends StatelessWidget {
  const LevelScreen(this.level, {super.key, this.record});
  final Widget Function()? record;
  final Level level;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SingleChildScrollView(
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Stack(children: [
          AspectRatio(aspectRatio: 360 / 240, child: Image.asset(level.image, fit: BoxFit.cover, excludeFromSemantics: true)),
          const Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment(0, .1), end: Alignment.bottomCenter, colors: [Color(0x00170B12), stage]),
          ))),
          Positioned(
            top: MediaQuery.paddingOf(context).top + 8, left: 12,
            child: const CircleAvatar(radius: 24, backgroundColor: Color(0xCC170B12), child: BackButton(color: cream)),
          ),
        ]),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Level ${level.number}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: gold)),
            const SizedBox(height: 4),
            Text(level.name, style: title(36)),
            const SizedBox(height: 20),
            if (record != null) _Card('Progress record', Icons.fact_check_outlined, record!, line: gold),
            for (final s in skills) _Card(s.name, s.icon, () => SkillScreen(level, s), color: s.red ? wine : card, line: s.red ? wineLine : cardLine),
          ]),
        ),
      ]),
    ),
  );
}

class _Card extends StatelessWidget {
  const _Card(this.name, this.icon, this.page, {this.color = card, this.line = cardLine});
  final String name;
  final IconData icon;
  final Widget Function() page;
  final Color color, line;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 11),
    child: Material(
      color: color, clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: line)),
      child: InkWell(
        onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page())),
        child: Container(
          constraints: const BoxConstraints(minHeight: 72), padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(children: [
            Icon(icon, color: gold, size: 30),
            const SizedBox(width: 18),
            Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(name, style: title(21)))),
            const Icon(Icons.chevron_right, color: gold),
          ]),
        ),
      ),
    ),
  );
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
