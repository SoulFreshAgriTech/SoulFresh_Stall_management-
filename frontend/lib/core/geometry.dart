import 'dart:math' as math;

/// Stall placement. Plain maths with no Flutter imports, so it is easy to test.
///
/// x and y are the CENTRE of a stall. Rotation is in degrees. At rotation 0
/// the front of the stall (the awning side) faces down the screen.
class Pt {
  const Pt(this.x, this.y);

  final double x;
  final double y;
}

class Spot {
  const Spot(this.x, this.y, [this.rotation = 0]);

  final double x;
  final double y;
  final double rotation;
}

double _distance(Pt a, Pt b) =>
    math.sqrt(math.pow(a.x - b.x, 2) + math.pow(a.y - b.y, 2));

/// Straight rows with a walkway after every [walkwayEvery] rows.
List<Spot> rowSpots({
  required int rows,
  required int perRow,
  required double width,
  required double height,
  required double gap,
  int walkwayEvery = 2,
  double walkway = 60,
}) {
  final spots = <Spot>[];
  final group = math.max(1, walkwayEvery);
  for (var row = 0; row < rows; row++) {
    final walkways = row ~/ group;
    final y = height / 2 + row * (height + gap) + walkways * walkway;
    // The first row of a block faces up, the last faces down.
    final facesUp = group > 1 && row % group == 0;
    for (var i = 0; i < perRow; i++) {
      final x = width / 2 + i * (width + gap);
      spots.add(Spot(x, y, facesUp ? 180 : 0));
    }
  }
  return spots;
}

/// Two rows that face each other across a road.
List<Spot> roadSpots({
  required int count,
  required double width,
  required double height,
  required double gap,
  double road = 60,
}) {
  final spots = <Spot>[];
  final top = (count / 2).ceil();
  for (var i = 0; i < count; i++) {
    final isTop = i < top;
    final column = isTop ? i : i - top;
    final x = width / 2 + column * (width + gap);
    final y = isTop ? height / 2 : height * 1.5 + road;
    spots.add(Spot(x, y, isTop ? 0 : 180));
  }
  return spots;
}

/// Stalls on part of a circle, facing its centre. 360 gives a full ring.
/// The inner edge is long enough for every stall, so none overlap.
List<Spot> arcSpots({
  required int count,
  required double width,
  required double height,
  required double gap,
  double degrees = 360,
}) {
  final sweep = degrees * math.pi / 180;
  final radius = count * (width + gap) / sweep + height / 2;
  final start = degrees >= 360 ? -math.pi / 2 : -math.pi / 2 - sweep / 2;
  final spots = <Spot>[];
  for (var i = 0; i < count; i++) {
    final angle = start + (i + 0.5) * sweep / count;
    spots.add(Spot(
      radius * math.cos(angle),
      radius * math.sin(angle),
      angle * 180 / math.pi + 90,
    ));
  }
  return spots;
}

/// L shape: down the left side, then along the bottom.
List<Spot> lSpots({
  required int count,
  required double width,
  required double height,
  required double gap,
}) {
  final pitch = width + gap;
  final side = count ~/ 2;
  final spots = <Spot>[];
  for (var i = 0; i < count; i++) {
    if (i < side) {
      spots.add(Spot(height / 2, width / 2 + i * pitch, -90));
    } else {
      final x = width / 2 + (i - side) * pitch;
      spots.add(Spot(x, side * pitch + height / 2, 180));
    }
  }
  return spots;
}

/// U shape: down the left, along the bottom, then up the right.
List<Spot> uSpots({
  required int count,
  required double width,
  required double height,
  required double gap,
  double walkway = 60,
}) {
  final pitch = width + gap;
  final side = count ~/ 3;
  final bottom = count - side * 2;
  final right =
      math.max(bottom * pitch - gap - height / 2, height * 1.5 + walkway);
  final spots = <Spot>[];
  for (var i = 0; i < count; i++) {
    if (i < side) {
      spots.add(Spot(height / 2, width / 2 + i * pitch, -90));
    } else if (i < side + bottom) {
      final x = width / 2 + (i - side) * pitch;
      spots.add(Spot(x, side * pitch + height / 2, 180));
    } else {
      final up = i - side - bottom;
      spots.add(Spot(right, width / 2 + (side - 1 - up) * pitch, 90));
    }
  }
  return spots;
}

/// Square or rectangle with an open middle. Every stall faces the middle.
/// Numbers run clockwise from the top left.
List<Spot> squareSpots({
  required int count,
  required double width,
  required double height,
  required double gap,
  double walkway = 60,
}) {
  final pitch = width + gap;
  final base = count ~/ 4;
  final extra = count % 4;
  final top = base + (extra > 0 ? 1 : 0);
  final bottom = base + (extra > 1 ? 1 : 0);
  final right = base + (extra > 2 ? 1 : 0);
  final left = base;
  double run(int n) => math.max(0, n * pitch - gap);
  final across = math.max(run(top), height * 2 + walkway);
  final down = math.max(run(right), walkway);
  final sideTop = height + gap;
  // Each side is centred, so a side with fewer stalls still looks even.
  final topLeft = (across - run(top)) / 2 + width / 2;
  final bottomLeft = (across - run(bottom)) / 2 + width / 2;
  final rightTop = sideTop + (down - run(right)) / 2 + width / 2;
  final leftTop = sideTop + (down - run(left)) / 2 + width / 2;
  return [
    for (var i = 0; i < top; i++) Spot(topLeft + i * pitch, height / 2, 0),
    for (var i = 0; i < right; i++)
      Spot(across - height / 2, rightTop + i * pitch, 90),
    for (var i = bottom - 1; i >= 0; i--)
      Spot(bottomLeft + i * pitch, sideTop + down + gap + height / 2, 180),
    for (var i = left - 1; i >= 0; i--)
      Spot(height / 2, leftTop + i * pitch, -90),
  ];
}

