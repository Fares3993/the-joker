import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

import 'backend.dart';
import 'builds.dart';
import 'course.dart';

typedef _Doc = Map<String, dynamic>;

/// Firebase free plan: there is no server code, so firestore.rules enforces every limit.
/// This class only asks; whatever it asks for, the rules may refuse.
class FirebaseBackend implements Backend {
  FirebaseBackend() {
    _db.settings = const Settings(persistenceEnabled: false);
    _authSub = _auth.authStateChanges().listen((_) => _watchMe());
    _releaseSub = _onChange(_db.collection('releases').snapshots());
  }

  /// Apps Script address that e-mails the admins; empty means no e-mail.
  static const notifyUrl = String.fromEnvironment('NOTIFY_URL');
  static const _online = GetOptions(source: Source.server);

  final _db = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;
  final _changes = StreamController<void>.broadcast();
  final _random = Random.secure();
  final _mine = <StreamSubscription<void>>[];
  // ignore: unused_field, kept for the life of the app
  late final StreamSubscription<void> _authSub, _releaseSub;
  String? _ownerUid;

  DocumentReference<_Doc> _doc(String col, String id) => _db.collection(col).doc(id);
  User get _user => _auth.currentUser!;
  String get _email => _user.email!.toLowerCase();
  static final _now = FieldValue.serverTimestamp();
  static const _perUser = ['users', 'devices', 'requests', 'codes', 'attempts'];

  static bool _denied(Object e) => e is FirebaseException && e.code == 'permission-denied';

  Future<_Doc?> _get(String col, String id) async => (await _doc(col, id).get(_online)).data();

  // The first snapshot repeats what my_status just read, so only later ones count.
  StreamSubscription<void> _onChange(Stream<Object?> s) =>
      s.skip(1).listen((_) => _changes.add(null), onError: (Object _) {});

  void _watchMe() {
    for (final s in _mine) {
      s.cancel();
    }
    _mine.clear();
    _watchingGrades = false;
    if (_auth.currentUser != null) {
      _mine.addAll([
        _onChange(_doc('users', _user.uid).snapshots()),
        _onChange(_doc('requests', _user.uid).snapshots()),
        _onChange(_doc('blocks', _email).snapshots()),
        _onChange(_doc('admins', _email).snapshots()),
        _onChange(_doc('settings', 'levels').snapshots()),
      ]);
    }
    _changes.add(null);
  }

  @override
  bool get live => true;
  @override
  bool get signedIn => _auth.currentUser != null;
  @override
  String? get userId => _auth.currentUser?.uid;
  @override
  Stream<void> get authChanges => _changes.stream;

  Future<void>? _googleReady;

  @override
  Future<void> signIn() async {
    final picked = await Device.pickGoogleAccount();
    if (picked != null) {
      if (picked.isNotEmpty) await _signInWith(picked);
      return;
    }
    // No Google account on this phone, or Google wants it checked again: its longer flow handles both.
    await (_googleReady ??= GoogleSignIn.instance.initialize());
    try {
      final account = await GoogleSignIn.instance.authenticate();
      await _signInWith(account.authentication.idToken!);
    } on GoogleSignInException catch (e) {
      if (e.code != GoogleSignInExceptionCode.canceled) rethrow;
    }
  }

  Future<void> _signInWith(String idToken) => _auth.signInWithCredential(GoogleAuthProvider.credential(idToken: idToken));

  @override
  Future<void> signOut() async {
    _stopRequests();
    await _auth.signOut();
    // So the next sign-in asks which account to use.
    if (_googleReady != null) await GoogleSignIn.instance.signOut();
  }

