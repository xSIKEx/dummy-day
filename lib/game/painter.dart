import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:forge2d/forge2d.dart' show Body;
import '../core/config.dart';
import '../core/skin.dart';
import 'entities.dart';
import 'game.dart';
import 'weapons.dart';

// ------------------------------------------------------------------ soft flat pastel palette
const pInk = Color(0xFF2D2A32), pInkSoft = Color(0xFF4A4552), pSlate = Color(0xFF6B6676), pMist = Color(0xFFB9B4C2);
const pCoral = Color(0xFFFF7A6B), pSun = Color(0xFFFFC94D), pMint = Color(0xFF6BCB9B), pSky = Color(0xFF7CB7FF), pLilac = Color(0xFFC69CFF);
const pCream = Color(0xFFFFFBF5);

ArenaSkin _theme(String id) => skin.arena(id);

Color shade(Color c, double a) {
  final f = a < 0 ? 0.0 : 255.0, p = a.abs();
  int mix(int v) => (v + (f - v) * p).round().clamp(0, 255);
  return Color.fromARGB(255, mix((c.r * 255).round()), mix((c.g * 255).round()), mix((c.b * 255).round()));
}
Paint _fill(Color c) => Paint()..color = c;
Paint _line(Color c, double w) => Paint()..color = c..style = PaintingStyle.stroke..strokeWidth = w..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
// Flutter throws if a gradient has other than 2 colours and no stops, which aborts the whole frame.
List<double>? _stops(List<Color> cs, List<double>? st) => st ?? (cs.length == 2 ? null : [for (var i = 0; i < cs.length; i++) i / (cs.length - 1)]);
Paint _lin(Offset a, Offset b, List<Color> cs, [List<double>? st]) => Paint()..shader = ui.Gradient.linear(a, b, cs, _stops(cs, st));
Paint _rad(Offset c, double r, List<Color> cs, [List<double>? st]) => Paint()..shader = ui.Gradient.radial(c, r, cs, _stops(cs, st));
RRect _rr(double x, double y, double w, double h, double r) => RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));
Color _a(Color c, double o) => c.withValues(alpha: o.clamp(0.0, 1.0));
/// Soft outline colour for a flat fill.
/// Bold skins outline everything in thick ink; others get a soft darker edge.
Paint _edge(Color c, [double w = 1.2]) => skin.outline != null ? _line(skin.outline!, w * 1.9) : _line(shade(c, -0.32), w);

/// Draws text and returns its width.
double _text(Canvas c, String s, Offset o, {double size = 14, Color color = Colors.white, FontWeight w = FontWeight.w800, TextAlign align = TextAlign.center, Color? outline, double maxW = 400}) {
  TextPainter mk(Paint? fg) => TextPainter(
        text: TextSpan(text: s, style: TextStyle(fontSize: size, fontWeight: w, color: fg == null ? color : null, foreground: fg, height: 1.1)),
        textAlign: align, textDirection: TextDirection.ltr)..layout(maxWidth: maxW);
  final tp = mk(null);
  final dx = align == TextAlign.center ? -tp.width / 2 : align == TextAlign.right ? -tp.width : 0.0;
  final at = o + Offset(dx, -tp.height / 2);
  if (outline != null) mk(Paint()..style = PaintingStyle.stroke..strokeWidth = 3.5..color = outline..strokeJoin = StrokeJoin.round).paint(c, at);
  tp.paint(c, at);
  return tp.width;
}

/// A rounded pill with a soft drop shadow.
void _pill(Canvas c, Rect r, Color fill, {double radius = 999, double shadow = 0.12}) {
  final rad = Radius.circular(min(radius, r.height / 2));
  if (skin.bold) {
    c.drawRRect(RRect.fromRectAndRadius(r.shift(const Offset(0, 3)), rad), _fill(skin.ink));
    c.drawRRect(RRect.fromRectAndRadius(r, rad), _fill(fill));
    c.drawRRect(RRect.fromRectAndRadius(r, rad), _line(skin.ink, 2));
  } else {
    c.drawRRect(RRect.fromRectAndRadius(r.shift(const Offset(0, 2)), rad), _fill(_a(Colors.black, shadow * 2.5)));
    c.drawRRect(RRect.fromRectAndRadius(r, rad), _fill(fill));
    c.drawRRect(RRect.fromRectAndRadius(r, rad), _line(skin.hudEdge, 1));
  }
}

// ------------------------------------------------------------------ weapon art, shared by the arena and the weapon icons
// Gun metal is lifted on dark skins so weapons stay visible against dark backgrounds.
Color get _dark => skin.dark ? const Color(0xFF6F6A7E) : const Color(0xFF4A4552);

void _box(Canvas c, double x, double y, double w, double h, Color col, [double r = 2]) {
  final rr = _rr(x, y, w, h, r);
  c.drawRRect(rr, _fill(col));
  c.drawRRect(rr, _edge(col, 1.1));
}

// ------------------------------------------------------------ realistic gun art
// Real gun colours: black polymer, blued and parkerised steel, walnut. Lifted on dark skins so guns stay readable.
Color _gm(int v) => skin.dark ? shade(Color(v), 0.28) : Color(v);
Color get _poly => _gm(0xFF2A2B30);
Color get _blued => _gm(0xFF353A44);
Color get _steel => _gm(0xFF5C626D);
const _walnut = Color(0xFF8A5530), _walnutDk = Color(0xFF5E3519), _bakelite = Color(0xFF7A2E1A);

/// Shaded fill: light along the top edge, darker underneath, like a lit metal or wood surface.
Paint _shaded(Rect r, Color c) => Paint()..shader = ui.Gradient.linear(r.topCenter, r.bottomCenter, [shade(c, 0.32), c, shade(c, -0.38)], const [0, 0.42, 1]);
/// A shaded part with a crisp edge and a thin highlight along its top.
void _part(Canvas c, Path p, Color col, {double edge = 0.9, bool shine = true}) {
  final b = p.getBounds();
  c.drawPath(p, _shaded(b, col));
  if (shine && b.height > 3) {
    c.save(); c.clipPath(p);
    c.drawLine(Offset(b.left + 1, b.top + 0.8), Offset(b.right - 1, b.top + 0.8), _line(_a(Colors.white, 0.35), 0.9));
    c.restore();
  }
  c.drawPath(p, skin.outline != null ? _line(skin.outline!, edge * 1.9) : _line(shade(col, -0.55), edge));
}
Path _rp(double x, double y, double w, double h, [double r = 1.2]) => Path()..addRRect(_rr(x, y, w, h, r));
Path _poly4(List<double> v) { final p = Path()..moveTo(v[0], v[1]); for (var i = 2; i < v.length; i += 2) p.lineTo(v[i], v[i + 1]); return p..close(); }
void _grain(Canvas c, Path within, double x0, double x1, double y0, double y1) {
  c.save(); c.clipPath(within);
  final g = _line(_a(_walnutDk, 0.55), 0.6);
  for (var k = 0; k < 4; k++) {
    final y = y0 + (y1 - y0) * (k + 0.5) / 4;
    c.drawPath(Path()..moveTo(x0, y)..cubicTo(x0 + (x1 - x0) * 0.3, y - 1.5, x0 + (x1 - x0) * 0.6, y + 1.5, x1, y - 0.5), g);
  }
  c.restore();
}
void _guard(Canvas c, double x0, double x1, double y, double depth) {
  final p = Path()..moveTo(x0, y)..lineTo(x0, y + depth * 0.6)..quadraticBezierTo(x0 + 1, y + depth, x0 + (x1 - x0) * 0.5, y + depth)..lineTo(x1, y + depth * 0.7)..lineTo(x1, y);
  c.drawPath(p, _line(skin.outline ?? _poly, 1.6));
  c.drawPath(Path()..moveTo(x0 + (x1 - x0) * 0.45, y)..quadraticBezierTo(x0 + (x1 - x0) * 0.3, y + depth * 0.45, x0 + (x1 - x0) * 0.42, y + depth * 0.75), _line(_steel, 1.3));
}
void _serrations(Canvas c, double x, double y, double h, int n, [double gap = 1.6]) {
  for (var i = 0; i < n; i++) c.drawLine(Offset(x + i * gap, y), Offset(x + i * gap, y + h), _line(_a(Colors.black, 0.55), 0.6));
}

