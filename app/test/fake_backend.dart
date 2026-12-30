import 'dart:async';
import 'dart:math';

import 'package:the_joker/backend.dart';
import 'package:the_joker/course.dart';

/// In-memory stand-in for the tests. No network, no real data.
class FakeBackend implements Backend {
  FakeBackend({this.autoApprove = true});
  final bool autoApprove;
  final _auth = StreamController<void>.broadcast();
  final _random = Random();

  /// null, 'student' or 'admin'
  String? role;

  /// Which kind of account the Google button signs in with.
  String googleAccount = 'student';
  String state = 'need_name', request = 'pending', name = '';
  int period = 30;
  bool screenshots = false;
  List<int>? levels;
  Map<String, dynamic>? course;

  /// Lectures by '{uid}_{level}', and suggested grades.
  final sheets = <String, Map<String, dynamic>>{};
  final changes = <Map<String, dynamic>>[];
  final media = <String, dynamic>{};
  final lectures = <String, Map<String, dynamic>>{};
  final ranks = <int, List<Map<String, dynamic>>>{};
  final _celebrated = <int>{};
  Map<String, dynamic>? update;
  DateTime _approvedAt = DateTime.now();
  final _codes = <int, String>{};

  late final requests = <Map<String, dynamic>>[
    _person('r1', 'Omar Khaled Hassan', 'omar.demo@gmail.com', '01000000001', 'samsung SM-A546E'),
    _person('r2', 'Mona Adel Ibrahim', 'mona.demo@gmail.com', null, 'Xiaomi 2201117TG', newDevice: true),
  ];
  late final users = <Map<String, dynamic>>[
    {..._person('u1', 'Ahmed Samir Ali', 'ahmed.demo@gmail.com', '01000000002', 'OPPO CPH2591'), 'student_no': 1000},
    _person('u2', 'Sara Mostafa Nabil', 'sara.demo@gmail.com', '01000000003', 'samsung SM-S911B'),
  ];
  final blocks = <Map<String, dynamic>>[];
  final releases = <Map<String, dynamic>>[];
  final admins = <String>[];

  static Map<String, dynamic> _person(String id, String name, String email, String? phone, String device, {bool newDevice = false}) => {
    'user_id': id, 'full_name': name, 'email': email, 'phone': phone, 'device_id': 'dev-$id',
    'device_name': device, 'status': 'pending', 'new_device': newDevice,
  };

  int get _step => DateTime.now().difference(_approvedAt).inSeconds ~/ period;
  String get code => _codes.putIfAbsent(_step, () => _random.nextInt(1000000).toString().padLeft(6, '0'));
  int get _msLeft => (_step + 1) * period * 1000 - DateTime.now().difference(_approvedAt).inMilliseconds;

  void enterAs(String r) {
    role = r;
    _auth.add(null);
  }

  void approve() {
    request = 'approved';
    _approvedAt = DateTime.now();
    _codes.clear();
  }

  Map<String, dynamic> _lectures(Map c) => sheets.putIfAbsent('${c['user_id']}_${c['level']}', () => {});
  static bool _same(Map c, Map p) => c['user_id'] == p['p_user_id'] && c['level'] == p['p_level'] && c['lecture'] == p['p_lecture'];

  @override
  bool get live => false;
  @override
  bool get signedIn => role != null;
  @override
  String? get userId => role;
  @override
  Stream<void> get authChanges => _auth.stream;
  @override
  Future<void> signIn() async => enterAs(googleAccount);
  @override
  Future<void> signOut() async {
    role = null;
    state = 'need_name';
    request = 'pending';
    _auth.add(null);
  }

