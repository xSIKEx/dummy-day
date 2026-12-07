import 'dart:ui';

/// Content as data. Adding a weapon, dummy or arena is a new row here plus art, no logic changes.
const double vw = 640, vh = 400, floorY = 340, ppm = 20; // game px, and pixels per physics metre
const int maxLevel = 5;

Color hex(String s) => Color(int.parse('FF${s.substring(1)}', radix: 16));

class WeaponCfg {
  final String id, name, tag, type;
  final String? icon, gun;
  final double damage, force, coinMult, radius, fuse, speed, spread, rate, cd, reload, spin;
  final int price, mag, pellets;
  const WeaponCfg(this.id, this.name, this.tag, this.type, this.price,
      {this.icon, this.gun, this.damage = 0, this.force = 0, this.coinMult = 1, this.radius = 0, this.fuse = 0,
      this.speed = 0, this.spread = 0, this.rate = 0, this.cd = 0, this.reload = 0, this.spin = 0, this.mag = 0, this.pellets = 0});

  /// +15% damage, +5% force, +10% coins, +5% fire rate per level.
  WeaponCfg atLevel(int lv) {
    final k = (lv - 1).toDouble();
    return WeaponCfg(id, name, tag, type, price,
        icon: icon, gun: gun, damage: damage * (1 + 0.15 * k), force: force * (1 + 0.05 * k),
        coinMult: (coinMult * (1 + 0.1 * k) * 100).round() / 100, radius: radius, fuse: fuse, speed: speed,
        spread: spread, rate: rate > 0 ? rate * (1 + 0.05 * k) : 0, cd: cd, reload: reload, spin: spin, mag: mag, pellets: pellets);
  }
}

const weapons = <WeaponCfg>[
  WeaponCfg('grab', 'Grab', 'drag and throw', 'grab', 0),
  WeaponCfg('slap', 'Slap', 'melee', 'melee', 0, icon: 'hand', damage: 6, force: 7, radius: 22, cd: 0.12),
  WeaponCfg('pan', 'Frying Pan', 'melee', 'melee', 150, icon: 'pan', damage: 14, force: 13, coinMult: 1.2, radius: 26, cd: 0.25),
  WeaponCfg('bat', 'Baseball Bat', 'melee, heavy swing', 'melee', 450, icon: 'bat', damage: 22, force: 20, coinMult: 1.3, radius: 30, cd: 0.4),
  WeaponCfg('popgun', 'Pistol', 'semi-auto handgun', 'gun', 800, gun: 'pistol', damage: 14, force: 6, coinMult: 1.3, speed: 1100, spread: 0.02, mag: 12, reload: 1.2, cd: 0.16),
  WeaponCfg('cracker', 'Firecracker', 'explosive', 'bomb', 1100, damage: 18, force: 14, coinMult: 1.5, radius: 95, fuse: 0.6, cd: 0.5),
  WeaponCfg('shotgun', 'Shotgun', 'pump-action, 7 pellets', 'gun', 1600, gun: 'shotgun', damage: 8, pellets: 7, force: 5, coinMult: 1.4, speed: 1000, spread: 0.2, mag: 6, reload: 2.2, cd: 0.75),
  WeaponCfg('bomb', 'Big Bomb', 'explosive', 'bomb', 2000, damage: 40, force: 26, coinMult: 2, radius: 175, fuse: 1.0, cd: 1.2),
  WeaponCfg('anvil', 'Anvil Drop', 'drop', 'drop', 2200, damage: 30, coinMult: 1.8, cd: 1.0),
  WeaponCfg('smg', 'SMG', 'full-auto, compact', 'gun', 2600, gun: 'smg', damage: 8, force: 3.5, coinMult: 1.3, speed: 1200, spread: 0.08, rate: 14, mag: 30, reload: 1.6),
  WeaponCfg('taser', 'Taser', 'stuns for 2 seconds', 'taser', 3000, gun: 'taser', damage: 12, force: 2, coinMult: 2, speed: 900, mag: 1, reload: 1.4),
  WeaponCfg('grenade', 'Hand Grenade', 'bounces, 2-second fuse', 'grenade', 3600, damage: 45, force: 24, coinMult: 1.8, radius: 150, fuse: 2.0, cd: 1.0),
  WeaponCfg('ak47', 'AK-47', 'full-auto rifle', 'gun', 4500, gun: 'ak', damage: 12, force: 4.5, coinMult: 1.4, speed: 1500, spread: 0.05, rate: 10, mag: 30, reload: 2.0),
  WeaponCfg('sniper', 'Sniper Rifle', 'bolt-action, aim for the head', 'gun', 7000, gun: 'sniper', damage: 90, force: 16, coinMult: 2.2, speed: 2600, mag: 5, reload: 2.5, cd: 1.3),
  WeaponCfg('missile', 'Missile', 'ordnance', 'missile', 9000, damage: 70, force: 32, coinMult: 2.4, radius: 210, cd: 2.0),
  WeaponCfg('minigun', 'Minigun', 'spins up, 25 rounds a second', 'gun', 15000, gun: 'minigun', damage: 9, force: 3, coinMult: 1.5, speed: 1500, spread: 0.07, rate: 25, mag: 150, reload: 4, spin: 0.6),
  WeaponCfg('nuke', 'Nuclear Bomb', 'strategic', 'nuke', 25000, damage: 220, force: 70, coinMult: 4, radius: 900, cd: 6),
];
WeaponCfg weaponById(String id) => weapons.firstWhere((w) => w.id == id, orElse: () => weapons[1]);

