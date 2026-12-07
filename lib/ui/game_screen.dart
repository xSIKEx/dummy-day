import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../core/config.dart';
import '../core/economy.dart';
import '../core/skin.dart';
import '../game/game.dart';
import '../game/painter.dart';
import 'panels.dart';
import 'widgets.dart';

/// Switches the look and remembers it.
void setSkin(DummyGame g, Skin s) {
  skinNotifier.value = s;
  g.store.setJson('dd.skin', s.id);
}

class GameScreen extends StatefulWidget {
  final DummyGame game;
  const GameScreen(this.game, {super.key});
  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  late final GamePainter _painter = GamePainter(widget.game);
  Duration _last = Duration.zero;
  DummyGame get g => widget.game;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) {
      final dt = (elapsed - _last).inMicroseconds / 1e6;
      _last = elapsed;
      g.tick(dt);
    })..start();
    // Refresh buttons that depend on the clock (ad cooldown) now and then.
    Future.doWhile(() async {
      await Future.delayed(const Duration(seconds: 2));
      if (!mounted) return false;
      setState(() {});
      return true;
    });
    // The daily reward waits until the first-play coach is finished.
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted && g.daily.ready && g.tut >= DummyGame.tutDone) showRewards(context, g); });
  }

  @override
  void dispose() { _ticker.dispose(); super.dispose(); }

  /// Extra stage height a tall view may show above the stage, in stage units.
  static const double _maxExtra = 220;

  /// The arena. On phones the camera shows only part of the stage's width (zoomed in) and follows the dummy.
  Widget _arena(double maxW, double maxH, {required bool zoom}) {
    final camW = zoom ? min(vw, 420.0) : vw;
    var w = maxW, hg = maxH / maxW * camW;
    if (hg < vh) { hg = vh; w = maxH * camW / vh; }
    hg = hg.clamp(vh, vh + _maxExtra);
    g.camW = camW;
    g.viewTop = vh - hg;
    final h = w * hg / camW, k = w / camW;
    Offset toGame(Offset p) => Offset(p.dx / k + g.camX, p.dy / k + g.viewTop);
    final r = BorderRadius.circular(24);
    return Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        borderRadius: r,
        border: Border.all(color: skin.cardEdge, width: skin.bold ? 3 : 1),
        boxShadow: skin.bold ? [BoxShadow(color: skin.ink, offset: const Offset(0, 5))] : [BoxShadow(color: skin.accent.withValues(alpha: 0.18), blurRadius: 30)],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(skin.bold ? 21 : 23),
        child: Stack(children: [
          Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) => g.pointerDown(toGame(e.localPosition)),
            onPointerMove: (e) => g.pointerMove(toGame(e.localPosition)),
            onPointerUp: (_) => g.pointerUp(),
            onPointerCancel: (_) => g.pointerUp(),
            child: CustomPaint(painter: _painter, size: Size(w, h)),
          ),
          ArenaOverlay(g),
        ]),
      ),
    );
  }

  /// The goal: the cheapest thing still locked (or the cheapest upgrade), as one slim line.
  Widget _goal() => ListenableBuilder(
        listenable: g,
        builder: (context, _) {
          final inv = g.inv, bal = g.wallet.bal;
          final cands = <(int, String, String, CustomPainter)>[
            for (final w in weapons) if (!inv.has('w', w.id)) (w.price, 'w', w.name, WeaponIcon(w)),
            for (final c in characters) if (!inv.has('c', c.id)) (c.price, 'c', c.name, CharAvatar(c)),
            for (final a in arenas) if (!inv.has('a', a.id)) (a.price, 'a', a.name, ArenaSwatch(a.id)),
          ];
          var verb = 'Unlock';
          if (cands.isEmpty) {
            verb = 'Upgrade';
            for (final w in weapons) {
              if (w.type == 'grab' || inv.level(w.id) >= maxLevel) continue;
              cands.add((Economy.upgradeCost(w.price, inv.level(w.id)), 'w', w.name, WeaponIcon(w)));
            }
          }
          if (cands.isEmpty) return const SizedBox(height: 10);
          cands.sort((a, b) => a.$1.compareTo(b.$1));
          final (price, kind, name, icon) = cands.first;
          final ready = bal >= price, p = (bal / price).clamp(0.0, 1.0);
          final txt = ready ? skin.onAccent : skin.onPage;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => showShop(context, g, kind),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              padding: const EdgeInsets.fromLTRB(6, 5, 12, 5),
              decoration: ready ? cardDeco(color: skin.accent, radius: 16) : null,
              child: Row(children: [
                SizedBox(width: 26, height: 26, child: CustomPaint(painter: icon)),
                const SizedBox(width: 8),
                Text(ready ? '$verb $name!' : name, style: TextStyle(color: txt, fontWeight: FontWeight.w900, fontSize: 13.5)),
                const SizedBox(width: 10),
                Expanded(
                  child: ready
                      ? const SizedBox()
                      : ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(end: p), duration: const Duration(milliseconds: 400), curve: Curves.easeOut,
                            builder: (_, v, __) => LinearProgressIndicator(value: v, minHeight: 8, backgroundColor: skin.dark ? const Color(0xFF1C2030) : Colors.black.withValues(alpha: 0.18), color: skin.coin),
                          ),
                        ),
                ),
                const SizedBox(width: 10),
                Text(ready ? 'TAP' : '$price', style: TextStyle(color: ready ? txt : skin.onPageMuted, fontWeight: FontWeight.w900, fontSize: 12.5)),
              ]),
            ),
          );
        },
      );

  void _settings() => showModalBottomSheet<void>(
        context: context,
        backgroundColor: skin.page,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        builder: (ctx) => ListenableBuilder(
          listenable: Listenable.merge([g, skinNotifier]),
          builder: (ctx, _) {
            Widget row(String label, List<(String, bool, VoidCallback)> opts) => Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Row(children: [
                    SizedBox(width: 80, child: Text(label, style: TextStyle(color: skin.onPage, fontWeight: FontWeight.w900, fontSize: 15))),
                    for (final (t, on, tap) in opts) Expanded(child: Padding(padding: const EdgeInsets.only(left: 8), child: GButton(t, selected: on, center: true, onTap: tap))),
                  ]),
                );
            return Padding(
              padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Settings', style: TextStyle(color: skin.onPage, fontSize: 24, fontWeight: FontWeight.w900)),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: SizedBox(width: double.infinity, child: GButton('Personalise ${g.dummyName}', sub: 'give your dummy a name and a face', center: true, coin: true, onTap: () { Navigator.pop(ctx); showPersonalise(context, g, g.dummy.char.id); })),
                ),
                row('Style', [for (final s in skins) (s.name, skin.id == s.id, () => setSkin(g, s))]),
                row('Sound', [('On', !g.muted, () { if (g.muted) g.toggleMute(); }), ('Off', g.muted, () { if (!g.muted) g.toggleMute(); })]),
                row('Voice', [('On', g.voice.on, () { if (!g.voice.on) g.toggleVoice(); }), ('Off', !g.voice.on, () { if (g.voice.on) g.toggleVoice(); })]),
              ]),
            );
          },
        ),
      );

  /// Short status for the ad button.
  String _adSub() {
    final why = g.ads.blockedReason;
    if (why == null) return '+${Economy.adCoins}';
    if (!g.ads.online) return 'offline';
    final m = RegExp(r'(\d+)s').firstMatch(why);
    return m != null ? '${m[1]}s' : 'later';
  }

  Widget _bar() => ListenableBuilder(
        listenable: g,
        builder: (context, _) {
          final rc = g.readyCount;
          return Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
            child: Row(children: [
              Expanded(flex: 5, child: IconPill(Icons.storefront_rounded, label: 'Shop', color: skin.accent, fg: skin.onAccent, onTap: () => showShop(context, g))),
              const SizedBox(width: 10),
              Expanded(flex: 2, child: IconPill(Icons.emoji_events_rounded, badge: rc, onTap: () => showRewards(context, g))),
              const SizedBox(width: 10),
              Expanded(flex: 4, child: IconPill(Icons.play_circle_fill_rounded, label: _adSub(), color: skin.coin, fg: skin.onCoin, onTap: g.ads.ok ? g.watchAd : null)),
            ]),
          );
        },
      );

  Widget _weapons(bool wide) => ListenableBuilder(
        listenable: g,
        builder: (context, _) {
          final inv = g.inv;
          // Every weapon is shown: owned ones to equip, locked ones to buy or try for free with an ad.
          final shown = weapons;
          final eq = weaponById(g.heldId);
          List<Widget> tiles(bool names) => [
                for (final w in shown)
                  WeaponTile(w, owned: inv.has('w', w.id) || g.trialId == w.id, selected: g.heldId == w.id, level: inv.level(w.id), showName: names,
                      price: inv.has('w', w.id) || g.trialId == w.id ? null : w.price,
                      onTap: () {
                        if (inv.has('w', w.id)) { g.equip('w', w.id); } else if (g.trialId != w.id) { showWeaponOffer(context, g, w); }
                      }),
              ];
          final labelRow = Row(children: [
            Text(eq.name, style: TextStyle(color: skin.onPage, fontSize: 17, fontWeight: FontWeight.w900)),
            if (g.trialId != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: skin.coin, borderRadius: BorderRadius.circular(8)),
                child: Text('TRIAL ${g.trialT.ceil()}s', style: TextStyle(color: skin.onCoin, fontWeight: FontWeight.w900, fontSize: 11)),
              ),
            ] else if (eq.type != 'grab') ...[
              const SizedBox(width: 8),
              for (var i = 1; i <= maxLevel; i++)
                Container(width: 7, height: 7, margin: const EdgeInsets.only(right: 3), decoration: BoxDecoration(shape: BoxShape.circle, color: i <= inv.level(eq.id) ? skin.coin : skin.onPageMuted.withValues(alpha: 0.35))),
            ],
          ]);
          return LayoutBuilder(builder: (context, box) {
            const gap = 8.0, pad = 12.0;
            final avail = box.maxHeight - 44;
            final n = shown.length;
            double rowsH(int c) { final rows = (n / c).ceil(); return (avail - gap * (rows - 1)) / rows; }
            double cellW(int c) => (box.maxWidth - pad * 2 - gap * (c - 1)) / c;
            var cols = wide ? 4 : 5;
            while (cols < 7 && rowsH(cols) < min(cellW(cols) * 0.8, 46)) cols++;
            final tileH = min(rowsH(cols), cellW(cols)).clamp(40.0, 84.0);
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(pad, 12, pad, 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                labelRow,
                const SizedBox(height: 10),
                Wrap(spacing: gap, runSpacing: gap, children: [for (final t in tiles(tileH >= 70)) SizedBox(width: cellW(cols), height: tileH, child: t)]),
              ]),
            );
          });
        },
      );

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Skin>(
        valueListenable: skinNotifier,
        builder: (context, _, __) => Scaffold(
          backgroundColor: skin.page,
          body: SafeArea(
            child: LayoutBuilder(builder: (context, c) {
              final wide = c.maxWidth > c.maxHeight * 1.25;
              final head = Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
                child: Row(children: [
                  RichText(
                    text: TextSpan(
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, letterSpacing: -0.5, color: skin.onPage, shadows: skin.bold ? [Shadow(color: skin.ink, offset: const Offset(0, 3))] : null),
                      children: [const TextSpan(text: 'dummy '), TextSpan(text: 'day', style: TextStyle(color: skin.bold ? skin.coin : skin.accent))],
                    ),
                  ),
                  const Spacer(),
                  IconButton(tooltip: 'Personalise your dummy', onPressed: () => showPersonalise(context, g, g.dummy.char.id), icon: Icon(Icons.face_retouching_natural_rounded, color: skin.onPage, size: 26)),
                  IconButton(onPressed: _settings, icon: Icon(Icons.tune_rounded, color: skin.onPage, size: 26)),
                ]),
              );
              if (wide) {
                return Row(children: [
                  Expanded(child: LayoutBuilder(builder: (context, a) => Center(child: _arena(a.maxWidth - 20, a.maxHeight - 20, zoom: false)))),
                  SizedBox(width: 340, child: Column(children: [head, _goal(), Expanded(child: _weapons(true)), _bar()])),
                ]);
              }
              // Portrait: the arena is the hero; weapons and a slim bar sit below.
              final arenaH = max(c.maxHeight * 0.35, c.maxHeight - 345);
              return Column(children: [
                head,
                Center(child: _arena(c.maxWidth - 20, arenaH - 48, zoom: true)),
                _goal(),
                Expanded(child: _weapons(false)),
                _bar(),
              ]);
            }),
          ),
        ),
      );
}

