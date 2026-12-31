import 'package:flutter/material.dart';

import '../core/theme.dart';

/// A rounded card with a soft shadow. Cards that can be tapped lift a little
/// under the mouse.
class SoftCard extends StatefulWidget {
  const SoftCard({
    super.key,
    required this.child,
    this.onTap,
    this.color = AppColors.surface,
    this.radius = 20,
  });

  final Widget child;
  final VoidCallback? onTap;
  final Color color;
  final double radius;

  @override
  State<SoftCard> createState() => _SoftCardState();
}

class _SoftCardState extends State<SoftCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final corners = BorderRadius.circular(widget.radius);
    final lifted = _hover && widget.onTap != null;
    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 160),
      decoration: BoxDecoration(
        color: widget.color,
        borderRadius: corners,
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow,
            blurRadius: lifted ? 28 : 16,
            offset: Offset(0, lifted ? 10 : 4),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: corners,
          onTap: widget.onTap,
          onHover:
              widget.onTap == null ? null : (on) => setState(() => _hover = on),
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
        child: Icon(icon, size: size * 0.55, color: AppColors.ink),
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
          color: AppColors.skyBar,
          borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
        ),
      );
}
