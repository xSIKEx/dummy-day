import 'dart:convert';
import 'dart:math';
import 'dart:ui';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:forge2d/forge2d.dart' hide Particle;
import '../core/config.dart';
import '../core/ads.dart';
import '../core/economy.dart';
import '../core/lines.dart';
import '../core/patterns.dart';
import '../core/repos.dart';
import 'entities.dart';
import 'sfx.dart';
import 'weapons.dart';

final _rng = Random();
double rnd() => _rng.nextDouble();
double wrapA(double a) => atan2(sin(a), cos(a));
/// Darken (a < 0) or lighten a colour.
Color shade2(Color c, double a) {
  final f = a < 0 ? 0.0 : 255.0, p = a.abs();
  int mix(double v) => (v * 255 + (f - v * 255) * p).round().clamp(0, 255);
  return Color.fromARGB(255, mix(c.r), mix(c.g), mix(c.b));
}
Offset normO(double x, double y) { final l = sqrt(x * x + y * y); return l == 0 ? const Offset(0, 1) : Offset(x / l, y / l); }
Vector2 m2(double x, double y) => Vector2(x / ppm, y / ppm);
Offset px(Body b) => Offset(b.position.x * ppm, b.position.y * ppm);

/// Dummy life cycle: Alive, Ragdolling, Stunned, Dead, Reviving.
abstract class DState {
  String get name;
  void enter(DummyGame g, [dynamic a]) {}
  void update(DummyGame g, double dt) {}
  void exit(DummyGame g) {}
}
class AliveS extends DState {
  @override String get name => 'alive';
  @override void enter(DummyGame g, [a]) => g.standX = g.dummyX;
}
class RagdollS extends DState {
  double t = 0;
  @override String get name => 'ragdolling';
  @override void enter(DummyGame g, [a]) => t = 0.9;
  @override void update(DummyGame g, double dt) {
    if (g.grabbingDummy) { t = 0.7; return; }
    t -= dt;
    if (t <= 0) g.go(g.sAlive);
  }
}
class StunS extends DState {
  double t = 0, tick = 0, dot = 0;
  WeaponCfg? cfg;
  Body? part;
  @override String get name => 'stunned';
  @override void enter(DummyGame g, [a]) { t = 2; tick = 0; dot = 0.25; cfg = a['cfg'] as WeaponCfg; part = a['part'] as Body; g.sfx.play('zap'); }
  @override void update(DummyGame g, double dt) {
    t -= dt; tick -= dt; dot -= dt;
    if (tick <= 0) {
      tick = 0.09;
      for (final b in g.dummy.list) g.push(b, Offset(rnd() - 0.5, rnd() - 0.7), 2.2);
      if (rnd() < 0.5) g.sfx.play('zap', vol: 0.6);
    }
    if (dot <= 0 && cfg != null) {
      dot = 0.25;
      final tp = px(g.dummy.parts['torso']!);
      g.dealDamage(Hit(2, tp.dx, tp.dy, cfg!.id, cfg!.coinMult, false));
    }
    if (identical(g.cur, this) && t <= 0) g.go(g.sAlive);
  }
  @override void exit(DummyGame g) => part = null;
}
class DeadS extends DState {
  double t = 0;
  @override String get name => 'dead';
  @override void enter(DummyGame g, [a]) {
    t = 1.7;
    final h = a as Hit?;
    g.bus.emit('ko', h ?? Hit(0, vw / 2, 200, '', 1, false));
  }
  @override void update(DummyGame g, double dt) { t -= dt; if (t <= 0) g.go(g.sRevive); }
}
class ReviveS extends DState {
  double t = 0;
  @override String get name => 'reviving';
  @override void enter(DummyGame g, [a]) {
    t = 1.0;
    g.spawnDummy(floorY - 190, vw / 2 + (rnd() - 0.5) * 100);
    g.dummy.blink = 1;
    g.marks.clear();
    g.sfx.play('revive');
    g.talk('revive');
  }
  @override void update(DummyGame g, double dt) { t -= dt; if (t <= 0) g.go(g.sAlive); }
}

class _CE { final Body a, b; final double rv; _CE(this.a, this.b, this.rv); }
class _Contacts extends ContactListener {
  final DummyGame g;
  _Contacts(this.g);
  @override
  void beginContact(Contact c) {
    final a = c.fixtureA.body, b = c.fixtureB.body;
    // relative speed in px per 60 Hz tick, the unit the damage thresholds were tuned in
    g._ce.add(_CE(a, b, (a.linearVelocity - b.linearVelocity).length * ppm / 60));
  }
}

const _bal = <(String, double, double)>[
  ('torso', 0.14, 0), ('head', 0.1, 0), ('thL', 0.3, 0.03), ('thR', 0.3, -0.03), ('shL', 0.3, 0), ('shR', 0.3, 0),
  ('uaL', 0.06, 0.15), ('uaR', 0.06, -0.15), ('faL', 0.05, 0.06), ('faR', 0.05, -0.06),
];

class DummyGame extends ChangeNotifier {
  final Store store;
  final AdFacade ads;
  final Sfx sfx;
  final Voice voice;
  late final WalletRepo wallet = WalletRepo(store);
  late final Inventory inv = Inventory(store);
  late final DailyRepo daily = DailyRepo(store);
  late final MissionBoard missions = MissionBoard(store, inv);
  final bus = EventBus();
  final repaint = ValueNotifier<int>(0);

  late final World world;
  final _ce = <_CE>[];
  late Dummy dummy;
  final sceneryBodies = <Body>[], sceneryStatics = <Body>[];
  final sceneryHangs = <(Offset, Body, Offset)>[];
  Body? _ground;

  final coins = Pool<CoinFx>(() => CoinFx(), 90);
  final bullets = Pool<Bullet>(() => Bullet(), 90);
  final bombs = Pool<Bomb>(() => Bomb(), 10);
  final missilesP = Pool<Missile>(() => Missile(), 4);
  final particles = Pool<Particle>(() => Particle(), 460);
  final popups = Pool<Popup>(() => Popup(), 30);
  final props = Pool<MeleeProp>(() => MeleeProp(), 8);
  final nukes = Pool<Nuke>(() => Nuke(), 2);
  late final Pool<Body> anvils, grenades;

  final sAlive = AliveS(), sRagdoll = RagdollS(), sStun = StunS(), sDead = DeadS(), sRevive = ReviveS();
  late DState cur;
  late AttackStrategy weapon;

  double t = 0, acc = 0, shake = 0, flash = 0, slowT = 0, hitStop = 0, lastStop = -1, lastClunk = -1, lastBounce = -1, lastImpact = 0;
  double comboT = 0, comboPulse = 0, walletPulse = 0, painT = 0, coinFrac = 0, lastTalk = -9, shown = 0;
  bool down = false, muted = false;
  int hits = 0, combo = 0;
  int boostUntil = 0;
  Offset aim = const Offset(vw / 2, 200);
  /// Game y at the top of the visible view. Below 0 when a tall screen shows extra room above the 640x400 stage.
  double viewTop = 0;
  /// Camera: how much of the stage's width is shown (less than vw zooms in on phones) and its left edge.
  double camW = vw, camX = 0;
  /// Visible stage height and the view's resting top (set by the screen). On a short, wide screen the view rests on
  /// the floor and rises to follow a dummy thrown high.
  double viewH = vh, baseTop = 0;
  /// Where flying coins land: the wallet icon in the HUD, in game coordinates. Set by the painter.
  Offset walletAt = const Offset(28, 22);
  String bubbleText = '';
  double bubbleLife = 0, bubbleMax = 1;
  /// When the dummy was last hurt, and whether it has already begged this life.
  double lastHitT = 0;
  bool saidLow = false;
  /// Rage: hits fill it; when full the player can unleash a barrage (double damage and coins for a few seconds).
  double rage = 0, rageT = 0, _rageNext = 0;
  int _rageShots = 0;
  static const rageSecs = 6.0;
  bool get rageReady => rage >= 1 && rageT <= 0;
  /// First-play coach: 0 hit the dummy, 1 smash something, 2 use a free rage, 3 personalise, 4 done.
  int tut = 4;
  int _tutHits = 0;
  static const tutDone = 4;
  /// Explosions queued by breaking barrels, a beat apart so chain reactions read as a ripple: (x, y, delay).
  final _blasts = <List<double>>[];
  int smashes = 0;
  /// Bruises and bandages that pile up until the next revive.
  final marks = <Mark>[];
  /// Ad offers: a locked weapon on trial, and a bonus on the last KO's coins.
  String? trialId;
  double trialT = 0, koOfferT = 0;
  int koOffer = 0;
  /// Per-character custom name and face photo (base64 JPEG), and the decoded face for the current dummy.
  Map<String, dynamic> custom = {};
  ui.Image? face;
  String _faceFor = '';
  String get dummyName => (custom[dummy.char.id]?['name'] as String?)?.trim().isNotEmpty == true ? custom[dummy.char.id]['name'] as String : dummy.char.name;
  String message = '';
  /// Seconds left to show [message] as a toast in the arena.
  double messageT = 0;
  // grab
  Body? grabBody;
  Vector2 grabLocal = Vector2.zero();
  double grabRel = -9;

