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

  /// Most extra height a tall screen may show above the stage, in stage units.
  static const double _maxExtra = 220;

  /// The arena fills the whole screen. The full stage width is always shown; a short, wide screen crops the
  /// stage vertically and the camera rises to follow a dummy thrown high, a tall one shows extra room above.
  Widget _arena(double w, double h) {
    final k0 = w / vw, visH = h / k0;
    g.camW = vw;
    g.viewH = min(visH, vh + _maxExtra);
    g.baseTop = vh - g.viewH;
    // A very tall box (unusual in landscape) gets side bars rather than a stretched view.
    final aw = visH > vh + _maxExtra ? h * vw / (vh + _maxExtra) : w, k = aw / vw;
    Offset toGame(Offset p) => Offset(p.dx / k + g.camX, p.dy / k + g.viewTop);
    return Center(
      child: SizedBox(
        width: aw,
        height: h,
        child: Stack(children: [
          Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) => g.pointerDown(toGame(e.localPosition)),
            onPointerMove: (e) => g.pointerMove(toGame(e.localPosition)),
            onPointerUp: (_) => g.pointerUp(),
            onPointerCancel: (_) => g.pointerUp(),
            child: CustomPaint(painter: _painter, size: Size(aw, h)),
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
          return Press(
            onTap: () => showShop(context, g, kind),
            deco: cardDeco(color: ready ? skin.accent : skin.card, radius: 16),
            padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
            child: SizedBox(
              width: 250,
              child: Row(children: [
                SizedBox(width: 30, height: 26, child: CustomPaint(painter: icon)),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Row(children: [
                      Expanded(child: Text(ready ? '$verb $name!' : 'Next: $name', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: ready ? skin.onAccent : skin.ink, fontWeight: FontWeight.w900, fontSize: 12.5))),
                      Text(ready ? 'TAP' : '$price', style: TextStyle(color: ready ? skin.onAccent : skin.muted, fontWeight: FontWeight.w900, fontSize: 11.5)),
                    ]),
                    if (!ready) ...[
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(end: p), duration: const Duration(milliseconds: 400), curve: Curves.easeOut,
                          builder: (_, v, __) => LinearProgressIndicator(value: v, minHeight: 6, backgroundColor: skin.dark ? const Color(0xFF0F1118) : const Color(0x1F000000), color: skin.coin),
                        ),
                      ),
                    ],
                  ]),
                ),
              ]),
            ),
          );
        },
      );

  void _settings() => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        constraints: const BoxConstraints(maxWidth: 640),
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
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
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

  /// Bottom-right: missions, the coin ad and the shop.
  Widget _bar() => ListenableBuilder(
        listenable: g,
        builder: (context, _) => Row(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(width: 56, child: IconPill(Icons.emoji_events_rounded, badge: g.readyCount, onTap: () => showRewards(context, g))),
          const SizedBox(width: 10),
          IconPill(Icons.play_circle_fill_rounded, label: _adSub(), color: skin.coin, fg: skin.onCoin, onTap: g.ads.ok ? g.watchAd : null),
          const SizedBox(width: 10),
          IconPill(Icons.storefront_rounded, label: 'Shop', color: skin.accent, fg: skin.onAccent, onTap: () => showShop(context, g)),
        ]),
      );

  /// Bottom-left: the weapon in hand. Tap to pick another in the Shop.
  Widget _weaponChip() => ListenableBuilder(
        listenable: g,
        builder: (context, _) {
          final w = weaponById(g.heldId), lv = g.inv.level(w.id);
          return Press(
            onTap: () => showShop(context, g, 'w'),
            deco: cardDeco(radius: 18),
            padding: const EdgeInsets.fromLTRB(8, 6, 14, 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(width: 64, height: 38, child: CustomPaint(painter: WeaponIcon(w))),
              const SizedBox(width: 8),
              Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(w.name, style: TextStyle(color: skin.ink, fontWeight: FontWeight.w900, fontSize: 14)),
                if (g.trialId != null)
                  Text('TRIAL ${g.trialT.ceil()}s', style: TextStyle(color: skin.accent, fontWeight: FontWeight.w900, fontSize: 11))
                else
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    if (w.type != 'grab')
                      for (var i = 1; i <= maxLevel; i++)
                        Container(width: 6, height: 6, margin: const EdgeInsets.only(right: 3), decoration: BoxDecoration(shape: BoxShape.circle, color: i <= lv ? skin.coin : skin.line.withValues(alpha: 0.35))),
                    const SizedBox(width: 4),
                    Text('change', style: TextStyle(color: skin.muted, fontWeight: FontWeight.w800, fontSize: 11)),
                  ]),
              ]),
            ]),
          );
        },
      );

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Skin>(
        valueListenable: skinNotifier,
        builder: (context, _, __) {
          // Full-bleed arena; the HUD keeps clear of notches and rounded corners.
          _painter.safe = MediaQuery.paddingOf(context);
          return Scaffold(
            backgroundColor: Colors.black,
            body: LayoutBuilder(builder: (context, box) => Stack(children: [
              Positioned.fill(child: _arena(box.maxWidth, box.maxHeight)),
              Positioned.fill(
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Stack(children: [
                      Positioned(
                        top: 0, right: 0,
                        child: Row(children: [
                          _roundBtn(Icons.face_retouching_natural_rounded, () => showPersonalise(context, g, g.dummy.char.id)),
                          const SizedBox(width: 8),
                          _roundBtn(Icons.tune_rounded, _settings),
                        ]),
                      ),
                      Positioned(left: 0, bottom: 0, child: _weaponChip()),
                      Positioned(left: 0, right: 0, bottom: 0, child: Center(child: _goal())),
                      Positioned(right: 0, bottom: 0, child: _bar()),
                    ]),
                  ),
                ),
              ),
            ])),
          );
        },
      );

  Widget _roundBtn(IconData icon, VoidCallback onTap) => SizedBox(width: 48, child: IconPill(icon, onTap: onTap));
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
            Positioned(left: 10 + MediaQuery.paddingOf(context).left, bottom: 78, child: _Pulse(child: _chip('RAGE!', Icons.local_fire_department_rounded, const Color(0xFFFF2D2D), Colors.white, g.unleashRage, big: true))),
          if (g.koOffer > 0 && g.koOfferT > 0)
            Positioned(left: 0, right: 0, bottom: 78, child: Center(child: _chip('KO bonus +${g.koOffer}', Icons.play_circle_fill_rounded, skin.coin, skin.onCoin, g.ads.ok ? g.claimKoOffer : null))),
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
            left: 0, right: 0, top: 70,
            child: Center(child: Container(
              constraints: const BoxConstraints(maxWidth: 440),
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
            )),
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
              builder: (context, _, __) => Positioned(left: 50 + MediaQuery.paddingOf(context).left, bottom: 136 + sin(g.t * 7) * 6, child: IgnorePointer(child: Icon(Icons.arrow_downward_rounded, size: 40, color: Colors.white, shadows: [Shadow(color: skin.ink, blurRadius: 0, offset: const Offset(0, 3))]))),
            ),
        ]);
      });
}

class _Finger extends StatelessWidget {
  const _Finger();
  @override
  Widget build(BuildContext context) => Icon(Icons.touch_app_rounded, size: 46, color: Colors.white, shadows: [Shadow(color: skin.ink, offset: const Offset(0, 3)), const Shadow(color: Color(0x66000000), blurRadius: 8)]);
}
