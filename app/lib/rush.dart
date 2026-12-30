import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'backend.dart';
import 'celebrate.dart';
import 'scene.dart' show loadSingers, saveSingers;
import 'course.dart';
import 'theme.dart';

/// A word of Joker Rush and its meaning in Arabic.
typedef RushWord = ({String en, String ar});
List<RushWord> rushWords(Map page) => [for (final w in page['words'] as List) (en: '${w['en']}', ar: '${w['ar']}')];

const answerTime = Duration(seconds: 3), _showTime = Duration(milliseconds: 2500);
const _most = 300;
const _arabic = 'PlexArabic';

/// Every word once, in any order. A coin decides each time which language is asked, so nobody can guess what comes.
List<(RushWord, bool arabic)> rushRound(List<RushWord> words, Random random) => [for (final w in [...words]..shuffle(random)) (w, random.nextBool())];

/// The same word however it was typed.
String rushKey(String en) => en.toLowerCase().replaceAll('’', "'").replaceAll(RegExp(r'\s+'), ' ').trim();

bool _isArabic(String s) => RegExp(r'[\u0621-\u064A]').hasMatch(s);

/// Reads what an admin wrote or pasted: words with their meanings, in either order, one on each line or
/// after each other ("Dog = كلب, Cat قطة"). A word alone has an empty meaning. What cannot be read is in the second list.
(List<RushWord>, List<String>) readRush(String text) {
  const english = r"[A-Za-z][A-Za-z0-9 '’/().-]*", arabic = r'[\u0600-\u06FF][^A-Za-z]*', gap = r'[^A-Za-z\u0600-\u06FF]*';
  final words = <RushWord>[], left = <String>[];
  String clean(String s) => s.replaceAll(RegExp(r'\s+'), ' ').replaceAll(RegExp(r'^[\s\d.,،؛;:=|/-]+|[\s\d.,،؛;:=|/-]+$'), '').trim();
  void add(String en, String ar) {
    en = clean(en);
    words.add((en: en[0].toUpperCase() + en.substring(1), ar: clean(ar)));
  }

  for (final line in text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty)) {
    if (!line.contains(RegExp('[A-Za-z]'))) {
      left.add(line);
    } else if (!_isArabic(line)) {
      for (final w in line.split(RegExp('[,;]+'))) {
        RegExp('^[^A-Za-z]*$english\$').hasMatch(w.trim()) ? add(w, '') : (w.trim().isEmpty ? null : left.add(w.trim()));
      }
    } else {
      final first = line.indexOf(RegExp(r'[A-Za-z\u0600-\u06FF]')), turned = _isArabic(line[first]);
      for (final m in RegExp(turned ? '($arabic)($english)' : '($english)$gap($arabic)').allMatches(line)) {
        turned ? add(m[2]!, m[1]!) : add(m[1]!, m[2]!);
      }
    }
  }
  return (words, left);
}

/// The words of one lecture. [all] is what the admin wrote; students get those that no lecture before it has.
typedef RushList = ({int level, int lecture, List<RushWord> all, Map page});

/// The words of every lecture of every level, in the order of the course.
Future<List<RushList>> allRush(Backend api) async {
  final place = {for (final l in levelsOf(await api.call('course'))) l.id: l.number};
  return [
    for (final r in await api.call('admin_rush') as List)
      if (place.containsKey(r['level'])) (level: r['level'], lecture: r['lecture'], all: rushWords({'words': r['page']['all'] ?? r['page']['words']}), page: r['page'] as Map),
  ]..sort((a, b) => a.level != b.level ? place[a.level]!.compareTo(place[b.level]!) : a.lecture.compareTo(b.lecture));
}

/// The words of [lists] that no list before has, each list as its students get it.
List<List<RushWord>> withoutRepeats(List<RushList> lists) {
  final seen = <String>{};
  return [for (final l in lists) [for (final w in l.all) if (_isArabic(w.ar) && seen.add(rushKey(w.en))) w]];
}

List<Map> _plain(List<RushWord> words) => [for (final w in words) {'en': w.en, 'ar': w.ar}];

