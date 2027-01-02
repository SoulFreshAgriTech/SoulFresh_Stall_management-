import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme.dart';

/// An evening bazaar that sets itself up: the stalls rise one after another,
/// then the lights, the awnings and the people keep moving.
///
/// It stands still for people who turned animations off on their device.
class MarketScene extends StatefulWidget {
  const MarketScene({super.key});

  @override
  State<MarketScene> createState() => _MarketSceneState();
}

class _MarketSceneState extends State<MarketScene>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController.unbounded(vsync: this);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _run(_clock, context);
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _MarketPainter(_clock),
            size: Size.infinite,
          ),
        ),
      );
}

/// One stall that gets more complete as [progress] goes from 0 to 1.
class GrowingStall extends StatefulWidget {
  const GrowingStall({super.key, required this.progress});

  final double progress;

  @override
  State<GrowingStall> createState() => _GrowingStallState();
}

class _GrowingStallState extends State<GrowingStall>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController.unbounded(vsync: this);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _run(_clock, context);
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: RepaintBoundary(
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: widget.progress),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) => CustomPaint(
              painter: _OneStallPainter(_clock, value),
              size: Size.infinite,
            ),
          ),
        ),
      );
}

/// Counts seconds, or shows one finished picture when motion is turned off.
void _run(AnimationController clock, BuildContext context) {
  if (MediaQuery.disableAnimationsOf(context)) {
    clock.stop();
    clock.value = 20;
  } else if (!clock.isAnimating) {
    const hour = 3600.0;
    clock.animateTo(clock.value + hour, duration: const Duration(hours: 1));
  }
}

const _bulb = Color(0xFFFFD166);
const _wood = Color(0xFFC79A64);
const _woodDark = Color(0xFF9C7344);
const _pole = Color(0xFFB9C7DC);
const _skin = [Color(0xFFB98058), Color(0xFF9A6743), Color(0xFFD09A70)];

enum _Goods { fruit, clothes, flowers }

double _part(double value, double from, double to) =>
    ((value - from) / (to - from)).clamp(0.0, 1.0);

/// Goes a little past the end and settles back.
double _pop(double x) => Curves.easeOutBack.transform(x.clamp(0.0, 1.0));

class _MarketPainter extends CustomPainter {
  _MarketPainter(this.clock) : super(repaint: clock);

  final Animation<double> clock;

  static const _awnings = [
    AppColors.mint,
    AppColors.amber,
    Color(0xFF7FB0E0),
    AppColors.coral,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.value;
    final w = size.width, h = size.height;
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = AppColors.night);
    _sky(canvas, size, t);

    final ground = h * 0.80;
    canvas.drawRect(
        Rect.fromLTRB(0, ground, w, h), Paint()..color = AppColors.nightGround);

