// ignore_for_file: avoid_print, invalid_use_of_visible_for_testing_member
import 'dart:io';
import 'dart:ui' as ui;
import 'package:dummy_day/core/ads.dart';
import 'package:dummy_day/core/config.dart';
import 'package:dummy_day/core/repos.dart';
import 'package:dummy_day/core/skin.dart';
import 'package:dummy_day/game/game.dart';
import 'package:dummy_day/game/painter.dart';
import 'package:dummy_day/game/sfx.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Renders every arena in every skin to PNG (phone-portrait camera) for a visual check.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('render', () async {
    final out = Platform.environment['OUT'] ?? '/tmp';
    SharedPreferences.setMockInitialValues({});
    final g = DummyGame(store: Store(await SharedPreferences.getInstance()), ads: AdFacade(StubAdAdapter(GlobalKey<NavigatorState>())), sfx: Sfx(), voice: Voice());
    for (final s in skins) {
      skinNotifier.value = s;
      for (final a in arenas) {
        g.inv.add('a', a.id); g.equip('a', a.id);
        g.camW = 420; g.viewTop = -130;
        for (var i = 0; i < 120; i++) g.tick(1 / 60);
        const w = 420.0, h = 530.0;
        final rec = ui.PictureRecorder();
        GamePainter(g).paint(Canvas(rec), const Size(w, h));
        final img = await rec.endRecording().toImage(w.toInt(), h.toInt());
        final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$out/${s.id}_${a.id}.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      }
    }
  });
}