/// Puts every lecture right after one of them, or the levels, changed. Gives how many words later lectures lost.
Future<int> tidyRush(Backend api) async {
  final lists = await allRush(api), right = withoutRepeats(lists);
  var lost = 0;
  for (final (i, l) in lists.indexed) {
    final before = {for (final w in rushWords(l.page)) rushKey(w.en)}, now = {for (final w in right[i]) rushKey(w.en)};
    if (before.length == now.length && before.containsAll(now)) continue;
    lost += before.difference(now).length;
    await api.call('admin_save_scene', {'p_level': l.level, 'p_lecture': l.lecture, 'p_kind': 'rush', 'p_id': 'page', 'p_scene': {
      'words': _plain(right[i]), 'all': _plain(l.all), 'made': DateTime.now().millisecondsSinceEpoch,
    }});
  }
  return lost;
}

/// Joker Rush of a lecture: loads its words, for admins with a way to change them.
class LectureRush extends StatefulWidget {
  const LectureRush(this.api, this.level, this.lecture, {super.key, this.edit = false});
  final Backend api;
  final Level level;
  final int lecture;
  final bool edit;
  @override
  State<LectureRush> createState() => _LectureRushState();
}

class _LectureRushState extends State<LectureRush> {
  Map? _page;
  bool _loaded = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final all = await widget.api.call('lecture', {'p_level': widget.level.id, 'p_lecture': widget.lecture});
      if (mounted) setState(() { _page = all['rush']?['page'] as Map?; _loaded = true; });
    } catch (e) {
      if (mounted && !_loaded) setState(() => _error = errorText(e));
    }
  }

  Future<void> _edit() async {
    final page = _page;
    final saved = await Navigator.push(context, MaterialPageRoute<bool>(builder: (_) => RushEditor(widget.api, widget.level, widget.lecture, page)));
    if (saved == true && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final page = _page, words = page == null ? const <RushWord>[] : rushWords(page);
    if (words.isNotEmpty) return RushScreen(words, key: ValueKey(page!['made']), id: 'rush-${widget.api.userId}-${widget.level.id}-${widget.lecture}', onEdit: widget.edit ? _edit : null);
    return Scaffold(
      appBar: AppBar(backgroundColor: stage, surfaceTintColor: Colors.transparent, foregroundColor: cream, title: Text('Joker Rush', style: title(22))),
      body: Center(child: Padding(
        padding: const EdgeInsets.all(32),
        child: _error != null
            ? Column(mainAxisSize: MainAxisSize.min, children: [Text(_error!, textAlign: TextAlign.center), TextButton(onPressed: _load, child: const Text('Try again'))])
            : !_loaded ? const CircularProgressIndicator()
            : Column(mainAxisSize: MainAxisSize.min, children: [
                const Hat(width: 120),
                const SizedBox(height: 22),
                Text(!widget.edit ? 'Nothing here yet.' : page != null ? 'All of its words are in lectures before it.' : 'No words yet. Write English words with their Arabic meanings, and the Joker asks for them.', textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, height: 1.55, color: soft)),
                if (widget.edit) ...[
                  const SizedBox(height: 22),
                  FilledButton.icon(onPressed: _edit, icon: const Icon(Icons.bolt, color: ink), label: Text(page == null ? 'Add words' : 'Edit the words')),
                ],
              ]),
      )),
    );
  }
}

enum _Step { ready, asking, answer, done }

/// The Joker asks, waits three seconds, shows the answer and goes on. Nothing is graded.
/// Every word comes once before any comes again, also when the student leaves and plays on another day.
class RushScreen extends StatefulWidget {
  const RushScreen(this.words, {super.key, this.id = 'rush', this.onEdit, this.random});
  final List<RushWord> words;

  /// Where this phone keeps the words that were asked.
  final String id;

  /// For admins.
  final VoidCallback? onEdit;
  final Random? random;
  @override
  State<RushScreen> createState() => _RushScreenState();
}

class _RushScreenState extends State<RushScreen> with SingleTickerProviderStateMixin {
  late final _random = widget.random ?? Random();
  // Keeps its real length on phones where animations are turned off.
  late final _time = AnimationController(vsync: this, animationBehavior: AnimationBehavior.preserve)
    ..addStatusListener((s) { if (s == AnimationStatus.completed) _next(); });
  _Step _step = _Step.ready;
  List<(RushWord, bool)> _round = const [];
  int _at = 0;
  bool _paused = false;

  /// The words that had their turn since every word last had one.
  Set<String>? _asked;
  String? _last;
  List<RushWord> get _left => [for (final w in widget.words) if (!_asked!.contains(rushKey(w.en))) w];
  int get _before => widget.words.length - _round.length;

