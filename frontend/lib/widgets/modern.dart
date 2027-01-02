import 'package:flutter/material.dart';

import '../core/theme.dart';
import 'cards.dart';
import 'market_scene.dart';

/// Initials on a soft colour. The same name always gets the same colour.
class NameBadge extends StatelessWidget {
  const NameBadge(this.name, {super.key, this.size = 44});

  final String name;
  final double size;

  static const _colors = [
    (Color(0xFFDCE8FA), Color(0xFF1B4488)),
    (Color(0xFFDDF1E5), Color(0xFF235A04)),
    (Color(0xFFFDEBCB), Color(0xFF7A4A00)),
    (Color(0xFFFBDFD5), Color(0xFF8C3212)),
    (Color(0xFFE9E3FA), Color(0xFF4B3796)),
  ];

  @override
  Widget build(BuildContext context) {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    final letters = words.take(2).map((w) => w.characters.first).join();
    final (back, front) =
        _colors[name.codeUnits.fold<int>(0, (a, b) => a + b) % _colors.length];
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            color: back, borderRadius: BorderRadius.circular(size * 0.32)),
        child: Text(letters.isEmpty ? '?' : letters.toUpperCase(),
            style: TextStyle(
                color: front,
                height: 1.2,
                fontSize: size * 0.36,
                fontWeight: FontWeight.w700)),
      ),
    );
  }
}

/// One booking, payment or customer in a list. On a wide screen the details
/// stand in columns, on a phone they go under the title.
class RecordRow extends StatelessWidget {
  const RecordRow({
    super.key,
    required this.name,
    required this.subtitle,
    required this.details,
    required this.trailing,
    required this.onTap,
  });

  final String name;
  final String subtitle;
  final List<(IconData, String)> details;
  final Widget trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const quiet = TextStyle(color: AppColors.muted, fontSize: 14.5);
    Widget detail((IconData, String) d) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(d.$1, size: 17, color: AppColors.muted),
            const SizedBox(width: 7),
            Flexible(
              child: Text(d.$2,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: quiet),
            ),
          ],
        );
    return PlainCard(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: LayoutBuilder(builder: (context, box) {
          final wide = box.maxWidth >= 680;
          return Row(children: [
            NameBadge(name),
            const SizedBox(width: 14),
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 16.5, fontWeight: FontWeight.w700)),
                  if (subtitle.isNotEmpty) Text(subtitle, style: quiet),
                  if (!wide) ...[
                    const SizedBox(height: 3),
                    Wrap(
                        spacing: 14,
                        runSpacing: 2,
                        children: [for (final d in details) detail(d)]),
                  ],
                ],
              ),
            ),
            if (wide)
              for (final d in details)
                Expanded(
                  flex: 3,
                  child:
                      Align(alignment: Alignment.centerLeft, child: detail(d)),
                ),
            const SizedBox(width: 12),
            trailing,
          ]);
        }),
      ),
    );
  }
}

/// A small coloured figure: icon, label and number.
class FigureCard extends StatelessWidget {
  const FigureCard({
    super.key,
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final badge = IconBadge(icon, color: color, size: 44);
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppColors.muted)),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(value,
              style: const TextStyle(
                  fontSize: 24, height: 1.25, fontWeight: FontWeight.w700)),
        ),
      ],
    );
    return PlainCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: LayoutBuilder(
          builder: (context, box) => box.maxWidth < 170
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [badge, const SizedBox(height: 10), text],
                )
              : Row(children: [
                  badge,
                  const SizedBox(width: 14),
                  Expanded(child: text),
                ]),
        ),
      ),
    );
  }
}

/// How many stalls are booked, as a bar.
class BookedBar extends StatelessWidget {
  const BookedBar(
      {super.key,
      required this.booked,
      required this.total,
      this.color = AppColors.booked,
      this.track = AppColors.freeSoft});

