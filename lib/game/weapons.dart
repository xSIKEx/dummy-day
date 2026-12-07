import 'dart:math';
import 'dart:ui';
import 'package:forge2d/forge2d.dart' show Vector2;
import '../core/config.dart';
import 'entities.dart';
import 'game.dart';

/// Strategy pattern. The base class owns cooldown, magazine and reload once, so each weapon only says what it does.
abstract class AttackStrategy {
  final DummyGame g;
  final WeaponCfg cfg;
  double cd = 0, reloadT = 0;
  int ammo;
  AttackStrategy(this.g, this.cfg) : ammo = cfg.mag;

  bool fire(Offset p) {
    if (cd > 0 || reloadT > 0) return false;
    if (cfg.mag > 0 && ammo <= 0) { reload(); return false; }
    use(p);
    if (cfg.mag > 0) { ammo--; if (ammo <= 0) reload(); }
    cd = cfg.cd > 0 ? cfg.cd : cfg.rate > 0 ? 1 / cfg.rate : 0;
    return true;
  }
  void reload() {
    if (cfg.mag == 0 || reloadT > 0 || ammo == cfg.mag) return;
    reloadT = cfg.reload;
    g.sfx.play('reload_start', vol: 0.7);
  }
  void tick(double dt) {
    cd = max(0, cd - dt);
    if (reloadT > 0) {
      reloadT -= dt;
      if (reloadT <= 0) { reloadT = 0; ammo = cfg.mag; g.sfx.play('reload_end', vol: 0.7); }
    }
    update(dt);
  }
  void use(Offset p);
  void update(double dt) {}
  void release() {}
}

class GrabStrategy extends AttackStrategy {
  GrabStrategy(super.g, super.cfg);
  @override
  void use(Offset p) {
    g.dropGrab();
    final part = g.bodyAt(g.sceneryBodies, p) ?? g.nearestPart(p, 24) ?? g.nearestIn(g.sceneryBodies, p, 18);
    if (part == null) { g.burst(p.dx, p.dy, 3, const Color(0xFFCFD3DA), 50, 'dot'); return; }
    g.grabBody = part;
    g.grabLocal = part.localPoint(m2(p.dx, p.dy));
    if (g.grabbingDummy && g.cur is AliveS) g.go(g.sRagdoll);
    g.sfx.play('whoosh', vol: 0.5);
  }
  @override
  void release() => g.dropGrab();
}

class MeleeStrategy extends AttackStrategy {
  MeleeStrategy(super.g, super.cfg);
  @override
  void use(Offset p) {
    final pr = g.props.acquire();
    if (pr == null) { _hit(p); return; }
    final fromLeft = p.dx < vw / 2;
    pr..kind = cfg.icon ?? 'hand'..sx = fromLeft ? -40 : vw + 40..sy = p.dy - 70..tx = p.dx..ty = p.dy
      ..x = pr.sx..y = pr.sy..t = 0..dur = cfg.icon == 'bat' ? 0.18 : 0.14..hold = 0..landed = false
      ..rot = 0..spin = (fromLeft ? 1 : -1) * 26.0..dir = fromLeft ? 1 : -1..cb = () => _hit(p);
    g.sfx.play('whoosh', vol: 0.5);
  }
  void _hit(Offset p) {
    final part = g.nearestPart(p, cfg.radius);
    if (part == null) {
      final ob = g.nearestIn(g.sceneryBodies, p, cfg.radius);
      if (ob != null) {
        final op = px(ob);
        g.push(ob, normO(op.dx - p.dx, op.dy - p.dy - 10), cfg.force * 0.8);
        g.damageProp(ob, cfg.damage * 1.8);
        g.sfx.clunk(true);
        g.burst(p.dx, p.dy, 4, const Color(0xFFFFD27A), 100, 'spark');
        return;
      }
      g.burst(p.dx, p.dy, 3, const Color(0xFFCFD3DA), 60, 'dot');
      return;
    }
    final pp = px(part);
    final dir = normO(pp.dx - p.dx + (rnd() - 0.5) * 8, pp.dy - p.dy - 8);
    final f = cfg.force * (0.85 + rnd() * 0.3);
    g.push(part, dir, f);
    g.push(g.dummy.parts['torso']!, dir, f * 0.45);
    final amount = cfg.damage * (0.8 + rnd() * 0.4);
    g.dealDamage(Hit(amount, p.dx, p.dy, cfg.id, cfg.coinMult, amount > cfg.damage * 1.12));
  }
}