    // As many stalls as fit, with the outer ones running off the edge.
    final unit = math.min(h * 0.40, 210.0).clamp(70.0, 210.0);
    final step = unit * 1.32;
    final count = (w / step).ceil() + 1;
    final left = (w - (count - 1) * step) / 2;
    _lights(canvas, Offset(-20, ground - unit * 1.72),
        Offset(w + 20, ground - unit * 1.72), unit, t);
    for (var i = 0; i < count; i++) {
      final grow = _part(t, 0.25 + i * 0.28, 1.75 + i * 0.28);
      _stall(canvas, Offset(left + i * step, ground), unit, grow, t + i * 1.7,
          _awnings[i % _awnings.length], _Goods.values[i % 3], i);
    }
    final show = _part(t, 1.6, 2.6);
    for (var i = 0; i < 4; i++) {
      final right = i.isEven;
      final speed = unit * (0.20 + 0.05 * i);
      final span = w + unit * 2;
      final gone = (t * speed + span * (0.15 + 0.27 * i)) % span;
      _walker(
          canvas,
          Offset((right ? gone : span - gone) - unit,
              ground + (h - ground) * (0.38 + 0.14 * i)),
          unit * (0.50 + 0.03 * i),
          t * (1.5 + i * 0.1),
          right,
          i,
          show);
    }
  }

  void _sky(Canvas canvas, Size size, double t) {
    final random = math.Random(7);
    for (var i = 0; i < 46; i++) {
      final p = Offset(random.nextDouble() * size.width,
          random.nextDouble() * size.height * 0.42);
      // Keep the stars away from the title.
      if (p.dy < size.height * 0.2 && p.dx < size.width * 0.66) continue;
      final glow = 0.35 + 0.30 * math.sin(t * 0.9 + i * 2.1);
      canvas.drawCircle(p, 0.8 + random.nextDouble() * 0.9,
          Paint()..color = Colors.white.withAlpha((glow * 255).round()));
    }
    // Houses behind the bazaar.
    final house = Paint()..color = AppColors.nightHouse;
    final window = Paint()..color = _bulb.withAlpha(120);
    final base = size.height * 0.80;
    var x = -10.0;
    while (x < size.width) {
      final w = 46 + random.nextDouble() * 52;
      final h = size.height * (0.24 + random.nextDouble() * 0.20);
      canvas.drawRect(Rect.fromLTWH(x, base - h, w + 1, h), house);
      for (var wy = base - h + 12; wy < base - 20; wy += 21) {
        for (var wx = x + 10; wx < x + w - 10; wx += 17) {
          if (random.nextDouble() < 0.26) {
            canvas.drawRect(Rect.fromLTWH(wx, wy, 6, 9), window);
          }
        }
      }
      x += w;
    }
  }

  void _lights(Canvas canvas, Offset from, Offset to, double unit, double t) {
    final gap = unit * 1.32;
    final wire = Paint()
      ..color = const Color(0xFF6F8DBB)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final on = _part(t, 1.2, 2.2);
    for (var x = from.dx, n = 0; x < to.dx; x += gap, n++) {
      final drop = unit * 0.24 + math.sin(t * 1.1 + n) * unit * 0.018;
      Offset at(double f) =>
          Offset(x + gap * f, from.dy + 4 * drop * f * (1 - f));
      final path = Path()..moveTo(x, from.dy);
      for (var f = 0.1; f <= 1.001; f += 0.1) {
        path.lineTo(at(f).dx, at(f).dy);
      }
      canvas.drawPath(path, wire);
      for (var k = 0; k < 6; k++) {
        final p = at((k + 0.5) / 6) + Offset(0, unit * 0.03);
        final beat = 0.75 + 0.25 * math.sin(t * 2 + k * 1.3 + n * 2);
        canvas.drawCircle(p, unit * 0.075,
            Paint()..color = _bulb.withAlpha((46 * on * beat).round()));
        canvas.drawCircle(
            p,
            unit * 0.026,
            Paint()
              ..color = Color.lerp(const Color(0xFF5C76A3), _bulb, on * beat)!);
      }
    }
  }

  @override
  bool shouldRepaint(_MarketPainter old) => old.clock != clock;
}

class _OneStallPainter extends CustomPainter {
  _OneStallPainter(this.clock, this.progress) : super(repaint: clock);

  final Animation<double> clock;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = math.min(size.width * 0.62, size.height * 0.68);
    final base = Offset(size.width / 2, size.height * 0.93);
    canvas.drawOval(
        Rect.fromCenter(
            center: base, width: unit * 1.5, height: size.height * 0.10),
        Paint()..color = AppColors.nightGround);
    _stall(canvas, base, unit, progress, clock.value, AppColors.mint,
        _Goods.fruit, 1);
  }

  @override
  bool shouldRepaint(_OneStallPainter old) =>
      old.progress != progress || old.clock != clock;
}

