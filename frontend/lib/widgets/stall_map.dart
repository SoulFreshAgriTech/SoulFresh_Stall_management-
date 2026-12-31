import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/scene3d.dart';
import '../core/stall_types.dart';
import '../core/theme.dart';
import 'scene_painter.dart';

/// Draws any bazaar: stalls, roads, gates and labels at their saved positions.
/// Drag to move around, pinch or use the mouse wheel to zoom.
class StallMap extends StatefulWidget {
  const StallMap({
    super.key,
    required this.stalls,
    required this.items,
    this.selected = const {},
    this.draft = const [],
    this.editing = false,
    this.typeOfStall,
    this.onTapPiece,
    this.onTapEmpty,
    this.onGrab,
    this.onDrag,
  });

  final List<MapStall> stalls;
  final List<MapItem> items;
  final Set<MapPiece> selected;

  /// Points of a line that is being drawn.
  final List<Offset> draft;
  final bool editing;

  /// When set, stalls are coloured by what they sell.
  final StallType Function(MapStall stall)? typeOfStall;
  final ValueChanged<MapPiece>? onTapPiece;
  final ValueChanged<Offset>? onTapEmpty;
  final ValueChanged<MapPiece>? onGrab;
  final ValueChanged<Offset>? onDrag;

  @override
  State<StallMap> createState() => StallMapState();
}

class StallMapState extends State<StallMap> {
  double _scale = 1;
  Offset _offset = Offset.zero;
  Size _size = Size.zero;
  bool _needsFit = true;

  /// Editing starts in the top view, where stalls can be placed exactly.
  late bool _threeD = !widget.editing;
  Camera _camera = const Camera(-0.5);

  /// In 3D the structure can be looked at, but not changed.
  bool get _canEdit => widget.editing && !_threeD;

  Offset _down = Offset.zero;
  Offset _last = Offset.zero;
  Offset _anchor = Offset.zero;
  double _startScale = 1;
  bool _draggingPiece = false;

  /// Shows the whole bazaar.
  void fit() => setState(() => _needsFit = true);

  void zoomBy(double factor) =>
      setState(() => _zoomAt(_size.center(Offset.zero), factor));

  void _zoomAt(Offset point, double factor) {
    final world = _toWorld(point);
    _scale = (_scale * factor).clamp(0.05, 5.0).toDouble();
    _offset = point - world * _scale;
  }

  void _fitNow() {
    final bounds = _threeD
        ? sceneBounds(_camera, widget.stalls, widget.items)
        : boundsOf([...widget.items, ...widget.stalls])?.inflate(36);
    if (bounds == null) {
      _scale = 1;
      _offset = Offset(_size.width / 2 - 200, _size.height / 2 - 150);
    } else {
      final area = _threeD ? bounds.inflate(10) : bounds;
      _scale = math
          .min(_size.width / area.width, _size.height / area.height)
          .clamp(0.05, 1.8)
          .toDouble();
      _offset = _size.center(Offset.zero) - area.center * _scale;
    }
    _needsFit = false;
  }

  void _show3D(bool on) => setState(() {
        _threeD = on;
        _needsFit = true;
      });

  void _turnBy(double radians) => setState(() {
        _camera = Camera(_camera.turn + radians);
        _needsFit = true;
      });

  Offset _toWorld(Offset p) => (p - _offset) / _scale;

  MapPiece? _pieceAt(Offset screen) {
    final p = _toWorld(screen);
    // Fingers need a bigger target than the drawing when zoomed out.
    final reach = 12 / _scale;
    if (_threeD) {
      // A tap on the roof comes first, then a tap on the front of the stall.
      for (final z in [roofMiddle, 8.0]) {
        final q = _camera.unproject(p.dx, p.dy, z);
        final stall = _nearestStall(Offset(q.x, q.y), reach);
        if (stall != null) return stall;
      }
      return null;
    }
    final nearest = _nearestStall(p, reach);
    if (nearest != null || !widget.editing) return nearest;
    for (final item in widget.items.reversed) {
      if (item.isLane) {
        if (_distanceToLane(item, p) <= math.max(item.height / 2, reach)) {
          return item;
        }
      } else if (_insideDistance(item, p, reach) < double.infinity) {
        return item;
      }
    }
    return null;
  }

  MapStall? _nearestStall(Offset p, double reach) {
    MapStall? nearest;
    var best = double.infinity;
    for (final stall in widget.stalls) {
      final d = _insideDistance(stall, p, reach);
      if (d < best) {
        best = d;
        nearest = stall;
      }
    }
    return nearest;
  }