  @override
  void initState() {
    super.initState();
    loadSingers(widget.id).then((kept) { if (mounted) setState(() => _asked = {...?kept}); });
  }

  void _keep() => saveSingers(widget.id, [..._asked!]).ignore();

  @override
  void dispose() {
    _time.dispose();
    Device.stayAwake(false).ignore();
    super.dispose();
  }

  void _start() {
    Device.stayAwake(true).ignore(); // nobody touches the phone while it asks
    if (_left.isEmpty) _asked!.clear();
    final round = rushRound(_left, _random);
    // The last word of the time before does not come straight again.
    if (round.length > 1 && rushKey(round.first.$1.en) == _last) round.add(round.removeAt(0));
    setState(() { _round = round; _at = 0; });
    _go(_Step.asking);
  }

  void _go(_Step s) {
    setState(() { _step = s; _paused = false; });
    if (s == _Step.done) {
      _time.stop();
      Device.stayAwake(false).ignore();
      return;
    }
    _time.duration = s == _Step.asking ? answerTime : _showTime;
    _time.forward(from: 0);
  }

  /// The answer after the question, and the next question after the answer.
  void _next() {
    if (_step == _Step.asking) {
      HapticFeedback.mediumImpact();
      _asked!.add(_last = rushKey(_round[_at].$1.en));
      _keep();
      return _go(_Step.answer);
    }
    if (_at + 1 == _round.length) return _go(_Step.done);
    _at++;
    _go(_Step.asking);
  }

  void _pause() {
    setState(() => _paused = !_paused);
    _paused ? _time.stop() : _time.forward();
  }

  void _edit() {
    _time.stop();
    setState(() => _step = _Step.ready);
    Device.stayAwake(false).ignore();
    widget.onEdit!();
  }

