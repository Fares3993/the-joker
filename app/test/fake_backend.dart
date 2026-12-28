import 'dart:async';
import 'dart:math';

import 'package:the_joker/backend.dart';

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
        if (role == 'admin') return {'state': 'admin', 'is_owner': true, 'email': 'admin.demo@gmail.com'};
        return {'state': state, 'student_no': 1000, 'screenshots': screenshots, 'levels': levels, 'request': request, 'full_name': name, 'email': 'you.demo@gmail.com', 'new_device': false};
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
        };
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