  DummyGame({required this.store, required this.ads, required this.sfx, required this.voice}) {
    shown = wallet.bal.toDouble();
    boostUntil = (store.getJson('dd.boost') as num?)?.toInt() ?? 0;
    tut = (store.getJson('dd.tut') as num?)?.toInt() ?? 0;
    final cj = store.getJson('dd.custom');
    if (cj is Map) custom = Map<String, dynamic>.from(cj);
    world = World(Vector2(0, 50));
    world.setContactListener(_Contacts(this));
    _ground = world.createBody(BodyDef());
    for (final r in [
      [vw / 2, floorY + 40, vw / 2 + 150, 40.0], [-40.0, 150.0, 40.0, 450.0], [vw + 40, 150.0, 40.0, 450.0], [vw / 2, -260.0, vw / 2 + 150, 40.0],
    ]) {
      _ground!.createFixture(FixtureDef(PolygonShape()..setAsBox(r[2] / ppm, r[3] / ppm, m2(r[0], r[1]), 0), friction: 0.8));
    }
    anvils = Pool<Body>(_makeAnvil, 4);
    grenades = Pool<Body>(_makeGrenade, 3);
    for (final b in [...anvils.free, ...grenades.free]) b.setActive(false);
    _wire();
    setArena();
    dummy = Dummy();
    spawnDummy(floorY - 142);
    cur = sAlive;
    weapon = makeWeapon(inv.sw);
    _loadFace();
    Future.delayed(const Duration(milliseconds: 600), () => talk('revive'));
  }

  // ------------------------------------------------------------ physics bodies
  Body _body(Object tag, double cx, double cy, Shape shape, {double density = 1, double friction = 0.5, double rest = 0.15, bool group = false, double damp = 0.7}) {
    final b = world.createBody(BodyDef(type: BodyType.dynamic, position: m2(cx, cy), linearDamping: damp, angularDamping: damp, allowSleep: false, userData: tag));
    b.createFixture(FixtureDef(shape, density: density, friction: friction, restitution: rest, filter: group ? (Filter()..groupIndex = -1) : Filter()));
    return b;
  }
  PolygonShape _rect(double w, double h) => PolygonShape()..setAsBoxXY(w / 2 / ppm, h / 2 / ppm);

  Body _makeAnvil() => _body(AnvilTag(), 0, -100, PolygonShape()..set([m2(-32, -17), m2(32, -17), m2(20, 17), m2(-20, 17)]), density: 8, rest: 0.1, friction: 0.6);
  Body _makeGrenade() => _body(GrenadeTag(), 0, -100, CircleShape(radius: 6 / ppm), density: 1.6, rest: 0.45, damp: 0.3);

  void spawnDummy(double y0, [double? cx]) {
    dropGrab();
    if (_hasDummy) for (final b in dummy.list) world.destroyBody(b); // joints go with their bodies
    final x = cx ?? vw / 2;
    standX = x;
    Body part(String n, double dx, double dy, double w, double h, {bool circle = false}) =>
        // Shins get low friction so the feet can slide back under the body after a fall instead of staying splayed.
        _body(PartTag(n), x + dx, y0 + dy, circle ? CircleShape(radius: w / ppm) : _rect(w, h), density: 1, rest: 0.15, group: true, damp: 0.7, friction: n.startsWith('sh') ? 0.15 : 0.5);
    final P = <String, Body>{
      'head': part('head', 0, 0, 17, 17, circle: true), 'torso': part('torso', 0, 40, 34, 54),
      'uaL': part('uaL', -19, 35, 12, 34), 'uaR': part('uaR', 19, 35, 12, 34), 'faL': part('faL', -19, 64, 11, 32), 'faR': part('faR', 19, 64, 11, 32),
      'thL': part('thL', -9, 82, 15, 38), 'thR': part('thR', 9, 82, 15, 38), 'shL': part('shL', -9, 120, 13, 38), 'shR': part('shR', 9, 120, 13, 38),
    };
    void joint(String a, String b, double ax, double ay, double lim) {
      final A = P[a]!, B = P[b]!;
      final def = RevoluteJointDef()..initialize(A, B, A.worldPoint(m2(ax, ay)))..enableLimit = true..lowerAngle = -lim..upperAngle = lim;
      world.createJoint(RevoluteJoint(def));
    }
    joint('torso', 'head', 0, -25, 0.7);
    joint('torso', 'uaL', -17, -20, 2.9); joint('torso', 'uaR', 17, -20, 2.9);
    joint('uaL', 'faL', 0, 17, 2.4); joint('uaR', 'faR', 0, 17, 2.4);
    joint('torso', 'thL', -9, 25, 1.6); joint('torso', 'thR', 9, 25, 1.6);
    joint('thL', 'shL', 0, 19, 2.2); joint('thR', 'shR', 0, 19, 2.2);
    final ch = characterById(inv.sc);
    dummy
      ..parts = P
      ..list = P.values.toList()
      ..char = ch
      ..max = ch.hp
      ..hp = ch.hp.toDouble();
    _hasDummy = true;
    saidLow = false;
  }
  bool _hasDummy = false;
  /// Where the standing dummy holds its ground, in game px.
  double standX = vw / 2;
  double get dummyX { var m = 0.0, mx = 0.0; for (final b in dummy.list) { m += b.mass; mx += b.mass * b.position.x; } return m > 0 ? mx / m * ppm : vw / 2; }

  /// Rebuilds the arena's loose objects. Each is a physics body you can grab, throw, shoot or blow up.
  void setArena() {
    if (grabBody != null && grabBody!.userData is PropTag) dropGrab();
    for (final b in [...sceneryBodies, ...sceneryStatics]) world.destroyBody(b);
    sceneryBodies.clear(); sceneryStatics.clear(); sceneryHangs.clear(); _blasts.clear();
    final A = arenaScenery[inv.sa] ?? const ArenaScenery([]);
    for (final l in A.ledges) {
      final b = world.createBody(BodyDef(position: m2(l[0], l[1])));
      b.createFixture(FixtureDef(_rect(l[2], l[3]), friction: 0.8));
      sceneryStatics.add(b);
    }
    for (final it in A.items) {
      final T = sceneryTypes[it.kind]!, h = T.height;
      final isBag = it.kind == 'bag';
      final y = isBag ? 36 + h / 2 : it.y ?? floorY - h / 2 - it.stack * h;
      final shape = T.r > 0 ? CircleShape(radius: T.r / ppm) : _rect(T.w, T.h);
      final b = _body(PropTag(it.kind, T.heft, Offset(it.x, y), maxHp: T.hp, explosive: T.explosive), it.x, y, shape, density: T.density, friction: 0.6, rest: T.r > 0 ? 0.35 : 0.15, damp: 0.6);
      sceneryBodies.add(b);
      if (isBag) {
        final top = Offset(it.x, 36.0);
        world.createJoint(RevoluteJoint(RevoluteJointDef()..initialize(_ground!, b, m2(top.dx, top.dy))));
        sceneryHangs.add((Offset(it.x, 0), b, Offset(0, -h / 2)));
      }
    }
    bus.emit('arena');
    notifyListeners();
  }

