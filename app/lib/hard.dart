import 'rush.dart' show RushWord, rushKey;
import 'scene.dart' show loadSingers, saveSingers;

/// The words of Joker Rush a person did not know, on this phone. A word leaves after they knew it twice.
class HardWords {
  HardWords._(this._id, this._all);
  final String _id;
  final Map<String, ({RushWord word, String from, int known})> _all;

  /// How often someone must know a word before it is not hard any more.
  static const _enough = 2;

  static Future<HardWords> load(String? user) async {
    final id = 'hard-$user';
    return HardWords._(id, {
      for (final line in await loadSingers(id) ?? const <String>[])
        if (line.split('\t') case [final en, final ar, final from, final known]) rushKey(en): (word: (en: en, ar: ar), from: from, known: int.tryParse(known) ?? 0),
    });
  }

  /// All of them, or those of one lecture.
  List<RushWord> words([String? from]) => [for (final h in _all.values) if (from == null || h.from == from) h.word];

  /// Writes down whether they knew [word]. [from]: its lecture, when it is asked there.
  void mark(RushWord word, String? from, {required bool knew}) {
    final key = rushKey(word.en), old = _all[key];
    if (knew && old == null) return;
    if (knew && old!.known + 1 >= _enough) {
      _all.remove(key);
    } else {
      _all[key] = (word: word, from: from ?? old?.from ?? '', known: knew ? old!.known + 1 : 0);
    }
    saveSingers(_id, [for (final h in _all.values) [h.word.en, h.word.ar, h.from, '${h.known}'].join('\t')]).ignore();
  }
}