  @override
  Future<dynamic> call(String fn, [Map<String, dynamic> p = const {}]) async {
    final uid = p['p_user_id'] as String?;
    switch (fn) {
      case 'check_update':
        return _checkUpdate(p['p_version_code']);
      case 'my_status':
        return _status(p['p_device_id'], p['p_device_name']);
      case 'register_name':
        return _register(p);
      case 'submit_otp':
        return _submit(p['p_device_id'], p['p_device_name'], p['p_code']);
      case 'admin_requests':
        return _requests();
      case 'admin_requests_stop':
        return _stopRequests();
      case 'admin_decide':
        return _decide(uid!, p['p_device_id'], p['p_approve']);
      case 'admin_users':
        final admins = await _admins(), blocked = await _ids('blocks');
        var all = await _db.collection('users').orderBy('full_name').get(_online);
        // Students who joined before there were numbers, or whose number failed at approval.
        final missing = [for (final d in all.docs) if (d.data()['activated_at'] != null && d.data()['student_no'] == null && !admins.contains(d['email']) && d['email'] != _ownerEmail) d]
          ..sort((a, b) => (a['activated_at'] as Timestamp).compareTo(b['activated_at']));
        if (missing.isNotEmpty) {
          for (final d in missing) {
            if (!await _giveNumber(d.id)) break;
          }
          all = await _db.collection('users').orderBy('full_name').get(_online);
        }
        return [
          for (final d in all.docs)
            if (!admins.contains(d['email']) && !blocked.contains(d['email']) && d['email'] != _ownerEmail)
              {...d.data(), 'user_id': d.id, 'activated_at': _iso(d.data()['activated_at']), 'last_seen': _iso(d.data()['last_seen'])},
        ];
      case 'admin_delete_user':
        await _refuseAdmin(uid!);
        final b = _db.batch();
        for (final c in _perUser) {
          b.delete(_doc(c, uid));
        }
        for (final c in ['sheets', 'grade_changes']) {
          for (final d in await _ofUser(c, uid)) {
            b.delete(d.reference);
          }
        }
        await b.commit();
        return _unrank(uid);
      case 'course':
        return _course();
      case 'admin_set_course':
        return _setCourse(_Doc.from(p['p_course']));
      case 'admin_set_lectures':
        return _db.runTransaction((t) async {
          final ref = _doc('settings', 'levels');
          t.set(ref, withLectures(withGoals((await t.get(ref)).data() ?? defaultCourse()), p['p_level'], p['p_count']));
        });
      case 'sheet':
        return _sheet(uid!, p['p_level']);
      case 'lecture':
        return (await _lecture(p).get(_online)).data() ?? <String, dynamic>{};
      case 'admin_rush':
        final course = await _course();
        final found = await Future.wait([
          for (final l in levelsOf(course))
            _db.collection('content').doc('${l.id}').collection('lectures').get(_online).then((all) => [
              for (final d in all.docs)
                if (d.data()['rush']?['page'] case final Map page when (int.tryParse(d.id) ?? 99) <= lectureCount(course, l.id)) {'level': l.id, 'lecture': int.parse(d.id), 'page': page},
            ]),
        ]);
        return [for (final f in found) ...f];
      // 'videos' held YouTube links in 1.1.6; nothing reads it now.
      case 'admin_save_scene':
        return _lecture(p).set({p['p_kind'] ?? 'scenes': {p['p_id']: p['p_scene']}, 'videos': FieldValue.delete()}, SetOptions(merge: true));
      case 'admin_delete_scene':
        final b = _db.batch()..set(_lecture(p), {p['p_kind'] ?? 'scenes': {p['p_id']: FieldValue.delete()}}, SetOptions(merge: true));
        for (var i = 0; i < p['p_parts']; i++) {
          b.delete(_media({...p, 'p_part': i}));
        }
        return b.commit();
      case 'admin_add_media':
        return _media(p).set({'bytes': Blob(p['p_bytes'])}).timeout(const Duration(minutes: 2));
      case 'media':
        final part = (await _media(p).get(_online).timeout(const Duration(minutes: 1))).data();
        return ((part ?? (throw Exception('no_media')))['bytes'] as Blob).bytes;
      case 'admin_save_sheet':
        return _rank(uid!, p['p_level'], await _db.runTransaction((t) => _writeSheet(t, p, p['p_grades'], p['p_notes'])));
      case 'ranking':
        try {
          // Without a level: the points of all levels together. A deleted level does not count.
          final one = p['p_level'], ids = one != null ? [one] : [for (final l in levelsOf(await _get('settings', 'levels') ?? defaultCourse())) l.id];
          final sum = <String, Map<String, dynamic>>{};
          for (final d in await Future.wait([for (final id in ids) _get('ranks', '$id')])) {
            for (final e in (d?['entries'] as Map? ?? {}).entries) {
              final before = sum[e.key]?['points'] as num? ?? 0;
              sum[e.key] = {...e.value as Map, 'user_id': e.key, 'points': before + (e.value['points'] as num)};
            }
          }
          return [...sum.values];
        } catch (e) {
          if (!_denied(e)) rethrow;
          return []; // rules from before there was a ranking
        }
      case 'admin_decide_grades':
        return _decideGrades(p);
      case 'suggest_grades':
        final me = (await _get('users', _user.uid))!;
        return _change(p).set({
          'uid': _user.uid, 'email': _email, 'full_name': me['full_name'], 'student_no': me['student_no'],
          'level': p['p_level'], 'lecture': p['p_lecture'], 'grades': p['p_grades'], 'status': 'pending', 'at': _now,
        });
      case 'withdraw_grades':
        return _change(p).delete();
      case 'admin_set_levels':
        return _doc('users', uid!).update({'levels': p['p_levels']});
      case 'admin_set_screenshots':
        return _doc('users', uid!).update({'screenshots': p['p_allow']});
      case 'admin_block_user':
        await _block(uid!);
        return _unrank(uid);
      case 'admin_blocks':
        final all = await _db.collection('blocks').orderBy('at', descending: true).get(_online);
        return [for (final d in all.docs) {...d.data(), 'email': d.id}];
      case 'admin_unblock':
        final email = p['p_email'] as String;
        final b = _db.batch()..delete(_doc('blocks', email));
        for (final d in (await _get('blocks', email))?['devices'] as List? ?? const []) {
          b.delete(_doc('blocked_devices', d));
        }
        return b.commit();
      case 'admin_releases':
        final all = await _db.collection('releases').orderBy('version_code', descending: true).get(_online);
        return [for (final d in all.docs) d.data()];
      case 'admin_latest_build':
        return latestBuild();
      case 'admin_publish':
        final last = await _db.collection('releases').orderBy('version_code', descending: true).limit(1).get(_online);
        if (last.docs.isNotEmpty && last.docs.first['version_code'] >= p['p_version_code']) throw Exception('old_version');
        return _doc('releases', '${p['p_version_code']}').set({
          'version_code': p['p_version_code'], 'version_name': p['p_version_name'], 'url': p['p_url'],
          'sha256': p['p_sha256'], 'notes': p['p_notes'], 'mandatory': p['p_mandatory'],
        });
      case 'admin_set_mandatory':
        return _doc('releases', '${p['p_version_code']}').update({'mandatory': p['p_mandatory']});
      case 'admin_delete_release':
        return _doc('releases', '${p['p_version_code']}').delete();
      case 'admin_settings':
        return {'otp_period': await _period(), 'owner_email': _ownerEmail, 'admins': (await _admins()).toList()..sort()};
      case 'admin_set_period':
        return _doc('settings', 'otp').set({'period': p['p_seconds']});
      case 'owner_add_admin':
        final email = checked(fn, p)['p_email'] as String;
        if (email == _email || (await _admins()).contains(email)) return null;
        return _doc('admins', email).set({'added_at': _now});
      case 'owner_remove_admin':
        return _doc('admins', p['p_email']).delete();
    }
    throw ArgumentError(fn);
  }