  // ------------------------------------------------------------ helpers
  bool get grabbingDummy => grabBody != null && grabBody!.userData is PartTag;
  bool get boostOn => DateTime.now().millisecondsSinceEpoch < boostUntil;
  bool get isLive => cur is AliveS || cur is RagdollS || cur is StunS;
  void go(DState s, [dynamic a]) { cur.exit(this); cur = s; s.enter(this, a); }

  void push(Body b, Offset dir, double force) {
    b.linearVelocity = b.linearVelocity + Vector2(dir.dx, dir.dy) * (force * 3); // px/tick -> m/s
    b.angularVelocity = b.angularVelocity + (rnd() - 0.5) * 0.03 * force * 60;
  }
  Body? bodyAt(Iterable<Body> list, Offset p) {
    final v = m2(p.dx, p.dy);
    for (final b in list) for (final f in b.fixtures) if (f.testPoint(v)) return b;
    return null;
  }
  Body? nearestIn(Iterable<Body> list, Offset p, double r) {
    Body? best;
    var bd = 1e9;
    for (final b in list) { final d = (px(b) - p).distance; if (d < r + 18 && d < bd) { bd = d; best = b; } }
    return best;
  }
  Body? nearestPart(Offset p, double r) => nearestIn(dummy.list, p, r);

  void say(String s) { message = s; messageT = 3.5; notifyListeners(); }

  // ------------------------------------------------------------ grab
  void dropGrab() {
    if (grabBody != null) { grabBody = null; grabRel = t; }
  }
  void _grabStep() {
    final b = grabBody; if (b == null) return;
    final err = m2(aim.dx, aim.dy) - b.worldPoint(grabLocal);
    b.linearVelocity = b.linearVelocity + (err * 10 - b.linearVelocity) * 0.22;
    b.angularVelocity = b.angularVelocity * 0.92;
  }
  void _capSpeed() {
    for (final b in sceneryBodies) { final s = b.linearVelocity.length; if (s > 96) b.linearVelocity = b.linearVelocity * (96 / s); }
    if (!grabbingDummy && t - grabRel > 0.8) return;
    for (final b in dummy.list) { final s = b.linearVelocity.length; if (s > 90) b.linearVelocity = b.linearVelocity * (90 / s); }
  }

  // ------------------------------------------------------------ balance
  double _balanceStrength() {
    if (grabbingDummy) return 0.04;
    return cur is AliveS || cur is ReviveS ? 1 : cur is RagdollS ? 0.1 : cur is StunS ? 0.03 : 0;
  }
  void _balance() {
    final s = _balanceStrength();
    if (s == 0) return;
    final P = dummy.parts;
    if (cur is AliveS) P['torso']!.angularVelocity += 0.0012 * 60 * sin(t * 1.4);
    // Upright the torso the short way round, but straighten each limb relative to the torso (unwrapped), so a leg
    // that got wound up in a tumble unwinds the way its joints allow instead of pushing against a joint limit forever.
    final T = P['torso']!.angle, upright = wrapA(-T);
    for (final (k, g, tgt) in _bal) {
      final b = P[k]!, err = upright + tgt - (b.angle - T);
      b.angularVelocity = b.angularVelocity + s * (g * 60 * err - 0.45 * b.angularVelocity);
    }
    final grounded = max(P['shL']!.position.y, P['shR']!.position.y) * ppm + 19 >= floorY - 8;
    if (grounded) {
      // Held a touch above straight-leg height, so the legs hang straight instead of buckling into a crouch.
      final dy = ((floorY - 102) - P['torso']!.position.y * ppm).clamp(-15.0, 30.0);
      for (final b in [P['torso']!, P['head']!]) {
        final v = b.linearVelocity;
        // The spring alone is weaker than gravity, so the torso sagged and braced on splayed legs. Cancel gravity on the
        // upper body (scaled by balance strength) so the spring sets the height and the legs hang straight beneath it.
        b.linearVelocity = Vector2(v.x * (1 - 0.03 * s), v.y + s * (dy * 0.09 - v.y * 0.1 - world.gravity.y / 60));
      }
      // While standing, hold the spot it came to rest on: the solver otherwise walks it slowly into a wall.
      // Only the body's shared sideways velocity is steered, so sway and limb motion are untouched.
      if (cur is AliveS) {
        var m = 0.0, mv = 0.0, mx = 0.0;
        for (final b in dummy.list) { m += b.mass; mv += b.mass * b.linearVelocity.x; mx += b.mass * b.position.x; }
        if (m > 0) {
          final want = (standX / ppm - mx / m) * 1.5, dv = (want - mv / m) * 0.2 * s;
          for (final b in dummy.list) b.linearVelocity = Vector2(b.linearVelocity.x + dv, b.linearVelocity.y);
        }
      }
    }
  }

  // ------------------------------------------------------------ weapons
  AttackStrategy makeWeapon(String id) => createWeapon(this, weaponById(id).atLevel(inv.level(id)));
  void equipWeapon(String id) { weapon.release(); weapon = makeWeapon(id); }

  /// The weapon in hand: a trial weapon while one is running, otherwise the equipped one.
  String get heldId => trialId ?? inv.sw;

  // ------------------------------------------------------------ lasting damage
  void _addMark(Hit e) {
    if (!(e.big || rnd() < 0.3)) return;
    String? best; var bd = 1e9;
    for (final en in dummy.parts.entries) { final p = px(en.value), d = (p - Offset(e.x, e.y)).distanceSquared; if (d < bd) { bd = d; best = en.key; } }
    if (best == null || bd > 60 * 60) return;
    final b = dummy.parts[best]!, p = px(b), dx = e.x - p.dx, dy = e.y - p.dy, ca = cos(-b.angle), sa = sin(-b.angle);
    final lim = best == 'torso' ? 14.0 : best == 'head' ? 11.0 : 6.0;
    final lx = (dx * ca - dy * sa).clamp(-lim, lim), ly = (dx * sa + dy * ca).clamp(-lim * 1.6, lim * 1.6);
    final kind = e.big ? (rnd() < 0.5 ? 1 : 2) : 0;
    marks.add(Mark(best, lx.toDouble(), ly.toDouble(), (rnd() - 0.5) * 1.4, kind));
    if (marks.length > 16) marks.removeAt(0);
  }

  // ------------------------------------------------------------ first-play coach
  void tutNext() {
    if (tut >= tutDone) return;
    tut++;
    store.setJson('dd.tut', tut);
    if (tut == 2) {
      // A free, full rage so new players feel the best moment straight away.
      rage = 1;
      popup(vw / 2, viewTop + 120, 'RAGE READY!', 28, const Color(0xFFFF3D3D), 1.6);
      sfx.play('cash');
    }
    notifyListeners();
  }
  void tutSkip() { tut = tutDone; store.setJson('dd.tut', tut); notifyListeners(); }
  /// Where the coach points, in game coordinates: the dummy, then the best thing to smash.
  Offset? get tutTarget {
    if (tut == 0) return px(dummy.parts['torso']!);
    if (tut == 1) {
      Body? best; var bs = -1e9;
      final dx = dummyX;
      for (final b in sceneryBodies) {
        final tag = b.userData as PropTag;
        if (tag.broken || tag.maxHp <= 0) continue;
        final p = px(b), inView = p.dx > camX + 20 && p.dx < camX + camW - 20;
        // Prefer explosives (most fun), things already on screen, and things near the dummy.
        final score = (tag.explosive ? 400 : 0) + (inView ? 300 : 0) - (p.dx - dx).abs() - tag.hp * 2;
        if (score > bs) { bs = score; best = b; }
      }
      return best == null ? null : px(best);
    }
    return null;
  }
  String get tutTargetName {
    final p = tutTarget;
    if (p == null || tut != 1) return 'something';
    final b = sceneryBodies.where((b) => !(b.userData as PropTag).broken).fold<Body?>(null, (a, b) => a == null || (px(b) - p).distance < (px(a) - p).distance ? b : a);
    final k = (b?.userData as PropTag?)?.kind ?? 'crate';
    return const {'tnt': 'the TNT', 'barrel': 'the barrel', 'crate': 'a crate', 'monitor': 'the monitor', 'mug': 'the mug', 'printer': 'the printer'}[k] ?? 'the $k';
  }

