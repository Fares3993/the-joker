import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'backend.dart';
import 'theme.dart';

Future<String> fileHash(File f) async => (await sha256.bind(f.openRead()).first).toString();

/// Downloads to the cache; with [sha], reuses a finished download and refuses any other file.
Future<File> downloadApk(String url, {String? sha, required void Function(double) onProgress}) async {
  final dir = Directory('${(await getTemporaryDirectory()).path}/updates');
  final file = File('${dir.path}/${sha ?? 'check'}.apk');
  if (sha != null && await file.exists() && await fileHash(file) == sha) return file;
  if (await dir.exists()) await dir.delete(recursive: true);
  await dir.create(recursive: true);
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
  if (sha != null && await fileHash(file) != sha) {
    await file.delete();
    throw const HttpException('checksum');
  }
  return file;
}

/// Downloads the APK, checks it is exactly the published file, then opens the installer.
class UpdateButton extends StatefulWidget {
  const UpdateButton({super.key, required this.update});
  final Map<String, dynamic> update;
  @override
  State<UpdateButton> createState() => _UpdateButtonState();
}

class _UpdateButtonState extends State<UpdateButton> {
  double? _progress;
  bool _busy = false;
  String? _message;

  Future<void> _run() async {
    setState(() { _busy = true; _message = null; _progress = null; });
    try {
      final file = await downloadApk(widget.update['url'], sha: widget.update['sha256'], onProgress: (p) {
        if (mounted) setState(() => _progress = p);
      });
      if (!await Device.install(file.path) && mounted) {
        setState(() => _message = 'Turn on "Allow from this source", come back, then tap Update again.');
      }
    } catch (_) {
      if (mounted) setState(() => _message = 'The update did not download. Check your internet and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    if (_message != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_message!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, height: 1.4))),
    if (_busy) ...[LinearProgressIndicator(value: _progress), const SizedBox(height: 12)],
    FilledButton(
      onPressed: _busy ? null : _run,
      child: Text(!_busy ? 'Update' : _progress == null ? 'Downloading…' : 'Downloading ${(_progress! * 100).round()}%'),
    ),
  ]);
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
  Widget build(BuildContext context) => Material(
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
              UpdateButton(update: update),
            ]),
          ),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 14 + (top ? MediaQuery.paddingOf(context).top : 0), 20, 14),
        child: Row(children: [
          const Icon(Icons.system_update, color: ink),
          const SizedBox(width: 12),
          Expanded(child: Text('Version ${update['version_name']} is ready', style: const TextStyle(color: ink, fontSize: 16, fontWeight: FontWeight.w700))),
          const Text('Update', style: TextStyle(color: ink, fontSize: 16, fontWeight: FontWeight.w700, decoration: TextDecoration.underline)),
        ]),
      ),
    ),
  );
}
