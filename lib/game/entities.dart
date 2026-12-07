import 'dart:ui';
import 'package:forge2d/forge2d.dart' show Body;
import '../core/config.dart';

/// Tags stored in Body.userData so contact callbacks know what they hit.
class PartTag { final String name; PartTag(this.name); }
class PropTag {
  final String kind;
  final double heft;
  final Offset home;
  double lastHit = -9;
  /// Durability (0 max = unbreakable), a brief wobble after taking damage, and the countdown to respawn once broken.
  double hp, maxHp, wobble = 0, respawnT = 0;
  bool broken = false;
  final bool explosive;
  PropTag(this.kind, this.heft, this.home, {this.maxHp = 0, this.explosive = false}) : hp = maxHp;
}
class AnvilTag { WeaponCfg? cfg; double life = 0, lastHit = 0; }
class GrenadeTag { WeaponCfg? cfg; double fuse = 0; }

class Hit {
  final double amount, x, y, coinMult;
  final String weapon;
  final bool big;
  int combo = 0;
  Hit(this.amount, this.x, this.y, this.weapon, this.coinMult, this.big);
}

class Particle {
  double x = 0, y = 0, vx = 0, vy = 0, life = 0, max = 1, s = 3, rot = 0, vr = 0;
  Color col = const Color(0xFFFFFFFF);
  String kind = 'dot';
}
class CoinFx { double x = 0, y = 0, vx = 0, vy = 0, t = 0; int v = 1; bool arrive = false; }
class Bullet { double x = 0, y = 0, vx = 0, vy = 0; WeaponCfg? cfg; }
class Bomb { double x = 0, y = 0, t = 0; WeaponCfg? cfg; }
class Missile {
  double x = 0, y = 0, vx = 0, vy = 0, sp = 0, ang = 0, tx = 0, ty = 0, life = 0;
  String kind = 'missile';
  WeaponCfg? cfg;
  bool dead = false;
}
class Popup { double x = 0, y = 0, vy = 0, life = 0, max = 1, size = 14; String text = ''; Color col = const Color(0xFFFFFFFF); }
class MeleeProp {
  String kind = 'hand';
  double x = 0, y = 0, sx = 0, sy = 0, tx = 0, ty = 0, t = 0, dur = 0.14, hold = 0, rot = 0, spin = 0, dir = 1;
  bool landed = false;
  VoidCallback? cb;
}
class PuffSpec { final double a, k, s; final bool under; PuffSpec(this.a, this.k, this.s, this.under); }
class StemSpec { final double y, dx, s; StemSpec(this.y, this.dx, this.s); }
class Nuke { double x = 0, t = 0; List<PuffSpec> puffs = []; List<StemSpec> stem = []; }

/// A lasting mark on a body part (bruise, bandage, plaster), in the part's own coordinates. Cleared on revive.
class Mark {
  final String part;
  final double x, y, rot;
  final int kind; // 0 bruise, 1 bandage, 2 plaster
  const Mark(this.part, this.x, this.y, this.rot, this.kind);
}

class Dummy {
  late Map<String, Body> parts;
  late List<Body> list;
  double hp = 100;
  int max = 100;
  CharacterCfg char = characters[0];
  double blink = 0, eyeT = 2, blinking = 0;
}