/// Guns drawn along +x from the grip. `pump` slides the shotgun fore-end, `phase` turns the minigun barrels.
void drawGun(Canvas c, String gun, {double pump = 0, double phase = 0}) {
  switch (gun) {
    case 'pistol':
      // Polymer-framed semi-auto: slide with rear serrations, ejection port, sights, angled grip.
      _part(c, _poly4([-3, 3.5, 10, 3.5, 8.5, 20, -5.5, 21, -4.5, 10]), _poly);
      for (var y = 7.0; y < 19; y += 2.4) for (var x = -3.0 + (y - 7) * -0.1; x < 7; x += 2.4) c.drawCircle(Offset(x, y), 0.45, _fill(_a(Colors.white, 0.12)));
      c.drawRRect(_rr(-6, 19.5, 15, 2.2, 1), _fill(shade(_poly, -0.3)));
      _part(c, _rp(-1, -1, 37, 5, 1), shade(_poly, 0.08), shine: false);
      _guard(c, 7, 17, 4, 7);
      c.drawRect(const Rect.fromLTWH(37, -5, 3, 2.6), _fill(_steel));
      _part(c, _rp(-3, -7.5, 41, 7, 1.6), _blued);
      _serrations(c, -1, -6.5, 5, 5);
      c.drawRRect(_rr(15, -6.6, 8, 3, 0.6), _fill(shade(_blued, -0.45)));
      c.drawRect(const Rect.fromLTWH(34.5, -9, 2, 1.8), _fill(_poly));
      c.drawRect(const Rect.fromLTWH(-2, -9, 3.5, 1.8), _fill(_poly));
    case 'smg':
      // Compact sub-machine gun: round receiver, ribbed handguard, curved magazine, collapsing stock.
      c.drawLine(const Offset(-8, -3.5), const Offset(-23, -3.5), _line(_steel, 2));
      c.drawLine(const Offset(-8, 1.5), const Offset(-23, 1.5), _line(_steel, 2));
      _part(c, _rp(-26, -6, 4, 11, 1.2), _poly);
      final mag = Path()..moveTo(11, 3)..lineTo(18, 3)..quadraticBezierTo(21, 14, 24, 24)..lineTo(17, 25)..quadraticBezierTo(14, 14, 11, 3)..close();
      _part(c, mag, _blued);
      _part(c, _poly4([-2, 3, 7, 3, 5, 18, -4.5, 18.5]), _poly);
      _guard(c, 6, 11, 3.5, 6);
      _part(c, _rp(-9, -6, 46, 9, 4), _steel);
      _part(c, _rp(22, -5.5, 18, 9.5, 2), _poly);
      _serrations(c, 24, -4.5, 7.5, 9, 1.8);
      _part(c, _rp(40, -3.2, 11, 3.2, 1), _blued, shine: false);
      _part(c, _rp(50, -4.4, 5, 5.6, 1), _poly, shine: false);
      _part(c, _rp(-5, -9.5, 5, 3.5, 1), _poly, shine: false);
      _part(c, _rp(33, -9.5, 4, 3.5, 0.8), _poly, shine: false);
    case 'shotgun':
      // Pump-action: walnut stock and fore-end, blued receiver, barrel over a magazine tube, bead sight.
      final stock = _poly4([-52, -4.5, -6, -6.5, -2, 4.5, -18, 5, -52, 8.5]);
      _part(c, stock, _walnut); _grain(c, stock, -52, -4, -5, 7);
      c.drawRRect(_rr(-54, -5, 3, 14, 1), _fill(const Color(0xFF1E1E22)));
      _part(c, _rp(36, -2, 60, 4.2, 1.5), shade(_blued, -0.1), shine: false);
      _part(c, _rp(34, -6.2, 70, 4.2, 1.6), _blued);
      c.drawCircle(const Offset(102, -7.6), 1.1, _fill(const Color(0xFFE8D9A8)));
      _guard(c, 6, 16, 4, 7);
      _part(c, _rp(-4, -7, 40, 11, 2), _blued);
      c.drawRRect(_rr(10, -5.5, 12, 3, 0.8), _fill(shade(_blued, -0.5)));
      final fx = 40 - pump * 14;
      final fore = _rp(fx, -2.8, 28, 8, 3);
      _part(c, fore, _walnut);
      for (var i = 0; i < 7; i++) c.drawLine(Offset(fx + 4 + i * 3.4, -1.5), Offset(fx + 4 + i * 3.4, 4), _line(_a(_walnutDk, 0.8), 0.8));
    case 'ak':
      // Assault rifle: walnut furniture, stamped receiver with rivets, gas tube, banana magazine, muzzle brake.
      final stock = _poly4([-58, -4, -24, -5.5, -24, 6, -40, 8, -58, 13]);
      _part(c, stock, _walnut); _grain(c, stock, -58, -24, -4, 11);
      c.drawRRect(_rr(-60, -4.5, 3, 18, 1), _fill(_steel));
      final mag = Path()..moveTo(3, 5)..lineTo(16, 5)..quadraticBezierTo(21, 18, 27, 30)..lineTo(14, 33)..quadraticBezierTo(9, 19, 3, 5)..close();
      _part(c, mag, _bakelite);
      for (var k = 0; k < 4; k++) { final y = 10.0 + k * 5.5; c.drawLine(Offset(6 + k * 2.2, y), Offset(17 + k * 2.6, y), _line(_a(Colors.black, 0.35), 0.7)); }
      final grip = _poly4([-9, 5, 0, 5, -2, 20, -11, 19]);
      _part(c, grip, _walnutDk);
      _guard(c, -2, 4, 5, 6);
      _part(c, _rp(-24, -7, 53, 12.5, 1.5), _steel);
      for (final x in [-20.0, -14.0, 20.0, 25.0]) c.drawCircle(Offset(x, 2.5), 0.9, _fill(shade(_steel, -0.35)));
      c.drawLine(const Offset(-20, -2), const Offset(-8, -2), _line(shade(_steel, -0.45), 1.4));
      _part(c, _rp(29, -9.5, 30, 3.4, 1.5), _steel);
      final upper = _rp(29, -6.5, 22, 5, 1.5);
      _part(c, upper, _walnutDk);
      final lower = _rp(29, -1.5, 26, 8, 2.5);
      _part(c, lower, _walnut); _grain(c, lower, 29, 55, -1, 6);
      _part(c, _rp(55, -3.2, 40, 3.2, 1), _blued, shine: false);
      _part(c, _poly4([84, -3, 88, -3, 87.5, -11, 85.5, -11]), _blued, shine: false);
      _part(c, _rp(93, -4.4, 8, 5.6, 1), _blued, shine: false);
      c.drawRect(const Rect.fromLTWH(24, -9.5, 4, 2.5), _fill(_blued));
    case 'sniper':
      // Bolt-action rifle: thumbhole stock, long tapered barrel, bolt handle, scope with turrets and a glinting lens.
      final stock = _poly4([-62, -5, -12, -6.5, -10, 7.5, -24, 8, -32, 3.5, -40, 4, -62, 10.5]);
      _part(c, stock, _walnut); _grain(c, stock, -62, -12, -5, 9);
      c.drawRRect(_rr(-64, -5.5, 3, 17, 1), _fill(const Color(0xFF1E1E22)));
      _guard(c, -4, 6, 2, 7);
      final barrel = Path()..moveTo(38, -5)..lineTo(123, -3.6)..lineTo(123, -0.6)..lineTo(38, 1)..close();
      _part(c, barrel, _blued);
      _part(c, _rp(121, -4.6, 8, 5.8, 1), _blued, shine: false);
      _part(c, _rp(-12, -6, 52, 8.5, 2), _blued);
      c.drawLine(const Offset(2, 0), const Offset(-2, 7.5), _line(_steel, 1.8));
      c.drawCircle(const Offset(-2.4, 8.2), 2.2, _fill(_steel)); c.drawCircle(const Offset(-2.4, 8.2), 2.2, _line(shade(_steel, -0.5), 0.6));
      for (final x in [7.0, 27.0]) _part(c, _rp(x, -9.5, 4, 4, 0.8), _poly, shine: false);
      final scope = Path()..moveTo(-7, -16.5)..lineTo(-1, -14.5)..lineTo(31, -14.5)..lineTo(44, -17.5)..lineTo(44, -5.5)..lineTo(31, -8.5)..lineTo(-1, -8.5)..lineTo(-7, -6.5)..close();
      _part(c, scope, _poly);
      _part(c, _rp(13, -18.5, 5, 4.5, 1), _poly, shine: false);
      c.drawOval(const Rect.fromLTWH(42.2, -16.8, 3.2, 10.6), _fill(const Color(0xFF7EC3FF)));
      c.drawOval(const Rect.fromLTWH(43, -15.5, 1.3, 3.5), _fill(_a(Colors.white, 0.9)));
    case 'minigun':
      // Rotary cannon: motor housing with vents, six barrels turning in clamps (far ones drawn first).
      _part(c, _rp(-31, -4.5, 12, 9, 3), _poly);
      final order = List.generate(6, (i) => i)..sort((a, b) => cos(phase + a * 1.047).compareTo(cos(phase + b * 1.047)));
      for (final i in order) {
        final y = sin(phase + i * 1.047) * 5.5, d = cos(phase + i * 1.047);
        _part(c, _rp(26, y - 1.6, 66, 3.2, 1.4), shade(_steel, d * 0.22 - 0.05), edge: 0.6, shine: d > 0);
      }
      for (final x in [46.0, 80.0]) _part(c, _rp(x, -8.5, 5, 17, 2), _blued, shine: false);
      _part(c, _rp(90, -8, 4, 16, 1.5), _blued, shine: false);
      _part(c, _rp(-20, -9.5, 37, 19, 5), _blued);
      for (var i = 0; i < 5; i++) c.drawLine(Offset(-14 + i * 5.0, -5), Offset(-14 + i * 5.0, 5), _line(_a(Colors.black, 0.45), 1));
      _part(c, _rp(16, -7.5, 11, 15, 3), _steel);
    case 'taser':
      // Stun gun: yellow polymer body, black grip, cartridge with two probe ports.
      const yel = Color(0xFFF2C230);
      _part(c, _poly4([-2, 3.5, 9, 3.5, 8, 19, -3.5, 19.5]), _poly);
      _guard(c, 7, 15, 4, 6);
      _part(c, _rp(-3, -6.5, 32, 11, 2.5), yel);
      c.drawRRect(_rr(4, -5, 12, 2, 1), _fill(_a(Colors.black, 0.3)));
      _part(c, _rp(27, -6.5, 11, 11, 1.5), _poly);
      for (final y in [-3.5, 1.5]) c.drawCircle(Offset(37.6, y), 1.2, _fill(const Color(0xFF9AA0AA)));
  }
}
/// Where the hands hold each gun, in the gun's own coordinates: trigger hand, then support hand (or null).
(Offset, Offset?) _grips(String gun, double pump) => switch (gun) {
      'pistol' => (const Offset(1, 11), null),
      'smg' => (const Offset(1, 10), const Offset(30, 3)),
      'shotgun' => (const Offset(-11, 1), Offset(52 - pump * 14, 3)),
      'ak' => (const Offset(-5, 11), const Offset(42, 4)),
      'sniper' => (const Offset(-17, 3), const Offset(30, 4)),
      'minigun' => (const Offset(-26, 1), const Offset(0, 11)),
      'taser' => (const Offset(2, 11), null),
      _ => (Offset.zero, null),
    };

/// The shooter's gloved hands and sleeves, so guns are held rather than floating.
void drawGunHands(Canvas c, String gun, {double pump = 0}) {
  final (grip, sup) = _grips(gun, pump);
  const sleeve = Color(0xFF2F3644), glove = Color(0xFF23262D), skinC = Color(0xFFD9A27A);
  void arm(Offset hand, Offset elbowDir) {
    final from = hand + elbowDir;
    // The sleeve fades out towards the shoulder, so the arm reads as reaching in from off-screen.
    ui.Gradient fade(Color col) => ui.Gradient.linear(hand, from, [col, col, col.withValues(alpha: 0)], const [0, 0.55, 1]);
    final edge = Paint()..shader = fade(const Color(0xFF14161B))..strokeWidth = 14..strokeCap = StrokeCap.butt..style = PaintingStyle.stroke;
    final fill = Paint()..shader = fade(sleeve)..strokeWidth = 11..strokeCap = StrokeCap.butt..style = PaintingStyle.stroke;
    c.drawLine(from, hand, edge);
    c.drawLine(from, hand, fill);
    // Wrist and cuff.
    final u = elbowDir / elbowDir.distance;
    c.drawLine(hand + u * 5, hand + u * 10, Paint()..color = skinC..strokeWidth = 7.5..strokeCap = StrokeCap.butt);
    c.drawLine(hand + u * 10, hand + u * 15, Paint()..color = shade(sleeve, -0.3)..strokeWidth = 12..strokeCap = StrokeCap.butt);
  }
  void fist(Offset h, {bool small = false}) {
    final r = RRect.fromRectAndRadius(Rect.fromCenter(center: h, width: small ? 11 : 12, height: small ? 9 : 13), const Radius.circular(4.5));
    c.drawRRect(r, Paint()..color = glove);
    c.drawRRect(r, Paint()..color = const Color(0xFF0E0F12)..style = PaintingStyle.stroke..strokeWidth = 1.1);
    // Knuckle lines and a highlight.
    for (var i = 1; i < 4; i++) {
      final y = r.top + r.height * i / 4;
      c.drawLine(Offset(r.left + 2, y), Offset(r.right - 3, y), Paint()..color = const Color(0x55FFFFFF)..strokeWidth = 0.6);
    }
    c.drawCircle(Offset(r.left + 3, r.top + 2.5), 1.4, Paint()..color = const Color(0x40FFFFFF));
  }
  if (sup != null) { arm(sup, const Offset(-30, 70)); fist(sup, small: true); }
  arm(grip, const Offset(-62, 52));
  fist(grip);
}

void drawMelee(Canvas c, String kind) {
  if (kind == 'pan') {
    // Cast-iron frying pan with a riveted handle.
    _part(c, _rp(-4, 8, 8, 40, 3.5), const Color(0xFF2F3036));
    c.drawCircle(const Offset(0, 12), 1.3, _fill(const Color(0xFF8C9098)));
    final rim = Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: 22));
    c.drawPath(rim, Paint()..shader = ui.Gradient.radial(const Offset(-7, -7), 30, [const Color(0xFF6B6F78), const Color(0xFF2B2D33)]));
    c.drawPath(rim, _edge(const Color(0xFF2B2D33), 1.4));
    c.drawCircle(Offset.zero, 16.5, Paint()..shader = ui.Gradient.radial(const Offset(5, 5), 22, [const Color(0xFF3A3C43), const Color(0xFF17181C)]));
    c.drawArc(Rect.fromCircle(center: Offset.zero, radius: 13), pi * 1.1, pi * 0.5, false, _line(_a(Colors.white, 0.22), 2));
  } else if (kind == 'bat') {
    // Ash baseball bat: shaded wood with grain, taped handle and knob.
    final body = Path()..moveTo(-3, 40)..lineTo(-3, 10)..lineTo(-7, -6)..lineTo(-8, -40)..quadraticBezierTo(0, -50, 8, -40)..lineTo(7, -6)..lineTo(3, 10)..lineTo(3, 40)..close();
    c.drawPath(body, Paint()..shader = ui.Gradient.linear(const Offset(-8, 0), const Offset(8, 0), [const Color(0xFFB7834F), const Color(0xFFE9C08A), const Color(0xFFA8743F)], const [0, 0.4, 1]));
    c.save(); c.clipPath(body);
    for (final x in [-4.0, -1.0, 2.5, 5.0]) c.drawPath(Path()..moveTo(x, -46)..cubicTo(x + 1.5, -20, x - 1.5, 0, x * 0.4, 40), _line(_a(const Color(0xFF8A5A2E), 0.4), 0.7));
    c.restore();
    c.drawPath(body, _edge(const Color(0xFFB7834F), 1.4));
    _part(c, _rp(-3.6, 24, 7.2, 15, 1.5), const Color(0xFF26272B), shine: false);
    for (var y = 26.0; y < 39; y += 3) c.drawLine(Offset(-3.6, y), Offset(3.6, y + 1.5), _line(_a(Colors.white, 0.15), 0.7));
    _part(c, _rp(-5, 39, 10, 4, 2), const Color(0xFF26272B), shine: false);
  } else {
    const glove = Color(0xFFFFFFFF);
    final cuff = kind == 'grab' ? pSky : pCoral;
    if (kind == 'grab') {
      // A curved "throw" arrow over the glove.
      c.drawPath(Path()..moveTo(-24, -30)..quadraticBezierTo(-6, -58, 22, -44), _line(pSky, 4));
      c.drawPath(Path()..moveTo(14, -52)..lineTo(25, -43)..lineTo(13, -36), _line(pSky, 4));
    }
    c.drawRRect(_rr(-18, -16, 32, 34, 11), _fill(glove)); c.drawRRect(_rr(-18, -16, 32, 34, 11), _line(pMist, 1.4));
    for (var i = 0; i < 3; i++) { final r = _rr(-18.0 + i * 10, i == 1 ? -34 : -30, 9, 18, 4.5); c.drawRRect(r, _fill(glove)); c.drawRRect(r, _line(pMist, 1.4)); }
    c.drawRRect(_rr(10, -8, 12, 9, 4.5), _fill(glove)); c.drawRRect(_rr(10, -8, 12, 9, 4.5), _line(pMist, 1.4));
    c.drawRRect(_rr(-18, 12, 32, 10, 5), _fill(cuff));
  }
}

