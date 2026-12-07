import 'package:flutter/painting.dart';
import 'package:flutter/foundation.dart';

/// One arena's colours. Slots are named for what they paint in the default drawings.
class ArenaSkin {
  final Color wall, wallHi, floor, floorEdge;
  /// Window / mirror glass, far and near buildings, glowing things (lamps, sun, lit windows), frames, wood, light beams.
  final Color glass, far, near, glow, frame, wood, beam, sign;
  const ArenaSkin(this.wall, this.wallHi, this.floor, this.floorEdge,
      {required this.glass, required this.far, required this.near, required this.glow, required this.frame, required this.wood, required this.beam, required this.sign});
}

/// A whole look: app chrome, in-game HUD and arena colours.
class Skin {
  final String id, name;
  final bool dark, bold;
  // App chrome.
  final Color page, onPage, onPageMuted, card, cardEdge, ink, muted, line, accent, onAccent, coin, onCoin, good, selectedBg, lockedBg;
  /// Outline drawn around every shape in the arena (bold) or null for soft auto outlines.
  final Color? outline;
  // HUD inside the arena.
  final Color hudPill, hudText, hudEdge, bubble, bubbleText;
  final Map<String, ArenaSkin> arenas;
  const Skin({
    required this.id, required this.name, required this.dark, required this.bold,
    required this.page, required this.onPage, required this.onPageMuted, required this.card, required this.cardEdge,
    required this.ink, required this.muted, required this.line, required this.accent, required this.onAccent,
    required this.coin, required this.onCoin, required this.good, required this.selectedBg, required this.lockedBg,
    required this.outline, required this.hudPill, required this.hudText, required this.hudEdge, required this.bubble, required this.bubbleText,
    required this.arenas,
  });
  ArenaSkin arena(String id) => arenas[id] ?? arenas['chamber']!;

  /// Card shadow: a chunky solid drop for bold, a soft glow-free lift for dark.
  List<BoxShadow> get shadow => bold
      ? [BoxShadow(color: ink, offset: const Offset(0, 4))]
      : const [BoxShadow(color: Color(0x66000000), blurRadius: 14, offset: Offset(0, 6))];
  double get edgeW => bold ? 2.5 : 1;
}

const _bInk = Color(0xFF1D1442);

/// Bold & vibrant: saturated colours, thick ink outlines, chunky drop shadows.
const boldSkin = Skin(
  id: 'bold', name: 'Bold', dark: false, bold: true,
  page: Color(0xFF6A4CFF), onPage: Color(0xFFFFFFFF), onPageMuted: Color(0xFFD5CCFF),
  card: Color(0xFFFFFFFF), cardEdge: _bInk, ink: _bInk, muted: Color(0xFF7A6FA3), line: _bInk,
  accent: Color(0xFFFF4D8D), onAccent: Color(0xFFFFFFFF), coin: Color(0xFFFFC93C), onCoin: _bInk, good: Color(0xFF2BE3A0),
  selectedBg: Color(0xFFFFE3EE), lockedBg: Color(0xFFD9D2FF),
  outline: _bInk,
  hudPill: Color(0xFFFFFFFF), hudText: _bInk, hudEdge: _bInk, bubble: Color(0xFFFFFFFF), bubbleText: _bInk,
  arenas: {
    'chamber': ArenaSkin(Color(0xFF7CC8FF), Color(0xFFA8DBFF), Color(0xFF3D5AFE), Color(0xFF2A3FD1),
        glass: Color(0xFFD6F1FF), far: Color(0xFF59C3FF), near: Color(0xFF3D5AFE), glow: Color(0xFFFFE066), frame: Color(0xFFFFFFFF), wood: Color(0xFFFF9F43), beam: Color(0x55FFFFFF), sign: Color(0xFF2A3FD1)),
    'office': ArenaSkin(Color(0xFF5EE0B5), Color(0xFF8AF0CF), Color(0xFF1FAF86), Color(0xFF168F6C),
        glass: Color(0xFFBFEFFF), far: Color(0xFF59C3FF), near: Color(0xFF3D8BFF), glow: Color(0xFFFFE066), frame: Color(0xFFFFFFFF), wood: Color(0xFFFF9F43), beam: Color(0x55FFFFFF), sign: Color(0xFF168F6C)),
    'gym': ArenaSkin(Color(0xFFFF7E67), Color(0xFFFFA08D), Color(0xFFFFC93C), Color(0xFFE5A800),
        glass: Color(0xFFD6F1FF), far: Color(0xFFFFB0A3), near: Color(0xFFFF5E4D), glow: Color(0xFFFFE066), frame: Color(0xFFFFFFFF), wood: Color(0xFFFF9F43), beam: Color(0x77FFFFFF), sign: Color(0xFFFFFFFF)),
    'rooftop': ArenaSkin(Color(0xFFFF8A5B), Color(0xFFFFB86B), Color(0xFF4B2C83), Color(0xFF331C63),
        glass: Color(0xFFFF5E7E), far: Color(0xFFC2407A), near: Color(0xFF7A2A8C), glow: Color(0xFFFFE066), frame: Color(0xFFFFFFFF), wood: Color(0xFFFF9F43), beam: Color(0x88FFFFFF), sign: Color(0xFFFFFFFF)),
  },
);

