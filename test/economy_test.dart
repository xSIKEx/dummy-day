import 'package:dummy_day/core/economy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('coins follow damage, not hit count', () {
    final oneBig = Economy.coinsForHit(40, 1, 1, 1);
    final manySmall = List.generate(10, (i) => Economy.coinsForHit(4, 1, 1, 1)).reduce((a, b) => a + b);
    expect(oneBig, closeTo(manySmall, 1e-9));
  });
  test('upgrade cost grows with level', () {
    expect(Economy.upgradeCost(1000, 2), greaterThan(Economy.upgradeCost(1000, 1)));
  });
  test('combo bonus is capped', () {
    expect(Economy.comboBonus(50), Economy.comboBonus(11));
  });
  test('ad pays 1000 coins and the boost lasts 20 minutes', () {
    expect(Economy.adCoins, 1000);
    expect(Economy.boostSecs, 20 * 60);
  });
}