class GunStrategy extends AttackStrategy {
  late final GunModel m = gunModels[cfg.gun]!;
  double flash = 0, kick = 0, pump = 0, pumpWait = 0, pumpA = -1, phase = 0, spin = 0, spinSfx = 0;
  GunStrategy(super.g, super.cfg);

  /// The gun goes wherever you touch and points at what you touched (a body part or a prop),
  /// or at the nearest part of the dummy when you touch empty space. It keeps a little distance so it never sits on top of its target.
  Offset pos = const Offset(vw / 2 - 170, floorY - 120), target = const Offset(vw / 2, floorY - 120);
  Offset get anchor => pos;
  double get aimAngle => atan2(target.dy - pos.dy, target.dx - pos.dx);

  void _place(Offset p, {double ease = 1}) {
    // What did the finger land on? The closest body part or unbroken prop within reach wins.
    Offset? hit; var best = 70.0;
    for (final b in g.dummy.parts.values) {
      final q = px(b), d = (q - p).distance;
      if (d < best) { best = d; hit = q; }
    }
    for (final b in g.sceneryBodies) {
      final tag = b.userData;
      if (tag is PropTag && tag.broken) continue;
      final q = px(b), d = (q - p).distance;
      if (d < best) { best = d; hit = q; }
    }
    // Empty space: aim at the nearest body part.
    if (hit == null) {
      var near = double.infinity;
      for (final b in g.dummy.parts.values) {
        final q = px(b), d = (q - p).distance;
        if (d < near) { near = d; hit = q; }
      }
    }
    final t = hit ?? target;
    var want = p;
    final gap = m.len + 46, v = want - t;
    if (v.distance < gap) {
      // Back off along the line from the target to the finger (or up and to the left if the finger is dead centre).
      final dir = v.distance > 1 ? v / v.distance : const Offset(-0.94, -0.34);
      want = t + dir * gap;
    }
    want = Offset(want.dx.clamp(16.0, vw - 16), want.dy.clamp(g.viewTop + 24, floorY - 14));
    pos = Offset.lerp(pos, want, ease)!;
    target = Offset.lerp(target, t, ease)!;
  }

  @override
  bool fire(Offset p) => (cfg.spin > 0 && spin < 1) ? false : super.fire(p);

  @override
  void use(Offset p) {
    _place(p);
    final a = anchor, base = aimAngle, n = max(1, cfg.pellets);
    final mx = a.dx + cos(base) * m.len, my = a.dy + sin(base) * m.len;
    for (var i = 0; i < n; i++) {
      final b = g.bullets.acquire();
      if (b == null) break;
      final ang = base + (rnd() - 0.5) * cfg.spread, sp = cfg.speed * (n > 1 ? 0.9 + rnd() * 0.2 : 1);
      b..x = mx..y = my..vx = cos(ang) * sp..vy = sin(ang) * sp..cfg = cfg;
    }
    flash = 0.055; kick = 1;
    g.burst(mx, my, n > 1 ? 6 : 3, const Color(0xFFFFE3A0), 90, 'spark');
    g.burst(mx, my, 1, const Color(0xFFB9B2A6), 20, 'smoke', 10, n > 1 ? 7 : 4);
    if (cfg.gun == 'shotgun') pumpWait = 0.25; else if (m.shell > 0) _eject(a, base);
    g.sfx.play(m.snd, vol: cfg.gun == 'minigun' || cfg.gun == 'smg' ? 0.7 : 1);
    g.sfx.haptic(cfg.rate > 0 ? 0 : 30);
  }

  void _eject(Offset a, double ang) {
    final sh = g.particles.acquire();
    if (sh == null) return;
    sh..x = a.dx + cos(ang) * 10..y = a.dy + sin(ang) * 10 - 4..vx = -40 - rnd() * 60..vy = -120 - rnd() * 60
      ..life = 0.9..max = 0.9..s = m.shell == 2 ? 6 : 4..kind = 'shell'..rot = 0..vr = 14
      ..col = m.shell == 2 ? const Color(0xFFC0392B) : const Color(0xFFD9A441);
  }

