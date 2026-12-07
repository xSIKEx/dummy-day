import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'ad_ids.dart';

class AdResult {
  final bool rewarded;
  final String? why;
  const AdResult(this.rewarded, [this.why]);
}

/// Facade over an adapter plus a policy. Swap the adapter for a real network later (see README).
abstract class AdAdapter {
  Future<bool> showRewarded();
}

class AdPolicy {
  int shown = 0;
  DateTime? last;
  String? check(bool online) {
    if (!online) return 'Ads need a connection. Everything else works offline.';
    // Rewarded ads are always the player's choice; the cap and cooldown just keep them from feeling grindy.
    if (shown >= 30) return 'No more ads this session.';
    if (last != null) {
      final wait = 20000 - DateTime.now().difference(last!).inMilliseconds;
      if (wait > 0) return 'Next ad ready in ${(wait / 1000).ceil()}s.';
    }
    return null;
  }
  void record() { shown++; last = DateTime.now(); }
}

class AdFacade {
  final AdAdapter adapter;
  final AdPolicy policy = AdPolicy();
  bool online = true;
  StreamSubscription? _sub;
  AdFacade(this.adapter) {
    final c = Connectivity();
    c.checkConnectivity().then((r) { online = !r.contains(ConnectivityResult.none); }, onError: (_) {});
    _sub = c.onConnectivityChanged.listen((r) => online = !r.contains(ConnectivityResult.none));
  }
  String? get blockedReason => policy.check(online);
  bool get ok => blockedReason == null;
  Future<AdResult> showRewarded() async {
    final why = blockedReason;
    if (why != null) return AdResult(false, why);
    final ok = await adapter.showRewarded();
    if (ok) policy.record();
    return AdResult(ok, ok ? null : 'No ad available right now.');
  }
  void dispose() => _sub?.cancel();
}

/// Google AdMob rewarded ads. Keeps one ad loaded ahead so the button responds instantly.
/// In debug builds, if no ad is loaded (emulator without Play services, offline), falls back to the stub.
class AdMobAdapter implements AdAdapter {
  final AdAdapter? fallback;
  RewardedAd? _ad;
  bool _loading = false;
  int _fails = 0;
  AdMobAdapter({this.fallback}) { _load(); }

  void _load() {
    if (_loading || _ad != null) return;
    _loading = true;
    RewardedAd.load(
      adUnitId: AdIds.rewarded,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) { _ad = ad; _loading = false; _fails = 0; },
        onAdFailedToLoad: (e) {
          _loading = false;
          // Back off and retry: 5s, 10s, 20s ... up to a minute.
          final wait = Duration(seconds: (5 * (1 << _fails.clamp(0, 4))).clamp(5, 60));
          _fails++;
          Future.delayed(wait, _load);
        },
      ),
    );
  }

  @override
  Future<bool> showRewarded() async {
    final ad = _ad;
    if (ad == null) {
      _load();
      if (kDebugMode && fallback != null) return fallback!.showRewarded();
      return false;
    }
    _ad = null;
    final done = Completer<bool>();
    var earned = false;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (a) { a.dispose(); if (!done.isCompleted) done.complete(earned); _load(); },
      onAdFailedToShowFullScreenContent: (a, e) { a.dispose(); if (!done.isCompleted) done.complete(false); _load(); },
    );
    await ad.show(onUserEarnedReward: (_, __) => earned = true);
    return done.future;
  }
}

/// Placeholder: a 3-second countdown screen. Not a real ad network.
class StubAdAdapter implements AdAdapter {
  final GlobalKey<NavigatorState> nav;
  StubAdAdapter(this.nav);
  @override
  Future<bool> showRewarded() async {
    final ctx = nav.currentContext;
    if (ctx == null) return false;
    final r = await showDialog<bool>(context: ctx, barrierDismissible: false, builder: (_) => const _StubAd());
    return r ?? false;
  }
}

class _StubAd extends StatefulWidget {
  const _StubAd();
  @override
  State<_StubAd> createState() => _StubAdState();
}
class _StubAdState extends State<_StubAd> {
  int n = 3;
  Timer? t;
  @override
  void initState() {
    super.initState();
    t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (--n <= 0) { t?.cancel(); Navigator.of(context).pop(true); } else setState(() {});
    });
  }
  @override
  void dispose() { t?.cancel(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Dialog.fullscreen(
        backgroundColor: const Color(0xFF0C0D10),
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('SAMPLE AD', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: 2, color: Colors.white)),
            const SizedBox(height: 8),
            const Text('Placeholder for a rewarded ad.', style: TextStyle(color: Colors.white70)),
            Text('Reward in ${n}s', style: const TextStyle(color: Colors.white70)),
          ]),
        ),
      );
}
