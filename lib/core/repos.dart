import 'dart:convert';
import 'dart:math';
import 'package:shared_preferences/shared_preferences.dart';
import 'config.dart';
import 'economy.dart';

final _rng = Random();
T pick<T>(List<T> a) => a[_rng.nextInt(a.length)];

/// One storage adapter. Everything above it works offline.
class Store {
  final SharedPreferences p;
  Store(this.p);
  Object? getJson(String k) {
    try {
      final s = p.getString(k);
      return s == null ? null : jsonDecode(s);
    } catch (_) {
      return null;
    }
  }
  void setJson(String k, Object v) => p.setString(k, jsonEncode(v));
}

class WalletRepo {
  final Store s;
  int bal;
  WalletRepo(this.s) : bal = (s.getJson('dd.wallet') as num?)?.toInt() ?? 0;
  void add(int n) { bal += n; s.setJson('dd.wallet', bal); }
  bool spend(int n) {
    if (bal < n) return false;
    bal -= n;
    s.setJson('dd.wallet', bal);
    return true;
  }
}

class Inventory {
  final Store s;
  late Map<String, List<String>> owned;
  late Map<String, int> lv;
  late String sw, sc, sa;
  Inventory(this.s) {
    final d = s.getJson('dd.inv');
    List<String> list(String k, List<String> def) => d is Map && d[k] is List ? List<String>.from(d[k] as List) : def;
    owned = {'w': list('w', ['slap', 'grab']), 'c': list('c', ['boss']), 'a': list('a', ['chamber'])};
    for (final id in ['slap', 'grab']) if (!owned['w']!.contains(id)) owned['w']!.add(id);
    if (!owned['c']!.contains('boss')) owned['c']!.add('boss');
    if (!owned['a']!.contains('chamber')) owned['a']!.add('chamber');
    lv = d is Map && d['lv'] is Map ? (d['lv'] as Map).map((k, v) => MapEntry('$k', (v as num).toInt())) : {};
    // Every session starts with bare hands (Grab); equip something else from the shop.
    sw = 'grab';
    sc = d is Map && d['sc'] is String ? d['sc'] as String : 'boss';
    sa = d is Map && d['sa'] is String ? d['sa'] as String : 'chamber';
    if (!weapons.any((w) => w.id == sw)) sw = 'grab';
    if (!characters.any((c) => c.id == sc)) sc = 'boss';
    if (!arenas.any((a) => a.id == sa)) sa = 'chamber';
  }
  bool has(String kind, String id) => owned[kind]!.contains(id);
  void add(String kind, String id) { if (!has(kind, id)) { owned[kind]!.add(id); save(); } }
  void select(String kind, String id) { if (kind == 'w') sw = id; else if (kind == 'c') sc = id; else sa = id; save(); }
  String selected(String kind) => kind == 'w' ? sw : kind == 'c' ? sc : sa;
  int level(String id) => (lv[id] ?? 1).clamp(1, maxLevel);
  void setLevel(String id, int n) { lv[id] = n; save(); }
  void save() => s.setJson('dd.inv', {'w': owned['w'], 'c': owned['c'], 'a': owned['a'], 'lv': lv, 'sw': sw, 'sc': sc, 'sa': sa});
}

String dayKey([int off = 0]) {
  final d = DateTime.now().add(Duration(days: off));
  return '${d.year}-${d.month}-${d.day}';
}

class DailyRepo {
  final Store s;
  String last = '';
  int streak = 0;
  DailyRepo(this.s) {
    final d = s.getJson('dd.daily');
    if (d is Map && d['last'] is String) { last = d['last'] as String; streak = (d['streak'] as num?)?.toInt() ?? 0; }
  }
  bool get ready => last != dayKey();
  int get nextStreak => last == dayKey(-1) ? min(7, streak + 1) : 1;
  void claim() { streak = nextStreak; last = dayKey(); s.setJson('dd.daily', {'last': last, 'streak': streak}); }
}

