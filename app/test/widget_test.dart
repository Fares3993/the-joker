import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:the_joker/whole.dart';
import 'package:the_joker/digits.dart';
import 'package:the_joker/joker.dart';
import 'package:the_joker/picture.dart';
import 'package:the_joker/admin.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:the_joker/backend.dart';
import 'package:the_joker/builds.dart';
import 'package:the_joker/celebrate.dart';
import 'package:the_joker/certificate.dart';
import 'package:the_joker/course.dart';
import 'package:the_joker/level.dart';
import 'package:the_joker/main.dart';
import 'package:the_joker/offline.dart';
import 'package:the_joker/opening.dart';
import 'package:the_joker/cartoon.dart';
import 'package:the_joker/conversation.dart';
import 'package:the_joker/paper.dart';
import 'package:the_joker/places.dart';
import 'package:the_joker/dedication.dart';
import 'package:the_joker/puzzle.dart';
import 'package:the_joker/scene.dart';
import 'package:the_joker/script.dart';
import 'package:the_joker/sheet.dart';
import 'package:the_joker/sounds.dart';
import 'package:the_joker/student.dart';
import 'package:the_joker/rush.dart';
import 'package:the_joker/theme.dart';
import 'package:the_joker/update.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'fake_backend.dart';

const device = Device('test-device', 'Test phone', 1, '1.0.0');
const shots = bool.fromEnvironment('SHOTS');

Future<void> start(WidgetTester t, Backend b, {Size size = const Size(390, 844)}) async {
  t.view.physicalSize = size * 2;
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  await t.pumpWidget(JokerApp(backend: b, device: device));
  await t.runAsync(() => precacheImage(const AssetImage('assets/images/logo.jpg'), t.element(find.byType(Gate))));
  await settle(t);
}

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

Future<void> shot(WidgetTester t, String name) async {
  if (shots) await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/$name.png'));
}

Future<void> end(WidgetTester t) async {
  final app = t.widget<JokerApp>(find.byType(JokerApp)).backend;
  if (app is OfflineBackend) app.close();
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(minutes: 1));
}

/// A server that takes its time, as a real one does, or refuses.
class _Slow extends FakeBackend {
  Completer<void>? wait;
  @override
  Future<dynamic> call(String fn, [Map<String, dynamic> p = const {}]) async {
    if (fn == 'admin_save_sheet') await (wait = Completer<void>()).future;
    return super.call(fn, p);
  }
}

/// A server that can be unplugged.
class _Net extends FakeBackend {
  _Net({super.autoApprove});
  bool up = true;
  String? refuse;
  final calls = <String>[];
  @override
  Future<dynamic> call(String fn, [Map<String, dynamic> p = const {}]) async {
    if (fn == 'admin_requests_stop') return null;
    if (!up) throw const SocketException('unplugged');
    calls.add(fn);
    if (fn == refuse) throw Exception('not_admin');
    return super.call(fn, p);
  }
}

/// Like the real server: tells the app about changes, so full refreshes are rare.
class _Live extends FakeBackend {
  @override
  bool get live => true;
}

final screenshots = <Object?>[];

(int, int) _cardAt(int i) => (i.isEven ? 40 : 470, 60 + i ~/ 2 * 300);

/// A page like the teacher's: framed cards on old paper, each with its number in a dark round badge.
img.Image _cards(List<int> numbers) {
  final p = img.Image(width: 900, height: 1200)..clear(img.ColorRgb8(230, 200, 150));
  final gold = img.ColorRgb8(120, 80, 20), navy = img.ColorRgb8(20, 28, 56);
  for (final (i, n) in numbers.indexed) {
    final (x, y) = _cardAt(i);
    img.drawRect(p, x1: x, y1: y, x2: x + 400, y2: y + 210, color: gold, thickness: 4);
    // A small gap in the frame.
    img.fillRect(p, x1: x + 60, y1: y + 200, x2: x + 62, y2: y + 220, color: img.ColorRgb8(230, 200, 150));
    img.fillCircle(p, x: x + 200, y: y, radius: 34, color: gold);
    img.fillCircle(p, x: x + 200, y: y, radius: 30, color: navy);
    // Drawn as wide as the digits are in print.
    final shapes = [for (final d in '$n'.split('')) digitShapes[int.parse(d)][3]], wide = [for (final (_, a) in shapes) (a * 36).round()];
    var left = x + 200 - (wide.fold(0, (a, b) => a + b) + 3 * (wide.length - 1)) ~/ 2;
    for (final (k, (points, _)) in shapes.indexed) {
      for (var py = 0; py < 36; py++) {
        for (var px = 0; px < wide[k]; px++) {
          final v = int.parse(points[py ~/ 2 * 12 + px * 12 ~/ wide[k]], radix: 16) / 15;
          if (v > .3) p.setPixelRgb(left + px, y - 18 + py, 235, 205, 140);
        }
      }
      left += wide[k] + 3;
    }
  }
  return p;
}

const _ranking = [
  {'user_id': 'a', 'name': 'Sara Mostafa Nabil', 'student_no': 1001, 'points': 80},
  {'user_id': 'b', 'name': 'Omar Khaled Hassan', 'student_no': 1002, 'points': 80},
  {'user_id': 'student', 'name': 'Ahmed Samir Ali', 'student_no': 1000, 'points': 45},
  {'user_id': 'c', 'name': 'Mona Adel Ibrahim', 'student_no': 1003, 'points': 45},
  {'user_id': 'd', 'name': 'Youssef Tarek Amin', 'student_no': 1004, 'points': 45},
  {'user_id': 'e', 'name': 'Laila Hany Fouad', 'student_no': 1005, 'points': 30.5},
  {'user_id': 'f', 'name': 'Karim Adel Salah', 'student_no': 1006, 'points': 12},
];

List<Word> _words(String text, List<int> at, int end) {
  final w = text.split(' ');
  return [for (var i = 0; i < w.length; i++) Word(w[i], at[i], i + 1 < w.length ? at[i + 1] : end)];
}

final _said = [
  Line(0, _words('Hello, Jane.', [100, 500], 900)),
  Line(1, _words('Hello, Chris. How are you?', [1000, 1300, 1700, 1900, 2050], 2400)),
  Line(0, _words("I'm fine. And you? Very well.", [2500, 2800, 3300, 3500, 4000, 4300], 4800)),
];

/// Five seconds of video that only knows where it is.
class FakeVideo extends VideoPlayerPlatform {
  int at = 0;
  double volume = 1;
  bool playing = false;
  final quiet = <int>[];
  Timer? _timer;
  final _events = StreamController<VideoEvent>();
  @override
  Future<void> init() async {}
  @override
  Future<void> setMixWithOthers(bool mix) async {}
  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async => '${options.dataSource.uri}'.endsWith('m4a') ? 2 : _id = _next++;
  static int _next = 10;
  int _id = 0;

  /// The second player: the music of a song.
  double music = 1;
  bool musicPlays = false;
  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => playerId == 2 ? Stream.value(VideoEvent(eventType: VideoEventType.initialized, duration: const Duration(seconds: 5), size: Size.zero)) : (_events..add(VideoEvent(eventType: VideoEventType.initialized, duration: const Duration(seconds: 5), size: const Size(640, 480)))).stream;
  @override
  Future<void> play(int playerId) async {
    if (playerId == 2) {
      musicPlays = true;
      return;
    }
    if (playing) return;
    playing = true;
    _timer = Timer.periodic(const Duration(milliseconds: 10), (_) {
      at += 10;
      if (volume == 0) quiet.add(at);
      if (at >= 5000) {
        pause(1);
        _events.add(VideoEvent(eventType: VideoEventType.completed));
      }
    });
  }

  @override
  Future<void> pause(int playerId) async {
    if (playerId == 2) {
      musicPlays = false;
      return;
    }
    playing = false;
    _timer?.cancel();
  }

  @override
  Future<void> seekTo(int playerId, Duration position) async {
    if (playerId != 2) at = position.inMilliseconds;
  }

  @override
  Future<void> setVolume(int playerId, double v) async => playerId == 2 ? music = v : volume = v;
  @override
  Future<Duration> getPosition(int playerId) async => Duration(milliseconds: at);
  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}
  @override
  Future<void> dispose(int playerId) async {
    if (playerId == 2 || playerId == _id) await pause(playerId);
  }
  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const ColoredBox(color: Color(0xFF274060));
}

