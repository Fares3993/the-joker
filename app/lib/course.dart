import 'dart:math';

import 'package:material_ui/material_ui.dart';

/// A level of the course. [id] never changes and is what the server knows it by;
/// [number] is only its place in the list.
class Level {
  const Level(this.id, this.number, this.name, this.subtitle, this.picture, this.goal);
  final int id, number;
  final String name, subtitle, picture;

  /// Points in this level that open the next one by itself; null when only an admin opens it.
  final int? goal;
  String get image => pictureAsset(picture);
}

const pictures = ['roots', 'steps', 'spark', 'flow', 'rise', 'edge', 'bridge', 'shift', 'pulse', 'glow', 'thrive', 'mastery'];
String pictureAsset(String p) => 'assets/images/levels/${pictures.contains(p) ? p : pictures.first}.webp';

/// The course until an admin changes it.
Map<String, dynamic> defaultCourse() => {
  'last': pictures.length,
  'items': [
    for (final (i, p) in pictures.indexed)
      {'id': i + 1, 'name': '${p[0].toUpperCase()}${p.substring(1)}', 'subtitle': p == 'spark' ? 'Luca' : '', 'picture': p},
  ],
};

List<Level> levelsOf(Map? course) => [
  for (final (i, l) in ((course ?? defaultCourse())['items'] as List).indexed)
    Level(l['id'], i + 1, l['name'], l['subtitle'] ?? '', l['picture'] ?? '', l['goal']),
];

/// IDs of the levels someone may open. Everyone starts with level 1; an admin opens the rest.
/// The server checks the same.
Set<int> openLevels(Map person) => {...(person['levels'] as List? ?? const [1]).cast<int>()};

/// All the points in a record, from every lecture.
num pointsIn(Map lectures) {
  num sum = 0;
  for (final l in lectures.values) {
    sum += max(0, gradesTotal(l as Map) - lostIn(l));
  }
  return sum;
}

/// Version 1.0.11 kept a level's goal on the level after it, as 'need'.
Map<String, dynamic> withGoals(Map course) {
  final items = course['items'] as List;
  return {
    ...course,
    'items': [
      for (final (i, l) in items.indexed)
        {...l as Map, 'goal': l['goal'] ?? items.elementAtOrNull(i + 1)?['need']}..remove('need'),
    ],
  };
}

/// Levels with something after them whose goal [points] (by level ID) reach.
Iterable<Level> _reached(List<Level> levels, Map<int, num> points) =>
    levels.where((l) => l.goal != null && l.number < levels.length && (points[l.id] ?? 0) >= l.goal!);

/// Which levels are open after grades or goals change. Reaching a goal closes that level and
/// opens the next; losing it again (a grade was corrected) gives the level back.
/// Anything else stays as it is, so what an admin opens or closes by hand is not undone.
Set<int> moveOn(Set<int> open, (List<Level>, Map<int, num>) before, (List<Level>, Map<int, num>) after) {
  Set<int> done((List<Level>, Map<int, num>) x) => {for (final l in _reached(x.$1, x.$2)) l.id};
  Set<int> next((List<Level>, Map<int, num>) x) => {for (final l in _reached(x.$1, x.$2)) x.$1[l.number].id};
  final all = {for (final l in after.$1) l.id};
  return {...open, ...next(after).difference(next(before)), ...done(before).difference(done(after)).intersection(all)}
      .difference(done(after).difference(done(before)));
}

/// [course] with [count] lectures in level [id].
Map<String, dynamic> withLectures(Map course, int id, int count) => {
  ...course,
  'items': [for (final l in course['items'] as List) l['id'] == id ? {...l as Map, 'lectures': count} : l],
};

int lectureCount(Map course, int id) =>
    (course['items'] as List).where((l) => l['id'] == id).firstOrNull?['lectures'] as int? ?? 0;

/// How long a deleted level can be brought back.
const keepDeleted = Duration(days: 30);

/// Deleted levels that can still be brought back, the newest first. Everything in a level stays
/// on the server under its ID, so only its line in the course has to return.
List<Map<String, dynamic>> deletedLevels(Map course, DateTime now) => [
  for (final l in (course['deleted'] as List? ?? const []).reversed)
    if (daysLeft(l, now) > 0) Map<String, dynamic>.from(l),
];