  // ------------------------------------------------------------ breakable scenery
  /// Damage an object; at zero it shatters (and explosive ones blow up, which can set off others).
  void damageProp(Body b, double amount) {
    final tag = b.userData;
    if (tag is! PropTag || tag.broken || tag.maxHp <= 0 || amount <= 0) return;
    tag.hp -= amount;
    tag.wobble = 0.18;
    if (tag.hp <= 0) _breakProp(b, tag);
  }
  void _breakProp(Body b, PropTag tag) {
    final p = px(b), T = sceneryTypes[tag.kind]!, col = Color(sceneryColors[tag.kind] ?? 0xFFE8B985);
    if (grabBody == b) dropGrab();
    tag.broken = true;
    tag.respawnT = 8;
    b.setTransform(m2(-900, -900), 0);
    b.linearVelocity = Vector2.zero();
    b.angularVelocity = 0;
    b.setActive(false);
    // Debris: chunks in the object's colour, plus dust, flying out and tumbling down.
    final size = max(T.w, T.r * 2);
    for (var i = 0; i < 16; i++) {
      final q = particles.acquire();
      if (q == null) break;
      final a = rnd() * pi * 2, v = 80 + rnd() * 180;
      q..x = p.dx + (rnd() - 0.5) * size * 0.6..y = p.dy + (rnd() - 0.5) * size * 0.4..vx = cos(a) * v..vy = sin(a) * v - 140
        ..life = 0.9 + rnd() * 0.6..s = 4 + rnd() * size * 0.18..rot = rnd() * 6..vr = (rnd() - 0.5) * 18..kind = 'chunk'..col = i.isEven ? col : shade2(col, -0.2);
      q.max = q.life;
    }
    burst(p.dx, p.dy, 6, const Color(0xFFCFC8BC), 50, 'smoke', 20, 7);
    if (tag.kind == 'cooler') burst(p.dx, p.dy, 26, const Color(0xFF7CC4FF), 220, 'spark', 120, 4);
    if (tag.kind == 'monitor' || tag.kind == 'printer') burst(p.dx, p.dy, 14, const Color(0xFFFFE27A), 200, 'spark');
    if (tag.kind == 'plant') burst(p.dx, p.dy, 10, const Color(0xFF8A5A32), 120, 'dot', 60);
    smashes++;
    popup(p.dx, p.dy - 20, tag.explosive ? 'BOOM!' : 'SMASH!', tag.explosive ? 22 : 17, tag.explosive ? const Color(0xFFFF5A36) : const Color(0xFFFFD84A));
    earn(p.dx, p.dy, 6 + tag.maxHp * 0.35);
    _done(missions.bump((m) => m.type == 'objects', 1));
    if (tag.explosive) {
      _blasts.add([p.dx, min(p.dy, floorY - 6), 0.14]);
    } else {
      sfx.clunk(true);
      shake = min(14, shake + 4);
      sfx.haptic(25);
    }
    bus.emit('smash', tag.kind);
    if (tut == 1) tutNext();
    if (isLive && t - lastTalk > 2.5 && rnd() < 0.35) talk('prop');
  }
  void _sceneryStep(double dt) {
    for (var i = _blasts.length - 1; i >= 0; i--) {
      final bl = _blasts[i];
      bl[2] -= dt;
      if (bl[2] <= 0) { _blasts.removeAt(i); explode(blastCfg, bl[0], bl[1]); }
    }
    for (final b in sceneryBodies) {
      final tag = b.userData as PropTag;
      if (tag.wobble > 0) tag.wobble -= dt;
      if (!tag.broken) continue;
      tag.respawnT -= dt;
      if (tag.respawnT > 0) continue;
      // Pop back in at home.
      tag.broken = false;
      tag.hp = tag.maxHp;
      b.setActive(true);
      b.setTransform(m2(tag.home.dx, tag.home.dy), 0);
      b.linearVelocity = Vector2.zero();
      b.angularVelocity = 0;
      burst(tag.home.dx, tag.home.dy, 10, const Color(0xFFFFFFFF), 90, 'dot');
    }
  }

  // ------------------------------------------------------------ rage mode
  void unleashRage() {
    if (!rageReady || !isLive) return;
    rage = 0; rageT = rageSecs; _rageShots = 0; _rageNext = 0.25;
    slowT = 0.7; flash = 0.6; shake = 22;
    popup(vw / 2, viewTop + 120, 'RAGE MODE!', 34, const Color(0xFFFF3D3D), 1.8);
    popup(vw / 2, viewTop + 152, '2x damage  2x coins', 16, const Color(0xFFFFFFFF), 1.8);
    sfx.play('nuke'); sfx.haptic(150);
    if (t - lastTalk > 0.5) talk('boom');
    notifyListeners();
  }
  void _rageStep(double dt) {
    if (rageT <= 0) return;
    rageT -= dt;
    _rageNext -= dt;
    if (_rageNext <= 0 && _rageShots < 9) {
      // A barrage of blasts around the dummy.
      _rageShots++;
      _rageNext = 0.5;
      final tp = px(dummy.parts['torso']!), bomb = weaponById(_rageShots.isEven ? 'bomb' : 'cracker');
      explode(bomb, tp.dx + (rnd() - 0.5) * 70, min(floorY - 6, tp.dy + 10 + (rnd() - 0.5) * 50));
    }
    if (rageT <= 0) { rageT = 0; if (tut == 2) tutNext(); notifyListeners(); }
  }

  // ------------------------------------------------------------ custom dummy
  Future<void> _loadFace() async {
    final id = dummy.char.id, b64 = custom[id]?['photo'] as String?;
    _faceFor = id;
    if (b64 == null) { face = null; return; }
    try {
      final codec = await ui.instantiateImageCodec(base64Decode(b64), targetWidth: 128);
      final fr = await codec.getNextFrame();
      if (_faceFor == id) face = fr.image;
    } catch (_) { face = null; }
  }
  void setCustom(String charId, {String? name, String? photoB64, bool clearPhoto = false}) {
    final m = Map<String, dynamic>.from(custom[charId] as Map? ?? {});
    if (name != null) m['name'] = name.trim();
    if (photoB64 != null) m['photo'] = photoB64;
    if (clearPhoto) m.remove('photo');
    custom[charId] = m;
    store.setJson('dd.custom', custom);
    if (charId == dummy.char.id) _loadFace();
    notifyListeners();
  }

  // ------------------------------------------------------------ ad offers
  /// Watch an ad to use a locked weapon for 90 seconds.
  Future<void> tryWeapon(String id) async {
    final r = await ads.showRewarded();
    if (!r.rewarded) { say(r.why ?? 'No ad available right now.'); return; }
    trialId = id; trialT = 90;
    equipWeapon(id);
    final w = weaponById(id);
    say('${w.name} unlocked for 90 seconds. Go wild!');
    if (isLive && t - lastTalk > 0.5) talk('equip', weaponName: w.name);
    notifyListeners();
  }
  void _endTrial() {
    final w = weaponById(trialId!);
    trialId = null; trialT = 0;
    equipWeapon(inv.sw);
    say('Trial over. The ${w.name} is ${w.price} coins in the Shop.');
    notifyListeners();
  }
  Future<void> claimKoOffer() async {
    final amt = koOffer;
    if (amt <= 0) return;
    koOfferT = 0; koOffer = 0; notifyListeners();
    final r = await ads.showRewarded();
    if (r.rewarded) gain(amt, 'KO bonus: +$amt coins.'); else say(r.why ?? 'No ad available right now.');
  }

  // ------------------------------------------------------------ damage pipeline (observer)
  void dealDamage(Hit e) {
    if (!isLive) { bus.emit('glance', e); return; }
    if (rageT > 0) e = Hit(e.amount * 2, e.x, e.y, e.weapon, e.coinMult, e.big);
    dummy.hp = max(0, dummy.hp - e.amount);
    hits++;
    bus.emit('damage', e);
    if (dummy.hp <= 0) go(sDead, e); else if (e.big && cur is! StunS) go(sRagdoll);
  }