class Mission {
  int id;
  final String type, text;
  final String? char, weapon;
  final int goal, reward;
  int progress;
  Mission(this.id, this.type, this.text, this.goal, this.reward, {this.char, this.weapon, this.progress = 0});
  bool get done => progress >= goal;
  Map<String, Object?> toJson() => {'id': id, 'type': type, 'text': text, 'goal': goal, 'reward': reward, 'char': char, 'weapon': weapon, 'progress': progress};
  static Mission? fromJson(Object? j) {
    if (j is! Map || j['type'] is! String || j['text'] is! String || j['goal'] is! num) return null;
    return Mission((j['id'] as num?)?.toInt() ?? 0, j['type'] as String, j['text'] as String, (j['goal'] as num).toInt(), (j['reward'] as num?)?.toInt() ?? 40,
        char: j['char'] as String?, weapon: j['weapon'] as String?, progress: (j['progress'] as num?)?.toInt() ?? 0);
  }
}

/// One factory per mission type, built only from things the player owns.
class MissionBoard {
  final Store s;
  final Inventory inv;
  final List<Mission> list = [];
  int seq = 0;
  MissionBoard(this.s, this.inv) {
    final d = s.getJson('dd.missions');
    if (d is List) for (final j in d) { final m = Mission.fromJson(j); if (m != null && _gens.containsKey(m.type)) list.add(m); }
    seq = list.fold(0, (a, m) => max(a, m.id));
    _fill();
  }
  List<WeaponCfg> _fight() => inv.owned['w']!.where((id) => id != 'grab').map(weaponById).toList();
  late final Map<String, Mission Function()> _gens = {
    'ko': () {
      final c = characterById(pick(inv.owned['c']!)), w = pick(_fight()), n = pick([2, 3, 4]);
      return Mission(0, 'ko', 'KO ${c.name} $n times with the ${w.name}', n, Economy.missionReward(Economy.nextGoal(inv), 0.05 * n), char: c.id, weapon: w.id);
    },
    'combo': () { final n = pick([6, 10, 15]); return Mission(0, 'combo', 'Reach a x$n combo', n, Economy.missionReward(Economy.nextGoal(inv), n * 0.01)); },
    'hits': () {
      final w = pick(_fight()), n = pick([30, 60, 100]);
      return Mission(0, 'hits', 'Land $n hits with the ${w.name}', n, Economy.missionReward(Economy.nextGoal(inv), n * 0.0015), weapon: w.id);
    },
    'slam': () { final n = pick([3, 5, 8]); return Mission(0, 'slam', 'Slam the dummy into a wall or the floor $n times', n, Economy.missionReward(Economy.nextGoal(inv), n * 0.02)); },
    'objects': () { final n = pick([5, 10, 15]); return Mission(0, 'objects', 'Hit the dummy with thrown objects $n times', n, Economy.missionReward(Economy.nextGoal(inv), n * 0.01)); },
    'coins': () {
      final n = max(200, ((Economy.nextGoal(inv) * pick([0.3, 0.5, 0.8])) / 50).round() * 50);
      return Mission(0, 'coins', 'Earn $n coins', n, max(40, ((n * 0.15) / 5).round() * 5));
    },
  };
  Mission _gen() {
    final used = list.map((m) => m.type).toList(), free = _gens.keys.where((t) => !used.contains(t)).toList();
    final m = _gens[pick(free.isEmpty ? _gens.keys.toList() : free)]!();
    m.id = ++seq;
    return m;
  }
  void _fill() { var ch = false; while (list.length < 3) { list.add(_gen()); ch = true; } if (ch) save(); }
  /// Returns the mission this bump completed, if any.
  Mission? bump(bool Function(Mission) test, int amt, {bool isMax = false}) {
    Mission? done;
    var ch = false;
    for (final m in list) {
      if (m.done || !test(m)) continue;
      final p = min(m.goal, isMax ? max(m.progress, amt) : m.progress + amt);
      if (p == m.progress) continue;
      m.progress = p; ch = true;
      if (p >= m.goal) done = m;
    }
    if (ch) save();
    return done;
  }
  int get ready => list.where((m) => m.done).length;
  int claim(int id) {
    final i = list.indexWhere((m) => m.id == id);
    if (i < 0 || !list[i].done) return 0;
    final r = list[i].reward;
    list.removeAt(i); _fill(); save();
    return r;
  }
  void save() => s.setJson('dd.missions', list.map((m) => m.toJson()).toList());
}