/// Gun model metadata: anchor (x from left, height above floor), muzzle length, sound, shell kind, kick.
class GunModel {
  final double ax, ay, len, kick;
  final String snd;
  final int shell;
  const GunModel(this.ax, this.ay, this.len, this.snd, this.shell, this.kick);
}
const gunModels = <String, GunModel>{
  'pistol': GunModel(34, 72, 46, 'pistol', 1, 4),
  'smg': GunModel(46, 74, 54, 'smg', 1, 3),
  'shotgun': GunModel(66, 78, 104, 'shotgun', 2, 8),
  'ak': GunModel(62, 78, 106, 'ak', 1, 4),
  'sniper': GunModel(70, 82, 128, 'sniper', 1, 9),
  'minigun': GunModel(40, 64, 94, 'minigun', 1, 2),
  'taser': GunModel(34, 72, 38, 'taser', 0, 2),
};

class Look {
  final Color skin, shirt, pants, hair;
  final Color? sleeve, skirt;
  final bool f;
  final String hairStyle, acc;
  const Look(this.skin, this.shirt, this.pants, this.hair, {this.sleeve, this.skirt, this.f = false, this.hairStyle = 'short', this.acc = 'none'});
}

class CharacterCfg {
  final String id, name;
  final int price, hp;
  final double coinMult;
  final Look look;
  final double pitch, rate;
  final List<String> hit, ko, revive;
  const CharacterCfg(this.id, this.name, this.price, this.hp, this.coinMult, this.look, this.pitch, this.rate, this.hit, this.ko, this.revive);
}

