/// Observer: one publisher, many listeners. A hit publishes one event; coins, effects, sound,
/// haptics, combo and missions each subscribe without knowing about each other.
class EventBus {
  final _m = <String, List<void Function(dynamic)>>{};
  void on(String e, void Function(dynamic) f) => (_m[e] ??= []).add(f);
  void emit(String e, [dynamic p]) {
    final a = _m[e];
    if (a != null) for (final f in List.of(a)) f(p);
  }
}

/// Object pool: fixed-size reuse so a busy fight never allocates per hit.
class Pool<T> {
  final List<T> free = [], live = [];
  Pool(T Function() make, int size) {
    for (var i = 0; i < size; i++) free.add(make());
  }
  T? acquire() {
    if (free.isEmpty) return null;
    final o = free.removeLast();
    live.add(o);
    return o;
  }
  void sweep(bool Function(T) dead, [void Function(T)? onRelease]) {
    for (var i = live.length - 1; i >= 0; i--) {
      final o = live[i];
      if (dead(o)) {
        live.removeAt(i);
        free.add(o);
        onRelease?.call(o);
      }
    }
  }
  void clear() {
    while (live.isNotEmpty) free.add(live.removeLast());
  }
}