  double _insideDistance(MapPiece piece, Offset p, double reach) {
    final r = -piece.rotation * math.pi / 180;
    final d = p - Offset(piece.x, piece.y);
    final x = d.dx * math.cos(r) - d.dy * math.sin(r);
    final y = d.dx * math.sin(r) + d.dy * math.cos(r);
    final inside = x.abs() <= math.max(piece.width / 2, reach) &&
        y.abs() <= math.max(piece.height / 2, reach);
    return inside ? d.distance : double.infinity;
  }

  double _distanceToLane(MapItem lane, Offset p) {
    var best = double.infinity;
    for (var i = 1; i < lane.points.length; i++) {
      final a = lane.points[i - 1];
      final ab = lane.points[i] - a;
      final length = ab.distanceSquared;
      final ap = p - a;
      final t = length == 0
          ? 0.0
          : ((ap.dx * ab.dx + ap.dy * ab.dy) / length)
              .clamp(0.0, 1.0)
              .toDouble();
      best = math.min(best, (p - (a + ab * t)).distance);
    }
    return best;
  }

  void _onScaleStart(ScaleStartDetails d) {
    _startScale = _scale;
    _anchor = _toWorld(d.localFocalPoint);
    _last = d.localFocalPoint;
    _draggingPiece = false;
    if (_canEdit && widget.onDrag != null && d.pointerCount == 1) {
      final piece = _pieceAt(_down);
      if (piece != null) {
        _draggingPiece = true;
        widget.onGrab?.call(piece);
      }
    }
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    if (_draggingPiece) {
      widget.onDrag?.call((d.localFocalPoint - _last) / _scale);
      _last = d.localFocalPoint;
      return;
    }
    setState(() {
      _scale = (_startScale * d.scale).clamp(0.05, 5.0).toDouble();
      _offset = d.localFocalPoint - _anchor * _scale;
    });
  }

  void _onTapUp(TapUpDetails d) {
    if (widget.editing && _threeD) return;
    final piece = _pieceAt(d.localPosition);
    if (piece != null && widget.onTapPiece != null) {
      widget.onTapPiece!(piece);
    } else {
      widget.onTapEmpty?.call(_toWorld(d.localPosition));
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final size = constraints.biggest;
      if (size != _size) {
        _size = size;
        _needsFit = true;
      }
      if (_needsFit && !_size.isEmpty) _fitNow();
      final booked = widget.stalls.where((s) => s.booking != null).length;

      return Stack(children: [
        Positioned.fill(
          child: Listener(
            onPointerDown: (e) => _down = e.localPosition,
            onPointerSignal: (e) {
              if (e is PointerScrollEvent) {
                setState(() =>
                    _zoomAt(e.localPosition, e.scrollDelta.dy > 0 ? 0.9 : 1.1));
              }
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onScaleStart: _onScaleStart,
              onScaleUpdate: _onScaleUpdate,
              onTapUp: _onTapUp,
              child: Semantics(
                label: 'Bazaar map with ${widget.stalls.length} stalls, '
                    '$booked booked. Use the list view for a text version.',
                child: ClipRect(
                  child: CustomPaint(
                    size: Size.infinite,
                    painter: _threeD
                        ? ScenePainter(
                            camera: _camera,
                            stalls: widget.stalls,
                            items: widget.items,
                            scale: _scale,
                            offset: _offset,
                            showStatus: !widget.editing,
                            typeOfStall: widget.typeOfStall,
                          )
                        : _MapPainter(
                            stalls: widget.stalls,
                            items: widget.items,
                            selected: widget.selected,
                            draft: widget.draft,
                            editing: widget.editing,
                            typeOfStall: widget.typeOfStall,
                            scale: _scale,
                            offset: _offset,
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (widget.editing && _threeD)
          Positioned(
            left: 12,
            top: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.line),
              ),
              child: const Text('3D preview. Use the top view to edit.'),
            ),
          ),
        Positioned(
          right: 12,
          top: 12,
          child: Material(
            color: AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: AppColors.line),
            ),
            child: Column(children: [
              IconButton(
                tooltip: _threeD ? 'Top view' : '3D view',
                onPressed: () => _show3D(!_threeD),
                icon: Icon(_threeD ? Icons.grid_view : Icons.view_in_ar),
              ),
              if (_threeD) ...[
                IconButton(
                  tooltip: 'Turn left',
                  onPressed: () => _turnBy(math.pi / 6),
                  icon: const Icon(Icons.rotate_left),
                ),
                IconButton(
                  tooltip: 'Turn right',
                  onPressed: () => _turnBy(-math.pi / 6),
                  icon: const Icon(Icons.rotate_right),
                ),
              ],
              IconButton(
                tooltip: 'Zoom in',
                onPressed: () => zoomBy(1.3),
                icon: const Icon(Icons.add),
              ),
              IconButton(
                tooltip: 'Zoom out',
                onPressed: () => zoomBy(1 / 1.3),
                icon: const Icon(Icons.remove),
              ),
              IconButton(
                tooltip: 'Show whole bazaar',
                onPressed: fit,
                icon: const Icon(Icons.fit_screen_outlined),
              ),
            ]),
          ),
        ),
      ]);
    });
  }
}

/// The whole bazaar as a still 3D picture, for cards.
class StallMapPicture extends StatelessWidget {
  const StallMapPicture({super.key, required this.stalls, required this.items});