final characters = <CharacterCfg>[
  CharacterCfg('boss', 'The Boss', 0, 100, 1, Look(hex('#f1c27d'), hex('#e9ecf3'), hex('#2f3b52'), hex('#3a2a20'), sleeve: hex('#e9ecf3'), acc: 'tie'), 0.8, 0.95,
      ["Let's take this offline.", 'This is going in your appraisal.', 'Per my last email—', 'Who approved this?'], ["I'm... out of office..."], ['Quick sync? Five minutes.', 'Anyway, about that deadline.']),
  CharacterCfg('influencer', 'The Influencer', 300, 100, 1.2, Look(hex('#f1c9a5'), hex('#ff7eb6'), hex('#2b2230'), hex('#8a4b2a'), sleeve: hex('#ff7eb6'), skirt: hex('#ffd1e8'), f: true, hairStyle: 'long', acc: 'bow'), 1.45, 1.15,
      ["Not the ring light!", 'This is NOT content!', 'Ugh, my angles!', "I'm going live with this."], ['Like and... subscribe...'], ["Hey besties, I'm back!", 'Use code DUMMY for 10% off.']),
  CharacterCfg('gym', 'Gym Bro', 600, 140, 1.3, Look(hex('#d8a070'), hex('#e0245e'), hex('#2b2230'), hex('#e6c35c'), acc: 'headband'), 0.55, 1,
      ['Bro, not the face.', "That's my pump, bro.", 'Leg day hurt more.', 'Spot me, bro!'], ['Skipped... rest day...'], ['Protein shake time.', "Rest day's over, bro."]),
  CharacterCfg('overachiever', 'The Overachiever', 1200, 120, 1.5, Look(hex('#d8a070'), hex('#3b6ea5'), hex('#2b2230'), hex('#141414'), sleeve: hex('#3b6ea5'), skirt: hex('#2f3b52'), f: true, hairStyle: 'bun', acc: 'glasses'), 1.25, 1.2,
      ["I'm telling the teacher.", "This won't affect my GPA.", "I already did tomorrow's homework.", 'Excuse me, I have a 4.0.'], ['Extra credit... please...'], ['I made flashcards about this.', 'Round two. I prepared notes.']),
  CharacterCfg('group', 'Group Project Guy', 2000, 110, 1.6, Look(hex('#f1c27d'), hex('#5b8c5a'), hex('#4a4a58'), hex('#5a3b22'), sleeve: hex('#5b8c5a'), acc: 'glasses'), 1, 0.9,
      ['I was gonna do my part!', 'Can I just do the title slide?', 'My Wi-Fi was down, I swear.', "Didn't see the group chat."], ['Put my name on it anyway...'], ['What did I miss?', 'So what are we presenting?']),
  CharacterCfg('roommate', 'Loud Roommate', 3500, 150, 1.8, Look(hex('#e8b48a'), hex('#f2b134'), hex('#4a6b8a'), hex('#c0392b'), f: true, hairStyle: 'pony'), 1.2, 1.25,
      ["I'm on a call!", 'Who ate my leftovers?', 'Rent on Friday, promise.', 'Headphones are for quitters!'], ['Lights... out... finally...'], ['Party at ours tonight!', 'Turn it UP!']),
  CharacterCfg('neighbour', 'Annoying Neighbour', 6000, 180, 2, Look(hex('#e8b48a'), hex('#d89a3a'), hex('#5a6b7a'), hex('#7a7a7a'), sleeve: hex('#d89a3a'), acc: 'cap'), 0.75, 0.9,
      ["I'm calling the society!", "Is that your parking spot?", 'Keep it down over there!', "I've complained before!"], ['Lodging... a complaint...'], ['Your plants are on my side.', 'Ahem. About that noise.']),
  CharacterCfg('gymgirl', 'Gym Girl', 9000, 190, 2.2, Look(hex('#c98f63'), hex('#3bb273'), hex('#2b2230'), hex('#3a2a20'), f: true, hairStyle: 'pony', acc: 'headband'), 1.1, 1.05,
      ["You're interrupting my set.", 'I can lift you, you know.', "That's a form error.", 'Wrong muscle group!'], ['Need... a cheat day...'], ['Back for another rep.', "Warm-up's done."]),
  CharacterCfg('ex', 'The Ex (Her)', 14000, 200, 2.5, Look(hex('#c98f63'), hex('#7a4fa0'), hex('#1f1f2b'), hex('#141414'), sleeve: hex('#1f1f2b'), f: true, hairStyle: 'long', acc: 'shades'), 1.15, 1,
      ['Wow. Typical.', 'You still have my hoodie.', "I've moved on, by the way.", 'My friends warned me.'], ['Blocked. Reported.'], ['Can we talk?', 'Saw your story, by the way.']),
  CharacterCfg('exm', 'The Ex (Him)', 14000, 200, 2.5, Look(hex('#e0a979'), hex('#8c2f3c'), hex('#1f1f2b'), hex('#2a1d16'), sleeve: hex('#1f1f2b'), acc: 'shades'), 0.85, 0.95,
      ["I've changed, I swear.", 'You still have my charger.', 'Not cool. Totally not cool.', 'I was gonna text back.'], ['Muted... and archived...'], ['u up?', 'Hey stranger.']),
];
CharacterCfg characterById(String id) => characters.firstWhere((c) => c.id == id, orElse: () => characters[0]);

class ArenaCfg {
  final String id, name, desc;
  final int price;
  const ArenaCfg(this.id, this.name, this.price, this.desc);
}
const arenas = <ArenaCfg>[
  ArenaCfg('chamber', 'Test Chamber', 0, 'Crates, a barrel and a cone to throw'),
  ArenaCfg('office', 'The Office', 1000, 'Monitor, mug, printer and the water cooler'),
  ArenaCfg('gym', 'The Gym', 2500, 'Punching bag, dumbbells, kettlebell, medicine ball'),
  ArenaCfg('rooftop', 'Rooftop', 5000, 'Bricks, a paint bucket, a tyre and a plant'),
];
ArenaCfg arenaById(String id) => arenas.firstWhere((a) => a.id == id, orElse: () => arenas[0]);

