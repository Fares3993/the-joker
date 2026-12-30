import 'dart:collection';
import 'dart:math';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'digits.dart';

/// One numbered card on a picture: its outline, x and y in turn, in thousandths of the picture's width and height.
typedef Spot = ({int number, List<int> at});

/// A picture made ready: in the app's colours, with the numbered cards found on it.
typedef CardPage = ({Uint8List jpg, int width, int height, List<Spot> spots});

/// Null if this is not a picture that can be read. Takes a second or two; run it in an isolate.
CardPage? readPicture(Uint8List bytes) {
  img.Image? p;
  try {
    p = img.decodeImage(bytes);
  } catch (_) {}
  if (p == null) return null;
  p = img.bakeOrientation(p);
  if (p.width > 1200) p = img.copyResize(p, width: 1200, interpolation: img.Interpolation.average);
  p = p.convert(format: img.Format.uint8, numChannels: 3);
  final small = p.width == 800 ? p : img.copyResize(p, width: 800, interpolation: p.width > 800 ? img.Interpolation.average : img.Interpolation.linear);
  final spots = findSpots(small.getBytes(order: img.ChannelOrder.rgb), small.width, small.height);
  final rgb = p.getBytes(order: img.ChannelOrder.rgb);
  recolor(rgb);
  final made = img.Image.fromBytes(width: p.width, height: p.height, bytes: rgb.buffer, bytesOffset: rgb.offsetInBytes, numChannels: 3);
  return (jpg: img.encodeJpg(made, quality: 86), width: p.width, height: p.height, spots: spots);
}

double _light(int r, int g, int b) => .3 * r + .59 * g + .11 * b;

/// Gives a printed page the paper and the ink of the grades page: the same warm paper, and wine where there was blue.
void recolor(Uint8List rgb) {
  // The paper is the middle of everything light.
  final counts = [for (var c = 0; c < 3; c++) List.filled(256, 0)];
  var n = 0;
  for (var i = 0; i < rgb.length; i += 3) {
    if (_light(rgb[i], rgb[i + 1], rgb[i + 2]) < 150) continue;
    n++;
    for (var c = 0; c < 3; c++) {
      counts[c][rgb[i + c]]++;
    }
  }
  int middle(List<int> of) {
    var at = 0;
    for (var v = 0; v < 256; v++) {
      if ((at += of[v]) * 2 >= n) return v;
    }
    return 255;
  }

  const paper = [246, 228, 196];
  final gain = [for (var c = 0; c < 3; c++) n * 3 < rgb.length / 4 ? 1.0 : (paper[c] / middle(counts[c])).clamp(.8, 1.35)];
  for (var i = 0; i < rgb.length; i += 3) {
    var r = rgb[i].toDouble(), g = rgb[i + 1].toDouble(), b = rgb[i + 2].toDouble();
    final blue = ((b - r) / 14 + .35).clamp(0.0, 1.0) * ((b - g + 12) / 14).clamp(0.0, 1.0);
    if (blue > 0) {
      // 24, 32, 58 becomes 72, 18, 32.
      final m = max(b, r);
      r += (min(255, m * 1.25) - r) * blue;
      g += (g * .55 - g) * blue;
      b += (m * .55 - b) * blue;
    }
    // Ink stays ink; only what is light takes the colour of the paper.
    final l = (_light(rgb[i], rgb[i + 1], rgb[i + 2]) / 170).clamp(0.0, 1.0);
    rgb[i] = (r * (1 + (gain[0] - 1) * l)).round().clamp(0, 255);
    rgb[i + 1] = (g * (1 + (gain[1] - 1) * l)).round().clamp(0, 255);
    rgb[i + 2] = (b * (1 + (gain[2] - 1) * l)).round().clamp(0, 255);
  }
}