  static Widget _word(String s, bool arabic, double size, Color color) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(s, textDirection: arabic ? TextDirection.rtl : TextDirection.ltr, maxLines: 1,
      style: TextStyle(fontFamily: arabic ? _arabic : serif, fontSize: size, height: 1.35, fontWeight: FontWeight.w700, color: color)),
  );

  static Widget _ask(String s, bool arabic) => Text(s, textAlign: TextAlign.center, textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
    style: TextStyle(fontFamily: arabic ? _arabic : 'Plex', fontSize: arabic ? 21 : 19, height: 1.5, color: soft));

  Widget _question() {
    final (word, arabic) = _round[_at];
    final shown = _step == _Step.answer;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
      child: Column(children: [
        Row(children: [
          Expanded(child: LinearProgressIndicator(value: (_before + _at + (shown ? 1 : 0)) / widget.words.length, minHeight: 6, borderRadius: BorderRadius.circular(3), color: gold, backgroundColor: cardLine)),
          const SizedBox(width: 14),
          Text('${_before + _at + 1} of ${widget.words.length}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: soft)),
        ]),
        Expanded(child: Center(child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
            Container(
              width: double.infinity, margin: const EdgeInsets.only(top: 50), padding: const EdgeInsets.fromLTRB(20, 48, 20, 26),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(26), border: Border.all(color: gold, width: 2),
                gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF561426), Color(0xFF2A0F1A)]),
                boxShadow: const [BoxShadow(color: Color(0x40F0C067), blurRadius: 34)],
              ),
              child: Semantics(liveRegion: true, child: Column(children: [
                _ask(arabic ? 'ما معنى' : 'What is the meaning of', arabic),
                const SizedBox(height: 4),
                _word(arabic ? word.ar : word.en, arabic, 50, cream),
                const SizedBox(height: 4),
                _ask(arabic ? 'بالإنجليزية؟' : 'in Arabic?', arabic),
              ])),
            ),
            const Hat(width: 104),
          ]),
          const SizedBox(height: 26),
          // The ring and the answer take the same room, so nothing jumps.
          SizedBox(height: 132, child: shown
              ? TweenAnimationBuilder(
                  key: ValueKey(_at), tween: Tween(begin: .6, end: 1.0), duration: const Duration(milliseconds: 320), curve: Curves.easeOutBack,
                  builder: (_, v, child) => Transform.scale(scale: v, child: child),
                  child: Center(child: Container(
                    width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                    decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(22)),
                    child: Semantics(liveRegion: true, child: _word(arabic ? word.en : word.ar, !arabic, 42, ink)),
                  )),
                )
              : AnimatedBuilder(animation: _time, builder: (_, _) => Center(child: SizedBox.square(
                  dimension: 118,
                  child: Stack(fit: StackFit.expand, children: [
                    CircularProgressIndicator(value: 1 - _time.value, strokeWidth: 9, strokeCap: StrokeCap.round, color: gold, backgroundColor: cardLine),
                    Center(child: Text('${max(1, (answerTime.inSeconds * (1 - _time.value)).ceil())}', textScaler: TextScaler.noScaling, style: title(50, cream))),
                  ]),
                )))),
        ])))),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton.filled(
            tooltip: _paused ? 'Go on' : 'Pause', iconSize: 34, padding: const EdgeInsets.all(13), style: IconButton.styleFrom(backgroundColor: gold, foregroundColor: ink),
            icon: Icon(_paused ? Icons.play_arrow_rounded : Icons.pause_rounded), onPressed: _pause,
          ),
          const SizedBox(width: 22),
          IconButton.outlined(
            tooltip: shown ? 'Next question' : 'Show the answer', iconSize: 30, padding: const EdgeInsets.all(13), style: IconButton.styleFrom(foregroundColor: cream, side: const BorderSide(color: Color(0xFF9C7440))),
            icon: const Icon(Icons.skip_next_rounded), onPressed: _next,
          ),
        ]),
        SizedBox(height: MediaQuery.paddingOf(context).bottom + 22),
      ]),
    );
  }

  /// How many words had their turn, when some are still to come.
  int get _done => _left.isEmpty ? 0 : widget.words.length - _left.length;

  Widget _intro() => Center(child: SingleChildScrollView(
    padding: const EdgeInsets.all(28),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      const Hat(width: 170),
      const SizedBox(height: 26),
      Text('Are you ready?', textAlign: TextAlign.center, style: title(32, gold)),
      const SizedBox(height: 14),
      Text('The Joker asks for the meaning of ${_done == 0 ? _count(widget.words.length) : 'the ${_count(_left.length)} left of ${widget.words.length}'}. Say each answer in 3 seconds, before it shows.', textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, height: 1.55)),
      const SizedBox(height: 8),
      const Text('Just practice, no grades.', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: soft)),
      const SizedBox(height: 34),
      SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: _start, icon: const Icon(Icons.bolt, color: ink), label: Text(_done == 0 ? 'Start' : 'Go on'))),
      if (_done > 0) TextButton(onPressed: () { _asked!.clear(); _keep(); _start(); }, child: const Text('Start from the beginning')),
    ]),
  ));

  Widget _end() => Fireworks(bursts: 6, child: Center(child: SingleChildScrollView(
    padding: const EdgeInsets.all(28),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      const Hat(width: 170),
      const SizedBox(height: 26),
      Text('Well done!', textAlign: TextAlign.center, style: title(34, gold)),
      const SizedBox(height: 12),
      Text('You practiced ${_count(widget.words.length)}.', textAlign: TextAlign.center, style: const TextStyle(fontSize: 18)),
      const SizedBox(height: 34),
      SizedBox(width: double.infinity, child: FilledButton(onPressed: _start, child: const Text('Play again'))),
      const SizedBox(height: 6),
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
    ]),
  )));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      backgroundColor: stage, surfaceTintColor: Colors.transparent, foregroundColor: cream, title: FittedBox(child: Text('Joker Rush', style: title(22))),
      actions: [if (widget.onEdit != null) IconButton(tooltip: 'Edit the words', icon: const Icon(Icons.edit_outlined, color: gold), onPressed: _edit), const SizedBox(width: 4)],
    ),
    body: _asked == null ? const Center(child: CircularProgressIndicator()) : switch (_step) { _Step.ready => _intro(), _Step.done => _end(), _ => _question() },
  );
}

String _count(int n) => n == 1 ? '1 word' : '$n words';

/// An admin writes the words with their meanings. The app takes out those that a lecture before this one has.
class RushEditor extends StatefulWidget {
  const RushEditor(this.api, this.level, this.lecture, this.page, {super.key});
  final Backend api;
  final Level level;
  final int lecture;

  /// What is saved now, or null.
  final Map? page;
  @override
  State<RushEditor> createState() => _RushEditorState();
}

typedef _Row = ({String en, TextEditingController ar});

class _RushEditorState extends State<RushEditor> {
  final _text = TextEditingController(), _focus = FocusNode();
  late final _rows = <_Row>[for (final w in rushWords({'words': widget.page?['all'] ?? widget.page?['words'] ?? const []})) (en: w.en, ar: TextEditingController(text: w.ar))];
  final _old = <TextEditingController>[];

