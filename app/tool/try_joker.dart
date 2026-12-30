// Tries The Joker on a phone or emulator, without signing in:
//   flutter build apk --release --target-platform android-x64 -t tool/try_joker.dart
// It takes card.jpg from the app's files folder; sounds are chosen by hand. What is saved stays in memory.
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:the_joker/backend.dart';
import 'package:the_joker/course.dart';
import 'package:the_joker/joker.dart';
import 'package:the_joker/theme.dart';

class _Memory extends Backend {
  final lecture = <String, dynamic>{}, media = <String, dynamic>{};
  @override
  String? get userId => 'me';
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
  @override
  Future<dynamic> call(String fn, [Map<String, dynamic> p = const {}]) async {
    debugPrint('TRY $fn ${p['p_id'] ?? ''} ${p['p_part'] ?? ''} ${(p['p_bytes'] as Uint8List?)?.length ?? ''}');
    switch (fn) {
      case 'lecture':
        return lecture;
      case 'admin_add_media':
        media['${p['p_id']}_${p['p_part']}'] = p['p_bytes'];
      case 'media':
        return media['${p['p_id']}_${p['p_part']}'];
      case 'admin_save_scene' || 'admin_delete_scene':
        mergeScene(lecture, p['p_id'], fn == 'admin_save_scene' ? p['p_scene'] : null, p['p_kind']);
    }
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Device.allowScreenshots(true);
  final file = File('${(await getApplicationSupportDirectory()).path}/card.jpg');
  choosePicture = file.readAsBytes;
  final make = makePage;
  makePage = (b) async {
    final w = Stopwatch()..start(), p = await make(b);
    debugPrint('TRY picture: ${w.elapsed}, cards ${[for (final s in p?.spots ?? const []) s.number]}');
    return p;
  };
  final play = SoundPlayer.onPlaying;
  SoundPlayer.onPlaying = (v) {
    play(v);
    debugPrint('TRY playing ${v.value.duration}, error ${v.value.errorDescription}');
  };
  runApp(MaterialApp(debugShowCheckedModeBanner: false, theme: jokerTheme(), home: JokerScreen(_Memory(), levelsOf(defaultCourse()).first, 1, edit: true)));
}