  // ---------- course and grades ----------

  DocumentReference<_Doc> _lecture(_Doc p) => _doc('content', '${p['p_level']}/lectures/${p['p_lecture']}');

  /// One piece of a video. A document holds 1 MB at most.
  DocumentReference<_Doc> _media(_Doc p) => _doc('content', '${p['p_level']}/media/${p['p_id']}_${p['p_part']}');

  Future<_Doc> _course() async {
    try {
      return withGoals(await _get('settings', 'levels') ?? defaultCourse());
    } catch (e) {
      if (!_denied(e)) rethrow;
      return defaultCourse(); // rules from before levels could be edited
    }
  }

  DocumentReference<_Doc> _change(_Doc p) => _doc('grade_changes', '${p['p_user_id']}_${p['p_level']}_${p['p_lecture']}');

  Future<List<QueryDocumentSnapshot<_Doc>>> _ofUser(String col, String uid) async {
    try {
      return (await _db.collection(col).where('uid', isEqualTo: uid).get(_online)).docs;
    } catch (e) {
      if (!_denied(e)) rethrow;
      return const []; // rules from before there were grades
    }
  }

  Future<_Doc> _sheet(String uid, int level) async {
    final saved = _get('sheets', '${uid}_$level'), course = _course();
    final changes = await _db.collection('grade_changes').where('uid', isEqualTo: uid).where('level', isEqualTo: level).get(_online);
    return {
      'count': lectureCount(await course, level),
      'lectures': (await saved)?['lectures'] ?? <String, dynamic>{},
      'changes': {for (final d in changes.docs) '${d['lecture']}': {'grades': d['grades'], 'status': d['status']}},
    };
  }

