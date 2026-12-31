import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';

/// Everything the screens need from the server. The rules live in firebase/firestore.rules.
abstract class Backend {
  /// True when changes arrive on [authChanges] by themselves, so polling can be rare.
  bool get live;
  bool get signedIn;
  String? get userId;
  Stream<void> get authChanges;
  Future<void> signIn();
  Future<void> signOut();
  Future<dynamic> call(String fn, [Map<String, dynamic> params = const {}]);
}

/// Tidies what someone typed, or says what is wrong with it. Works without internet.
Map<String, dynamic> checked(String fn, Map<String, dynamic> p) {
  if (fn == 'owner_add_admin') {
    final email = (p['p_email'] as String).trim().toLowerCase();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) throw Exception('bad_email');
    return {...p, 'p_email': email};
  }
  if (fn != 'register_name') return p;
  final name = (p['p_full_name'] as String).trim().replaceAll(RegExp(r'\s+'), ' ');
  if (!RegExp(r'^[^\s0-9]+( [^\s0-9]+){2,}$').hasMatch(name)) throw Exception('bad_name');
  final phone = (p['p_phone'] as String).replaceAll(RegExp('[^0-9+]'), '');
  if (phone.isNotEmpty && !RegExp(r'^\+?[0-9]{8,15}$').hasMatch(phone)) throw Exception('bad_phone');
  return {...p, 'p_full_name': name, 'p_phone': phone};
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

  /// Google ID token of the account picked from the ones on this phone.
  /// Empty: the person closed the list. Null: there is no list to show.
  static Future<String?> pickGoogleAccount() async {
    try {
      return await _channel.invokeMethod<String>('pickGoogleAccount');
    } on PlatformException {
      return null;
    }
  }

  /// Writes a small copy of a video.
  static Future<void> shrinkVideo(String from, String to) => _channel.invokeMethod<void>('shrinkVideo', {'from': from, 'to': to});

  /// Writes the sound of a video, 16 bit and one channel. Gives its rate, or null without sound.
  static Future<int?> readSound(String from, String to) => _channel.invokeMethod<int>('readSound', {'from': from, 'to': to});

  /// Sound files chosen on this phone, copied to where the app can read them.
  static Future<List<({String path, String name})>> pickSounds() async => [
    for (final m in await _channel.invokeListMethod<Map>('pickSounds') ?? const <Map>[]) (path: '${m['path']}', name: '${m['name']}'),
  ];

  /// How the app ended last time, in a few words from the phone. Null: nothing went wrong.
  static Future<String?> lastCrash() async {
    try {
      return await _channel.invokeMethod<String>('lastCrash');
    } catch (_) {
      return null;
    }
  }

  /// Makes a sound file (AAC) from [from], 16 bit sound with one channel.
  static Future<void> writeSound(String from, int rate, String to) => _channel.invokeMethod<void>('writeSound', {'from': from, 'rate': rate, 'to': to});

  /// The length of a video in milliseconds, and a small picture from it.
  static Future<({int length, Uint8List? picture})> poster(String path) async {
    final m = (await _channel.invokeMapMethod<String, dynamic>('poster', path))!;
    return (length: m['length'] as int, picture: m['picture'] as Uint8List?);
  }

  /// Puts a picture in the phone's photos (true), or opens the phone's list of apps to send it with (false).
  /// Phones before Android 10 always get the list.
  static Future<bool> certificate(Uint8List png, String name, {required bool send}) async =>
      await _channel.invokeMethod<bool>('certificate', {'png': png, 'name': name, 'send': send}) ?? false;

  /// Keeps the screen on while the app asks questions by itself.
  static Future<void> stayAwake(bool on) => _channel.invokeMethod<void>('awake', on);

  /// Says an English word with the phone's own voice, which needs no internet; an empty one stops it. False: no English voice.
  static Future<bool> say(String text) async => await _channel.invokeMethod<bool>('say', text) ?? false;

  static Future<void> play(String sound) => _channel.invokeMethod<void>('play', sound);

  /// Whether sounds are on; with [on], changes it.
  static Future<bool> sounds([bool? on]) async => await _channel.invokeMethod<bool>('sounds', on) ?? true;

  /// Screenshots start blocked natively; only admins, and students they allow, get them.
  static Future<void> allowScreenshots(bool allow) => _channel.invokeMethod<void>('screenshots', allow);

  Map<String, dynamic> get params => {'p_device_id': id, 'p_device_name': name};
}

bool isOffline(Object e) {
  final m = e.toString(), code = e is FirebaseException ? e.code : '';
  return const {'unavailable', 'network-request-failed', 'deadline-exceeded'}.contains(code) ||
      e is SocketException || e is TimeoutException || m.contains('SocketException') || m.contains('ClientException');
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
    'no_media': 'This video is no longer here. Go back and open the lecture again.',
    'old_version': 'This version is not newer than the last one you published.',
  };
  for (final k in known.entries) {
    if (m.contains(k.key)) return k.value;
  }
  if (code == 'permission-denied') return 'The server refused this. Your access may have changed.';
  if (code == 'resource-exhausted') return 'The free daily limit is used up. Try again tomorrow.';
  if (isOffline(e)) return 'No internet connection. Check it and try again.';
  return 'Something went wrong. Please try again.';
}
