import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'backend.dart';
import 'course.dart';

typedef _Doc = Map<String, dynamic>;

/// What the strip at the bottom of the app shows.
typedef Net = ({bool offline, int waiting, String? problem});

/// Keeps the app usable without internet: shows the last known data, and saves changes
/// on the phone until they can be sent, in the order they were made.
class OfflineBackend implements Backend {
  OfflineBackend(this._inner, {Future<bool> Function()? probe, Future<String?> Function()? read, Future<void> Function(String)? write})
    : _probe = probe ?? _reachable, _read = read ?? _readFile, _write = write ?? _writeFile {
    _sub = _inner.authChanges.listen((_) {
      _changes.add(null);
      unawaited(_flush());
    }, onError: _changes.addError);
  }

  final Backend _inner;
  final Future<bool> Function() _probe;
  final Future<String?> Function() _read;
  final Future<void> Function(String) _write;

  /// Safe to send later. Entering a code is not: it would have expired by then.
  static const _later = {
    'register_name', 'admin_decide', 'admin_delete_user', 'admin_block_user', 'admin_unblock', 'admin_set_screenshots', 'admin_set_levels',
    'admin_set_course', 'admin_set_lectures', 'admin_save_sheet', 'admin_save_scene', 'admin_delete_scene', 'admin_decide_grades', 'suggest_grades', 'withdraw_grades',
    'admin_set_mandatory', 'admin_set_period', 'owner_add_admin', 'owner_remove_admin',
  };
  static const _reads = {
    'check_update', 'my_status', 'admin_requests', 'admin_users', 'admin_blocks',
    'admin_releases', 'admin_latest_build', 'admin_settings', 'course', 'sheet', 'ranking', 'lecture', 'admin_rush',
  };
  static const _patience = Duration(seconds: 12);

  final net = ValueNotifier<Net>((offline: false, waiting: 0, problem: null));
  final _changes = StreamController<void>.broadcast();
  _Doc _cache = {};
  List<_Doc> _queue = [];
  bool _offline = false, _flushing = false;
  final _sinceProbe = Stopwatch();
  Future<void>? _loaded, _probing;
  Future<void> _saving = Future.value();
  Timer? _retry;
  late final StreamSubscription<void> _sub;
  bool _closed = false;

  /// As if the app was closed. What is saved on the phone stays.
  void close() {
    _closed = true;
    _retry?.cancel();
    _sub.cancel();
  }

  @override
  bool get live => _inner.live;
  @override
  bool get signedIn => _inner.signedIn;
  @override
  String? get userId => _inner.userId;
  @override
  Stream<void> get authChanges => _changes.stream;

  @override
  Future<void> signIn() => _inner.signIn();

  @override
  Future<void> signOut() async {
    await (_loaded ??= _load());
    _cache.removeWhere((k, _) => k.startsWith('$userId '));
    _save();
    await _inner.signOut();
  }

  Iterable<_Doc> get _mine => _queue.where((o) => o['uid'] == userId);