  final List<MapStall> stalls;
  final List<MapItem> items;

  @override
  Widget build(BuildContext context) {
    const camera = Camera(-0.5);
    final area = sceneBounds(camera, stalls, items)?.inflate(8);
    if (area == null) return const ColoredBox(color: AppColors.ground);
    return Semantics(
      label: 'Small map with ${stalls.length} stalls',
      child: LayoutBuilder(builder: (context, box) {
        final size = box.biggest;
        final scale = math.min(
            1.0, math.min(size.width / area.width, size.height / area.height));
        return ClipRect(
          child: CustomPaint(
            size: size,
            painter: ScenePainter(
              camera: camera,
              stalls: stalls,
              items: items,
              scale: scale,
              offset: size.center(Offset.zero) - area.center * scale,
            ),
          ),
        );
      }),
    );
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter({
    required this.stalls,
    required this.items,
    required this.selected,
    required this.draft,
    required this.editing,
    required this.typeOfStall,
    required this.scale,
    required this.offset,
  });

  final List<MapStall> stalls;
  final List<MapItem> items;
  final Set<MapPiece> selected;
  final List<Offset> draft;
  final bool editing;
  final StallType Function(MapStall stall)? typeOfStall;
  final double scale;
  final Offset offset;

  static const _road = Color(0xFFDEE4E0);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = AppColors.ground);
    if (editing) _paintGrid(canvas, size);
    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    canvas.scale(scale);
    for (final item in items) {
      _paintItem(canvas, item);
    }
    // Back to front, so nearer stalls stand in front of the ones behind.
    final ordered = List<MapStall>.of(stalls)
      ..sort((a, b) => a.y.compareTo(b.y));
    for (final stall in ordered) {
      _paintStall(canvas, stall);
    }
    _paintDraft(canvas);
    canvas.restore();
  }