void _drawBombShape(Canvas c, bool small) {
  if (small) {
    _box(c, -5, -13, 10, 26, pCoral, 3);
    c.drawRect(const Rect.fromLTWH(-5, -3, 10, 4), _fill(pCream));
  } else {
    c.drawCircle(Offset.zero, 14, _fill(_dark)); c.drawCircle(Offset.zero, 14, _edge(_dark, 1.3));
    c.drawCircle(const Offset(-5, -5), 4, _fill(_a(Colors.white, 0.25)));
    _box(c, -4, -17, 8, 5, pSlate, 1.5);
  }
}
void _drawAnvilShape(Canvas c) {
  // Forged steel anvil: horn, face, waist and base, lit from above.
  final path = Path()..moveTo(-33, -17)..lineTo(-14, -17)..lineTo(32, -17)..quadraticBezierTo(24, -6, 18, 0)..lineTo(14, 8)..lineTo(22, 17)..lineTo(-22, 17)..lineTo(-14, 8)..lineTo(-18, 0)..quadraticBezierTo(-26, -8, -33, -17)..close();
  _part(c, path, const Color(0xFF4A4F58), edge: 1.4);
  c.drawRect(const Rect.fromLTWH(-14, -17, 46, 3), _fill(_a(Colors.white, 0.28)));
}
void _drawGrenadeShape(Canvas c) {
  // Fragmentation grenade: segmented olive body, spoon lever and pull ring.
  const olive = Color(0xFF5F6B3A);
  final body = Path()..addOval(const Rect.fromLTWH(-6, -6.5, 12, 13));
  c.drawPath(body, Paint()..shader = ui.Gradient.radial(const Offset(-2, -3), 9, [shade(olive, 0.35), olive, shade(olive, -0.4)], const [0, 0.5, 1]));
  c.save(); c.clipPath(body);
  for (final x in [-3.0, 0.0, 3.0]) c.drawLine(Offset(x, -7), Offset(x, 7), _line(_a(Colors.black, 0.35), 0.6));
  for (final y in [-3.0, 0.0, 3.0]) c.drawLine(Offset(-7, y), Offset(7, y), _line(_a(Colors.black, 0.35), 0.6));
  c.restore();
  c.drawPath(body, _edge(olive));
  c.drawRect(const Rect.fromLTWH(-2.2, -9.5, 4.4, 3.5), _fill(_steel));
  c.drawPath(Path()..moveTo(2, -9)..quadraticBezierTo(6, -8, 6.3, -2), _line(const Color(0xFFB8BEC7), 1.4));
  c.drawCircle(const Offset(-4, -9), 2.2, _line(const Color(0xFFC9CED6), 0.9));
}
void _drawMissileShape(Canvas c, bool big) {
  // Rocket (white with a red nose) or a warhead (drab olive with yellow bands and a hazard trefoil).
  final L = big ? 46.0 : 38.0, W = big ? 9.0 : 5.0;
  final fins = Path()..moveTo(-L / 2, -W * 1.6)..lineTo(-L / 2 + 11, -W / 2)..lineTo(-L / 2 + 11, W / 2)..lineTo(-L / 2, W * 1.6)..lineTo(-L / 2 + 4, 0)..close();
  _part(c, fins, const Color(0xFF5C626D), shine: false);
  final bodyCol = big ? const Color(0xFF6B7348) : const Color(0xFFE9ECEF);
  _part(c, _rp(-L / 2, -W, L - 10, W * 2, W * 0.9), bodyCol);
  final nose = Path()..moveTo(L / 2 - 11, -W)..quadraticBezierTo(L / 2 + 5, 0, L / 2 - 11, W)..close();
  _part(c, nose, big ? const Color(0xFF6B7348) : const Color(0xFFD23B2E));
  for (final x in big ? [-4.0, 8.0] : [-2.0]) c.drawRect(Rect.fromLTWH(x, -W, 3, W * 2), _fill(big ? pSun : const Color(0xFFD23B2E)));
  if (big) {
    c.drawCircle(const Offset(-12, 0), 4.6, _fill(pSun));
    for (var k = 0; k < 3; k++) c.drawArc(Rect.fromCircle(center: const Offset(-12, 0), radius: 4), -pi / 2 + k * pi * 2 / 3 - 0.5, 1.0, true, _fill(const Color(0xFF1E1E22)));
    c.drawCircle(const Offset(-12, 0), 1, _fill(pSun));
  }
}

/// Icon art for a weapon, drawn to fit `size` (used by the weapon tiles and the shop).
void paintWeaponIcon(Canvas c, WeaponCfg w, Size size) {
  // Local bounds of each drawing, so it can be scaled to fit.
  Rect b; void Function() draw; var rot = 0.0;
  if (w.gun != null) {
    const bounds = {
      'pistol': Rect.fromLTRB(-7, -10, 41, 22.5), 'smg': Rect.fromLTRB(-27, -10, 56, 26), 'shotgun': Rect.fromLTRB(-55, -9, 105, 10),
      'ak': Rect.fromLTRB(-61, -12, 102, 34), 'sniper': Rect.fromLTRB(-65, -19, 130, 12), 'minigun': Rect.fromLTRB(-32, -10, 95, 10), 'taser': Rect.fromLTRB(-4, -7, 39, 20.5),
    };
    b = bounds[w.gun]!; draw = () => drawGun(c, w.gun!, phase: 0.4);
  } else {
    switch (w.type) {
      case 'grab':
      case 'melee':
        final kind = w.type == 'grab' ? 'grab' : (w.icon ?? 'hand');
        b = kind == 'grab' ? const Rect.fromLTRB(-26, -56, 27, 23) : kind == 'pan' ? const Rect.fromLTRB(-23, -23, 23, 48) : kind == 'hand' ? const Rect.fromLTRB(-19, -35, 23, 23) : const Rect.fromLTRB(-23, -51, 23, 49);
        rot = kind == 'hand' || kind == 'grab' ? 0 : 0.75;
        draw = () => drawMelee(c, kind);
      case 'bomb':
        final small = w.id == 'cracker';
        b = small ? const Rect.fromLTRB(-6, -22, 12, 14) : const Rect.fromLTRB(-15, -26, 15, 15);
        rot = small ? 0.35 : 0;
        draw = () {
          _drawBombShape(c, small);
          final fy = small ? -13.0 : -17.0;
          c.drawPath(Path()..moveTo(1, fy)..quadraticBezierTo(8, fy - 9, 4, fy - 13), _line(const Color(0xFFCFC6A8), 1.6));
          c.drawCircle(Offset(4, fy - 14), 2.5, _fill(pSun));
        };
      case 'drop':
        b = const Rect.fromLTRB(-33, -18, 33, 18); draw = () => _drawAnvilShape(c);
      case 'grenade':
        b = const Rect.fromLTRB(-7, -11, 7, 7); draw = () => _drawGrenadeShape(c);
      case 'missile':
        b = const Rect.fromLTRB(-20, -8, 20, 8); rot = -0.6; draw = () => _drawMissileShape(c, false);
      default: // nuke
        b = const Rect.fromLTRB(-24, -14, 24, 14); rot = -0.6; draw = () => _drawMissileShape(c, true);
    }
  }
  // Size of the rotated drawing, then scale it into the box.
  final cs = cos(rot).abs(), sn = sin(rot).abs(), bw = b.width * cs + b.height * sn, bh = b.width * sn + b.height * cs;
  final k = min(size.width * 0.86 / bw, size.height * 0.86 / bh);
  c.save();
  c.translate(size.width / 2, size.height / 2);
  c.scale(k);
  c.rotate(rot);
  c.translate(-b.center.dx, -b.center.dy);
  draw();
  c.restore();
}

/// Paints one weapon icon as a widget.
class WeaponIcon extends CustomPainter {
  final WeaponCfg w;
  WeaponIcon(this.w);
  @override
  void paint(Canvas canvas, Size size) => paintWeaponIcon(canvas, w, size);
  @override
  bool shouldRepaint(covariant WeaponIcon old) => old.w.id != w.id;
}

/// Little flat portrait of a dummy for the shop: shirt, head, hair.
class CharAvatar extends CustomPainter {
  final CharacterCfg ch;
  CharAvatar(this.ch);
  @override
  void paint(Canvas c, Size s) {
    final l = ch.look, w = s.width, h = s.height, r = w * 0.24;
    final cx = w / 2, hy = h * 0.42;
    c.drawRRect(RRect.fromRectAndCorners(Rect.fromLTWH(cx - w * 0.34, hy + r * 0.9, w * 0.68, h - hy - r * 0.9), topLeft: Radius.circular(w * 0.3), topRight: Radius.circular(w * 0.3)), _fill(l.shirt));
    c.drawCircle(Offset(cx, hy), r, _fill(l.skin));
    final hair = Path()..addArc(Rect.fromCircle(center: Offset(cx, hy), radius: r * 1.04), pi * 1.05, pi * 0.9)..close();
    c.drawPath(hair, _fill(l.hair));
    if (l.f) {
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(cx - r * 1.1, hy - r * 0.4, r * 0.45, r * 1.5), Radius.circular(r * 0.2)), _fill(l.hair));
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(cx + r * 0.65, hy - r * 0.4, r * 0.45, r * 1.5), Radius.circular(r * 0.2)), _fill(l.hair));
    }
    c.drawCircle(Offset(cx - r * 0.38, hy + r * 0.1), r * 0.11, _fill(pInk));
    c.drawCircle(Offset(cx + r * 0.38, hy + r * 0.1), r * 0.11, _fill(pInk));
    c.drawArc(Rect.fromCircle(center: Offset(cx, hy + r * 0.3), radius: r * 0.28), 0.3, pi - 0.6, false, _line(pInk, r * 0.09));
  }
  @override
  bool shouldRepaint(covariant CharAvatar old) => old.ch.id != ch.id;
}

/// A tiny wall-and-floor swatch of an arena's colours.
class ArenaSwatch extends CustomPainter {
  final String id;
  ArenaSwatch(this.id);
  @override
  void paint(Canvas c, Size s) {
    final t = _theme(id), rr = RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(s.width * 0.22));
    c.save();
    c.clipRRect(rr);
    c.drawRect(Offset.zero & s, _fill(t.wall));
    c.drawRect(Rect.fromLTWH(0, s.height * 0.66, s.width, s.height * 0.34), _fill(t.floor));
    c.drawRect(Rect.fromLTWH(0, s.height * 0.66, s.width, 2), _fill(t.floorEdge));
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(s.width * 0.18, s.height * 0.2, s.width * 0.3, s.height * 0.28), const Radius.circular(3)), _fill(t.wallHi));
    c.restore();
  }
  @override
  bool shouldRepaint(covariant ArenaSwatch old) => old.id != id;
}

class GamePainter extends CustomPainter {
  final DummyGame g;
  String _bgFor = '';
  ui.Picture? _bg;
  /// Text size multiplier, so speech and popups stay readable when the stage is drawn small (phones in portrait).
  double ts = 1;
  /// Screen insets (notch, rounded corners) the HUD keeps clear of; the arena itself is drawn edge to edge.
  EdgeInsets safe = EdgeInsets.zero;
  GamePainter(this.g) : super(repaint: g.repaint);

  @override
  bool shouldRepaint(covariant CustomPainter old) => true;

