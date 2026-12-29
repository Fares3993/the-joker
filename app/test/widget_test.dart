import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:the_joker/admin.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:the_joker/backend.dart';
import 'package:the_joker/builds.dart';
import 'package:the_joker/celebrate.dart';
import 'package:the_joker/course.dart';
import 'package:the_joker/level.dart';
import 'package:the_joker/main.dart';
import 'package:the_joker/offline.dart';
import 'package:the_joker/performance.dart';
import 'package:the_joker/student.dart';
import 'package:the_joker/theme.dart';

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

const _ranking = [
  {'user_id': 'a', 'name': 'Sara Mostafa Nabil', 'student_no': 1001, 'points': 80},
  {'user_id': 'b', 'name': 'Omar Khaled Hassan', 'student_no': 1002, 'points': 80},
  {'user_id': 'student', 'name': 'Ahmed Samir Ali', 'student_no': 1000, 'points': 45},
  {'user_id': 'c', 'name': 'Mona Adel Ibrahim', 'student_no': 1003, 'points': 45},
  {'user_id': 'd', 'name': 'Youssef Tarek Amin', 'student_no': 1004, 'points': 45},
  {'user_id': 'e', 'name': 'Laila Hany Fouad', 'student_no': 1005, 'points': 30.5},
  {'user_id': 'f', 'name': 'Karim Adel Salah', 'student_no': 1006, 'points': 12},
];