  @override
  void update(double dt) {
    if (g.down) _place(g.aim, ease: min(1.0, dt * 18));
    flash -= dt;
    kick = max(0, kick - dt * 12);
    if (pumpWait > 0) {
      pumpWait -= dt;
      if (pumpWait <= 0) { pumpA = 0; g.sfx.play('pump', vol: 0.7); _eject(anchor, aimAngle); }
    }
    if (pumpA >= 0) {
      pumpA += dt;
      pump = sin(pi * min(1.0, pumpA / 0.25));
      if (pumpA >= 0.25) { pumpA = -1; pump = 0; }
    }
    if (cfg.spin > 0) {
      spin = g.down && reloadT <= 0 ? min(1.0, spin + dt / cfg.spin) : max(0.0, spin - dt / 1.2);
      phase += spin * dt * 40;
      spinSfx -= dt;
      if (spin > 0.05 && spinSfx <= 0) { spinSfx = 0.08; g.sfx.spin(spin); }
    }
  }
}

/// Thrown from the left on a ballistic arc that lands where you tapped; bounces until the fuse runs out.
class GrenadeStrategy extends AttackStrategy {
  GrenadeStrategy(super.g, super.cfg);
  @override
  void use(Offset p) {
    final b = g.grenades.acquire();
    if (b == null) return;
    const x0 = 40.0, y0 = floorY - 110, n = 45.0, grav = 0.278; // px/tick
    b.setActive(true);
    b.setTransform(m2(x0, y0), 0);
    b.linearVelocity = Vector2((p.dx - x0) / n * 3, (p.dy - y0 - 0.5 * grav * n * n) / n * 3);
    b.angularVelocity = 18;
    final tag = b.userData as GrenadeTag;
    tag..fuse = cfg.fuse..cfg = cfg;
    g.sfx.play('pin', vol: 0.6);
    g.sfx.play('whoosh', vol: 0.4);
  }
}

class BombStrategy extends AttackStrategy {
  BombStrategy(super.g, super.cfg);
  @override
  void use(Offset p) {
    final b = g.bombs.acquire();
    if (b == null) return;
    b..x = p.dx..y = min(p.dy, floorY - 12)..t = cfg.fuse..cfg = cfg;
    g.sfx.play('fuse', vol: 0.6);
  }
}

class DropStrategy extends AttackStrategy {
  DropStrategy(super.g, super.cfg);
  @override
  void use(Offset p) {
    final a = g.anvils.acquire();
    if (a == null) return;
    a.setActive(true);
    a.setTransform(m2(p.dx.clamp(40.0, vw - 40), -50), 0);
    a.linearVelocity = Vector2.zero();
    a.angularVelocity = 0;
    (a.userData as AnvilTag)..life = 4..lastHit = 0..cfg = cfg;
    g.sfx.play('whistle', vol: 0.6);
  }
}

class MissileStrategy extends AttackStrategy {
  MissileStrategy(super.g, super.cfg);
  @override
  void use(Offset p) {
    final m = g.missilesP.acquire();
    if (m == null) return;
    m..kind = 'missile'..cfg = cfg..x = 40..y = floorY - 90..tx = p.dx..ty = p.dy..sp = 120..life = 3..dead = false;
    m..ang = atan2(p.dy - m.y, p.dx - m.x)..vx = cos(m.ang) * m.sp..vy = sin(m.ang) * m.sp;
    g.sfx.play('launch', vol: 0.8);
    g.burst(m.x, m.y, 8, const Color(0xFFD8D8D8), 70, 'smoke', 0, 8);
  }
}

class NukeStrategy extends AttackStrategy {
  NukeStrategy(super.g, super.cfg);
  @override
  void use(Offset p) {
    if (g.nukes.live.isNotEmpty || g.missilesP.live.any((m) => m.kind == 'nuke')) return;
    final m = g.missilesP.acquire();
    if (m == null) return;
    final x = p.dx.clamp(60.0, vw - 60);
    m..kind = 'nuke'..cfg = cfg..x = x..y = -40..tx = x..ty = floorY..sp = 180..life = 5..dead = false..ang = pi / 2..vx = 0..vy = m.sp;
    g.sfx.play('whistle', vol: 0.8);
  }
}

typedef WeaponFactory = AttackStrategy Function(DummyGame g, WeaponCfg c);
/// Factory registry: a new weapon type is one line here plus a row in config.
final Map<String, WeaponFactory> weaponRegistry = {
  'melee': MeleeStrategy.new, 'gun': GunStrategy.new, 'taser': GunStrategy.new, 'bomb': BombStrategy.new, 'drop': DropStrategy.new,
  'missile': MissileStrategy.new, 'nuke': NukeStrategy.new, 'grab': GrabStrategy.new, 'grenade': GrenadeStrategy.new,
};
AttackStrategy createWeapon(DummyGame g, WeaponCfg c) => weaponRegistry[c.type]!(g, c);