  final int booked;
  final int total;
  final Color color;
  final Color track;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: total == 0 ? 0 : booked / total),
            duration: const Duration(milliseconds: 600),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) => LinearProgressIndicator(
              value: value,
              minHeight: 8,
              color: color,
              backgroundColor: total == 0 ? AppColors.closedSoft : track,
            ),
          ),
        ),
      );
}

/// A white card around a form.
class FormCard extends StatelessWidget {
  const FormCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => PlainCard(
        child: Padding(
          padding:
              EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? 18 : 28),
          child: child,
        ),
      );
}

/// The striped edge of a stall roof.
class AwningEdge extends StatelessWidget {
  const AwningEdge({super.key, this.color = AppColors.royal, this.height = 16});

  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: CustomPaint(
            painter: _AwningEdgePainter(color),
            size: Size(double.infinity, height)),
      );
}

class _AwningEdgePainter extends CustomPainter {
  const _AwningEdgePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    var count = (size.width / (size.height * 1.35)).round();
    if (count.isEven) count++;
    final w = size.width / count;
    for (var i = 0; i < count; i++) {
      canvas.drawPath(
          Path()
            ..moveTo(i * w, 0)
            ..lineTo((i + 1) * w, 0)
            ..lineTo((i + 1) * w, size.height * 0.5)
            ..quadraticBezierTo(
                (i + 0.5) * w, size.height * 1.5, i * w, size.height * 0.5)
            ..close(),
          Paint()..color = i.isEven ? color : const Color(0xFFEFF3F9));
    }
  }

  @override
  bool shouldRepaint(_AwningEdgePainter old) => old.color != color;
}

/// The page for logging in and registering: the picture on the left, the form
/// on the right. On a phone the picture is above the form.
class EntryPage extends StatelessWidget {
  const EntryPage({
    super.key,
    required this.title,
    required this.text,
    required this.child,
    this.picture = const MarketScene(),
    this.below,
    this.onBack,
  });

  final String title;
  final String text;
  final Widget child;
  final Widget picture;

  /// More under the title, on wide screens only.
  final Widget? below;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 900;
    final form = Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
            horizontal: wide ? 48 : 22, vertical: wide ? 32 : 24),
        child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400), child: child),
      ),
    );
    final back = onBack == null
        ? null
        : Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: IconButton(
                tooltip: 'Back',
                onPressed: onBack,
                color: Colors.white,
                icon: const Icon(Icons.arrow_back),
              ),
            ),
          );

    if (!wide) {
      // The picture shrinks away while the keyboard is open.
      final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
      return Scaffold(
        backgroundColor: AppColors.surface,
        body: Column(children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: typing ? 90 : (size.height * 0.30).clamp(150.0, 260.0),
            color: AppColors.night,
            child: Stack(fit: StackFit.expand, children: [
              picture,
              if (back != null) SafeArea(child: back),
            ]),
          ),
          Expanded(child: SafeArea(top: false, child: form)),
        ]),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: Row(children: [
        Expanded(
          flex: 11,
          child: ColoredBox(
            color: AppColors.night,
            child: Stack(fit: StackFit.expand, children: [
              if (below == null) picture,
              Padding(
                padding: EdgeInsets.fromLTRB(48, back == null ? 48 : 76, 48, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 38,
                            height: 1.15,
                            fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Text(text,
                        style: const TextStyle(
                            color: Color(0xFFC6D6EE), fontSize: 18)),
                    if (below != null) ...[
                      Expanded(child: picture),
                      below!,
                    ],
                  ],
                ),
              ),
              if (back != null) back,
            ]),
          ),
        ),
        Expanded(flex: 9, child: SafeArea(child: form)),
      ]),
    );
  }
}

/// The red box with the reason why something did not work.
class ErrorBox extends StatelessWidget {
  const ErrorBox(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.errorSoft,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.error_outline, color: AppColors.error, size: 20),
          const SizedBox(width: 8),
          Expanded(
              child:
                  Text(text, style: const TextStyle(color: AppColors.error))),
        ]),
      );
}
