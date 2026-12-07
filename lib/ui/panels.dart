import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../core/config.dart';
import '../core/economy.dart';
import '../game/game.dart';
import '../core/skin.dart';
import '../game/painter.dart';
import 'widgets.dart';

/// Sheets stop short of the top so the arena (and the unlock confetti) stays in view above them.
Future<void> _sheet(BuildContext context, Widget child) => showModalBottomSheet<void>(
      context: context, isScrollControlled: true, useSafeArea: true, backgroundColor: skin.page,
      showDragHandle: true, barrierColor: const Color(0x55000000),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      constraints: const BoxConstraints(maxWidth: 760),
      // Landscape screens are short: use nearly all the height.
      builder: (ctx) => FractionallySizedBox(heightFactor: MediaQuery.sizeOf(ctx).width > MediaQuery.sizeOf(ctx).height ? 0.94 : 0.74, child: child),
    );
Future<void> showShop(BuildContext context, DummyGame g, [String tab = 'w']) => _sheet(context, ShopSheet(g, tab));
Future<void> showRewards(BuildContext context, DummyGame g) => _sheet(context, RewardsSheet(g));

Widget _title(String s) => Text(s, style: TextStyle(color: skin.onPage, fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: -0.3, shadows: skin.bold ? [Shadow(color: skin.ink, offset: const Offset(0, 3))] : null));
Widget _close(BuildContext context) => SizedBox(width: 44, child: IconPill(Icons.close_rounded, onTap: () => Navigator.pop(context)));
Widget _coins(int n) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: cardDeco(radius: 20),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.circle, size: 14, color: cCoin),
        const SizedBox(width: 6),
        Text('$n', style: TextStyle(color: cInk, fontWeight: FontWeight.w900, fontSize: 15)),
      ]),
    );
Widget _icon(CustomPainter p) => CustomPaint(painter: p, size: Size.infinite);

class ShopSheet extends StatefulWidget {
  final DummyGame g;
  final String tab;
  const ShopSheet(this.g, this.tab, {super.key});
  @override
  State<ShopSheet> createState() => _ShopSheetState();
}
class _ShopSheetState extends State<ShopSheet> {
  late String tab = widget.tab;
  static const names = {'w': 'Weapons', 'c': 'Dummies', 'a': 'Arenas'};

  @override
  Widget build(BuildContext context) {
    final g = widget.g;
    return ListenableBuilder(
      listenable: g,
      builder: (context, _) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Expanded(child: _title('Shop')), _coins(g.wallet.bal), const SizedBox(width: 8), _close(context)]),
          const SizedBox(height: 12),
          Row(children: [
            for (final k in names.keys) Expanded(child: Padding(padding: const EdgeInsets.only(right: 8), child: GButton(names[k]!, selected: tab == k, center: true, onTap: () => setState(() => tab = k)))),
          ]),
          const SizedBox(height: 12),
          Expanded(child: ListView(children: _rows(g))),
        ]),
      ),
    );
  }

  List<Widget> _rows(DummyGame g) {
    final inv = g.inv;
    if (tab == 'w') {
      return [
        for (final w in weapons)
          () {
            final own = inv.has('w', w.id), sel = inv.sw == w.id, lv = inv.level(w.id), s = w.atLevel(lv);
            final sub = w.type == 'grab'
                ? 'drag a body part, let go to throw'
                : '${w.tag}${own ? ', level $lv/$maxLevel' : ''}, damage ${s.damage.round()}${w.pellets > 0 ? ' x${w.pellets}' : ''}${w.mag > 0 ? ', ${w.mag}-round magazine' : ''}, coins x${s.coinMult}';
            final b = <Widget>[];
            if (own && w.type != 'grab') {
              if (lv < maxLevel) {
                final cost = Economy.upgradeCost(w.price, lv);
                b.add(GButton('Upgrade $cost', sub: 'to level ${lv + 1}', coin: true, onTap: g.wallet.bal >= cost ? () => g.upgrade(w.id) : null));
              } else {
                b.add(const GButton('Max level'));
              }
            }
            if (sel && g.trialId == null) b.add(const GButton('Equipped'));
            else if (own) b.add(GButton('Equip', onTap: () { g.equip('w', w.id); Navigator.pop(context); }));
            else if (g.trialId == w.id) b.add(GButton('On trial', sub: '${g.trialT.ceil()}s left'));
            else {
              b.add(GButton('Buy ${w.price}', coin: true, onTap: g.wallet.bal >= w.price ? () => g.buy('w', w.id) : null));
              b.add(GButton('Try 90s', sub: g.ads.ok ? 'watch a video' : 'ad unavailable', selected: true, onTap: g.ads.ok ? () { Navigator.pop(context); g.tryWeapon(w.id); } : null));
            }
            return ItemCard(leading: _icon(WeaponIcon(w)), title: w.name, sub: sub, buttons: b);
          }(),
      ];
    }
    if (tab == 'c') {
      return [
        for (final c in characters)
          ItemCard(
            leading: _icon(CharAvatar(c)),
            title: c.name,
            sub: '${(g.custom[c.id]?['name'] as String?)?.isNotEmpty == true ? '"${g.custom[c.id]['name']}", ' : ''}${c.look.f ? 'girl' : 'boy'}, health ${c.hp}, coins x${c.coinMult}',
            buttons: [
              if (inv.has('c', c.id)) GButton('Personalise', onTap: () => showPersonalise(context, g, c.id)),
              if (inv.sc == c.id) const GButton('Equipped')
              else if (inv.has('c', c.id)) GButton('Equip', onTap: () => g.equip('c', c.id))
              else GButton('Buy ${c.price}', coin: true, onTap: g.wallet.bal >= c.price ? () => g.buy('c', c.id) : null),
            ],
          ),
      ];
    }
    return [
      for (final a in arenas)
        ItemCard(
          leading: _icon(ArenaSwatch(a.id)),
          title: a.name,
          sub: a.desc,
          buttons: [
            if (inv.sa == a.id) const GButton('Equipped')
            else if (inv.has('a', a.id)) GButton('Equip', onTap: () => g.equip('a', a.id))
            else GButton('Buy ${a.price}', coin: true, onTap: g.wallet.bal >= a.price ? () => g.buy('a', a.id) : null),
          ],
        ),
    ];
  }
}