/// Whole days until a deleted [level] is gone, counting today.
int daysLeft(Map level, DateTime now) {
  final left = DateTime.fromMillisecondsSinceEpoch(level['deleted_at']).add(keepDeleted).difference(now);
  return min(keepDeleted.inDays, (left.inMinutes / Duration.minutesPerDay).ceil());
}

/// [course] without level [id], which is remembered with its place.
Map<String, dynamic> withoutLevel(Map course, int id, DateTime now) {
  final items = course['items'] as List, at = items.indexWhere((l) => l['id'] == id);
  return {
    ...course,
    'items': [for (final l in items) if (l['id'] != id) l],
    'deleted': [
      ...deletedLevels(course, now).reversed,
      if (at >= 0) {...items[at] as Map, 'at': at, 'deleted_at': now.millisecondsSinceEpoch},
    ],
  };
}

/// [course] with the deleted level [id] back in its place.
Map<String, dynamic> withLevelBack(Map course, int id) {
  final deleted = course['deleted'] as List? ?? const [], items = [...course['items'] as List];
  final level = deleted.where((l) => l['id'] == id).firstOrNull as Map?;
  if (level != null && !items.any((l) => l['id'] == id)) {
    items.insert(min(level['at'], items.length), {...level}..remove('at')..remove('deleted_at'));
  }
  return {...course, 'items': items, 'deleted': [for (final l in deleted) if (l['id'] != id) l]};
}

/// Adds or changes ([scene]), or removes (null), one scene in what `lecture` returned.
void mergeScene(Map lecture, String id, Map? scene, [String? kind]) {
  final all = lecture[kind ?? 'scenes'] ??= <String, dynamic>{};
  scene == null ? all.remove(id) : all[id] = scene;
}

/// Students in order of points. The same points share a place, and the next place follows
/// right after: two firsts, then a second.
List<(int, List<Map>)> places(List<Map> students) {
  final sorted = [...students]..sort((a, b) {
    final c = (b['points'] as num).compareTo(a['points'] as num);
    return c != 0 ? c : '${a['name']}'.compareTo('${b['name']}');
  });
  final out = <(int, List<Map>)>[];
  for (final s in sorted) {
    if (out.isNotEmpty && out.last.$2.first['points'] == s['points']) {
      out.last.$2.add(s);
    } else {
      out.add((out.length + 1, [s]));
    }
  }
  return out;
}

num gradesTotal(Map lecture) => (lecture['grades'] as Map? ?? const {}).values.fold(0, (s, g) => s + (g as num));

/// The most that holes can take off one lecture.
const mostHoles = 50;

/// Points taken off with holes in the paper.
int lostIn(Map lecture) => (lecture['holes'] as Map? ?? const {}).values.fold(0, (s, h) => s + (h['points'] as int));

String placeText(int n) => '$n${n % 100 ~/ 10 == 1 ? 'th' : switch (n % 10) { 1 => 'st', 2 => 'nd', 3 => 'rd', _ => 'th' }} place';

/// One line of the progress record.
class Activity {
  const Activity(this.key, this.name, this.icon, [this.max]);
  final String key, name;
  final IconData icon;

  /// The full mark, where there is one.
  final int? max;
}

const activities = [
  Activity('exam', 'Exam', Icons.assignment_outlined, 50),
  Activity('conversation', 'Conversation', Icons.mic_none, 50),
  Activity('performance', 'Performance', Icons.theater_comedy_outlined, 100),
  Activity('translation', 'Translation', Icons.public, 50),
  Activity('buzz', 'Buzz', Icons.campaign_outlined),
  Activity('homework', 'Homework', Icons.menu_book_outlined),
  Activity('extra', 'Extra points', Icons.star_outline),
];

/// 45, 45.5, or a dash.
String gradeText(dynamic g) => g == null ? '–' : g == (g as num).roundToDouble() ? '${g.toInt()}' : '$g';

/// Puts [grades], [notes] and [holes] into lecture [n] of [sheet]; null or '' clears one.
void mergeSheet(Map sheet, int n, Map? grades, Map? notes, [Map? holes]) {
  final lecture = (sheet['lectures'] as Map).putIfAbsent('$n', () => <String, dynamic>{}) as Map;
  void put(String field, Map? values) {
    if (values == null) return;
    final into = lecture.putIfAbsent(field, () => <String, dynamic>{}) as Map;
    values.forEach((k, v) => v == null || v == '' ? into.remove(k) : into[k] = v);
  }

  put('grades', grades);
  put('notes', notes);
  put('holes', holes);
}
