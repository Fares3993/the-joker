import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'backend.dart';
import 'theme.dart';

Future<String> fileHash(File f) async => (await sha256.bind(f.openRead()).first).toString();

Future<Directory> _updates() async => Directory('${(await getTemporaryDirectory()).path}/updates').create(recursive: true);

/// A fresh download of any APK, for an admin to look at before requiring it.
Future<File> downloadApk(String url, {required void Function(double) onProgress}) async {
  final file = File('${(await _updates()).path}/check.apk');
  final client = http.Client();
  try {
    final res = await client.send(http.Request('GET', Uri.parse(url))).timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) throw HttpException('status ${res.statusCode}');
    final sink = file.openWrite();
    var got = 0;
    try {
      await for (final chunk in res.stream.timeout(const Duration(seconds: 30))) {
        sink.add(chunk);
        got += chunk.length;
        if (res.contentLength != null) onProgress(got / res.contentLength!);
      }
    } finally {
      await sink.close();
    }
  } finally {
    client.close();
  }
  return file;
}

enum Fetch { idle, running, waiting, ready, failed }

/// The download of an update. It belongs to the app, not to a screen, so closing the sheet does not
/// stop it. What has arrived stays on the phone: after a cut, or after the app was closed, it goes
/// on from there. Only the exact published file (its SHA-256) is ever installed.
class UpdateDownload extends ChangeNotifier {
  UpdateDownload({this.folder = _updates, this.client = http.Client.new, this.install = Device.install, this.pause = const Duration(seconds: 1)});
  static UpdateDownload instance = UpdateDownload();

  final Future<Directory> Function() folder;
  final http.Client Function() client;
  final Future<bool> Function(String path) install;

  /// The first wait after a cut; it doubles up to ten times this.
  final Duration pause;

  Fetch state = Fetch.idle;
  double? progress;
  String? message;
  String? _sha;
  File? _file;
  bool _open = false; // the student asked for it, so open the installer at the end
  int _run = 0;
  AppLifecycleListener? _life;

  bool isFor(Map update) => _sha != null && _sha == update['sha256'];
  bool get busy => state == Fetch.running || state == Fetch.waiting;

  /// Goes on with a download that was started before; does nothing if there is none.
  Future<void> resume(Map update) async {
    final sha = update['sha256'] as String?;
    if (sha == null || isFor(update)) return;
    if (busy) return _start(update, _open); // a newer version came out meanwhile
    try {
      final dir = await folder();
      if (isFor(update) || busy) return;
      if (await File('${dir.path}/$sha.part').exists() || await File('${dir.path}/$sha.apk').exists()) await _start(update, false);
    } catch (_) {} // no folder: the button still works
  }

  /// The Update button.
  Future<void> begin(Map update) async {
    if (isFor(update) && busy) return;
    if (isFor(update) && state == Fetch.ready && await _file!.exists()) return _install();
    await _start(update, true);
  }

  void _set(Fetch s, {String? message}) {
    state = s;
    this.message = message;
    notifyListeners();
  }

  Future<void> _start(Map update, bool open) async {
    final run = ++_run;
    _sha = '${update['sha256']}';
    _open = open;
    progress = null;
    _set(Fetch.running);
    try {
      final file = await _fetch(run, '${update['url']}', _sha!);
      if (run != _run || file == null) return;
      _file = file;
      _set(Fetch.ready);
      if (!_open) return;
      final life = WidgetsBinding.instance.lifecycleState;
      if (life == null || life == AppLifecycleState.resumed) return await _install();
      // Android opens the installer only from an app that is on the screen.
      _life ??= AppLifecycleListener(onResume: () {
        if (_open && state == Fetch.ready) _install();
      });
    } on FileSystemException {
      if (run == _run) _set(Fetch.failed, message: 'There is not enough space on this phone. Free some, then tap Update.');
    } catch (_) {
      if (run == _run) _set(Fetch.failed, message: 'The update did not download. Try again in a few minutes.');
    }
  }