  @override
  void paint(Canvas c, Size size) {
    // One uniform scale: the stage is vw wide; a tall view shows extra room above it (g.viewTop < 0).
    // The camera shows camW of the stage's width, panned to camX, so the dummy is drawn large on phones.
    final k = size.width / g.camW, top = g.viewTop, hk = k.clamp(0.9, 1.1), hw = size.width / hk, hh = size.height / hk;
    final sl = safe.left / hk, st = safe.top / hk, sr = safe.right / hk, sb = safe.bottom / hk;
    ts = max(1.0, 0.9 / k);
    g.walletAt = Offset(g.camX + (26 + sl + 10) * hk / k, top + (24 + st + 10) * hk / k);
    c.save();
    c.clipRect(Offset.zero & size);
    c.scale(k);
    c.translate(-g.camX, -top);
    if (g.shake > 0) c.translate((rnd() - 0.5) * g.shake, (rnd() - 0.5) * g.shake);
    final bgKey = '${g.inv.sa}/${skin.id}';
    if (_bgFor != bgKey || _bg == null) { _bg?.dispose(); _bg = _renderBg(g.inv.sa); _bgFor = bgKey; }
    if (top < 0) _upperRoom(c, g.inv.sa, top - 30);
    c.drawPicture(_bg!);
    for (final n in g.nukes.live) _drawNuke(c, n);
    _scenery(c);
    _heldWeapon(c);
    for (final a in g.anvils.live) _anvil(c, a);
    for (final b in g.grenades.live) _grenade(c, b);
    for (final b in g.bombs.live) _bomb(c, b);
    _dummy(c);
    _marks(c);
    for (final p in g.props.live) _meleeProp(c, p);
    for (final m in g.missilesP.live) _missile(c, m);
    _bullets(c);
    _particles(c);
    for (final k in g.coins.live) _coin(c, k);
    for (final p in g.popups.live) {
      final a = p.life / (p.max * 0.5), dark = p.col.computeLuminance() < 0.25;
      _text(c, p.text, Offset(p.x, p.y), size: p.size * ts, color: _a(p.col, a), outline: _a(dark ? Colors.white : pInk, a * 0.9));
    }
    _bubble(c);
    c.restore();
    c.save();
    c.scale(hk);
    c.translate(sl + 10, st + 10);
    _hud(c, hw - sl - sr - 20, hh - st - sb - 20, (floorY - 178 - top) * k / hk - st - 10);
    c.restore();
    if (g.rageT > 0) {
      // Rage mode: a pulsing red edge around the arena.
      final pulse = 0.55 + 0.45 * sin(g.t * 12);
      c.drawRect(Offset.zero & size, Paint()..shader = ui.Gradient.radial(size.center(Offset.zero), size.longestSide * 0.62, [const Color(0x00FF2020), _a(const Color(0xFFFF1E1E), 0.6 * pulse)], const [0.45, 1.0]));
      c.drawRect((Offset.zero & size).deflate(3), _line(_a(const Color(0xFFFF1E1E), 0.85 * pulse), 6));
    }
    if (g.flash > 0) c.drawRect(Offset.zero & size, _fill(_a(Colors.white, g.flash)));
  }

  // ------------------------------------------------------------------ dummy (flat shapes, soft outlines)
  /// Hit flash: parts blink toward white for a moment after a hit.
  Color _hit(Color c) => g.painT > 0.3 ? Color.lerp(c, Colors.white, ((g.painT - 0.3) * 1.5).clamp(0.0, 0.45))! : c;

  void _limb(Canvas c, Body b, double w, double h, Color col) {
    final p = px(b), f = _hit(col);
    c.save(); c.translate(p.dx, p.dy); c.rotate(b.angle);
    final r = _rr(-w / 2, -h / 2, w, h, min(w / 2, 7));
    c.drawRRect(r, _fill(f));
    c.drawRRect(r, _edge(col, 1.2));
    c.restore();
  }
  void _hand(Canvas c, Body b, Color skin) {
    final p = px(b);
    c.save(); c.translate(p.dx, p.dy); c.rotate(b.angle);
    c.drawCircle(const Offset(0, 17), 6, _fill(_hit(skin)));
    c.drawCircle(const Offset(0, 17), 6, _edge(skin, 1.1));
    c.restore();
  }
  void _shoe(Canvas c, Body b, double dir) {
    final p = px(b);
    c.save(); c.translate(p.dx, p.dy); c.rotate(b.angle);
    c.drawRRect(_rr(dir > 0 ? -6 : -10, 13, 16, 10, 5), _fill(pInkSoft));
    c.drawRRect(_rr(dir > 0 ? -6 : -10, 20.5, 16, 3, 1.5), _fill(pCream));
    c.restore();
  }

  void _dummy(Canvas c) {
    final P = g.dummy.parts, d = g.dummy, L = d.char.look, st = g.cur.name, skin = L.skin, sl = L.sleeve ?? skin;
    final frac = d.max > 0 ? d.hp / d.max : 1.0;
    if (d.blink > 0 && (g.t * 14).floor() % 2 == 1) return;
    final low = [P['shL']!, P['shR']!, P['torso']!].map((b) => b.position.y * ppm).reduce(max), air = ((floorY - low) / 220).clamp(0.0, 1.0);
    final tp = px(P['torso']!);
    c.drawOval(Rect.fromCenter(center: Offset(tp.dx, floorY + 6), width: (44 - air * 22) * 2, height: 12), _fill(_a(pInk, 0.16 * (1 - air))));
    _limb(c, P['uaL']!, 13, 34, sl); _limb(c, P['faL']!, 11, 32, skin); _hand(c, P['faL']!, skin);
    _limb(c, P['thL']!, 16, 38, L.pants); _limb(c, P['shL']!, 13, 38, L.pants); _shoe(c, P['shL']!, -1);
    _limb(c, P['thR']!, 16, 38, L.pants); _limb(c, P['shR']!, 13, 38, L.pants); _shoe(c, P['shR']!, 1);
    _limb(c, P['torso']!, 34, 54, L.shirt);
    final tb = P['torso']!;
    c.save(); c.translate(tp.dx, tp.dy); c.rotate(tb.angle);
    if (L.skirt != null) {
      final sk = Path()..moveTo(-17, 8)..lineTo(17, 8)..lineTo(25, 38)..lineTo(-25, 38)..close();
      c.drawPath(sk, _fill(_hit(L.skirt!))); c.drawPath(sk, _edge(L.skirt!));
    } else {
      c.drawRect(const Rect.fromLTWH(-16.5, 21, 33, 6), _fill(pInkSoft));
      c.drawRRect(_rr(-3.5, 21, 7, 6, 1.5), _fill(pSun));
    }
    c.drawPath(Path()..moveTo(-9, -27)..lineTo(0, -15)..lineTo(9, -27)..close(), _fill(shade(L.shirt, 0.35)));
    if (L.acc == 'tie') {
      c.drawPath(Path()..moveTo(-3, -22)..lineTo(3, -22)..lineTo(5, 10)..lineTo(0, 15)..lineTo(-5, 10)..close(), _fill(pCoral));
    } else if (L.sleeve != null && L.skirt == null) {
      for (final y in [-12.0, -2.0, 8.0]) c.drawCircle(Offset(0, y), 1.3, _fill(shade(L.shirt, -0.35)));
    }
    if (frac < 0.35) c.drawPath(Path()..moveTo(-17, -2)..lineTo(-9, 2)..lineTo(-13, 6)..lineTo(-5, 11)..lineTo(-11, 15)..lineTo(-16, 13)..close(), _fill(skin));
    c.restore();
    _limb(c, P['uaR']!, 13, 34, sl); _limb(c, P['faR']!, 11, 32, skin); _hand(c, P['faR']!, skin);
    _head(c, P['head']!, L, st, skin, frac);
    if (st == 'dead') {
      final hp = px(P['head']!);
      for (var i = 0; i < 3; i++) {
        final a = g.t * 4 + i * 2.1;
        _star(c, Offset(hp.dx + cos(a) * 24, hp.dy - 26 + sin(a) * 6), 4, pSun);
      }
    }
    if (st == 'stunned') {
      final pl = d.list, p = _line(_a(pSky, 0.9), 1.6);
      for (var i = 0; i < 3; i++) {
        final a = px(pl[(rnd() * pl.length).floor()]), b = px(pl[(rnd() * pl.length).floor()]);
        final path = Path()..moveTo(a.dx, a.dy);
        for (var k = 1; k <= 4; k++) path.lineTo(a.dx + (b.dx - a.dx) * k / 4 + (rnd() - 0.5) * 8, a.dy + (b.dy - a.dy) * k / 4 + (rnd() - 0.5) * 8);
        c.drawPath(path, p);
      }
    }
  }

  /// Bruises, bandages and plasters that pile up on the dummy until it revives.
  void _marks(Canvas c) {
    if (g.dummy.blink > 0 && (g.t * 14).floor() % 2 == 1) return;
    for (final m in g.marks) {
      final b = g.dummy.parts[m.part];
      if (b == null) continue;
      final p = px(b);
      c.save(); c.translate(p.dx, p.dy); c.rotate(b.angle); c.translate(m.x, m.y); c.rotate(m.rot);
      switch (m.kind) {
        case 0:
          c.drawOval(Rect.fromCenter(center: Offset.zero, width: 10, height: 7.5), _fill(_a(const Color(0xFF7B4FA0), 0.42)));
          c.drawOval(Rect.fromCenter(center: const Offset(0.5, 0.3), width: 5.5, height: 4), _fill(_a(const Color(0xFF4A2466), 0.35)));
        case 1:
          final r = _rr(-8, -3, 16, 6, 2);
          c.drawRRect(r, _fill(const Color(0xFFF7F3EA))); c.drawRRect(r, _edge(const Color(0xFFF7F3EA), 0.9));
          for (final x in [-4.0, 0.0, 4.0]) c.drawLine(Offset(x, -2.5), Offset(x, 2.5), _line(const Color(0x22000000), 0.8));
          c.drawCircle(const Offset(1, 0), 1.6, _fill(_a(const Color(0xFFE0524A), 0.55)));
        default:
          for (final a in [0.785, -0.785]) { c.save(); c.rotate(a); final r = _rr(-7, -2.2, 14, 4.4, 1.6); c.drawRRect(r, _fill(const Color(0xFFF0C9A0))); c.drawRRect(r, _edge(const Color(0xFFF0C9A0), 0.8)); c.restore(); }
      }
      c.restore();
    }
  }

  void _star(Canvas c, Offset o, double r, Color col) {
    final p = Path();
    for (var i = 0; i < 10; i++) {
      final a = -pi / 2 + i * pi / 5, rr = i.isEven ? r : r * 0.45;
      i == 0 ? p.moveTo(o.dx + cos(a) * rr, o.dy + sin(a) * rr) : p.lineTo(o.dx + cos(a) * rr, o.dy + sin(a) * rr);
    }
    c.drawPath(p..close(), _fill(col));
  }