  void _wire() {
    bus.on('damage', (e) { e as Hit; combo = comboT > 0 ? combo + 1 : 1; comboT = Economy.comboWindow; comboPulse = 1; e.combo = combo; });
    bus.on('damage', (e) { e as Hit; earn(e.x, e.y, Economy.coinsForHit(e.amount, e.coinMult, dummy.char.coinMult, e.combo)); });
    bus.on('damage', (e) {
      e as Hit;
      final wc = weapons.where((w) => w.id == e.weapon).firstOrNull;
      final rapid = wc != null && (wc.rate >= 8 || wc.pellets > 0);
      if (!rapid || hits % 3 == 0) popup(e.x, e.y - 14, '-${max(1, e.amount.round())}', e.big ? 22 : 15, e.big ? const Color(0xFFFF5A36) : const Color(0xFFFFFFFF));
      burst(e.x, e.y, e.big ? 12 : 4, const Color(0xFFFFD27A), e.big ? 220 : 130, 'spark');
      if (e.big) burst(e.x, e.y, 4, const Color(0xFFB9B2A6), 40, 'smoke', 20, 6);
      shake = min(12, shake + (e.big ? 6 : rapid ? 0.6 : 2));
    });
    bus.on('damage', (e) {
      e as Hit;
      const hitSfx = {'slap': 'slap', 'pan': 'pan', 'bat': 'bat', 'anvil': 'anvil', 'taser': 'zap'};
      final wc = weapons.where((w) => w.id == e.weapon).firstOrNull;
      if (hitSfx.containsKey(e.weapon)) sfx.play(hitSfx[e.weapon]!, vol: 0.9, rate: (e.big ? 0.85 : 0.94) + rnd() * 0.14); // pitch jitter keeps repeats fresh
      else if (wc != null && wc.type == 'gun') sfx.play('bullethit', vol: 0.6, rate: 0.92 + rnd() * 0.16);
      else sfx.thud(e.big);
      sfx.haptic(e.big ? 30 : 8);
    });
    bus.on('damage', (e) {
      e as Hit;
      painT = e.big ? 0.6 : 0.3;
      if (e.big && t - lastStop > 0.18) { hitStop = e.weapon == 'nuke' ? 0.12 : 0.055; lastStop = t; }
      lastHitT = t;
      // Speak up: always when nearly beaten (once per life) or on a big combo, otherwise now and then, in context.
      final frac = dummy.max > 0 ? dummy.hp / dummy.max : 1.0;
      if (frac < 0.3 && dummy.hp > 0 && !saidLow && t - lastTalk > 1.0) { saidLow = true; talk('low'); }
      else if ((e.combo == 8 || e.combo == 20) && t - lastTalk > 1.0) talk('combo');
      else if (t - lastTalk > 2.2 && (e.weapon == 'nuke' || rnd() < (e.big ? 0.55 : 0.12))) {
        final wc = weapons.where((w) => w.id == e.weapon).firstOrNull;
        talk(lineKindForWeapon(e.weapon, wc?.type ?? ''));
      }
    });
    bus.on('damage', (e) {
      e as Hit;
      // Rage fills with damage dealt (about two lives' worth), plus a little for every hit so fast weapons count too.
      if (rageT <= 0 && rage < 1) {
        rage = min(1.0, rage + e.amount / (dummy.max * 1.8) + 0.006);
        if (rage >= 1) { popup(vw / 2, viewTop + 120, 'RAGE READY!', 28, const Color(0xFFFF3D3D), 1.6); sfx.play('cash'); sfx.haptic(80); notifyListeners(); }
      }
      _addMark(e);
      if (tut == 0 && ++_tutHits >= 4) tutNext();
    });
    bus.on('damage', (e) {
      e as Hit;
      _done(missions.bump((m) => m.type == 'hits' && m.weapon == e.weapon, 1));
      _done(missions.bump((m) => m.type == 'combo', e.combo, isMax: true));
      if (e.weapon == 'impact' && e.big) _done(missions.bump((m) => m.type == 'slam', 1));
      if (e.weapon == 'prop') _done(missions.bump((m) => m.type == 'objects', 1));
    });
    bus.on('ko', (e) {
      e as Hit;
      talk('ko');
      _done(missions.bump((m) => m.type == 'ko' && m.char == dummy.char.id && m.weapon == e.weapon, 1));
      final b = max(1, (Economy.koBonus(dummy.max, dummy.char.coinMult) * (boostOn ? Economy.boostMult : 1)).round());
      spawnCoins(e.x, e.y, b);
      coinShower(10, e.x, e.y);
      popup(e.x, e.y - 30, 'KO  +$b', 28, const Color(0xFFFF5A36));
      sfx.play('ko');
      // Offer a KO bonus (at least half an ad's worth, so it's worth watching) for a few seconds.
      koOffer = max(b * 2, Economy.adCoins ~/ 2); koOfferT = 7; notifyListeners();
    });
    bus.on('coins', (n) => _done(missions.bump((m) => m.type == 'coins', n as int)));
    bus.on('glance', (e) { e as Hit; burst(e.x, e.y, 3, const Color(0xFFFFD27A), 90, 'spark'); });
    bus.on('explosion', (e) {
      final x = e[0] as double, y = e[1] as double, r = e[2] as double, k = r / 100;
      burst(x, y, (8 + 6 * k).round(), const Color(0xFFFF9A3C), 60 + r, 'fire', 10, 10 + 5 * k);
      burst(x, y, (6 + 4 * k).round(), const Color(0xFF4A4A50), 40 + r * 0.4, 'smoke', 30, 9 + 4 * k);
      burst(x, y, 22, const Color(0xFFFFD27A), 120 + r * 1.6, 'spark');
      final p = particles.acquire();
      if (p != null) { p..x = x..y = y..vx = 0..vy = 0..life = 0.4..max = 0.4..s = r..col = const Color(0xFFFFD9A0)..kind = 'ring'; }
      shake = min(16, shake + r / 14);
      sfx.explosion(r / 175);
      sfx.haptic(60);
    });
    bus.on('nuke', (_) { flash = 1; slowT = 1.8; shake = 26; sfx.play('nuke'); sfx.haptic(200); });
  }

  void _done(Mission? m) {
    if (m == null) return;
    popup(vw / 2, 64, 'MISSION COMPLETE', 20, const Color(0xFFF2B134));
    say('Mission complete: ${m.text}. Claim it in Missions.');
  }

  /// Lines for a moment. Specific moments fall back to (and sometimes mix in) the character's general hit lines.
  List<String> _linesFor(CharacterCfg c, String kind) {
    final own = characterLines[c.id]?[kind] ?? const <String>[];
    final base = kind == 'ko' ? c.ko : kind == 'revive' ? c.revive : c.hit;
    if (own.isEmpty) return {...base, ...characterLines[c.id]?[kind == 'ko' || kind == 'revive' ? kind : 'hit'] ?? const <String>[]}.toList();
    const specific = {'low', 'combo', 'idle', 'equip', 'thrown', 'nuke', 'ko', 'revive'};
    return specific.contains(kind) || rnd() < 0.65 ? own : [...own, ...characterLines[c.id]?['hit'] ?? base];
  }
  /// Shuffle bags per character and moment, so lines don't repeat until the bag runs out.
  final _bags = <String, List<String>>{};

  void talk(String kind, {String weaponName = ''}) {
    final c = dummy.char, lines = _linesFor(c, kind);
    if (lines.isEmpty) return;
    final key = '${c.id}:$kind:${lines.length}', bag = _bags[key] ??= [];
    if (bag.isEmpty) { bag.addAll(List.of(lines)..shuffle(_rng)); if (bag.length > 1 && bag.last == bubbleText) bag.insert(0, bag.removeLast()); }
    final s = bag.removeLast().replaceAll('{w}', weaponName);
    bubbleText = s; bubbleLife = bubbleMax = 2.2 + s.length * 0.035; lastTalk = t;
    voice.say(s, c, muted);
  }

