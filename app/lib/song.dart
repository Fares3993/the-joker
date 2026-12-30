import 'dart:ffi';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

/// Takes a song apart into the singing and the music. The library that writes the words can do
/// this too, but its Dart side does not offer it, so it is called directly here
/// (sherpa-onnx 2.0.4, `c-api.h`, `SherpaOnnxOfflineSourceSeparation…`).
final class _Config extends Struct {
  external Pointer<Utf8> vocals, music, other;
  @Int32()
  external int threads;
  @Int32()
  external int debug;
  external Pointer<Utf8> provider;
}

final class _Stem extends Struct {
  external Pointer<Pointer<Float>> samples;
  @Int32()
  external int channels;
  @Int32()
  external int n;
}

final class _Output extends Struct {
  external Pointer<_Stem> stems;
  @Int32()
  external int count;
  @Int32()
  external int rate;
}

/// What [takeApart] writes.
const songRate = 44100;

/// Writes [pcm] (16 bit, one channel) without the singing to [music], and with the music turned
/// down to [voice], both at [songRate]. Some music is left there on purpose: words are recognised
/// better than from the singing alone. The models are in [dir].
void takeApart(String dir, String pcm, int rate, {required String voice, required String music, String? library, void Function(double)? progress}) {
  final lib = DynamicLibrary.open(library ?? 'libsherpa-onnx-c-api.so');
  final create = lib.lookupFunction<Pointer<Void> Function(Pointer<_Config>), Pointer<Void> Function(Pointer<_Config>)>('SherpaOnnxCreateOfflineSourceSeparation');
  final destroy = lib.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>('SherpaOnnxDestroyOfflineSourceSeparation');
  final process = lib.lookupFunction<Pointer<_Output> Function(Pointer<Void>, Pointer<Pointer<Float>>, Int32, Int32, Int32),
      Pointer<_Output> Function(Pointer<Void>, Pointer<Pointer<Float>>, int, int, int)>('SherpaOnnxOfflineSourceSeparationProcess');
  final free = lib.lookupFunction<Void Function(Pointer<_Output>), void Function(Pointer<_Output>)>('SherpaOnnxDestroySourceSeparationOutput');

  final sound = File(pcm).readAsBytesSync().buffer.asInt16List();
  final arena = Arena(), outs = [File(voice).openSync(mode: FileMode.write), File(music).openSync(mode: FileMode.write)];
  Pointer<Void> engine = nullptr;
  try {
    final config = arena<_Config>();
    config.ref
      ..vocals = '$dir/vocals.onnx'.toNativeUtf8(allocator: arena)
      ..music = '$dir/music.onnx'.toNativeUtf8(allocator: arena)
      ..other = ''.toNativeUtf8(allocator: arena)
      ..threads = max(1, min(4, Platform.numberOfProcessors ~/ 2))
      ..debug = 0
      ..provider = 'cpu'.toNativeUtf8(allocator: arena);
    engine = create(config);
    if (engine == nullptr) throw StateError('separation');
    // Nine seconds at a time, so a long song does not fill the memory. Each piece also hears a
    // second before and after itself, so the joins cannot be heard. The models work on 11.9
    // seconds at once: a little over that takes twice the memory and the time.
    const piece = 9;
    final samples = arena<Float>((piece + 2) * rate), channels = arena<Pointer<Float>>(2);
    channels[0] = channels[1] = samples;
    final seconds = (sound.length / rate).ceil();
    for (var at = 0; at < seconds; at += piece) {
      final before = at == 0 ? 0 : 1, from = (at - before) * rate, n = min(sound.length, (at + piece + 1) * rate) - from;
      final own = min(sound.length, (at + piece) * rate) - at * rate;
      final wanted = (own * songRate / rate).round();
      final data = samples.asTypedList(n);
      for (var i = 0; i < n; i++) {
        data[i] = sound[from + i] / 32768;
      }
      final out = process(engine, channels, 2, n, rate);
      if (out == nullptr) throw StateError('separation');
      try {
        final skip = before * songRate;
        Float32List one(_Stem s) {
          final l = s.samples[0].asTypedList(s.n), r = s.samples[s.channels - 1].asTypedList(s.n), v = Float32List(wanted);
          for (var i = 0; i < min(wanted, s.n - skip); i++) {
            v[i] = (l[skip + i] + r[skip + i]) / 2;
          }
          return v;
        }

        void write(RandomAccessFile f, double Function(int) at) {
          final v = Int16List(wanted);
          for (var i = 0; i < wanted; i++) {
            v[i] = (at(i) * 32767).round().clamp(-32768, 32767);
          }
          f.writeFromSync(v.buffer.asUint8List());
        }

        final sung = one(out.ref.stems.ref), rest = one((out.ref.stems + 1).ref);
        write(outs[0], (i) => sung[i] + .3 * rest[i]);
        write(outs[1], (i) => rest[i]);
      } finally {
        free(out);
      }
      progress?.call(min(1, (at + piece) / seconds));
    }
  } finally {
    if (engine != nullptr) destroy(engine);
    arena.releaseAll();
    for (final f in outs) {
      f.closeSync();
    }
  }
}