  /// Where each word of the lectures before this one is.
  Map<String, String>? _before;
  String? _wrong, _error, _noList;
  bool _changed = false, _busy = false, _checked = false;

  @override
  void initState() {
    super.initState();
    _look();
  }

  @override
  void dispose() {
    for (final c in [_text, for (final r in _rows) r.ar, ..._old]) { c.dispose(); }
    _focus.dispose();
    super.dispose();
  }

  Future<void> _look() async {
    setState(() => _noList = null);
    try {
      final levels = levelsOf(await widget.api.call('course')), lists = await allRush(widget.api);
      final number = {for (final l in levels) l.id: l.number}, here = number[widget.level.id] ?? widget.level.number, before = <String, String>{};
      for (final l in lists) {
        final n = number[l.level]!;
        if (n > here || n == here && l.lecture >= widget.lecture) break;
        for (final w in l.all.where((w) => _isArabic(w.ar))) { before.putIfAbsent(rushKey(w.en), () => n == here ? 'Lecture ${l.lecture}' : 'Level $n, Lecture ${l.lecture}'); }
      }
      if (mounted) setState(() => _before = before);
    } catch (e) {
      if (mounted) setState(() => _noList = errorText(e));
    }
  }

  List<_Row> get _new => [for (final r in _rows) if (!_before!.containsKey(rushKey(r.en))) r];
  List<_Row> get _repeated => [for (final r in _rows) if (_before!.containsKey(rushKey(r.en))) r];

  /// Takes the words out of the field and leaves there what cannot be read. False if something was left.
  bool _add() {
    final (words, left) = readRush(_text.text);
    final have = {for (final r in _rows) rushKey(r.en)};
    String? wrong = left.isEmpty ? null : 'Write each word in English with its meaning in Arabic.';
    setState(() {
      for (final w in words) {
        if (!have.add(rushKey(w.en))) continue;
        if (_rows.length >= _most) {
          wrong = 'A lecture has at most $_most words.';
          left.add(w.ar.isEmpty ? w.en : '${w.en} = ${w.ar}');
          continue;
        }
        _rows.add((en: w.en, ar: TextEditingController(text: w.ar)));
        _changed = true;
      }
      _wrong = wrong;
      _text.text = left.join('\n');
      _text.selection = TextSelection.collapsed(offset: _text.text.length);
    });
    return left.isEmpty;
  }

