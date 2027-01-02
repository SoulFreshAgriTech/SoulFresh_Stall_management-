import 'package:flutter/material.dart';

import '../core/theme.dart';

/// A white card with a thin line around it. The line gets darker under the
/// mouse when the card can be tapped.
class PlainCard extends StatefulWidget {
  const PlainCard({super.key, required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  State<PlainCard> createState() => _PlainCardState();
}

class _PlainCardState extends State<PlainCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    if (ModernLook.of(context)) return _modern();
    return Material(
      color: AppColors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: _hover ? AppColors.muted : AppColors.line),
      ),
      child: widget.onTap == null
          ? widget.child
          : InkWell(
              onTap: widget.onTap,
              onHover: (on) => setState(() => _hover = on),
              child: widget.child,
            ),
    );
  }

  /// No line, a soft shadow. The card comes forward under the mouse.
  Widget _modern() {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: AppColors.night.withAlpha(_hover ? 36 : 15),
            blurRadius: _hover ? 22 : 14,
            offset: Offset(0, _hover ? 8 : 4),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(18),
        child: widget.onTap == null
            ? widget.child
            : InkWell(
                hoverColor: Colors.transparent,
                onTap: widget.onTap,
                onHover: (on) => setState(() => _hover = on),
                child: widget.child,
              ),
      ),
    );
  }
}

/// An icon on a small coloured square.
class IconBadge extends StatelessWidget {
  const IconBadge(this.icon, {super.key, required this.color, this.size = 40});

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(size * 0.3),
        ),
        child: Icon(icon,
            size: size * 0.55,
            color:
                ThemeData.estimateBrightnessForColor(color) == Brightness.dark
                    ? Colors.white
                    : AppColors.ink),
      );
}

/// One column of a chart.
class ChartBar extends StatelessWidget {
  const ChartBar({super.key, required this.height, this.strong = false});

  final double height;
  final bool strong;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
        height: height,
        constraints: const BoxConstraints(maxWidth: 34),
        margin: const EdgeInsets.symmetric(horizontal: 3),
        decoration: BoxDecoration(
          color: strong ? AppColors.royal : const Color(0xFFC9DAF2),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
        ),
      );
}