  // ------------------------------------------------------------ effects
  void burst(double x, double y, int n, Color col, double speed, String kind, [double up = 0, double size = 3]) {
    for (var i = 0; i < n; i++) {
      final p = particles.acquire();
      if (p == null) return;
      final a = rnd() * 6.283, s = speed * (0.35 + rnd() * 0.65);
      p..x = x..y = y..vx = cos(a) * s..vy = sin(a) * s - up..col = col..kind = kind
        ..life = (kind == 'smoke' ? 0.9 : 0.35) + rnd() * 0.45
        ..s = size * (0.7 + rnd() * 0.6)..rot = rnd() * 6..vr = (rnd() - 0.5) * 20;
      p.max = p.life;
    }
  }
  void popup(double x, double y, String text, double size, Color col, [double life = 0.8]) {
    final p = popups.acquire();
    if (p == null) return;
    p..x = x..y = y..vy = life > 1 ? -18 : -45..life = life..max = life..text = text..size = size..col = col;
  }
  void earn(double x, double y, double v) {
    coinFrac += v * (boostOn ? Economy.boostMult : 1);
    final n = coinFrac.floor();
    if (n > 0) { coinFrac -= n; spawnCoins(x, y, n); }
  }
  void spawnCoins(double x, double y, int total) {
    wallet.add(total);
    bus.emit('coins', total);
    final n = min(8, max(1, (total / 4).ceil()));
    var left = total;
    for (var i = 0; i < n; i++) {
      final v = i == n - 1 ? left : max(1, total ~/ n);
      left -= v;
      final c = coins.acquire();
      if (c == null) { shown = min(wallet.bal.toDouble(), shown + v); continue; }
      c..x = x..y = y..vx = (rnd() - 0.5) * 220..vy = -120 - rnd() * 160..t = 0..v = v..arrive = false;
    }
  }
  void coinShower(int k, [double? x, double? y]) {
    for (var i = 0; i < k; i++) {
      final c = coins.acquire();
      if (c == null) break;
      c..x = (x ?? vw / 2) + (rnd() - 0.5) * 80..y = y ?? 170..vx = (rnd() - 0.5) * 260..vy = -160 - rnd() * 160..t = -i * 0.05..v = 0..arrive = false;
    }
  }

  // ------------------------------------------------------------ explosions
  void explode(WeaponCfg cfg, double x, double y) {
    bus.emit('explosion', [x, y, cfg.radius]);
    var maxF = 0.0;
    var hx = x, hy = y;
    for (final b in dummy.list) {
      final p = px(b), dx = p.dx - x, dy = p.dy - y, d = sqrt(dx * dx + dy * dy);
      if (d >= cfg.radius) continue;
      final f = 1 - d / cfg.radius;
      push(b, normO(dx, dy - 22), cfg.force * f + 2);
      if (f > maxF) { maxF = f; hx = p.dx; hy = p.dy; }
    }
    for (final b in sceneryBodies) {
      final p = px(b), dx = p.dx - x, dy = p.dy - y, d = sqrt(dx * dx + dy * dy);
      if (d < cfg.radius) { push(b, normO(dx, dy - 22), cfg.force * (1 - d / cfg.radius) * 0.9 + 2); damageProp(b, cfg.damage * 2.5 * (1 - d / cfg.radius) + 4); }
    }
    if (maxF > 0.05) dealDamage(Hit(cfg.damage * maxF, hx, hy, cfg.id, cfg.coinMult, maxF > 0.25));
  }
  void nukeBlast(WeaponCfg cfg, double x) {
    bus.emit('nuke');
    final n = nukes.acquire();
    if (n != null) {
      n..x = x..t = 0;
      n.puffs = [
        for (var i = 0; i < 48; i++) PuffSpec(pi * (0.92 + rnd() * 1.16), 0.55 + rnd() * 0.45, 0.7 + rnd() * 0.7, false),
        for (var i = 0; i < 16; i++) PuffSpec(rnd() * pi, 0.35 + rnd() * 0.4, 0.6 + rnd() * 0.6, true),
      ];
      n.stem = [for (var i = 0; i < 26; i++) StemSpec(i / 25, (rnd() - 0.5) * 12, 0.7 + rnd() * 0.6)];
    }
    var hx = x, hy = floorY - 80.0;
    for (final b in dummy.list) {
      final p = px(b), dx = p.dx - x, dy = p.dy - floorY, d = sqrt(dx * dx + dy * dy);
      push(b, normO(dx == 0 ? 1 : dx, dy - 70), cfg.force * max(0.35, 1 - d / cfg.radius));
      if (b == dummy.parts['torso']) { hx = p.dx; hy = p.dy; }
    }
    for (final b in sceneryBodies) {
      final p = px(b), dx = p.dx - x, dy = p.dy - floorY, d = sqrt(dx * dx + dy * dy);
      push(b, normO(dx == 0 ? 1 : dx, dy - 70), cfg.force * max(0.35, 1 - d / cfg.radius) * 0.8);
      damageProp(b, 999);
    }
    dealDamage(Hit(cfg.damage, hx, hy, cfg.id, cfg.coinMult, true));
  }

  // ------------------------------------------------------------ contacts (processed after the step, never inside it)
  void _processContacts() {
    final list = List.of(_ce);
    _ce.clear();
    for (final c in list) _onContact(c.a, c.b, c.rv);
  }
  void _onContact(Body A, Body B, double rv) {
    final aD = A.userData is PartTag, bD = B.userData is PartTag;
    if (aD && bD) return;
    if (!aD && !bD) {
      if ((A.userData is PropTag || B.userData is PropTag) && rv > 6 && t - lastClunk > 0.08) { lastClunk = t; sfx.clunk(rv > 12); }
      // Objects crack when they slam into each other, the walls or the floor.
      if (rv > 7) {
        final heavy = A.userData is AnvilTag || B.userData is AnvilTag ? 3.0 : 1.0;
        damageProp(A, (rv - 6) * 2.4 * heavy);
        damageProp(B, (rv - 6) * 2.4 * heavy);
      }
      if ((A.userData is GrenadeTag || B.userData is GrenadeTag) && rv > 2 && t - lastBounce > 0.1) { lastBounce = t; sfx.play('bounce', vol: 0.5); }
      return;
    }
    final part = aD ? A : B, other = aD ? B : A, pp = px(part), tag = other.userData;
    if (tag is GrenadeTag) {
      if (rv > 2 && t - lastBounce > 0.1) { lastBounce = t; sfx.play('bounce', vol: 0.5); }
      // Thud off the body and drop at its feet. A full-speed rebound carried the grenade out of its own blast radius.
      other.linearVelocity = other.linearVelocity * 0.15;
    } else if (tag is PropTag) {
      if (rv > 5 && t - tag.lastHit > 0.25) {
        tag.lastHit = t;
        dealDamage(Hit(min(45, rv * 1.1 * tag.heft), pp.dx, pp.dy, 'prop', 1.2, rv > 9));
        damageProp(other, rv * 1.6);
      }
    } else if (tag is AnvilTag) {
      if (rv > 4 && t - tag.lastHit > 0.4 && tag.cfg != null) {
        tag.lastHit = t;
        dealDamage(Hit(tag.cfg!.damage * (rv / 9).clamp(0.4, 1.6), pp.dx, pp.dy, 'anvil', tag.cfg!.coinMult, true));
      }
    } else if (rv > 10 && t - lastImpact > 0.12) {
      lastImpact = t;
      dealDamage(Hit(min(30, rv * 0.7), pp.dx, pp.dy, 'impact', 0.5, rv > 17));
    }
  }