/// Draws a stall that stands on [base]. [grow] 0 is empty ground, 1 is open.
void _stall(Canvas canvas, Offset base, double u, double grow, double t,
    Color color, _Goods goods, int seed) {
  if (grow <= 0) return;
  final poles = Curves.easeOutCubic.transform(_part(grow, 0, 0.30));
  final counter = _pop(_part(grow, 0.18, 0.48));
  final roof = Curves.easeOutCubic.transform(_part(grow, 0.38, 0.72));
  final goodsIn = _part(grow, 0.62, 1);
  final paint = Paint();
  final half = u * 0.50;
  final top = base.dy - u * 1.12 * poles;

  paint.color = _pole;
  for (final side in [-1, 1]) {
    canvas.drawRect(
        Rect.fromLTRB(base.dx + side * half * 0.92 - u * 0.016, top,
            base.dx + side * half * 0.92 + u * 0.016, base.dy),
        paint);
  }

  // Warm light inside the open stall.
  if (roof > 0) {
    paint.color =
        Color.lerp(AppColors.nightHouse, const Color(0xFF4A5070), roof)!;
    canvas.drawRect(
        Rect.fromLTRB(
            base.dx - half * 0.90, top, base.dx + half * 0.90, base.dy),
        paint);
  }

  // The seller, behind the counter.
  if (goodsIn > 0) {
    final rise = _pop(goodsIn);
    final bob = math.sin(t * 1.6) * u * 0.008;
    final x = base.dx + (seed.isEven ? 0.16 : -0.16) * u;
    final y = base.dy - u * 0.34 - u * 0.17 * rise + bob;
    paint.color =
        [AppColors.royal, AppColors.forest, AppColors.coral][seed % 3];
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(
                center: Offset(x, y + u * 0.11),
                width: u * 0.20,
                height: u * 0.26),
            Radius.circular(u * 0.07)),
        paint);
    paint.color = _skin[seed % 3];
    canvas.drawCircle(Offset(x, y - u * 0.085), u * 0.066, paint);
    paint.color = const Color(0xFF2A1C14);
    canvas.drawArc(
        Rect.fromCircle(center: Offset(x, y - u * 0.092), radius: u * 0.070),
        math.pi,
        math.pi,
        true,
        paint);
  }

  if (goods == _Goods.clothes) _clothes(canvas, base, u, goodsIn, t, top);

  // Counter.
  if (counter > 0) {
    final ch = u * 0.36 * counter;
    paint.color = _woodDark;
    canvas.drawRect(
        Rect.fromLTRB(base.dx - half * 0.84, base.dy - ch,
            base.dx + half * 0.84, base.dy),
        paint);
    paint.color = _wood;
    for (var i = 0; i < 5; i++) {
      final w = half * 1.68 / 5;
      canvas.drawRect(
          Rect.fromLTWH(base.dx - half * 0.84 + i * w + 1.2, base.dy - ch + 2,
              w - 2.4, math.max(0, ch - 2)),
          paint);
    }
    paint.color = const Color(0xFFE6C699);
    canvas.drawRect(
        Rect.fromLTRB(base.dx - half * 0.92, base.dy - ch - u * 0.035,
            base.dx + half * 0.92, base.dy - ch),
        paint);
  }

  final deck = base.dy - u * 0.395;
  if (goods == _Goods.fruit) _fruit(canvas, Offset(base.dx, deck), u, goodsIn);
  if (goods == _Goods.flowers) {
    _flowers(canvas, Offset(base.dx, deck), u, goodsIn, t);
  }

  if (roof > 0) _awning(canvas, Offset(base.dx, top), u, roof, t, color);
}