  void _head(Canvas c, Body h, Look L, String st, Color skin, double frac) {
    final hp = px(h);
    c.save(); c.translate(hp.dx, hp.dy); c.rotate(h.angle);
    final hair = _fill(L.hair), hairLn = _edge(L.hair, 1.1);
    if (L.hairStyle == 'long') { final r = Rect.fromCenter(center: const Offset(0, 8), width: 40, height: 52); c.drawOval(r, hair); c.drawOval(r, hairLn); }
    if (L.hairStyle == 'pony') {
      c.save(); c.translate(-20, 8); c.rotate(0.35);
      final r = Rect.fromCenter(center: Offset.zero, width: 14, height: 30);
      c.drawOval(r, hair); c.drawOval(r, hairLn); c.restore();
    }
    for (final ex in [-16.5, 16.5]) c.drawOval(Rect.fromCenter(center: Offset(ex, 2), width: 7.2, height: 10), _fill(shade(skin, -0.1)));
    c.drawCircle(Offset.zero, 17, _fill(_hit(skin)));
    c.drawCircle(Offset.zero, 17, _edge(skin, 1.2));
    final img = g.face;
    if (img != null) {
      // A photo face: cropped to a circle, flushing red when hurt, with the same bruises and plasters as the drawn face.
      final sq = min(img.width, img.height).toDouble(), dst = Rect.fromCircle(center: Offset.zero, radius: 16.2);
      c.save();
      c.clipPath(Path()..addOval(dst));
      c.drawImageRect(img, Rect.fromCenter(center: Offset(img.width / 2, img.height / 2), width: sq, height: sq), dst, Paint()..filterQuality = FilterQuality.medium);
      if (g.painT > 0.2) c.drawCircle(Offset.zero, 17, _fill(_a(const Color(0xFFFF3030), (g.painT - 0.2) * 0.6)));
      if (frac < 0.8) c.drawOval(Rect.fromCenter(center: const Offset(8, 5), width: 10, height: 7), _fill(_a(const Color(0xFF7B4FA0), 0.4)));
      if (frac < 0.45) c.drawOval(Rect.fromCenter(center: const Offset(-6, -1), width: 12.4, height: 10.4), _fill(_a(const Color(0xFF5A2E7A), 0.45)));
      c.restore();
      c.drawCircle(Offset.zero, 17, _line(skinNotifier.value.outline ?? const Color(0xFFFFFFFF), skinNotifier.value.bold ? 2.6 : 1.6));
      if (st == 'dead') for (final ex in [-6.0, 6.0]) c.drawPath(Path()..moveTo(ex - 3.5, -4.5)..lineTo(ex + 3.5, 2.5)..moveTo(ex + 3.5, -4.5)..lineTo(ex - 3.5, 2.5), _line(pInk, 2.2));
      if (frac < 0.6) { c.save(); c.translate(8, 6); c.rotate(-0.6); c.drawRRect(_rr(-6, -2.4, 12, 4.8, 1.5), _fill(const Color(0xFFF0C9A0))); c.restore(); }
      c.restore();
      return;
    }
    for (final ex in [-9.0, 9.0]) c.drawOval(Rect.fromCenter(center: Offset(ex, 5), width: 7, height: 4.4), _fill(_a(pCoral, L.f ? 0.35 : 0.18)));
    c.drawArc(Rect.fromCircle(center: const Offset(0, -1), radius: 17), pi * 1.05, pi * 0.9, true, hair);
    if (L.hairStyle == 'bun') { c.drawCircle(const Offset(0, -21), 7, hair); c.drawCircle(const Offset(0, -21), 7, hairLn); }
    if (L.acc == 'bow') {
      c.drawPath(Path()..moveTo(9, -16)..lineTo(21, -23)..lineTo(21, -9)..close()..moveTo(9, -16)..lineTo(-3, -23)..lineTo(-3, -9)..close(), _fill(pCoral));
    }
    if (L.acc == 'cap') { c.drawArc(Rect.fromCircle(center: const Offset(0, -3), radius: 17), pi, pi, true, _fill(pCoral)); c.drawRRect(_rr(2, -5, 22, 5, 2.5), _fill(pCoral)); }
    if (L.acc == 'headband') c.drawRRect(_rr(-17, -9, 34, 5, 2), _fill(pCream));
    const ey = -1.0;
    final pain = g.painT > 0 && st != 'dead' && st != 'stunned';
    if (frac < 0.8) c.drawOval(Rect.fromCenter(center: const Offset(9, 6), width: 9, height: 6), _fill(_a(pLilac, 0.55)));
    if (frac < 0.45) c.drawOval(Rect.fromCenter(center: const Offset(-6, ey), width: 12.4, height: 10.4), _fill(_a(const Color(0xFF8C6BB1), 0.5)));
    final ink = _line(pInk, 1.5);
    if (st == 'dead') {
      for (final ex in [-6.0, 6.0]) c.drawPath(Path()..moveTo(ex - 3, ey - 3)..lineTo(ex + 3, ey + 3)..moveTo(ex + 3, ey - 3)..lineTo(ex - 3, ey + 3), ink);
    } else if (st == 'stunned') {
      for (final ex in [-6.0, 6.0]) { c.drawOval(Rect.fromCenter(center: Offset(ex, ey), width: 8, height: 6.8), _fill(Colors.white)); c.drawOval(Rect.fromCenter(center: Offset(ex, ey), width: 8, height: 6.8), ink); c.drawCircle(Offset(ex + (rnd() - 0.5) * 1.5, ey), 1, _fill(pInk)); }
    } else if (pain || st == 'ragdolling') {
      final p = Path();
      for (final sg in [-1.0, 1.0]) { p..moveTo(9 * sg, ey - 2.5)..lineTo(4 * sg, ey)..lineTo(9 * sg, ey + 2.5); }
      c.drawPath(p, ink);
    } else if (g.dummy.blinking > 0) {
      final p = Path();
      for (final ex in [-6.0, 6.0]) { p..moveTo(ex - 3.6, ey)..quadraticBezierTo(ex, ey + 1.6, ex + 3.6, ey); }
      c.drawPath(p, ink);
    } else {
      // Simple dot eyes that follow your finger.
      final dx = g.aim.dx - hp.dx, dy = g.aim.dy - hp.dy, ca = cos(-h.angle), sa = sin(-h.angle);
      final rx = dx * ca - dy * sa, ry = dx * sa + dy * ca, l = max(sqrt(rx * rx + ry * ry), 0.001), lx = rx / l * 1.1, ly = ry / l * 0.8;
      for (final ex in [-6.0, 6.0]) {
        c.drawCircle(Offset(ex + lx, ey + ly), 2.3, _fill(pInk));
        c.drawCircle(Offset(ex + lx - 0.7, ey + ly - 0.8), 0.7, _fill(Colors.white));
      }
      if (L.f) c.drawPath(Path()..moveTo(-9, ey - 2)..lineTo(-10.5, ey - 4)..moveTo(9, ey - 2)..lineTo(10.5, ey - 4), _line(pInk, 1.2));
    }
    if (st != 'dead') {
      final b = Path();
      if (pain || st == 'stunned') { b..moveTo(-10, ey - 5)..lineTo(-3, ey - 7.5)..moveTo(3, ey - 7.5)..lineTo(10, ey - 5); }
      else { b..moveTo(-10, ey - 5.5)..quadraticBezierTo(-6.5, ey - 7.5, -3, ey - 6)..moveTo(3, ey - 6)..quadraticBezierTo(6.5, ey - 7.5, 10, ey - 5.5); }
      c.drawPath(b, _line(shade(L.hair, -0.2), 1.6));
    }
    if (L.acc == 'shades') { c.drawRRect(_rr(-12, ey - 4, 10, 7, 3), _fill(pInk)); c.drawRRect(_rr(2, ey - 4, 10, 7, 3), _fill(pInk)); c.drawRect(const Rect.fromLTWH(-2, ey - 2, 4, 1.5), _fill(pInk)); }
    if (L.acc == 'glasses') c.drawPath(Path()..addOval(Rect.fromCircle(center: const Offset(-6, ey), radius: 5))..addOval(Rect.fromCircle(center: const Offset(6, ey), radius: 5))..moveTo(-1, ey)..lineTo(1, ey), _line(pInk, 1.3));
    final mouth = _line(L.f ? const Color(0xFFD9506A) : pInk, 1.6);
    if (st == 'dead' || st == 'ragdolling') { c.drawOval(Rect.fromCenter(center: const Offset(0, 8.5), width: 6, height: 7), _fill(const Color(0xFF6B3A4A))); }
    else if (st == 'stunned') { final p = Path()..moveTo(-5, 8); for (var i = 1; i <= 5; i++) p.lineTo(-5 + i * 2.0, 8 + (i % 2 == 1 ? -1.5 : 1.5)); c.drawPath(p, mouth); }
    else if (pain) { c.drawRRect(_rr(-5, 6, 10, 4.5, 2.2), _fill(Colors.white)); c.drawRRect(_rr(-5, 6, 10, 4.5, 2.2), _line(pInk, 1)); }
    else c.drawArc(Rect.fromCenter(center: const Offset(0, 6), width: 8, height: 7), 0.3, pi - 0.6, false, mouth);
    if (frac < 0.6) { c.save(); c.translate(8, 6); c.rotate(-0.6); c.drawRRect(_rr(-5, -2, 10, 4, 1.5), _fill(const Color(0xFFFFE3C2))); c.restore(); }
    c.restore();
  }

  // ------------------------------------------------------------------ held weapon and melee props
  void _heldWeapon(Canvas c) {
    final w = g.weapon;
    if (w is GrabStrategy) {
      final b = g.grabBody;
      if (b == null) return;
      final a = px(b) + Offset(g.grabLocal.x * ppm, g.grabLocal.y * ppm);
      c.drawLine(a, g.aim, _line(_a(pInk, 0.35), 2));
      c.drawCircle(g.aim, 8, _fill(Colors.white));
      c.drawCircle(g.aim, 8, _line(pCoral, 2));
      return;
    }
    if (w is! GunStrategy) return;
    final a = w.anchor, ang = w.aimAngle, k = w.kick * w.m.kick, flip = ang.abs() > pi / 2;
    final mx = a.dx + cos(ang) * w.m.len, my = a.dy + sin(ang) * w.m.len;
    if (w.cfg.gun == 'sniper') {
      c.drawLine(Offset(mx, my), w.target, _line(_a(pCoral, 0.55), 1.2));
      c.drawCircle(w.target, 3, _fill(pCoral));
    }
    if (w.cfg.type == 'taser' && g.cur is StunS && (g.cur as StunS).part != null) {
      final t = px((g.cur as StunS).part!);
      for (final o in [-3.0, 3.0]) c.drawPath(Path()..moveTo(mx, my + o * 0.3)..quadraticBezierTo((mx + t.dx) / 2, max(my, t.dy) + 18, t.dx + o, t.dy + o), _line(_a(pSlate, 0.7), 0.9));
    }
    c.save();
    c.translate(a.dx - cos(ang) * k, a.dy - sin(ang) * k);
    c.rotate(ang + (flip ? 1 : -1) * w.kick * 0.05 * w.m.kick / 4);
    if (flip) c.scale(1, -1);
    drawGun(c, w.cfg.gun ?? '', pump: w.pump, phase: w.phase);
    drawGunHands(c, w.cfg.gun ?? '', pump: w.pump);
    if (w.flash > 0 && w.cfg.type != 'taser') {
      final x = w.m.len - 6, big = (w.cfg.gun == 'shotgun' || w.cfg.gun == 'sniper') ? 1.5 : 1.0;
      _star(c, Offset(x + 10, 0), 13 * big, pSun);
      _star(c, Offset(x + 10, 0), 7 * big, Colors.white);
    }
    c.restore();
  }

  void _meleeProp(Canvas c, MeleeProp pr) {
    c.save(); c.translate(pr.x, pr.y); c.rotate(pr.rot); c.scale(pr.dir, 1);
    drawMelee(c, pr.kind);
    c.restore();
  }

  // ------------------------------------------------------------------ ordnance and objects
  void _anvil(Canvas c, Body a) {
    final p = px(a);
    c.save(); c.translate(p.dx, p.dy); c.rotate(a.angle); _drawAnvilShape(c); c.restore();
  }
  void _grenade(Canvas c, Body b) {
    final p = px(b);
    c.save(); c.translate(p.dx, p.dy); c.rotate(b.angle); _drawGrenadeShape(c); c.restore();
  }
  void _bomb(Canvas c, Bomb b) {
    final small = b.cfg?.id == 'cracker';
    c.save(); c.translate(b.x, b.y); _drawBombShape(c, small); c.restore();
    final fy = b.y - (small ? 13 : 17);
    c.drawPath(Path()..moveTo(b.x + 1, fy)..quadraticBezierTo(b.x + 8, fy - 9, b.x + 4, fy - 13), _line(const Color(0xFFCFC6A8), 1.6));
    final f = 3 + rnd() * 2.5;
    _star(c, Offset(b.x + 4, fy - 14), f + 2, pSun);
    _star(c, Offset(b.x + 4, fy - 14), f * 0.5, Colors.white);
  }
  void _missile(Canvas c, Missile m) {
    final big = m.kind == 'nuke', L = big ? 46.0 : 38.0, W = big ? 9.0 : 5.0;
    c.save(); c.translate(m.x, m.y); c.rotate(m.ang);
    final flame = Path()..moveTo(-L / 2, -W * 0.7)..lineTo(-L / 2 - 16 - rnd() * 8, 0)..lineTo(-L / 2, W * 0.7)..close();
    c.drawPath(flame, _fill(pSun));
    c.drawPath(Path()..moveTo(-L / 2, -W * 0.35)..lineTo(-L / 2 - 8 - rnd() * 4, 0)..lineTo(-L / 2, W * 0.35)..close(), _fill(Colors.white));
    _drawMissileShape(c, big);
    c.restore();
  }
  void _bullets(Canvas c) {
    for (final b in g.bullets.live) {
      final l = max(sqrt(b.vx * b.vx + b.vy * b.vy), 1), tx = b.x - b.vx / l * 14, ty = b.y - b.vy / l * 14;
      c.drawLine(Offset(tx, ty), Offset(b.x, b.y), Paint()..strokeWidth = 2.4..strokeCap = StrokeCap.round..shader = ui.Gradient.linear(Offset(tx, ty), Offset(b.x, b.y), [_a(pSun, 0), pSun]));
    }
  }
  void _coin(Canvas c, CoinFx k) {
    if (k.t < 0) return;
    final w = 7 * cos(g.t * 9 + k.x).abs() + 2;
    c.drawOval(Rect.fromCenter(center: Offset(k.x, k.y), width: (w + 1.4) * 2, height: 16), _fill(const Color(0xFFE5A92E)));
    c.drawOval(Rect.fromCenter(center: Offset(k.x, k.y), width: w * 2, height: 13), _fill(pSun));
  }

