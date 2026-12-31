// Tries the voice and the sounds of the app (Voice.kt) on a phone or emulator, without signing in:
//   EMULATOR=1 flutter build apk --release --target-platform android-x64 -t tool/try_voice.dart
// Logs TRY lines, then opens Joker Rush.
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:the_joker/backend.dart';
import 'package:the_joker/rush.dart';
import 'package:the_joker/sounds.dart';
import 'package:the_joker/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Device.allowScreenshots(true);
  await loadSounds();
  debugPrint('TRY sounds on: ${soundsOn.value}');
  for (final s in Sound.values) {
    try {
      await Device.play(s.name);
      debugPrint('TRY played ${s.name}');
    } catch (e) {
      debugPrint('TRY failed ${s.name}: $e');
    }
    await Future<void>.delayed(const Duration(milliseconds: 700));
  }
  for (final w in ['Elephant', 'Umbrella', '']) {
    try {
      debugPrint('TRY say "$w": ${await Device.say(w).timeout(const Duration(seconds: 60))}');
    } catch (e) {
      debugPrint('TRY say "$w" failed: $e');
    }
  }
  await Device.sounds(false);
  debugPrint('TRY sounds after turning off: ${await Device.sounds()}');
  await Device.sounds(true);
  const words = [(en: 'Elephant', ar: 'فيل'), (en: 'Umbrella', ar: 'شمسية'), (en: 'Teacher', ar: 'مدرس'), (en: 'Rain', ar: 'مطر')];
  runApp(MaterialApp(debugShowCheckedModeBanner: false, theme: jokerTheme(), home: RushScreen(words, id: 'try', user: 'try', from: '1-1', random: Random(2))));
}