  /// Only what changed, so two people editing do not undo each other.
  _Doc _sheetPart(_Doc p, Map? grades, Map? notes) {
    _Doc part(Map m) => {for (final e in m.entries) e.key as String: e.value == null || e.value == '' ? FieldValue.delete() : e.value};
    return {
      'uid': p['p_user_id'], 'level': p['p_level'],
      'lectures': {
        '${p['p_lecture']}': {
          if (grades != null && grades.isNotEmpty) 'grades': part(grades),
          if (notes != null && notes.isNotEmpty) 'notes': part(notes),
          if (p['p_holes'] case final Map holes) 'holes': part(holes),
        },
      },
    };
  }

  /// Saves grades, and moves the student on when they reach the level's goal.
  /// Returns the student's line in the ranking.
  Future<_Doc> _writeSheet(Transaction t, _Doc p, Map? grades, Map? notes) async {
    final uid = p['p_user_id'] as String, id = p['p_level'] as int, ref = _doc('sheets', '${uid}_$id');
    final old = (await t.get(ref)).data()?['lectures'] as Map? ?? {};
    final now = jsonDecode(jsonEncode(old)) as Map;
    mergeSheet({'lectures': now}, p['p_lecture'], grades, notes, p['p_holes']);
    final course = levelsOf(withGoals((await t.get(_doc('settings', 'levels'))).data() ?? defaultCourse()));
    final user = await t.get(_doc('users', uid));
    if (!user.exists) throw Exception('not_found');
    t.set(ref, _sheetPart(p, grades, notes), SetOptions(merge: true));
    _move(t, user, (course, {id: pointsIn(old)}), (course, {id: pointsIn(now)}));
    return _line(user.data()!, pointsIn(now));
  }

  static _Doc _line(_Doc user, num points) => {'name': user['full_name'], 'student_no': user['student_no'], 'points': points};

  void _move(Transaction t, DocumentSnapshot<_Doc> user, (List<Level>, Map<int, num>) before, (List<Level>, Map<int, num>) after) {
    final open = openLevels(user.data()!), now = moveOn(open, before, after);
    if (!setEquals(open, now)) t.update(user.reference, {'levels': now.toList()..sort()});
  }

  /// The ranking is a copy students may read. If it cannot be written now, [_tidy] does it later.
  Future<void> _rank(String uid, int level, _Doc line) async {
    try {
      await _doc('ranks', '$level').set({'entries': {uid: line['points'] == 0 ? FieldValue.delete() : line}}, SetOptions(merge: true));
    } catch (_) {}
  }

  Future<void> _unrank(String uid) async {
    try {
      for (final d in (await _db.collection('ranks').get(_online)).docs) {
        if ((d['entries'] as Map).containsKey(uid)) await d.reference.set({'entries': {uid: FieldValue.delete()}}, SetOptions(merge: true));
      }
    } catch (_) {}
  }

  /// Every student's points, by level ID.
  Future<Map<String, Map<int, num>>> _allPoints() async {
    final points = <String, Map<int, num>>{};
    for (final d in (await _db.collection('sheets').get(_online)).docs) {
      (points[d['uid']] ??= {})[d['level']] = pointsIn(d['lectures'] as Map);
    }
    return points;
  }

  /// Moves on the students a changed course now lets pass. [settled] is false once: the first
  /// time, everyone counts, also those who reached a goal before levels closed by themselves.
  Future<void> _moveAll(List<Level> before, List<Level> after, Map<String, Map<int, num>> points, bool settled) async {
    if (![...before, ...after].any((l) => l.goal != null)) return;
    for (final e in points.entries) {
      final was = (before, settled ? e.value : const <int, num>{}), now = (after, e.value);
      // Nothing changes for most students, whatever they have open.
      final some = {for (final l in [...before, ...after]) l.id};
      if (setEquals(moveOn(some, was, now), some) && moveOn({}, was, now).isEmpty) continue;
      await _db.runTransaction((t) async {
        final user = await t.get(_doc('users', e.key));
        if (user.exists) _move(t, user, was, now);
      });
    }
  }

  Future<void> _setCourse(_Doc course) async {
    final old = await _get('settings', 'levels');
    await _moveAll(levelsOf(withGoals(old ?? defaultCourse())), levelsOf(course), await _allPoints(), old?['settled'] == true);
    await _doc('settings', 'levels').set({...course, 'settled': true}); // last, so a retry after a cut finds the same work
  }

