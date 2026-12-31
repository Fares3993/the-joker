import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'admin.dart';
import 'backend.dart';
import 'course.dart';
import 'firebase_backend.dart';
import 'offline.dart';
import 'opening.dart';
import 'sounds.dart';
import 'student.dart';
import 'theme.dart';
import 'update.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await Firebase.initializeApp();
  await loadSounds();
  runApp(JokerApp(backend: OfflineBackend(FirebaseBackend()), device: await Device.load()));
}

class JokerApp extends StatelessWidget {
  const JokerApp({super.key, required this.backend, required this.device});
  final Backend backend;
  final Device device;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'The Joker',
    debugShowCheckedModeBanner: false,
    theme: jokerTheme(),
    builder: (context, child) {
      final b = backend;
      return OpeningCurtain(child: b is OfflineBackend ? NetStrip(backend: b, child: child!) : child!);
    },
    home: Gate(backend: backend, device: device),
  );
}

/// A strip under every screen while there is no internet or something is waiting to be sent.
class NetStrip extends StatelessWidget {
  const NetStrip({super.key, required this.backend, required this.child});
  final OfflineBackend backend;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: backend.net,
    builder: (context, n, _) {
      final waiting = n.waiting == 0 ? '' : n.waiting == 1 ? '1 change' : '${n.waiting} changes';
      final text = n.problem ??
          (n.offline
              ? 'No internet.${waiting.isEmpty ? '' : ' $waiting saved, will be sent later.'}'
              : waiting.isEmpty ? null : 'Sending $waiting…');
      // The keyboard needs the room more.
      final shown = text != null && MediaQuery.viewInsetsOf(context).bottom == 0;
      return Column(children: [
        Expanded(child: MediaQuery.removePadding(context: context, removeBottom: shown, child: child)),
        if (shown)
          Material(
            color: card,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                child: Row(children: [
                  Icon(n.problem != null ? Icons.error_outline : n.offline ? Icons.cloud_off : Icons.cloud_upload_outlined, color: gold, size: 20),
                  const SizedBox(width: 12),
                  Expanded(child: Text(text, style: const TextStyle(color: cream, fontSize: 14, height: 1.35))),
                  if (n.problem != null) TextButton(onPressed: backend.dismissProblem, child: const Text('OK')),
                ]),
              ),
            ),
          ),
      ]);
    },
  );
}

/// Decides which screen this phone may see. The server gives the answer; this only shows it.
class Gate extends StatefulWidget {
  const Gate({super.key, required this.backend, required this.device});
  final Backend backend;
  final Device device;
  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> with WidgetsBindingObserver {
  Backend get api => widget.backend;
  Map<String, dynamic>? _status, _update;
  String? _error;
  bool _busy = false, _again = false;
  Timer? _timer, _updates;
  StreamSubscription<void>? _auth;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _auth = api.authChanges.listen((_) => _refresh(), onError: (Object e) {
      if (mounted) toast(context, 'Google sign-in did not finish. Please try again.');
    });
    _refresh();
    // So a new version shows up while the app is open, too.
    _updates = Timer.periodic(const Duration(minutes: 2), (_) => _checkUpdate());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _auth?.cancel();
    _timer?.cancel();
    _updates?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _refresh();
    if (s == AppLifecycleState.paused) _timer?.cancel();
  }

  Future<void> _checkUpdate() async {
    final life = WidgetsBinding.instance.lifecycleState;
    if (_busy || _status == null || (life != null && life != AppLifecycleState.resumed)) return;
    try {
      final update = await api.call('check_update', {'p_version_code': widget.device.versionCode}).timeout(const Duration(seconds: 20));
      if (!_busy && _status != null) _show(_status!, update == null ? null : Map.of(update));
    } catch (_) {
      // The next check will do.
    }
  }

  Future<void> _refresh() async {
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    _timer?.cancel();
    try {
      final update = await api.call('check_update', {'p_version_code': widget.device.versionCode}).timeout(const Duration(seconds: 20));
      Map<String, dynamic> status = {'state': 'login'};
      if (api.signedIn) {
        status = Map.of(await api.call('my_status', widget.device.params).timeout(const Duration(seconds: 20)));
        if (status['state'] == 'signed_out') {
          await api.signOut();
          status = {'state': 'login'};
        }
      }
      _show(status, update == null ? null : Map.of(update));
    } catch (e) {
      // Keep the current screen on a brief network drop; the server guards the data anyway.
      if (mounted) setState(() => _error = errorText(e));
      stageReady.value = true;
    } finally {
      _busy = false;
      if (_again) {
        _again = false;
        unawaited(_refresh());
      } else if (mounted) {
        final waiting = _status?['state'] == 'otp' && _status?['request'] != 'approved';
        _timer = Timer(api.live ? const Duration(minutes: 10) : Duration(seconds: waiting ? 5 : 45), _refresh);
      }
    }
  }

  void _show(Map<String, dynamic> status, Map<String, dynamic>? update) {
    if (!mounted) return;
    // Losing access must also close any page opened on top of this one.
    Set<int> open(Map<String, dynamic> s) => s['state'] == 'active' ? {for (final l in levelsOf(s['course'])) l.id}.intersection(openLevels(s)) : {};
    if (_status != null && (_status!['state'] != status['state'] || open(_status!).difference(open(status)).isNotEmpty) || update?['mandatory'] == true) {
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
    // Admins, and students an admin allowed it for.
    bool allowed(Map<String, dynamic>? s) => s?['state'] == 'admin' || (s?['state'] == 'active' && s?['screenshots'] == true);
    if (allowed(status) != allowed(_status)) unawaited(Device.allowScreenshots(allowed(status)));
    setState(() {
      _status = status;
      _update = update;
      _error = null;
    });
    stageReady.value = true;
  }

  @override
  Widget build(BuildContext context) {
    final s = _status;
    if (s == null) {
      return StageScreen(photo: true, children: [
        Text('The Joker', style: title(44, gold)),
        const SizedBox(height: 28),
        if (_error == null) const CircularProgressIndicator() else ...[
          Text(_error!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17)),
          const SizedBox(height: 20),
          FilledButton(onPressed: () { setState(() => _error = null); _refresh(); }, child: const Text('Try again')),
        ],
      ]);
    }
    if (_update?['mandatory'] == true) return UpdateScreen(update: _update!);
    return switch (s['state']) {
      'need_name' => NameScreen(api: api, device: widget.device, email: s['email'], onDone: _refresh),
      'otp' => OtpScreen(api: api, device: widget.device, status: s, onDone: _refresh),
      'blocked' => BlockedScreen(onSignOut: api.signOut),
      'active' => HomeScreen(name: s['full_name'], studentNo: s['student_no'], api: api, levels: levelsOf(s['course']), open: openLevels(s), points: {for (final e in (s['points'] as Map? ?? const {}).entries) int.parse('${e.key}'): e.value as num}, update: _update, onSignOut: api.signOut),
      'admin' => AdminScreen(api: api, levels: levelsOf(s['course']), isOwner: s['is_owner'], email: s['email'], update: _update),
      _ => LoginScreen(api: api),
    };
  }
}
