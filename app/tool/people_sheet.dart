// Draws all the cartoon people on one sheet: flutter test tool/people_sheet.dart
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:the_joker/cartoon.dart';
void main() => testWidgets('people', (t) async => t.runAsync(() async {
  final font = File('/opt/flutter/bin/cache/artifacts/material_fonts/Roboto-Bold.ttf').readAsBytesSync();
  await ui.loadFontFromList(font, fontFamily: 'R');
  final r = ui.PictureRecorder(), c = Canvas(r);
  for (var i = 0; i < looks.length; i++) {
    final cell = Rect.fromLTWH(480.0 * (i % 5), 520.0 * (i ~/ 5), 480, 520);
    c..save()..clipRect(cell)..drawRect(cell, Paint()..color = [const Color(0xFFBFE0E4), const Color(0xFFF3DDC6), const Color(0xFFD9D3EA)][(i + i ~/ 5) % 3])..translate(cell.left + 235, cell.top + 345)..scale(1.62);
    paintPerson(c, looks[i], open: i % 3 == 2 ? .5 : 0, wide: .6);
    c..restore()..drawCircle(cell.topLeft + const Offset(52, 52), 34, Paint()..color = const Color(0xFF7D1428));
    final n = TextPainter(text: TextSpan(text: '${i + 1}', style: const TextStyle(fontFamily: 'R', fontSize: 42, color: Colors.white)), textDirection: TextDirection.ltr)..layout();
    n.paint(c, cell.topLeft + Offset(52 - n.width / 2, 52 - n.height / 2));
  }
  final m = await r.endRecording().toImage(2400, 2080);
  File('build/people.png').writeAsBytesSync((await m.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
}));
