import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'backend.dart';
import 'celebrate.dart';
import 'course.dart';
import 'hard.dart';
import 'scene.dart' show loadSingers, saveSingers;
import 'sounds.dart';
import 'theme.dart';

/// A word of Joker Rush and its meaning in Arabic.
typedef RushWord = ({String en, String ar});
List<RushWord> rushWords(Map page) => [for (final w in page['words'] as List) (en: '${w['en']}', ar: '${w['ar']}')];

const answerTime = Duration(seconds: 3), _showTime = Duration(seconds: 4);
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
    if (words.isNotEmpty) return RushScreen(words, key: ValueKey(page!['made']), id: 'rush-${widget.api.userId}-${widget.level.id}-${widget.lecture}', user: widget.api.userId, from: '${widget.level.id}-${widget.lecture}', onEdit: widget.edit ? _edit : null);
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
/// Every word gets its turn before a new time begins, also when the student leaves and plays on another day.
/// A word they did not know comes back a few cards later, and stays in their hard words until they know it.
class RushScreen extends StatefulWidget {
  const RushScreen(this.words, {super.key, this.id = 'rush', this.user, this.from, this.onEdit, this.random}) : hard = false;

  /// Only the hard words of [user], of one lecture or of all.
  const RushScreen.hard(this.user, {super.key, this.from, this.random}) : words = const [], id = '', onEdit = null, hard = true;
  final List<RushWord> words;
  final bool hard;
  final String? user;

