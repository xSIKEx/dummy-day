import 'dart:math';
import 'package:dummy_day/core/ads.dart';
import 'package:dummy_day/core/config.dart';
import 'package:dummy_day/core/repos.dart';
import 'dart:ui' as ui;
import 'package:dummy_day/game/game.dart';
import 'package:dummy_day/game/painter.dart';
import 'package:dummy_day/game/sfx.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Runs the real game loop headless (no audio, no ads) and drives every weapon, arena and dummy.
Future<DummyGame> _newGame() async {
  SharedPreferences.setMockInitialValues({});
  final store = Store(await SharedPreferences.getInstance());
  return DummyGame(store: store, ads: AdFacade(StubAdAdapter(GlobalKey<NavigatorState>())), sfx: Sfx(), voice: Voice());
}

void _run(DummyGame g, double secs) {
  for (var i = 0; i < (secs * 60).round(); i++) g.tick(1 / 60);
}

void _expectSane(DummyGame g, String ctx) {
  for (final b in [...g.dummy.list, ...g.sceneryBodies]) {
    final p = px(b);
    expect(p.dx.isFinite && p.dy.isFinite, isTrue, reason: '$ctx: body position became NaN/inf');
  }
  expect(g.dummy.hp.isFinite, isTrue, reason: '$ctx: hp not finite');
  expect(g.wallet.bal, greaterThanOrEqualTo(0), reason: ctx);
  // Draw a full frame too: a throw in paint() aborts the frame and hides the dummy and HUD.
  final rec = ui.PictureRecorder();
  GamePainter(g).paint(Canvas(rec), const Size(vw, vh));
  rec.endRecording().dispose();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('dummy stands still when left alone', () async {
    final g = await _newGame();
    _run(g, 5);
    _expectSane(g, 'idle');
    final torso = px(g.dummy.parts['torso']!);
    expect(torso.dy, lessThan(floorY), reason: 'torso fell through the floor');
    expect(g.cur.name, 'alive');
  });

  test('every weapon fires, hits and keeps the simulation sane', () async {
    final g = await _newGame();
    _run(g, 1);
    for (final w in weapons) {
      g.inv.add('w', w.id);
      g.equip('w', w.id);
      final hpBefore = g.dummy.hp, hitsBefore = g.hits;
      for (var k = 0; k < 4; k++) {
        final target = px(g.dummy.parts['torso']!);
        g.pointerDown(target);
        // Spin-up weapons (minigun) need a longer hold before they fire.
        for (var i = 0; i < (w.spin > 0 ? 80 : 40); i++) {
          g.pointerMove(target + Offset(min(i, 40) * 2.0, -min(i, 40) * 1.5));
          g.tick(1 / 60);
        }
        g.pointerUp();
        _run(g, w.type == 'nuke' ? 6.5 : 2.5);
        _expectSane(g, w.id);
      }
      if (w.type != 'grab') {
        expect(g.hits > hitsBefore || g.dummy.hp != hpBefore || g.cur.name != 'alive', isTrue, reason: '${w.id} never landed a hit');
      }
    }
  });

  test('every arena and character can be equipped and played', () async {
    final g = await _newGame();
    for (final a in arenas) {
      g.inv.add('a', a.id);
      g.equip('a', a.id);
      _run(g, 1);
      _expectSane(g, 'arena ${a.id}');
    }
    g.equip('w', 'slap');
    for (final c in characters) {
      g.inv.add('c', c.id);
      g.equip('c', c.id);
      _run(g, 2);
      expect(g.dummy.char.id, c.id);
      for (var i = 0; i < 30; i++) { g.pointerDown(px(g.dummy.parts['head']!)); g.pointerUp(); _run(g, 0.2); }
      _expectSane(g, 'char ${c.id}');
    }
  });

  test('KO, revive and coins', () async {
    final g = await _newGame();
    g.inv.add('w', 'sniper');
    g.equip('w', 'sniper');
    final before = g.wallet.bal;
    for (var i = 0; i < 40 && g.cur.name != 'dead'; i++) { g.pointerDown(px(g.dummy.parts['head']!)); g.pointerUp(); _run(g, 1.4); }
    expect(g.wallet.bal, greaterThan(before));
    _run(g, 4);
    expect(g.cur.name, 'alive', reason: 'dummy should revive after a KO');
    expect(g.dummy.hp, g.dummy.max.toDouble());
  });
}