  @override
  Future<dynamic> call(String fn, [Map<String, dynamic> p = const {}]) async {
    Map<String, dynamic> find(List<Map<String, dynamic>> l) => l.firstWhere((x) => x['user_id'] == p['p_user_id']);
    switch (fn) {
      case 'check_update':
        return update;
      case 'my_status':
        if (role == 'admin') return {'state': 'admin', 'is_owner': true, 'email': 'admin.demo@gmail.com', 'course': course};
        return {'points': {for (final e in sheets.entries) if (e.key.startsWith('student_')) e.key.split('_').last: pointsIn(e.value)}, 'course': course, 'state': state, 'student_no': 1000, 'screenshots': screenshots, 'levels': levels, 'request': request, 'full_name': name, 'email': 'you.demo@gmail.com', 'new_device': false};
      case 'register_name':
        name = p['p_full_name'];
        state = 'otp';
        if (autoApprove) Timer(const Duration(seconds: 4), approve);
        return call('my_status');
      case 'submit_otp':
        if (request != 'approved') return {'result': 'not_approved'};
        if (p['p_code'] == code) {
          state = 'active';
          return {'result': 'ok'};
        }
        return _codes.containsValue(p['p_code']) ? {'result': 'expired'} : {'result': 'wrong', 'left': 3};
      case 'admin_requests':
        return {
          'period': period,
          'items': [
            for (final r in requests)
              {...r, 'code': r['status'] == 'approved' ? code : null, 'ms_left': r['status'] == 'approved' ? _msLeft : null},
          ],
          'grades': [
            for (final c in changes)
              if (c['status'] == 'pending') {...c, 'old': _lectures(c)['${c['lecture']}']?['grades'] ?? {}},
          ],
        };
      case 'course':
        return course ?? defaultCourse();
      case 'admin_set_course':
        course = p['p_course'];
      case 'celebrate':
        return _celebrated.add(p['p_level']);
      case 'admin_set_lectures':
        course = withLectures(course ?? defaultCourse(), p['p_level'], p['p_count']);
      case 'lecture':
        return lectures['${p['p_level']} ${p['p_lecture']}'] ?? <String, dynamic>{};
      case 'admin_rush':
        return [
          for (final MapEntry(:key, :value) in lectures.entries)
            if (value['rush']?['page'] case final Map page) {'level': int.parse(key.split(' ').first), 'lecture': int.parse(key.split(' ').last), 'page': page},
        ];
      case 'admin_add_media':
        media['${p['p_id']}_${p['p_part']}'] = p['p_bytes'];
      case 'media':
        return media['${p['p_id']}_${p['p_part']}'];
      case 'admin_save_scene' || 'admin_delete_scene':
        mergeScene(lectures['${p['p_level']} ${p['p_lecture']}'] ??= {}, p['p_id'], fn == 'admin_save_scene' ? p['p_scene'] : null, p['p_kind']);
      case 'ranking':
        if (p['p_level'] != null) return ranks[p['p_level']] ?? [];
        final sum = <Object?, Map<String, dynamic>>{};
        for (final e in ranks.values.expand((r) => r)) {
          sum[e['user_id']] = {...e, 'points': (sum[e['user_id']]?['points'] as num? ?? 0) + (e['points'] as num)};
        }
        return [...sum.values];
      case 'sheet':
        return {
          'count': lectureCount(course ?? defaultCourse(), p['p_level']),
          'lectures': _lectures({'user_id': p['p_user_id'], 'level': p['p_level']}),
          'changes': {
            for (final c in changes)
              if (c['user_id'] == p['p_user_id'] && c['level'] == p['p_level']) '${c['lecture']}': {'grades': c['grades'], 'status': c['status']},
          },
        };
      case 'admin_save_sheet':
        mergeSheet({'lectures': _lectures({'user_id': p['p_user_id'], 'level': p['p_level']})}, p['p_lecture'], p['p_grades'], p['p_notes'], p['p_holes']);
      case 'suggest_grades':
        await call('withdraw_grades', p);
        changes.add({
          'user_id': p['p_user_id'], 'full_name': name, 'student_no': 1000, 'email': 'you.demo@gmail.com',
          'level': p['p_level'], 'lecture': p['p_lecture'], 'grades': p['p_grades'], 'status': 'pending',
        });
      case 'withdraw_grades':
        changes.removeWhere((c) => _same(c, p));
      case 'admin_decide_grades':
        final c = changes.where((c) => _same(c, p) && c['status'] == 'pending').firstOrNull;
        if (c == null || '${c['grades']}' != '${p['p_grades']}') return false;
        if (p['p_approve']) {
          mergeSheet({'lectures': _lectures(c)}, c['lecture'], c['grades'], null);
          changes.remove(c);
        } else {
          c['status'] = 'declined';
        }
        return true;
      case 'admin_decide':
        find(requests)['status'] = p['p_approve'] ? 'approved' : 'rejected';
        if (p['p_approve']) approve();
        return true;
      case 'admin_users':
        return users;
      case 'admin_delete_user':
        users.removeWhere((x) => x['user_id'] == p['p_user_id']);
        requests.removeWhere((x) => x['user_id'] == p['p_user_id']);
      case 'admin_set_levels':
        find(users)['levels'] = p['p_levels'];
      case 'admin_set_screenshots':
        find(users)['screenshots'] = p['p_allow'];
      case 'admin_block_user':
        blocks.add({...[...users, ...requests].firstWhere((x) => x['user_id'] == p['p_user_id'])});
        await call('admin_delete_user', p);
      case 'admin_blocks':
        return blocks;
      case 'admin_unblock':
        blocks.removeWhere((x) => x['email'] == p['p_email']);
      case 'admin_releases':
        return releases;
      case 'admin_latest_build':
        return {'version_code': 2, 'version_name': '1.0.1', 'url': 'https://example.com/a.apk', 'sha256': 'a' * 64, 'notes': 'Faster updates.'};
      case 'admin_publish':
        releases.insert(0, {'version_code': p['p_version_code'], 'version_name': p['p_version_name'], 'notes': p['p_notes'], 'mandatory': p['p_mandatory']});
      case 'admin_set_mandatory':
        releases.firstWhere((x) => x['version_code'] == p['p_version_code'])['mandatory'] = p['p_mandatory'];
      case 'admin_delete_release':
        releases.removeWhere((x) => x['version_code'] == p['p_version_code']);
      case 'admin_settings':
        return {'otp_period': period, 'owner_email': 'admin.demo@gmail.com', 'admins': admins};
      case 'admin_set_period':
        period = p['p_seconds'];
      case 'owner_add_admin':
        admins.add(p['p_email']);
      case 'owner_remove_admin':
        admins.remove(p['p_email']);
    }
    return null;
  }
}