  @override
  Future<dynamic> call(String fn, [Map<String, dynamic> params = const {}]) async {
    final p = checked(fn, params);
    await (_loaded ??= _load());
    if (fn == 'celebrate') {
      // True only the first time on this phone.
      final key = 'celebrated $userId ${p['p_level']}';
      if (_cache.containsKey(key)) return false;
      _cache[key] = true;
      _save();
      return true;
    }
    if (!_later.contains(fn) && !_reads.contains(fn)) {
      if (fn != 'admin_requests_stop') {
        await _look();
        if (_offline) throw TimeoutException('offline');
      }
      return _inner.call(fn, p);
    }
    await _look();
    if (_later.contains(fn)) {
      // Behind anything already waiting, so the order stays right.
      if (!_offline && _mine.isEmpty) {
        try {
          return await _inner.call(fn, p).timeout(_patience);
        } catch (e) {
          if (!isOffline(e)) rethrow;
          _setOffline(true);
        }
      }
      _queue.add({'uid': userId, 'fn': fn, 'p': p});
      _save();
      _show();
      unawaited(_flush());
      return switch (fn) { 'admin_decide' || 'admin_decide_grades' => true, 'register_name' => _overlay('my_status', null), _ => null };
    }

    final key = '$userId $fn ${switch (fn) { 'check_update' => p['p_version_code'], 'sheet' => '${p['p_user_id']} ${p['p_level']}', 'ranking' => p['p_level'], 'lecture' => '${p['p_level']} ${p['p_lecture']}', _ => '' }}';
    if (!_offline) {
      try {
        final uid = userId, fresh = await _inner.call(fn, p).timeout(_patience);
        // Someone may have signed out meanwhile; do not bring their data back.
        if (uid == userId) {
          if (fn == 'my_status' && fresh['state'] != 'admin') _cache.removeWhere((k, _) => k.startsWith('$uid admin_'));
          _keep(key, fresh);
          if (fn == 'my_status' && fresh['state'] == 'active') unawaited(_fetchLectures(uid!, _copy(fresh)));
        }
        return _overlay(fn, _copy(fresh), p);
      } catch (e) {
        if (!isOffline(e)) rethrow;
        // Builds come from another site, which can be down on its own.
        if (fn != 'admin_latest_build') _setOffline(true);
      }
    }
    if (_cache.containsKey(key)) return _overlay(fn, _copy(_cache[key]), p);
    if (fn == 'check_update') return null;
    throw TimeoutException('offline');
  }

  /// When each lecture was last fetched without being opened.
  final _fetched = <String, DateTime>{};
  bool _fetching = false;

  /// Everything a student may open is on the phone before they open it, so it works without internet from the first time.
  Future<void> _fetchLectures(String uid, _Doc status) async {
    if (_fetching) return;
    _fetching = true;
    try {
      final course = status['course'] as Map? ?? defaultCourse();
      for (final l in levelsOf(course).where((l) => openLevels(status).contains(l.id))) {
        // The level's own page first (it needs the record), then each lecture.
        for (var n = 0; n <= lectureCount(course, l.id); n++) {
          final key = n == 0 ? '$uid sheet $uid ${l.id}' : '$uid lecture ${l.id} $n', last = _fetched[key];
          if (last != null && DateTime.now().difference(last) < const Duration(hours: 6)) continue;
          if (_closed || _offline || uid != userId) return;
          final fresh = await (n == 0 ? _inner.call('sheet', {'p_user_id': uid, 'p_level': l.id}) : _inner.call('lecture', {'p_level': l.id, 'p_lecture': n})).timeout(_patience);
          if (_closed || uid != userId) return;
          _keep(key, fresh);
          _fetched[key] = DateTime.now();
        }
      }
    } catch (_) {
      // The next look at the status goes on where this stopped.
    } finally {
      _fetching = false;
    }
  }

  // ---------- connection ----------

