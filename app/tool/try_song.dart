// Runs the whole preparation of a song on a phone or emulator, without signing in:
//   flutter build apk --release --target-platform android-x64 -t tool/try_song.dart
// It takes song.mp4 from the app's files folder, and writes what happened to the log.
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:the_joker/backend.dart';
import 'package:the_joker/conversation.dart';
import 'package:the_joker/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final path = '${(await getApplicationSupportDirectory()).path}/song.mp4', watch = Stopwatch()..start();
  final key = GlobalKey<NavigatorState>();
  runApp(MaterialApp(navigatorKey: key, theme: jokerTheme(), home: const Scaffold()));
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    debugPrint('TRY last crash: ${await Device.lastCrash()}');
    // The last step alone, as the ones before it are slow on an emulator.
    final made = '${(await getTemporaryDirectory()).path}/try.m4a', pcm = File('${(await getTemporaryDirectory()).path}/scene/music.pcm');
    if (await pcm.exists()) {
      await Device.writeSound(pcm.path, 44100, made);
      debugPrint('TRY sound file: ${await File(made).length()} bytes');
    }
    for (final song in [true, false]) {
      final p = await key.currentState!.push(MaterialPageRoute<Prepared>(builder: (_) => PrepareScreen(path, song: song)));
      debugPrint('TRY song: $song, ${watch.elapsed}, memory ${ProcessInfo.maxRss ~/ 1000000} MB, video ${p?.size}, music ${p?.music == null ? null : File(p!.music!).lengthSync()}');
      for (final l in p?.lines ?? []) {
        debugPrint('TRY ${l.who} ${l.start}-${l.end} ${l.text}');
      }
    }
    debugPrint('TRY done');
  });
}
