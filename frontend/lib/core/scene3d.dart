import 'dart:math' as math;

import 'geometry.dart';

/// The 3D picture of a bazaar. Plain maths and colour numbers with no Flutter
/// imports. Heights (z) use the same unit as x and y on the map.
///
/// The camera looks down from the front. [turn] turns the bazaar, in radians.
class Camera {
  const Camera(this.turn);

  final double turn;

  static const _flat = 0.64;
  static const _up = 0.77;

  /// Where a point of the bazaar appears on the picture.
  Pt project(double x, double y, [double z = 0]) => Pt(
        x * math.cos(turn) - y * math.sin(turn),
        near(x, y) * _flat - z * _up,
      );

  /// A larger value is nearer to the camera.
  double near(double x, double y) => x * math.sin(turn) + y * math.cos(turn);

  /// The opposite of [project] for a point at height [z].
  Pt unproject(double px, double py, [double z = 0]) {
    final depth = (py + z * _up) / _flat;
    return Pt(
      px * math.cos(turn) + depth * math.sin(turn),
      -px * math.sin(turn) + depth * math.cos(turn),
    );
  }
}

/// One filled shape of the picture.
class Face {
  const Face(this.points, this.color);

  final List<Pt> points;
  final int color;
}

class StallLook {
  const StallLook(
      {required this.roof,
      required this.roofEdge,
      required this.stripe,
      required this.wall,
      required this.counter});

  final int roof;
  final int roofEdge;
  final int stripe;
  final int wall;
  final int counter;

  /// A look made from one colour, used for what a stall sells.
  factory StallLook.of(int color) => StallLook(
      roof: color,
      roofEdge: shade(color, 0.3),
      stripe: shade(color, 0.12),
      wall: tint(color, 0.85),
      counter: 0xFFEEF2EC);

  static const free = StallLook(
      roof: 0xFFA6D3BC,
      roofEdge: 0xFF78B093,
      stripe: 0xFF357904,
      wall: 0xFFEAF5EE,
      counter: 0xFFEEF2EC);
  static const booked = StallLook(
      roof: 0xFF255CB8,
      roofEdge: 0xFF1B4488,
      stripe: 0xFF255CB8,
      wall: 0xFFDFE8F6,
      counter: 0xFFEEF2EC);

  /// While the structure is being edited, nothing is free or booked.
  static const plain = StallLook(
      roof: 0xFFC5D8EA,
      roofEdge: 0xFF8FB3D5,
      stripe: 0xFF699BC9,
      wall: 0xFFEFF5FA,
      counter: 0xFFEEF2EC);
}

const roofBack = 40.0;
const roofFront = 33.0;

/// The height at which taps are matched to a stall.
const roofMiddle = (roofBack + roofFront) / 2;

/// Mixes a colour with the dark text green. 0 keeps it, 1 is fully dark.
int shade(int color, double amount) {
  int mix(int shift, int dark) {
    final c = (color >> shift) & 0xFF;
    return (c + (dark - c) * amount).round().clamp(0, 255).toInt() << shift;
  }

  return (color & 0xFF000000) | mix(16, 0x00) | mix(8, 0x23) | mix(0, 0x00);
}

/// Mixes a colour with white. 0 keeps it, 1 is white.
int tint(int color, double amount) {
  int mix(int shift) {
    final c = (color >> shift) & 0xFF;
    return (c + (255 - c) * amount).round().clamp(0, 255).toInt() << shift;
  }

  return (color & 0xFF000000) | mix(16) | mix(8) | mix(0);
}

/// A piece with its own directions: `at(0, 1)` is the middle of the front.
class _Local {
  _Local(this.camera, this.x, this.y, this.width, this.height, double degrees)
      : _c = math.cos(degrees * math.pi / 180),
        _s = math.sin(degrees * math.pi / 180);

  final Camera camera;
  final double x;
  final double y;
  final double width;
  final double height;
  final double _c;
  final double _s;

  Pt world(double u, double v) => Pt(x + u * _c - v * _s, y + u * _s + v * _c);

  Pt at(double u, double v, double z) {
    final p = world(u, v);
    return camera.project(p.x, p.y, z);
  }

  /// How far this direction points towards the camera, from -1 to 1.
  double facing(double u, double v) =>
      camera.near(u * _c - v * _s, u * _s + v * _c);

  /// How far this direction points to the right of the picture.
  double toRight(double u, double v) =>
      camera.project(u * _c - v * _s, u * _s + v * _c).x;

  /// A box from (u1, v1) to (u2, v2). Hidden sides are left out.
  List<Face> box(double u1, double v1, double u2, double v2, double z1,
      double z2, int color) {
    final faces = <Face>[];
    void side(
        double nu, double nv, double au, double av, double bu, double bv) {
      if (facing(nu, nv) <= 0.001) return;
      faces.add(Face([
        at(au, av, z1),
        at(bu, bv, z1),
        at(bu, bv, z2),
        at(au, av, z2),
      ], shade(color, 0.13 + 0.09 * toRight(nu, nv))));
    }

    side(0, -1, u1, v1, u2, v1);
    side(1, 0, u2, v1, u2, v2);
    side(0, 1, u2, v2, u1, v2);
    side(-1, 0, u1, v2, u1, v1);
    faces.add(Face([
      at(u1, v1, z2),
      at(u2, v1, z2),
      at(u2, v2, z2),
      at(u1, v2, z2),
    ], color));
    return faces;
  }