/// A weapon in the grid: drawn icon, level dots; locked ones show their price.
class WeaponTile extends StatelessWidget {
  final WeaponCfg w;
  final bool owned, selected, showName;
  final int level;
  final int? price;
  final VoidCallback onTap;
  const WeaponTile(this.w, {super.key, required this.owned, required this.selected, required this.level, required this.showName, required this.onTap, this.price});

  @override
  Widget build(BuildContext context) {
    final bg = selected ? skin.selectedBg : owned ? skin.card : skin.lockedBg;
    return Press(
      onTap: onTap,
      deco: cardDeco(color: bg, radius: 16, border: selected ? skin.accent : null, lift: owned),
      padding: const EdgeInsets.fromLTRB(5, 5, 5, 4),
      child: Column(children: [
        Expanded(child: Opacity(opacity: owned ? 1 : 0.4, child: CustomPaint(painter: WeaponIcon(w), size: Size.infinite))),
        if (showName)
          FittedBox(fit: BoxFit.scaleDown, child: Text(w.name, maxLines: 1, style: TextStyle(color: skin.ink, fontWeight: FontWeight.w800, fontSize: 11, height: 1.1))),
        if (price != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(color: skin.coin, borderRadius: BorderRadius.circular(8)),
            child: FittedBox(fit: BoxFit.scaleDown, child: Text(price! >= 10000 ? '${(price! / 1000).round()}k' : '$price', style: TextStyle(color: skin.onCoin, fontWeight: FontWeight.w900, fontSize: 10))),
          ),
      ]),
    );
  }
}

