import 'dart:math';
import 'dart:typed_data';

/// What is said in a video: who says which words, and when. Times are milliseconds.
class Word {
  const Word(this.text, this.start, this.end);
  final String text;
  final int start, end;
}

class Line {
  const Line(this.who, this.words, [this.place]);

  /// 0 or 1. In a song also 2: both together.
  final int who;

  /// In a song: where the cartoon is during this line, if an admin chose it (`Place`).
  final int? place;
  final List<Word> words;
  int get start => words.first.start;
  int get end => words.last.end;
  String get text => words.map((w) => w.text).join(' ');
  Line by(int who) => Line(who, words, place);
  Line at(int? place) => Line(who, words, place);

  Map<String, dynamic> toMap() => {
    'who': who, 'text': text, 'start': [for (final w in words) w.start], 'end': [for (final w in words) w.end],
    'place': ?place,
  };

  static Line fromMap(Map m) {
    final t = '${m['text']}'.split(' '), s = m['start'] as List, e = m['end'] as List;
    return Line(m['who'], [for (var i = 0; i < min(t.length, s.length); i++) Word(t[i], s[i], e[i])], m['place']);
  }
}

/// Sentences, from the pieces of words the recogniser gives with the second each begins.
List<List<Word>> sentences(List<String> tokens, List<double> times, double length) {
  final words = <(String, double, double)>[];
  for (var i = 0; i < tokens.length; i++) {
    final t = tokens[i].replaceAll('▁', ' '), sound = RegExp('[A-Za-z0-9]').hasMatch(t);
    if (words.isEmpty || (t.startsWith(' ') && sound)) {
      if (t.trim().isEmpty) continue;
      words.add((t.trim(), times[i], times[i]));
    } else {
      final w = words.last;
      words.last = (w.$1 + t.trim(), w.$2, sound ? times[i] : w.$3);
    }
  }
  final out = <List<Word>>[<Word>[]];
  var last = 0.0, before = 0.0;
  for (var i = 0; i < words.length; i++) {
    final (text, first, lastSound) = words[i];
    // A piece is reported about a tenth of a second after it can be heard.
    final start = max(last, first - .1), next = i + 1 < words.length ? max(start, words[i + 1].$2 - .1) : length;
    final end = max(start + .08, min(next, lastSound + .32));
    if (out.last.isNotEmpty && (RegExp(r'[.?!]"?$').hasMatch(out.last.last.text) || words[i].$2 - before > .55)) out.add([]);
    out.last.add(Word(text, (start * 1000).round(), (end * 1000).round()));
    last = end;
    before = lastSound;
  }
  return out.last.isEmpty ? [] : out;
}

/// Splits sentences between two voices, given how each one sounds ([voices], unit vectors)
/// and how long it is. The first voice is 0. All 0 if it sounds like one person.
List<int> twoVoices(List<List<double>> voices, List<double> seconds) {
  final n = voices.length;
  if (n < 2) return List.filled(n, 0);
  final weight = [for (final s in seconds) sqrt(s.clamp(.1, 2))], all = weight.reduce((a, b) => a + b), size = voices.first.length;
  List<double> sum(List<int> who, int g) {
    final v = List.filled(size, 0.0);
    for (var i = 0; i < n; i++) {
      if (who[i] != g) continue;
      for (var k = 0; k < size; k++) {
        v[k] += voices[i][k] * weight[i];
      }
    }
    return v;
  }

  double dot(List<double> a, List<double> b) {
    var d = 0.0;
    for (var k = 0; k < size; k++) {
      d += a[k] * b[k];
    }
    return d;
  }

  double score(List<int> who) {
    if (!who.contains(0) || !who.contains(1)) return -1;
    final a = sum(who, 0), b = sum(who, 1);
    var same = 0;
    for (var i = 1; i < n; i++) {
      if (who[i] == who[i - 1]) same++;
    }
    // People usually take turns.
    return (sqrt(dot(a, a)) + sqrt(dot(b, b))) / all - .02 * same / (n - 1);
  }

  var best = List.filled(n, 0);
  var top = -1.0;
  final random = Random(7);
  for (var round = 0; round < 24; round++) {
    final List<int> who;
    if (round == 0) {
      who = [for (var i = 0; i < n; i++) i % 2];
    } else {
      final a = random.nextInt(n), b = (a + 1 + random.nextInt(n - 1)) % n;
      who = [for (final v in voices) dot(v, voices[a]) >= dot(v, voices[b]) ? 0 : 1];
    }
    var s = score(who);
    for (var moved = true; moved;) {
      moved = false;
      for (var i = 0; i < n; i++) {
        who[i] = 1 - who[i];
        final t = score(who);
        if (t > s + 1e-9) {
          s = t;
          moved = true;
        } else {
          who[i] = 1 - who[i];
        }
      }
    }
    if (s > top) {
      top = s;
      best = who;
    }
  }
  if (top < 0) return List.filled(n, 0);
  final a = sum(best, 0), b = sum(best, 1);
  if (dot(a, b) / sqrt(dot(a, a) * dot(b, b)) > .8) return List.filled(n, 0);
  return best.first == 0 ? best : [for (final w in best) 1 - w];
}

