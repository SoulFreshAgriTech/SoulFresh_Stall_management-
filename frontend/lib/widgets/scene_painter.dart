import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/geometry.dart';
import '../core/models.dart';
import '../core/scene3d.dart';
import '../core/stall_types.dart';
import '../core/theme.dart';

/// The ground of the 3D picture, a little larger than the bazaar.
Rect? _ground(List<MapStall> stalls, List<MapItem> items) =>
    boundsOf([...items, ...stalls])?.inflate(34);

/// The space the 3D picture needs before zooming, or null if it is empty.
Rect? sceneBounds(Camera camera, List<MapStall> stalls, List<MapItem> items) {
  final ground = _ground(stalls, items);
  if (ground == null) return null;
  final hasGate = items.any((i) => i.type == 'gate');
  Rect? all;
  for (final p in [
    ground.topLeft,
    ground.topRight,
    ground.bottomRight,
    ground.bottomLeft,
  ]) {
    for (final z in [-12.0, hasGate ? 64.0 : roofBack]) {
      final q = camera.project(p.dx, p.dy, z);
      final dot = Rect.fromLTWH(q.x, q.y, 0, 0);
      all = all == null ? dot : all.expandToInclude(dot);
    }
  }
  return all;
}

/// Draws the bazaar in 3D. The shapes come from `core/scene3d.dart`.
class ScenePainter extends CustomPainter {
  ScenePainter({
    required this.camera,
    required this.stalls,
    required this.items,
    required this.scale,
    required this.offset,
    this.showStatus = true,
    this.typeOfStall,
  });

  final Camera camera;
  final List<MapStall> stalls;
  final List<MapItem> items;
  final double scale;
  final Offset offset;

  /// False while editing: stalls are then neither free nor booked.
  final bool showStatus;

  /// When set, the colour shows what a stall sells, not free or booked.
  final StallType Function(MapStall stall)? typeOfStall;

  final _paint = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = AppColors.ground);
    final ground = _ground(stalls, items);
    if (ground == null) return;
    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    canvas.scale(scale);

    _draw(
        canvas,
        groundFaces(
            camera, ground.left, ground.top, ground.right, ground.bottom));
    // Roads lie on the ground, so they come before everything that stands.
    for (final i in items) {
      if (i.isLane) {
        final line = [for (final p in i.points) Pt(p.dx, p.dy)];
        _draw(canvas, [laneFace(camera, line, i.height)]);
      } else if (i.type == 'road') {
        _draw(canvas,
            [roadFace(camera, i.x, i.y, i.width, i.height, i.rotation)]);
      }
    }
    for (final i in items) {
      if (i.type == 'road' || i.type == 'text') _label(canvas, i, 0);
    }

    final standing = <MapPiece>[
      ...stalls,
      ...items.where((i) => i.type == 'gate' || i.type == 'block'),
    ]..sort((a, b) => camera.near(a.x, a.y).compareTo(camera.near(b.x, b.y)));
    for (final piece in standing) {
      if (piece is MapStall) {
        _stall(canvas, piece);
      } else if (piece is MapItem && piece.type == 'gate') {
        _draw(
            canvas,
            gateFaces(camera, piece.x, piece.y, piece.width, piece.height,
                piece.rotation));
        _label(canvas, piece, 74);
      } else if (piece is MapItem) {
        _draw(
            canvas,
            blockFaces(camera, piece.x, piece.y, piece.width, piece.height,
                piece.rotation));
        _label(canvas, piece, 36);
      }
    }
    canvas.restore();
  }

  void _stall(Canvas canvas, MapStall stall) {
    final booked = showStatus && stall.booking != null;
    final type = typeOfStall?.call(stall);
    final look = type != null
        ? StallLook.of(type.color)
        : !showStatus
            ? StallLook.plain
            : booked
                ? StallLook.booked
                : StallLook.free;
    _draw(
        canvas,
        stallFaces(camera, stall.x, stall.y, stall.width, stall.height,
            stall.rotation, look));
    _text(
        canvas,
        stall.number,
        camera.project(stall.x, stall.y, roofMiddle),
        math.min(16, stall.height * 0.38),
        (type == null ? booked : !type.darkText) ? Colors.white : AppColors.ink,
        math.max(stall.width, stall.height));
  }

  void _label(Canvas canvas, MapItem item, double z) {
    if (item.label.isEmpty) return;
    _text(canvas, item.label, camera.project(item.x, item.y, z), 14,
        AppColors.ink, math.max(item.width, 120));
  }

  void _draw(Canvas canvas, List<Face> faces) {
    for (final face in faces) {
      canvas.drawPath(
          Path()
            ..addPolygon([for (final p in face.points) Offset(p.x, p.y)], true),
          _paint..color = Color(face.color));
    }
  }

  void _text(Canvas canvas, String text, Pt center, double fontSize,
      Color color, double maxWidth) {
    // Too small to read, as on the small maps.
    if (fontSize * scale < 5) return;
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'Mukta',
          fontSize: fontSize,
          height: 1.1,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
    painter.paint(canvas,
        Offset(center.x - painter.width / 2, center.y - painter.height / 2));
  }

  // The lists are edited in place, so always draw again.
  @override
  bool shouldRepaint(ScenePainter oldDelegate) => true;
}
