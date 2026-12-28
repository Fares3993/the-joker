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
    for (final g in ((l as Map)['grades'] as Map? ?? const {}).values) {
      sum += g as num;
    }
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

/// Which levels [points] (by level ID) are enough for.
Set<int> earnedLevels(List<Level> levels, Map<int, num> points) => {
  for (final l in levels)
    if (l.goal != null && l.number < levels.length && (points[l.id] ?? 0) >= l.goal!) levels[l.number].id,
};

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

/// Puts [grades] and [notes] into lecture [n] of [sheet]; null or '' clears one.
void mergeSheet(Map sheet, int n, Map? grades, Map? notes) {
  final lecture = (sheet['lectures'] as Map).putIfAbsent('$n', () => <String, dynamic>{}) as Map;
  void put(String field, Map? values) {
    if (values == null) return;
    final into = lecture.putIfAbsent(field, () => <String, dynamic>{}) as Map;
    values.forEach((k, v) => v == null || v == '' ? into.remove(k) : into[k] = v);
  }

  put('grades', grades);
  put('notes', notes);
}