  DateTime _nextTidy = DateTime(0);

  /// When an admin opens the app: what older versions left undone, and the ranking.
  Future<void> _tidy() async {
    if (DateTime.now().isBefore(_nextTidy)) return;
    _nextTidy = DateTime.now().add(const Duration(minutes: 2));
    try {
      final sheets = (await _db.collection('sheets').get(_online)).docs, points = await _allPoints();
      final old = await _get('settings', 'levels'), course = withGoals(old ?? defaultCourse()), levels = levelsOf(course);
      if (old?['settled'] != true) {
        await _moveAll(levels, levels, points, false);
        await _db.runTransaction((t) async {
          final ref = _doc('settings', 'levels');
          var now = withGoals((await t.get(ref)).data() ?? defaultCourse());
          for (final d in sheets) {
            // Lectures graded before they had to be added.
            final graded = [0, for (final e in (d['lectures'] as Map).entries) if (pointsIn({'1': e.value}) > 0) int.parse('${e.key}')].reduce(max);
            if (graded > lectureCount(now, d['level'])) now = withLectures(now, d['level'], graded);
          }
          t.set(ref, {...now, 'settled': true});
        });
      }
      final admins = await _admins(), blocked = await _ids('blocks');
      final users = {
        for (final d in (await _db.collection('users').get(_online)).docs)
          if (!admins.contains(d['email']) && !blocked.contains(d['email'])) d.id: d.data(),
      };
      for (final l in levels) {
        final entries = {
          for (final e in points.entries)
            if (users[e.key] != null && (e.value[l.id] ?? 0) > 0) e.key: _line(users[e.key]!, e.value[l.id]!),
        };
        Map<String, String> plain(Map m) => {for (final e in m.entries) '${e.key}': '${e.value['name']} ${e.value['student_no']} ${e.value['points']}'};
        final saved = (await _get('ranks', '${l.id}'))?['entries'] as Map? ?? {};
        if (!mapEquals(plain(saved), plain(entries))) await _doc('ranks', '${l.id}').set({'entries': entries});
      }
      _nextTidy = DateTime.now().add(const Duration(hours: 6));
    } catch (_) {
      // Tried again in two minutes at the earliest.
    }
  }

  Future<_Doc> _points() async => {
    for (final d in await _ofUser('sheets', _user.uid)) '${d['level']}': pointsIn(d['lectures'] as Map),
  };

  Future<bool> _decideGrades(_Doc p) async {
    _Doc? line;
    final done = await _db.runTransaction((t) async {
    final change = (await t.get(_change(p))).data();
    // The student may have sent other grades since the admin looked.
    if (change?['status'] != 'pending' || !mapEquals(change!['grades'] as Map, p['p_grades'] as Map)) return false;
    if (p['p_approve']) {
      line = await _writeSheet(t, p, change['grades'], null);
      t.delete(_change(p));
    } else {
      t.update(_change(p), {'status': 'declined'});
    }
    return true;
    });
    if (line != null) await _rank(p['p_user_id'], p['p_level'], line!);
    return done;
  }

  bool _watchingGrades = false;

  /// So a decision reaches the student at once.
  void _watchGrades() {
    if (_watchingGrades) return;
    _watchingGrades = true;
    for (final c in ['sheets', 'grade_changes']) {
      _mine.add(_onChange(_db.collection(c).where('uid', isEqualTo: _user.uid).snapshots()));
    }
  }

  // ---------- student ----------

  Future<_Doc?> _checkUpdate(int current) async {
    // An optional update is not worth keeping anyone out over, so this one may fail.
    final build = latestBuild().then<_Doc?>((b) => b, onError: (Object _) => null);
    final newer = await _db.collection('releases').where('version_code', isGreaterThan: current).get(_online);
    return pickUpdate(current, [for (final d in newer.docs) d.data()], await build);
  }

  Future<bool> _isOwner() async {
    if (_ownerUid == _user.uid) return true;
    try {
      await _doc('owner', 'probe').get(_online);
      _ownerUid = _user.uid;
      return true;
    } catch (e) {
      if (_denied(e)) return false;
      rethrow;
    }
  }

  String? get _ownerEmail => _ownerUid == _auth.currentUser?.uid ? _email : null;