  /// The lecture, for the hard words.
  final String? from;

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
  HardWords? _hard;
  List<RushWord> get _hardOnes => _hard!.words(widget.from);
  String? _last;
  List<RushWord> get _left => widget.hard ? _hardOnes : [for (final w in widget.words) if (!_asked!.contains(rushKey(w.en))) w];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final hard = await HardWords.load(widget.user), kept = widget.hard ? null : await loadSingers(widget.id);
    if (mounted) setState(() { _hard = hard; _asked = {...?kept}; });
  }

  Future<void> _practice() async {
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => RushScreen.hard(widget.user, from: widget.from)));
    if (mounted) await _load();
  }

  void _keep() => widget.hard ? null : saveSingers(widget.id, [..._asked!]).ignore();

  @override
  void dispose() {
    _time.dispose();
    Device.stayAwake(false).ignore();
    sayWord('').ignore();
    super.dispose();
  }

  void _start() {
    Device.stayAwake(true).ignore(); // nobody touches the phone while it asks
    if (_left.isEmpty) _asked!.clear();
    if (_left.isEmpty) return; // no hard words any more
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
    final (word, arabic) = _round[_at];
    final asking = s == _Step.asking;
    play(!asking ? Sound.flip : _at % _pile == 0 ? Sound.deal : Sound.slide);
    // The English word is heard when it is seen, so never before the answer.
    if (soundsOn.value && asking != arabic) sayWord(word.en).ignore();
    _time.duration = asking ? answerTime : _showTime;
    _time.forward(from: 0);
  }

  /// What they say about the answer. Without it the cards go on, and nothing is written down.
  void _mark(bool knew) {
    final word = _round[_at].$1;
    _hard!.mark(word, widget.from, knew: knew);
    play(knew ? Sound.yes : Sound.no);
    if (!knew) _round.insert(min(_round.length, _at + 5 + _random.nextInt(8)), (word, _random.nextBool()));
    _next();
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

  Widget _question() {
    final (word, arabic) = _round[_at];
    final shown = _step == _Step.answer;
    // Ten cards at a time. Nobody is told how many: the pile gets lower, and then new cards come.
    final first = _at - _at % _pile, under = min(first + _pile, _round.length) - 1 - _at;
    return Column(children: [
      Expanded(child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        // Drawn in one size, and smaller where the phone is.
        child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: SizedBox(width: 482, height: 520, child: Stack(alignment: Alignment.center, children: [
          RepaintBoundary(child: _Pile(under, key: ValueKey('pile $first'))),
          _Dealt(
            key: ValueKey(_at), from: _places[under],
            child: _Flip(turned: shown, front: _QuestionCard(word, arabic, _time, asking: !shown), back: _AnswerCard(word, arabic)),
          ),
        ])))),
      )),
      SizedBox(height: 92, child: Center(child: shown
          ? Column(mainAxisSize: MainAxisSize.min, children: [
              Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: Row(children: [
                for (final (knew, text, icon) in const [(false, 'Not yet', Icons.close_rounded), (true, 'I knew it', Icons.check_rounded)]) ...[
                  if (knew) const SizedBox(width: 12),
                  Expanded(child: OutlinedButton(
                    onPressed: () => _mark(knew),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 52), padding: const EdgeInsets.symmetric(horizontal: 10), foregroundColor: cream,
                      backgroundColor: knew ? const Color(0xFF1F4A38) : wine, side: BorderSide(color: knew ? const Color(0xFF6FBF97) : wineLine),
                    ),
                    child: FittedBox(child: Row(children: [Icon(icon, size: 22), const SizedBox(width: 7), Text(text)])),
                  )),
                ],
              ])),
              const SizedBox(height: 14),
              SizedBox(width: 100, child: AnimatedBuilder(animation: _time, builder: (_, _) => ExcludeSemantics(child: LinearProgressIndicator(
                value: _time.value, minHeight: 5, borderRadius: BorderRadius.circular(3), color: gold, backgroundColor: cardLine)))),
            ])
          : AnimatedBuilder(animation: _time, builder: (_, _) => Text('${max(1, (answerTime.inSeconds * (1 - _time.value)).ceil())}', textScaler: TextScaler.noScaling, style: title(62, gold).copyWith(height: 1))))),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        IconButton.filled(
          tooltip: _paused ? 'Go on' : 'Pause', iconSize: 34, padding: const EdgeInsets.all(13), style: IconButton.styleFrom(backgroundColor: gold, foregroundColor: ink),
          icon: Icon(_paused ? Icons.play_arrow_rounded : Icons.pause_rounded), onPressed: _pause,
        ),
        const SizedBox(width: 20),
        IconButton.outlined(
          tooltip: shown ? 'Next question' : 'Show the answer', iconSize: 30, padding: const EdgeInsets.all(13), style: IconButton.styleFrom(foregroundColor: cream, side: const BorderSide(color: Color(0xFF9C7440))),
          icon: const Icon(Icons.skip_next_rounded), onPressed: _next,
        ),
      ]),
      SizedBox(height: MediaQuery.paddingOf(context).bottom + 24),
    ]);
  }

  /// How many words had their turn, when some are still to come.
  int get _done => widget.hard || _left.isEmpty ? 0 : widget.words.length - _left.length;

  /// The cards in a fan, with [words] and [buttons] under them.
  Widget _table(List<Widget> words, List<Widget> buttons) => LayoutBuilder(builder: (context, box) => SingleChildScrollView(child: ConstrainedBox(
    constraints: BoxConstraints(minHeight: box.maxHeight),
    child: Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, MediaQuery.paddingOf(context).bottom + 20),
      child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        SizedBox(height: max(200, box.maxHeight * .52), child: const OverflowBox(maxWidth: double.infinity, child: FittedBox(child: _Fan()))),
        Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Column(children: words)),
        Column(children: buttons),
      ]),
    ),
  )));

  Widget _intro() => _table([
    Text(widget.hard ? 'Your hard words' : _done == 0 ? 'Pick up the cards' : 'Your cards are here', textAlign: TextAlign.center, style: title(29, gold)),
    const SizedBox(height: 12),
    Text(widget.hard ? 'The words you missed. Know a word twice, and it leaves the pile.' : '${_done == 0 ? 'A word on each card.' : 'Go on with the words you have not seen yet.'} Say the meaning before the card turns: 3 seconds.', textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, height: 1.5)),
    const SizedBox(height: 10),
    const Text('Just practice, no grades.', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: soft)),
  ], [
    SizedBox(width: double.infinity, child: FilledButton(onPressed: _start, child: Text(_done == 0 ? 'Start' : 'Go on'))),
    if (!widget.hard && _hardOnes.isNotEmpty) ...[
      const SizedBox(height: 10),
      SizedBox(width: double.infinity, child: OutlinedButton(onPressed: _practice, child: const Text('My hard words'))),
    ],
    if (_done > 0) TextButton(onPressed: () { _asked!.clear(); _keep(); _start(); }, child: const Text('Start from the beginning')),
  ]);

  Widget _end() => Fireworks(bursts: 6, child: _table([
    Text(widget.hard && _hardOnes.isNotEmpty ? 'Good work!' : 'Well done!', textAlign: TextAlign.center, style: title(34, gold)),
    const SizedBox(height: 12),
    Text(
      !widget.hard ? 'You went through all the cards.' : _hardOnes.isEmpty ? 'You know all of them now.' : 'Some still need practice. Come back to them soon.',
      textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, height: 1.5)),
  ], [
    if (!widget.hard && _hardOnes.isNotEmpty) ...[
      SizedBox(width: double.infinity, child: FilledButton(onPressed: _practice, child: const Text('My hard words'))),
      const SizedBox(height: 10),
      SizedBox(width: double.infinity, child: OutlinedButton(onPressed: _start, child: const Text('Play again'))),
    ] else if (!widget.hard || _hardOnes.isNotEmpty)
      SizedBox(width: double.infinity, child: FilledButton(onPressed: _start, child: const Text('Play again'))),
    TextButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
  ]));

  @override
  Widget build(BuildContext context) {
    final playing = _step == _Step.asking || _step == _Step.answer;
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: RadialGradient(center: Alignment(0, -.1), radius: 1.1, colors: [Color(0xFF5A1326), Color(0xFF2A0D18), stage], stops: [0, .6, 1])),
        child: Column(children: [
          AppBar(
            backgroundColor: Colors.transparent, surfaceTintColor: Colors.transparent, foregroundColor: cream,
            title: playing ? null : FittedBox(child: Text(widget.hard ? 'My hard words' : 'Joker Rush', style: title(22))),
            actions: [
              const SoundButton(),
              if (widget.onEdit != null) IconButton(tooltip: 'Edit the words', icon: const Icon(Icons.edit_outlined, color: gold), onPressed: _edit),
              const SizedBox(width: 4),
            ],
          ),
          Expanded(child: _asked == null ? const Center(child: CircularProgressIndicator()) : switch (_step) { _Step.ready => _intro(), _Step.done => _end(), _ => _question() }),
        ]),
      ),
    );
  }
}

