import 'dart:math';
import 'config.dart';
import 'repos.dart';

/// Pure rules: no storage, no UI. Coins follow damage, not hit count, so a fast gun gets no free ride.
/// Ads, the daily reward and missions pay a share of the next thing the player is saving for.
class Economy {
  // Tuned so something new unlocks every few minutes early on (about 2.5x the original pace).
  static const comboWindow = 1.1, hitRate = 0.1, koRate = 0.15;
  static const boostMult = 2, boostSecs = 20 * 60;
  /// Flat payout for watching a rewarded ad.
  static const adCoins = 1000;
  static double comboBonus(int combo) => 1 + min(max(combo - 1, 0), 10) * 0.05;
  static double coinsForHit(double dmg, double weaponMult, double charMult, int combo) =>
      dmg * hitRate * weaponMult * charMult * comboBonus(combo);
  static double koBonus(int maxHp, double charMult) => maxHp * koRate * charMult;
  static int upgradeCost(int price, int lv) => (max(80, price * 0.6) * pow(lv, 1.5)).round();
  static int dailyReward(int day, int goal) => max(100, ((goal * (0.08 + 0.02 * (day - 1))) / 10).round() * 10);
  static int missionReward(int goal, double share) => max(40, ((goal * share) / 5).round() * 5);

  /// Price of the cheapest thing still locked, or the cheapest upgrade once everything is owned.
  static int nextGoal(Inventory inv) {
    final locked = <int>[
      ...weapons.where((w) => !inv.has('w', w.id)).map((w) => w.price),
      ...characters.where((c) => !inv.has('c', c.id)).map((c) => c.price),
      ...arenas.where((a) => !inv.has('a', a.id)).map((a) => a.price),
    ];
    if (locked.isNotEmpty) return locked.reduce(min);
    final ups = weapons.where((w) => w.type != 'grab' && inv.level(w.id) < maxLevel).map((w) => upgradeCost(w.price, inv.level(w.id)));
    return ups.isEmpty ? 5000 : ups.reduce(min);
  }
}
