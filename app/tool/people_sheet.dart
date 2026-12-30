// Draws ideas for new cartoon people on one sheet: flutter test tool/people_sheet.dart
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:the_joker/cartoon.dart';
const ideas = [
  Look(skin: Color(0xFFD9A074), hair: Color(0xFF1E1716), style: Hair.wavy, top: Color(0xFFF1ECE4), trousers: Color(0xFF3C4256), beard: .95, jacket: Color(0xFF5B6B4B)),
  Look(skin: Color(0xFFF2C6A2), hair: Color(0xFF8FB4CF), style: Hair.covered, top: Color(0xFFF3E6D3), trousers: Color(0xFF6E7E92), lashes: true, jacket: Color(0xFFC9AE8C), iris: Color(0xFF7A5A2E), eyes: 1.08),
  Look(skin: Color(0xFFF4CBAA), hair: Color(0xFF5A3322), style: Hair.bob, top: Color(0xFFE3AE3C), trousers: Color(0xFF47618C), lashes: true, eyes: 1.12, face: .98),
  Look(skin: Color(0xFF6E422B), hair: Color(0xFF14100F), style: Hair.fade, top: Color(0xFFD08A2C), trousers: Color(0xFF3B3B45), stubble: true, hood: true, face: 1.03),
  Look(skin: Color(0xFFF7D2B5), hair: Color(0xFFB4502A), style: Hair.pony, top: Color(0xFFF4EFE8), trousers: Color(0xFF4B4A63), lashes: true, freckles: true, jacket: Color(0xFF4F75A3), iris: Color(0xFF4E8A5C), eyes: 1.08),
  Look(skin: Color(0xFFE9BB95), hair: Color(0xFFC9C5C3), style: Hair.tied, top: Color(0xFF7A4C86), trousers: Color(0xFF55483F), lashes: true, glasses: true, old: true, eyes: .92),
  Look(skin: Color(0xFFEDB98F), hair: Color(0xFF6B4326), style: Hair.messy, top: Color(0xFFB8323E), trousers: Color(0xFF3B4664), hood: true, eyes: 1.2, face: .97),
  Look(skin: Color(0xFFD8A078), hair: Color(0xFF26242C), style: Hair.covered, top: Color(0xFFF4F1EC), trousers: Color(0xFF3B4664), lashes: true, glasses: true, jacket: Color(0xFF2F4468)),
  Look(skin: Color(0xFFC98F66), hair: Color(0xFF8D8884), style: Hair.none, top: Color(0xFFEFEAE2), trousers: Color(0xFF33343F), beard: 1, old: true, jacket: Color(0xFF3A3F55), collar: true, face: 1.03),
];
void main() => testWidgets('people', (t) async => t.runAsync(() async {
  final font = File('/opt/flutter/bin/cache/artifacts/material_fonts/Roboto-Bold.ttf').readAsBytesSync();
  await ui.loadFontFromList(font, fontFamily: 'R');
  final r = ui.PictureRecorder(), c = Canvas(r);
  for (var i = 0; i < 9; i++) {
    final cell = Rect.fromLTWH(480.0 * (i % 3), 520.0 * (i ~/ 3), 480, 520);
    c..save()..clipRect(cell)..drawRect(cell, Paint()..color = [const Color(0xFFBFE0E4), const Color(0xFFF3DDC6), const Color(0xFFD9D3EA)][(i + i ~/ 3) % 3])..translate(cell.left + 235, cell.top + 345)..scale(1.62);
    paintPerson(c, ideas[i], open: const <double>[0, 0, .5, .4, 0, 0, .5, 0, 0][i], wide: .6);
    c..restore()..drawCircle(cell.topLeft + const Offset(52, 52), 34, Paint()..color = const Color(0xFF7D1428));
    final n = TextPainter(text: TextSpan(text: '${i + 1}', style: const TextStyle(fontFamily: 'R', fontSize: 42, color: Colors.white)), textDirection: TextDirection.ltr)..layout();
    n.paint(c, cell.topLeft + Offset(52 - n.width / 2, 52 - n.height / 2));
  }
  final m = await r.endRecording().toImage(1440, 1560);
  File('build/people.png').writeAsBytesSync((await m.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
}));