void main() {
  setUp(() {
    screenshots.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('joker/device'), (c) async {
      if (c.method == 'screenshots') screenshots.add(c.arguments);
      return null;
    });
  });

  setUpAll(() async {
    Future<ByteData> file(String p) async => ByteData.sublistView(await File(p).readAsBytes());
    await (FontLoader('Cinzel')..addFont(file('assets/fonts/Cinzel.ttf'))).load();
    await (FontLoader('Plex')..addFont(file('assets/fonts/PlexVar.ttf'))).load();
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
    await t.tap(find.text('Reading'));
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
    await t.tap(find.text('Delete account'));
    await settle(t);
    await t.tap(find.text('Delete'));
    await settle(t);
    expect(find.text('Ahmed Samir Ali'), findsNothing);
    await t.tap(find.text('Sara Mostafa Nabil'));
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
    await t.tap(find.text('Delete account'));
    await settle(t);
    await t.tap(find.text('Delete'));
    await settle(t);
    expect(find.text('Ahmed Samir Ali'), findsNothing);
    await shot(t, '11-offline');
    await t.tap(find.text('Sara Mostafa Nabil'));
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
    await shot(t, '26-ranking');
    await t.tap(find.byType(BackButton));
    await settle(t);
    await t.tap(find.text('Lecture 1'));
    await settle(t);
    await shot(t, '27-lecture');
    await t.tap(find.text('Performance'));
    await settle(t);
    expect(find.text('No videos yet. Add the first one.'), findsOneWidget);
    await t.tap(find.text('Add video'));
    await settle(t);
    await t.enterText(find.byType(TextField).first, 'https://example.com/x');
    await t.tap(find.text('Add'));
    await settle(t);
    expect(find.textContaining('not a YouTube video link'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'https://youtu.be/jNQXAC9IVRw?si=abc');
    await t.enterText(find.byType(TextField).last, 'At the airport');
    await settle(t);
    await shot(t, '28-add-video');
    await t.tap(find.text('Add'));
    await settle(t);
    expect(b.lectures['1 1']!['videos'].values.single, {'title': 'At the airport', 'youtube': 'jNQXAC9IVRw'});
    await shot(t, '29-performance');
    await t.tap(find.byTooltip('Remove At the airport'));
    await settle(t);
    await t.tap(find.text('Remove'));
    await settle(t);
    expect(b.lectures['1 1']!['videos'], isEmpty);
    await t.tap(find.byType(BackButton));
    await settle(t);
    await t.tap(find.byType(BackButton));
    await settle(t);
    await t.tap(find.byType(BackButton));
    await settle(t);
    expect(find.textContaining('2 lectures'), findsOneWidget);
    await t.tap(find.byTooltip('Edit Steps'));
    await settle(t);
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
    await t.tap(find.byTooltip('Delete Roots'));
    await settle(t);
    expect(b.course!['items'], hasLength(12), reason: 'asks first');
    await t.tap(find.text('Delete'));
    await settle(t);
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
    await t.runAsync(() async {
      for (final l in levelsOf(null)) {
        await precacheImage(AssetImage(l.image), t.element(find.byType(HomeScreen)));
      }
    });
    await settle(t);
    await shot(t, '20-home-points');
    b.lectures['1 1'] = {'videos': <String, dynamic>{'5': {'title': 'At the airport', 'youtube': 'jNQXAC9IVRw'}}};
    b.course = withLectures(b.course!, 1, 1);
    await t.tap(find.text('Roots'));
    await settle(t);
    await t.tap(find.text('Lecture 1'));
    await settle(t);
    await t.tap(find.text('Performance'));
    await settle(t);
    expect(find.text('At the airport'), findsOneWidget);
    expect(find.text('Add video'), findsNothing, reason: 'only admins add videos');
    for (var i = 0; i < 3; i++) {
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
    await t.tap(find.text('Edit grades'));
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
    expect(find.text('Edit grades'), findsNothing, reason: 'the level is closed');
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
    await t.tap(find.text('Edit grades and notes'));
    await settle(t);
    await t.enterText(find.byType(TextField).at(0), '48');
    await t.enterText(find.byType(TextField).at(1), 'Excellent.');
    await settle(t);
    await shot(t, '19-admin-record-edit');
    await t.tap(find.text('Save'));
    await settle(t);
    expect(b.sheets['u1_2'], {'2': {'grades': {'exam': 48}, 'notes': {'exam': 'Excellent.'}}});
    expect(find.text('48'), findsNWidgets(2), reason: 'the grade and the total');
    await t.tap(find.byType(BackButton));
    await settle(t);
    expect(find.text('48'), findsNWidgets(3), reason: 'the grade, the lecture and the level');
    await shot(t, '25-admin-lectures');
    await end(t);
  });

  testWidgets('the record works on a small phone with large text', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final b = FakeBackend()..state = 'active'..name = 'Ahmed Samir Ali'..role = 'student';
    b.course = withLectures(defaultCourse(), 1, 1);
    b.ranks[1] = _ranking;
    await start(t, b, size: const Size(320, 568));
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
    await t.tap(find.text('Edit grades'));
    await settle(t);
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

  test('YouTube links', () {
    for (final l in ['https://youtu.be/jNQXAC9IVRw', ' https://www.youtube.com/watch?v=jNQXAC9IVRw&t=5s ', 'https://m.youtube.com/watch?app=desktop&v=jNQXAC9IVRw', 'youtube.com/shorts/jNQXAC9IVRw?feature=share', 'https://www.youtube.com/live/jNQXAC9IVRw', 'https://www.youtube.com/embed/jNQXAC9IVRw']) {
      expect(youtubeId(l), 'jNQXAC9IVRw', reason: l);
    }
    for (final l in ['', 'jNQXAC9IVRw', 'https://example.com/watch?v=jNQXAC9IVRw', 'https://youtu.be/short', 'https://www.youtube.com/@channel', 'https://youtu.be/jNQXAC9IVRwXX']) {
      expect(youtubeId(l), null, reason: l);
    }
  });

  test('videos changed without internet are kept and sent later', () async {
    final b = _Net()..role = 'admin';
    String? disk;
    final app = OfflineBackend(b, probe: () async => b.up, read: () async => disk, write: (s) async => disk = s);
    const where = {'p_level': 1, 'p_lecture': 1};
    await app.call('lecture', where);
    b.up = false;
    await app.call('admin_save_video', {...where, 'p_id': '7', 'p_title': 'A', 'p_youtube': 'jNQXAC9IVRw'});
    expect((await app.call('lecture', where))['videos']['7']['title'], 'A');
    expect(b.lectures, isEmpty);
    b.up = true;
    await Future<void>.delayed(const Duration(milliseconds: 5500));
    expect(b.lectures['1 1']!['videos']['7']['title'], 'A');
    app.close();
  });

  test('equal points share a place', () {
    List<(int, List)> of(List<num> points) => [for (final (n, who) in places([for (final p in points) {'name': '$p', 'points': p}])) (n, [for (final s in who) s['points']])];
    expect('${of([50, 80, 80, 20, 50, 50, 5])}', '${[(1, [80, 80]), (2, [50, 50, 50]), (3, [20]), (4, [5])]}');
    expect(of([]), isEmpty);
    expect([1, 2, 3, 4, 11, 12, 13, 21, 22, 111].map(placeText), ['1st place', '2nd place', '3rd place', '4th place', '11th place', '12th place', '13th place', '21st place', '22nd place', '111th place']);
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