  Future<int> _session() async => (await _user.getIdTokenResult()).authTime!.millisecondsSinceEpoch ~/ 1000;

  Future<_Doc> _status(String device, String deviceName) async {
    final uid = _user.uid, email = _email;
    final found = await Future.wait([
      _get('admins', email), _get('blocks', email), _get('blocked_devices', device), _get('users', uid),
    ]);
    final owner = found[0] == null && await _isOwner();
    if (found[0] != null || owner) {
      // Left over if they asked for a code before becoming an admin.
      if (await _get('requests', uid) != null) {
        await (_db.batch()..delete(_doc('requests', uid))..delete(_doc('codes', uid))).commit();
      }
      unawaited(_tidy());
      return {'state': 'admin', 'is_owner': owner, 'email': email, 'course': await _course()};
    }
    if (found[1] != null || found[2] != null) return {'state': 'blocked'};
    final user = found[3];
    if (user == null) return {'state': 'need_name', 'email': email};

    final session = await _session(), bound = user['session'] as int?;
    final course = bound == null ? null : await _course();
    final active = {'state': 'active', 'course': course, 'full_name': user['full_name'], 'student_no': user['student_no'], 'screenshots': user['screenshots'] == true, 'levels': user['levels'], 'email': email};
    if (bound == session) {
      final seen = user['last_seen'] as Timestamp?;
      if (seen == null || DateTime.now().difference(seen.toDate()).inHours >= 12) {
        unawaited(_doc('users', uid).update({'last_seen': _now}).catchError((Object _) {}));
      }
      _watchGrades();
      return {...active, 'points': await _points()};
    }
    if (bound != null) {
      // Another phone was approved after this one signed in.
      if (bound > session) return {'state': 'signed_out'};
      try {
        await (_db.batch()
              ..set(_doc('devices', uid), {'device_id': device, 'session': session})
              ..update(_doc('users', uid), {'session': session, 'last_seen': _now}))
            .commit();
        _watchGrades();
        return {...active, 'points': await _points()}; // same phone, new sign-in
      } catch (e) {
        if (!_denied(e)) rethrow;
      }
    }
    var request = await _get('requests', uid);
    if (request == null || request['device_id'] != device) {
      request = {
        'email': email, 'full_name': user['full_name'], 'phone': user['phone'], 'device_id': device,
        'device_name': deviceName.length > 80 ? deviceName.substring(0, 80) : deviceName,
        'new_device': bound != null, 'status': 'pending', 'created_at': _now,
      };
      await _doc('requests', uid).set(request);
      unawaited(_tellAdmins(request));
    }
    return {
      'state': 'otp', 'request': request['status'], 'full_name': user['full_name'],
      'email': email, 'new_device': bound != null,
    };
  }

  Future<void> _tellAdmins(_Doc r) async {
    if (notifyUrl.isEmpty) return;
    try {
      await http.post(Uri.parse(notifyUrl), body: jsonEncode({
        'token': await _user.getIdToken(), 'name': r['full_name'], 'phone': r['phone'],
        'device': r['device_name'], 'newPhone': r['new_device'],
      })).timeout(const Duration(seconds: 20));
    } catch (_) {
      // The request is already saved; the admin sees it in the app either way.
    }
  }

  Future<_Doc> _register(Map<String, dynamic> p) async {
    p = checked('register_name', p);
    final name = p['p_full_name'] as String, phone = p['p_phone'] as String;
    if (await _get('users', _user.uid) == null) {
      await _doc('users', _user.uid).set({
        'email': _email, 'full_name': name, 'phone': phone.isEmpty ? null : phone, 'created_at': _now,
      });
    }
    return _status(p['p_device_id'], p['p_device_name']);
  }