/// Turns the points a person tapped into a smooth line through all of them.
List<Pt> smoothLine(List<Pt> points, {int steps = 16}) {
  if (points.length < 3) return List<Pt>.of(points);
  final line = <Pt>[points.first];
  final last = points.length - 1;
  for (var i = 0; i < last; i++) {
    final a = points[math.max(0, i - 1)];
    final b = points[i];
    final c = points[i + 1];
    final d = points[math.min(last, i + 2)];
    for (var s = 1; s <= steps; s++) {
      final t = s / steps;
      line.add(Pt(
        _spline(a.x, b.x, c.x, d.x, t),
        _spline(a.y, b.y, c.y, d.y, t),
      ));
    }
  }
  return line;
}

double _spline(double a, double b, double c, double d, double t) =>
    0.5 *
    (2 * b +
        (c - a) * t +
        (2 * a - 5 * b + 4 * c - d) * t * t +
        (3 * b - a - 3 * c + d) * t * t * t);

/// The same line moved sideways. A positive value moves it to the right-hand
/// side of the walking direction.
List<Pt> offsetLine(List<Pt> line, double distance) {
  final result = <Pt>[];
  for (var i = 0; i < line.length; i++) {
    final before = line[math.max(0, i - 1)];
    final after = line[math.min(line.length - 1, i + 1)];
    final length = _distance(before, after);
    if (length == 0) continue;
    final nx = -(after.y - before.y) / length;
    final ny = (after.x - before.x) / length;
    result.add(Pt(line[i].x + nx * distance, line[i].y + ny * distance));
  }
  return result;
}

double lineLength(List<Pt> line) {
  var total = 0.0;
  for (var i = 1; i < line.length; i++) {
    total += _distance(line[i - 1], line[i]);
  }
  return total;
}

/// How many stalls fit on a line.
int lineCapacity(List<Pt> line, double width, double gap) =>
    (lineLength(line) / (width + gap)).floor();

/// Spaces stalls evenly along a line and turns each one to follow it.
List<Spot> spotsOnLine(List<Pt> line, int count, {bool flip = false}) {
  final total = lineLength(line);
  final spots = <Spot>[];
  if (count < 1 || total == 0) return spots;
  var segment = 1;
  var walked = 0.0;
  for (var i = 0; i < count; i++) {
    final target = (i + 0.5) * total / count;
    while (segment < line.length - 1 &&
        walked + _distance(line[segment - 1], line[segment]) < target) {
      walked += _distance(line[segment - 1], line[segment]);
      segment++;
    }
    final a = line[segment - 1];
    final b = line[segment];
    final length = _distance(a, b);
    final t = length == 0 ? 0.0 : (target - walked) / length;
    final angle = math.atan2(b.y - a.y, b.x - a.x) * 180 / math.pi;
    spots.add(Spot(
      a.x + (b.x - a.x) * t,
      a.y + (b.y - a.y) * t,
      normalAngle(flip ? angle + 180 : angle),
    ));
  }
  return spots;
}

/// Keeps an angle between -180 and 180.
double normalAngle(double degrees) {
  var value = degrees % 360;
  if (value > 180) value -= 360;
  return value;
}

/// The four corners of a turned rectangle.
List<Pt> corners(
    double x, double y, double width, double height, double rotation) {
  final r = rotation * math.pi / 180;
  final c = math.cos(r);
  final s = math.sin(r);
  final result = <Pt>[];
  for (final sign in const [Pt(-1, -1), Pt(1, -1), Pt(1, 1), Pt(-1, 1)]) {
    final dx = sign.x * width / 2;
    final dy = sign.y * height / 2;
    result.add(Pt(x + dx * c - dy * s, y + dx * s + dy * c));
  }
  return result;
}

/// True when two turned rectangles cover each other by more than [slack].
bool rectanglesOverlap(List<Pt> a, List<Pt> b, {double slack = 2}) {
  for (final shape in [a, b]) {
    for (var i = 0; i < 2; i++) {
      final p = shape[i];
      final q = shape[i + 1];
      final length = _distance(p, q);
      if (length == 0) continue;
      final ax = (q.x - p.x) / length;
      final ay = (q.y - p.y) / length;
      var minA = double.infinity;
      var maxA = -double.infinity;
      var minB = double.infinity;
      var maxB = -double.infinity;
      for (final c in a) {
        final v = c.x * ax + c.y * ay;
        minA = math.min(minA, v);
        maxA = math.max(maxA, v);
      }
      for (final c in b) {
        final v = c.x * ax + c.y * ay;
        minB = math.min(minB, v);
        maxB = math.max(maxB, v);
      }
      if (maxA - slack <= minB || maxB - slack <= minA) return false;
    }
  }
  return true;
}
