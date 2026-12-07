import 'dart:ui' as ui;
import 'package:dummy_day/core/ads.dart';
import 'package:dummy_day/core/config.dart';
import 'package:dummy_day/core/repos.dart';
import 'package:dummy_day/game/entities.dart';
import 'package:dummy_day/game/game.dart';
import 'package:dummy_day/game/painter.dart';
import 'package:dummy_day/game/sfx.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// An ad that always completes.
class _AlwaysAd implements AdAdapter {
  int shown = 0;
  @override
  Future<bool> showRewarded() async { shown++; return true; }
}

Future<(DummyGame, Store)> _game() async {
  SharedPreferences.setMockInitialValues({});
  final store = Store(await SharedPreferences.getInstance());
  return (DummyGame(store: store, ads: AdFacade(_AlwaysAd()), sfx: Sfx(), voice: Voice()), store);
}
void _run(DummyGame g, double s) { for (var i = 0; i < s * 60; i++) g.tick(1 / 60); }
void _draw(DummyGame g) { final r = ui.PictureRecorder(); GamePainter(g).paint(Canvas(r), const Size(vw, vh)); r.endRecording().dispose(); }

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('rage fills from hits, unleashes a barrage with double damage, then ends', () async {
    final (g, _) = await _game();
    g.inv.add('w', 'sniper'); g.equip('w', 'sniper');
    _run(g, 1);
    for (var i = 0; i < 80 && !g.rageReady; i++) { g.pointerDown(px(g.dummy.parts['torso']!)); g.pointerUp(); _run(g, 0.6); }
    expect(g.rageReady, isTrue, reason: 'rage never filled');
    while (!g.isLive) _run(g, 0.5);
    final hits = g.hits;
    g.unleashRage();
    expect(g.rageT, greaterThan(0));
    expect(g.rage, 0);
    _run(g, 3); _draw(g);
    expect(g.hits, greaterThan(hits), reason: 'the barrage should land hits');
    _run(g, 4);
    expect(g.rageT, 0);
  });

  test('marks pile up on hits and clear on revive', () async {
    final (g, _) = await _game();
    g.inv.add('w', 'bat'); g.equip('w', 'bat');
    _run(g, 1);
    for (var i = 0; i < 25 && g.marks.isEmpty; i++) { g.pointerDown(px(g.dummy.parts['head']!)); g.pointerUp(); _run(g, 0.5); }
    expect(g.marks, isNotEmpty);
    _draw(g);
    g.equip('c', g.dummy.char.id); // re-equipping revives
    _run(g, 0.1);
    expect(g.marks, isEmpty);
  });

  test('ad trial lends a locked weapon for 90 seconds', () async {
    final (g, _) = await _game();
    expect(g.inv.has('w', 'nuke'), isFalse);
    await g.tryWeapon('nuke');
    expect(g.heldId, 'nuke');
    expect(g.weapon.cfg.id, 'nuke');
    _run(g, 91);
    expect(g.trialId, isNull);
    expect(g.weapon.cfg.id, g.inv.sw);
    expect(g.inv.has('w', 'nuke'), isFalse, reason: 'a trial never grants ownership');
  });

  test('KO offers a tripled payout through an ad', () async {
    final (g, _) = await _game();
    g.inv.add('w', 'sniper'); g.equip('w', 'sniper');
    for (var i = 0; i < 60 && g.koOffer == 0; i++) { g.pointerDown(px(g.dummy.parts['head']!)); g.pointerUp(); _run(g, 0.5); }
    expect(g.koOffer, greaterThan(0));
    final before = g.wallet.bal, amt = g.koOffer;
    await g.claimKoOffer();
    expect(g.wallet.bal, before + amt);
    expect(g.koOffer, 0);
  });

  test('custom name is shown and saved', () async {
    final (g, store) = await _game();
    g.setCustom(g.dummy.char.id, name: '  Mr. Manager ');
    expect(g.dummyName, 'Mr. Manager');
    final g2 = DummyGame(store: store, ads: AdFacade(_AlwaysAd()), sfx: Sfx(), voice: Voice());
    expect(g2.dummyName, 'Mr. Manager');
    g.setCustom(g.dummy.char.id, name: '');
    expect(g.dummyName, g.dummy.char.name);
  });

  test('barrels chain-react, debris flies, objects respawn', () async {
    final (g, _) = await _game();
    g.equip('a', 'chamber');
    _run(g, 1);
    final barrels = g.sceneryBodies.where((b) => (b.userData as PropTag).kind == 'barrel').toList();
    expect(barrels.length, 2);
    final before = g.smashes;
    g.damageProp(barrels.first, 999); // smash one: its blast should set off the other
    expect((barrels.first.userData as PropTag).broken, isTrue);
    _run(g, 1.2);
    _draw(g);
    expect((barrels.last.userData as PropTag).broken, isTrue, reason: 'blast should chain to the neighbouring barrel');
    expect(g.smashes, greaterThanOrEqualTo(before + 2));
    _run(g, 9);
    expect(barrels.every((b) => !(b.userData as PropTag).broken), isTrue, reason: 'objects come back');
    _draw(g);
  });

  test('guns and melee wear objects down', () async {
    final (g, _) = await _game();
    g.equip('a', 'chamber');
    _run(g, 1);
    final crate = g.sceneryBodies.firstWhere((b) => (b.userData as PropTag).kind == 'crate');
    final tag = crate.userData as PropTag;
    g.inv.add('w', 'popgun'); g.equip('w', 'popgun');
    for (var i = 0; i < 40 && !tag.broken; i++) { if (!tag.broken) { g.pointerDown(px(crate)); g.pointerUp(); } _run(g, 0.35); }
    expect(tag.broken || tag.hp < tag.maxHp, isTrue);
  });

  test('first-play coach: hit, smash, free rage, personalise, then never again', () async {
    final (g, store) = await _game();
    g.inv.add('w', 'bat'); g.equip('w', 'bat');
    expect(g.tut, 0);
    expect(g.tutTarget, isNotNull);
    for (var i = 0; i < 20 && g.tut == 0; i++) { g.pointerDown(px(g.dummy.parts['torso']!)); g.pointerUp(); _run(g, 0.4); }
    expect(g.tut, 1);
    final target = g.tutTarget!;
    final b = g.sceneryBodies.firstWhere((b) => (px(b) - target).distance < 1);
    g.damageProp(b, 999);
    expect(g.tut, 2);
    expect(g.rageReady, isTrue, reason: 'step 2 hands out a free rage');
    while (!g.isLive) _run(g, 0.3);
    g.unleashRage();
    _run(g, 7);
    expect(g.tut, 3);
    g.tutNext();
    expect(g.tut, DummyGame.tutDone);
    final g2 = DummyGame(store: store, ads: AdFacade(_AlwaysAd()), sfx: Sfx(), voice: Voice());
    expect(g2.tut, DummyGame.tutDone, reason: 'the coach shows once');
  });
}