/// Dark & sleek: near-black surfaces, neon edges, glowing lights.
const darkSkin = Skin(
  id: 'dark', name: 'Dark', dark: true, bold: false,
  page: Color(0xFF0D0F15), onPage: Color(0xFFF1F3F9), onPageMuted: Color(0xFF7D8498),
  card: Color(0xFF171A23), cardEdge: Color(0xFF262B38), ink: Color(0xFFF1F3F9), muted: Color(0xFF8A91A6), line: Color(0xFF262B38),
  accent: Color(0xFF8B5CF6), onAccent: Color(0xFFFFFFFF), coin: Color(0xFFFBBF24), onCoin: Color(0xFF1A1300), good: Color(0xFF34D399),
  selectedBg: Color(0xFF231B3D), lockedBg: Color(0xFF12141B),
  outline: null,
  hudPill: Color(0xE6171A23), hudText: Color(0xFFF1F3F9), hudEdge: Color(0xFF2E3444), bubble: Color(0xFFF1F3F9), bubbleText: Color(0xFF0D0F15),
  arenas: {
    'chamber': ArenaSkin(Color(0xFF161A26), Color(0xFF1E2333), Color(0xFF10131C), Color(0xFF8B5CF6),
        glass: Color(0xFF0F1A2B), far: Color(0xFF17324F), near: Color(0xFF1E2A44), glow: Color(0xFF22D3EE), frame: Color(0xFF2A3042), wood: Color(0xFF3A2C25), beam: Color(0x1422D3EE), sign: Color(0xFF8B5CF6)),
    'office': ArenaSkin(Color(0xFF141B24), Color(0xFF1C2532), Color(0xFF0F141B), Color(0xFF22D3EE),
        glass: Color(0xFF0B1E33), far: Color(0xFF17324F), near: Color(0xFF1E3A5C), glow: Color(0xFFFBBF24), frame: Color(0xFF2A3446), wood: Color(0xFF4A3628), beam: Color(0x10FFFFFF), sign: Color(0xFF22D3EE)),
    'gym': ArenaSkin(Color(0xFF1F1420), Color(0xFF2B1C2D), Color(0xFF140E15), Color(0xFFF472B6),
        glass: Color(0xFF241D33), far: Color(0xFF3A2440), near: Color(0xFF2B1C2D), glow: Color(0xFFF472B6), frame: Color(0xFF3A2A3D), wood: Color(0xFF4A3628), beam: Color(0x14FFFFFF), sign: Color(0xFFF472B6)),
    'rooftop': ArenaSkin(Color(0xFF141A3A), Color(0xFF0B1026), Color(0xFF0E0B1A), Color(0xFF8B5CF6),
        glass: Color(0xFF241C4A), far: Color(0xFF1B1F3F), near: Color(0xFF121530), glow: Color(0xFFFBBF24), frame: Color(0xFFE9E6FF), wood: Color(0xFF4A3628), beam: Color(0x33FFFFFF), sign: Color(0xFFE9E6FF)),
  },
);

/// Classic: the game's original look (charcoal panels, orange accent, the original shaded arenas).
const classicSkin = Skin(
  id: 'classic', name: 'Classic', dark: true, bold: false,
  page: Color(0xFF15171C), onPage: Color(0xFFECEFF4), onPageMuted: Color(0xFF98A1AD),
  card: Color(0xFF2B2F38), cardEdge: Color(0xFF3B404B), ink: Color(0xFFECEFF4), muted: Color(0xFF98A1AD), line: Color(0xFF3B404B),
  accent: Color(0xFFFF5A36), onAccent: Color(0xFFFFFFFF), coin: Color(0xFFF2B134), onCoin: Color(0xFF1B1305), good: Color(0xFF5AD07A),
  selectedBg: Color(0xFF3A2620), lockedBg: Color(0xFF1E2026),
  outline: null,
  hudPill: Color(0xD915171C), hudText: Color(0xFFECEFF4), hudEdge: Color(0xFF3B404B), bubble: Color(0xFFF7F4EE), bubbleText: Color(0xFF1A1418),
  arenas: {
    'chamber': ArenaSkin(Color(0xFF565D69), Color(0xFF383D46), Color(0xFF4A4E57), Color(0xFF24262C),
        glass: Color(0xFF9CC9EE), far: Color(0xFF7C93A8), near: Color(0xFF1A1830), glow: Color(0xFFF6E7B8), frame: Color(0xFF59636E), wood: Color(0xFF8A5A32), beam: Color(0x30FFE2A0), sign: Color(0x99FFFFFF)),
    'office': ArenaSkin(Color(0xFFDCE3EA), Color(0xFFB9C4CE), Color(0xFF4A5868), Color(0xFF8F9AA6),
        glass: Color(0xFF9CC9EE), far: Color(0xFF7C93A8), near: Color(0xFF7C93A8), glow: Color(0xFFF6E7B8), frame: Color(0xFF59636E), wood: Color(0xFF8A5A32), beam: Color(0x30FFFFFF), sign: Color(0xFF3D4450)),
    'gym': ArenaSkin(Color(0xFF3A3F4B), Color(0xFF22252C), Color(0xFFB58445), Color(0xFF14161A),
        glass: Color(0xFF8DA2B8), far: Color(0xFF55657A), near: Color(0xFF4A586A), glow: Color(0xFFF6E7B8), frame: Color(0xFF14161A), wood: Color(0xFF8A5A32), beam: Color(0x30FFFFFF), sign: Color(0x99FFFFFF)),
    'rooftop': ArenaSkin(Color(0xFF4A3A6A), Color(0xFF0E1630), Color(0xFF4A4E57), Color(0xFF2B2E35),
        glass: Color(0xFFE08A5A), far: Color(0xFF1A1830), near: Color(0xFF1A1830), glow: Color(0xFFFFD98A), frame: Color(0xFFFFFFFF), wood: Color(0xFF8A5A32), beam: Color(0x30FFFFFF), sign: Color(0x99FFFFFF)),
  },
);

const skins = [boldSkin, darkSkin, classicSkin];

/// The current look. Changing it rebuilds the app and redraws the arena.
final skinNotifier = ValueNotifier<Skin>(boldSkin);
Skin get skin => skinNotifier.value;