  /// A shape lying on the ground.
  Face flat(double grow, double shift, int color) {
    final a = width / 2 + grow;
    final b = height / 2 + grow;
    return Face([
      for (final (u, v) in [(-a, -b), (a, -b), (a, b), (-a, b)])
        () {
          final p = world(u, v);
          return camera.project(p.x + shift, p.y + shift);
        }(),
    ], color);
  }
}

/// A market stall: back wall, counter, posts and a sloping striped roof.
/// The faces are in drawing order.
List<Face> stallFaces(Camera camera, double x, double y, double width,
    double height, double rotation, StallLook look) {
  final s = _Local(camera, x, y, width, height, rotation);
  final a = width / 2 - 2;
  final b = height / 2 - 2;
  const wood = 0xFF8A9C8E;

  final wall = s.box(-a, -b, a, -b + 4, 0, roofBack - 2, look.wall);
  final counter = s.box(-a + 2, b - 11, a - 2, b - 2, 0, 15, look.counter);
  List<Face> post(double u) => s.box(u - 1, b - 3, u + 1, b - 1, 0, 34, wood);
  final leftFirst = s.facing(1, 0) > 0;
  final posts = leftFirst
      ? [...post(-a + 1), ...post(a - 1)]
      : [...post(a - 1), ...post(-a + 1)];
  // From behind, the wall hides the counter.
  final inside = s.facing(0, 1) > 0
      ? [...wall, ...counter, ...posts]
      : [...counter, ...posts, ...wall];

  final r = width / 2 + 1;
  final back = -height / 2;
  final front = height / 2 + 3;
  final edges = <Face>[];
  if (s.facing(0, 1) > 0) {
    // The hanging front of the awning, in stripes.
    final count = math.max(3, (width / 8).round());
    final step = r * 2 / count;
    for (var i = 0; i < count; i++) {
      final u = -r + i * step;
      edges.add(Face([
        s.at(u, front, roofFront),
        s.at(u + step, front, roofFront),
        s.at(u + step, front, roofFront - 8),
        s.at(u + step / 2, front, roofFront - 11),
        s.at(u, front, roofFront - 8),
      ], i.isEven ? look.stripe : 0xFFFFFFFF));
    }
  } else {
    edges.add(Face([
      s.at(-r, back, roofBack),
      s.at(r, back, roofBack),
      s.at(r, back, roofBack - 4),
      s.at(-r, back, roofBack - 4),
    ], look.roofEdge));
  }
  for (final u in [-r, r]) {
    if (s.facing(u.sign, 0) <= 0.001) continue;
    edges.add(Face([
      s.at(u, back, roofBack),
      s.at(u, front, roofFront),
      s.at(u, front, roofFront - 4),
      s.at(u, back, roofBack - 4),
    ], look.roofEdge));
  }

  return [
    s.flat(0, 5, 0x1F002300),
    ...inside,
    ...edges,
    Face([
      s.at(-r, back, roofBack),
      s.at(r, back, roofBack),
      s.at(r, front, roofFront),
      s.at(-r, front, roofFront),
    ], look.roof),
  ];
}

/// Two pillars with a beam across them.
List<Face> gateFaces(Camera camera, double x, double y, double width,
    double height, double rotation) {
  final s = _Local(camera, x, y, width, height, rotation);
  final a = width / 2;
  final b = math.min(height / 2, 8.0);
  const color = 0xFF699BC9;
  final left = s.box(-a, -b, -a + 10, b, 0, 50, color);
  final right = s.box(a - 10, -b, a, b, 0, 50, color);
  return [
    s.flat(0, 5, 0x14002300),
    ...s.facing(1, 0) > 0 ? [...left, ...right] : [...right, ...left],
    ...s.box(-a - 3, -b - 1, a + 3, b + 1, 50, 64, color),
  ];
}

/// A plain building or pillar.
List<Face> blockFaces(Camera camera, double x, double y, double width,
    double height, double rotation) {
  final s = _Local(camera, x, y, width, height, rotation);
  return [
    s.flat(0, 6, 0x1F002300),
    ...s.box(-width / 2, -height / 2, width / 2, height / 2, 0, 36, 0xFFCAD6CE),
  ];
}

/// A straight road.
Face roadFace(Camera camera, double x, double y, double width, double height,
        double rotation) =>
    _Local(camera, x, y, width, height, rotation).flat(0, 0, 0xFFD9E0DB);

/// A road that follows a line.
Face laneFace(Camera camera, List<Pt> line, double width) {
  final left = offsetLine(line, -width / 2);
  final right = offsetLine(line, width / 2);
  return Face([
    for (final p in left) camera.project(p.x, p.y),
    for (final p in right.reversed) camera.project(p.x, p.y),
  ], 0xFFD9E0DB);
}

/// The raised ground below the whole bazaar.
List<Face> groundFaces(
    Camera camera, double left, double top, double right, double bottom) {
  final s = _Local(camera, (left + right) / 2, (top + bottom) / 2, right - left,
      bottom - top, 0);
  final a = s.width / 2;
  final b = s.height / 2;
  return s.box(-a, -b, a, b, -12, 0, 0xFFEFF3F0);
}