/// Sentences one person says in a row become one line, up to a length that is easy to repeat.
List<Line> toLines(List<List<Word>> said, List<int> who) {
  final out = <Line>[];
  for (var i = 0; i < said.length; i++) {
    final last = out.lastOrNull;
    if (last != null && last.who == who[i] && last.words.length + said[i].length <= 14 && said[i].first.start - last.end < 900) {
      out.last = Line(last.who, [...last.words, ...said[i]]);
    } else {
      out.add(Line(who[i], said[i]));
    }
  }
  return out;
}

/// The same moment of the video with other words: corrected words keep their times,
/// new ones share the room between the words around them. Null if nothing is left.
Line? retext(Line line, String text) {
  final now = text.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList(), old = line.words;
  if (now.isEmpty) return null;
  if (now.length == old.length) return Line(line.who, [for (var i = 0; i < now.length; i++) Word(now[i], old[i].start, old[i].end)], line.place);
  String plain(String s) => s.toLowerCase().replaceAll(RegExp(r"[^a-z0-9']"), '');
  // The longest run of words that are in both, in order.
  final best = List.generate(old.length + 1, (_) => List.filled(now.length + 1, 0));
  for (var i = old.length - 1; i >= 0; i--) {
    for (var j = now.length - 1; j >= 0; j--) {
      best[i][j] = plain(old[i].text) == plain(now[j]) ? best[i + 1][j + 1] + 1 : max(best[i + 1][j], best[i][j + 1]);
    }
  }
  final kept = <int, Word>{};
  for (var i = 0, j = 0; i < old.length && j < now.length;) {
    if (plain(old[i].text) == plain(now[j])) {
      kept[j++] = old[i++];
    } else {
      best[i + 1][j] >= best[i][j + 1] ? i++ : j++;
    }
  }
  final out = <Word>[];
  for (var j = 0; j < now.length;) {
    if (kept[j] case final w?) {
      out.add(Word(now[j++], w.start, w.end));
      continue;
    }
    var k = j;
    while (k < now.length && !kept.containsKey(k)) {
      k++;
    }
    final from = out.lastOrNull?.end ?? line.start, to = max(from, kept[k]?.start ?? line.end);
    final letters = [for (var i = j; i < k; i++) now[i].length + 1], all = letters.reduce((a, b) => a + b);
    var at = 0;
    for (var i = j; i < k; i++) {
      final s = from + (to - from) * at ~/ all;
      at += letters[i - j];
      out.add(Word(now[i], s, from + (to - from) * at ~/ all));
    }
    j = k;
  }
  return Line(line.who, out, line.place);
}

/// Two lines from one, cut before word [at].
(Line, Line) split(Line line, int at) => (Line(line.who, line.words.sublist(0, at), line.place), Line(line.who, line.words.sublist(at), line.place));

/// The right words of a song, one line of [text] for each line, with the times of what was
/// heard ([heard], not empty). Empty lines are left out.
List<Line> fit(List<Line> heard, String text) {
  final rows = [for (final r in text.split('\n')) r.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length]..removeWhere((n) => n == 0);
  final all = retext(Line(0, [for (final l in heard) ...l.words]), text);
  if (all == null) return heard;
  final out = <Line>[];
  var at = 0;
  for (final n in rows) {
    final words = all.words.sublist(at, at += n);
    // Whoever was heard for most of it.
    final time = [0, 0, 0];
    for (final l in heard) {
      time[l.who] += max(0, min(l.end, words.last.end) - max(l.start, words.first.start));
    }
    out.add(Line(time.indexOf(time.reduce(max)), words));
  }
  return out;
}

/// 16 bit sound at any rate, as the 16000 Hz the recogniser wants.
Float32List to16k(Int16List pcm, int rate) {
  if (rate == 16000) return Float32List.fromList([for (final v in pcm) v / 32768]);
  final step = rate / 16000, cut = min(1.0, 16000 / rate) * .94, half = (16 / cut).ceil();
  final out = Float32List((pcm.length / step).floor());
  // Few different positions between samples, so the filters are worked out once.
  const phases = 64;
  final filters = List.generate(phases, (p) => Float64List.fromList([
    for (var k = -half + 1; k <= half; k++)
      () {
        final x = k - p / phases, a = pi * x * cut;
        return (x == 0 ? 1.0 : sin(a) / a) * cut * (.5 + .5 * cos(pi * x / (half + 1)));
      }(),
  ]));
  for (var i = 0; i < out.length; i++) {
    final at = i * step, base = at.floor(), f = filters[((at - base) * phases).floor()];
    var v = 0.0;
    for (var k = 0; k < f.length; k++) {
      final j = base + k - half + 1;
      if (j >= 0 && j < pcm.length) v += pcm[j] * f[k];
    }
    out[i] = v / 32768;
  }
  return out;
}

/// Where to cut long sound so no piece is over 30 seconds: at the quietest moment near the end.
List<int> quietCuts(Float32List sound) {
  final cuts = [0];
  while (sound.length - cuts.last > 30 * 16000) {
    var best = cuts.last + 30 * 16000, low = double.infinity;
    for (var at = cuts.last + 18 * 16000; at < cuts.last + 30 * 16000 - 3200; at += 800) {
      var e = 0.0;
      for (var i = at; i < at + 3200; i++) {
        e += sound[i] * sound[i];
      }
      if (e < low) {
        low = e;
        best = at + 1600;
      }
    }
    cuts.add(best);
  }
  return cuts..add(sound.length);
}
