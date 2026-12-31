import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'backend.dart';
import 'celebrate.dart';
import 'certificate.dart';
import 'course.dart';
import 'dedication.dart';
import 'hard.dart';
import 'opening.dart' show showOpening;
import 'level.dart';
import 'rush.dart' show RushScreen, LittleCards;
import 'sheet.dart';
import 'sounds.dart';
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

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.name, required this.levels, required this.open, required this.api, required this.points, required this.onSignOut, this.studentNo, this.update});
  final String name;
  final List<Level> levels;

  /// IDs of the levels this person may open.
  final Set<int> open;

  final Backend api;

  /// The student's points in each level, by ID.
  final Map<int, num> points;
  final int? studentNo;
  final Map<String, dynamic>? update;
  final VoidCallback onSignOut;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  HardWords? _hard;
  List<Level> get levels => widget.levels;
  Set<int> get open => widget.open;
  num _points(Level l) => widget.points[l.id] ?? 0;
  Level? _next(Level l) => levels.elementAtOrNull(l.number);

  /// Reached its goal, and closed behind the student (the last level stays open).
  bool _done(Level l) => l.goal != null && _points(l) >= l.goal! && (!open.contains(l.id) || _next(l) == null);

  @override
  void initState() {
    super.initState();
    _welcome();
    _look();
  }

  /// The hard words may have changed on another page.
  Future<void> _look() async {
    final hard = await HardWords.load(widget.api.userId);
    if (mounted) setState(() => _hard = hard);
  }

  /// The dedication, only the first time this person gets in; then what they finished.
  Future<void> _welcome() async {
    // No level has the number 0.
    if (showOpening && await widget.api.call('celebrate', {'p_level': 0}) == true && mounted) {
      await Navigator.push(context, PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => const DedicationWelcome(), reverseTransitionDuration: const Duration(milliseconds: 500),
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      ));
    }
    if (mounted) await _celebrate();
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

  Future<void> _show(Widget page) async {
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) await _look();
  }

  Widget _congratulations(Level l) {
    certificateDay(widget.api.userId!, l.id).ignore(); // the date is the day they finished
    return CelebrationScreen(
      l, _next(l), _points(l), () => _record(l),
      () => CertificateScreen(userId: widget.api.userId!, name: widget.name, level: l, points: _points(l)));
  }

  SheetScreen _record(Level l) => SheetScreen(
    api: widget.api, level: l, next: _next(l), userId: widget.api.userId!, name: widget.name, studentNo: widget.studentNo, closed: !open.contains(l.id));

  @override
  Widget build(BuildContext context) {
    final u = widget.update, lastDone = levels.where(_done).lastOrNull;
    // The phone's back button goes to the levels first, then out.
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (gone, _) { if (!gone) setState(() => _tab = 0); },
      child: Scaffold(
        body: Column(children: [
          if (u != null) UpdateBanner(update: u, top: true),
          Expanded(child: MediaQuery.removePadding(context: context, removeTop: u != null, child: IndexedStack(index: _tab, sizing: StackFit.expand, children: [
            Builder(builder: (context) => SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 20, 20, 24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _header(context),
                const SizedBox(height: 28),
                if (_hard?.words().isNotEmpty ?? false) ...[
                  HardCard(onTap: () => _show(RushScreen.hard(widget.api.userId))),
                  const SizedBox(height: 26),
                ],
                Text('Your levels', style: title(27)),
                const SizedBox(height: 18),
                if (levels.isEmpty) const Text('No levels yet.', style: _body),
                for (final l in levels)
                  LevelCard(
                    l, open: open.contains(l.id), done: _done(l), newest: l == lastDone, goal: l.goal == null ? null : GoalBar(l, _next(l), _points(l)),
                    onTap: () => open.contains(l.id)
                        ? _show(LevelScreen(_record(l), _points(l)))
                        : _done(l) ? _show(_congratulations(l)) : toast(context, '${l.name} is still locked.'),
                  ),
              ]),
            )),
            HonorBoard(widget.api),
            const DedicationTab(),
          ]))),
        ]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab, onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.layers_outlined), selectedIcon: Icon(Icons.layers), label: 'Levels'),
            NavigationDestination(icon: Icon(Icons.emoji_events_outlined), selectedIcon: Icon(Icons.emoji_events), label: 'Honor board'),
            NavigationDestination(icon: Icon(Icons.favorite_outline), selectedIcon: Icon(Icons.favorite), label: 'Dedication'),
          ],
        ),
      ),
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
    const SoundButton(),
    IconButton(
        tooltip: 'Sign out', icon: const Icon(Icons.logout, color: soft),
        onPressed: () async {
          if (await confirm(context, 'Sign out?', 'You can sign in again on this phone without a new code.', 'Sign out')) widget.onSignOut();
        },
      ),
  ]);
}

/// Opens the words this student did not know yet, of all lectures.
class HardCard extends StatelessWidget {
  const HardCard({super.key, required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: Ink(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFF9C7440)),
        gradient: const LinearGradient(colors: [Color(0xFF5A1326), card]),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18), onTap: onTap,
        child: Padding(padding: const EdgeInsets.fromLTRB(14, 12, 12, 12), child: Row(children: [
          const ExcludeSemantics(child: SizedBox(width: 62, height: 62, child: FittedBox(child: LittleCards()))),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('My hard words', style: title(20, gold)),
            const SizedBox(height: 3),
            const Text('Practice the ones you missed', style: TextStyle(fontSize: 14.5, height: 1.35, color: soft)),
          ])),
          const Icon(Icons.chevron_right, color: gold),
        ])),
      ),
    ),
  );
}
