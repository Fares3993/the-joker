import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'backend.dart';
import 'theme.dart';
import 'update.dart';

const _body = TextStyle(fontSize: 16, height: 1.55, color: cream);

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key, required this.api});
  final Backend api;

  @override
  Widget build(BuildContext context) {
    return CityScreen(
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
        Text('The Joker', style: title(44)),
        const SizedBox(height: 6),
        Text('Fluent Future', style: title(20, goldText)),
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
  Widget build(BuildContext context) => CityScreen(
    bottom: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Saving…' : 'Continue')),
      TextButton(onPressed: widget.api.signOut, child: const Text('Use another Google account')),
    ]),
    children: [
      Text('What is your name?', style: title(34), textAlign: TextAlign.center),
      const SizedBox(height: 10),
      Text(widget.email, style: const TextStyle(fontSize: 15, color: goldText)),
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
    child: Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, height: 1.4, fontWeight: FontWeight.w600, color: Color(0xFFFFC2B8))),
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
      return CityScreen(
        bottom: OutlinedButton(onPressed: api.signOut, child: const Text('Sign out')),
        children: [
          Text('Request declined', style: title(36), textAlign: TextAlign.center),
          const SizedBox(height: 14),
          const Text('The admin did not approve this phone. If you think this is a mistake, talk to your teacher.', textAlign: TextAlign.center, style: _body),
        ],
      );
    }
    final approved = request == 'approved';
    return CityScreen(
      bottom: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FilledButton(onPressed: _busy || _code.text.length != 6 ? null : _submit, child: Text(_busy ? 'Checking…' : 'Enter')),
        TextButton(onPressed: api.signOut, child: const Text('Use another Google account')),
      ]),
      children: [
        Text('Enter your code', style: title(38), textAlign: TextAlign.center),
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
                  color: cream, borderRadius: BorderRadius.circular(8),
                  border: Border.all(width: 3, color: i == _code.text.length ? gold : cream),
                ),
                child: Text(i < _code.text.length ? _code.text[i] : '', style: title(28, const Color(0xFF3B0E18)).copyWith(fontFeatures: const [FontFeature.liningFigures()])),
              ),
            ),
        ]),
      ),
      Positioned.fill(
        child: TextField(
          controller: _code, focusNode: _focus, autofocus: true, expands: true, maxLines: null,
          keyboardType: TextInputType.number, showCursor: false, enableInteractiveSelection: true,
          style: const TextStyle(color: Colors.transparent, fontSize: 28),
          decoration: const InputDecoration(filled: false, border: InputBorder.none, semanticCounterText: 'Six digit code'),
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
  Widget build(BuildContext context) => CityScreen(
    bottom: OutlinedButton(onPressed: onSignOut, child: const Text('Sign out')),
    children: [
      Text('Account blocked', style: title(38), textAlign: TextAlign.center),
      const SizedBox(height: 14),
      const Text('The admin has blocked this account. You cannot use the app.', textAlign: TextAlign.center, style: _body),
    ],
  );
}

class Skill {
  const Skill(this.name, this.icon, this.color, this.inset);
  final String name;
  final IconData icon;
  final Color color;
  final double inset;
}

const skills = [
  Skill('Speaking', Icons.sms_outlined, Color(0xFF1D3A5F), 28),
  Skill('Listening', Icons.headphones_outlined, Color(0xFF20303F), 0),
  Skill('Reading', Icons.menu_book_outlined, Color(0xFF0F5257), 16),
  Skill('Writing', Icons.edit_outlined, Color(0xFF7A1F30), 0),
  Skill('Grammar', Icons.article_outlined, Color(0xFF4A1526), 8),
];

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.name, this.studentNo, this.update, this.onSignOut});
  final String name;
  final int? studentNo;
  final Map<String, dynamic>? update;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    final u = update;
    return Scaffold(
      backgroundColor: deep,
      body: Column(children: [
        if (u != null) UpdateBanner(update: u, top: true),
        Expanded(child: MediaQuery.removePadding(context: context, removeTop: u != null, child: LayoutBuilder(builder: (context, box) {
        final top = MediaQuery.paddingOf(context).top;
        // Leave exactly the room the five books need; scroll on short screens.
        final cityH = (box.maxHeight - 5 * 91 - 54).clamp(270.0, box.maxWidth * 420 / 390);
        return SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              height: cityH,
              child: Stack(clipBehavior: Clip.hardEdge, children: [
                const Positioned(top: 0, left: 0, right: 0, child: City()),
                Positioned(
                  left: 22, bottom: 34, width: box.maxWidth * .58,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Hello, ${name.split(' ').first}', style: const TextStyle(fontSize: 16)),
                    if (studentNo != null) Text('ID $studentNo', style: const TextStyle(fontSize: 15, height: 1.5, fontWeight: FontWeight.w700, color: goldText)),
                    const SizedBox(height: 4),
                    Text("Open today's\nbook", style: title(34)),
                  ]),
                ),
                if (onSignOut != null)
                  Positioned(
                    top: top + 4, left: 8,
                    child: IconButton(
                      tooltip: 'Sign out', icon: const Icon(Icons.logout, color: cream),
                      onPressed: () async {
                        if (await confirm(context, 'Sign out?', 'You can sign in again on this phone without a new code.', 'Sign out')) onSignOut!();
                      },
                    ),
                  )
                else
                  Positioned(top: top + 4, left: 8, child: const BackButton(color: cream)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(children: [for (final s in skills) _Book(s)]),
            ),
            Container(height: 14, color: const Color(0xFF8E5F2A)),
            const SizedBox(height: 40),
          ]),
        );
      }))),
      ]),
    );
  }
}

class _Book extends StatelessWidget {
  const _Book(this.skill);
  final Skill skill;

  @override
  Widget build(BuildContext context) {
    Widget band(double w) => Container(width: w, color: gold);
    return Padding(
      padding: EdgeInsets.only(top: 3, right: skill.inset),
      child: Material(
        color: skill.color,
        clipBehavior: Clip.antiAlias,
        borderRadius: const BorderRadius.horizontal(left: Radius.circular(4), right: Radius.circular(10)),
        child: InkWell(
          onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => SkillScreen(skill))),
          child: SizedBox(
            height: 88,
            child: Stack(children: [
              Positioned(left: 0, right: 0, bottom: 0, child: Container(height: 10, color: Colors.black26)),
              Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                band(4), const SizedBox(width: 6), band(4), const SizedBox(width: 20),
                Icon(skill.icon, color: goldText, size: 30),
                const SizedBox(width: 16),
                Expanded(child: Align(alignment: Alignment.centerLeft, child: Text(skill.name, style: title(25)))),
                band(6), const SizedBox(width: 20),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

class SkillScreen extends StatelessWidget {
  const SkillScreen(this.skill, {super.key});
  final Skill skill;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: skill.color,
    appBar: AppBar(backgroundColor: skill.color, foregroundColor: cream),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 0, 32, 96),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(skill.icon, color: goldText, size: 72),
          const SizedBox(height: 20),
          Text(skill.name, style: title(42)),
          const SizedBox(height: 12),
          const Text('No lessons here yet. They will appear on this page as soon as your teacher adds them.', textAlign: TextAlign.center, style: _body),
        ]),
      ),
    ),
  );
}