void _awning(
    Canvas canvas, Offset top, double u, double open, double t, Color color) {
  const stripes = 7;
  final back = u * 0.46, front = u * 0.60;
  final height = u * 0.30 * open;
  final paint = Paint();
  final y0 = top.dy - u * 0.06, y1 = y0 + height;
  for (var i = 0; i < stripes; i++) {
    double x(double half, int k) => top.dx - half + 2 * half * k / stripes;
    paint.color = i.isEven ? color : Colors.white;
    canvas.drawPath(
        Path()
          ..moveTo(x(back, i), y0)
          ..lineTo(x(back, i + 1), y0)
          ..lineTo(x(front, i + 1), y1)
          ..lineTo(x(front, i), y1)
          ..close(),
        paint);
    // The hanging edge moves in the wind.
    final wave = math.sin(t * 2.2 + i * 0.75) * u * 0.014 * open;
    final drop = u * 0.085 * open + wave;
    paint.color = i.isEven
        ? Color.lerp(color, AppColors.night, 0.16)!
        : const Color(0xFFE4EAF3);
    final a = x(front, i), b = x(front, i + 1);
    canvas.drawPath(
        Path()
          ..moveTo(a, y1)
          ..lineTo(b, y1)
          ..lineTo(b, y1 + drop * 0.45)
          ..quadraticBezierTo((a + b) / 2, y1 + drop * 1.6, a, y1 + drop * 0.45)
          ..close(),
        paint);
  }
}

void _fruit(Canvas canvas, Offset deck, double u, double grow) {
  const colors = [Color(0xFFF08A3C), Color(0xFFD9433A), Color(0xFF8CC152)];
  final paint = Paint();
  for (var crate = 0; crate < 3; crate++) {
    final x = deck.dx + (crate - 1) * u * 0.285;
    final r = u * 0.040;
    for (var i = 0; i < 9; i++) {
      final row = i < 4 ? 0 : (i < 7 ? 1 : 2);
      final inRow = [4, 3, 2][row];
      final k = i - [0, 4, 7][row];
      final drop = _pop(
          _part(grow, 0.06 * i + 0.10 * crate, 0.35 + 0.06 * i + 0.10 * crate));
      if (drop <= 0) continue;
      paint.color = colors[crate];
      canvas.drawCircle(
          Offset(x + (k - (inRow - 1) / 2) * r * 1.9,
              deck.dy - u * 0.055 - row * r * 1.55 - (1 - drop) * u * 0.25),
          r * drop.clamp(0.0, 1.05),
          paint);
    }
    paint.color = const Color(0xFF7D5A33);
    final s = _part(grow, 0, 0.3);
    canvas.drawRect(
        Rect.fromLTWH(
            x - u * 0.125, deck.dy - u * 0.062 * s, u * 0.25, u * 0.062 * s),
        paint);
  }
}

void _flowers(Canvas canvas, Offset deck, double u, double grow, double t) {
  const colors = [Color(0xFFFF8FB1), Color(0xFFFFD166), Color(0xFFF26B5E)];
  final paint = Paint();
  for (var pot = 0; pot < 4; pot++) {
    final x = deck.dx + (pot - 1.5) * u * 0.215;
    final s = _pop(_part(grow, 0.12 * pot, 0.55 + 0.12 * pot));
    if (s <= 0) continue;
    final lean = math.sin(t * 1.4 + pot) * u * 0.014;
    for (var k = -1; k <= 1; k++) {
      final head = Offset(x + k * u * 0.052 + lean,
          deck.dy - u * (0.17 + (k == 0 ? 0.05 : 0)) * s);
      canvas.drawLine(
          Offset(x, deck.dy - u * 0.05),
          head,
          Paint()
            ..color = const Color(0xFF6DAA4A)
            ..strokeWidth = u * 0.012);
      paint.color = colors[(pot + k + 1) % 3];
      canvas.drawCircle(head, u * 0.036 * s, paint);
      paint.color = Colors.white;
      canvas.drawCircle(head, u * 0.012 * s, paint);
    }
    paint.color = const Color(0xFFD2703F);
    canvas.drawPath(
        Path()
          ..moveTo(x - u * 0.058 * s, deck.dy - u * 0.085 * s)
          ..lineTo(x + u * 0.058 * s, deck.dy - u * 0.085 * s)
          ..lineTo(x + u * 0.040 * s, deck.dy)
          ..lineTo(x - u * 0.040 * s, deck.dy)
          ..close(),
        paint);
  }
}

