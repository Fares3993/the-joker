// Downloads what the video words need, for real. Run before a release that changes lib/listen.dart:
//   flutter test --no-pub tool/download_check.dart
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:the_joker/listen.dart';

void main() {
  test('every address has the right file', () async {
    HttpOverrides.global = null;
    await Future.wait([
      for (final (urls, sum) in speechFiles.values)
        for (final url in urls)
          HttpClient().getUrl(Uri.parse(url)).then((r) => r.close()).then((r) async => expect('${await sha256.bind(r).first}', sum, reason: url)),
    ]);
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('downloads', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    HttpOverrides.global = null;
    final dir = Directory.systemTemp.createTempSync();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => dir.path);
    expect(await canListen(), false);
    var last = 0.0;
    await prepareToListen((p) => last = p);
    expect((await canListen(), last), (true, 1.0));
    dir.deleteSync(recursive: true);
  }, timeout: const Timeout(Duration(minutes: 3)));
}