class RewardsSheet extends StatelessWidget {
  final DummyGame g;
  const RewardsSheet(this.g, {super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: g,
        builder: (context, _) {
          final adOk = g.ads.ok, n = g.daily.nextStreak, amt = Economy.dailyReward(n, Economy.nextGoal(g.inv));
          final bm = ((g.boostUntil - DateTime.now().millisecondsSinceEpoch) / 60000).ceil().clamp(1, 99);
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [Expanded(child: _title('Rewards')), _coins(g.wallet.bal), const SizedBox(width: 8), _close(context)]),
              const SizedBox(height: 12),
              Expanded(
                child: ListView(children: [
                  if (g.daily.ready)
                    ItemCard(done: true, title: 'Daily reward, day $n of 7', sub: '+$amt coins. Come back each day to grow it.', buttons: [
                      GButton('Claim $amt', coin: true, onTap: () => g.claimDaily(false)),
                      GButton('Claim ${amt * 2}', sub: adOk ? 'watch an ad' : 'ad unavailable', onTap: adOk ? () => g.claimDaily(true) : null),
                    ])
                  else
                    ItemCard(title: 'Daily reward', sub: 'Claimed. Day ${g.daily.streak} streak, come back tomorrow.'),
                  ItemCard(
                    done: g.boostOn,
                    title: 'Coin boost',
                    sub: g.boostOn ? 'On: 2x coins from every hit, about $bm min left.' : 'Watch an ad for 2x coins from every hit for ${Economy.boostSecs ~/ 60} minutes.',
                    buttons: [if (!g.boostOn) GButton('Start boost', sub: adOk ? 'watch an ad' : 'ad unavailable', coin: true, onTap: adOk ? g.startBoost : null)],
                  ),
                  Padding(padding: const EdgeInsets.fromLTRB(0, 8, 0, 10), child: Text('Missions', style: TextStyle(color: skin.onPage, fontSize: 20, fontWeight: FontWeight.w900))),
                  for (final m in g.missions.list)
                    ItemCard(
                      done: m.done,
                      title: m.text,
                      sub: '${m.progress.clamp(0, m.goal)} / ${m.goal}, reward ${m.reward} coins',
                      extra: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: (m.progress / m.goal).clamp(0.0, 1.0), minHeight: 8, backgroundColor: skin.dark ? const Color(0xFF0F1118) : const Color(0x1F000000), color: m.done ? cMint : cCoin)),
                      ),
                      buttons: [if (m.done) GButton('Claim', coin: true, onTap: () => g.claimMission(m.id))],
                    ),
                ]),
              ),
            ]),
          );
        },
      );
}