  Future<void> _install() async {
    _open = false;
    try {
      _set(Fetch.ready, message: await install(_file!.path) ? null : 'Turn on "Allow from this source", come back, then tap Install.');
    } catch (_) {
      _set(Fetch.ready, message: 'The installer did not open. Tap Install again.');
    }
  }

  /// Null when a newer download took over.
  Future<File?> _fetch(int run, String url, String sha) async {
    final dir = await folder(), done = File('${dir.path}/$sha.apk'), part = File('${dir.path}/$sha.part');
    await for (final f in dir.list()) {
      if (f is File && !f.path.endsWith('/$sha.apk') && !f.path.endsWith('/$sha.part') && !f.path.endsWith('/check.apk')) await f.delete();
    }
    if (await done.exists()) {
      if (await fileHash(done) == sha) return done;
      await done.delete();
    }
    final web = client();
    try {
      for (var cuts = 0, damaged = 0;;) {
        if (run != _run) return null;
        try {
          var have = await part.exists() ? await part.length() : 0;
          final ask = http.Request('GET', Uri.parse(url))..headers['Accept-Encoding'] = 'identity';
          if (have > 0) ask.headers['Range'] = 'bytes=$have-';
          final r = await web.send(ask).timeout(const Duration(seconds: 30));
          if (run != _run) return null;
          final code = r.statusCode;
          if (code >= 400 && code < 500 && code != 416 && code != 408 && code != 429) throw _Gone();
          // A Wi-Fi sign-in page answers 200 too; it must not replace what we have.
          if (code != 416 && (code != 200 && code != 206 || '${r.headers['content-type']}'.contains('text/html'))) throw HttpException('$code');
          if (code != 416) {
            if (code == 200) have = 0; // the whole file again
            final total = r.contentLength == null ? null : have + r.contentLength!;
            final out = await part.open(mode: have == 0 ? FileMode.write : FileMode.append);
            try {
              await for (final bytes in r.stream.timeout(const Duration(seconds: 30))) {
                if (run != _run) return null;
                await out.writeFrom(bytes);
                have += bytes.length;
                cuts = 0;
                final now = total == null ? null : min(1.0, have / total);
                if (state == Fetch.waiting || (now ?? 0) * 100 ~/ 1 != (progress ?? -1) * 100 ~/ 1) {
                  progress = now;
                  _set(Fetch.running);
                }
              }
            } finally {
              await out.close();
            }
            if (total != null && have < total) throw const HttpException('cut');
          }
          if (await fileHash(part) == sha) return await part.rename(done.path);
          await part.delete();
          if (++damaged > 1) throw _Gone();
        } on _Gone {
          rethrow;
        } on FileSystemException {
          rethrow;
        } catch (_) {
          // No internet, or it was cut: wait, then go on from the same place.
          if (run != _run) return null;
          _set(Fetch.waiting);
          await Future<void>.delayed(pause * min(10, 1 << min(cuts++, 4)));
        }
      }
    } finally {
      web.close();
    }
  }
}

class _Gone implements Exception {}

/// Follows the download of [update], and goes on with one that was cut when the app was closed.
class _Follow extends StatefulWidget {
  const _Follow({required this.update, required this.builder});
  final Map<String, dynamic> update;

  /// The state is idle while nothing was downloaded for this version.
  final Widget Function(BuildContext, UpdateDownload, Fetch) builder;
  @override
  State<_Follow> createState() => _FollowState();
}

class _FollowState extends State<_Follow> {
  final _download = UpdateDownload.instance;

  @override
  void initState() {
    super.initState();
    scheduleMicrotask(() => _download.resume(widget.update));
  }

  @override
  void didUpdateWidget(_Follow old) {
    super.didUpdateWidget(old);
    if (old.update['sha256'] != widget.update['sha256']) scheduleMicrotask(() => _download.resume(widget.update));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _download,
    builder: (c, _) => widget.builder(c, _download, _download.isFor(widget.update) ? _download.state : Fetch.idle),
  );
}

String _percent(UpdateDownload d) => d.progress == null ? '' : ' ${(d.progress! * 100).floor()}%';