  // ------------------------------------------------------------ main loop
  void tick(double realDt) {
    final real = min(realDt, 0.05);
    if (hitStop > 0) { hitStop -= real; repaint.value++; return; }
    slowT = max(0, slowT - real);
    flash = max(0, flash - real * 1.1);
    final dt = real * (slowT > 0 ? 0.35 : 1);
    t += dt;
    acc += dt;
    var n = 0;
    while (acc >= 1 / 60 && n < 4) {
      _balance();
      _grabStep();
      world.stepDt(1 / 60);
      _capSpeed();
      _processContacts();
      acc -= 1 / 60;
      n++;
    }
    if (n == 4) acc = 0;
    _step(dt);
    // Vertical camera: rest at baseTop; when the head goes above the view, rise with it (up to the ceiling).
    if (viewH < vh) {
      final hy = px(dummy.parts['head']!).dy;
      final want = min(baseTop, hy - 70).clamp(-230.0, baseTop);
      viewTop += (want - viewTop) * min(1.0, real * (want < viewTop ? 5.0 : 2.5));
    } else {
      viewTop = baseTop;
    }
    // Camera eases toward the dummy, staying inside the stage.
    if (camW < vw) {
      final want = (dummyX - camW / 2).clamp(0.0, vw - camW);
      camX += (want - camX) * min(1.0, real * 3.0);
      camX = camX.clamp(0.0, vw - camW);
    } else {
      camX = 0;
    }
    repaint.value++;
  }

  void _step(double dt) {
    cur.update(this, dt);
    _rageStep(dt);
    _sceneryStep(dt);
    if (trialT > 0) { trialT -= dt; if (trialT <= 0 && trialId != null) _endTrial(); }
    if (koOfferT > 0) { koOfferT -= dt; if (koOfferT <= 0) { koOffer = 0; notifyListeners(); } }
    if (_faceFor != dummy.char.id) _loadFace();
    weapon.tick(dt);
    if (down && weapon.cfg.rate > 0) weapon.fire(aim);
    painT = max(0, painT - dt);
    dummy.blinking = max(0, dummy.blinking - dt);
    // Left alone for a while, the dummy gets chatty and goads you into playing.
    if (cur is AliveS && t - lastHitT > 9 && t - lastTalk > 11) talk('idle');
    if (cur is AliveS) { dummy.eyeT -= dt; if (dummy.eyeT <= 0) { dummy.blinking = 0.12; dummy.eyeT = 2 + rnd() * 3; } }
    if (comboT > 0) { comboT -= dt; if (comboT <= 0) combo = 0; }
    comboPulse = max(0, comboPulse - dt * 4);
    walletPulse = max(0, walletPulse - dt * 4);
    shake = max(0, shake - dt * 30);
    dummy.blink = max(0, dummy.blink - dt);
    if (bubbleLife > 0) bubbleLife -= dt;
    if (messageT > 0) messageT -= dt;
    _bullets(dt);
    _missiles(dt);
    for (final n in nukes.live) n.t += dt;
    nukes.sweep((n) => n.t > 8.3);
    for (final pr in props.live) {
      if (!pr.landed) {
        pr.t += dt;
        final f = min(1.0, pr.t / pr.dur), e = f * f;
        pr.x = pr.sx + (pr.tx - pr.sx) * e;
        pr.y = pr.sy + (pr.ty - pr.sy) * e;
        pr.rot = pr.spin * pr.t * pr.dir * 0.6 - 0.6 * pr.dir;
        if (f >= 1) { pr.landed = true; pr.hold = 0.16; pr.rot = pr.dir * 0.9; final cb = pr.cb; pr.cb = null; cb?.call(); }
      } else { pr.hold -= dt; }
    }
    props.sweep((p) => p.landed && p.hold <= 0);
    for (final b in bombs.live) {
      b.t -= dt;
      if (b.t <= 0 && b.cfg != null) { explode(b.cfg!, b.x, b.y); if (b.cfg!.id == 'cracker') sfx.play('cracker'); b.cfg = null; }
    }
    bombs.sweep((b) => b.cfg == null);
    for (final g in grenades.live) {
      final tag = g.userData as GrenadeTag;
      tag.fuse -= dt;
      if (tag.fuse <= 0 && tag.cfg != null) { final p = px(g); explode(tag.cfg!, p.dx, min(p.dy, floorY - 6)); tag.cfg = null; }
    }
    grenades.sweep((g) => (g.userData as GrenadeTag).cfg == null || g.position.y * ppm > vh + 200, (g) { (g.userData as GrenadeTag).cfg = null; _park(g); });
    _homeStrays();
    for (final a in anvils.live) (a.userData as AnvilTag).life -= dt;
    anvils.sweep((a) => (a.userData as AnvilTag).life <= 0 || a.position.y * ppm > vh + 200, _park);
    for (final p in particles.live) {
      p.life -= dt; p.rot += p.vr * dt;
      if (p.kind != 'ring') {
        p.x += p.vx * dt; p.y += p.vy * dt;
        p.vy += const {'dot': 520.0, 'spark': 420.0, 'shell': 700.0, 'smoke': -28.0, 'fire': -50.0, 'confetti': 240.0, 'chunk': 760.0}[p.kind]! * dt;
        if (p.kind == 'smoke' || p.kind == 'fire') { p.vx *= 1 - dt * 1.4; p.vy *= 1 - dt * 0.6; }
        if (p.kind == 'confetti') { p.vx *= 1 - dt * 1.8; p.vy = min(p.vy, 140); }
        if (p.kind == 'shell' && p.y > floorY - 2) { p.y = floorY - 2; p.vy *= -0.4; p.vx *= 0.6; }
        if (p.kind == 'chunk' && p.y > floorY - p.s / 3) { p.y = floorY - p.s / 3; p.vy *= -0.35; p.vx *= 0.55; p.vr *= 0.5; }
      }
    }
    particles.sweep((p) => p.life <= 0);
    for (final p in popups.live) { p.life -= dt; p.y += p.vy * dt; }
    popups.sweep((p) => p.life <= 0);
    _updateCoins(dt);
    if (shown > wallet.bal) shown = wallet.bal.toDouble();
  }

  void _park(Body b) { b.setActive(false); b.linearVelocity = Vector2.zero(); b.angularVelocity = 0; }

  void _homeStrays() {
    for (final b in sceneryBodies) {
      final p = px(b), tag = b.userData as PropTag;
      if (tag.broken) continue;
      if (p.dy > vh + 80 || p.dy < -320 || p.dx < -60 || p.dx > vw + 60) {
        b.setTransform(m2(tag.home.dx, tag.home.dy), 0);
        b.linearVelocity = Vector2.zero();
        b.angularVelocity = 0;
      }
    }
  }

  void _updateCoins(double dt) {
    for (final c in coins.live) {
      c.t += dt;
      if (c.t < 0.55) {
        c.vy += 900 * dt; c.x += c.vx * dt; c.y += c.vy * dt;
        if (c.y > floorY - 5) { c.y = floorY - 5; c.vy *= -0.45; c.vx *= 0.8; }
        c.x = c.x.clamp(8.0, vw - 8);
      } else {
        final k = min(1.0, dt * (6 + (c.t - 0.55) * 14));
        c.x += (walletAt.dx - c.x) * k; c.y += (walletAt.dy - c.y) * k;
        if ((Offset(c.x, c.y) - walletAt).distance < 12) c.arrive = true;
      }
    }
    coins.sweep((c) => c.arrive, (c) { c.arrive = false; shown = min(wallet.bal.toDouble(), shown + c.v); walletPulse = 1; sfx.coin(); });
  }