  void _particles(Canvas c) {
    for (final p in g.particles.live) {
      final a = (p.life / p.max).clamp(0.0, 1.0);
      switch (p.kind) {
        case 'spark':
          c.drawLine(Offset(p.x, p.y), Offset(p.x - p.vx * 0.03, p.y - p.vy * 0.03), _line(_a(p.col, a), 1.8)); break;
        case 'shell':
          c.save(); c.translate(p.x, p.y); c.rotate(p.rot); c.drawRect(const Rect.fromLTWH(-2.5, -1, 5, 2), _fill(_a(p.col, a))); c.restore(); break;
        case 'smoke':
          c.drawCircle(Offset(p.x, p.y), p.s * (1 + (1 - a) * 2.2), _fill(Color.fromRGBO(160, 150, 175, a * 0.4))); break;
        case 'fire':
          final r = p.s * (0.8 + (1 - a) * 1.2);
          c.drawCircle(Offset(p.x, p.y), r, _fill(Color.lerp(const Color(0xFFFFE9A8), pCoral, 1 - a)!.withValues(alpha: a * 0.85))); break;
        case 'ring':
          c.drawCircle(Offset(p.x, p.y), p.s * (1 - a * 0.9), _line(_a(Colors.white, a), 5 * a)); break;
        case 'chunk':
          // A tumbling shard of a smashed object.
          c.save(); c.translate(p.x, p.y); c.rotate(p.rot);
          final sh = Path()..moveTo(-p.s / 2, -p.s / 3)..lineTo(p.s / 2, -p.s / 2)..lineTo(p.s / 3, p.s / 2)..lineTo(-p.s / 2.5, p.s / 3)..close();
          c.drawPath(sh, _fill(_a(p.col, min(1.0, a * 3))));
          c.drawPath(sh, _edge(p.col, 1));
          c.restore(); break;
        case 'confetti':
          c.save(); c.translate(p.x, p.y); c.rotate(p.rot);
          c.drawRRect(_rr(-p.s / 2, -p.s / 4, p.s, p.s / 2 * (0.4 + 0.6 * cos(p.rot * 2).abs()), 1), _fill(_a(p.col, min(1.0, a * 2))));
          c.restore(); break;
        default:
          c.drawCircle(Offset(p.x, p.y), p.s / 2, _fill(_a(p.col, a)));
      }
    }
  }

  // ------------------------------------------------------------------ nuke and mushroom cloud
  void _puff(Canvas c, double x, double y, double r, double hot, double a) {
    c.drawCircle(Offset(x, y), r, _fill(Color.lerp(const Color(0xFFB9A9B8), const Color(0xFFFFB38A), hot * 0.8)!.withValues(alpha: 0.9 * a)));
    if (hot > 0.3) c.drawCircle(Offset(x - r * 0.2, y - r * 0.25), r * 0.45, _fill(_a(const Color(0xFFFFE9A8), (hot - 0.3) * a)));
  }
  void _drawNuke(Canvas c, Nuke n) {
    final t = n.t, gx = n.x, gy = floorY.toDouble(), fade = 1 - ((t - 6) / 2.2).clamp(0.0, 1.0);
    if (fade <= 0) return;
    double e(double v) => 1 - pow(1 - v.clamp(0.0, 1.0), 3).toDouble();
    final sh = 270 * e(t / 3.2), sw = 20 + 26 * e(t / 3), capW = 34 + 135 * e(t / 3.6), capH = 20 + 64 * e(t / 3.6), capY = gy - sh - capH * 0.3, heat = (1 - t / 5.5).clamp(0.0, 1.0);
    final R = 40 + 900 * t, sa = (1 - (t / 1.4).clamp(0.0, 1.0)) * 0.8;
    if (sa > 0.01) {
      c.drawOval(Rect.fromCenter(center: Offset(gx, gy + 4), width: R * 2, height: R * 0.18), _line(Color.fromRGBO(255, 255, 255, sa), 4));
    }
    for (final p in n.puffs.where((p) => p.under)) {
      final ang = p.a - t * 0.04, r = (12 + 20 * p.s) * (0.4 + 0.6 * e(t / 3));
      _puff(c, gx + cos(ang) * capW * p.k, capY + sin(ang) * capH * p.k * 0.6 + capH * 0.25, r, heat * 0.7, fade);
    }
    for (final sp in n.stem) {
      final x = gx + sp.dx + sin(t * 1.5 + sp.y * 6) * 3, y = gy - sp.y * sh;
      _puff(c, x, y, sw * 0.5 * (0.8 + sp.s * 0.5) * (1 + (1 - sp.y) * 0.55), heat * (1 - sp.y * 0.35), fade);
    }
    for (final p in n.puffs.where((p) => !p.under)) {
      final ang = p.a + t * 0.04, r = (12 + 20 * p.s) * (0.4 + 0.6 * e(t / 3));
      _puff(c, gx + cos(ang) * capW * p.k, capY + sin(ang) * capH * p.k, r, heat, fade);
    }
    final fr = 24 + 96 * e(t / 1.3), fa = (1 - ((t - 1.0) / 3).clamp(0.0, 1.0)) * fade;
    if (fa > 0.01) {
      final ctr = Offset(gx, gy - fr * 0.4);
      c.drawCircle(ctr, fr, _rad(ctr, fr, [Color.fromRGBO(255, 252, 230, 0.95 * fa), Color.fromRGBO(255, 201, 77, 0.8 * fa), Color.fromRGBO(255, 122, 107, 0.0)], const [0, 0.55, 1]));
    }
  }

  // ------------------------------------------------------------------ speech bubble and HUD
  void _bubble(Canvas c) {
    if (g.bubbleLife <= 0 || g.bubbleText.isEmpty) return;
    final hp = px(g.dummy.parts['head']!), a = (g.bubbleLife / (g.bubbleMax * 0.25)).clamp(0.0, 1.0), grow = (1 - (g.bubbleMax - g.bubbleLife) / 0.12).clamp(0.0, 1.0);
    final fs = 12.5 * ts, mw = 160 * ts;
    final tp = TextPainter(text: TextSpan(text: g.bubbleText, style: TextStyle(fontSize: fs, fontWeight: FontWeight.w700, color: _a(skin.bubbleText, a), height: 1.2)), textDirection: TextDirection.ltr, maxLines: 3)..layout(maxWidth: mw);
    final w = tp.width + 20, h = tp.height + 14, x = (hp.dx - w / 2).clamp(g.camX + 6, max(g.camX + 6, g.camX + g.camW - w - 6)).toDouble(), y = max(g.viewTop + 50 * ts, hp.dy - 54 - h);
    c.save();
    // Pops in with a small overshoot.
    final sc = 1 + grow * 0.12;
    c.translate(hp.dx, y + h); c.scale(sc); c.translate(-hp.dx, -(y + h));
    final tail = Path()..moveTo(hp.dx - 7, y + h - 1)..lineTo(hp.dx, y + h + 9)..lineTo(hp.dx + 7, y + h - 1)..close();
    if (skin.bold) {
      c.drawRRect(_rr(x, y + 3, w, h, 14), _fill(_a(skin.ink, a)));
      c.drawRRect(_rr(x, y, w, h, 14), _line(_a(skin.ink, a), 4.5));
      c.drawPath(tail, _line(_a(skin.ink, a), 4.5));
    } else {
      c.drawRRect(_rr(x, y + 2.5, w, h, 14), _fill(_a(Colors.black, 0.25 * a)));
    }
    c.drawRRect(_rr(x, y, w, h, 14), _fill(_a(skin.bubble, a)));
    c.drawPath(tail, _fill(_a(skin.bubble, a)));
    c.drawRect(Rect.fromLTWH(hp.dx - 8, y + h - 3, 16, 3), _fill(_a(skin.bubble, a)));
    tp.paint(c, Offset(x + 10, y + 7));
    c.restore();
  }