  Future<_Doc> _submit(String device, String deviceName, String code) async {
    final uid = _user.uid;
    final request = await _get('requests', uid);
    if (request == null || request['device_id'] != device || request['status'] == 'rejected') return {'result': 'refresh'};
    if (request['status'] != 'approved') return {'result': 'not_approved'};

    // The rules only accept a guess that was counted first.
    final used = (await _get('attempts', uid))?['n'] as int? ?? 0;
    final n = used >= 5 ? 1 : used + 1;
    final attempt = _doc('attempts', uid);
    try {
      await attempt.set({'guess': code, 'n': n, 'at': _now});
    } catch (e) {
      if (_denied(e)) return {'result': 'locked', 'seconds': 120};
      rethrow;
    }
    final session = await _session();
    try {
      await (_db.batch()
            ..set(_doc('devices', uid), {'device_id': device, 'session': session})
            ..update(_doc('users', uid), {
              'session': session, 'device_name': request['device_name'], 'activated_at': _now, 'last_seen': _now,
            })
            ..delete(_doc('requests', uid))
            ..delete(_doc('codes', uid))
            ..delete(attempt))
          .commit();
      return {'result': 'ok'};
    } catch (e) {
      if (!_denied(e)) rethrow;
    }
    try {
      await attempt.set({'guess': code, 'n': n - 1, 'at': _now});
      return {'result': 'expired'}; // it was a real code, only late
    } catch (e) {
      if (!_denied(e)) rethrow;
    }
    return n >= 5 ? {'result': 'locked', 'seconds': 120} : {'result': 'wrong', 'left': 5 - n};
  }

  // ---------- admin ----------

  static String? _iso(dynamic t) => t is Timestamp ? t.toDate().toIso8601String() : null;

  Future<Set<String>> _ids(String col) async => {for (final d in (await _db.collection(col).get(_online)).docs) d.id};
  Future<Set<String>> _admins() => _ids('admins');
  Future<int> _period() async => (await _get('settings', 'otp'))?['period'] as int? ?? 30;

  Future<String> _refuseAdmin(String uid) async {
    final email = (await _get('users', uid))?['email'] as String?;
    if (email == null) throw Exception('not_found');
    if (email == _ownerEmail || (await _admins()).contains(email)) throw Exception('is_admin');
    return email;
  }

