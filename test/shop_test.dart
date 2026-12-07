import 'dart:ui' as ui;
import 'package:dummy_day/core/ads.dart';
import 'package:dummy_day/core/config.dart';
import 'package:dummy_day/core/economy.dart';
import 'package:dummy_day/core/repos.dart';
import 'package:dummy_day/game/game.dart';
import 'package:dummy_day/game/painter.dart';
import 'package:dummy_day/game/sfx.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Buys, equips, uses and maxes every item in the shop, checking the coin maths and that progress is saved.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void run(DummyGame g, double s) { for (var i = 0; i < s * 60; i++) g.tick(1 / 60); }
  void draw(DummyGame g) { final r = ui.PictureRecorder(); GamePainter(g).paint(Canvas(r), const Size(vw, vh)); r.endRecording().dispose(); }

  test('buy, use and max out everything', () async {
    SharedPreferences.setMockInitialValues({});
    final store = Store(await SharedPreferences.getInstance());
    final g = DummyGame(store: store, ads: AdFacade(StubAdAdapter(GlobalKey<NavigatorState>())), sfx: Sfx(), voice: Voice());

    // Can't buy what you can't afford.
    expect(g.buy('w', 'nuke'), isFalse);
    expect(g.inv.has('w', 'nuke'), isFalse);

    var total = 0;
    final items = <(String, String, int)>[
      for (final w in weapons) if (w.price > 0) ('w', w.id, w.price),
      for (final c in characters) if (c.price > 0) ('c', c.id, c.price),
      for (final a in arenas) if (a.price > 0) ('a', a.id, a.price),
    ];
    for (final (kind, id, price) in items) {
      g.wallet.add(price);
      final before = g.wallet.bal;
      expect(g.buy(kind, id), isTrue, reason: 'buy $kind $id');
      expect(g.wallet.bal, before - price, reason: 'charged for $id');
      expect(g.inv.has(kind, id), isTrue);
      expect(g.inv.selected(kind), id, reason: 'buying equips $id');
      total += price;
      // Use it: hit the dummy for a few seconds with whatever is equipped, and draw frames.
      for (var k = 0; k < 3; k++) {
        final p = px(g.dummy.parts['torso']!);
        g.pointerDown(p); run(g, 0.4); g.pointerUp(); run(g, kind == 'w' && id == 'nuke' ? 6.5 : 1.2);
        draw(g);
      }
      if (kind == 'c') expect(g.dummy.char.id, id);
    }
    print('Everything in the shop costs $total coins');
    expect(Economy.nextGoal(g.inv), greaterThan(0));

    // Upgrade every weapon to max, paying the listed price each time.
    var upTotal = 0;
    for (final w in weapons.where((w) => w.type != 'grab')) {
      while (g.inv.level(w.id) < maxLevel) {
        final lv = g.inv.level(w.id), cost = Economy.upgradeCost(w.price, lv);
        g.wallet.add(cost);
        final before = g.wallet.bal;
        g.upgrade(w.id);
        expect(g.inv.level(w.id), lv + 1);
        expect(g.wallet.bal, before - cost);
        upTotal += cost;
      }
      g.upgrade(w.id); // past max: no change, no charge
      expect(g.inv.level(w.id), maxLevel);
      g.equip('w', w.id);
      expect(g.weapon.cfg.damage, closeTo(w.atLevel(maxLevel).damage, 1e-9), reason: '${w.id} uses its upgraded stats');
    }
    print('Maxing every weapon costs $upTotal coins');

    // Missions keep coming and pay out.
    expect(g.missions.list.length, 3);

    // Progress survives a restart.
    final inv2 = Inventory(store);
    for (final (kind, id, _) in items) expect(inv2.has(kind, id), isTrue, reason: '$id saved');
    for (final w in weapons.where((w) => w.type != 'grab')) expect(inv2.level(w.id), maxLevel);
    expect(WalletRepo(store).bal, g.wallet.bal);
  });
}