const _wineInk = Color(0xFF7D1428), _brown = Color(0xFF7A4A35);

/// A word as large as its card allows; many words go on more lines, but none is cut in two.
Widget _big(String s, bool arabic, double size, Color color) => FittedBox(
  fit: BoxFit.scaleDown,
  child: ConstrainedBox(constraints: BoxConstraints(maxWidth: max(400, s.split(' ').map((w) => w.length).reduce(max) * size)), child: Text(s, textAlign: TextAlign.center, textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
    style: TextStyle(fontFamily: arabic ? _arabic : serif, fontSize: size, height: 1.35, fontWeight: FontWeight.w700, color: color))),
);

class _QuestionCard extends StatelessWidget {
  const _QuestionCard(this.word, this.arabic, this.time, {required this.asking});
  final RushWord word;
  final bool arabic, asking;
  final Animation<double> time;

  Widget _ask(String s) => Text(s, textAlign: TextAlign.center, textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
    style: TextStyle(fontFamily: arabic ? _arabic : 'Plex', fontSize: arabic ? 20 : 17, height: 1.5, color: _brown));

  static const _corner = Column(mainAxisSize: MainAxisSize.min, children: [
    Text('J', style: TextStyle(fontFamily: serif, fontSize: 27, height: 1, fontWeight: FontWeight.w700, color: _wineInk)),
    SizedBox(height: 3),
    Hat(width: 27, bells: Color(0xFFB0813A)),
  ]);

  @override
  Widget build(BuildContext context) => _Paper(
    colors: const [Color(0xFFFFFAEE), Color(0xFFF6E6C6)], line: const Color(0xFFD9C08A),
    child: Stack(children: [
      Positioned.fill(child: AnimatedBuilder(animation: time, builder: (_, _) => CustomPaint(painter: _FramePainter(asking ? 1 - time.value : 0)))),
      const Positioned(left: 21, top: 21, child: ExcludeSemantics(child: _corner)),
      const Positioned(right: 21, bottom: 21, child: ExcludeSemantics(child: RotatedBox(quarterTurns: 2, child: _corner))),
      Center(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: Semantics(liveRegion: true, child: Column(mainAxisSize: MainAxisSize.min, children: [
        _ask(arabic ? 'ما معنى' : 'What is the meaning of'),
        const SizedBox(height: 6),
        _big(arabic ? word.ar : word.en, arabic, arabic ? 60 : 52, const Color(0xFF2C1710)),
        const SizedBox(height: 6),
        _ask(arabic ? 'بالإنجليزية؟' : 'in Arabic?'),
      ])))),
      if (!arabic) Positioned(left: 0, right: 0, bottom: 26, child: Center(child: HearButton(word.en, color: const Color(0xFFB0813A)))),
    ]),
  );
}

