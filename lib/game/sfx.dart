import 'dart:async';
import 'dart:math';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import '../core/config.dart';

/// Plays the generated WAVs (tools/gen_sfx.py) through a small round-robin pool of players.
class Sfx {
  static const _variants = {
    'whoosh': 2, 'slap': 3, 'pan': 2, 'bat': 2, 'pistol': 3, 'ak': 3, 'smg': 3, 'shotgun': 2, 'minigun': 3, 'zap': 3,
    'bullethit': 3, 'thud_s': 3, 'thud_b': 3, 'clunk_s': 2, 'clunk_b': 2, 'bounce': 2,
  };
  static const _singles = [
    'pump', 'sniper', 'spin_0', 'spin_1', 'spin_2', 'taser', 'fuse', 'cracker', 'explosion_s', 'explosion_m', 'explosion_l', 'nuke', 'launch',
    'whistle', 'anvil', 'coin', 'cash', 'ko', 'revive', 'pin', 'reload_start', 'reload_end', 'headshot',
  ];
  final _players = <AudioPlayer>[];
  final _rng = Random();
  int _i = 0, _lastCoin = 0, _streak = 0;
  bool muted = false;

  Future<void> init() async {
    try {
      final files = <String>[
        ..._singles.map((n) => 'sfx/${n}_0.wav'),
        for (final e in _variants.entries) for (var k = 0; k < e.value; k++) 'sfx/${e.key}_$k.wav',
      ];
      await AudioCache.instance.loadAll(files);
      for (var i = 0; i < 14; i++) {
        final p = AudioPlayer();
        await p.setPlayerMode(PlayerMode.lowLatency);
        await p.setReleaseMode(ReleaseMode.stop);
        _players.add(p);
      }
    } catch (_) {}
  }

  void play(String name, {double vol = 1, double rate = 1}) {
    if (muted || _players.isEmpty) return;
    final n = _variants[name] ?? 1, file = 'sfx/${name}_${n > 1 ? _rng.nextInt(n) : 0}.wav';
    final p = _players[_i++ % _players.length];
    unawaited(() async {
      try {
        await p.stop();
        await p.setVolume(vol.clamp(0.0, 1.0));
        await p.setPlaybackRate(rate);
        await p.play(AssetSource(file));
      } catch (_) {}
    }());
  }

  void coin() {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastCoin < 50) return;
    _streak = now - _lastCoin < 350 ? min(_streak + 1, 12) : 0;
    _lastCoin = now;
    play('coin', vol: 0.8, rate: pow(2, _streak / 12).toDouble());
  }
  void spin(double v) => play(v < 0.35 ? 'spin_0' : v < 0.75 ? 'spin_1' : 'spin_2', vol: 0.5);
  void explosion(double size) => play(size < 0.5 ? 'explosion_s' : size < 0.9 ? 'explosion_m' : 'explosion_l');
  void thud(bool big) => play(big ? 'thud_b' : 'thud_s');
  void clunk(bool big) => play(big ? 'clunk_b' : 'clunk_s');
  void haptic(int ms) {
    if (ms <= 0) return;
    if (ms >= 100) HapticFeedback.heavyImpact(); else if (ms >= 30) HapticFeedback.mediumImpact(); else HapticFeedback.selectionClick();
  }
}

/// Reads each speech bubble aloud with the platform's text-to-speech.
class Voice {
  final FlutterTts _tts = FlutterTts();
  bool on = true, ready = false;
  List<Map<String, String>> _voices = [];

  Future<void> init() async {
    try {
      await _tts.setLanguage('en-US');
      final v = await _tts.getVoices;
      if (v is List) {
        _voices = v.whereType<Map>().map((m) => {'name': '${m['name']}', 'locale': '${m['locale']}'}).where((m) => m['locale']!.toLowerCase().startsWith('en')).toList();
      }
      ready = true;
    } catch (_) {}
  }

  Map<String, String>? _pick(bool female) {
    final fem = RegExp(r'female|samantha|victoria|karen|moira|tessa|zira|susan|serena|fiona|veena|aria|jenny|heera|sfg|iob|iog', caseSensitive: false);
    final mal = RegExp(r'\bmale\b|daniel|alex|fred|david|mark|rishi|guy|ravi|george|james|iom|iol|tpd', caseSensitive: false);
    bool isF(Map<String, String> v) => fem.hasMatch(v['name']!);
    bool isM(Map<String, String> v) => !isF(v) && mal.hasMatch(v['name']!);
    for (final v in _voices) if (female ? isF(v) : isM(v)) return v;
    return _voices.isEmpty ? null : _voices.first;
  }

  Future<void> say(String text, CharacterCfg ch, bool muted) async {
    if (muted || !on || !ready) return;
    try {
      await _tts.stop();
      final v = _pick(ch.look.f);
      if (v != null) await _tts.setVoice(v);
      await _tts.setPitch(ch.pitch.clamp(0.5, 2.0));
      await _tts.setSpeechRate((0.5 * ch.rate).clamp(0.2, 0.9));
      await _tts.speak(text.replaceAll('...', ', '));
    } catch (_) {}
  }

  void stop() { try { _tts.stop(); } catch (_) {} }
}
