import 'dart:convert';

import 'package:http/http.dart' as http;

const _repo = 'Fares3993/the-joker', _wait = Duration(seconds: 6);

/// The newest build release.sh uploaded. Everyone is offered it; an admin can also require it.
///
/// GitHub serves files by branch name up to 5 minutes late, but always knows a branch's
/// last commit, and a file by commit is never out of date.
Future<Map<String, dynamic>?> latestBuild([http.Client? client]) async {
  final c = client ?? http.Client();
  try {
    var at = 'apk';
    try {
      final refs = await c.get(Uri.parse('https://github.com/$_repo.git/info/refs?service=git-upload-pack')).timeout(_wait);
      at = RegExp(r'([0-9a-f]{40}) refs/heads/apk\s').firstMatch(refs.body)?[1] ?? at;
    } catch (_) {
      // The late answer is better than none.
    }
    final res = await c.get(Uri.parse('https://raw.githubusercontent.com/$_repo/$at/latest.json')).timeout(_wait);
    if (res.statusCode == 404) return null;
    if (res.statusCode != 200) throw Exception('builds ${res.statusCode}');
    return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
  } finally {
    if (client == null) c.close();
  }
}
