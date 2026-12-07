// ignore_for_file: avoid_print
import 'dart:io';
import 'dart:ui' as ui;
import 'package:dummy_day/core/config.dart';
import 'package:dummy_day/core/skin.dart';
import 'package:dummy_day/game/painter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Renders every weapon icon onto one sheet per skin, for a visual check.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('render weapons', () async {
    final out = Platform.environment['OUT'] ?? '/tmp';
    for (final s in skins) {
      skinNotifier.value = s;
      const cell = Size(240, 150), cols = 6;
      final rows = (weapons.length / cols).ceil();
      final rec = ui.PictureRecorder(), c = Canvas(rec);
      c.drawRect(Rect.fromLTWH(0, 0, cell.width * cols, cell.height * rows), Paint()..color = s.card);
      for (var i = 0; i < weapons.length; i++) {
        c.save(); c.translate((i % cols) * cell.width, (i ~/ cols) * cell.height);
        paintWeaponIcon(c, weapons[i], cell);
        c.restore();
      }
      final img = await rec.endRecording().toImage((cell.width * cols).toInt(), (cell.height * rows).toInt());
      File('$out/weapons_${s.id}.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
    }
  });
}