class _AnswerCard extends StatelessWidget {
  const _AnswerCard(this.word, this.arabic);
  final RushWord word;
  final bool arabic;
  @override
  Widget build(BuildContext context) => _Paper(
    colors: const [Color(0xFFF7DC98), Color(0xFFD9A24A)], line: _wineInk, glow: true,
    child: Padding(padding: const EdgeInsets.fromLTRB(24, 40, 24, 24), child: Column(children: [
      const Hat(width: 96, bells: Color(0xFFFFF3E0)),
      Expanded(child: Center(child: Semantics(liveRegion: true, child: Column(mainAxisSize: MainAxisSize.min, children: [
        _big(arabic ? word.en : word.ar, !arabic, arabic ? 56 : 72, const Color(0xFF2C1007)),
        const SizedBox(height: 6),
        _big(arabic ? word.ar : word.en, arabic, 26, _wineInk),
      ])))),
      HearButton(word.en, color: _wineInk),
    ])),
  );
}

/// The paper of a card, 300 x 420.
class _Paper extends StatelessWidget {
  const _Paper({required this.colors, required this.line, required this.child, this.glow = false});
  final List<Color> colors;
  final Color line;
  final bool glow;
  final Widget child;
  @override
  Widget build(BuildContext context) => MediaQuery.withNoTextScaling(child: Container(
    width: 300, height: 420,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(24), gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors),
      boxShadow: [glow ? const BoxShadow(color: Color(0x88F0C067), blurRadius: 50) : const BoxShadow(color: Color(0x99000000), blurRadius: 30, offset: Offset(0, 14))],
    ),
    child: Stack(fit: StackFit.expand, children: [
      Container(margin: const EdgeInsets.all(11), decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: line, width: 1.5))),
      child,
    ]),
  ));
}

/// The back of every card, as large as its front in a pile.
class _CardBack extends StatelessWidget {
  const _CardBack({this.shade}) : _width = shade == null ? 250 : 300;

  /// In a pile: how dark it is under the others.
  final double? shade;
  final double _width;
  @override
  Widget build(BuildContext context) => Container(
    width: _width, height: _width * 1.4, padding: const EdgeInsets.all(13),
    decoration: BoxDecoration(
      color: const Color(0xFF8E1529), borderRadius: BorderRadius.circular(_width * .08), border: Border.all(color: cream, width: 6),
      boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 18, offset: Offset(0, 7))],
    ),
    foregroundDecoration: shade == null ? null : BoxDecoration(color: Colors.black.withValues(alpha: shade), borderRadius: BorderRadius.circular(_width * .08)),
    child: CustomPaint(painter: const _LatticePainter(), child: shade != null ? null : Center(child: Container(
      width: 124, height: 124, alignment: Alignment.center,
      decoration: BoxDecoration(color: const Color(0xFF8E1529), shape: BoxShape.circle, border: Border.all(color: gold, width: 1.5)),
      child: const Hat(width: 84),
    ))),
  );
}

class _LatticePainter extends CustomPainter {
  const _LatticePainter();
  @override
  void paint(Canvas c, Size size) {
    final frame = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(9));
    final thin = Paint()..color = const Color(0x40F0C067)..strokeWidth = 1.6;
    c
      ..save()
      ..clipRRect(frame);
    for (var x = -size.height; x < size.width; x += 21) {
      c
        ..drawLine(Offset(x, 0), Offset(x + size.height, size.height), thin)
        ..drawLine(Offset(x + size.height, 0), Offset(x, size.height), thin);
    }
    c
      ..restore()
      ..drawRRect(frame, Paint()..color = gold..style = PaintingStyle.stroke..strokeWidth = 1.5);
  }

  @override
  bool shouldRepaint(_LatticePainter old) => false;
}