/// Finds the numbered cards of a page: a dark round badge with a light number, on the edge of a framed card.
List<Spot> findSpots(Uint8List rgb, int w, int h) {
  final light = Float32List(w * h), dark = Uint8List(w * h);
  for (var i = 0; i < w * h; i++) {
    final r = rgb[i * 3], g = rgb[i * 3 + 1], b = rgb[i * 3 + 2];
    light[i] = _light(r, g, b);
    if (light[i] < 70 && b >= r - 6) dark[i] = 1;
  }
  final badges = [for (final p in _parts(dark, w, h).$2) if (_round(p, w)) p];
  if (badges.isEmpty) return [];

  final counts = List.filled(256, 0);
  var n = 0;
  for (final l in light) {
    if (l > 150) {
      counts[l.toInt()]++;
      n++;
    }
  }
  var paper = 150;
  for (var at = 0; paper < 255 && (at += counts[paper]) * 2 < n; paper++) {}

  // The frame of a card may have small gaps; the paper inside is made thinner until it holds.
  final found = List<List<int>?>.filled(badges.length, null);
  for (final part in [.8, .72]) {
    var inside = Uint8List.fromList([for (final l in light) l > paper * part ? 1 : 0]);
    for (var thin = 0; thin < 4 && found.contains(null); thin++) {
      if (thin > 0) inside = _thinner(inside, w, h);
      final (label, parts) = _parts(inside, w, h);
      final own = <int, int>{}, shared = <int>{};
      for (final (i, b) in badges.indexed) {
        final r = (b.right - b.left) / 2, cx = (b.left + b.right) ~/ 2, cy = (b.top + b.bottom) ~/ 2;
        int? best;
        for (var y = (cy + 1.2 * r).toInt(); y < min(h, cy + 2.6 * r); y++) {
          for (var x = max(0, (cx - r).toInt()); x < min(w, cx + r); x++) {
            final l = label[y * w + x];
            if (l == 0) continue;
            final p = parts[l - 1];
            if (p.count > .008 * w * h && p.count < .2 * w * h && (best == null || p.count > parts[best - 1].count)) best = l;
          }
        }
        if (best == null) continue;
        if (own.values.contains(best)) shared.add(best);
        own[i] = best;
      }
      for (final MapEntry(key: i, value: l) in own.entries) {
        if (found[i] == null && !shared.contains(l)) found[i] = _outline(label, l, parts[l - 1], badges[i], w, h);
      }
    }
  }

  final read = [for (final b in badges) _number(light, b, w)], out = <Spot>[], used = <int>{};
  // A number that was read twice, or not at all, gets one that is free: the admin sees and corrects it.
  for (final (i, r) in read.indexed) {
    if (r != null && used.add(r) && found[i] != null) out.add((number: r, at: found[i]!));
  }
  final done = {for (final s in out) s.at};
  for (final at in found) {
    if (at == null || done.contains(at)) continue;
    var free = 1;
    while (used.contains(free)) {
      free++;
    }
    used.add(free);
    out.add((number: free, at: at));
  }
  return out..sort((a, b) => a.number - b.number);
}

class _Part {
  _Part(this.label);
  final int label;
  int left = 1 << 30, top = 1 << 30, right = 0, bottom = 0, count = 0;
  late List<bool> full;
}

/// The connected parts of [mask]: which one each point is in, from 1, and their boxes.
(Int32List, List<_Part>) _parts(Uint8List mask, int w, int h) {
  final label = Int32List(w * h), out = <_Part>[], todo = Queue<int>();
  for (var from = 0; from < w * h; from++) {
    if (mask[from] == 0 || label[from] != 0) continue;
    final p = _Part(out.length + 1);
    out.add(p);
    label[from] = p.label;
    todo.add(from);
    while (todo.isNotEmpty) {
      final i = todo.removeLast(), x = i % w, y = i ~/ w;
      p.count++;
      p.left = min(p.left, x);
      p.right = max(p.right, x + 1);
      p.top = min(p.top, y);
      p.bottom = max(p.bottom, y + 1);
      void go(int j) {
        if (mask[j] == 1 && label[j] == 0) {
          label[j] = p.label;
          todo.add(j);
        }
      }

      if (x > 0) go(i - 1);
      if (x < w - 1) go(i + 1);
      if (y > 0) go(i - w);
      if (y < h - 1) go(i + w);
    }
  }
  // Only small ones can be badges; those keep their shape.
  for (final p in out) {
    if (!_small(p, w)) continue;
    final pw = p.right - p.left;
    p.full = [for (var y = p.top; y < p.bottom; y++) for (var x = p.left; x < p.right; x++) label[y * w + x] == p.label];
    _fill(p.full, pw, p.bottom - p.top);
  }
  return (label, out);
}

