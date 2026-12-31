import 'package:material_ui/material_ui.dart';

import 'backend.dart';
import 'theme.dart';

/// The small sounds of the app (res/raw). They follow the ringer: none when the phone is on silent.
enum Sound { flip, slide, deal, curtain, yes, no, win }

/// Whether the app makes sounds and says words by itself; this phone remembers it.
final soundsOn = ValueNotifier(true);

Future<void> loadSounds() async {
  try {
    soundsOn.value = await Device.sounds();
  } catch (_) {
    // They stay on.
  }
}

void play(Sound s) {
  if (soundsOn.value) Device.play(s.name).ignore();
}

/// Says an English word. False if this phone cannot.
Future<bool> sayWord(String en) async {
  try {
    return await Device.say(en);
  } catch (_) {
    return false;
  }
}

/// Turns the sounds on and off.
class SoundButton extends StatelessWidget {
  const SoundButton({super.key, this.color = soft});
  final Color color;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(valueListenable: soundsOn, builder: (_, on, _) => IconButton(
    tooltip: on ? 'Turn sounds off' : 'Turn sounds on', icon: Icon(on ? Icons.volume_up_outlined : Icons.volume_off_outlined, color: color),
    onPressed: () {
      soundsOn.value = !on;
      Device.sounds(!on).ignore();
      if (on) { sayWord('').ignore(); } else { play(Sound.yes); }
    },
  ));
}

/// Says [word] when it is tapped, also when the other sounds are off.
class HearButton extends StatelessWidget {
  const HearButton(this.word, {super.key, required this.color});
  final String word;
  final Color color;
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Hear $word', iconSize: 34, icon: Icon(Icons.volume_up_rounded, color: color),
    onPressed: () async {
      if (!await sayWord(word) && context.mounted) toast(context, 'This phone has no English voice. You can add one in its settings, under text-to-speech.');
    },
  );
}
