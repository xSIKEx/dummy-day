import 'package:flutter/material.dart';
import '../core/skin.dart';

// Colours come from the current skin (see core/skin.dart).
Color get cPage => skin.page;
Color get cInk => skin.ink;
Color get cMuted => skin.muted;
Color get cLine => skin.line;
Color get cAccent => skin.accent;
Color get cCoin => skin.coin;
Color get cCoinInk => skin.onCoin;
Color get cMint => skin.good;

/// Card surface for the current skin: thick ink border and solid drop (bold), or a hairline and soft shadow (dark).
BoxDecoration cardDeco({Color? color, double radius = 18, Color? border, bool lift = true}) => BoxDecoration(
      color: color ?? skin.card,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: border ?? skin.cardEdge, width: border != null ? (skin.bold ? 3 : 1.5) : skin.edgeW),
      boxShadow: lift ? skin.shadow : null,
    );

/// A pressable surface that squashes a little when tapped.
class Press extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final BoxDecoration deco;
  final EdgeInsets padding;
  const Press({super.key, required this.child, required this.onTap, required this.deco, this.padding = EdgeInsets.zero});
  @override
  State<Press> createState() => _PressState();
}
class _PressState extends State<Press> {
  bool down = false;
  @override
  Widget build(BuildContext context) {
    final on = widget.onTap != null;
    // Bold cards sink onto their drop shadow when pressed.
    final sink = skin.bold && down ? 3.0 : 0.0;
    return Opacity(
      opacity: on ? 1 : 0.5,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: on ? (_) => setState(() => down = true) : null,
        onTapUp: on ? (_) => setState(() => down = false) : null,
        onTapCancel: () => setState(() => down = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: down ? 0.95 : 1,
          duration: const Duration(milliseconds: 90),
          child: Transform.translate(
            offset: Offset(0, sink),
            child: Container(
              decoration: down && skin.bold ? widget.deco.copyWith(boxShadow: const []) : widget.deco,
              padding: widget.padding,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// The one button style used in sheets: label, optional small sub-label, three looks.
class GButton extends StatelessWidget {
  final String label;
  final String? sub;
  final bool selected, coin;
  final VoidCallback? onTap;
  final bool center;
  const GButton(this.label, {super.key, this.sub, this.selected = false, this.coin = false, this.onTap, this.center = false});

  @override
  Widget build(BuildContext context) {
    final bg = selected ? skin.accent : coin ? skin.coin : skin.card;
    final fg = coin ? skin.onCoin : selected ? skin.onAccent : skin.ink;
    final subC = coin ? skin.onCoin.withValues(alpha: 0.7) : selected ? skin.onAccent.withValues(alpha: 0.75) : skin.muted;
    return Press(
      onTap: onTap,
      deco: cardDeco(color: bg, radius: 14, lift: skin.bold),
      padding: EdgeInsets.symmetric(horizontal: center ? 8 : 14, vertical: 9),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: center ? CrossAxisAlignment.center : CrossAxisAlignment.start,
        children: [
          FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1, style: TextStyle(color: fg, fontWeight: FontWeight.w900, fontSize: 14, height: 1.15))),
          if (sub != null) Text(sub!, maxLines: 1, style: TextStyle(color: subC, fontWeight: FontWeight.w700, fontSize: 11, height: 1.2)),
        ],
      ),
    );
  }
}

class ItemCard extends StatelessWidget {
  final String title, sub;
  final List<Widget> buttons;
  final bool done;
  final Widget? extra, leading;
  const ItemCard({super.key, required this.title, required this.sub, this.buttons = const [], this.done = false, this.extra, this.leading});
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        // Wide (landscape) cards put their buttons on the right; narrow ones stack them under the text.
        final wide = box.maxWidth > 560;
        return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: cardDeco(border: done ? skin.coin : null),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          if (leading != null) ...[
            Container(
              width: 56, height: 56, padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(color: skin.dark ? const Color(0xFF0F1118) : skin.selectedBg, borderRadius: BorderRadius.circular(14)),
              child: leading,
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(color: skin.ink, fontWeight: FontWeight.w900, fontSize: 16)),
              const SizedBox(height: 2),
              Text(sub, style: TextStyle(color: skin.muted, fontWeight: FontWeight.w600, fontSize: 12.5)),
              if (extra != null) extra!,
              if (buttons.isNotEmpty && !wide) ...[
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: buttons),
              ],
            ]),
          ),
          if (buttons.isNotEmpty && wide) ...[
            const SizedBox(width: 12),
            Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.end, children: buttons),
          ],
        ]),
      );
      });
}

/// Round icon button for the bottom bar, with an optional count badge.
class IconPill extends StatelessWidget {
  final IconData icon;
  final String? label;
  final VoidCallback? onTap;
  final Color? color, fg;
  final int badge;
  const IconPill(this.icon, {super.key, this.label, this.onTap, this.color, this.fg, this.badge = 0});
  @override
  Widget build(BuildContext context) {
    final f = fg ?? skin.ink;
    return Press(
      onTap: onTap,
      deco: cardDeco(color: color, radius: 18),
      padding: EdgeInsets.symmetric(horizontal: label == null ? 0 : 14),
      child: SizedBox(
        height: 50,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
          Badge(isLabelVisible: badge > 0, label: Text('$badge'), backgroundColor: skin.accent, child: Icon(icon, size: 24, color: f)),
          if (label != null) ...[
            const SizedBox(width: 8),
            Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(label!, maxLines: 1, style: TextStyle(color: f, fontWeight: FontWeight.w900, fontSize: 16)))),
          ],
        ]),
      ),
    );
  }
}