  Future<void> _send(String fn, Map<String, dynamic> more) async {
    setState(() { _busy = true; _error = null; });
    try {
      await widget.api.call(fn, {'p_level': widget.level.id, 'p_lecture': widget.lecture, 'p_kind': 'rush', 'p_id': 'page', ...more});
      // The lectures after this one lose what is here now, and get back what no longer is.
      final lost = await tidyRush(widget.api);
      _changed = false;
      if (!mounted) return;
      if (lost > 0) toast(context, '${_count(lost)} removed from later lectures.');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() { _busy = false; _error = errorText(e); });
    }
  }

  Future<void> _save() async {
    // A word still in the field counts too.
    if (!_add()) return;
    if (_rows.isEmpty) return setState(() => _wrong = 'Write at least one word.');
    final missing = _new.where((r) => !_isArabic(r.ar.text)).firstOrNull;
    if (missing != null) return setState(() { _checked = true; _error = 'Write the meaning of “${missing.en}” in Arabic.'; });
    List<RushWord> words(List<_Row> rows) => [for (final r in rows) (en: r.en, ar: r.ar.text.trim())];
    await _send('admin_save_scene', {'p_scene': {'words': _plain(words(_new)), 'all': _plain(words(_rows)), 'made': DateTime.now().millisecondsSinceEpoch}});
  }

  Future<void> _remove() async {
    if (await confirm(context, 'Remove these words?', 'Students will not see Joker Rush in this lecture any more.', 'Remove')) await _send('admin_delete_scene', {'p_parts': 0});
  }

  Widget _drop(_Row row) => IconButton(
    tooltip: 'Remove ${row.en}', icon: const Icon(Icons.close, size: 20, color: soft),
    onPressed: _busy ? null : () => setState(() { _rows.remove(row); _old.add(row.ar); _changed = true; _error = null; }),
  );

  Widget _word(_Row row) => Padding(
    key: ObjectKey(row.ar), padding: const EdgeInsets.only(bottom: 9),
    child: Row(children: [
      Expanded(flex: 4, child: Text(row.en, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600))),
      const SizedBox(width: 8),
      Expanded(flex: 5, child: Semantics(label: 'Meaning of ${row.en}', child: TextField(
        controller: row.ar, textDirection: TextDirection.rtl, maxLength: 60, textInputAction: TextInputAction.next,
        style: const TextStyle(fontFamily: _arabic, fontSize: 18, color: cream),
        onChanged: (_) => setState(() { _changed = true; _error = null; }),
        decoration: InputDecoration(
          counterText: '', isDense: true, hintText: 'Arabic meaning', hintTextDirection: TextDirection.ltr, hintStyle: const TextStyle(fontFamily: 'Plex', fontSize: 14, color: soft),
          enabledBorder: _checked && !_isArabic(row.ar.text) ? OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: warn, width: 1.5)) : null,
        ),
      ))),
      _drop(row),
    ]),
  );

  Widget _again(_Row row) => Container(
    key: ObjectKey(row.ar), margin: const EdgeInsets.only(bottom: 7), padding: const EdgeInsets.only(left: 14),
    decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(14), border: Border.all(color: cardLine)),
    child: Row(children: [
      Expanded(child: Text(row.en, style: const TextStyle(fontSize: 16, color: soft, decoration: TextDecoration.lineThrough))),
      const SizedBox(width: 10),
      Text(_before![rushKey(row.en)]!, style: const TextStyle(fontSize: 14, color: gold)),
      _drop(row),
    ]),
  );

  Widget _body() {
    if (_before == null) {
      return Center(child: _noList == null
          ? const CircularProgressIndicator()
          : Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [Text(_noList!, textAlign: TextAlign.center), TextButton(onPressed: _look, child: const Text('Try again'))])));
    }
    final fresh = _new, repeated = _repeated;
    return Column(children: [
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 20), children: [
        TextField(
          controller: _text, focusNode: _focus, style: inputStyle.copyWith(fontFamilyFallback: const [_arabic]), autocorrect: false, minLines: 3, maxLines: 7, keyboardType: TextInputType.multiline,
          decoration: InputDecoration(labelText: 'Words and meanings', alignLabelWithHint: true, helperText: 'Each word on a line with its meaning, like: Dog = كلب', helperMaxLines: 2,
            helperStyle: const TextStyle(color: soft, fontFamilyFallback: [_arabic]), errorText: _wrong, errorMaxLines: 2),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(onPressed: _busy ? null : _add, icon: const Icon(Icons.add), label: const Text('Add to the list')),
        const SizedBox(height: 18),
        if (_rows.isEmpty)
          const Text('Write or paste them all at once. Words that a lecture before this one has are taken out for you.', textAlign: TextAlign.center, style: TextStyle(fontSize: 16, height: 1.5, color: soft)),
        if (fresh.isNotEmpty) ...[
          Text(_count(fresh.length), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: cream)),
          const SizedBox(height: 10),
          for (final row in fresh) _word(row),
        ],
        if (repeated.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Taken out: ${_count(repeated.length)}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: cream)),
          const SizedBox(height: 3),
          const Text('Students already have them in a lecture before this one.', style: TextStyle(fontSize: 14, height: 1.4, color: soft)),
          const SizedBox(height: 10),
          for (final row in repeated) _again(row),
        ],
      ])),
      Container(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + MediaQuery.paddingOf(context).bottom),
        decoration: const BoxDecoration(color: Color(0xFF24111A), border: Border(top: BorderSide(color: cardLine))),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: warn))),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Saving' : 'Save for students'))),
        ]),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_changed,
    onPopInvokedWithResult: (gone, _) async {
      if (gone || _busy || !await confirm(context, 'Leave without saving?', 'The words stay as they were.', 'Leave')) return;
      setState(() => _changed = false);
      WidgetsBinding.instance.addPostFrameCallback((_) { if (context.mounted) Navigator.pop(context); });
    },
    child: Scaffold(
      appBar: AppBar(
        backgroundColor: stage, surfaceTintColor: Colors.transparent, foregroundColor: cream, title: FittedBox(child: Text('Joker Rush words', style: title(22))),
        actions: [if (widget.page != null) IconButton(tooltip: 'Remove all words', icon: const Icon(Icons.delete_outline, color: warn), onPressed: _busy ? null : _remove), const SizedBox(width: 4)],
      ),
      body: _body(),
    ),
  );
}