/// Buttons that float over the arena: unleash rage, claim a KO bonus.
class ArenaOverlay extends StatelessWidget {
  final DummyGame g;
  const ArenaOverlay(this.g, {super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: g,
        builder: (context, _) => Stack(children: [
          if (g.tut < DummyGame.tutDone) Positioned.fill(child: Coach(g)),
          if (g.rageReady)
            Positioned(left: 10, bottom: 10, child: _Pulse(child: _chip('RAGE!', Icons.local_fire_department_rounded, const Color(0xFFFF2D2D), Colors.white, g.unleashRage, big: true))),
          if (g.koOffer > 0 && g.koOfferT > 0)
            Positioned(right: 10, bottom: 10, child: _chip('KO bonus +${g.koOffer}', Icons.play_circle_fill_rounded, skin.coin, skin.onCoin, g.ads.ok ? g.claimKoOffer : null)),
        ]),
      );

  Widget _chip(String text, IconData icon, Color bg, Color fg, VoidCallback? onTap, {bool big = false}) => Press(
        onTap: onTap,
        deco: cardDeco(color: bg, radius: 22),
        padding: EdgeInsets.symmetric(horizontal: big ? 16 : 12, vertical: big ? 10 : 8),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: fg, size: big ? 24 : 20),
          const SizedBox(width: 6),
          Text(text, style: TextStyle(color: fg, fontWeight: FontWeight.w900, fontSize: big ? 18 : 14)),
        ]),
      );
}

