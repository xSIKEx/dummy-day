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

const skins = [classicSkin];

/// The current look. Changing it rebuilds the app and redraws the arena.
final skinNotifier = ValueNotifier<Skin>(classicSkin);
Skin get skin => skinNotifier.value;