  void _paintGrid(Canvas canvas, Size size) {
    var step = 50 * scale;
    while (step < 24) {
      step *= 2;
    }
    final paint = Paint()
      ..color = AppColors.line
      ..strokeWidth = 1;
    for (var x = offset.dx % step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = offset.dy % step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  void _paintItem(Canvas canvas, MapItem item) {
    final isSelected = selected.contains(item);
    if (item.isLane) {
      final path = Path()..addPolygon(item.points, false);
      Paint stroke(Color color, double width) => Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      if (isSelected) {
        canvas.drawPath(path, stroke(AppColors.ink, item.height + 8));
      }
      canvas.drawPath(path, stroke(_road, item.height));
      return;
    }

    if (item.type == 'gate') {
      _paintBlock(canvas, item, AppColors.gateEdge, 4);
    } else if (item.type == 'block') {
      _paintBlock(canvas, item, AppColors.blockEdge, 4);
    }
    canvas.save();
    canvas.translate(item.x, item.y);
    canvas.rotate(item.rotation * math.pi / 180);
    final rect = Rect.fromCenter(
        center: Offset.zero, width: item.width, height: item.height);
    final shape = RRect.fromRectAndRadius(rect, const Radius.circular(6));
    if (item.type != 'text') {
      final color = switch (item.type) {
        'road' => _road,
        'gate' => AppColors.steel,
        _ => AppColors.block,
      };
      canvas.drawRRect(shape, Paint()..color = color);
    }
    if (isSelected) _paintSelection(canvas, shape);
    final upsideDown = item.rotation.abs() > 90;
    if (upsideDown) canvas.rotate(math.pi);
    if (item.label.isNotEmpty) {
      _paintText(canvas, item.label, Offset.zero, 14, AppColors.ink,
          math.max(item.width - 8, 20));
    }
    canvas.restore();
  }

  void _paintStall(Canvas canvas, MapStall stall) {
    final isBooked = stall.booking != null;
    final type = typeOfStall?.call(stall);
    final strong = type != null
        ? Color(shade(type.color, 0.3))
        : editing
            ? AppColors.royal
            : isBooked
                ? AppColors.booked
                : AppColors.free;
    final face = type != null
        ? Color(type.color)
        : editing
            ? AppColors.blueSoft
            : isBooked
                ? AppColors.booked
                : AppColors.freeSoft;
    final side = type != null
        ? Color(shade(type.color, 0.4))
        : editing
            ? AppColors.steel
            : isBooked
                ? AppColors.bookedDeep
                : AppColors.freeEdge;
    _paintBlock(canvas, stall, side, _stallDepth);

    canvas.save();
    canvas.translate(stall.x, stall.y);
    canvas.rotate(stall.rotation * math.pi / 180);
    final rect = Rect.fromCenter(
        center: Offset.zero, width: stall.width, height: stall.height);
    final shape = RRect.fromRectAndRadius(rect, const Radius.circular(5));
    canvas.drawRRect(shape, Paint()..color = face);

    // The striped awning marks the front of the stall.
    final awning = stall.height * 0.24;
    final top = rect.bottom - awning;
    canvas.save();
    canvas.clipRRect(shape);
    canvas.drawRect(Rect.fromLTRB(rect.left, top, rect.right, rect.bottom),
        Paint()..color = AppColors.surface);
    final stripes = math.max(3, (stall.width / 8).round());
    final stripe = stall.width / stripes;
    for (var i = 0; i < stripes; i += 2) {
      canvas.drawRect(
          Rect.fromLTWH(rect.left + i * stripe, top, stripe, awning),
          Paint()..color = strong);
    }
    canvas.restore();

    canvas.drawRRect(
        shape,
        Paint()
          ..color = strong
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5);
    if (selected.contains(stall)) _paintSelection(canvas, shape);

    // The number stays upright however the stall is turned.
    canvas.translate(0, -awning / 2);
    canvas.rotate(-stall.rotation * math.pi / 180);
    _paintText(
      canvas,
      stall.number,
      Offset.zero,
      math.min(15, stall.height * 0.38),
      (type == null ? !editing && isBooked : !type.darkText)
          ? Colors.white
          : AppColors.ink,
      math.max(stall.width, stall.height),
    );
    canvas.restore();
  }

  static const _stallDepth = 3.0;

  /// The shadow and the solid sides below a stall or gate.
  void _paintBlock(Canvas canvas, MapPiece piece, Color side, double depth) {
    final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(
            center: Offset.zero, width: piece.width, height: piece.height),
        const Radius.circular(5));
    void layer(double dx, double dy, Paint paint) {
      canvas.save();
      canvas.translate(piece.x + dx, piece.y + dy);
      canvas.rotate(piece.rotation * math.pi / 180);
      canvas.drawRRect(rect, paint);
      canvas.restore();
    }

    layer(4, depth + 4, Paint()..color = const Color(0x24002300));
    final paint = Paint()..color = side;
    for (var d = depth; d > 0; d--) {
      layer(0, d, paint);
    }
  }

  void _paintSelection(Canvas canvas, RRect shape) {
    canvas.drawRRect(
        shape.inflate(4),
        Paint()
          ..color = AppColors.ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3);
  }

  void _paintDraft(Canvas canvas) {
    if (draft.isEmpty) return;
    final line = Paint()
      ..color = AppColors.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3 / scale;
    canvas.drawPath(Path()..addPolygon(draft, false), line);
    for (final p in draft) {
      canvas.drawCircle(p, 7 / scale, Paint()..color = AppColors.ink);
      canvas.drawCircle(p, 3 / scale, Paint()..color = Colors.white);
    }
  }

  void _paintText(Canvas canvas, String text, Offset center, double fontSize,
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
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
    painter.paint(
        canvas, center - Offset(painter.width / 2, painter.height / 2));
  }

  // The lists are edited in place, so always draw again.
  @override
  bool shouldRepaint(_MapPainter oldDelegate) => true;
}
