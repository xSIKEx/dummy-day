// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'package:dummy_day/core/ads.dart';
import 'package:dummy_day/core/config.dart';
import 'package:dummy_day/core/economy.dart';
import 'package:dummy_day/core/repos.dart';
import 'package:dummy_day/game/game.dart';
import 'package:dummy_day/game/sfx.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Slow balance check (about 2 minutes): run with `flutter test tools/playthrough_test.dart`.
/// A bot plays honestly: best owned weapon at the torso, claims missions and the daily, buys the cheapest thing it can.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('pacing', () async {
    SharedPreferences.setMockInitialValues({});
    final g = DummyGame(store: Store(await SharedPreferences.getInstance()), ads: AdFacade(StubAdAdapter(GlobalKey<NavigatorState>())), sfx: Sfx(), voice: Voice());
    String fmt(double s) => '${(s / 3600).floor()}h${((s % 3600) / 60).floor().toString().padLeft(2, '0')}m';
    await g.claimDaily(false);
    var tapCd = 0.0, lastReport = 0.0, lastBal = 0;
    const limit = 8 * 3600.0;
    bool allDone() => Economy.nextGoal(g.inv) == 5000 && weapons.where((w) => w.type != 'grab').every((w) => g.inv.level(w.id) >= maxLevel);
    while (g.t < limit && !allDone()) {
      final cands = <(String, String, int)>[
        for (final w in weapons) if (!g.inv.has('w', w.id)) ('w', w.id, w.price),
        for (final c in characters) if (!g.inv.has('c', c.id)) ('c', c.id, c.price),
        for (final a in arenas) if (!g.inv.has('a', a.id)) ('a', a.id, a.price),
      ]..sort((a, b) => a.$3.compareTo(b.$3));
      if (cands.isNotEmpty) {
        final c = cands.first;
        if (g.wallet.bal >= c.$3) { g.buy(c.$1, c.$2); print('${fmt(g.t)}  bought ${c.$1} ${c.$2} (${c.$3})'); }
      } else {
        final ups = weapons.where((w) => w.type != 'grab' && g.inv.level(w.id) < maxLevel).toList()
          ..sort((a, b) => Economy.upgradeCost(a.price, g.inv.level(a.id)).compareTo(Economy.upgradeCost(b.price, g.inv.level(b.id))));
        if (ups.isNotEmpty && g.wallet.bal >= Economy.upgradeCost(ups.first.price, g.inv.level(ups.first.id))) {
          g.upgrade(ups.first.id); print('${fmt(g.t)}  upgraded ${ups.first.id} -> ${g.inv.level(ups.first.id)}');
        }
      }
      for (final m in List.of(g.missions.list)) if (m.done) g.claimMission(m.id);
      final best = weapons.where((w) => g.inv.has('w', w.id) && w.type != 'grab').reduce((a, b) => a.price >= b.price ? a : b);
      if (g.inv.sw != best.id) g.equip('w', best.id);
      final target = px(g.dummy.parts['torso']!);
      if (g.weapon.cfg.rate > 0) {
        if (!g.down) g.pointerDown(target);
        g.pointerMove(target);
      } else {
        tapCd -= 1 / 60;
        if (tapCd <= 0) { g.pointerDown(target); g.pointerUp(); tapCd = 0.2; }
      }
      g.tick(1 / 60);
      if (g.t - lastReport >= 1800) {
        lastReport = g.t;
        print('${fmt(g.t)}  wallet ${g.wallet.bal}, weapon ${g.inv.sw}, earned ${g.wallet.bal - lastBal} in last 30m');
        lastBal = g.wallet.bal;
      }
    }
    print('END ${fmt(g.t)} allDone=${allDone()} wallet=${g.wallet.bal} hits=${g.hits}');
  }, timeout: const Timeout(Duration(minutes: 20)));
}
