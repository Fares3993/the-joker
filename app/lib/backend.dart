import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';

/// Everything the screens need from the server. The rules live in firebase/firestore.rules.
abstract class Backend {
  /// True when changes arrive on [authChanges] by themselves, so polling can be rare.
  bool get live;
  bool get signedIn;
  Stream<void> get authChanges;
  Future<void> signIn();
  Future<void> signOut();
  Future<dynamic> call(String fn, [Map<String, dynamic> params = const {}]);
}

/// The newest version above [current], required if any version above it was made required.
Map<String, dynamic>? pickUpdate(int current, List<Map<String, dynamic>> releases, Map<String, dynamic>? build) {
  final newer = [...releases, ?build].where((r) => r['version_code'] > current).toList();
  if (newer.isEmpty) return null;
  final newest = newer.reduce((a, b) => b['version_code'] > a['version_code'] ? b : a);
  return {...newest, 'mandatory': newer.any((r) => r['mandatory'] == true)};
}

class Device {
  const Device(this.id, this.name, this.versionCode, this.versionName);
  final String id, name, versionName;
  final int versionCode;

  static const _channel = MethodChannel('joker/device');

  static Future<Device> load() async {
    final m = (await _channel.invokeMapMethod<String, dynamic>('device'))!;
    return Device(m['id'], m['name'], m['versionCode'], m['versionName']);
  }

  static Future<Map<String, dynamic>?> apkInfo(String path) =>
      _channel.invokeMapMethod<String, dynamic>('apkInfo', path);

  /// False when Android first needs the "allow installs" switch.
  static Future<bool> install(String path) async =>
      await _channel.invokeMethod<bool>('install', path) ?? false;

  /// Screenshots start blocked natively; only an admin's phone turns them on.
  static Future<void> allowScreenshots(bool allow) => _channel.invokeMethod<void>('screenshots', allow);

  Map<String, dynamic> get params => {'p_device_id': id, 'p_device_name': name};
}

/// Words for anything that can go wrong, so no raw error reaches the screen.
String errorText(Object e) {
  final m = e.toString(), code = e is FirebaseException ? e.code : '';
  const known = {
    'bad_name': 'Enter your full name: first, middle and last.',
    'bad_phone': 'That phone number does not look right.',
    'bad_email': 'That email does not look right.',
    'is_admin': 'This person is an admin. Remove them as admin first.',
    'not_admin': 'You are no longer an admin.',
    'not_owner': 'Only the main admin can do this.',
    'not_found': 'This account no longer exists.',
    'old_version': 'This version is not newer than the last one you published.',
  };
  for (final k in known.entries) {
    if (m.contains(k.key)) return k.value;
  }
  if (code == 'permission-denied') return 'The server refused this. Your access may have changed.';
  if (code == 'resource-exhausted') return 'The free daily limit is used up. Try again tomorrow.';
  if (code == 'unavailable' || code == 'network-request-failed' || e is SocketException || m.contains('SocketException') || m.contains('ClientException') || e is TimeoutException) {
    return 'No internet connection. Check it and try again.';
  }
  return 'Something went wrong. Please try again.';
}
