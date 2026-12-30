// The real published update, cut in the middle and the app closed: flutter test tool/update_check.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:the_joker/update.dart';

void main() => test('the published update goes on after a cut', () async {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null; // the real internet
  final latest = jsonDecode((await http.get(Uri.parse('https://raw.githubusercontent.com/Fares3993/the-joker/apk/latest.json'))).body) as Map;
  final dir = await Directory.systemTemp.createTemp('update');
  addTearDown(() => dir.delete(recursive: true));
  final part = File('${dir.path}/${latest['sha256']}.part'), installed = <String>[];
  // What a closed app leaves behind: the first 30 MB.
  final start = await http.get(Uri.parse(latest['url']), headers: {'Range': 'bytes=0-29999999'});
  await part.writeAsBytes(start.bodyBytes);
  final d = UpdateDownload(folder: () async => dir, install: (p) async { installed.add(p); return true; });
  double? first;
  d.addListener(() => first ??= d.progress);
  await d.begin(latest);
  expect(first, greaterThan(.6), reason: 'went on, not from the start');
  expect(d.state, Fetch.ready);
  expect(await fileHash(File(installed.single)), latest['sha256']);
}, timeout: const Timeout(Duration(minutes: 2)));