  /// HUD in its own units: hw x hh is the visible view; hintY is where the first-time hint goes.
  void _hud(Canvas c, double hw, double hh, double hintY) {
    // Coin pill.
    final coinTp = TextPainter(text: TextSpan(text: '${g.shown.floor()}', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: skin.hudText)), textDirection: TextDirection.ltr)..layout();
    final coinPill = Rect.fromLTWH(10, 10, coinTp.width + 48, 28);
    _pill(c, coinPill, skin.hudPill);
    final pulse = 1 + g.walletPulse * 0.2;
    c.save(); c.translate(26, 24); c.scale(pulse);
    c.drawCircle(Offset.zero, 9.5, _fill(pSun)); c.drawCircle(Offset.zero, 9.5, _line(const Color(0xFFE5A92E), 1.6));
    c.drawCircle(Offset.zero, 4, _line(const Color(0xFFE5A92E), 1.6));
    c.restore();
    coinTp.paint(c, Offset(40, 24 - coinTp.height / 2));
    if (g.boostOn) {
      _pill(c, Rect.fromLTWH(10, 44, 66, 18), skin.accent, shadow: 0.08);
      _text(c, '2× COINS', const Offset(43, 53), size: 10.5, color: Colors.white);
    }
    // Name and health: a thin rounded bar, centred, stepping aside for a long coin count.
    final left = max(hw / 2 - min(200.0, hw * 0.4) / 2, coinPill.right + 14), bw = min(min(200.0, hw * 0.4), hw - 14 - left), bx = left;
    final frac = g.dummy.max > 0 ? g.dummy.hp / g.dummy.max : 0.0;
    _text(c, g.dummyName, Offset(bx + bw / 2, 14), size: 12, color: skin.hudText, outline: skin.bold ? Colors.white : Colors.black45, w: FontWeight.w900);
    _pill(c, Rect.fromLTWH(bx, 25, bw, 12), skin.hudPill, shadow: 0.08);
    if (frac > 0) c.drawRRect(_rr(bx + 2.5, 27.5, max(7, (bw - 5) * frac), 7, 3.5), _fill(frac > 0.35 ? skin.good : skin.accent));
    // Rage meter under the health bar: fills with damage, glows when ready, drains during rage mode.
    final rf = g.rageT > 0 ? g.rageT / DummyGame.rageSecs : g.rage, ready = g.rageReady;
    final rr = Rect.fromLTWH(bx + bw * 0.15, 41, bw * 0.7, 7);
    c.drawRRect(RRect.fromRectAndRadius(rr, const Radius.circular(4)), _fill(_a(Colors.black, 0.25)));
    if (rf > 0) {
      final glow = ready || g.rageT > 0 ? 0.75 + 0.25 * sin(g.t * 10) : 1.0;
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(rr.left, rr.top, max(rr.height, rr.width * rf), rr.height), const Radius.circular(4)), _fill(_a(Color.lerp(const Color(0xFFFF9A3C), const Color(0xFFFF2D2D), rf)!, glow)));
    }
    // Combo badge.
    if (g.combo >= 2) {
      final y = 74.0, s = 1 + g.comboPulse * 0.25;
      final tp = TextPainter(text: TextSpan(text: '×${g.combo}  COMBO', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 0.5)), textDirection: TextDirection.ltr)..layout();
      c.save(); c.translate(hw - 14 - (tp.width + 24) / 2, y); c.scale(s);
      _pill(c, Rect.fromCenter(center: Offset.zero, width: tp.width + 24, height: 28), skin.accent);
      tp.paint(c, Offset(-tp.width / 2, -tp.height / 2));
      c.restore();
    }
    // Ammo pill and reload bar.
    final w = g.weapon;
    if (w.cfg.mag > 0) {
      final reloading = w.reloadT > 0, label = reloading ? 'RELOADING' : '${w.ammo} / ${w.cfg.mag}';
      final tp = TextPainter(text: TextSpan(text: label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: reloading ? skin.accent : skin.hudText)), textDirection: TextDirection.ltr)..layout();
      final r = Rect.fromLTWH(hw / 2 - (tp.width + 20) / 2, 54, tp.width + 20, 24);
      _pill(c, r, skin.hudPill);
      tp.paint(c, Offset(r.left + 10, r.center.dy - tp.height / 2));
      if (reloading) {
        final f = 1 - w.reloadT / w.cfg.reload;
        c.drawRRect(_rr(r.left + 6, r.bottom - 5, (r.width - 12) * f, 3, 1.5), _fill(skin.accent));
      }
    }
    // Status toast along the bottom of the arena, fading out.
    if (g.messageT > 0 && g.message.isNotEmpty) {
      final a = (g.messageT / 0.4).clamp(0.0, 1.0), maxW = min(hw - 190, 420.0);
      final tp = TextPainter(text: TextSpan(text: g.message, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _a(skin.hudText, a))), textDirection: TextDirection.ltr, textAlign: TextAlign.center, maxLines: 2, ellipsis: '…')..layout(maxWidth: maxW);
      final w = tp.width + 26, h = tp.height + 12, r = Rect.fromLTWH(hw / 2 - w / 2, 86, w, h);
      if (a > 0.05) _pill(c, r, _a(skin.hudPill, a), radius: 14, shadow: 0.12 * a);
      tp.paint(c, Offset(r.left + 13, r.top + 6));
    }
    if (g.hits == 0 && g.messageT <= 0 && g.tut >= DummyGame.tutDone) _text(c, g.weapon is GrabStrategy ? 'Drag the dummy and let go to throw it' : 'Tap the dummy', Offset(hw / 2, hintY), size: 15, color: skin.dark ? Colors.white70 : Colors.white, outline: skin.dark ? null : _a(skin.ink, 0.85), w: FontWeight.w900);
  }

  // ------------------------------------------------------------------ scenery (flat, pastel)
  void _scenery(Canvas c) {
    for (final (anchor, body, off) in g.sceneryHangs) {
      final p = px(body), cs = cos(body.angle), sn = sin(body.angle);
      c.drawLine(anchor, Offset(p.dx + off.dx * cs - off.dy * sn, p.dy + off.dx * sn + off.dy * cs), _line(pSlate, 2));
    }
    for (final b in g.sceneryBodies) {
      final tag = b.userData as PropTag, T = sceneryTypes[tag.kind]!, p = px(b);
      if (tag.broken) continue;
      final wob = tag.wobble > 0 ? sin(tag.wobble * 70) * tag.wobble * 0.5 : 0.0;
      c.save(); c.translate(p.dx, p.dy); c.rotate(b.angle + wob);
      _prop(c, tag.kind, T);
      if (tag.maxHp > 0 && tag.hp < tag.maxHp * 0.75) _cracks(c, tag, T);
      if (tag.wobble > 0.1) { final w = max(T.w, T.r * 2), h = max(T.h, T.r * 2); c.drawRRect(_rr(-w / 2, -h / 2, w, h, 4), _fill(_a(Colors.white, (tag.wobble - 0.1) * 4))); }
      c.restore();
    }
  }
  void _flatBox(Canvas c, SceneryType T, Color col, [double r = 4]) {
    final rr = _rr(-T.w / 2, -T.h / 2, T.w, T.h, r);
    c.drawRRect(rr, _fill(col)); c.drawRRect(rr, _edge(col, 1.3));
  }
  /// Cracks that grow as an object takes damage. Seeded by kind so they don't flicker.
  void _cracks(Canvas c, PropTag tag, SceneryType T) {
    final w = max(T.w, T.r * 2), h = max(T.h, T.r * 2), rs = Random(tag.kind.hashCode), dmg = 1 - tag.hp / tag.maxHp;
    final ink = _line(_a(const Color(0xFF2D2A32), 0.65), 1.4);
    final n = dmg > 0.55 ? 3 : dmg > 0.3 ? 2 : 1;
    for (var k = 0; k < n; k++) {
      var x = (rs.nextDouble() - 0.5) * w * 0.5, y = -h / 2 + 1;
      final path = Path()..moveTo(x, y);
      for (var i = 0; i < 4; i++) { x += (rs.nextDouble() - 0.5) * w * 0.4; y += h * (0.12 + dmg * 0.14); path.lineTo(x.clamp(-w / 2 + 2, w / 2 - 2), min(y, h / 2 - 2)); }
      c.drawPath(path, ink);
    }
  }

  void _prop(Canvas c, String k, SceneryType T) {
    final w = T.w, h = T.h, r = T.r;
    switch (k) {
      case 'tnt':
        // A red crate of TNT with a fuse: blows up when smashed.
        const red = Color(0xFFE0453A);
        _flatBox(c, T, red, 3);
        c.drawRect(Rect.fromLTWH(-w / 2, -3, w, 6), _fill(const Color(0xFFFFF2D6)));
        _text(c, 'TNT', const Offset(0, 0.5), size: 7.5, color: red, w: FontWeight.w900);
        c.drawPath(Path()..moveTo(4, -h / 2)..quadraticBezierTo(8, -h / 2 - 8, 3, -h / 2 - 11), _line(const Color(0xFF6B6676), 1.6));
        if ((g.t * 6).floor().isEven) c.drawCircle(Offset(3, -h / 2 - 12), 2.2, _fill(pSun));
      case 'crate':
        const wood = Color(0xFFE8B985);
        _flatBox(c, T, wood);
        c.drawRRect(_rr(-w / 2 + 5, -h / 2 + 5, w - 10, h - 10, 2), _line(shade(wood, -0.15), 2));
        c.drawLine(Offset(-w / 2 + 6, h / 2 - 6), Offset(w / 2 - 6, -h / 2 + 6), _line(shade(wood, -0.15), 2));
      case 'barrel':
        const red = Color(0xFFFF8E7F);
        _flatBox(c, T, red, 6);
        for (final y in [-h / 2 + 8, h / 2 - 8]) c.drawRect(Rect.fromLTWH(-w / 2, y - 1.5, w, 3), _fill(shade(red, -0.2)));
        // Flammable warning: these explode.
        c.drawPath(Path()..moveTo(0, -6)..lineTo(6, 4)..lineTo(-6, 4)..close(), _fill(pSun));
        c.drawPath(Path()..moveTo(0, -6)..lineTo(6, 4)..lineTo(-6, 4)..close(), _line(pInk, 1));
        c.drawLine(const Offset(0, -2.5), const Offset(0, 1), _line(pInk, 1.3));
      case 'cone':
        const orange = Color(0xFFFFA463);
        final p = Path()..moveTo(-3, -h / 2)..lineTo(3, -h / 2)..lineTo(w / 2 - 2, h / 2 - 4)..lineTo(-w / 2 + 2, h / 2 - 4)..close();
        c.drawPath(p, _fill(orange)); c.drawPath(p, _edge(orange));
        c.drawRect(const Rect.fromLTWH(-6, -3, 12, 4), _fill(pCream)); c.drawRRect(_rr(-w / 2, h / 2 - 4, w, 4, 2), _fill(pSlate));
      case 'monitor':
        _flatBox(c, T, pSlate);
        c.drawRRect(_rr(-w / 2 + 4, -h / 2 + 4, w - 8, h - 12, 2), _fill(const Color(0xFFBFE3FF)));
        c.drawRRect(_rr(-w / 2 + 7, -h / 2 + 7, 10, 3, 1.5), _fill(_a(Colors.white, 0.7))); c.drawRect(Rect.fromLTWH(-4, h / 2 - 6, 8, 6), _fill(pInkSoft));
      case 'mug':
        c.drawArc(Rect.fromCircle(center: Offset(w / 2 + 1, 0), radius: 4), -1.3, 2.6, false, _line(pMist, 2));
        _flatBox(c, T, Colors.white, 3); c.drawRect(Rect.fromLTWH(-w / 2 + 2, -2, w - 4, 3), _fill(pCoral));
      case 'printer':
        c.drawRect(Rect.fromLTWH(-12, -h / 2 - 4, 24, 6), _fill(Colors.white));
        _flatBox(c, T, const Color(0xFFEDEAF2)); c.drawRRect(_rr(-w / 2 + 5, -h / 2 + 5, w - 10, 5, 2), _fill(pSlate)); c.drawCircle(Offset(w / 2 - 7, 6), 2, _fill(pMint));
      case 'cooler':
        _flatBox(c, T, const Color(0xFFF7F6FA)); c.drawRRect(_rr(-12, -h / 2 + 2, 24, 28, 9), _fill(const Color(0xFFBFE3FF))); c.drawRRect(_rr(-3, 4, 6, 6, 2), _fill(pSky));
      case 'dumbbell':
        c.drawRRect(_rr(-w / 2 + 6, -2, w - 12, 4, 2), _fill(pMist));
        for (final x in [-w / 2, w / 2 - 9]) { c.drawRRect(_rr(x, -h / 2, 9, h, 3), _fill(pSky)); c.drawRRect(_rr(x, -h / 2, 9, h, 3), _edge(pSky)); }
      case 'kettlebell':
        c.drawArc(Rect.fromCircle(center: Offset(0, -r + 2), radius: 6), pi, pi, false, _line(shade(pCoral, -0.2), 3));
        c.drawCircle(const Offset(0, 1), r - 1, _fill(pCoral)); c.drawCircle(const Offset(-3, -2), 3, _fill(_a(Colors.white, 0.3)));
      case 'medball':
        const brown = Color(0xFFC98F63);
        c.drawCircle(Offset.zero, r, _fill(brown)); c.drawCircle(Offset.zero, r, _edge(brown, 1.4));
        c.drawPath(Path()..moveTo(-r, 0)..lineTo(r, 0)..moveTo(0, -r)..quadraticBezierTo(6, 0, 0, r), _line(shade(brown, -0.3), 1.4));
      case 'bag':
        c.drawRRect(_rr(-w / 2, -h / 2, w, h, 16), _fill(pCoral)); c.drawRRect(_rr(-w / 2, -h / 2, w, h, 16), _edge(pCoral, 1.4));
        c.drawRect(Rect.fromLTWH(-w / 2, -h / 2 + 16, w, 6), _fill(pInkSoft)); c.drawRect(Rect.fromLTWH(-w / 2, h / 2 - 22, w, 6), _fill(pInkSoft));
      case 'brick':
        _flatBox(c, T, const Color(0xFFEFA088), 2.5);
      case 'bucket':
        c.drawArc(Rect.fromCircle(center: Offset(0, -h / 2), radius: w / 2 - 2), pi, pi, false, _line(pMist, 1.5));
        _flatBox(c, T, const Color(0xFFF7F6FA), 3); c.drawRect(Rect.fromLTWH(-w / 2 + 1, -2, w - 2, 8), _fill(pMint));
      case 'tire':
        c.drawCircle(Offset.zero, r, _fill(pInkSoft)); c.drawCircle(Offset.zero, r * 0.45, _fill(pMist));
      case 'plant':
        for (final v in [[-5.0, -h / 2 - 4, 7.0], [5.0, -h / 2 - 6, 8.0], [0.0, -h / 2 - 12, 7.0]]) c.drawCircle(Offset(v[0], v[1]), v[2], _fill(pMint));
        final p = Path()..moveTo(-w / 2, -h / 2)..lineTo(w / 2, -h / 2)..lineTo(w / 2 - 4, h / 2)..lineTo(-w / 2 + 4, h / 2)..close();
        c.drawPath(p, _fill(const Color(0xFFEFA088))); c.drawPath(p, _edge(const Color(0xFFEFA088)));
    }
  }

  /// The wall above the stage, shown on tall screens. Continues each arena's backdrop up to the ceiling.
  void _upperRoom(Canvas c, String arena, double top) {
    final th = _theme(arena), r = Rect.fromLTRB(-20, top, vw + 20, 1);
    if (skin.id == 'classic') {
      // Original look: continue each backdrop's top colour upward.
      const tops = {'office': Color(0xFFDCE3EA), 'gym': Color(0xFF3A3F4B), 'rooftop': Color(0xFF0E1630)};
      c.drawRect(r, _fill(tops[arena] ?? const Color(0xFF565D69)));
      if (arena == 'rooftop') { final rs = Random(21); for (var i = 0; i < 30; i++) c.drawCircle(Offset(rs.nextDouble() * vw, top + rs.nextDouble() * -top), rs.nextDouble() * 1.1 + 0.3, _fill(const Color(0xB3FFFFFF))); }
      if (arena == 'chamber') for (var x = 0.0; x < vw; x += 128) c.drawRect(Rect.fromLTWH(x, top, 2, -top), _fill(const Color(0x47000000)));
      return;
    }
    c.drawRect(r, _fill(arena == 'rooftop' ? th.wallHi : th.wall));
    switch (arena) {
      case 'rooftop':
        // A few soft clouds.
        final rs = Random(11);
        for (var i = 0; i < 4; i++) {
          final cx = 60 + rs.nextDouble() * (vw - 120), cy = top + 30 + rs.nextDouble() * (-top - 40);
          for (final o in [const Offset(-18, 4), const Offset(0, 0), const Offset(18, 4)]) c.drawCircle(Offset(cx, cy) + o, skin.dark ? 1.6 : 14, _fill(skin.dark ? th.frame : th.beam));
        }
      case 'chamber':
        for (var x = 128.0; x < vw; x += 128) c.drawRect(Rect.fromLTWH(x - 1.5, top, 3, -top), _fill(th.wallHi));
        for (final lx in [150.0, 490.0]) c.drawRect(Rect.fromLTWH(lx - 1, top, 2, 8 - top), _fill(th.frame));
      default:
        c.drawRect(Rect.fromLTRB(-20, top, vw + 20, top + 8), _fill(th.wallHi));
    }
  }

  // ------------------------------------------------------------------ arena backgrounds (drawn once into a Picture)
  ui.Picture _renderBg(String arena) {
    if (skin.id == 'classic') return _renderClassicBg(arena);
    final rec = ui.PictureRecorder(), c = Canvas(rec), th = _theme(arena);
    const fl = floorY;
    c.drawRect(const Rect.fromLTWH(0, 0, vw, fl), _fill(th.wall));
    switch (arena) {
      case 'office':
        // Window with a pastel skyline, a clock and a shelf.
        c.drawRRect(_rr(330, 40, 220, 130, 10), _fill(th.glass));
        final rng = Random(4);
        for (var i = 0; i < 9; i++) { final bh = 30 + rng.nextDouble() * 70; c.drawRRect(_rr(337 + i * 23.0, 170 - bh, 18, bh, 3), _fill(th.far)); if (skin.dark) for (var k = 0; k < bh ~/ 14; k++) if (rng.nextDouble() < 0.4) c.drawRect(Rect.fromLTWH(341 + i * 23.0, 176 - bh + k * 14, 4, 4), _fill(th.glow)); }
        c.drawRRect(_rr(330, 40, 220, 130, 10), _line(th.frame, 6)); c.drawLine(const Offset(440, 40), const Offset(440, 170), _line(th.frame, 5));
        c.drawCircle(const Offset(200, 72), 20, _fill(skin.dark ? th.frame : Colors.white)); c.drawCircle(const Offset(200, 72), 20, _line(skin.outline ?? th.floorEdge, 3));
        final hand = skin.dark ? th.glow : pInk; c.drawLine(const Offset(200, 72), const Offset(200, 59), _line(hand, 2)); c.drawLine(const Offset(200, 72), const Offset(209, 76), _line(hand, 2));
        c.drawRRect(_rr(20, 282, 180, 8, 4), _fill(th.wood));
      case 'gym':
        // Mirrors with a shine stripe and a soft slogan.
        for (var i = 0; i < 4; i++) {
          final x = 30 + i * 150.0;
          c.drawRRect(_rr(x, 50, 120, 190, 12), _fill(th.glass));
          c.drawPath(Path()..moveTo(x + 20, 240)..lineTo(x + 60, 50)..lineTo(x + 80, 50)..lineTo(x + 40, 240)..close(), _fill(th.beam));
          c.drawRRect(_rr(x, 50, 120, 190, 12), _line(skin.outline ?? (skin.dark ? th.glow.withValues(alpha: 0.5) : th.wallHi), 4));
        }
        _text(c, 'NO PAIN, NO GAIN', const Offset(vw / 2, 28), size: 16, color: th.sign, outline: skin.outline, w: FontWeight.w900);
      case 'rooftop':
        // Sunset bands, a big soft sun and two layers of skyline.
        c.drawRect(const Rect.fromLTWH(0, 0, vw, 120), _fill(th.wallHi));
        c.drawRect(const Rect.fromLTWH(0, 120, vw, 80), _fill(th.wall));
        c.drawRect(const Rect.fromLTWH(0, 200, vw, fl - 200), _fill(th.glass));
        if (skin.dark) { final rs0 = Random(3); for (var i = 0; i < 40; i++) c.drawCircle(Offset(rs0.nextDouble() * vw, rs0.nextDouble() * 150), rs0.nextDouble() * 1.2 + 0.4, _fill(_a(th.frame, 0.7))); c.drawCircle(const Offset(470, 80), 26, _fill(th.frame)); c.drawCircle(const Offset(480, 72), 24, _fill(th.wallHi)); } else { c.drawCircle(const Offset(470, 190), 58, _fill(th.glow)); if (skin.outline != null) c.drawCircle(const Offset(470, 190), 58, _line(skin.outline!, 4)); }
        final rs = Random(9);
        for (var i = 0; i < 14; i++) { final bh = 70 + rs.nextDouble() * 120, bx = i * 48.0 - 10; c.drawRRect(_rr(bx, fl - 18 - bh, 44, bh + 18, 4), _fill(th.far)); }
        for (var i = 0; i < 12; i++) {
          final bh = 40 + rs.nextDouble() * 80, bx = i * 56.0 + 8;
          c.drawRRect(_rr(bx, fl - 18 - bh, 40, bh + 18, 4), _fill(th.near)); if (skin.outline != null) c.drawRRect(_rr(bx, fl - 18 - bh, 40, bh + 18, 4), _line(skin.outline!, 2.5));
          for (var k = 0; k < bh ~/ 18; k++) if (rs.nextDouble() < 0.35) c.drawRRect(_rr(bx + 7 + (k % 2) * 16, fl - 18 - bh + 8 + k * 18.0, 7, 7, 1.5), _fill(th.glow));
        }
        c.drawRect(const Rect.fromLTWH(0, fl - 20, vw, 20), _fill(th.floorEdge));
      default:
        // Test chamber: soft panels and two hanging lamps with gentle light.
        for (var x = 128.0; x < vw; x += 128) c.drawRect(Rect.fromLTWH(x - 1.5, 0, 3, fl), _fill(th.wallHi));
        for (final lx in [150.0, 490.0]) {
          c.drawPath(Path()..moveTo(lx - 22, 18)..lineTo(lx + 22, 18)..lineTo(lx + 120, fl)..lineTo(lx - 120, fl)..close(), _fill(th.beam));
          c.drawRRect(_rr(lx - 26, 6, 52, 14, 7), _fill(skin.dark ? th.frame : pSlate)); c.drawRRect(_rr(lx - 18, 16, 36, 4, 2), _fill(th.glow));
        }
    }
    // Floor: one flat colour with a slightly darker lip.
    c.drawRect(const Rect.fromLTWH(0, fl, vw, vh - fl), _fill(th.floor));
    c.drawRect(Rect.fromLTWH(0, fl, vw, skin.dark ? 2.5 : 5), _fill(th.floorEdge));
    if (skin.dark) c.drawRect(const Rect.fromLTWH(0, fl - 6, vw, 6), _fill(_a(th.floorEdge, 0.12)));
    if (skin.outline != null) c.drawLine(const Offset(0, fl), const Offset(vw, fl), _line(skin.outline!, 3));
    if (arena == 'gym') for (var x = 0.0; x < vw; x += 64) c.drawLine(Offset(x, fl + 5), Offset(x, vh), _line(skin.dark ? _a(th.floorEdge, 0.25) : th.floorEdge, 1.5));
    return rec.endRecording();
  }

  /// The game's original shaded backdrops, used by the Classic skin.
  ui.Picture _renderClassicBg(String arena) {
    final rec = ui.PictureRecorder(), c = Canvas(rec);
    const fl = floorY;
    switch (arena) {
      case 'office':
        c.drawRect(const Rect.fromLTWH(0, 0, vw, fl), _lin(Offset.zero, const Offset(0, fl), const [Color(0xFFDCE3EA), Color(0xFFB9C4CE)]));
        c.drawRect(const Rect.fromLTWH(330, 40, 220, 130), _lin(const Offset(0, 40), const Offset(0, 170), const [Color(0xFF9CC9EE), Color(0xFFD8ECFA)]));
        final rng = Random(4);
        for (var i = 0; i < 9; i++) { final bh = 30 + rng.nextDouble() * 70; c.drawRect(Rect.fromLTWH(335 + i * 24.0, 170 - bh, 20, bh), _fill(const Color(0xFF7C93A8))); }
        c.drawRect(const Rect.fromLTWH(330, 40, 220, 130), _line(const Color(0xFF59636E), 5)); c.drawLine(const Offset(440, 40), const Offset(440, 170), _line(const Color(0xFF59636E), 4));
        c.drawCircle(const Offset(200, 70), 20, _fill(Colors.white)); c.drawCircle(const Offset(200, 70), 20, _line(const Color(0xFF3D4450), 3)); c.drawLine(const Offset(200, 70), const Offset(200, 56), _line(const Color(0xFF3D4450), 2)); c.drawLine(const Offset(200, 70), const Offset(210, 74), _line(const Color(0xFF3D4450), 2));
        c.drawRect(const Rect.fromLTWH(0, fl - 14, vw, 14), _fill(const Color(0xFF8F9AA6)));
        c.drawRect(const Rect.fromLTWH(0, fl, vw, vh - fl), _lin(const Offset(0, fl), const Offset(0, vh), const [Color(0xFF4A5868), Color(0xFF2A323C)]));
        c.drawRRect(_rr(110 - 90, 286 - 4, 180, 8, 2), _fill(const Color(0xFF8A5A32)));
      case 'gym':
        c.drawRect(const Rect.fromLTWH(0, 0, vw, fl), _lin(Offset.zero, const Offset(0, fl), const [Color(0xFF3A3F4B), Color(0xFF22252C)]));
        for (var i = 0; i < 4; i++) { c.drawRect(Rect.fromLTWH(30 + i * 150.0, 50, 120, 190), _lin(Offset(30 + i * 150.0, 50), Offset(150 + i * 150.0, 240), const [Color(0xFF55657A), Color(0xFF8DA2B8), Color(0xFF4A586A)])); c.drawRect(Rect.fromLTWH(30 + i * 150.0, 50, 120, 190), _line(const Color(0xFF14161A), 3)); }
        _text(c, 'NO PAIN, NO GAIN', const Offset(vw / 2, 28), size: 16, color: const Color(0x99FFFFFF));
        c.drawRect(const Rect.fromLTWH(0, fl - 8, vw, 8), _fill(const Color(0xFF14161A)));
        c.drawRect(const Rect.fromLTWH(0, fl, vw, vh - fl), _lin(const Offset(0, fl), const Offset(0, vh), const [Color(0xFFB58445), Color(0xFF6A4A22)]));
        for (var x = 0.0; x < vw; x += 56) c.drawLine(Offset(x, fl), Offset(x, vh), _line(const Color(0x33000000), 1));
      case 'rooftop':
        c.drawRect(const Rect.fromLTWH(0, 0, vw, fl), _lin(Offset.zero, const Offset(0, fl), const [Color(0xFF0E1630), Color(0xFF4A3A6A), Color(0xFFE08A5A)], const [0, 0.65, 1]));
        final rs = Random(9);
        for (var i = 0; i < 40; i++) c.drawCircle(Offset(rs.nextDouble() * vw, rs.nextDouble() * 150), rs.nextDouble() * 1.1 + 0.3, _fill(const Color(0xB3FFFFFF)));
        for (var i = 0; i < 14; i++) { final bh = 60 + rs.nextDouble() * 130, bx = i * 48.0; c.drawRect(Rect.fromLTWH(bx, fl - 18 - bh, 40, bh), _fill(const Color(0xFF1A1830))); for (var k = 0; k < bh ~/ 16; k++) if (rs.nextDouble() < 0.4) c.drawRect(Rect.fromLTWH(bx + 6 + (k % 2) * 16, fl - 18 - bh + 6 + k * 16.0, 6, 7), _fill(const Color(0xCCFFD98A))); }
        c.drawRect(const Rect.fromLTWH(0, fl - 22, vw, 22), _fill(const Color(0xFF2B2E35)));
        c.drawRect(const Rect.fromLTWH(0, fl, vw, vh - fl), _lin(const Offset(0, fl), const Offset(0, vh), const [Color(0xFF4A4E57), Color(0xFF24262C)]));
      default:
        c.drawRect(const Rect.fromLTWH(0, 0, vw, fl), _lin(Offset.zero, const Offset(0, fl), const [Color(0xFF565D69), Color(0xFF383D46)]));
        for (var x = 0.0; x < vw; x += 128) { c.drawRect(Rect.fromLTWH(x, 0, 2, fl), _fill(const Color(0x47000000))); c.drawRect(Rect.fromLTWH(x + 2, 0, 1, fl), _fill(const Color(0x0FFFFFFF))); }
        for (final lx in [150.0, 490.0]) {
          c.drawRRect(_rr(lx - 28, 8, 56, 10, 3), _fill(const Color(0xFF1C1E23))); c.drawRect(Rect.fromLTWH(lx - 22, 16, 44, 3), _fill(const Color(0xFFF6E7B8)));
          c.drawPath(Path()..moveTo(lx - 24, 18)..lineTo(lx + 24, 18)..lineTo(lx + 190, fl)..lineTo(lx - 190, fl)..close(), Paint()..blendMode = BlendMode.plus..shader = ui.Gradient.linear(Offset(lx, 18), Offset(lx, fl), const [Color(0x80FFE2A0), Color(0x00FFE2A0)]));
        }
        c.drawRect(const Rect.fromLTWH(0, fl - 14, vw, 14), _fill(const Color(0xFF24262C)));
        c.save(); c.clipRect(const Rect.fromLTWH(0, fl - 14, vw, 14));
        for (var x = -20.0; x < vw + 20; x += 28) c.drawPath(Path()..moveTo(x, fl)..lineTo(x + 14, fl)..lineTo(x + 28, fl - 14)..lineTo(x + 14, fl - 14)..close(), _fill(const Color(0xFFE2B22E)));
        c.restore();
        c.drawRect(const Rect.fromLTWH(0, fl, vw, vh - fl), _lin(const Offset(0, fl), const Offset(0, vh), const [Color(0xFF4A4E57), Color(0xFF24262C)]));
    }
    c.drawRect(const Rect.fromLTWH(0, fl, vw, 2), _fill(const Color(0x1AFFFFFF)));
    return rec.endRecording();
  }
}