bool _small(_Part p, int w) {
  final pw = p.right - p.left, ph = p.bottom - p.top;
  return pw > .03 * w && pw < .14 * w && pw < ph * 1.25 && ph < pw * 1.25;
}

/// Closes the holes: everything that cannot be reached from the edge.
void _fill(List<bool> full, int w, int h) {
  final outside = List.filled(w * h, false), todo = <int>[];
  void go(int x, int y) {
    if (x < 0 || y < 0 || x >= w || y >= h || full[y * w + x] || outside[y * w + x]) return;
    outside[y * w + x] = true;
    todo.add(y * w + x);
  }

  for (var x = 0; x < w; x++) {
    go(x, 0);
    go(x, h - 1);
  }
  for (var y = 0; y < h; y++) {
    go(0, y);
    go(w - 1, y);
  }
  while (todo.isNotEmpty) {
    final i = todo.removeLast(), x = i % w, y = i ~/ w;
    go(x - 1, y);
    go(x + 1, y);
    go(x, y - 1);
    go(x, y + 1);
  }
  for (var i = 0; i < w * h; i++) {
    full[i] = !outside[i];
  }
}

bool _round(_Part p, int width) {
  if (!_small(p, width)) return false;
  final w = p.right - p.left, h = p.bottom - p.top;
  var both = 0, any = 0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final a = p.full[y * w + x], b = pow((x + .5) * 2 / w - 1, 2) + pow((y + .5) * 2 / h - 1, 2) <= 1;
      if (a && b) both++;
      if (a || b) any++;
    }
  }
  return both > any * .85;
}

Uint8List _thinner(Uint8List m, int w, int h) {
  final out = Uint8List(w * h);
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1, i = y * w + 1; x < w - 1; x++, i++) {
      if (m[i] + m[i - 1] + m[i + 1] + m[i - w] + m[i + w] == 5) out[i] = 1;
    }
  }
  return out;
}

/// The farthest points of a card, with its badge, in sixteen directions.
List<int> _outline(Int32List label, int l, _Part card, _Part badge, int w, int h) {
  final all = [(badge.left, badge.top), (badge.right, badge.top), (badge.left, badge.bottom), (badge.right, badge.bottom)];
  for (var y = card.top; y < card.bottom; y++) {
    int? first, last;
    for (var x = card.left; x < card.right; x++) {
      if (label[y * w + x] != l) continue;
      first ??= x;
      last = x;
    }
    if (first != null) all.addAll([(first, y), (last!, y)]);
  }
  final out = <(int, int)>[];
  for (var k = 0; k < 16; k++) {
    final dx = cos(k * pi / 8), dy = sin(k * pi / 8);
    final far = all.reduce((a, b) => a.$1 * dx + a.$2 * dy >= b.$1 * dx + b.$2 * dy ? a : b);
    if (out.isEmpty || (out.last != far && out.first != far)) out.add(far);
  }
  return [for (final (x, y) in out) ...[(x * 1000 / w).round(), (y * 1000 / h).round()]];
}