/// Loose objects. `r` set means a circle. `heft` scales the damage a thrown object deals.
/// `hp` is how much punishment it takes before it shatters (0 = unbreakable); explosive ones blow up when they break.
class SceneryType {
  final double w, h, r, density, heft, hp;
  final bool explosive;
  const SceneryType({this.w = 0, this.h = 0, this.r = 0, required this.density, required this.heft, this.hp = 0, this.explosive = false});
  double get height => r > 0 ? r * 2 : h;
}
// Density is relative to the dummy's (1.0).
const sceneryTypes = <String, SceneryType>{
  'crate': SceneryType(w: 36, h: 36, density: 0.64, heft: 1.5, hp: 45),
  'barrel': SceneryType(w: 28, h: 40, density: 0.72, heft: 1.6, hp: 30, explosive: true),
  'tnt': SceneryType(w: 30, h: 24, density: 0.5, heft: 1.2, hp: 14, explosive: true),
  'cone': SceneryType(w: 22, h: 30, density: 0.32, heft: 0.7, hp: 30),
  'monitor': SceneryType(w: 50, h: 32, density: 0.48, heft: 1.2, hp: 22),
  'mug': SceneryType(w: 12, h: 14, density: 0.4, heft: 0.5, hp: 6),
  'printer': SceneryType(w: 44, h: 28, density: 0.72, heft: 1.5, hp: 45),
  'cooler': SceneryType(w: 32, h: 70, density: 0.48, heft: 1.6, hp: 35),
  'dumbbell': SceneryType(w: 36, h: 12, density: 1.6, heft: 1.8),
  'kettlebell': SceneryType(r: 11, density: 1.6, heft: 1.7),
  'medball': SceneryType(r: 14, density: 0.72, heft: 1.3, hp: 40),
  'bag': SceneryType(w: 40, h: 110, density: 0.48, heft: 1.4),
  'brick': SceneryType(w: 24, h: 12, density: 1.2, heft: 1.2, hp: 28),
  'bucket': SceneryType(w: 22, h: 24, density: 0.6, heft: 1, hp: 22),
  'tire': SceneryType(r: 17, density: 0.64, heft: 1.2),
  'plant': SceneryType(w: 22, h: 26, density: 0.64, heft: 1, hp: 16),
};
/// Main colour of each object, for its debris.
const sceneryColors = <String, int>{
  'crate': 0xFFE8B985, 'barrel': 0xFFFF8E7F, 'tnt': 0xFFE0453A, 'cone': 0xFFFFA463, 'monitor': 0xFFBFE3FF, 'mug': 0xFFFFFFFF,
  'printer': 0xFFEDEAF2, 'cooler': 0xFF9FD3FF, 'medball': 0xFFC98F63, 'brick': 0xFFEFA088, 'bucket': 0xFFF7F6FA, 'plant': 0xFF6BCB9B,
};
/// The blast an exploding barrel or TNT crate makes.
const blastCfg = WeaponCfg('blast', 'Blast', 'explosive', 'bomb', 0, damage: 32, force: 24, coinMult: 1.5, radius: 150);
/// [kind, x, stack level, optional centre y]
class SceneItem {
  final String kind;
  final double x;
  final int stack;
  final double? y;
  const SceneItem(this.kind, this.x, [this.stack = 0, this.y]);
}
class ArenaScenery {
  final List<List<double>> ledges; // x, y, w, h
  final List<SceneItem> items;
  const ArenaScenery(this.items, [this.ledges = const []]);
}
const arenaScenery = <String, ArenaScenery>{
  'chamber': ArenaScenery([SceneItem('crate', 70), SceneItem('crate', 70, 1), SceneItem('crate', 108), SceneItem('tnt', 108, 0, 291), SceneItem('barrel', 540), SceneItem('barrel', 580), SceneItem('cone', 490)]),
  'office': ArenaScenery([SceneItem('monitor', 70, 0, 266), SceneItem('mug', 140, 0, 275), SceneItem('printer', 470), SceneItem('tnt', 525), SceneItem('cooler', 580)], [[110, 286, 180, 8]]),
  'gym': ArenaScenery([SceneItem('bag', 80), SceneItem('dumbbell', 440), SceneItem('dumbbell', 470, 1), SceneItem('kettlebell', 180), SceneItem('medball', 540), SceneItem('tnt', 590), SceneItem('tnt', 590, 1)]),
  'rooftop': ArenaScenery([SceneItem('brick', 180), SceneItem('brick', 182, 1), SceneItem('brick', 470), SceneItem('bucket', 520), SceneItem('tire', 230), SceneItem('tnt', 420), SceneItem('plant', 600)]),
};
