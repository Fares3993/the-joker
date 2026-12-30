import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import 'script.dart';
import 'song.dart';

/// Turns speech into words with times, on this phone. Only admins need it, so the parts it
/// works with are downloaded the first time and are not in the app.
/// Each has its checksum, and more than one address where there is a second copy.
const speechFiles = {
  'words.onnx': (
    [
      'https://huggingface.co/VocaHQ/sherpa-onnx-nemo-parakeet-tdt-ctc-110m-en-int8/resolve/43869f73831659dd8b0ccee617ee42474b7aa974/model.int8.onnx',
      'https://huggingface.co/Jensen01001/openvino-nemo-parakeet-tdt-ctc-110m-int8/resolve/f6a16e3501cd83ae7d5121730452d57b46ff8d90/model.int8.onnx',
    ],
    '9177a9146cf32ee0cc8152276ef95116f312018d316be37ccf57f7efea81fc1a',
  ),
  'words.txt': (
    [
      'https://huggingface.co/csukuangfj/sherpa-onnx-nemo-parakeet_tdt_ctc_110m-en-36000/resolve/3af92f152d32c836acabf38f4c993bc96b80eb2d/tokens.txt',
      'https://huggingface.co/Jensen01001/openvino-nemo-parakeet-tdt-ctc-110m-int8/resolve/f6a16e3501cd83ae7d5121730452d57b46ff8d90/tokens.txt',
    ],
    '450e56bd2f036fe5b6aa821865838cc5aa9d8b0106134ce9a9ba0664abe6cd10',
  ),
  'voices.onnx': (
    ['https://huggingface.co/csukuangfj/speaker-embedding-models/resolve/7829dca2f727a909e19d85983779c16db91a8f98/wespeaker_en_voxceleb_CAM%2B%2B_LM.onnx'],
    '0be5daa2973ccf935ff75016ac908e78a2b8bba6b0d92a4d51474a6f4e767704',
  ),
};
const _total = 131652171 + 9953 + 29281678;

/// To take the singing out of a song.
const songFiles = {
  'vocals.onnx': (
    ['https://huggingface.co/csukuangfj/sherpa-onnx-spleeter-2stems-fp16/resolve/93ba771920ade509f8cbd6825b1a90856c797e08/vocals.fp16.onnx'],
    '24cef84aedcd1fe87c0b743ef3370ad34dc1fabf6c9014d6128a75a538c7b668',
  ),
  'music.onnx': (
    ['https://huggingface.co/csukuangfj/sherpa-onnx-spleeter-2stems-fp16/resolve/93ba771920ade509f8cbd6825b1a90856c797e08/accompaniment.fp16.onnx'],
    'd14cea55793cc531a5875f5f4da08207d1c5ab9292e8e0099a104eecb014fcc0',
  ),
};
const _songTotal = 19681017 + 19681024;

Future<Directory> _folder() async => Directory('${(await getApplicationSupportDirectory()).path}/speech').create();

/// Megabytes still to download. 0: ready.
Future<int> toDownload({bool song = false}) async {
  final dir = await _folder();
  bool all(Map<String, Object> files) => files.keys.every((f) => File('${dir.path}/$f').existsSync());
  return (all(speechFiles) ? 0 : 160) + (!song || all(songFiles) ? 0 : 40);
}

/// Downloads what is missing. Goes on from where it stopped after a cut.
Future<void> prepareToListen(void Function(double part) progress, {bool song = false}) async {
  final dir = await _folder(), client = http.Client();
  var before = 0;
  try {
    for (final MapEntry(key: name, value: (urls, sum)) in {...speechFiles, if (song) ...songFiles}.entries) {
      final done = File('${dir.path}/$name'), part = File('${dir.path}/$name.part');
      for (var tries = 0; !done.existsSync(); tries++) {
        try {
          var have = part.existsSync() ? await part.length() : 0;
          final r = await client.send(http.Request('GET', Uri.parse(urls[tries % urls.length]))..headers['Range'] = 'bytes=$have-').timeout(const Duration(seconds: 30));
          if (r.statusCode == 200) have = 0;
          if (r.statusCode == 200 || r.statusCode == 206) {
            final sink = part.openWrite(mode: have == 0 ? FileMode.write : FileMode.append);
            try {
              await for (final bytes in r.stream.timeout(const Duration(seconds: 30))) {
                sink.add(bytes);
                have += bytes.length;
                progress(min(1, (before + have) / (_total + (song ? _songTotal : 0))));
              }
            } finally {
              await sink.close();
            }
          } else if (r.statusCode != 416) {
            // 416: there is nothing left to download.
            throw HttpException('${r.statusCode}');
          }
          if ('${await sha256.bind(part.openRead()).first}' == sum) {
            await part.rename(done.path);
          } else {
            await part.delete();
            throw const HttpException('damaged');
          }
        } catch (_) {
          if (tries >= 4) rethrow;
          await Future<void>.delayed(Duration(seconds: 1 << tries));
        }
      }
      before += await done.length();
    }
  } finally {
    client.close();
  }
}