Future<void> _dialog(BuildContext context, Widget Function(BuildContext) body) => showDialog<void>(
      context: context,
      barrierColor: const Color(0x88000000),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Container(decoration: cardDeco(radius: 26), child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 20, 20, 18), child: body(ctx))),
        ),
      ),
    );

/// Tapping a locked weapon: buy it now, or watch an ad to try it for 90 seconds.
Future<void> showWeaponOffer(BuildContext context, DummyGame g, WeaponCfg w) => _dialog(context, (ctx) => ListenableBuilder(
      listenable: g,
      builder: (ctx, _) {
        final afford = g.wallet.bal >= w.price, adOk = g.ads.ok;
        return Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(width: 120, height: 90, child: CustomPaint(painter: WeaponIcon(w))),
          const SizedBox(height: 8),
          Text(w.name, style: TextStyle(color: cInk, fontSize: 24, fontWeight: FontWeight.w900)),
          Text(w.tag, style: TextStyle(color: cMuted, fontWeight: FontWeight.w700)),
          const SizedBox(height: 18),
          SizedBox(width: double.infinity, child: GButton('Try it free for 90s', sub: adOk ? 'watch a short video' : g.ads.blockedReason ?? 'ad unavailable', selected: true, center: true,
              onTap: adOk ? () { Navigator.pop(ctx); g.tryWeapon(w.id); } : null)),
          const SizedBox(height: 10),
          SizedBox(width: double.infinity, child: GButton('Buy for ${w.price}', sub: afford ? 'yours forever' : 'you have ${g.wallet.bal}', coin: true, center: true,
              onTap: afford ? () { Navigator.pop(ctx); g.buy('w', w.id); } : null)),
        ]);
      },
    ));

/// Give a dummy a custom name and a face photo.
Future<void> showPersonalise(BuildContext context, DummyGame g, String charId) {
  final ch = characterById(charId);
  final ctl = TextEditingController(text: (g.custom[charId]?['name'] as String?) ?? '');
  return _dialog(context, (ctx) => ListenableBuilder(
        listenable: g,
        builder: (ctx, _) {
          final photo = g.custom[charId]?['photo'] as String?;
          return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Make it personal', style: TextStyle(color: cInk, fontSize: 22, fontWeight: FontWeight.w900)),
            Text('Name it after whoever is stressing you out. It stays on your phone.', style: TextStyle(color: cMuted, fontWeight: FontWeight.w600, fontSize: 13)),
            const SizedBox(height: 16),
            Row(children: [
              Container(
                width: 72, height: 72,
                decoration: BoxDecoration(shape: BoxShape.circle, color: skin.selectedBg, border: Border.all(color: skin.cardEdge, width: skin.edgeW)),
                clipBehavior: Clip.antiAlias,
                child: photo != null ? Image.memory(base64Decode(photo), fit: BoxFit.cover, gaplessPlayback: true) : Padding(padding: const EdgeInsets.all(8), child: CustomPaint(painter: CharAvatar(ch))),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  GButton(photo == null ? 'Add a face photo' : 'Change photo', center: true, coin: true, onTap: () async {
                    try {
                      final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 320, maxHeight: 320, imageQuality: 82);
                      if (x == null) return;
                      g.setCustom(charId, photoB64: base64Encode(await x.readAsBytes()));
                    } catch (_) {
                      g.say('Could not open your photos.');
                    }
                  }),
                  if (photo != null) ...[const SizedBox(height: 8), GButton('Remove photo', center: true, onTap: () => g.setCustom(charId, clearPhoto: true))],
                ]),
              ),
            ]),
            const SizedBox(height: 14),
            TextField(
              controller: ctl,
              maxLength: 18,
              textCapitalization: TextCapitalization.words,
              style: TextStyle(color: cInk, fontWeight: FontWeight.w800, fontSize: 16),
              decoration: InputDecoration(
                hintText: ch.name,
                hintStyle: TextStyle(color: cMuted),
                filled: true,
                fillColor: skin.dark ? const Color(0xFF0F1118) : skin.selectedBg,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                counterStyle: TextStyle(color: cMuted),
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(width: double.infinity, child: GButton('Save', selected: true, center: true, onTap: () { g.setCustom(charId, name: ctl.text); Navigator.pop(ctx); })),
          ]);
        },
      ));
}