  static Future<bool> _reachable() async {
    try {
      (await Socket.connect('firestore.googleapis.com', 443, timeout: const Duration(seconds: 4))).destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Asks at most every 15 seconds, so a call without internet answers at once instead of hanging.
  Future<void> _look({bool now = false}) async {
    if (!now && _sinceProbe.isRunning && _sinceProbe.elapsed < const Duration(seconds: 15)) return;
    await (_probing ??= _probe().then((up) {
      _sinceProbe..reset()..start();
      _setOffline(!up);
    }).whenComplete(() => _probing = null));
  }

  void _setOffline(bool v) {
    final back = _offline && !v;
    _offline = v;
    _retry?.cancel();
    if (v && !_closed) _retry = Timer(const Duration(seconds: 5), () => _look(now: true));
    _show();
    if (back) unawaited(_flush().then((_) => _changes.add(null)));
  }

  void _show([String? problem]) =>
      net.value = (offline: _offline, waiting: _mine.length, problem: problem ?? net.value.problem);

  void dismissProblem() => net.value = (offline: _offline, waiting: _mine.length, problem: null);

  Future<void> _flush() async {
    await (_loaded ??= _load());
    if (_flushing || _offline || _closed) return;
    _flushing = true;
    var sent = false;
    try {
      while (signedIn && _mine.isNotEmpty) {
        final op = _mine.first, fn = op['fn'] as String;
        try {
          final r = await _inner.call(fn, _Doc.from(op['p'])).timeout(_patience);
          if (fn.startsWith('admin_decide') && r == false) _show('A request changed while you were offline. Check it again.');
        } catch (e) {
          if (isOffline(e)) {
            _setOffline(true);
            return;
          }
          // Already deleted by someone else is what was wanted anyway.
          if (!(fn == 'admin_delete_user' && '$e'.contains('not_found'))) _show('A saved change was not accepted. ${errorText(e)}');
        }
        _queue.remove(op);
        sent = true;
        _save();
        _show();
      }
    } finally {
      _flushing = false;
      if (sent) _changes.add(null);
    }
  }

  // ---------- on this phone ----------

  static Future<File> _file() async => File('${(await getApplicationSupportDirectory()).path}/offline.json');
  static Future<String?> _readFile() async {
    final f = await _file();
    return await f.exists() ? f.readAsString() : null;
  }

  static Future<void> _writeFile(String s) async {
    final f = await _file(), tmp = File('${f.path}.tmp');
    await tmp.writeAsString(s, flush: true);
    await tmp.rename(f.path); // never leaves half a file
  }

  Future<void> _load() async {
    try {
      final s = await _read();
      if (s == null) return;
      final m = jsonDecode(s) as _Doc;
      _cache = m['cache'];
      _queue = [for (final o in m['queue'] as List) o as _Doc];
      _show();
    } catch (_) {
      // Unreadable: start clean rather than not start.
    }
  }

  void _save() {
    final s = jsonEncode({'cache': _cache, 'queue': _queue}, toEncodable: (o) => '$o');
    _saving = _saving.then((_) => _write(s)).catchError((Object _) {});
  }

  void _keep(String key, dynamic value) {
    final v = _copy(value);
    // A code lives for seconds; an old one must not be shown later.
    if (key.contains(' admin_requests ')) {
      for (final r in v['items'] as List) {
        r['code'] = r['ms_left'] = null;
      }
    }
    if (jsonEncode(v) == jsonEncode(_cache[key])) return;
    _cache[key] = v;
    _save();
  }

  static dynamic _copy(dynamic v) => jsonDecode(jsonEncode(v, toEncodable: (o) => '$o'));

  /// The data as it will be once the waiting changes have been sent.
  dynamic _overlay(String fn, dynamic d, [Map asked = const {}]) {
    for (final op in _mine) {
      final p = op['p'] as Map, uid = p['p_user_id'];
      switch ((fn, op['fn'])) {
        case ('my_status', 'register_name'):
          d = <String, dynamic>{
            'email': d?['email'] ?? _cache['$userId my_status ']?['email'], 'state': 'otp', 'request': 'pending',
            'full_name': p['p_full_name'], 'new_device': false, 'waiting': true,
          };
        case ('course', 'admin_set_course'):
          d = _copy(p['p_course']);
        case ('my_status', 'admin_set_course'):
          d['course'] = _copy(p['p_course']);
        case ('course', 'admin_set_lectures'):
          d = withLectures(d, p['p_level'], p['p_count']);
        case ('my_status', 'admin_set_lectures'):
          d['course'] = withLectures(d['course'], p['p_level'], p['p_count']);
        case ('sheet', 'admin_set_lectures'):
          if (p['p_level'] == asked['p_level']) d['count'] = p['p_count'];
        case ('lecture', 'admin_save_scene' || 'admin_delete_scene') when p['p_level'] == asked['p_level'] && p['p_lecture'] == asked['p_lecture']:
          mergeScene(d, p['p_id'], op['fn'] == 'admin_save_scene' ? _copy(p['p_scene']) : null, p['p_kind']);
        case ('admin_rush', 'admin_save_scene' || 'admin_delete_scene') when p['p_kind'] == 'rush':
          (d as List).removeWhere((r) => r['level'] == p['p_level'] && r['lecture'] == p['p_lecture']);
          if (op['fn'] == 'admin_save_scene') d.add({'level': p['p_level'], 'lecture': p['p_lecture'], 'page': _copy(p['p_scene'])});
        case ('admin_requests', 'admin_decide_grades'):
          (d['grades'] as List?)?.removeWhere((g) => g['user_id'] == uid && g['level'] == p['p_level'] && g['lecture'] == p['p_lecture']);
        case ('sheet', _) when uid == asked['p_user_id'] && p['p_level'] == asked['p_level']:
          final n = p['p_lecture'] as int, changes = d['changes'] as Map;
          switch (op['fn']) {
            case 'admin_save_sheet':
              mergeSheet(d, n, p['p_grades'], p['p_notes'], _copy(p['p_holes']));
            case 'admin_decide_grades' when p['p_approve']:
              mergeSheet(d, n, p['p_grades'], null);
              changes.remove('$n');
            case 'admin_decide_grades':
              changes['$n'] = {'grades': p['p_grades'], 'status': 'declined'};
            case 'suggest_grades':
              changes['$n'] = {'grades': p['p_grades'], 'status': 'pending'};
            case 'withdraw_grades':
              changes.remove('$n');
          }
        case ('admin_requests', 'admin_decide'):
          for (final r in d['items'] as List) {
            if (r['user_id'] == uid) {
              r['status'] = p['p_approve'] ? 'approved' : 'rejected';
              r['code'] = r['ms_left'] = null;
              r['waiting'] = true;
            }
          }
        case ('admin_requests', 'admin_delete_user' || 'admin_block_user'):
          (d['items'] as List).removeWhere((r) => r['user_id'] == uid);
          (d['grades'] as List?)?.removeWhere((r) => r['user_id'] == uid);
        case ('admin_users', 'admin_delete_user' || 'admin_block_user'):
          (d as List).removeWhere((r) => r['user_id'] == uid);
        case ('admin_users', 'admin_set_levels'):
          for (final r in d as List) {
            if (r['user_id'] == uid) r['levels'] = p['p_levels'];
          }
        case ('admin_users', 'admin_set_screenshots'):
          for (final r in d as List) {
            if (r['user_id'] == uid) r['screenshots'] = p['p_allow'];
          }
        case ('admin_blocks', 'admin_block_user'):
          final known = [...?_cache['$userId admin_users '] as List?, ...?_cache['$userId admin_requests ']?['items'] as List?];
          final who = known.where((r) => r['user_id'] == uid).firstOrNull;
          if (who != null && !(d as List).any((b) => b['email'] == who['email'])) d.insert(0, _copy(who));
        case ('admin_blocks', 'admin_unblock'):
          (d as List).removeWhere((b) => b['email'] == p['p_email']);
        case ('admin_releases', 'admin_set_mandatory'):
          for (final r in d as List) {
            if (r['version_code'] == p['p_version_code']) r['mandatory'] = p['p_mandatory'];
          }
        case ('admin_settings', 'admin_set_period'):
          d['otp_period'] = p['p_seconds'];
        case ('admin_settings', 'owner_add_admin'):
          if (!(d['admins'] as List).contains(p['p_email'])) d['admins'].add(p['p_email']);
        case ('admin_settings', 'owner_remove_admin'):
          (d['admins'] as List).remove(p['p_email']);
      }
    }
    return d;
  }
}