class UpdateButton extends StatelessWidget {
  const UpdateButton({super.key, required this.update, this.hint});
  final Map<String, dynamic> update;

  /// Shown while it downloads.
  final String? hint;
  @override
  Widget build(BuildContext context) => _Follow(
    update: update,
    builder: (context, d, state) {
      final busy = state == Fetch.running || state == Fetch.waiting, message = state == Fetch.idle ? null : busy ? hint : d.message;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (message != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(message, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, height: 1.4))),
        if (busy) ...[LinearProgressIndicator(value: d.progress), const SizedBox(height: 12)],
        FilledButton(
          onPressed: busy ? null : () => d.begin(update),
          child: Text(switch (state) {
            Fetch.running => d.progress == null ? 'Downloading…' : 'Downloading${_percent(d)}',
            Fetch.waiting => 'Waiting for internet…${_percent(d)}',
            Fetch.ready => 'Install',
            _ => 'Update',
          }),
        ),
      ]);
    },
  );
}

/// Mandatory update: the only thing the app shows until it is installed.
class UpdateScreen extends StatelessWidget {
  const UpdateScreen({super.key, required this.update});
  final Map<String, dynamic> update;
  @override
  Widget build(BuildContext context) => StageScreen(
    bottom: UpdateButton(update: update),
    children: [
      Text('Update required', style: title(30, gold), textAlign: TextAlign.center),
      const SizedBox(height: 12),
      Text('Install version ${update['version_name']} to keep using The Joker.', textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, height: 1.5)),
      if ('${update['notes']}'.isNotEmpty) ...[
        const SizedBox(height: 24),
        Align(alignment: Alignment.centerLeft, child: Text("What's new", style: title(20, gold))),
        const SizedBox(height: 6),
        Align(alignment: Alignment.centerLeft, child: Text(update['notes'], style: const TextStyle(fontSize: 16, height: 1.5))),
      ],
    ],
  );
}

class UpdateBanner extends StatelessWidget {
  const UpdateBanner({super.key, required this.update, this.top = false});
  final Map<String, dynamic> update;

  /// At the very top of the screen, where it also has to clear the status bar.
  final bool top;
  @override
  Widget build(BuildContext context) => _Follow(update: update, builder: _bar);

  Widget _bar(BuildContext context, UpdateDownload d, Fetch state) => Material(
    color: gold,
    child: InkWell(
      onTap: () => showModalBottomSheet<void>(
        context: context, isScrollControlled: true, backgroundColor: card,
        builder: (c) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(26, 30, 26, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('Version ${update['version_name']}', style: title(28, gold)),
              const SizedBox(height: 10),
              Text('${update['notes']}'.isEmpty ? 'A new version is ready.' : update['notes'], style: const TextStyle(fontSize: 16, height: 1.5)),
              const SizedBox(height: 24),
              UpdateButton(update: update, hint: 'You can keep using the app while it downloads.'),
            ]),
          ),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 14 + (top ? MediaQuery.paddingOf(context).top : 0), 20, 14),
        child: Row(children: [
          const Icon(Icons.system_update, color: ink),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(
                switch (state) {
                  Fetch.running => 'Downloading ${update['version_name']}',
                  Fetch.waiting => 'Waiting for internet…',
                  _ => 'Version ${update['version_name']} is ready',
                },
                style: const TextStyle(color: ink, fontSize: 16, fontWeight: FontWeight.w700),
              ),
              if (state == Fetch.running || state == Fetch.waiting)
                Padding(
                  padding: const EdgeInsets.only(top: 8, right: 16),
                  child: LinearProgressIndicator(value: d.progress, color: ink, backgroundColor: ink.withValues(alpha: .2), minHeight: 4),
                ),
            ]),
          ),
          Text(
            switch (state) { Fetch.running || Fetch.waiting => _percent(d).trim(), Fetch.ready => 'Install', _ => 'Update' },
            style: TextStyle(color: ink, fontSize: 16, fontWeight: FontWeight.w700, decoration: state == Fetch.running || state == Fetch.waiting ? null : TextDecoration.underline),
          ),
        ]),
      ),
    ),
  );
}