/// The number on a badge, or null if it cannot be read.
int? _number(Float32List light, _Part b, int width) {
  final w = b.right - b.left, h = b.bottom - b.top, ink = Float32List(w * h), mask = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      if (pow((x + .5) * 2 / w - 1, 2) + pow((y + .5) * 2 / h - 1, 2) > .67) continue;
      final v = ((light[(b.top + y) * width + b.left + x] - 60) / 120).clamp(0.0, 1.0);
      ink[y * w + x] = v;
      if (v > .4) mask[y * w + x] = 1;
    }
  }
  final (_, parts) = _parts(mask, w, h);
  final digits = <_Part>[];
  for (final p in [for (final p in parts) if (p.count > w * h * .003) p]..sort((a, b) => a.left - b.left)) {
    final last = digits.lastOrNull;
    // A thin line in a digit may be broken: what is above or below belongs to it.
    if (last != null && min(last.right, p.right) - p.left > .4 * min(last.right - last.left, p.right - p.left)) {
      last.right = max(last.right, p.right);
      last.top = min(last.top, p.top);
      last.bottom = max(last.bottom, p.bottom);
    } else {
      digits.add(p);
    }
  }
  digits.removeWhere((d) => d.bottom - d.top < h * .22);
  // Two digits that touch are cut apart where there is the least ink.
  if (digits.length == 1 && digits.single.right - digits.single.left > (digits.single.bottom - digits.single.top) * .92) {
    final d = digits.single, wide = d.right - d.left;
    double column(int x) {
      var sum = 0.0;
      for (var y = d.top; y < d.bottom; y++) {
        sum += ink[y * w + x];
      }
      return sum;
    }

    var cut = d.left + wide ~/ 2;
    for (var x = d.left + wide ~/ 4; x < d.right - wide ~/ 4; x++) {
      if (column(x) < column(cut)) cut = x;
    }
    _Part half(int from, int to) {
      final p = _Part(d.label)..top = d.bottom..bottom = d.top..left = to..right = from;
      for (var y = d.top; y < d.bottom; y++) {
        for (var x = from; x < to; x++) {
          if (mask[y * w + x] == 0) continue;
          p.top = min(p.top, y);
          p.bottom = max(p.bottom, y + 1);
          p.left = min(p.left, x);
          p.right = max(p.right, x + 1);
        }
      }
      return p;
    }

    digits.replaceRange(0, 1, [half(d.left, cut), half(cut, d.right)]);
  }
  if (digits.isEmpty || digits.length > 2 || digits.any((d) => d.right <= d.left || d.bottom <= d.top)) return null;
  var out = 0;
  for (final d in digits) {
    final dw = d.right - d.left, dh = d.bottom - d.top, shape = List.filled(12 * 18, 0.0);
    for (var y = 0; y < 18; y++) {
      for (var x = 0; x < 12; x++) {
        // The middle of each of the points, between its four neighbours.
        final fx = ((x + .5) * dw / 12 - .5).clamp(0.0, dw - 1.0), fy = ((y + .5) * dh / 18 - .5).clamp(0.0, dh - 1.0);
        double at(int px, int py) {
          return ink[(d.top + min<int>(py, dh - 1)) * w + d.left + min<int>(px, dw - 1)];
        }

        final ix = fx.floor(), iy = fy.floor(), tx = fx - ix, ty = fy - iy;
        shape[y * 12 + x] = (at(ix, iy) * (1 - tx) + at(ix + 1, iy) * tx) * (1 - ty) + (at(ix, iy + 1) * (1 - tx) + at(ix + 1, iy + 1) * tx) * ty;
      }
    }
    var best = 0, least = double.infinity;
    for (var n = 0; n < 10; n++) {
      for (final (points, wide) in digitShapes[n]) {
        var off = .35 * (dw / dh - wide).abs();
        for (var i = 0; i < shape.length; i++) {
          off += (shape[i] - int.parse(points[i], radix: 16) / 15).abs() / shape.length;
        }
        if (off < least) {
          least = off;
          best = n;
        }
      }
    }
    if (least > .32) return null;
    out = out * 10 + best;
  }
  return out == 0 ? null : out;
}

/// The number of the card at ([x], [y]), in thousandths of the picture. A little outside a card still counts.
int? spotAt(List<Spot> spots, double x, double y) {
  int? best;
  var least = 25.0;
  for (final s in spots) {
    final n = s.at.length ~/ 2;
    var inside = false, off = double.infinity;
    for (var i = 0, j = n - 1; i < n; j = i++) {
      final ax = s.at[i * 2], ay = s.at[i * 2 + 1], bx = s.at[j * 2], by = s.at[j * 2 + 1];
      if ((ay > y) != (by > y) && x < (bx - ax) * (y - ay) / (by - ay) + ax) inside = !inside;
      final len = pow(bx - ax, 2) + pow(by - ay, 2), t = len == 0 ? 0.0 : (((x - ax) * (bx - ax) + (y - ay) * (by - ay)) / len).clamp(0.0, 1.0);
      off = min(off, sqrt(pow(x - ax - t * (bx - ax), 2) + pow(y - ay - t * (by - ay), 2)));
    }
    // Deepest inside wins where two cards overlap.
    final d = inside ? -off : off;
    if (d < least) {
      least = d;
      best = s.number;
    }
  }
  return best;
}