/// What is said in [pcm] (16 bit, one channel).
Future<List<Line>> listenTo(String pcm, int rate) async {
  final dir = (await _folder()).path;
  return Isolate.run(() => understand(dir, File(pcm).readAsBytesSync().buffer.asInt16List(), rate));
}

/// Takes the song in [pcm] apart, in the background. See [takeApart].
Future<void> separate(String pcm, int rate, {required String voice, required String music, required void Function(double) progress}) async {
  final dir = (await _folder()).path, port = ReceivePort(), out = port.sendPort;
  final heard = port.listen((p) => progress(p as double));
  try {
    await _apart(dir, pcm, rate, voice, music, out);
  } finally {
    await heard.cancel();
    port.close();
  }
}

// Alone, so nothing but these goes to the other isolate.
Future<void> _apart(String dir, String pcm, int rate, String voice, String music, SendPort out) =>
    Isolate.run(() => takeApart(dir, pcm, rate, voice: voice, music: music, progress: out.send));

List<Line> understand(String dir, Int16List pcm, int rate, {String? library}) {
  sherpa.initBindings(library);
  final sound = to16k(pcm, rate), length = sound.length / 16000, threads = max(1, min(4, Platform.numberOfProcessors ~/ 2));
  final words = sherpa.OfflineRecognizer(sherpa.OfflineRecognizerConfig(
    model: sherpa.OfflineModelConfig(
      nemoCtc: sherpa.OfflineNemoEncDecCtcModelConfig(model: '$dir/words.onnx'), tokens: '$dir/words.txt', numThreads: threads, debug: false,
    ),
  ));
  final tokens = <String>[], times = <double>[];
  final cuts = quietCuts(sound);
  for (var i = 0; i + 1 < cuts.length; i++) {
    final s = words.createStream()..acceptWaveform(samples: Float32List.sublistView(sound, cuts[i], cuts[i + 1]), sampleRate: 16000);
    words.decode(s);
    final r = words.getResult(s);
    tokens.addAll(r.tokens);
    times.addAll([for (final t in r.timestamps) t + cuts[i] / 16000]);
    s.free();
  }
  words.free();
  final said = sentences(tokens, times, length);
  if (said.isEmpty) return [];

  final ear = sherpa.SpeakerEmbeddingExtractor(config: sherpa.SpeakerEmbeddingExtractorConfig(model: '$dir/voices.onnx', numThreads: threads, debug: false));
  final voices = <List<double>>[], seconds = <double>[];
  for (final s in said) {
    final from = s.first.start * 16, to = max(from + 1600, s.last.end * 16);
    final part = Float32List.sublistView(sound, min(from, sound.length - 1), min(to, sound.length));
    // Under a second is too short to tell a voice, so it is repeated.
    final long = Float32List(max(16000, part.length));
    for (var i = 0; i < long.length; i++) {
      long[i] = part[i % part.length];
    }
    final stream = ear.createStream()..acceptWaveform(samples: long, sampleRate: 16000)..inputFinished();
    final v = ear.compute(stream);
    stream.free();
    final size = sqrt(v.fold(0.0, (a, b) => a + b * b));
    voices.add([for (final x in v) x / size]);
    seconds.add(part.length / 16000);
  }
  ear.free();
  return toLines(said, twoVoices(voices, seconds));
}