/// Three cards that open like a fan when the page comes.
class _Fan extends StatelessWidget {
  const _Fan();
  @override
  Widget build(BuildContext context) => ExcludeSemantics(child: TweenAnimationBuilder(
    tween: Tween(begin: 0.0, end: 1.0), duration: const Duration(milliseconds: 700), curve: Curves.easeOutBack,
    builder: (_, v, _) => SizedBox(width: 400, height: 430, child: Stack(alignment: Alignment.center, children: [
      for (final (dx, turn) in const [(-46.0, -.23), (46.0, .21)])
        Transform.translate(offset: Offset(dx * v, 10 * v), child: Transform.rotate(angle: turn * v, child: const _CardBack())),
      Transform.translate(offset: Offset(0, -8 * v), child: const _CardBack()),
    ])),
  ));
}

/// The fan, small, for a card that opens Joker Rush.
class LittleCards extends StatelessWidget {
  const LittleCards({super.key});
  @override
  Widget build(BuildContext context) => const _Fan();
}

/// How many cards lie on the table at a time.
const _pile = 10;

/// Where each card of a pile lies, from the lowest up: thrown down, never in order.
const _places = [
  (Offset(-16, 16), -.21), (Offset(18, 10), .17), (Offset(10, 20), -.1), (Offset(-14, 6), .12), (Offset(12, 14), -.15),
  (Offset(-8, 18), .07), (Offset(16, 4), -.07), (Offset(-10, 8), -.12), (Offset(-5, 5), .09), (Offset(0, 40), 0.0),
];

/// The cards still to come in this pile, face down. They fall on the table one after the other.
class _Pile extends StatelessWidget {
  const _Pile(this.count, {super.key});
  final int count;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(child: TweenAnimationBuilder(
    tween: Tween(begin: 0.0, end: 1.0), duration: const Duration(milliseconds: 650),
    builder: (_, v, _) => Stack(alignment: Alignment.center, children: [
      for (var i = 0; i < count; i++) _card(i, Curves.easeOutCubic.transform(((v * 1.8) - i * .09).clamp(0, 1))),
    ]),
  ));

  Widget _card(int i, double t) {
    final (at, turn) = _places[i];
    return Opacity(opacity: t, child: Transform.translate(
      offset: at + Offset(0, -260 * (1 - t)),
      child: Transform.rotate(angle: turn + .5 * (1 - t), child: _CardBack(shade: min(.32, .07 * (count - 1 - i)))),
    ));
  }
}

/// The top card is taken from its place in the pile.
class _Dealt extends StatelessWidget {
  const _Dealt({super.key, required this.from, required this.child});
  final (Offset, double) from;
  final Widget child;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween(begin: 0.0, end: 1.0), duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic, child: child,
    builder: (_, v, child) => Opacity(opacity: v, child: Transform.translate(
      offset: from.$1 * (1 - v), child: Transform.rotate(angle: from.$2 * (1 - v), child: child))),
  );
}

/// Turns the card over.
class _Flip extends StatelessWidget {
  const _Flip({required this.turned, required this.front, required this.back});
  final bool turned;
  final Widget front, back;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween(begin: 0.0, end: turned ? 1.0 : 0.0), duration: const Duration(milliseconds: 380), curve: Curves.easeInOut,
    builder: (_, v, _) => Transform(
      alignment: Alignment.center,
      // The far side is a little smaller, as in life.
      transform: Matrix4.identity()..setEntry(3, 2, .0012)..rotateZ(.035 * v)..rotateY(pi * (v < .5 ? v : v - 1)),
      child: v < .5 ? front : back,
    ),
  );
}

/// The time that is left, on the frame of the card.
class _FramePainter extends CustomPainter {
  const _FramePainter(this.left);
  final double left;
  @override
  void paint(Canvas c, Size size) {
    if (left <= 0) return;
    const r = Radius.circular(14), a = 12.0, b = a + 14;
    final w = size.width - a, h = size.height - a;
    // Runs out from the middle of the top, like a clock.
    final way = (Path()
      ..moveTo(size.width / 2, a)..lineTo(w - 14, a)..arcToPoint(Offset(w, b), radius: r)..lineTo(w, h - 14)..arcToPoint(Offset(w - 14, h), radius: r)
      ..lineTo(b, h)..arcToPoint(Offset(a, h - 14), radius: r)..lineTo(a, b)..arcToPoint(const Offset(b, a), radius: r)..close()).computeMetrics().first;
    c.drawPath(way.extractPath(way.length * (1 - left), way.length), Paint()
      ..style = PaintingStyle.stroke..strokeWidth = 6..strokeCap = StrokeCap.round..color = const Color(0xFFC98A22));
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.left != left;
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