  void _bullets(double dt) {
    for (final b in bullets.live) {
      final cfg = b.cfg;
      if (cfg == null) continue;
      final n = max(1, (sqrt(b.vx * b.vx + b.vy * b.vy) * dt / 6).ceil());
      for (var s = 0; s < n && b.cfg != null; s++) {
        b.x += b.vx * dt / n; b.y += b.vy * dt / n;
        final hit = bodyAt(dummy.list, Offset(b.x, b.y));
        if (hit != null) {
          final d = normO(b.vx, b.vy);
          push(hit, d, cfg.force); push(dummy.parts['torso']!, d, cfg.force * 0.4);
          if (cfg.type == 'taser') {
            dealDamage(Hit(cfg.damage, b.x, b.y, cfg.id, cfg.coinMult, false));
            if (isLive) go(sStun, {'cfg': cfg, 'part': hit});
          } else {
            final head = hit == dummy.parts['head'];
            if (head) { popup(b.x, b.y - 26, 'HEADSHOT', 18, const Color(0xFFFFD84A)); sfx.play('headshot', vol: 0.6); }
            dealDamage(Hit(cfg.damage * (0.9 + rnd() * 0.2) * (head ? 2 : 1), b.x, b.y, cfg.id, cfg.coinMult, head || cfg.damage >= 40));
          }
          b.cfg = null;
        } else {
          final ob = bodyAt(sceneryBodies, Offset(b.x, b.y));
          if (ob != null) { push(ob, normO(b.vx, b.vy - 300), cfg.force * 1.3); damageProp(ob, cfg.damage * 1.4); burst(b.x, b.y, 4, const Color(0xFFFFD27A), 110, 'spark'); sfx.play('bullethit', vol: 0.6); b.cfg = null; }
          else if (b.y > floorY) { burst(b.x, floorY, 4, const Color(0xFFC9C2B4), 80, 'dot', 40); b.cfg = null; }
        }
      }
    }
    bullets.sweep((b) => b.cfg == null || b.x < -20 || b.x > vw + 20 || b.y < viewTop - 30 || b.y > vh + 20);
  }

  void _missiles(double dt) {
    for (final mi in missilesP.live) {
      if (mi.kind == 'missile') {
        final want = atan2(mi.ty - mi.y, mi.tx - mi.x), da = wrapA(want - mi.ang);
        mi.ang += da.clamp(-4 * dt, 4 * dt);
        mi.sp = min(760, mi.sp + 900 * dt);
        mi.vx = cos(mi.ang) * mi.sp; mi.vy = sin(mi.ang) * mi.sp;
      } else { mi.sp = min(900, mi.sp + 900 * dt); mi.vy = mi.sp; }
      final n = max(1, (mi.sp * dt / 6).ceil());
      for (var s = 0; s < n && !mi.dead; s++) {
        mi.x += mi.vx * dt / n; mi.y += mi.vy * dt / n;
        final p = Offset(mi.x, mi.y);
        final hitD = bodyAt(dummy.list, p) != null || bodyAt(sceneryBodies, p) != null;
        final hitG = mi.y >= (mi.kind == 'nuke' ? floorY - 6 : floorY - 4);
        final near = mi.kind == 'missile' && (Offset(mi.tx, mi.ty) - p).distance < 12;
        if (hitD || hitG || near) {
          mi.dead = true;
          if (mi.kind == 'nuke') nukeBlast(mi.cfg!, mi.x); else explode(mi.cfg!, mi.x, min(mi.y, floorY - 6));
        }
      }
      mi.life -= dt;
      if (!mi.dead && rnd() < 0.9) {
        final tx = mi.x - cos(mi.ang) * 18, ty = mi.y - sin(mi.ang) * 18;
        burst(tx, ty, 1, const Color(0xFFD6D6D6), 14, 'smoke', 0, mi.kind == 'nuke' ? 9 : 6);
        burst(tx, ty, 1, const Color(0xFFFFB15C), 30, 'fire', 0, 5);
      }
    }
    missilesP.sweep((m) => m.dead || m.life <= 0 || m.x < -60 || m.x > vw + 60);
  }

  // ------------------------------------------------------------ input
  void pointerDown(Offset p) {
    aim = p; down = true;
    weapon.fire(p);
  }
  void pointerMove(Offset p) => aim = p;
  void pointerUp() {
    down = false;
    // Let go of a dummy that's moving fast: it was thrown, so it gets a line.
    final b = grabBody;
    if (grabbingDummy && b != null && b.linearVelocity.length > 8 && t - lastTalk > 1.2 && rnd() < 0.75) talk('thrown');
    weapon.release();
  }

  // ------------------------------------------------------------ shop, rewards
  int get readyCount => missions.ready + (daily.ready ? 1 : 0);
  void _refresh() => notifyListeners();

  void gain(int n, String text) {
    wallet.add(n); shown = wallet.bal.toDouble(); walletPulse = 1;
    sfx.play('cash');
    coinShower(min(14, 4 + (log(n) / ln2).round()));
    say(text);
  }
  void equip(String kind, String id) {
    inv.select(kind, id);
    if (kind == 'w') {
      if (trialId != null) { trialId = null; trialT = 0; }
      equipWeapon(id);
      // The dummy notices what you just picked up.
      final w = weaponById(id);
      if (w.type != 'grab' && isLive && t - lastTalk > 1.0 && rnd() < 0.8) talk('equip', weaponName: w.name);
    }
    else if (kind == 'c') go(sRevive);
    else setArena();
    _refresh();
  }
  bool buy(String kind, String id) {
    final price = kind == 'w' ? weaponById(id).price : kind == 'c' ? characterById(id).price : arenaById(id).price;
    final name = kind == 'w' ? weaponById(id).name : kind == 'c' ? characterById(id).name : arenaById(id).name;
    if (!wallet.spend(price)) { say('Not enough coins yet.'); return false; }
    shown = wallet.bal.toDouble(); inv.add(kind, id); equip(kind, id); say('$name unlocked!');
    celebrate(name);
    return true;
  }
  /// Unlock party: a confetti shower across the top of the view and a big banner.
  void celebrate(String name) {
    const cols = [Color(0xFFFF7A6B), Color(0xFFFFC94D), Color(0xFF6BCB9B), Color(0xFF7CB7FF), Color(0xFFC69CFF)];
    for (var i = 0; i < 70; i++) {
      final p = particles.acquire();
      if (p == null) break;
      p..x = rnd() * vw..y = viewTop - 10 - rnd() * 60..vx = (rnd() - 0.5) * 160..vy = 40 + rnd() * 90
        ..life = 2.2 + rnd()..s = 5 + rnd() * 4..rot = rnd() * 6..vr = (rnd() - 0.5) * 14..kind = 'confetti'..col = cols[i % cols.length];
      p.max = p.life;
    }
    popup(vw / 2, viewTop + 110, 'UNLOCKED!', 30, const Color(0xFFFF7A6B), 2.2);
    popup(vw / 2, viewTop + 142, name, 20, const Color(0xFF2D2A32), 2.2);
    sfx.play('cash');
    sfx.haptic(60);
  }

  void upgrade(String id) {
    final w = weaponById(id), lv = inv.level(id);
    if (lv >= maxLevel) return;
    if (!wallet.spend(Economy.upgradeCost(w.price, lv))) { say('Not enough coins yet.'); return; }
    shown = wallet.bal.toDouble(); inv.setLevel(id, lv + 1);
    if (inv.sw == id) equipWeapon(id);
    say('${w.name} is now level ${lv + 1}.');
  }
  void claimMission(int id) { final r = missions.claim(id); if (r > 0) gain(r, '+$r coins from a mission.'); }
  Future<void> claimDaily(bool doubled) async {
    if (!daily.ready) return;
    final amt = Economy.dailyReward(daily.nextStreak, Economy.nextGoal(inv));
    if (doubled) {
      final r = await ads.showRewarded();
      if (!r.rewarded) { say(r.why ?? 'No ad available right now.'); return; }
    }
    if (!daily.ready) return;
    daily.claim();
    gain(amt * (doubled ? 2 : 1), 'Daily reward: +${amt * (doubled ? 2 : 1)} coins.');
  }
  Future<void> startBoost() async {
    final r = await ads.showRewarded();
    if (!r.rewarded) { say(r.why ?? 'No ad available right now.'); return; }
    boostUntil = DateTime.now().millisecondsSinceEpoch + Economy.boostSecs * 1000;
    store.setJson('dd.boost', boostUntil);
    say('2x coins for ${Economy.boostSecs ~/ 60} minutes.');
  }
  Future<void> watchAd() async {
    const amt = Economy.adCoins;
    final r = await ads.showRewarded();
    if (r.rewarded) gain(amt, '+$amt coins.'); else say(r.why ?? 'No ad available right now.');
  }
  void toggleVoice() { voice.on = !voice.on; store.setJson('dd.voice', voice.on); if (!voice.on) voice.stop(); say(voice.on ? 'Voice on.' : 'Voice off.'); }
  void toggleMute() { muted = !muted; sfx.muted = muted; say(muted ? 'Sound off.' : 'Sound on.'); }
}