void main() {
  setUp(() {
    screenshots.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('joker/device'), (c) async {
      if (c.method == 'screenshots') screenshots.add(c.arguments);
      return null;
    });
  });

  setUpAll(() async {
    showOpening = false;
    Future<ByteData> file(String p) async => ByteData.sublistView(await File(p).readAsBytes());
    await (FontLoader('Caveat')..addFont(file('assets/fonts/Caveat.ttf'))).load();
    await (FontLoader('Cinzel')..addFont(file('assets/fonts/Cinzel.ttf'))).load();
    await (FontLoader('Plex')..addFont(file('assets/fonts/PlexVar.ttf'))).load();
    await (FontLoader('Amiri')..addFont(file('assets/fonts/Amiri.ttf'))..addFont(file('assets/fonts/AmiriBold.ttf'))).load();
    await (FontLoader('TigerSC')..addFont(file('assets/fonts/TigerSC.ttf'))).load();
    await (FontLoader('PlexArabic')..addFont(file('assets/fonts/PlexArabic.ttf'))).load();
    await (FontLoader('Vibes')..addFont(file('assets/fonts/GreatVibes.ttf'))).load();
    final root = Platform.environment['FLUTTER_ROOT'];
    if (root != null) await (FontLoader('MaterialIcons')..addFont(file('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'))).load();
  });

  testWidgets('student: login, name, code, home', (t) async {
    final b = FakeBackend(autoApprove: false);
    await start(t, b);
    await shot(t, '1-login');
    await t.tap(find.text('Continue with Google'));
    await settle(t);
    Future<void> names(List<String> n) async {
      for (var i = 0; i < 3; i++) {
        await t.enterText(find.byType(TextField).at(i), n[i]);
      }
    }

    await names(['Ahmed', 'Samir', ' ']);
    await t.ensureVisible(find.text('Continue'));
    await t.tap(find.text('Continue'));
    await settle(t);
    expect(find.textContaining('all three names'), findsOneWidget);
    await shot(t, '2-name');
    await names(['Ahmed', ' Samir ', 'Ali']);
    await t.ensureVisible(find.text('Continue'));
    await t.tap(find.text('Continue'));
    await settle(t);
    await t.enterText(find.byType(TextField), '111111');
    await settle(t);
    expect(find.textContaining('not approved'), findsOneWidget);
    b.approve();
    await t.pump(const Duration(seconds: 6));
    await settle(t);
    final wrong = b.code == '123456' ? '654321' : '123456';
    await t.enterText(find.byType(TextField), wrong);
    await settle(t);
    expect(find.textContaining('Wrong code'), findsOneWidget);
    await t.enterText(find.byType(TextField), b.code.substring(0, 4));
    await settle(t);
    await shot(t, '3-code');
    await t.enterText(find.byType(TextField), b.code);
    await settle(t);
    expect(find.text('Roots'), findsOneWidget);
    expect(b.name, 'Ahmed Samir Ali');
    expect(find.text('ID 1000'), findsOneWidget);
    expect(screenshots, isEmpty, reason: 'students never get them');
    await t.runAsync(() async {
      for (final l in levelsOf(null)) {
        await precacheImage(AssetImage(l.image), t.element(find.byType(HomeScreen)));
      }
    });
    await settle(t);
    await shot(t, '4-home');
    await t.tap(find.text('Steps'));
    await settle(t);
    expect(find.byType(LevelScreen), findsNothing);
    expect(find.text('Steps is still locked.'), findsOneWidget);
    b.levels = [1, 2];
    await t.pump(const Duration(seconds: 50));
    await settle(t);
    await t.tap(find.text('Steps'));
    await settle(t);
    expect(find.byType(LevelScreen), findsOneWidget, reason: 'an admin opened it');
    b.levels = [1];
    await t.pump(const Duration(seconds: 50));
    await settle(t);
    expect(find.byType(LevelScreen), findsNothing, reason: 'closing a level closes its open page');
    await t.tap(find.text('Roots'));
    await settle(t);
    expect(find.text('No lectures yet. Your teacher adds them.'), findsOneWidget);
    await shot(t, '12-level');
    await t.tap(find.byType(BackButton));
    await settle(t);
    b.course = withLectures(defaultCourse(), 1, 2);
    b.screenshots = true;
    await t.pump(const Duration(seconds: 50));
    await settle(t);
    expect(screenshots, [true], reason: 'an admin allowed it');
    b.screenshots = false;
    await t.pump(const Duration(seconds: 50));
    await settle(t);
    expect(screenshots, [true, false]);
    await t.tap(find.text('Roots'));
    await settle(t);
    await t.tap(find.text('Lecture 2'));
    await settle(t);
    await shot(t, '26-lesson');
    expect([for (final n in ['Speaking', 'Listening', 'Reading', 'Writing', 'Grammar']) ...find.text(n).evaluate()], isEmpty);
    await t.tap(find.text('Conversation'));
    await settle(t);
    b.state = 'blocked';
    await t.pump(const Duration(seconds: 50));
    await settle(t);
    expect(find.text('Account blocked'), findsOneWidget, reason: 'a block closes open pages');
    await end(t);
  });

  testWidgets('admin: approve, delete, block, settings', (t) async {
    final b = FakeBackend()..googleAccount = 'admin';
    await start(t, b);
    await t.tap(find.text('Continue with Google'));
    await settle(t);
    expect(find.text('Requests'), findsWidgets, reason: 'an admin goes straight in, with no name or code');
    expect(screenshots, [true]);
    await t.tap(find.text('Approve').first);
    await settle(t);
    expect(find.text('${b.code.substring(0, 3)} ${b.code.substring(3)}'), findsOneWidget);
    await shot(t, '5-admin-requests');
    await t.tap(find.text('Students'));
    await settle(t);
    expect(find.text('ahmed.demo@gmail.com'), findsNothing, reason: 'only name and ID until tapped');
    expect(find.text('ID 1000'), findsOneWidget);
    await t.tap(find.text('Ahmed Samir Ali'));
    await settle(t);
    expect(find.text('ahmed.demo@gmail.com'), findsOneWidget);
    await t.tap(find.text('Levels: 1 of 12 open'));
    await settle(t);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await t.tap(find.text('3. Spark'));
    await settle(t);
    await shot(t, '13-admin-levels');
    await t.tap(find.text('Save'));
    await settle(t);
    expect(b.users.first['levels'], [1, 3]);
    expect(find.text('Levels: 2 of 12 open'), findsOneWidget);
    await t.tap(find.byType(Switch));
    await settle(t);
    expect(b.users.first['screenshots'], true);
    await shot(t, '6-admin-students');
    await t.ensureVisible(find.text('Delete account'));
    await settle(t);
    await t.tap(find.text('Delete account'));
    await settle(t);
    await t.tap(find.text('Delete'));
    await settle(t);
    expect(find.text('Ahmed Samir Ali'), findsNothing);
    await t.tap(find.text('Sara Mostafa Nabil'));
    await settle(t);
    await t.ensureVisible(find.text('Block'));
    await settle(t);
    await t.tap(find.text('Block'));
    await settle(t);
    await t.tap(find.text('Block').last);
    await settle(t);
    expect(find.text('Unblock'), findsOneWidget);
    await t.tap(find.text('Updates'));
    await settle(t);
    expect(find.textContaining('Everyone sees a bar'), findsOneWidget);
    await shot(t, '9-admin-updates');
    b.releases.add({'version_code': 2, 'version_name': '1.0.1', 'notes': '', 'mandatory': false});
    await t.fling(find.text('Version 1.0.1'), const Offset(0, 400), 1000);
    await settle(t);
    await settle(t);
    await t.tap(find.byType(Switch));
    await settle(t);
    expect(b.releases.single['mandatory'], false, reason: 'asks first');
    await t.tap(find.text('Require'));
    await settle(t);
    expect(b.releases.single['mandatory'], true);
    await t.tap(find.byType(Switch));
    await settle(t);
    expect(b.releases.single['mandatory'], false);
    await t.tap(find.text('Settings'));
    await settle(t);
    await t.enterText(find.byType(TextField).first, 'friend@gmail.com');
    await t.tap(find.text('Add admin'));
    await settle(t);
    expect(b.admins, ['friend@gmail.com']);
    await shot(t, '7-admin-settings');
    await b.signOut();
    await settle(t);
    expect(screenshots, [true, false], reason: 'blocked again after the admin signs out');
    await end(t);
  });

  testWidgets('mandatory update hides everything, optional only offers', (t) async {
    final b = FakeBackend()..update = {'version_code': 2, 'version_name': '1.1.0', 'notes': 'New listening lessons.', 'mandatory': true};
    await start(t, b);
    expect(find.text('Update required'), findsOneWidget);
    expect(find.text('Continue with Google'), findsNothing);
    await shot(t, '8-update');
    b.update!['mandatory'] = false;
    b..state = 'active'..name = 'Ahmed Samir Ali'..role = 'student';
    await t.pump(const Duration(seconds: 50));
    await settle(t);
    expect(find.text('Version 1.1.0 is ready'), findsOneWidget);
    expect(t.getTopLeft(find.text('Version 1.1.0 is ready')).dy, lessThan(60), reason: 'bar is at the top');
    await shot(t, '10-optional-update');
    await end(t);
  });

  test('an update goes on from where it stopped', () async {
    final apk = List.generate(1000, (i) => i * 7 % 251), sha = '${sha256.convert(apk)}';
    final dir = await Directory.systemTemp.createTemp('update');
    addTearDown(() => dir.delete(recursive: true));
    final update = {'url': 'https://example.com/a.apk', 'sha256': sha};
    final asked = <String?>[], installed = <String>[];
    var plan = <Future<http.StreamedResponse> Function(int from)>[];
    http.StreamedResponse ok(int from) => http.StreamedResponse(Stream.value(apk.sublist(from)), from == 0 ? 200 : 206, contentLength: apk.length - from);
    // Sends 300 bytes, then the line is cut.
    Future<http.StreamedResponse> cut(int from) async {
      Stream<List<int>> some() async* {
        yield apk.sublist(from, from + 300);
        throw http.ClientException('cut');
      }

      return http.StreamedResponse(some(), from == 0 ? 200 : 206, contentLength: apk.length - from);
    }

    UpdateDownload phone() => UpdateDownload(
      folder: () async => dir,
      pause: const Duration(milliseconds: 1),
      install: (p) async { installed.add(p); return true; },
      client: () => MockClient.streaming((r, _) {
        final range = r.headers['Range'];
        asked.add(range);
        return plan.removeAt(0)(range == null ? 0 : int.parse(range.substring(6, range.length - 1)));
      }),
    );

    // Two cuts, no internet, and a Wi-Fi sign-in page: nothing is asked for twice.
    plan = [cut, cut, (_) => throw const SocketException('off'), (_) async => http.StreamedResponse(Stream.value([1]), 200, headers: {'content-type': 'text/html'}), (f) async => ok(f)];
    final states = <Fetch>{};
    var d = phone();
    d.addListener(() => states.add(d.state));
    await d.begin(update);
    expect(asked, [null, 'bytes=300-', 'bytes=600-', 'bytes=600-', 'bytes=600-']);
    expect(states, containsAll([Fetch.running, Fetch.waiting, Fetch.ready]));
    expect(await File(installed.single).readAsBytes(), apk);

    // Downloaded already: opened again without the internet, also after the app was closed.
    await d.begin(update);
    d = phone();
    await d.resume(update);
    expect((d.state, installed.length, asked.length), (Fetch.ready, 2, 5), reason: 'nobody asked for the installer yet');

    // The app was closed in the middle: it goes on by itself.
    await File('${dir.path}/$sha.apk').delete();
    d = phone();
    await d.resume(update);
    expect(d.state, Fetch.idle, reason: 'never started, so not downloaded unasked');
    await File('${dir.path}/$sha.part').writeAsBytes(apk.sublist(0, 450));
    asked.clear();
    plan = [(f) async => ok(f)];
    await d.resume(update);
    expect((asked.single, d.state, installed.length), ('bytes=450-', Fetch.ready, 2));

    // A damaged part is thrown away once; a file that is not the published one is never installed.
    await File('${dir.path}/$sha.apk').delete();
    await File('${dir.path}/$sha.part').writeAsBytes(List.filled(450, 9));
    asked.clear();
    plan = [(f) async => ok(f), (f) async => ok(f)];
    d = phone();
    await d.begin(update);
    expect((asked.length, asked.last, d.state, installed.length), (2, null, Fetch.ready, 3));
    final other = {...update, 'sha256': 'b' * 64};
    plan = [(f) async => ok(f), (f) async => ok(f)];
    await d.begin(other);
    expect((d.state, installed.length), (Fetch.failed, 3));
    plan = [(_) async => http.StreamedResponse(const Stream.empty(), 404)];
    await d.begin(other);
    expect((d.state, plan.length), (Fetch.failed, 0));
  });

  testWidgets('tapping outside does not stop an update', (t) async {
    final bytes = StreamController<List<int>>(), apk = List.filled(1000, 5), installed = <String>[];
    final dir = Directory.systemTemp.createTempSync('update');
    final before = UpdateDownload.instance;
    UpdateDownload.instance = UpdateDownload(
      folder: () async => dir,
      install: (p) async { installed.add(p); return true; },
      client: () => MockClient.streaming((_, _) async => http.StreamedResponse(bytes.stream, 200, contentLength: 1000)),
    );
    addTearDown(() { UpdateDownload.instance = before; dir.deleteSync(recursive: true); });
    // Files are real, so they need real time.
    Future<void> work() async {
      for (var i = 0; i < 12; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 8)));
        await t.pump(const Duration(milliseconds: 60));
      }
    }

    final b = FakeBackend()..state = 'active'..name = 'Ahmed Samir Ali'..role = 'student';
    b.update = {'version_code': 2, 'version_name': '1.1.0', 'notes': 'New listening lessons.', 'mandatory': false, 'url': 'https://example.com/a.apk', 'sha256': '${sha256.convert(apk)}'};
    await start(t, b);
    await t.tap(find.text('Version 1.1.0 is ready'));
    await settle(t);
    await t.tap(find.text('Update').last);
    await work();
    bytes.add(apk.sublist(0, 430));
    await work();
    expect(find.text('Downloading 43%'), findsOneWidget);
    await shot(t, '36-update-sheet');
    await t.tapAt(const Offset(200, 250));
    await settle(t);
    expect(find.text('Downloading 43%'), findsNothing);
    bytes.add(apk.sublist(430, 700));
    await work();
    expect(find.text('Downloading 1.1.0'), findsOneWidget);
    expect(find.text('70%'), findsOneWidget, reason: 'it went on behind the sheet');
    await shot(t, '37-update-bar');
    await t.tap(find.text('Downloading 1.1.0'));
    await settle(t);
    expect(find.text('Downloading 70%'), findsOneWidget, reason: 'opened again, not started again');
    await t.tapAt(const Offset(200, 250));
    await settle(t);
    bytes.add(apk.sublist(700));
    unawaited(bytes.close());
    await work();
    expect(installed, hasLength(1), reason: 'the installer opens by itself');
    expect(find.text('Install'), findsOneWidget);
    await end(t);
  });

  testWidgets('small phone with large text has no overflow', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final b = FakeBackend(autoApprove: false);
    await start(t, b, size: const Size(320, 568));
    b.enterAs('student');
    await settle(t);
    for (final s in ['otp', 'active', 'blocked']) {
      b..state = s..name = 'Ahmed Samir Ali';
      await t.pump(const Duration(seconds: 50));
      await settle(t);
    }
    b.enterAs('admin');
    await settle(t);
    await t.tap(find.text('Approve').first);
    await settle(t);
    for (final tab in ['Students', 'Levels', 'Updates', 'Settings']) {
      await t.tap(find.text(tab).last);
      await settle(t);
    }
    await end(t);
  });

  testWidgets('no internet: opens, keeps changes, sends them in order later', (t) async {
    final b = _Net()..role = 'admin';
    String? disk;
    OfflineBackend app() => OfflineBackend(b, probe: () async => b.up, read: () async => disk, write: (s) async => disk = s);
    await start(t, app());
    for (final tab in ['Students', 'Settings', 'Requests']) {
      await t.tap(find.text(tab).last);
      await settle(t);
    }
    expect(find.textContaining('No internet'), findsNothing);

    // Closed, then opened again with no internet at all.
    await end(t);
    b.up = false;
    b.calls.clear();
    await start(t, app());
    expect(find.text('Omar Khaled Hassan'), findsOneWidget);
    expect(find.text('No internet.'), findsOneWidget);
    await t.tap(find.text('Approve').first);
    await settle(t);
    expect(find.textContaining('code appears here when the internet is back'), findsOneWidget);
    await t.tap(find.text('Students'));
    await settle(t);
    await t.tap(find.text('Ahmed Samir Ali'));
    await settle(t);
    await t.ensureVisible(find.text('Delete account'));
    await settle(t);
    await t.tap(find.text('Delete account'));
    await settle(t);
    await t.tap(find.text('Delete'));
    await settle(t);
    expect(find.text('Ahmed Samir Ali'), findsNothing);
    await shot(t, '11-offline');
    await t.tap(find.text('Sara Mostafa Nabil'));
    await settle(t);
    await t.ensureVisible(find.text('Block'));
    await settle(t);
    await t.tap(find.text('Block'));
    await settle(t);
    await t.tap(find.text('Block').last);
    await settle(t);
    expect(find.text('Unblock'), findsOneWidget);
    expect(find.text('No internet. 3 changes saved, will be sent later.'), findsOneWidget);
    expect(b.calls, isEmpty, reason: 'nothing reached the server');
    expect(b.users.length, 2);

    // Killed and opened again: the changes are still there.
    await end(t);
    await start(t, app());
    expect(find.text('No internet. 3 changes saved, will be sent later.'), findsOneWidget);
    b.up = true;
    await t.pump(const Duration(seconds: 6));
    await settle(t);
    expect(b.calls.where((c) => c.startsWith('admin_d') || c.startsWith('admin_b') && c != 'admin_blocks'), ['admin_decide', 'admin_delete_user', 'admin_block_user', 'admin_delete_user']);
    expect(b.users, isEmpty);
    expect(b.requests.first['status'], 'approved');
    expect(find.textContaining('changes'), findsNothing);
    expect(find.text('${b.code.substring(0, 3)} ${b.code.substring(3)}'), findsOneWidget, reason: 'the code shows up by itself');
    expect(disk, isNot(contains('"admin_decide"')));
    await end(t);
  });

  testWidgets('no internet: student', (t) async {
    final b = _Net(autoApprove: false)..role = 'student';
    String? disk;
    OfflineBackend app() => OfflineBackend(b, probe: () async => b.up, read: () async => disk, write: (s) async => disk = s);
    await start(t, app());
    expect(find.text('Your name'), findsOneWidget);
    b.up = false;
    await t.pump(const Duration(seconds: 50));
    await settle(t);
    for (final (i, n) in ['Ahmed', 'Samir', 'Ali'].indexed) {
      await t.enterText(find.byType(TextField).at(i), n);
    }
    await t.ensureVisible(find.text('Continue'));
    await t.tap(find.text('Continue'));
    await settle(t);
    expect(find.textContaining('Your name is saved'), findsOneWidget);
    expect(b.name, '');
    b.up = true;
    await t.pump(const Duration(seconds: 6));
    await settle(t);
    expect(b.name, 'Ahmed Samir Ali');
    expect(find.textContaining('We sent your request'), findsOneWidget);
    b.state = 'active';
    await t.pump(const Duration(seconds: 6));
    await settle(t);
    await end(t);
    b.up = false;
    await start(t, app());
    expect(find.text('Roots'), findsOneWidget, reason: 'the course opens without internet');
    // A required update still holds without internet, once this phone has heard of it.
    b..up = true..update = {'version_code': 2, 'version_name': '1.1.0', 'notes': '', 'mandatory': true};
    await t.pump(const Duration(seconds: 6));
    await settle(t);
    expect(find.text('Update required'), findsOneWidget);
    await end(t);
    b.up = false;
    await start(t, app());
    expect(find.text('Update required'), findsOneWidget);
    await end(t);
  });

  testWidgets('no internet: a change the server refuses is reported, not retried', (t) async {
    final b = _Net()..role = 'admin'..refuse = 'admin_set_period';
    final app = OfflineBackend(b, probe: () async => b.up, read: () async => 'broken', write: (_) async {});
    b.up = false;
    await start(t, app);
    expect(find.textContaining('No internet connection'), findsOneWidget, reason: 'nothing saved yet to show');
    b.up = true;
    await t.pump(const Duration(seconds: 6));
    await settle(t);
    expect(find.text('Requests'), findsWidgets);
    await t.tap(find.text('Settings'));
    await settle(t);
    b.up = false;
    await t.pump(const Duration(seconds: 50));
    await settle(t);
    await t.tap(find.text('1 min'));
    await settle(t);
    b.up = true;
    await t.pump(const Duration(seconds: 6));
    await settle(t);
    expect(find.textContaining('was not accepted'), findsOneWidget);
    await t.tap(find.text('OK'));
    await settle(t);
    expect(find.textContaining('was not accepted'), findsNothing);
    expect(b.calls.where((c) => c == 'admin_set_period').length, 1);
    await end(t);
  });

  testWidgets('admin adds, renames and deletes levels', (t) async {
    final b = FakeBackend()..role = 'admin';
    b.ranks[1] = _ranking;
    b.users.first['activated_at'] = '2026-01-01T00:00:00Z'; // in, without points; the other still waits for a code
    await start(t, b);
    await t.tap(find.text('Levels').last);
    await settle(t);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
    await settle(t);
    await shot(t, '14-admin-course');
    // Inside a level: lectures are added and removed here.
    await t.tap(find.text('Roots'));
    await settle(t);
    expect(find.textContaining('No lectures yet'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await t.tap(find.text('Add lecture'));
      await settle(t);
    }
    expect(lectureCount(b.course!, 1), 3);
    await shot(t, '25-admin-level');
    expect(find.byTooltip('Remove lecture 2'), findsNothing, reason: 'only the last one');
    await t.tap(find.byTooltip('Remove lecture 3'));
    await settle(t);
    expect(lectureCount(b.course!, 1), 3, reason: 'asks first');
    await t.tap(find.text('Remove'));
    await settle(t);
    expect(lectureCount(b.course!, 1), 2);
    await t.tap(find.text('Ranking'));
    await settle(t);
    expect(find.text('1st place'), findsOneWidget);
    expect(find.text('4th place'), findsOneWidget);
    expect(find.byType(Crown), findsNWidgets(3));
    await t.drag(find.byType(ListView).last, const Offset(0, -900));
    await settle(t);
    expect(find.text('No points yet'), findsOneWidget);
    await shot(t, '26-ranking');
    await t.tap(find.byType(BackButton));
    await settle(t);
    await t.tap(find.text('Lecture 1'));
    await settle(t);
    await shot(t, '27-lecture');
    await t.tap(find.text('Conversation'));
    await settle(t);
    expect(find.text('No videos yet. Add one from this phone, and the app writes its words.'), findsOneWidget);
    final video = FakeVideo();
    VideoPlayerPlatform.instance = video;
    final file = File('${Directory.systemTemp.createTempSync().path}/v.mp4')..writeAsBytesSync(List.filled(1000 * 1024, 7));
    addVideo = (_, _) async => (path: file.path, size: 1000 * 1024, picture: null, lines: _said, music: null);
    await t.tap(find.text('Add video'));
    await settle(t);
    expect(find.text('Edit conversation'), findsOneWidget);
    await shot(t, '28-check-words');
    await t.tap(find.text('Cartoon'));
    await settle(t);
    final people = Scrollable.of(t.element(find.text('Person 2 looks like'))).position;
    expect(people.maxScrollExtent, 0, reason: 'all of the people tab fits');
    await t.tap(find.byWidgetPredicate((w) => w is LookPicture && w.look == 3 && w.flip));
    await settle(t);
    await shot(t, '32-cartoon-edit');
    await t.tap(find.text('Words'));
    await settle(t);
    await shot(t, '42-words-tab');
    Future<void> to(Finder f, double dy) async {
      await t.dragUntilVisible(f, find.byType(ListView).last, Offset(0, dy));
      await settle(t);
    }

    Future<void> type(String field, String text, double dy) async {
      await to(find.widgetWithText(TextField, field), dy);
      await t.enterText(find.widgetWithText(TextField, field), text);
      await settle(t);
    }

    await type('Hello, Jane.', 'Hello, Jean.', -80);
    await t.tap(find.text('People'));
    await settle(t);
    for (final (field, text) in [('Title', 'Jean and Chris'), ('First person', 'Jean'), ('Second person', 'Chris')]) {
      await t.enterText(find.widgetWithText(TextField, field), text);
      await settle(t);
    }
    // With the keyboard there is still room to write.
    t.view.viewInsets = const FakeViewPadding(bottom: 600);
    await settle(t);
    expect(find.byType(SceneStage), findsNothing);
    t.view.resetViewInsets();
    await settle(t);
    await shot(t, '43-people-named');
    await t.tap(find.text('Words'));
    await settle(t);
    // The third line has both people in it: cut it, and the second half is the other one's.
    await type("I'm fine. And you? Very well.", "I'm fine. And you?\nVery well.", -80);
    await to(find.widgetWithText(TextField, 'Very well.'), -60);
    expect(find.widgetWithText(TextField, 'Very well.'), findsOneWidget);
    final names = find.widgetWithIcon(TextButton, Icons.swap_horiz);
    await t.ensureVisible(names.last);
    await t.tap(names.last);
    await settle(t);
    await t.tap(find.text('Save for students'));
    for (var i = 0; i < 20; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20))); // reads a real file
      await t.pump();
    }
    await settle(t);
    final scene = b.lectures['1 1']!['scenes'].values.single as Map;
    expect([scene['title'], scene['names'], scene['parts'], scene['size'], scene['cartoon']], ['Jean and Chris', ['Jean', 'Chris'], 2, 1000 * 1024, [0, 3]]);
    expect([for (final l in scene['lines']) (l['who'], l['text'])], [(0, 'Hello, Jean.'), (1, 'Hello, Chris. How are you?'), (0, "I'm fine. And you?"), (1, 'Very well.')]);
    expect(scene['lines'][3]['start'], [4000, 4300], reason: 'words keep their times');
    expect(b.media.values.map((v) => v.length), [900 * 1024, 100 * 1024]);
    await shot(t, '29-performance');
    await t.tap(find.byTooltip('Remove Jean and Chris'));
    await settle(t);
    await t.tap(find.text('Remove'));
    await settle(t);
    expect(b.lectures['1 1']!['scenes'], isEmpty);
    await t.tap(find.byType(BackButton));
    await settle(t);
    await t.tap(find.byType(BackButton));
    await settle(t);
    await t.tap(find.byType(BackButton));
    await settle(t);
    expect(find.textContaining('2 lectures'), findsOneWidget);
    // Nothing on the pictures: a long press offers to edit or delete.
    expect(find.byIcon(Icons.edit_outlined), findsNothing);
    Future<void> hold(String level, String option) async {
      await Scrollable.ensureVisible(t.element(find.text(level)), alignment: .5);
      await settle(t);
      await t.longPress(find.text(level));
      await settle(t);
      if (option == 'Delete level') await shot(t, '57-level-options');
      await t.tap(find.text(option));
      await settle(t);
    }

    Future<void> last(Finder f) async {
      await t.dragUntilVisible(f, find.byType(CustomScrollView).last, const Offset(0, -400));
      await t.ensureVisible(f);
      await settle(t);
    }

    await hold('Steps', 'Edit level');
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
    await t.enterText(find.byType(TextField).first, 'Ladder');
    expect(find.text('Points to pass this level'), findsOneWidget);
    await t.enterText(find.byType(TextField).at(2), '150');
    await settle(t);
    await shot(t, '15-admin-level-form');
    await t.tap(find.text('Save'));
    await settle(t);
    expect(find.text('Ladder'), findsOneWidget);
    expect(find.textContaining('150 points to pass'), findsOneWidget);
    await hold('Roots', 'Delete level');
    expect(b.course!['items'], hasLength(12), reason: 'asks first');
    await t.tap(find.text('Delete'));
    await settle(t);
    await last(find.text('Add level'));
    expect(t.getTopLeft(find.text('Add level')).dy, greaterThan(t.getTopLeft(find.text('Mastery')).dy), reason: 'after the levels');
    await t.tap(find.text('Add level'));
    await settle(t);
    await t.enterText(find.byType(TextField).first, 'Legend');
    await settle(t);
    await t.tap(find.text('Add level').last);
    await settle(t);
    final all = levelsOf(b.course);
    expect(all, hasLength(12));
    expect((all.first.id, all.first.number, all.first.name), (2, 1, 'Ladder'), reason: 'IDs stay when places move');
    expect((all.last.id, all.last.number, all.last.name), (13, 12, 'Legend'), reason: 'a deleted ID is not used again');
    // The deleted one comes back to its place, with its lectures.
    await t.pump(const Duration(seconds: 6)); // the message over it goes away
    await settle(t);
    await last(find.text('Deleted levels (1)'));
    await shot(t, '58-levels-end');
    await t.tap(find.text('Deleted levels (1)'));
    await settle(t);
    expect(find.text('30 days left'), findsOneWidget);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await settle(t);
    await shot(t, '59-deleted-levels');
    await t.tap(find.text('Restore'));
    await settle(t);
    expect([for (final l in levelsOf(b.course).take(2)) (l.id, l.name)], [(1, 'Roots'), (2, 'Ladder')]);
    expect((levelsOf(b.course).length, lectureCount(b.course!, 1), b.course!['deleted'].length), (13, 2, 0));
    expect(b.course!['items'][0].keys, isNot(contains('deleted_at')));
    expect(find.textContaining('Deleted levels'), findsNothing);
    await end(t);
  });

  testWidgets('students see the first three places and their own; admins see everyone, all levels together', (t) async {
    final b = FakeBackend()..state = 'active'..name = 'Karim Adel Salah'..role = 'student';
    b.ranks[1] = [for (final r in _ranking) {...r, 'user_id': switch (r['user_id']) { 'student' => 'x', 'f' => 'student', final id => id }}];
    b.ranks[2] = [{'user_id': 'e', 'name': 'Laila Hany Fouad', 'student_no': 1005, 'points': 100}];
    await start(t, b);
    await t.tap(find.text('Honor board'));
    await settle(t);
    expect(find.text('130.5'), findsOneWidget, reason: 'both levels');
    await t.tap(find.text('Levels'));
    await settle(t);
    await t.ensureVisible(find.text('Roots'));
    await settle(t);
    await t.tap(find.text('Roots'));
    await settle(t);
    await t.tap(find.text('4th place'));
    await settle(t);
    expect(find.text('1st place'), findsOneWidget);
    expect(find.text('4th place'), findsOneWidget);
    expect(find.textContaining('You'), findsWidgets);
    await end(t);

    final a = FakeBackend()..role = 'admin';
    a.ranks.addAll(b.ranks);
    a.users.first['activated_at'] = '2026-01-01T00:00:00Z';
    await start(t, a);
    await t.tap(find.text('Students').last);
    await settle(t);
    await t.tap(find.text('Ranking of all students'));
    await settle(t);
    expect(find.text('All levels'), findsOneWidget);
    expect(find.text('130.5'), findsOneWidget);
    await shot(t, '50-ranking-all');
    await end(t);
  });

  testWidgets('a student suggests grades, an admin approves them', (t) async {
    final b = FakeBackend()..state = 'active'..name = 'Ahmed Samir Ali'..role = 'student';
    b.sheets['student_1'] = {'1': <String, dynamic>{'grades': <String, dynamic>{'exam': 40, 'buzz': 5}, 'notes': <String, dynamic>{'exam': 'Good work, check the past tense.'}}};
    b.course = defaultCourse();
    b.course!['items'][0]['goal'] = 100;
    b.ranks[1] = _ranking;
    await start(t, b);
    Future<void> openRecord() async {
      await t.tap(find.text('Roots'));
      await settle(t);
      expect(find.textContaining('to open Steps').hitTestable(), findsOneWidget);
      await shot(t, '21-level-goal');
      await t.tap(find.text('Grades'));
      await settle(t);
    }

    expect(find.text('45 of 100 points'), findsOneWidget);
    expect(find.text('55 more to open Steps'), findsOneWidget);
    expect(find.text('Laila Hany Fouad'), findsNothing, reason: 'the honor board has its own tab');
    await t.tap(find.text('Honor board'));
    await settle(t);
    expect(find.text('Laila Hany Fouad'), findsOneWidget);
    expect(find.text('Karim Adel Salah'), findsNothing, reason: 'fourth');
    await shot(t, '66-honor-board');
    // The phone's back button returns to the levels.
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.text('Your levels'), findsOneWidget);
    await t.runAsync(() async {
      for (final l in levelsOf(null)) {
        await precacheImage(AssetImage(l.image), t.element(find.byType(HomeScreen)));
      }
    });
    await settle(t);
    await shot(t, '20-home-points');
    b.lectures['1 1'] = {'scenes': <String, dynamic>{'5': {'title': 'Jean and Chris', 'names': ['Jean', 'Chris'], 'cartoon': [0, 1], 'parts': 1, 'size': 1, 'lines': [for (final l in _said.take(2)) l.toMap(), {'who': 0, 'text': "I'm fine. And you?", 'start': [2500, 2800, 3300, 3500], 'end': [2800, 3200, 3500, 3900]}, {'who': 1, 'text': 'Very well.', 'start': [4000, 4300], 'end': [4300, 4800]}]}}};
    b.course = withLectures(b.course!, 1, 1);
    await t.tap(find.text('Roots'));
    await settle(t);
    await t.tap(find.text('Lecture 1'));
    await settle(t);
    await t.tap(find.text('Conversation'));
    await settle(t);
    expect(find.text('Add video'), findsNothing, reason: 'only admins add videos');
    final video = FakeVideo();
    VideoPlayerPlatform.instance = video;
    sceneFile = (_, _, _, _, _) async => '/video.mp4';
    await t.tap(find.text('Jean and Chris'));
    await settle(t);
    Color? lit(String word) => (t.widget<Container>(find.ancestor(of: find.text(word), matching: find.byType(Container)).first).decoration as BoxDecoration).color;
    Future<void> until(int ms) async {
      for (var i = 0; i < 400 && video.at < ms; i++) {
        await t.pump(const Duration(milliseconds: 20));
      }
      await t.pump(const Duration(milliseconds: 20));
    }

    await t.tap(find.byTooltip('Play'));
    await until(700);
    expect(lit('Jane.'), voiceColors[0], reason: 'the word being said is lit');
    await until(1500);
    expect(lit('Jane.'), null);
    expect(lit('Chris.'), voiceColors[1]);
    await shot(t, '30-scene');
    await until(4900);
    expect(video.quiet, isEmpty, reason: 'just watching: always sound');

    // Being Chris: his lines are silent, and move as fast as he says them in the video.
    await t.tap(find.text('Be Chris'));
    await t.pump(const Duration(milliseconds: 20));
    await until(1500);
    expect((video.volume, lit('Chris.')), (0, voiceColors[1]));
    await until(2200);
    expect(lit('you?'), voiceColors[1]);
    await until(2470);
    expect((video.playing, video.volume), (true, 1), reason: 'no waiting');
    expect(find.byType(Switch), findsNothing);

    // The other one's lines have sound; his own say whose turn it is.
    await t.tap(find.text('Be Chris'));
    await t.pump(const Duration(milliseconds: 20));
    await until(600);
    expect(video.volume, 1);
    await until(1500);
    expect(video.volume, 0);
    expect(find.text('Chris: your turn'), findsOneWidget);
    await shot(t, '31-be-chris');
    await until(2900);
    expect(video.volume, 1);
    await until(4760);
    for (var i = 0; i < 100; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(find.byTooltip('Play'), findsOneWidget, reason: 'over, and not started again');
    expect(video.playing, false);

    // One word, with its sound.
    await t.ensureVisible(find.text('fine.'));
    await t.tap(find.text('fine.'));
    await t.pump(const Duration(milliseconds: 20));
    expect((video.playing, video.volume), (true, 1.0));
    expect(video.at, inInclusiveRange(2750, 2900));
    // It goes on after the word, to the end of the video.
    for (var i = 0; i < 40; i++) {
      await t.pump(const Duration(milliseconds: 25));
    }
    expect(video.playing, true);
    expect(video.at, greaterThan(3600));
    await until(4990);
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 25));
    }
    expect(video.playing, false);
    // The loudspeaker of a line, with the video stopped, says only that line.
    await t.tap(find.byTooltip('Hear this line').hitTestable().first);
    await t.pump(const Duration(milliseconds: 20));
    expect(video.playing, true);
    for (var i = 0; i < 120 && video.playing; i++) {
      await t.pump(const Duration(milliseconds: 25));
    }
    expect((video.playing, video.at < 4900), (false, true));
    // While it plays, a word of another line jumps there and it goes on as well.
    await t.tap(find.byTooltip('Play'));
    await t.pump(const Duration(milliseconds: 300));
    await t.ensureVisible(find.text('fine.'));
    await t.tap(find.text('fine.'));
    await t.pump(const Duration(milliseconds: 20));
    expect(video.at, inInclusiveRange(2750, 2900));
    await until(3700);
    expect(video.playing, true);
    await t.tap(find.byTooltip('Pause'));
    await t.pump();
    for (var i = 0; i < 4; i++) {
      await t.tap(find.byType(BackButton));
      await settle(t);
    }
    await openRecord();
    expect(find.text('Level total'), findsOneWidget);
    expect(find.text('55 more to open Steps'), findsOneWidget);
    expect(find.text('Add lecture'), findsNothing, reason: 'only admins add lectures');
    await shot(t, '22-lectures-student');
    await t.tap(find.text('Lecture 1'));
    await settle(t);
    expect(find.text('40'), findsOneWidget);
    expect(find.text('Good work, check the past tense.'), findsOneWidget);
    await shot(t, '16-record');
    await t.tap(find.byKey(const ValueKey('exam')));
    await settle(t);
    expect(find.text('Teacher note'), findsNothing, reason: 'notes are the teacher\'s');
    await t.enterText(find.byType(TextField).first, '60');
    await t.tap(find.text('Send for approval'));
    await settle(t);
    expect(find.text('Exam must be a number from 0 to 50.'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, '٤٥٫٥');
    await t.tap(find.text('Send for approval'));
    await settle(t);
    expect(b.changes.single['grades'], {'exam': 45.5}, reason: 'only what changed');
    expect(b.sheets['student_1']!['1']['grades']['exam'], 40, reason: 'not saved yet');
    expect(find.textContaining('waiting for the admin'), findsOneWidget);
    await shot(t, '17-record-waiting');

    b.enterAs('admin');
    await settle(t);
    expect(find.text('Grade changes'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Exam'), 200, scrollable: find.byType(Scrollable).first);
    await t.drag(find.byType(Scrollable).first, const Offset(0, -500));
    await settle(t);
    await shot(t, '18-admin-grade-request');
    await t.tap(find.text('Approve').last);
    await settle(t);
    expect(b.sheets['student_1']!['1']['grades'], {'exam': 45.5, 'buzz': 5});
    expect(b.changes, isEmpty);
    expect(find.text('Grade changes'), findsNothing);

    b.enterAs('student');
    await settle(t);
    await openRecord();
    expect(find.text('45.5'), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await settle(t);
    await t.tap(find.byType(BackButton));
    await settle(t);

    // The goal is reached: Roots closes, Steps opens, once with fireworks.
    b.sheets['student_1']!['1']['grades']['homework'] = 60;
    b.levels = [2];
    await t.pump(const Duration(seconds: 50));
    await settle(t);
    expect(find.text('Congratulations!'), findsOneWidget);
    expect(find.text('You finished Roots with 110.5 points.'), findsOneWidget);
    expect(find.text('Steps is open for you now.'), findsOneWidget);
    await shot(t, '23-congratulations');
    final oldLoad = loadParts;
    loadParts = (_) async => null;
    addTearDown(() => loadParts = oldLoad);
    // The certificate carries the name, the level, the points and the day.
    await t.tap(find.text('My certificate'));
    await settle(t);
    final paper = t.widget<Certificate>(find.byType(Certificate)), today = DateTime.now();
    expect((paper.level.name, paper.points, paper.day!.day), ('Roots', 110.5, today.day));
    expect(find.text(paper.name), findsOneWidget);
    expect(find.text('for finishing Level 1, Roots, with 110.5 points.'), findsOneWidget);
    await shot(t, '80-certificate');
    final taken = <(int, int, String, bool)>[];
    keepCertificate = (picture, name, send) async { taken.add((picture.width, picture.height, name, send)); return !send; };
    for (final button in ['Save to my photos', 'Send it']) {
      await t.runAsync(() async { await t.tap(find.text(button)); await Future<void>.delayed(const Duration(milliseconds: 400)); });
      await settle(t);
      if (button.startsWith('Save')) expect(find.text('Saved in your photos'), findsOneWidget);
    }
    expect(taken, [(2828, 2000, 'The Joker Roots', false), (2828, 2000, 'The Joker Roots', true)]);
    await t.pump(const Duration(seconds: 5));
    await t.tap(find.byType(RoundBack));
    await settle(t);
    await t.tap(find.text('Continue'));
    await settle(t);
    expect(find.text('Level completed'), findsOneWidget);
    await shot(t, '24-home-completed');
    await t.pump(const Duration(seconds: 50));
    await settle(t);
    expect(find.byType(CelebrationScreen), findsNothing, reason: 'only once');
    await t.tap(find.text('Roots'));
    await settle(t);
    await t.tap(find.text('See my grades in Roots'));
    await settle(t);
    await t.tap(find.text('Lecture 1'));
    await settle(t);
    expect(find.text('Lecture total'), findsOneWidget);
    expect(find.byKey(const ValueKey('exam')), findsNothing, reason: 'the level is closed');
    await end(t);
  });

  testWidgets('admin edits a student\'s record', (t) async {
    final b = FakeBackend()..role = 'admin';
    await start(t, b);
    await t.tap(find.text('Students'));
    await settle(t);
    await t.tap(find.text('Ahmed Samir Ali'));
    await settle(t);
    await t.tap(find.text('Grades'));
    await settle(t);
    await t.tap(find.text('2. Steps'));
    await settle(t);
    expect(find.text('No lectures yet. Add the first one.'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await t.tap(find.text('Add lecture'));
      await settle(t);
    }
    await t.tap(find.byTooltip('Remove lecture 3'));
    await settle(t);
    await t.tap(find.text('Remove'));
    await settle(t);
    expect(lectureCount(b.course!, 2), 2);
    expect(lectureCount(b.course!, 1), 0, reason: 'each level has its own');
    await t.tap(find.text('Lecture 2'));
    await settle(t);
    await t.tap(find.byKey(const ValueKey('exam')));
    await settle(t);
    await t.enterText(find.byType(TextField).at(0), '48');
    await t.enterText(find.byType(TextField).at(1), 'Excellent.');
    await settle(t);
    await shot(t, '19-admin-record-edit');
    await t.tap(find.text('Save'));
    await settle(t);
    expect(b.sheets['u1_2'], {'2': {'grades': {'exam': 48}, 'notes': {'exam': 'Excellent.'}}});
    expect(find.text('48'), findsNWidgets(2), reason: 'the grade and the total');
    expect(find.text('Excellent.'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    await settle(t);

    // Holes: chosen by points, made by a pen, taken off the total.
    Future<void> hole(int points) async {
      await t.tap(find.text('Make a hole'));
      await settle(t);
      await t.runAsync(() async {
        for (final e in find.byType(Image).evaluate()) {
          await precacheImage((e.widget as Image).image, e);
        }
      });
      await t.pump();
      if (points == 20) await shot(t, '33-hole-choice');
      expect((find.text('−50').evaluate().length, find.text('−55').evaluate().length), (1, 0), reason: 'never more than 50 at once');
      await t.tap(find.text('−$points'));
      await t.pump();
      await t.tap(find.text('Take off $points points'));
      await t.pump();
      for (var i = 0; i < 160; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    await hole(20);
    final made = b.sheets['u1_2']!['2']['holes'] as Map;
    expect((made.values.single['points'], (made.values.single['at'] as List).length), (20, 4), reason: 'one small and one large');
    expect(b.sheets['u1_2']!['2']['grades'], {'exam': 48}, reason: 'the grade itself stays');
    await hole(5);
    // 25 are gone, so 25 are left: more than that cannot be chosen.
    await t.tap(find.text('Make a hole'));
    await settle(t);
    expect(find.text('Up to 25 more points can go from this lecture.'), findsOneWidget);
    await t.tap(find.text('−30'), warnIfMissed: false);
    await t.pump();
    expect(find.text('Make the hole'), findsOneWidget, reason: 'nothing chosen');
    await shot(t, '46-holes-left');
    await t.tap(find.text('−25'));
    await t.pump();
    expect(find.text('Take off 25 points'), findsOneWidget);
    await t.tapAt(const Offset(200, 40));
    await settle(t);
    await hole(15);
    await t.runAsync(() async {
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await shot(t, '34-paper');
    expect(find.byType(Scrollable).hitTestable(), findsNothing, reason: 'all of it on one screen');
    for (final x in ['Lecture total', 'Make a hole']) {
      expect(t.getRect(find.text(x)).bottom, lessThan(844));
    }
    expect(t.getSize(find.byType(RecordPaper)).height, greaterThan(500));
    await t.tap(find.text('Holes −40'));
    await settle(t);
    expect((find.text('−20').evaluate().length, find.text('8').evaluate().length), (1, 1), reason: '48 - 20 - 5 - 15');
    await shot(t, '35-paper-total');
    for (var i = 0; i < 3; i++) {
      if (i > 0) await t.tap(find.textContaining('Holes −'));
      await settle(t);
      await t.tap(find.text('Remove').first);
      await settle(t);
      await t.tap(find.text('Remove').last);
      await t.pump(const Duration(seconds: 5));
      await settle(t);
    }
    expect(b.sheets['u1_2']!['2']['holes'], isEmpty);
    expect(find.textContaining('Holes'), findsNothing);
    await t.tap(find.byType(BackButton));
    await settle(t);
    expect(find.text('48'), findsNWidgets(3), reason: 'the grade, the lecture and the level');
    await shot(t, '25-admin-lectures');
    await end(t);
  });

  testWidgets('a hole shows at once, before the server answers', (t) async {
    final b = _Slow()..role = 'admin';
    b.course = withLectures(defaultCourse(), 1, 1);
    b.sheets['u1_1'] = {'1': <String, dynamic>{'grades': <String, dynamic>{'exam': 50}}};
    await start(t, b);
    await t.tap(find.text('Students'));
    await settle(t);
    await t.tap(find.text('Ahmed Samir Ali'));
    await settle(t);
    await t.tap(find.text('Grades'));
    await settle(t);
    await t.tap(find.text('1. Roots'));
    await settle(t);
    await t.tap(find.text('Lecture 1'));
    await settle(t);
    final holes = find.byWidgetPredicate((w) => w is Image && '${w.image}'.contains('/holes/'));
    Future<void> make() async {
      await t.tap(find.text('Make a hole'));
      await settle(t);
      await t.tap(find.text('−15'));
      await t.pump();
      await t.tap(find.text('Take off 15 points'));
      for (var i = 0; i < 30; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    await make();
    expect(b.sheets['u1_1']!['1']['holes'], isNull, reason: 'the server has not answered');
    expect(holes, findsOneWidget);
    expect(find.text('Holes −15'), findsOneWidget);
    expect(find.text('35'), findsOneWidget);
    b.wait!.complete();
    await settle(t);
    expect(b.sheets['u1_1']!['1']['holes'], hasLength(1));
    expect(holes, findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    await settle(t);

    // The next one is not saved: it goes away again, and another can be made.
    await make();
    expect(holes, findsNWidgets(2));
    b.wait!.completeError(Exception('no'));
    await settle(t);
    expect(holes, findsOneWidget);
    expect(find.text('35'), findsOneWidget);
    await make();
    expect(holes, findsNWidgets(2));
    b.wait!.complete();
    await settle(t);
    await t.pump(const Duration(seconds: 5));

    // A tap on a hole takes it away.
    final id = (b.sheets['u1_1']!['1']['holes'] as Map).keys.last;
    await t.tap(find.byKey(ValueKey('hole-$id')));
    await settle(t);
    expect(find.text('The student gets the 15 points back.'), findsOneWidget);
    await t.tap(find.text('Remove'));
    await t.pump();
    b.wait!.complete();
    await settle(t);
    await t.pump(const Duration(seconds: 5));
    await settle(t);
    expect(b.sheets['u1_1']!['1']['holes'].keys, isNot(contains(id)));
    expect(holes, findsOneWidget);

    // Opened again: whole at first, then the pen makes the hole once more.
    await t.tap(find.byType(BackButton));
    await settle(t);
    await t.tap(find.text('Lecture 1'));
    Future<void> wait(int ms) async {
      for (var i = 0; i < ms; i += 50) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    await wait(500);
    expect(holes, findsNothing);
    expect(find.descendant(of: find.byType(LectureScreen), matching: find.text('35')), findsOneWidget, reason: 'the total does not wait for the pen');
    await wait(300);
    await shot(t, '44-pen');
    await wait(400);
    expect(holes, findsOneWidget);
    await shot(t, '45-pen-out');
    await wait(1000);

    // The enlarged paper fills the screen.
    await t.tapAt(t.getRect(find.byType(RecordPaper)).topCenter + const Offset(0, 60));
    await settle(t);
    expect(t.getSize(find.byType(RecordPaper).last).width, 390);
    await shot(t, '40-paper-large');
    await t.tap(find.byType(BackButton));
    await settle(t);

    // The last row stays above the keyboard while writing.
    await t.tap(find.byKey(const ValueKey('extra')));
    await settle(t);
    t.view.viewInsets = const FakeViewPadding(bottom: 600);
    addTearDown(t.view.resetViewInsets);
    await settle(t);
    await t.enterText(find.byType(TextField).at(12), '20');
    await settle(t);
    await shot(t, '41-paper-writing');
    expect(t.getRect(find.byType(TextField).at(12)).bottom, lessThan(844 - 300 - 60));
    expect(find.text('Save').hitTestable(), findsOneWidget);
    await t.tap(find.text('Save').hitTestable());
    await t.pump();
    b.wait!.complete();
    t.view.resetViewInsets();
    await settle(t);
    expect(b.sheets['u1_1']!['1']['grades'], {'exam': 50, 'extra': 20});
    expect(find.byType(TextField), findsNothing);
    await end(t);
  });

  testWidgets('after 50 points there are no more holes', (t) async {
    final b = FakeBackend()..role = 'admin';
    b.course = withLectures(defaultCourse(), 1, 1);
    b.sheets['u1_1'] = {'1': <String, dynamic>{'grades': <String, dynamic>{'exam': 50, 'homework': 100}, 'holes': <String, dynamic>{
      '1': {'points': 30, 'at': [600.0, 700.0, 800.0, 700.0]}, '2': {'points': 20, 'at': [600.0, 900.0, 800.0, 900.0]},
    }}};
    await start(t, b);
    for (final x in ['Students', 'Ahmed Samir Ali', 'Grades', '1. Roots', 'Lecture 1']) {
      await t.tap(find.text(x));
      await settle(t);
    }
    await t.pump(const Duration(seconds: 5));
    await t.tap(find.text('Make a hole'));
    await settle(t);
    await t.runAsync(() async {
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await t.pump();
    await t.tap(find.text('−5'), warnIfMissed: false);
    await t.pump();
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Make the hole')).enabled, false, reason: 'no points left to take');
    expect(find.text('No points off'), findsNothing, reason: 'every hole takes points');
    expect(find.textContaining('Remove a hole to make another'), findsOneWidget);
    await shot(t, '51-hole-no-more');
    await t.tapAt(const Offset(20, 20));
    await settle(t);
    expect((b.sheets['u1_1']!['1']['holes'] as Map).length, 2);
    await t.tap(find.byKey(const ValueKey('hole-2')).first);
    await settle(t);
    await t.tap(find.text('Remove'));
    await settle(t);
    expect(find.text('Holes −30'), findsOneWidget, reason: 'room again');
    await t.pump(const Duration(seconds: 5));
    await end(t);
  });

  testWidgets('a student sees a hole but cannot make or remove one', (t) async {
    final b = FakeBackend()..state = 'active'..name = 'Ahmed Samir Ali'..role = 'student';
    b.course = withLectures(defaultCourse(), 1, 1);
    b.sheets['student_1'] = {'1': {'grades': {'exam': 40}, 'holes': {'7': {'points': 15, 'at': [700.0, 700.0]}}}};
    await start(t, b);
    await t.tap(find.text('Roots'));
    await settle(t);
    await t.tap(find.text('Grades').last);
    await settle(t);
    await t.tap(find.text('Lecture 1'));
    await settle(t);
    await t.tap(find.text('Holes −15'));
    await settle(t);
    expect(find.text('−15'), findsOneWidget);
    expect(find.text('25'), findsOneWidget);
    expect(find.text('Make a hole'), findsNothing);
    expect(find.text('Remove'), findsNothing);
    expect(find.byKey(const ValueKey('hole-7')), findsNothing);
    await end(t);
  });

  testWidgets('the record works on a small phone with large text', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final b = FakeBackend()..state = 'active'..name = 'Ahmed Samir Ali'..role = 'student';
    b.course = withLectures(defaultCourse(), 1, 1);
    b.ranks[1] = _ranking;
    await start(t, b, size: const Size(320, 568));
    await t.ensureVisible(find.text('Roots'));
    await settle(t);
    await t.tap(find.text('Roots'));
    await settle(t);
    await t.tap(find.text('2nd place'));
    await settle(t);
    await t.tap(find.byType(BackButton));
    await settle(t);
    await t.tap(find.text('Grades'));
    await settle(t);
    await t.tap(find.text('Lecture 1'));
    await settle(t);
    await shot(t, '38-paper-small');
    await t.tap(find.byKey(const ValueKey('exam')));
    await settle(t);
    await t.enterText(find.byType(TextField).first, '45');
    await t.tap(find.text('Send for approval'));
    await t.pump(const Duration(seconds: 5));
    await settle(t);
    await shot(t, '39-paper-small-pending');
    expect(find.byType(RecordPaper).hitTestable(), findsOneWidget);
    await end(t);
  });

  test('grades suggested without internet are kept and sent later', () async {
    final b = _Net()..state = 'active'..name = 'Ahmed Samir Ali'..role = 'student';
    String? disk;
    final app = OfflineBackend(b, probe: () async => b.up, read: () async => disk, write: (s) async => disk = s);
    const where = {'p_user_id': 'student', 'p_level': 1};
    await app.call('sheet', where);
    b.up = false;
    await app.call('suggest_grades', {...where, 'p_lecture': 1, 'p_grades': {'exam': 45}});
    final s = await app.call('sheet', where);
    expect(s['changes']['1'], {'grades': {'exam': 45}, 'status': 'pending'});
    expect(b.changes, isEmpty);
    b.up = true;
    await Future<void>.delayed(const Duration(milliseconds: 5500)); // it looks again every 5 seconds
    expect(b.changes.single['grades'], {'exam': 45});
    app.close();
  });

  test('numbered cards are found on a picture, and its colours made ours', () {
    final numbers = [1, 2, 3, 12, 5], page = _cards(numbers);
    final p = readPicture(img.encodePng(page))!;
    expect([for (final s in p.spots) s.number], [1, 2, 3, 5, 12]);
    // A tap anywhere on a card is that card; beside the cards it is none.
    for (final (i, n) in numbers.indexed) {
      final (x, y) = _cardAt(i);
      for (final (dx, dy) in [(20, 30), (200, 100), (380, 190), (200, 0)]) {
        expect(spotAt(p.spots, (x + dx) / .9, (y + dy) / 1.2), n, reason: 'card $n at $dx, $dy');
      }
    }
    expect(spotAt(p.spots, 500, 990), null);
    final made = img.decodeJpg(p.jpg)!, paper = made.getPixel(450, 1180), badge = made.getPixel(40 + 200 - 30, 60);
    expect([(paper.r - 246).abs() < 8, (paper.g - 228).abs() < 8, (paper.b - 196).abs() < 8], [true, true, true], reason: '$paper');
    expect(badge.r > badge.b, true, reason: 'blue became wine: $badge');
    // Nothing to find, and no picture at all.
    expect(readPicture(img.encodeJpg(img.Image(width: 300, height: 200)..clear(img.ColorRgb8(200, 30, 30))))!.spots, isEmpty);
    expect(readPicture(Uint8List.fromList([1, 2, 3])), null);
  });

  testWidgets('The Joker: an admin adds a picture and sounds, a student taps the cards', (t) async {
    final b = FakeBackend()..role = 'admin';
    b.course = withLectures(defaultCourse(), 1, 1);
    final dir = Directory.systemTemp.createTempSync().path, made = readPicture(img.encodePng(_cards([1, 2, 3, 4])))!;
    final picture = File('$dir/p.jpg')..writeAsBytesSync(made.jpg);
    choosePicture = () async => Uint8List(1);
    makePage = (_) async => made;
    chooseSounds = () async => [for (final n in ['2 dog.mp3', 'girl.m4a', 'owl 3.mp3']) (path: (File('$dir/$n')..writeAsBytesSync(List.filled(n.startsWith('2') ? 950 * 1024 : 5000, 9))).path, name: n)];
    final opened = <Object?>[];
    jokerFile = (_, _, f) async {
      opened.add(f['id']);
      return f['width'] != null ? picture.path : '$dir/${f['id']}';
    };
    Future<void> work() async {
      for (var i = 0; i < 20; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await t.pump();
      }
      await t.runAsync(() async {
        for (final e in find.byType(Image).evaluate()) {
          await precacheImage((e.widget as Image).image, e);
        }
      });
      await settle(t);
    }

    await start(t, b);
    await t.tap(find.text('Levels').last);
    await settle(t);
    await t.tap(find.text('Roots'));
    await settle(t);
    await t.tap(find.text('Lecture 1'));
    await settle(t);
    await shot(t, '27-lecture');
    await t.tap(find.text('The Joker'));
    await settle(t);
    await t.tap(find.text('Add picture'));
    await settle(t);
    await work();
    expect(find.textContaining('4 cards found'), findsOneWidget);
    await shot(t, '54-joker-cards');

    Future<void> to(Finder f) async {
      await t.dragUntilVisible(f, find.byType(ListView).last, const Offset(0, -150));
      await settle(t);
    }

    // Tapping a card in the editor changes its number; the one that had it swaps.
    Offset on(int i) {
      final r = t.getRect(find.byType(JokerPicture));
      final (x, y) = _cardAt(i);
      return r.topLeft + Offset((x + 200) / 900 * r.width, (y + 120) / 1200 * r.height);
    }

    await t.tapAt(on(0));
    await settle(t);
    await t.enterText(find.byType(TextField).last, '4');
    await t.tap(find.text('OK'));
    await settle(t);
    await t.tapAt(on(3));
    await settle(t);
    expect(find.text('Card 1'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, '4');
    await t.tap(find.text('OK'));
    await settle(t);

    await to(find.text('Add sounds'));
    await t.tap(find.text('Add sounds'));
    await settle(t);
    await to(find.text('Add sounds'));
    String card(String name) => t.widget<TextField>(find.descendant(of: find.ancestor(of: find.widgetWithText(TextField, name), matching: find.byType(Row)).first, matching: find.byType(TextField)).first).controller!.text;
    expect([for (final n in ['2 dog', 'girl', 'owl 3']) card(n)], ['2', '1', '3'], reason: 'from the file names');
    await t.enterText(find.widgetWithText(TextField, 'girl'), "I'm a girl");
    await t.enterText(find.widgetWithText(TextField, '3').first, '2');
    await t.tap(find.text('Save for students'));
    await settle(t);
    expect(find.text('Two sounds have number 2.'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, '2').last, '3');
    await settle(t);
    await shot(t, '55-joker-sounds');
    VideoPlayerPlatform.instance = FakeVideo();
    await t.tap(find.text('Save for students'));
    await work();
    final page = b.lectures['1 1']!['joker']['page'] as Map;
    expect([for (final s in page['sounds']) (s['number'], s['name'], s['parts'])], [(1, "I'm a girl", 1), (2, '2 dog', 2), (3, 'owl 3', 1)]);
    expect([for (final s in page['spots']) s['number']], [1, 2, 3, 4]);
    expect((page['picture']['width'], page['picture']['size']), (900, made.jpg.length));
    expect(b.media.length, 1 + 4);

    // As a student sees it.
    final video = FakeVideo();
    VideoPlayerPlatform.instance = video;
    expect(find.text('Tap a card to hear it.'), findsOneWidget);
    opened.clear();
    await t.tapAt(on(1));
    await t.pump(const Duration(milliseconds: 100));
    expect((opened.single, video.playing), (page['sounds'][1]['id'], true));
    expect(find.text('2. 2 dog'), findsOneWidget);
    await shot(t, '56-joker-plays');
    // Another card before the first is over: that one is heard instead.
    VideoPlayerPlatform.instance = FakeVideo();
    await t.tapAt(on(0));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text("1. I'm a girl"), findsOneWidget);
    for (var i = 0; i < 110; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Tap a card to hear it.'), findsOneWidget, reason: 'the sound is over');
    await t.tapAt(on(3));
    await settle(t);
    expect(find.text('Card 4 has no sound yet.'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));

    // A sound goes, the rest stays.
    await t.tap(find.byTooltip('Edit the page'));
    await work();
    await to(find.byTooltip('Remove owl 3'));
    await t.tap(find.byTooltip('Remove owl 3'));
    await settle(t);
    await t.tap(find.text('Save for students'));
    await work();
    expect([for (final s in b.lectures['1 1']!['joker']['page']['sounds']) s['name']], ["I'm a girl", '2 dog']);
    expect(b.lectures['1 1']!['joker']['page']['picture'], page['picture']);
    expect(b.lectures['1 1']!['joker'].keys, ['page']);
    await end(t);
  });

  test('a line cut in two keeps the sound of each word', () {
    final texts = 'A rabbit and a monkeytoo, a spider and a box.'.split(' ');
    final line = Line(1, [for (final (i, t) in texts.indexed) Word(t, 1000 + i * 400, 1350 + i * 400)]);
    // The joined word is put right first: the rest does not move.
    final right = retext(line, 'A rabbit and a monkey too, a spider and a box.')!;
    expect((right.words[4].start, right.words[5].end), (2600 - 50, 3000));
    final (a, b) = split(right, 6);
    expect((a.text, b.text), ('A rabbit and a monkey too,', 'a spider and a box.'));
    expect((a.start, b.start, b.end), (1000, 3000, line.end));
    expect([for (final w in b.words) w.start], [for (final w in line.words.skip(5)) w.start]);
  });

  test('holes', () {
    expect([for (final p in [5, 10, 15, 20, 25, 30, 35, 60]) holesFor(p)], [[5], [10], [15], [5, 15], [10, 15], [15, 15], [5, 15, 15], [15, 15, 15, 15]]);
    final lecture = <String, dynamic>{'grades': {'exam': 50, 'homework': 100}, 'holes': <String, dynamic>{'a': {'points': 20, 'at': [1, 1, 2, 2]}, 'b': {'points': 10, 'at': [3, 3]}}};
    expect((gradesTotal(lecture), lostIn(lecture), pointsIn({'1': lecture})), (150, 30, 120));
    expect(pointsIn({'1': {'grades': {'exam': 5}, 'holes': {'a': {'points': 30, 'at': <int>[]}}}, '2': {'grades': {'exam': 7}}}), 7, reason: 'a lecture never goes below zero');

    // Every cell but one is full: holes still find a place, off the writing and off each other.
    final random = Random(1);
    for (var round = 0; round < 25; round++) {
      final paper = <String, dynamic>{
        'grades': {for (final a in activities) a.key: 50}, 'notes': {for (final a in activities.skip(1)) a.key: 'Read this part again at home and learn the new words, then tell me what they mean next week.'},
        'holes': <String, dynamic>{},
      };
      for (final (i, points) in [20, 5, 10].indexed) {
        (paper['holes'] as Map)['$i'] = {'points': points, 'at': freeSpots(holesFor(points), paper, random)};
      }
      final all = [for (final h in (paper['holes'] as Map).values) ...holesIn(h as Map)];
      expect(all.length, 4);
      for (final (i, (at, r)) in all.indexed) {
        for (final (other, or) in all.skip(i + 1)) {
          expect((at - other).distance, greaterThan(r + or));
        }
        for (var row = 0; row < 7; row++) {
          final y = 560 + row * 101.0;
          expect(Rect.fromLTRB(430, y + 30, 510, y + 70).inflate(r).contains(at), false, reason: 'on a grade');
          if (row > 0) expect(Rect.fromLTRB(580, y + 30, 850, y + 70).inflate(r - 6).contains(at), false, reason: 'on a note, $at $r');
        }
      }
    }
  });

  test('words of a video', () {
    final said = sentences([' He', 'll', 'o', ',', ' J', 'ane', '.', ' How', ' are', ' you', '?', ' I', "'", 'm', ' f', 'ine'], [.16, .24, .4, .48, .56, .72, 1.04, 1.3, 1.5, 1.7, 2.0, 3.0, 3.1, 3.15, 3.3, 3.4], 5);
    expect([for (final s in said) s.map((w) => w.text).join(' ')], ['Hello, Jane.', 'How are you?', "I'm fine"]);
    expect((said[0][0].start, said[0][1].start, said[2][1].end), (60, 460, 3720));
    for (final s in said) {
      for (final (i, w) in s.indexed) {
        expect(w.end > w.start && (i == 0 || w.start >= s[i - 1].end), true);
      }
    }
    final line = Line(0, said[1]);
    List<(String, int)> of(String text) => [for (final w in retext(line, text)!.words) (w.text, w.start)];
    expect(of('Who are you?'), [('Who', 1200), ('are', 1400), ('you?', 1600)], reason: 'as many words: same times');
    expect(of('How are you today?').take(3), [('How', 1200), ('are', 1400), ('you', 1600)]);
    expect(of('are you?'), [('are', 1400), ('you?', 1600)]);
    expect(retext(line, 'So how on earth are you?')!.words.every((w) => w.start >= line.start && w.end <= line.end), true);
    expect(retext(line, '  '), null);
    expect(Line.fromMap(line.toMap()).toMap(), line.toMap());
    // Cartoon mouths: open on "a", shut on "m" and before and after the word.
    const mama = Word('Mama', 1000, 1400);
    expect([for (final at in [990, 1010, 1150, 1210, 1350, 1400]) mouthAt(mama, at).$1], [0, 0, 1, 0, 1, 0]);
    expect(mouthAt(const Word('so', 0, 3000), 2000).$1, 0, reason: 'a pause after a word is not part of it');
    // Two voices, turn by turn, then one alone.
    const a = [1.0, 0.0], b = [0.0, 1.0], nearA = [.9, .436];
    expect(twoVoices([a, b, nearA, b, a], [1, 1, 1, 1, 1]), [0, 1, 0, 1, 0]);
    expect(twoVoices([a, nearA, a], [1, 1, 1]), [0, 0, 0]);
    expect(twoVoices([], []), isEmpty);
    // Sound keeps its pitch and length at another rate.
    final tone = Int16List.fromList([for (var i = 0; i < 44100; i++) (sin(2 * pi * 440 * i / 44100) * 16000).round()]);
    final less = to16k(tone, 44100);
    expect(less.length, 16000);
    var off = 0.0;
    for (var i = 200; i < 15800; i++) {
      off = max(off, (less[i] - sin(2 * pi * 440 * i / 16000) * 16000 / 32768).abs());
    }
    expect(off, lessThan(.03));
    expect(quietCuts(Float32List(16000 * 10)), [0, 160000]);
    final cuts = quietCuts(Float32List(16000 * 100));
    expect([for (var i = 1; i < cuts.length; i++) cuts[i] - cuts[i - 1]].every((n) => n > 0 && n <= 30 * 16000), true);
  });

  test('the places of a song come from its words', () {
    Line l(String s, [int? place]) => Line(0, [for (final w in s.split(' ')) Word(w, 0, 1)], place);
    expect(placesOf([l('La la la'), l("Walkin' in the rain,"), l('I remember you'), l('Under the stars tonight'), l('Fly me away'), l('and again', Place.sea.index)]),
        [Place.stage, Place.rain, Place.rain, Place.night, Place.sky, Place.sea]);
    expect([thingIn(l('I LOVE you')), thingIn(l('We danced')), thingIn(l('nothing here'))], [Thing.heart, Thing.note, null]);
    expect(Line.fromMap(l('a', 3).toMap()).place, 3);
    expect(l('a').toMap().containsKey('place'), false);
  });

  test('pasted lyrics keep the times of what was heard', () {
    final heard = [Line(0, const [Word('It', 0, 100), Word('always', 100, 300), Word('seems', 300, 500), Word('like', 500, 700), Word('pie', 700, 900)]), Line(1, const [Word('stands', 1500, 1800), Word('still', 1800, 2100)])];
    final right = fit(heard, 'It always seems like time\n\n stands  still \nwhen');
    expect([for (final l in right) (l.who, l.text)], [(0, 'It always seems like time'), (1, 'stands still'), (0, 'when')]);
    expect((right[0].words[2].start, right[1].start, right[1].end), (300, 1500, 2100));
    expect(fit(heard, '  \n'), heard);
  });

  testWidgets('two students sing a song together', (t) async {
    final b = FakeBackend()..role = 'admin';
    b.course = withLectures(defaultCourse(), 1, 1);
    await start(t, b);
    await t.tap(find.text('Levels').last);
    await settle(t);
    await t.tap(find.text('Roots'));
    await settle(t);
    await t.tap(find.text('Lecture 1'));
    await settle(t);
    await shot(t, '27-lecture');
    await t.tap(find.text('Performance'));
    await settle(t);
    expect(find.textContaining('No songs yet'), findsOneWidget);
    var video = FakeVideo();
    VideoPlayerPlatform.instance = video;
    final dir = Directory.systemTemp.createTempSync().path;
    final file = File('$dir/v.mp4')..writeAsBytesSync(List.filled(1000 * 1024, 7)), music = File('$dir/m.m4a')..writeAsBytesSync(List.filled(950 * 1024, 8));
    Line line(int who, String s, int from, int to) {
      final w = s.split(' '), each = (to - from) ~/ w.length;
      return Line(who, [for (final (i, x) in w.indexed) Word(x, from + i * each, from + (i + 1) * each)]);
    }

    addVideo = (_, song) async => (path: file.path, size: 1000 * 1024, picture: null, music: song ? music.path : null, lines: [
      line(0, 'I walk alone in the rein', 200, 1100), line(1, 'And you walk by my side', 1300, 2200), line(0, 'Under the stars tonight', 2500, 3400), line(1, 'We sing our song of love', 3700, 4600),
    ]);
    await t.tap(find.text('Add song'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await settle(t);
    expect(find.text('Edit song'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Title'), 'By my side');
    await t.enterText(find.widgetWithText(TextField, 'First singer'), 'Omar');
    await t.enterText(find.widgetWithText(TextField, 'Second singer'), 'Sara');
    await t.tap(find.byWidgetPredicate((w) => w is LookPicture && w.look == 2 && w.flip));
    await settle(t);
    await shot(t, '44-song-people');
    // Everyone else is further along the row, children last.
    final row = find.byWidgetPredicate((w) => w is ListView && w.scrollDirection == Axis.horizontal).last;
    await t.drag(row, const Offset(-2000, 0));
    await settle(t);
    await shot(t, '61-children');
    await t.tap(find.byWidgetPredicate((w) => w is LookPicture && w.look == looks.length - 1 && w.flip));
    await settle(t);
    await shot(t, '62-child-sings');
    await t.drag(row, const Offset(2000, 0));
    await settle(t);
    await t.tap(find.byWidgetPredicate((w) => w is LookPicture && w.look == 2 && w.flip));
    await settle(t);
    await t.tap(find.text('Words'));
    await settle(t);
    await t.tap(find.text('Paste the right lyrics'));
    await settle(t);
    await t.enterText(find.byType(TextField), 'I walk alone in the rain\nAnd you walk by my side\nUnder the stars tonight\nWe sing our song of love');
    await settle(t);
    await shot(t, '45-lyrics');
    await t.tap(find.text('Use these words'));
    await settle(t);
    expect(find.widgetWithText(TextField, 'I walk alone in the rain'), findsOneWidget);
    expect(find.descendant(of: find.byTooltip('Place of line 1'), matching: find.text('Rain')), findsOneWidget);
    await t.tap(find.byTooltip('Place of line 2'));
    await settle(t);
    await t.tap(find.text('Garden').last);
    await settle(t);
    await shot(t, '46-song-words');
    await t.tap(find.text('Save for students'));
    for (var i = 0; i < 30; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump();
    }
    await settle(t);
    final song = b.lectures['1 1']!['songs'].values.single as Map;
    expect([song['title'], song['parts'], song['music'], song['cartoon']], ['By my side', 2, {'parts': 2, 'size': 950 * 1024}, [1, 2]]);
    expect(song['lines'][1]['place'], Place.garden.index);
    expect(b.media.values.map((v) => (v.length, v[0])), [(900 * 1024, 7), (100 * 1024, 7), (900 * 1024, 8), (50 * 1024, 8)]);
    expect(b.lectures['1 1']!['scenes'], null);

    sceneFile = (_, _, _, _, _) async => '/video.mp4';
    musicFile = (_, _, _, _) async => '/music.m4a';
    List<int>? kept;
    loadParts = (_) async => kept;
    saveParts = (_, who) async => kept = who;
    List<String>? singers;
    loadSingers = (_) async => singers;
    saveSingers = (_, names) async => singers = names;
    VideoPlayerPlatform.instance = video = FakeVideo();
    await t.tap(find.text('By my side'));
    await settle(t);
    Future<void> until(int ms) async {
      for (var i = 0; i < 400 && video.at < ms; i++) {
        await t.pump(const Duration(milliseconds: 20));
      }
      await t.pump(const Duration(milliseconds: 20));
    }

    // Nobody has a line until the students choose.
    expect(find.text('0 of 4 lines chosen'), findsOneWidget);
    await shot(t, '53-song-choose');

    // The students write their own names; an empty one stays as the teacher wrote it.
    await t.tap(find.byKey(const ValueKey('singers')));
    await settle(t);
    await t.enterText(find.byType(TextField).first, 'Youssef');
    await t.enterText(find.byType(TextField).last, 'Mariam');
    await shot(t, '81-singers');
    await t.tap(find.text('Save'));
    await settle(t);
    expect(singers, ['Youssef', 'Mariam']);
    expect(find.text('Be Youssef'), findsOneWidget);
    expect(find.text('Be Mariam'), findsOneWidget);
    expect(find.text('Omar'), findsNothing);
    await shot(t, '82-song-named');
    await t.tap(find.byTooltip('Write your names'));
    await settle(t);
    await t.enterText(find.byType(TextField).first, '');
    await t.enterText(find.byType(TextField).last, '');
    await t.tap(find.text('Save'));
    await settle(t);
    await t.tap(find.text('Be Omar'));
    await settle(t);
    expect(find.text('First choose the lines of Omar.'), findsOneWidget);
    expect(video.playing, false);
    await t.pump(const Duration(seconds: 5));
    await settle(t);
    for (final (line, who) in [(0, 0), (1, 1), (1, 1), (1, 2), (2, 0), (3, 1)]) {
      final button = find.byKey(ValueKey('line-$line-$who'));
      await t.ensureVisible(button);
      await settle(t);
      await t.tap(button);
      await settle(t);
      if (who == 1 && line == 1) expect(kept![1], isIn([1, -1]));
    }
    expect(kept, [0, 2, 0, 1]);
    expect(find.text('4 of 4 lines chosen'), findsOneWidget);
    await t.tap(find.text('Be Omar'));
    await t.pump(const Duration(milliseconds: 20));
    await until(700);
    expect((video.volume, video.music, video.musicPlays), (0, 1, true), reason: 'his line: only the music');
    await shot(t, '47-song-rain');
    await until(1700);
    expect(video.volume, 0);
    await until(3000);
    await shot(t, '48-song-night');
    await until(4000);
    expect((video.volume, video.music), (1, 0), reason: 'her line: the singer is heard');
    await until(4980);
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect((video.playing, video.musicPlays), (false, false));
    await t.tap(find.text('Together').last);
    await t.pump(const Duration(milliseconds: 20));
    video.quiet.clear();
    await until(4300);
    expect(video.quiet.length, greaterThan(400), reason: 'all of it is theirs');
    await shot(t, '49-song-together');
    await t.tap(find.byType(BackButton));
    await settle(t);
    // Opened again, it remembers who sings what.
    VideoPlayerPlatform.instance = video = FakeVideo();
    await t.tap(find.text('By my side'));
    await settle(t);
    expect(find.text('4 of 4 lines chosen'), findsOneWidget);
    await t.tap(find.text('Start over'));
    await settle(t);
    expect(kept, [-1, -1, -1, -1]);
    await t.tap(find.byType(BackButton));
    await settle(t);
    await t.tap(find.byTooltip('Remove By my side'));
    await settle(t);
    await t.tap(find.text('Remove'));
    await settle(t);
    expect(b.lectures['1 1']!['songs'], isEmpty);
    await end(t);
  });

  test('videos changed without internet are kept and sent later', () async {
    final b = _Net()..role = 'admin';
    String? disk;
    final app = OfflineBackend(b, probe: () async => b.up, read: () async => disk, write: (s) async => disk = s);
    const where = {'p_level': 1, 'p_lecture': 1};
    await app.call('lecture', where);
    b.up = false;
    await app.call('admin_save_scene', {...where, 'p_id': '7', 'p_scene': {'title': 'A'}});
    expect((await app.call('lecture', where))['scenes']['7']['title'], 'A');
    expect(b.lectures, isEmpty);
    b.up = true;
    await Future<void>.delayed(const Duration(milliseconds: 5500));
    expect(b.lectures['1 1']!['scenes']['7']['title'], 'A');
    app.close();
  });

  test('equal points share a place', () {
    List<(int, List)> of(List<num> points) => [for (final (n, who) in places([for (final p in points) {'name': '$p', 'points': p}])) (n, [for (final s in who) s['points']])];
    expect('${of([50, 80, 80, 20, 50, 50, 5])}', '${[(1, [80, 80]), (2, [50, 50, 50]), (3, [20]), (4, [5])]}');
    expect(of([]), isEmpty);
    expect([1, 2, 3, 4, 11, 12, 13, 21, 22, 111].map(placeText), ['1st place', '2nd place', '3rd place', '4th place', '11th place', '12th place', '13th place', '21st place', '22nd place', '111th place']);
  });

  testWidgets('lines are never cut by the video over them', (t) async {
    final list = GlobalKey<WholeListState>();
    await t.pumpWidget(MaterialApp(home: Column(children: [
      const SizedBox(height: 100),
      SizedBox(height: 250, child: WholeList(key: list, children: [
        for (var i = 0; i < 9; i++) GestureDetector(key: ValueKey(i), onTap: () {}, child: Container(height: 100, color: Colors.white, child: Text('line $i'))),
      ])),
    ])));
    final scroll = Scrollable.of(t.element(find.text('line 0'))).position;
    double top(int i) => t.getTopLeft(find.byKey(ValueKey(i))).dy;
    // Stopped in the middle of a line: that line, or the next, moves to the top.
    await t.drag(find.byType(WholeList), const Offset(0, -150));
    await t.pumpAndSettle();
    expect(scroll.pixels % 100, 0);
    final first = scroll.pixels ~/ 100;
    expect(top(first), 100);
    // While it moves, what no longer fits is drawn smaller, inside the list, and cannot be tapped.
    scroll.jumpTo(scroll.pixels + 30);
    await t.pump(Duration.zero);
    list.currentState!.show(5);
    await t.pumpAndSettle();
    expect(top(5), 100);
    expect(find.byKey(const ValueKey(5)).hitTestable(), findsOneWidget);
    expect(find.byKey(const ValueKey(7)).hitTestable(), findsNothing, reason: 'only half of it fits');
    list.currentState!.show(8);
    await t.pumpAndSettle();
    expect(scroll.pixels, scroll.maxScrollExtent);
    expect(find.byKey(const ValueKey(8)).hitTestable(), findsOneWidget);
    expect(t.takeException(), null);
  });

  testWidgets('the lecture page fits a small phone with large writing', (t) async {
    t.view
      ..physicalSize = const Size(640, 1136)
      ..devicePixelRatio = 2;
    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    await t.pumpWidget(MaterialApp(theme: jokerTheme(), home: LessonScreen(FakeBackend(), levelsOf(null).first, 1)));
    await t.pump();
    expect(t.takeException(), null);
    await t.scrollUntilVisible(find.text('Tap a card and hear it'), 200);
    await t.ensureVisible(find.text('The Joker'));
    await settle(t);
    expect(t.takeException(), null);
    await shot(t, '60-lecture-small');
    await t.tap(find.text('The Joker'));
    await settle(t);
    expect(find.byType(JokerScreen), findsOneWidget);
  });

  testWidgets('the tabs of a student fit small phones too', (t) async {
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    for (final (size, scale, name) in [(const Size(780, 1688), 1.0, ''), (const Size(640, 1136), 1.6, '-small'), (const Size(824, 1824), 1.0, '-long')]) {
      t.view
        ..physicalSize = size
        ..devicePixelRatio = 2;
      t.platformDispatcher.textScaleFactorTestValue = scale;
      await t.pumpWidget(MaterialApp(key: UniqueKey(), theme: jokerTheme(), home: HomeScreen(
        name: 'Omar Ahmed Ali', levels: levelsOf(null), open: const {1}, api: FakeBackend(), points: const {}, studentNo: 1000, onSignOut: () {})));
      final home = t.element(find.byType(HomeScreen));
      await t.runAsync(() => precacheImage(const AssetImage('assets/images/teacher.webp'), home));
      await settle(t);
      await shot(t, '63-home-dedication$name');
      await t.tap(find.text('Honor board'));
      await settle(t);
      expect(find.textContaining('Nobody has points yet'), findsOneWidget);
      expect(t.takeException(), null);
      await shot(t, '67-honor-empty$name');
      await t.tap(find.text('Dedication'));
      await settle(t);
      expect(find.text('老虎老师'), findsOneWidget);
      expect(t.takeException(), null);
      await shot(t, '64-dedication$name');
      // The last verse is on the same screen, over the tabs.
      expect(t.getRect(find.text('وما عرَف الفكرُ طريق سناها')).bottom, lessThan(t.getRect(find.byType(NavigationBar)).top));
      expect(find.descendant(of: find.byType(DedicationTab), matching: find.byType(Scrollable)), findsNothing);
    }
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(minutes: 1));
  });

  testWidgets('puzzle: letters are dragged together into words, and found words stay', (t) async {
    final kept = <String, List<int>>{}, oldLoad = loadParts, oldSave = saveParts;
    loadParts = (id) async => kept[id];
    saveParts = (id, all) async => kept[id] = all;
    addTearDown(() { loadParts = oldLoad; saveParts = oldSave; });
    addTearDown(t.view.reset);
    t.view
      ..physicalSize = const Size(780, 1688)
      ..devicePixelRatio = 2;
    final puzzle = puzzleOf(1, 1)!, rows = puzzle.rows, level = levelsOf(null).first;
    // Every word is really there.
    (Cell, Cell) place(String word) {
      final all = [
        for (var y = 0; y < rows.length; y++) for (var x = 0; x < 12; x++) for (final (dx, dy) in const [(1, 0), (0, 1), (1, 1), (1, -1), (-1, 0), (0, -1), (-1, -1), (-1, 1)])
          if (Cell(x + dx * (word.length - 1), y + dy * (word.length - 1)) case final end
              when end.x >= 0 && end.x < 12 && end.y >= 0 && end.y < rows.length && [for (var i = 0; i < word.length; i++) rows[y + dy * i][x + dx * i]].join() == word.toUpperCase()) (Cell(x, y), end),
      ];
      expect(all.length, 1, reason: '$word is there once');
      return all.single;
    }
    expect({for (final r in rows) r.length}, {12});
    final ways = [for (final w in puzzle.words) if (place(w) case (final a, final b)) a.y == b.y ? 'across' : a.x == b.x ? 'down' : 'diagonal'];
    expect([for (final k in ['across', 'down', 'diagonal']) ways.where((w) => w == k).length], [5, 5, 5]);
    await t.pumpWidget(MaterialApp(key: UniqueKey(), theme: jokerTheme(), home: LessonScreen(FakeBackend(), level, 1)));
    await settle(t);
    await shot(t, '68-lecture-puzzle');
    await t.scrollUntilVisible(find.text('Puzzle'), 100);
    await t.tap(find.text('Puzzle'));
    await settle(t);
    await t.runAsync(() async {
      for (final w in [...puzzle.pictures, 'winner']) {
        await precacheImage(AssetImage('assets/images/puzzle/${w.toLowerCase()}.webp'), t.element(find.byType(PuzzleScreen)));
      }
    });
    await settle(t);
    await shot(t, '69-puzzle');
    final grid = find.bySemanticsLabel(RegExp('^Letters'));
    Offset at(Cell c) {
      final r = t.getRect(grid);
      return r.topLeft + Offset((c.x + .5) * r.width / 12, (c.y + .5) * r.height / 10);
    }
    Future<TestGesture> drag(Cell a, Cell b) async {
      final g = await t.startGesture(at(a));
      for (var i = 1; i <= 6; i++) {
        await g.moveTo(Offset.lerp(at(a), at(b), i / 6)! + const Offset(2, 5));
        await t.pump(const Duration(milliseconds: 16));
      }
      return g;
    }
    // A finger that goes down in the grid does not move the page.
    final page = Scrollable.of(t.element(grid)).position;
    var g = await drag(const Cell(0, 9), const Cell(0, 0));
    expect(page.pixels, 0);
    await g.up();
    await t.pump(const Duration(milliseconds: 60));
    await shot(t, '70-puzzle-wrong');
    await settle(t);
    expect(kept, isEmpty);
    expect(find.text('Drag over the letters to collect a word.'), findsOneWidget);
    // Half a word is no word.
    final (from, to) = place('Finally');
    g = await drag(from, Cell(from.x + (to.x - from.x) ~/ 2, from.y + (to.y - from.y) ~/ 2));
    await g.up();
    await settle(t);
    expect(kept, isEmpty);
    for (final w in puzzle.words.take(6)) {
      final (a, b) = place(w);
      // From the end as well as from the start.
      g = w == 'Agree' ? await drag(b, a) : await drag(a, b);
      await g.up();
      await settle(t);
    }
    expect(kept.values.single.length, 18);
    final (a, b) = place('Clever');
    g = await drag(a, Cell(b.x - (b.x - a.x).sign, b.y - (b.y - a.y).sign));
    await shot(t, '71-puzzle-collect');
    await g.moveTo(at(b));
    await g.up();
    await settle(t);
    await shot(t, '72-puzzle-found');
    // Found words are still there the next time.
    await t.tap(find.byType(BackButton));
    await settle(t);
    await t.tap(find.text('Puzzle'));
    await settle(t);
    expect(find.text('7 of 15 words found'), findsOneWidget);
    for (final w in puzzle.words.skip(7)) {
      final (a, b) = place(w);
      g = await drag(a, b);
      await g.up();
      await settle(t);
    }
    await t.pump(const Duration(seconds: 1));
    await settle(t);
    expect(find.text('You found all 15 words.'), findsOneWidget);
    await shot(t, '73-puzzle-won');
    await t.tap(find.text('Play again'));
    await settle(t);
    expect(find.text('Drag over the letters to collect a word.'), findsOneWidget);
    expect(kept.values.single, isEmpty);
    await t.tap(find.bySemanticsLabel('Picture of a word').first);
    await settle(t);
    expect(find.text('Which word is it?'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    // Large writing on a small phone.
    t.view.physicalSize = const Size(640, 1136);
    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(t.platformDispatcher.clearAllTestValues);
    await t.pumpWidget(MaterialApp(theme: jokerTheme(), home: PuzzleScreen(puzzle, 'x')));
    await settle(t);
    expect(t.takeException(), null);
    await shot(t, '74-puzzle-small');
  });

  testWidgets('the curtain opens once when the app starts', (t) async {
    showOpening = true;
    stageReady.value = false;
    addTearDown(() => showOpening = false);
    addTearDown(t.view.reset);
    t.view
      ..physicalSize = const Size(780, 1688)
      ..devicePixelRatio = 2;
    final b = FakeBackend()..state = 'active'..name = 'Ahmed Samir Ali'..role = 'student';
    await t.pumpWidget(JokerApp(backend: b, device: const Device('d', 'Phone', 1, '1.0.0')));
    await t.pump(const Duration(milliseconds: 100));
    Finder drapes() => find.byWidgetPredicate((w) => w is CustomPaint && w.painter is DrapePainter);
    expect(drapes(), findsNWidgets(2));
    await shot(t, '77-curtain-closed');
    await t.runAsync(() => precacheImage(const AssetImage('assets/images/teacher.webp'), t.element(find.byType(OpeningCurtain))));
    Finder splash() => find.byKey(const ValueKey('opening'));
    await t.pump(const Duration(milliseconds: 850));
    await t.pump();
    await t.pump(const Duration(milliseconds: 800));
    await shot(t, '78-curtain-opening');
    await t.pump(const Duration(milliseconds: 750));
    await t.pump();
    expect(splash(), findsNothing);
    // The first time a student gets in, the dedication stays long enough to be read.
    expect(find.byType(DedicationWelcome), findsOneWidget);
    await shot(t, '79-dedication-first');
    await t.pump(const Duration(seconds: 6));
    expect(find.text('Continue'), findsNothing);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.byType(DedicationWelcome), findsOneWidget, reason: 'not before ten seconds');
    await t.pump(const Duration(seconds: 3));
    await t.pump();
    expect(find.text('Continue'), findsOneWidget);
    await t.pump(const Duration(seconds: 15));
    await settle(t);
    expect(find.byType(DedicationWelcome), findsNothing, reason: 'it leaves by itself');
    expect(find.text('Your levels'), findsOneWidget);
    await t.tap(find.text('Dedication').last);
    await settle(t);
    expect(find.byType(DedicationTab), findsOneWidget, reason: 'its tab stays');
    await end(t);
    // Never again for this student.
    await t.pumpWidget(JokerApp(backend: b, device: const Device('d', 'Phone', 1, '1.0.0')));
    await t.pump(const Duration(milliseconds: 900));
    await t.pump(const Duration(milliseconds: 1600));
    await settle(t);
    expect(find.byType(DedicationWelcome), findsNothing);
    expect(find.text('Your levels'), findsOneWidget);
    await end(t);
    // Someone else on this phone sees it, and may go on with the button.
    final other = FakeBackend()..state = 'active'..name = 'Mona Adel Ali'..role = 'student';
    await t.pumpWidget(JokerApp(backend: other, device: const Device('d', 'Phone', 1, '1.0.0')));
    await t.pump(const Duration(milliseconds: 900));
    await t.pump(const Duration(milliseconds: 1600));
    await t.pump(const Duration(seconds: 11));
    await t.pump();
    await t.tap(find.text('Continue'));
    await settle(t);
    expect(find.byType(DedicationWelcome), findsNothing);
    await end(t);

    // Without internet nothing is ready; the curtain still opens, so the app can say why.
    stageReady.value = false;
    await t.pumpWidget(MaterialApp(home: OpeningCurtain(key: UniqueKey(), child: const Placeholder())));
    await t.pump(const Duration(milliseconds: 3900));
    expect(splash(), findsOneWidget);
    await t.pump(const Duration(milliseconds: 200));
    await t.pump(const Duration(milliseconds: 1600));
    await t.pump();
    expect(splash(), findsNothing);
  });

  test('the app hides any words an admin writes, in three directions', () {
    const lists = [
      ['cat', 'dog', 'sun'],
      ['go', 'am', 'is', 'we', 'was', 'saw', 'level', 'hello', 'class'],
      ['hunt', 'hunter', 'ice-cream', "don't", 'understand', 'communicate', 'conversation'],
      ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday', 'January', 'February', 'March', 'April', 'August', 'September', 'October', 'November', 'December', 'week', 'month', 'year', 'today'],
      ['Afraid', 'Agree', 'Angry', 'Arrive', 'Attack', 'Bottom', 'Clever', 'Cruel', 'Finally', 'Hide', 'Hunt', 'Lot', 'Middle', 'Pleased', 'Promise'],
    ];
    for (final words in lists) {
      for (var seed = 0; seed < 25; seed++) {
        final watch = Stopwatch()..start(), p = makePuzzle(words, Random(seed));
        expect(p, isNotNull, reason: '$words $seed');
        expect(watch.elapsedMilliseconds, lessThan(3000));
        expect(p!.words, words);
        expect({for (final r in p.rows) r.length}.length, 1);
        expect(p.rows.join(), matches(r'^[A-Z]+$'));
        final ways = {'across': 0, 'down': 0, 'diagonal': 0};
        for (final w in words) {
          final all = wordPlaces(p.rows, lettersOf(w)).toList();
          expect(all, isNotEmpty, reason: '$w is there');
          // A word inside another, or the same from both ends, is there more than once.
          final back = lettersOf(w).split('').reversed.join();
          if (!words.any((o) => o != w && (lettersOf(o).contains(lettersOf(w)) || lettersOf(o).contains(back))) && back != lettersOf(w)) expect(all.length, 1, reason: '$w once in ${p.rows}');
          // Not the one inside a longer word, if there is another.
          final longer = [for (final o in words) if (lettersOf(o).length > lettersOf(w).length) for (final c in wordPlaces(p.rows, lettersOf(o))) c.toSet()];
          final one = all.firstWhere((c) => !longer.any((o) => o.containsAll(c)), orElse: () => all.first), a = one.first, b = one.last, way = a.y == b.y ? 'across' : a.x == b.x ? 'down' : 'diagonal';
          ways[way] = ways[way]! + 1;
        }
        for (final n in ways.values) {
          expect(n, greaterThanOrEqualTo(words.length ~/ 3 - 1 < 1 ? 1 : words.length ~/ 3 - 1), reason: '$ways $words');
        }
        // Kept and read again as the same puzzle.
        final again = Puzzle.of(jsonDecode(jsonEncode({'rows': p.rows, 'words': p.words})) as Map);
        expect((again.rows.join(), again.words.join()), (p.rows.join(), p.words.join()));
      }
    }
    expect(makePuzzle([for (var i = 0; i < 20; i++) String.fromCharCodes([for (var k = 0; k < 12; k++) 65 + (i * 7 + k * 5) % 26])], Random(1)), null, reason: 'too much for one page');
  });

  test('Joker Rush asks every word once, with no pattern in the languages', () async {
    final words = [for (var i = 0; i < 12; i++) (en: 'w$i', ar: 'م$i')], random = Random(7);
    var same = 0, arabic = 0;
    final orders = <String>{}, first = <String>{};
    for (var n = 0; n < 500; n++) {
      final round = rushRound(words, random);
      expect({for (final (w, _) in round) w.en}.length, 12);
      orders.add([for (final (w, _) in round) w.en].join());
      first.add([for (final (_, a) in round) a ? 'a' : 'e'].join());
      arabic += round.where((r) => r.$2).length;
      for (var i = 1; i < 12; i++) { if (round[i].$2 == round[i - 1].$2) same++; }
    }
    expect(orders.length, 500);
    expect(first.length, greaterThan(400));
    expect(arabic / 6000, inInclusiveRange(.46, .54), reason: 'both as often');
    expect(same / 5500, inInclusiveRange(.46, .54), reason: 'the last language says nothing about the next');
  });

  testWidgets('every word of Joker Rush has its turn before any comes again', (t) async {
    final kept = <String, List<String>>{}, oldLoad = loadSingers, oldSave = saveSingers;
    loadSingers = (id) async => kept[id];
    saveSingers = (id, words) async => kept[id] = words;
    addTearDown(() { loadSingers = oldLoad; saveSingers = oldSave; });
    var words = [for (var i = 0; i < 9; i++) (en: 'W$i', ar: 'معنى$i')];
    final seen = <String>[];
    // Opens the page, sees up to [n] words, and leaves in the middle of the next question.
    Future<void> play(int n, String button, {String id = 'a', int seed = 1}) async {
      await t.pumpWidget(MaterialApp(home: RushScreen(words, key: UniqueKey(), id: id, random: Random(seed))));
      await t.pump();
      await t.tap(find.text(button));
      await t.pump();
      for (var i = 0; i < n; i++) {
        await t.tap(find.byTooltip('Show the answer'));
        await t.pump();
        await t.pump(const Duration(milliseconds: 400));
        seen.add(words.singleWhere((w) => find.text(w.en).evaluate().isNotEmpty && find.text(w.ar).evaluate().isNotEmpty).en);
        await t.tap(find.byTooltip('Next question'));
        await t.pump();
      }
    }
    await play(4, 'Start');
    await play(3, 'Go on', seed: 2);
    expect(find.textContaining('9'), findsNothing, reason: 'nobody is told how many');
    expect(seen.toSet().length, 7);
    // Another student on this phone has their own turn.
    final mine = [...seen];
    seen.clear();
    await play(9, 'Start', id: 'b');
    expect(seen.toSet().length, 9);
    seen..clear()..addAll(mine);
    // A word the admin adds is still to come.
    words = [...words, (en: 'New', ar: 'جديد')];
    await play(3, 'Go on', seed: 3);
    expect(seen.toSet().length, 10);
    expect(find.text('You went through all the cards.'), findsOneWidget);
    // Then all of them again.
    seen.clear();
    await play(10, 'Start', seed: 4);
    expect(seen.toSet().length, 10);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('the cards of Joker Rush fit a small phone with large letters and long words', (t) async {
    final oldLoad = loadSingers, oldSave = saveSingers;
    loadSingers = (_) async => ['x'];
    saveSingers = (_, _) async {};
    addTearDown(() { loadSingers = oldLoad; saveSingers = oldSave; });
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    t.view..physicalSize = const Size(640, 1136)..devicePixelRatio = 2;
    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    const words = [(en: 'X', ar: 'س'), (en: 'To take something into consideration', ar: 'أن تأخذ شيئا ما في الاعتبار قبل القرار')];
    await t.pumpWidget(MaterialApp(theme: jokerTheme(), home: RushScreen(words, id: 'a', random: Random(1))));
    await settle(t);
    await t.ensureVisible(find.text('Go on'));
    expect(t.takeException(), null);
    await shot(t, '90-rush-small-ready');
    await t.tap(find.text('Go on'));
    await settle(t);
    expect(t.takeException(), null);
    await shot(t, '90-rush-small-question');
    await t.tap(find.byTooltip('Show the answer'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 150));
    await shot(t, '90-rush-turning');
    await t.pump(const Duration(milliseconds: 400));
    expect(t.takeException(), null);
    await shot(t, '90-rush-small-answer');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Joker Rush lays ten cards on the table, and ten more when they are gone', (t) async {
    final oldLoad = loadSingers, oldSave = saveSingers;
    loadSingers = (_) async => null;
    saveSingers = (_, _) async {};
    addTearDown(() { loadSingers = oldLoad; saveSingers = oldSave; });
    addTearDown(t.view.reset);
    t.view..physicalSize = const Size(780, 1688)..devicePixelRatio = 2;
    final words = [for (var i = 0; i < 23; i++) (en: 'Word', ar: 'كلمة')].indexed.map((w) => (en: '${w.$2.en}${String.fromCharCode(97 + w.$1)}', ar: '${w.$2.ar} ${w.$1}')).toList();
    await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: jokerTheme(), home: RushScreen(words, id: 'a', random: Random(5))));
    await settle(t);
    await t.tap(find.text('Start'));
    await settle(t);
    int under() => find.byWidgetPredicate((w) => '${w.runtimeType}' == '_CardBack').evaluate().length;
    final piles = <int>[];
    for (var i = 0; i < 23; i++) {
      piles.add(under());
      expect(find.textContaining('23'), findsNothing);
      if (i == 0 || i == 6 || i == 9) await shot(t, '91-pile-$i');
      await t.tap(find.byTooltip('Show the answer'));
      await settle(t);
      if (i == 3) await shot(t, '91-pile-answer');
      await t.tap(find.byTooltip('Next question'));
      if (i == 9) {
        await t.pump();
        await t.pump(const Duration(milliseconds: 200));
        await shot(t, '91-pile-new');
      }
      await settle(t);
    }
    expect(piles, [9, 8, 7, 6, 5, 4, 3, 2, 1, 0, 9, 8, 7, 6, 5, 4, 3, 2, 1, 0, 2, 1, 0]);
    expect(find.text('Well done!'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('a word they did not know comes back, and is hard until they know it twice', (t) async {
    final kept = <String, List<String>>{}, oldLoad = loadSingers, oldSave = saveSingers;
    loadSingers = (id) async => kept[id];
    saveSingers = (id, words) async => kept[id] = words;
    final heard = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('joker/device'), (c) async {
      if (c.method == 'play' || c.method == 'say') heard.add('${c.arguments}');
      return c.method == 'say' ? true : null;
    });
    addTearDown(() {
      loadSingers = oldLoad;
      saveSingers = oldSave;
      soundsOn.value = true;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('joker/device'), null);
    });
    addTearDown(t.view.reset);
    t.view..physicalSize = const Size(780, 1688)..devicePixelRatio = 2;
    final words = [for (var i = 0; i < 14; i++) (en: 'Word${String.fromCharCode(97 + i)}', ar: 'كلمة $i')];
    Future<void> open(Widget page) async {
      await t.pumpWidget(MaterialApp(key: UniqueKey(), debugShowCheckedModeBanner: false, theme: jokerTheme(), home: page));
      await settle(t);
    }
    // Answers every card; gives the words in the order they came.
    Future<List<String>> play(bool Function(String) knows) async {
      final came = <String>[];
      while (find.byTooltip('Show the answer').evaluate().isNotEmpty) {
        heard.clear();
        await t.tap(find.byTooltip('Show the answer'));
        await settle(t);
        final hear = t.widget<HearButton>(find.byType(HearButton)).word;
        came.add(hear);
        expect(heard.first, 'flip');
        if (came.length == 1) await shot(t, '92-hard-answer');
        final knew = knows(hear);
        await t.tap(find.text(knew ? 'I knew it' : 'Not yet'));
        await settle(t);
        expect(heard, contains(knew ? 'yes' : 'no'));
      }
      return came;
    }

    await open(RushScreen(words, id: 'a', user: 'u', from: '1-2', random: Random(3)));
    expect(find.text('My hard words'), findsNothing);
    await t.tap(find.text('Start'));
    await settle(t);
    expect(heard, contains('deal'));
    var missed = {'Wordc': 1, 'Wordf': 2};
    var came = await play((w) => (missed[w] = (missed[w] ?? 0) - 1) < 0);
    expect(came.toSet().length, 14, reason: 'every word still has its turn');
    expect([came.where((w) => w == 'Wordc').length, came.where((w) => w == 'Wordf').length, came.length], [2, 3, 17]);
    final [first, second] = [for (final (i, w) in came.indexed) if (w == 'Wordc') i];
    expect(second - first >= 5 || second == came.length - 1, true, reason: 'not straight again');
    // Known once after it was missed: still hard.
    expect({for (final l in kept['hard-u']!) l.split('\t').first}, {'Wordc', 'Wordf'});
    await shot(t, '92-hard-end');
    await t.tap(find.text('My hard words'));
    await settle(t);
    expect(find.text('Your hard words'), findsOneWidget);
    await shot(t, '92-hard-ready');
    await t.tap(find.text('Start'));
    await settle(t);
    missed = {'Wordf': 1};
    came = await play((w) => (missed[w] = (missed[w] ?? 0) - 1) < 0);
    expect([came.where((w) => w == 'Wordc').length, came.where((w) => w == 'Wordf').length], [1, 2]);
    expect({for (final l in kept['hard-u']!) l.split('\t').first}, {'Wordf'}, reason: 'c was known twice');
    expect(find.textContaining('Some still need practice'), findsOneWidget);
    await t.tap(find.text('Play again'));
    await settle(t);
    expect(await play((_) => true), ['Wordf']);
    expect(kept['hard-u'], isEmpty);
    expect(find.text('You know all of them now.'), findsOneWidget);
    expect(find.text('Play again'), findsNothing);
    // Without an answer nothing is written down, and with the sounds off nothing is heard, except a word that is asked for.
    await open(RushScreen(words, id: 'b', user: 'u', from: '1-2', random: Random(3)));
    await t.tap(find.byTooltip('Turn sounds off'));
    heard.clear();
    await t.tap(find.text('Start'));
    await settle(t);
    await t.pump(const Duration(seconds: 3));
    await t.pump(const Duration(milliseconds: 500));
    await t.pump(const Duration(seconds: 4));
    await settle(t);
    expect(heard, isEmpty);
    expect(kept['hard-u'], isEmpty);
    await t.tap(find.byTooltip('Show the answer'));
    await settle(t);
    await t.tap(find.byType(HearButton));
    await settle(t);
    expect(heard, hasLength(1));
    // On the first page: the words of all lectures.
    soundsOn.value = true;
    kept['hard-student'] = ['Dog\tكلب\t1-2\t0', 'Cat\tقطة\t2-1\t1'];
    final b = FakeBackend()..role = 'student';
    if (b.userId != null) kept['hard-${b.userId}'] = kept['hard-student']!;
    await open(HomeScreen(name: 'Omar Ahmed Ali', levels: levelsOf(null), open: const {1}, api: b, points: const {}, studentNo: 1000, onSignOut: () {}));
    await shot(t, '92-hard-home');
    await t.tap(find.text('My hard words'));
    await settle(t);
    await t.tap(find.text('Start'));
    await settle(t);
    expect((await play((_) => true)).toSet(), {'Dog', 'Cat'});
    await t.pageBack();
    await settle(t);
    expect(find.text('My hard words'), findsOneWidget, reason: 'Dog is known only once');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  });

  test('words are read however they were typed or pasted', () {
    List<String> read(String s) => [for (final w in readRush(s).$1) '${w.en}|${w.ar}'];
    expect(read('Dog = كلب'), ['Dog|كلب']);
    expect(read('dog كلب\ncat: قطة\nbig house\tبيت كبير'), ['Dog|كلب', 'Cat|قطة', 'Big house|بيت كبير']);
    expect(read('dog = كلب, cat = قطة، bird طائر'), ['Dog|كلب', 'Cat|قطة', 'Bird|طائر']);
    expect(read('1- ice-cream - آيس كريم\n2) house = بيت، منزل'), ['Ice-cream|آيس كريم', 'House|بيت، منزل']);
    expect(read('كلب = dog\nقطة cat'), ['Dog|كلب', 'Cat|قطة']);
    expect(read('dog, get up'), ['Dog|', 'Get up|']);
    expect(read("don't = لا تفعل"), ["Don't|لا تفعل"]);
    expect(readRush('\n قلم \n').$2, ['قلم']);
  });

  test('a word stays only in the first lecture that has it, in all levels', () async {
    final b = FakeBackend()..role = 'admin';
    b.course = withLectures(withLectures(defaultCourse(), 1, 3), 2, 2);
    // Level 2 is before level 1 on the server's list; the course decides.
    Future<void> write(int level, int lecture, String words) async {
      final all = [for (final w in words.split(' ')) {'en': w, 'ar': 'معنى'}];
      await b.call('admin_save_scene', {'p_level': level, 'p_lecture': lecture, 'p_kind': 'rush', 'p_id': 'page', 'p_scene': {'words': all, 'all': all, 'made': 1}});
      await tidyRush(b);
    }
    String has(int level, int lecture) => [for (final w in b.lectures['$level $lecture']!['rush']['page']['words'] as List) w['en']].join(' ');
    await write(2, 1, 'dog fish Sun');
    await write(1, 1, 'Dog Cat');
    await write(1, 2, 'cat Bird');
    await write(1, 3, 'DOG bird Lion');
    await write(2, 2, 'lion sun Moon');
    expect([has(1, 1), has(1, 2), has(1, 3), has(2, 1), has(2, 2)], ['Dog Cat', 'Bird', 'Lion', 'fish Sun', 'Moon']);
    // An old lecture changes: the ones after it follow.
    await write(1, 1, 'Dog Cat Moon');
    expect(has(2, 2), '');
    // A word that is gone from the first comes back in the next that had it.
    await write(1, 1, 'Fish');
    expect([has(1, 2), has(1, 3), has(2, 1), has(2, 2)], ['cat Bird', 'DOG Lion', 'Sun', 'Moon']);
    // Level 1 is deleted, then back.
    final course = b.course!;
    b.course = withoutLevel(course, 1, DateTime.now());
    await tidyRush(b);
    expect([has(2, 1), has(2, 2)], ['dog fish Sun', 'lion Moon']);
    b.course = withLevelBack(b.course!, 1);
    await tidyRush(b);
    expect([has(2, 1), has(2, 2)], ['Sun', 'Moon']);
    expect(await tidyRush(b), 0, reason: 'nothing left to do');
  });

  testWidgets('a student plays Joker Rush without internet in a lecture never opened', (t) async {
    final oldLoad = loadSingers, oldSave = saveSingers;
    loadSingers = (_) async => null;
    saveSingers = (_, _) async {};
    addTearDown(() { loadSingers = oldLoad; saveSingers = oldSave; });
    final b = _Net()..role = 'student'..state = 'active'..name = 'Ahmed Samir Ali'..levels = [1, 2];
    b.course = withLectures(withLectures(withLectures(defaultCourse(), 1, 2), 2, 1), 3, 1);
    final words = [{'en': 'Dog', 'ar': 'كلب'}];
    for (final k in ['1 1', '1 2', '2 1', '3 1']) { b.lectures[k] = {'rush': {'page': {'words': words, 'all': words, 'made': 1}}}; }
    String? disk;
    OfflineBackend app() => OfflineBackend(b, probe: () async => b.up, read: () async => disk, write: (s) async => disk = s);
    await start(t, app());
    await settle(t);
    expect(b.calls.where((c) => c == 'lecture').length, 3, reason: 'only the open levels');
    await t.pump(const Duration(seconds: 50));
    await settle(t);
    expect(b.calls.where((c) => c == 'lecture').length, 3, reason: 'not again and again');
    await end(t);
    b.up = false;
    await start(t, app());
    await t.tap(find.text('Roots'));
    await settle(t);
    await t.scrollUntilVisible(find.text('Lecture 2'), 100, scrollable: find.descendant(of: find.byType(LevelScreen), matching: find.byType(Scrollable)).first);
    await t.tap(find.text('Lecture 2'));
    await settle(t);
    await t.ensureVisible(find.text('Joker Rush'));
    await t.tap(find.text('Joker Rush'));
    await settle(t);
    await t.tap(find.text('Start'));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Dog').evaluate().length + find.text('كلب').evaluate().length, 1);
    for (var i = 0; i < 50; i++) {
      await t.pump(const Duration(milliseconds: 160));
    }
    expect(find.text('You went through all the cards.'), findsOneWidget);
    await end(t);
  });

  testWidgets('without internet an admin adds words, and they are compared as well', (t) async {
    final b = _Net()..role = 'admin';
    b.course = withLectures(defaultCourse(), 1, 2);
    final app = OfflineBackend(b, probe: () async => b.up, read: () async => null, write: (_) async {});
    Future<void> write(int lecture, List<String> words) async {
      final all = [for (final w in words) {'en': w, 'ar': 'معنى'}];
      await app.call('admin_save_scene', {'p_level': 1, 'p_lecture': lecture, 'p_kind': 'rush', 'p_id': 'page', 'p_scene': {'words': all, 'all': all, 'made': 1}});
      await tidyRush(app);
    }
    await write(2, ['Dog', 'Sun']);
    b.up = false;
    await write(1, ['Dog']);
    expect((await allRush(app)).map((l) => rushWords(l.page).length), [1, 1]);
    expect((b.lectures['1 2']!['rush']['page']['words'] as List).length, 2, reason: 'not sent yet');
    b.up = true;
    await t.pump(const Duration(seconds: 20));
    await settle(t);
    expect((b.lectures['1 2']!['rush']['page']['words'] as List).single['en'], 'Sun');
    app.close();
  });

  testWidgets('an admin writes the words of Joker Rush, a student practices them', (t) async {
    final oldLoad = loadSingers, oldSave = saveSingers;
    loadSingers = (_) async => null;
    saveSingers = (_, _) async {};
    addTearDown(() { loadSingers = oldLoad; saveSingers = oldSave; });
    addTearDown(t.view.reset);
    t.view
      ..physicalSize = const Size(780, 1688)
      ..devicePixelRatio = 2;
    final b = FakeBackend()..role = 'admin', level = levelsOf(null).first;
    b.course = withLectures(defaultCourse(), 1, 2);
    Future<void> open(bool edit) async {
      await t.pumpWidget(MaterialApp(key: UniqueKey(), theme: jokerTheme(), home: LessonScreen(b, level, 2, edit: edit)));
      await settle(t);
      await t.ensureVisible(find.text('Joker Rush'));
      if (!edit) await shot(t, '83-lecture-five');
      await t.tap(find.text('Joker Rush'));
      await settle(t);
    }
    await open(false);
    expect(find.text('Nothing here yet.'), findsOneWidget);
    // Lecture 1 has a word already.
    b.lectures['1 1'] = {'rush': {'page': {'words': [{'en': 'Cat', 'ar': 'قطة'}], 'all': [{'en': 'Cat', 'ar': 'قطة'}], 'made': 1}}};
    await open(true);
    await t.tap(find.text('Add words'));
    await settle(t);
    await t.enterText(find.byType(TextField).first, 'dog = كلب\nTeacher مدرس\n1. good morning - صباح الخير\nقلم\nCAT = قط\nblorb\nDOG = جرو\nجنينة garden');
    await t.tap(find.text('Add to the list'));
    await settle(t);
    expect(find.text('Write each word in English with its meaning in Arabic.'), findsOneWidget);
    expect(t.widget<TextField>(find.byType(TextField).first).controller!.text, 'قلم');
    expect(find.text('5 words'), findsOneWidget, reason: 'dog once, and no cat');
    await t.enterText(find.byType(TextField).first, '');
    await t.tap(find.text('Save for students'));
    await settle(t);
    expect(find.text('Write the meaning of “Blorb” in Arabic.'), findsOneWidget);
    expect(b.lectures['1 2'], null);
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(t);
    await shot(t, '84-rush-editor');
    await t.tap(find.byTooltip('Remove Blorb'));
    await settle(t);
    await t.scrollUntilVisible(find.text('Lecture 1'), 100, scrollable: find.byType(Scrollable).first);
    expect(find.text('Taken out: 1 word'), findsOneWidget);
    await shot(t, '89-rush-taken-out');
    await t.tap(find.text('Save for students'));
    await settle(t);
    final page = b.lectures['1 2']!['rush']['page'] as Map;
    expect(page['words'], [{'en': 'Dog', 'ar': 'كلب'}, {'en': 'Teacher', 'ar': 'مدرس'}, {'en': 'Good morning', 'ar': 'صباح الخير'}, {'en': 'Garden', 'ar': 'جنينة'}]);
    // The admin can run it as well.
    expect(find.byTooltip('Edit the words'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);

    await open(false);
    expect(find.byTooltip('Edit the words'), findsNothing);
    await shot(t, '85-rush-ready');
    await t.tap(find.text('Start'));
    await t.pump();
    final english = {for (final w in page['words'] as List) w['en']: w['ar']}, back = {for (final e in english.entries) e.value: e.key};
    final asked = <String>{}, taken = <String>{};
    for (var i = 1; i <= 4; i++) {
      final inArabic = find.text('ما معنى').evaluate().isNotEmpty;
      expect(find.text('What is the meaning of'), inArabic ? findsNothing : findsOneWidget);
      final from = inArabic ? back : english, word = from.keys.singleWhere((w) => find.text('$w').evaluate().isNotEmpty);
      asked.add(inArabic ? '${from[word]}' : '$word');
      await t.pump(const Duration(milliseconds: 1500));
      expect(find.text('2'), findsOneWidget);
      if (taken.add('ask $inArabic')) await shot(t, inArabic ? '86-rush-arabic' : '86-rush-english');
      expect(find.text('${from[word]}'), findsNothing, reason: 'not yet');
      if (i == 2) {
        // A pause holds the time.
        await t.tap(find.byTooltip('Pause'));
        await t.pump(const Duration(seconds: 20));
        expect(find.text('2'), findsOneWidget);
        await t.tap(find.byTooltip('Go on'));
        await t.pump();
      }
      await t.pump(const Duration(milliseconds: 1550));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('${from[word]}'), findsOneWidget, reason: 'the answer comes by itself');
      if (taken.add('answer')) await shot(t, '87-rush-answer');
      await t.pump(const Duration(milliseconds: 3700));
      await t.pump();
    }
    expect(asked.length, 4);
    await settle(t);
    expect(find.text('You went through all the cards.'), findsOneWidget);
    await shot(t, '88-rush-done');
    await t.tap(find.text('Play again'));
    await t.pump();
    await t.tap(find.byTooltip('Show the answer'));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byTooltip('Next question'), findsOneWidget);
    // Closed in the middle: nothing goes on.
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('an admin writes words in any lecture, a student plays the puzzle', (t) async {
    final kept = <String, List<int>>{}, oldLoad = loadParts, oldSave = saveParts;
    loadParts = (id) async => kept[id];
    saveParts = (id, all) async => kept[id] = all;
    addTearDown(() { loadParts = oldLoad; saveParts = oldSave; });
    addTearDown(t.view.reset);
    t.view
      ..physicalSize = const Size(780, 1688)
      ..devicePixelRatio = 2;
    final b = FakeBackend()..role = 'admin', level = levelsOf(null).first;
    b.course = withLectures(defaultCourse(), 1, 2);
    Future<void> open(int lecture, bool edit) async {
      await t.pumpWidget(MaterialApp(key: UniqueKey(), theme: jokerTheme(), home: LessonScreen(b, level, lecture, edit: edit)));
      await settle(t);
      await t.scrollUntilVisible(find.text('Puzzle'), 100);
      await t.tap(find.text('Puzzle'));
      await settle(t);
    }
    await open(2, false);
    expect(find.text('Nothing here yet.'), findsOneWidget);
    expect(find.text('Make a puzzle'), findsNothing);
    await open(2, true);
    await t.tap(find.text('Make a puzzle'));
    await settle(t);
    await t.enterText(find.byType(TextField), 'cat, dog');
    await t.tap(find.text('Save for students'));
    await settle(t);
    expect(find.text('Write at least 3 words.'), findsOneWidget);
    expect(b.lectures, isEmpty);
    await t.enterText(find.byType(TextField), 'Dog school,teacher قلم window hunt pencil garden kitchen');
    await t.tap(find.text('Add'));
    await settle(t);
    expect(find.text('Use English letters only.'), findsOneWidget);
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, 'قلم', reason: 'the others are taken');
    expect(find.textContaining('9 words'), findsOneWidget, reason: 'dog once');
    await t.enterText(find.byType(TextField), '');
    await t.tap(find.byTooltip('Remove Cat'));
    await settle(t);
    await t.tap(find.text('Mix again'));
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(t);
    await shot(t, '75-puzzle-editor');
    await t.tap(find.text('Save for students'));
    await settle(t);
    final page = b.lectures['1 2']!['puzzle']['page'] as Map;
    expect(page['words'], ['Dog', 'School', 'Teacher', 'Window', 'Hunt', 'Pencil', 'Garden', 'Kitchen']);
    expect(find.byTooltip('Edit the puzzle'), findsOneWidget);
    // A student plays it.
    await open(2, false);
    expect(find.byTooltip('Edit the puzzle'), findsNothing);
    final rows = (page['rows'] as List).cast<String>(), grid = find.bySemanticsLabel(RegExp('^Letters'));
    Offset at(Cell c) {
      final r = t.getRect(grid);
      return r.topLeft + Offset((c.x + .5) * r.width / rows.first.length, (c.y + .5) * r.height / rows.length);
    }
    for (final w in page['words'] as List) {
      final cells = wordPlaces(rows, lettersOf('$w')).single;
      final g = await t.startGesture(at(cells.first));
      await g.moveTo(at(cells.last));
      await t.pump();
      if (w == 'Kitchen') await shot(t, '76-puzzle-own');
      await g.up();
      await settle(t);
    }
    await t.pump(const Duration(seconds: 1));
    await settle(t);
    expect(find.text('You found all 8 words.'), findsOneWidget);
    // The book's puzzle can be changed as well, and comes back when that is removed.
    await open(1, true);
    expect(find.text('Afraid'), findsOneWidget);
    await t.tap(find.byTooltip('Edit the puzzle'));
    await settle(t);
    expect(find.byTooltip('Remove the puzzle'), findsNothing);
    await t.tap(find.byTooltip('Remove Afraid'));
    await settle(t);
    // Leaving asks first.
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.text('Leave without saving?'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await settle(t);
    await t.tap(find.text('Save for students'));
    await settle(t);
    expect(find.text('Afraid'), findsNothing);
    await t.tap(find.byTooltip('Edit the puzzle'));
    await settle(t);
    await t.tap(find.byTooltip('Remove the puzzle'));
    await settle(t);
    await t.tap(find.text('Remove'));
    await settle(t);
    expect(find.text('Afraid'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(minutes: 1));
  });

  test('a deleted level can come back for 30 days', () {
    final start = DateTime(2026, 1, 1, 12);
    DateTime day(num d) => start.add(Duration(minutes: (d * 1440).round()));
    var c = withoutLevel(withoutLevel(defaultCourse(), 3, start), 12, day(5));
    expect([for (final l in deletedLevels(c, day(5))) (l['id'], daysLeft(l, day(5)))], [(12, 30), (3, 25)]);
    expect(deletedLevels(c, day(29.9)), hasLength(2));
    expect([for (final l in deletedLevels(c, day(30))) l['id']], [12], reason: '30 days are over');
    // Other changes keep them; the next deletion drops those too old.
    expect(withLectures(withGoals(c), 1, 4)['deleted'], hasLength(2));
    expect([for (final l in withoutLevel(c, 1, day(31))['deleted']) l['id']], [12, 1]);
    // Back in its place, or last when the list is shorter now; twice does nothing more.
    c = withLevelBack(withLevelBack(c, 3), 3);
    expect([for (final l in levelsOf(c)) l.id], [for (var i = 1; i < 12; i++) i]);
    expect([for (final l in levelsOf(withLevelBack({...c, 'items': (c['items'] as List).take(2).toList()}, 12))) l.id], [1, 2, 12]);
    expect(deletedLevels(defaultCourse(), start), isEmpty);
    // A student who passed level 1 and is in 2 ends where they were.
    final before = withGoals({...defaultCourse(), 'items': [for (final l in defaultCourse()['items']) {...l as Map, if (l['id'] == 1) 'goal': 100}]});
    final gone = withoutLevel(before, 2, start), points = {1: 120};
    var open = moveOn({2}, (levelsOf(before), points), (levelsOf(gone), points));
    expect(open, {2, 3}, reason: 'the next level opens in its place');
    open = moveOn(open, (levelsOf(gone), points), (levelsOf(withLevelBack(gone, 2)), points));
    expect(open, containsAll({2}));
  });

  test('points in one level open the next', () {
    final c = defaultCourse();
    c['items'][0]['goal'] = 100;
    c['items'][1]['goal'] = 50;
    c['items'][11]['goal'] = 1;
    final l = levelsOf(c);
    Set<int> move(Set<int> open, Map<int, num> before, Map<int, num> after, [List<Level>? then]) => moveOn(open, (l, before), (then ?? l, after));
    expect(move({1}, {}, {1: 99.5}), {1});
    expect(move({1}, {1: 99}, {1: 100}), {2}, reason: 'the level closes behind them');
    expect(move({1}, {1: 100}, {1: 120}), {1}, reason: 'opened again by an admin: stays');
    expect(move({2}, {1: 100}, {1: 90}), {1, 2}, reason: 'a corrected grade gives the level back');
    expect(move({3}, {3: 0}, {3: 900}), {3}, reason: 'no goal');
    expect(move({12}, {}, {12: 5}), {12}, reason: 'nothing comes after the last');
    final fewer = levelsOf({...c, 'items': [for (final x in c['items'] as List) if (x['id'] != 2) x]});
    expect(move({2}, {1: 100}, {1: 100}, fewer), {2, 3}, reason: 'their level was deleted: the one after it opens');
    final old = defaultCourse()..['items'][1]['need'] = 70;
    expect(levelsOf(withGoals(old)).first.goal, 70, reason: 'set in version 1.0.11');
    expect(withGoals(old)['items'][1].containsKey('need'), false);
    expect(pointsIn({'1': {'grades': {'exam': 40, 'buzz': 5.5}}, '2': {'notes': {'exam': 'x'}}, '3': {'grades': {'extra': 4}}}), 49.5);
  });

  test('a new build is seen at once, not after the 5 minutes GitHub keeps old files', () async {
    final sha = 'ab' * 20, other = 'cd' * 20;
    MockClient github({bool refs = true}) => MockClient((r) async {
      if (r.url.host == 'github.com') {
        return refs ? http.Response('001e# service=git-upload-pack\n0000015b$other HEAD\n003d$sha refs/heads/apk\n003e$other refs/heads/main\n0000', 200) : http.Response('', 503);
      }
      return http.Response(r.url.path.contains(sha) ? '{"version_code": 11}' : '{"version_code": 10}', 200);
    });
    expect((await latestBuild(github()))!['version_code'], 11);
    expect((await latestBuild(github(refs: false)))!['version_code'], 10, reason: 'falls back');
  });

  testWidgets('a new version shows up while the app is open', (t) async {
    final b = _Live()..state = 'active'..name = 'Ahmed Samir Ali'..role = 'student';
    await start(t, b);
    b.update = {'version_code': 2, 'version_name': '1.1.0', 'notes': '', 'mandatory': false};
    await t.pump(const Duration(minutes: 2, seconds: 1));
    await settle(t);
    expect(find.text('Version 1.1.0 is ready'), findsOneWidget);
    await end(t);
  });

  test('which update is offered', () {
    Map<String, dynamic> v(int c, [bool? m]) => {'version_code': c, 'mandatory': ?m};
    expect(pickUpdate(3, [], v(3)), isNull);
    expect(pickUpdate(3, [], null), isNull);
    expect(pickUpdate(3, [], v(4)), {'version_code': 4, 'mandatory': false}, reason: 'uploaded = optional for everyone');
    expect(pickUpdate(3, [v(4, true)], v(4))!['mandatory'], true);
    expect(pickUpdate(3, [v(4, true)], v(5)), {'version_code': 5, 'mandatory': true});
    expect(pickUpdate(4, [v(4, true)], v(5))!['mandatory'], false);
    expect(pickUpdate(3, [v(4, true)], null)!['mandatory'], true, reason: 'still required when GitHub is down');
  });

  test('digits and phone numbers', () {
    expect(latinDigits('\u0661\u0662\u0663\u06F4'), '1234');
    expect(whatsappNumber('01012345678'), '201012345678');
    expect(whatsappNumber('+966 50 123 4567'), '966501234567');
    expect(whatsappNumber('00201012345678'), '201012345678');
  });
}