void _clothes(
    Canvas canvas, Offset base, double u, double grow, double t, double top) {
  const colors = [
    Color(0xFFE86A92),
    Color(0xFF58B7A7),
    Color(0xFFF2B33D),
    Color(0xFF8C7AE6),
  ];
  final rail = top + u * 0.36;
  for (var i = 0; i < 4; i++) {
    final s = _pop(_part(grow, 0.10 * i, 0.5 + 0.10 * i));
    if (s <= 0) continue;
    canvas.save();
    canvas.translate(base.dx + (i - 1.5) * u * 0.215, rail);
    canvas.rotate(math.sin(t * 1.5 + i * 0.9) * 0.07);
    canvas.scale(s.clamp(0.0, 1.1));
    final w = u * 0.085;
    canvas.drawPath(
        Path()
          ..moveTo(-w * 0.4, 0)
          ..lineTo(w * 0.4, 0)
          ..lineTo(w * 1.15, u * 0.05)
          ..lineTo(w * 0.85, u * 0.10)
          ..lineTo(w * 0.62, u * 0.08)
          ..lineTo(w * 0.72, u * 0.24)
          ..lineTo(-w * 0.72, u * 0.24)
          ..lineTo(-w * 0.62, u * 0.08)
          ..lineTo(-w * 0.85, u * 0.10)
          ..lineTo(-w * 1.15, u * 0.05)
          ..close(),
        Paint()..color = colors[i]);
    canvas.restore();
  }
}

void _walker(Canvas canvas, Offset feet, double u, double t, bool right,
    int seed, double show) {
  if (show <= 0) return;
  const shirts = [
    Color(0xFFF2B33D),
    Color(0xFF7FB0E0),
    Color(0xFFE86A92),
    Color(0xFF8FD0AE),
  ];
  canvas.save();
  canvas.translate(feet.dx, feet.dy - (math.sin(t * 6).abs()) * u * 0.02);
  if (!right) canvas.scale(-1, 1);
  final alpha = (255 * show).round();
  final leg = Paint()
    ..color = const Color(0xFF3B5686).withAlpha(alpha)
    ..strokeWidth = u * 0.085
    ..strokeCap = StrokeCap.round;
  final swing = math.sin(t * 6) * u * 0.13;
  canvas.drawLine(Offset(0, -u * 0.36), Offset(swing, -u * 0.03), leg);
  canvas.drawLine(Offset(0, -u * 0.36), Offset(-swing, -u * 0.03), leg);
  final paint = Paint()..color = shirts[seed % 4].withAlpha(alpha);
  canvas.drawRRect(
      RRect.fromRectAndRadius(
          Rect.fromCenter(
              center: Offset(0, -u * 0.52), width: u * 0.24, height: u * 0.38),
          Radius.circular(u * 0.10)),
      paint);
  // Arm and shopping bag.
  final hand = Offset(u * 0.06 - swing * 0.5, -u * 0.34);
  canvas.drawLine(
      Offset(0, -u * 0.62),
      hand,
      Paint()
        ..color = Color.lerp(shirts[seed % 4], AppColors.night, 0.18)!
            .withAlpha(alpha)
        ..strokeWidth = u * 0.065
        ..strokeCap = StrokeCap.round);
  paint.color = AppColors.coral.withAlpha(alpha);
  if (seed != 1) {
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(hand.dx - u * 0.07, hand.dy, u * 0.14, u * 0.16),
            Radius.circular(u * 0.02)),
        paint);
  }
  paint.color = _skin[seed % 3].withAlpha(alpha);
  canvas.drawCircle(Offset(u * 0.01, -u * 0.80), u * 0.085, paint);
  paint.color = const Color(0xFF2A1C14).withAlpha(alpha);
  canvas.drawArc(
      Rect.fromCircle(center: Offset(0, -u * 0.81), radius: u * 0.092),
      math.pi * 0.95,
      math.pi * 1.0,
      true,
      paint);
  canvas.restore();
}