/// Gently pulses its child, to draw the eye.
class _Pulse extends StatefulWidget {
  final Widget child;
  const _Pulse({required this.child});
  @override
  State<_Pulse> createState() => _PulseState();
}
class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 650))..repeat(reverse: true);
  @override
  void dispose() { c.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => ScaleTransition(scale: Tween(begin: 0.94, end: 1.08).animate(CurvedAnimation(parent: c, curve: Curves.easeInOut)), child: widget.child);
}

/// First-play coach over the arena: a short card and a bouncing finger pointing at what to do.
class Coach extends StatelessWidget {
  final DummyGame g;
  const Coach(this.g, {super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final step = g.tut;
        final (title, body) = switch (step) {
          0 => ('Tap the dummy!', 'Hit it as hard and as often as you like.'),
          1 => ('Things break too', g.tutTargetName.contains('TNT') || g.tutTargetName.contains('barrel') ? 'Smash ${g.tutTargetName}. Explosives set each other off!' : 'Smash ${g.tutTargetName}. Almost everything in here breaks.'),
          2 => ('RAGE is full!', 'Tap RAGE for 6 seconds of double damage and chaos.'),
          _ => ('Make it personal', 'Name your dummy after whoever is stressing you out, and give it their face.'),
        };
        return Stack(children: [
          // The card. Steps 0 to 2 let touches through to the arena around it.
          Positioned(
            left: 12, right: 12, top: 58,
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
              decoration: cardDeco(radius: 18),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text(title, style: TextStyle(color: skin.ink, fontWeight: FontWeight.w900, fontSize: 16)),
                    const SizedBox(height: 2),
                    Text(body, style: TextStyle(color: skin.muted, fontWeight: FontWeight.w700, fontSize: 12.5)),
                    if (step == 3) ...[
                      const SizedBox(height: 10),
                      Row(children: [
                        GButton('Personalise', selected: true, onTap: () { g.tutNext(); showPersonalise(context, g, g.dummy.char.id); }),
                        const SizedBox(width: 8),
                        GButton('Later', onTap: g.tutNext),
                      ]),
                    ],
                  ]),
                ),
                if (step < 3)
                  TextButton(onPressed: g.tutSkip, child: Text('Skip', style: TextStyle(color: skin.muted, fontWeight: FontWeight.w800))),
              ]),
            ),
          ),
          // The pointer follows its target every frame (the camera and the dummy move).
          if (step <= 1)
            ValueListenableBuilder<int>(
              valueListenable: g.repaint,
              builder: (context, _, __) {
                final tgt = g.tutTarget;
                if (tgt == null) return const SizedBox();
                final k = box.maxWidth / g.camW, x = (tgt.dx - g.camX) * k, y = (tgt.dy - g.viewTop) * k, bob = sin(g.t * 7) * 7;
                if (x < -20 || x > box.maxWidth + 20) return const SizedBox();
                return Positioned(left: x - 14, top: y + 4 + bob, child: const IgnorePointer(child: _Finger()));
              },
            ),
          if (step == 2 && g.rageReady)
            ValueListenableBuilder<int>(
              valueListenable: g.repaint,
              builder: (context, _, __) => Positioned(left: 44, bottom: 66 + sin(g.t * 7) * 6, child: IgnorePointer(child: Icon(Icons.arrow_downward_rounded, size: 40, color: Colors.white, shadows: [Shadow(color: skin.ink, blurRadius: 0, offset: const Offset(0, 3))]))),
            ),
        ]);
      });
}

class _Finger extends StatelessWidget {
  const _Finger();
  @override
  Widget build(BuildContext context) => Icon(Icons.touch_app_rounded, size: 46, color: Colors.white, shadows: [Shadow(color: skin.ink, offset: const Offset(0, 3)), const Shadow(color: Color(0x66000000), blurRadius: 8)]);
}