  /// 1000, 1001, … in the order students are approved. False if it could not be given now;
  /// that never gets in the way of letting someone in, and the Students tab tries again.
  Future<bool> _giveNumber(String uid) async {
    try {
      await _db.runTransaction((t) async {
        final user = (await t.get(_doc('users', uid))).data(), ids = (await t.get(_doc('settings', 'ids'))).data();
        if (user == null || user['student_no'] != null) return;
        final no = ids == null ? 1000 : (ids['last'] as int) + 1;
        t.set(_doc('settings', 'ids'), {'last': no});
        t.update(_doc('users', uid), {'student_no': no});
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _block(String uid) async {
    final email = await _refuseAdmin(uid);
    final got = await Future.wait([_get('users', uid), _get('devices', uid), _get('requests', uid)]);
    final devices = {got[1]?['device_id'], got[2]?['device_id']}.whereType<String>().toList();
    final b = _db.batch()
      ..set(_doc('blocks', email), {
        'full_name': got[0]?['full_name'], 'phone': got[0]?['phone'], 'student_no': got[0]?['student_no'], 'devices': devices, 'at': _now,
      })
      ..delete(_doc('requests', uid))
      ..delete(_doc('codes', uid));
    for (final d in devices) {
      b.set(_doc('blocked_devices', d), {'email': email});
    }
    await b.commit();
  }

  // Requests and codes stay on live listeners while the tab is open, so refreshing costs nothing.
  final _tab = <StreamSubscription<void>>[];
  Completer<void>? _tabReady;
  Map<String, _Doc> _reqs = {}, _codes = {};
  final _issuedAt = <String, DateTime>{};
  int _otpPeriod = 30;

  void _stopRequests() {
    for (final s in _tab) {
      s.cancel();
    }
    _tab.clear();
    _tabReady = null;
    _reqs = {};
    _codes = {};
    _gradeChanges = [];
    _oldSheets.clear();
    _issuedAt.clear();
  }

  Future<void> _startRequests() {
    final ready = _tabReady = Completer<void>();
    var waiting = 3;
    void got() {
      if (--waiting == 0 && !ready.isCompleted) ready.complete();
    }

    void fail(Object e) {
      if (!ready.isCompleted) ready.completeError(e);
      if (identical(_tabReady, ready)) _stopRequests(); // the next refresh starts again
    }

    var first = true;
    _tab.addAll([
      _db.collection('requests').snapshots().listen((s) {
        _reqs = {for (final d in s.docs) d.id: d.data()};
        got();
      }, onError: fail),
      _db.collection('codes').snapshots().listen((s) {
        for (final d in s.docs) {
          final t = (d.data()['issued_at'] as Timestamp?)?.toDate();
          if (t == null || _codes[d.id]?['code'] == d['code']) continue;
          // A code seen arriving is new; one already there is judged by its own time.
          _issuedAt[d.id] = first ? t : DateTime.now();
        }
        _codes = {for (final d in s.docs) d.id: d.data()};
        first = false;
        got();
      }, onError: fail),
      _doc('settings', 'otp').snapshots().listen((s) {
        _otpPeriod = s.data()?['period'] as int? ?? 30;
        got();
      }, onError: fail),
    ]);
    _tab.add(_db.collection('grade_changes').where('status', isEqualTo: 'pending').snapshots().listen((s) {
      _gradeChanges = s.docs;
      _oldSheets.clear();
    }, onError: (Object _) {})); // new sign-ins must work even if this does not
    return ready.future;
  }

  List<QueryDocumentSnapshot<_Doc>> _gradeChanges = [];
  final _oldSheets = <String, Future<_Doc?>>{};

  Future<_Doc> _gradeRequest(_Doc c) async {
    final id = '${c['uid']}_${c['level']}';
    final sheet = await (_oldSheets[id] ??= _get('sheets', id));
    return {
      'user_id': c['uid'], 'full_name': c['full_name'], 'email': c['email'], 'student_no': c['student_no'],
      'level': c['level'], 'lecture': c['lecture'], 'grades': c['grades'],
      'old': sheet?['lectures']?['${c['lecture']}']?['grades'] ?? <String, dynamic>{},
    };
  }

  int _msLeft(String uid) {
    final code = _codes[uid], at = _issuedAt[uid];
    if (code == null || at == null || code['device_id'] != _reqs[uid]?['device_id']) return 0;
    final total = (code['period'] as int) * 1000, age = DateTime.now().difference(at).inMilliseconds;
    return age < 0 ? 0 : max(0, total - age);
  }

  _Doc _newCode(String device, _Doc? old) => {
    'code': _random.nextInt(1000000).toString().padLeft(6, '0'),
    'prev': old == null ? <String>[] : [old['code'], ...(old['prev'] as List)].take(5).toList(),
    'device_id': device, 'period': _otpPeriod, 'issued_at': _now,
  };

  /// Replaces an expired code, unless another admin's phone has just done it.
  Future<void> _rotate(String uid) async {
    final seen = _codes[uid]?['code'], device = _reqs[uid]!['device_id'] as String;
    final fresh = await _db.runTransaction<_Doc?>((t) async {
      final request = await t.get(_doc('requests', uid)), code = await t.get(_doc('codes', uid));
      if (request.data()?['status'] != 'approved' || request.data()?['device_id'] != device) return null;
      if (code.data()?['code'] != seen) return null;
      final next = _newCode(device, code.data()?['device_id'] == device ? code.data() : null);
      t.set(_doc('codes', uid), next);
      return next;
    });
    if (fresh != null && _reqs.containsKey(uid)) {
      _codes[uid] = fresh;
      _issuedAt[uid] = DateTime.now();
    }
  }

  Future<_Doc> _requests() async {
    await (_tabReady?.future ?? _startRequests());
    await Future.wait([
      for (final r in _reqs.entries)
        if (r.value['status'] == 'approved' && _msLeft(r.key) == 0) _rotate(r.key),
    ]);
    final items = [
      for (final r in _reqs.entries)
        {
          ...r.value, 'user_id': r.key,
          'code': r.value['status'] == 'approved' ? (_codes[r.key]?['code']) : null,
          'ms_left': r.value['status'] == 'approved' ? _msLeft(r.key) : null,
        },
    ];
    int at(_Doc r) => (r['created_at'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
    items.sort((a, b) => at(b).compareTo(at(a)));
    return {'period': _otpPeriod, 'items': items, 'grades': await Future.wait([for (final d in _gradeChanges) _gradeRequest(d.data())])};
  }

  Future<bool> _decide(String uid, String device, bool approve) async {
    final done = await _setDecision(uid, device, approve);
    if (done && approve) await _giveNumber(uid);
    return done;
  }

  Future<bool> _setDecision(String uid, String device, bool approve) => _db.runTransaction((t) async {
    final ref = _doc('requests', uid), code = _doc('codes', uid);
    // The student may have switched phones since the admin looked.
    if ((await t.get(ref)).data()?['device_id'] != device) return false;
    t.update(ref, {'status': approve ? 'approved' : 'rejected'});
    approve ? t.set(code, _newCode(device, null)) : t.delete(code);
    return true;
  });
}
