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
  const ChartBar({super.key, required this.height});

  final double height;

  @override
  Widget build(BuildContext context) => Container(
        height: height,
        constraints: const BoxConstraints(maxWidth: 34),
        margin: const EdgeInsets.symmetric(horizontal: 3),
        decoration: const BoxDecoration(
          color: AppColors.steel,
          borderRadius: BorderRadius.vertical(top: Radius.circular(6)),
        ),
      );
}
