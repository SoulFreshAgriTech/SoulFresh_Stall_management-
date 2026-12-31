import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/geometry.dart';
import '../core/models.dart';
import '../core/theme.dart';
import '../widgets/common.dart';

typedef StallPlan = ({List<MapStall> stalls, List<MapItem> items});
typedef PieceEdit = ({String text, int tables, double width, double height});

enum StallShape {
  line('One straight line'),
  road('Two straight lines'),
  l('L shape'),
  square('Square'),
  u('U shape'),
  curve('Curve'),
  circle('Circle'),
  rows('Many rows');

  const StallShape(this.label);

  final String label;

  /// Where the stalls go. [rows] uses its own numbers instead of [count].
  List<Spot> spots({
    required int count,
    required double width,
    required double height,
    required double gap,
    int rows = 3,
    int perRow = 5,
    int walkwayEvery = 1,
  }) =>
      switch (this) {
        StallShape.line => rowSpots(
            rows: 1,
            perRow: count,
            width: width,
            height: height,
            gap: gap,
            walkwayEvery: 1),
        StallShape.road => roadSpots(
            count: count, width: width, height: height, gap: gap, road: 68),
        StallShape.l =>
          lSpots(count: count, width: width, height: height, gap: gap),
        StallShape.square =>
          squareSpots(count: count, width: width, height: height, gap: gap),
        StallShape.u =>
          uSpots(count: count, width: width, height: height, gap: gap),
        StallShape.curve => arcSpots(
            count: count, width: width, height: height, gap: gap, degrees: 140),
        StallShape.circle =>
          arcSpots(count: count, width: width, height: height, gap: gap),
        StallShape.rows => rowSpots(
            rows: rows,
            perRow: perRow,
            width: width,
            height: height,
            gap: gap,
            walkwayEvery: walkwayEvery),
      };
}

/// First free number for a prefix: with A1 to A12 on the map, "A" gives 13.
int nextNumber(List<MapStall> stalls, String prefix) {
  var highest = 0;
  final start = prefix.toLowerCase();
  for (final s in stalls) {
    final number = s.number.toLowerCase();
    if (!number.startsWith(start)) continue;
    final n = int.tryParse(number.substring(start.length));
    if (n != null && n > highest) highest = n;
  }
  return highest + 1;
}

Future<StallPlan?> showAddStalls(
        BuildContext context, List<MapStall> existing) =>
    _sheet<StallPlan>(context, _StallsSheet(existing: existing));

Future<StallPlan?> showLineStalls(
        BuildContext context, List<MapStall> existing, List<Pt> line) =>
    _sheet<StallPlan>(context, _StallsSheet(existing: existing, line: line));

Future<MapItem?> showAddItem(BuildContext context) =>
    _sheet<MapItem>(context, const _ItemSheet());

Future<PieceEdit?> showEditPiece(
        BuildContext context, MapPiece piece, List<MapStall> stalls) =>
    _sheet<PieceEdit>(context, _PieceSheet(piece: piece, stalls: stalls));

Future<T?> _sheet<T>(BuildContext context, Widget child) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (context) => SafeArea(
        child: Padding(
          // Keeps the fields above the keyboard.
          padding:
              EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: child,
          ),
        ),
      ),
    );

class _StallsSheet extends StatefulWidget {
  const _StallsSheet({required this.existing, this.line});

  final List<MapStall> existing;

  /// Set when stalls must follow a line the admin has drawn.
  final List<Pt>? line;

  @override
  State<_StallsSheet> createState() => _StallsSheetState();
}

class _StallsSheetState extends State<_StallsSheet> {
  final _prefix = TextEditingController(text: 'A');
  StallShape _shape = StallShape.line;
  int _rows = 4;
  int _perRow = 10;
  int _count = 20;
  int _tables = 4;
  int _width = 50;
  int _height = 40;
  int _gap = 6;
  int _walkwayEvery = 2;
  bool _bothSides = true;
  bool _drawRoad = true;

  static const _road = 60.0;

  bool get _onLine => widget.line != null;
  double get _w => _width.toDouble();
  double get _h => _height.toDouble();

  @override
  void initState() {
    super.initState();
    if (_onLine) _count = _capacity.clamp(1, 300).toInt();
  }

  @override
  void dispose() {
    _prefix.dispose();
    super.dispose();
  }

  /// The one or two lines on which stall centres are placed.
  List<List<Pt>> get _tracks {
    final line = widget.line!;
    if (!_bothSides) return [line];
    final distance = _road / 2 + _h / 2 + 4;
    return [offsetLine(line, -distance), offsetLine(line, distance)];
  }

  int get _capacity => _tracks.fold<int>(
      0, (sum, track) => sum + lineCapacity(track, _w, _gap.toDouble()));

  List<Spot> _spots() {
    final gap = _gap.toDouble();
    if (_onLine) {
      final tracks = _tracks;
      if (tracks.length == 1) return spotsOnLine(tracks[0], _count);
      // Share the stalls by the room on each side.
      final roomA = lineCapacity(tracks[0], _w, gap);
      final roomB = lineCapacity(tracks[1], _w, gap);
      if (roomA + roomB == 0) return const [];
      var a = (_count * roomA / (roomA + roomB)).round();
      if (a > roomA) a = roomA;
      if (_count - a > roomB) a = _count - roomB;
      return [
        ...spotsOnLine(tracks[0], a),
        ...spotsOnLine(tracks[1], _count - a, flip: true),
      ];
    }
    return _shape.spots(
        count: _count,
        width: _w,
        height: _h,
        gap: gap,
        rows: _rows,
        perRow: _perRow,
        walkwayEvery: _walkwayEvery);
  }

  /// Why these stalls cannot be added, or null. The server keeps positions up
  /// to 10,000 and 2,000 stalls in one bazaar.
  String? _problem(List<Spot> spots) {
    if (spots.isEmpty) return 'This line is too short for a stall.';
    if (widget.existing.length + spots.length > 2000) {
      return 'One bazaar can have up to 2,000 stalls.';
    }
    final xs = spots.map((s) => s.x);
    final ys = spots.map((s) => s.y);
    final wide = xs.reduce(math.max) - xs.reduce(math.min);
    final tall = ys.reduce(math.max) - ys.reduce(math.min);
    return math.max(wide, tall) > 9500
        ? 'This shape is too long for one map. Use fewer or narrower stalls.'
        : null;
  }

  int get _total =>
      !_onLine && _shape == StallShape.rows ? _rows * _perRow : _count;

  List<MapItem> _roads() {
    if (_onLine) {
      if (!_drawRoad || !_bothSides) return const [];
      final points = [for (final p in widget.line!) Offset(p.x, p.y)];
      return [
        MapItem('lane')
          ..x = points.first.dx
          ..y = points.first.dy
          ..height = _road
          ..points = points,
      ];
    }
    if (_shape != StallShape.road) return const [];
    final length = (_count / 2).ceil() * (_w + _gap) - _gap;
    return [
      MapItem('road')
        ..x = length / 2
        ..y = _h + 4 + _road / 2
        ..width = length
        ..height = _road,
    ];
  }

  void _add() {
    final spots = _spots();
    if (_problem(spots) != null) return;
    final prefix = _prefix.text.trim();
    var number = nextNumber(widget.existing, prefix);
    final stalls = [
      for (final spot in spots)
        MapStall(number: '$prefix${number++}', tables: _tables)
          ..x = spot.x
          ..y = spot.y
          ..rotation = spot.rotation
          ..width = _w
          ..height = _h,
    ];
    Navigator.pop(context, (stalls: stalls, items: _roads()));
  }

  /// A smaller stall or gap changes how many fit on a drawn line.
  void _resize(VoidCallback work) => setState(() {
        work();
        if (_onLine) {
          final room = _capacity < 1 ? 1 : _capacity;
          if (_count > room) _count = room;
        }
      });

  @override
  Widget build(BuildContext context) {
    final first = nextNumber(widget.existing, _prefix.text.trim());
    final prefix = _prefix.text.trim();
    final last = first + _total - 1;
    final spots = _spots();
    final problem = _problem(spots);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(_onLine ? 'Stalls along your line' : 'Add stalls',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        if (_onLine) ...[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Stalls on both sides'),
            value: _bothSides,
            onChanged: (v) => _resize(() => _bothSides = v),
          ),
          if (_bothSides)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Draw the road between them'),
              value: _drawRoad,
              onChanged: (v) => setState(() => _drawRoad = v),
            ),
        ] else
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final shape in StallShape.values)
              _ShapeTile(
                shape: shape,
                selected: _shape == shape,
                onTap: () => setState(() => _shape = shape),
              ),
          ]),
        const SizedBox(height: 16),
        Container(
          height: 130,
          decoration: BoxDecoration(
            color: AppColors.ground,
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.all(12),
          child: Semantics(
            label: 'Preview of $_total stalls',
            child: CustomPaint(
              size: Size.infinite,
              painter: _SpotsPainter(spots, _w, _h, AppColors.forest),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (!_onLine && _shape == StallShape.rows) ...[
          CountField(
              label: 'Rows',
              value: _rows,
              max: 40,
              onChanged: (v) => setState(() => _rows = v)),
          CountField(
              label: 'Stalls in each row',
              value: _perRow,
              max: 60,
              onChanged: (v) => setState(() => _perRow = v)),
          CountField(
              label: 'Walkway after every (rows)',
              value: _walkwayEvery,
              max: 10,
              onChanged: (v) => setState(() => _walkwayEvery = v)),
        ] else ...[
          CountField(
              label: 'Number of stalls',
              value: _count,
              min: _onLine ? 1 : 3,
              max: _onLine ? (_capacity < 1 ? 1 : _capacity) : 300,
              onChanged: (v) => setState(() => _count = v)),
          if (_onLine)
            Text('Up to $_capacity fit on this line.',
                style: const TextStyle(color: AppColors.muted)),
        ],
        CountField(
            label: 'Tables in each stall',
            value: _tables,
            onChanged: (v) => setState(() => _tables = v)),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Stall size on the map'),
          children: [
            CountField(
                label: 'Width',
                value: _width,
                min: 20,
                max: 200,
                step: 5,
                onChanged: (v) => _resize(() => _width = v)),
            CountField(
                label: 'Depth',
                value: _height,
                min: 20,
                max: 200,
                step: 5,
                onChanged: (v) => _resize(() => _height = v)),
            CountField(
                label: 'Gap between stalls',
                value: _gap,
                min: 0,
                max: 60,
                step: 2,
                onChanged: (v) => _resize(() => _gap = v)),
          ],
        ),
        const SizedBox(height: 8),
        Field(
          label: 'Letter before the number',
          controller: _prefix,
          maxLength: 10,
          onChanged: (_) => setState(() {}),
        ),
        Text('$_total stalls: $prefix$first to $prefix$last',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        if (problem != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child:
                Text(problem, style: const TextStyle(color: AppColors.error)),
          ),
        const SizedBox(height: 16),
        FilledButton(
            onPressed: problem == null ? _add : null,
            child: Text('Add $_total stalls to the map')),
      ],
    );
  }
}

/// A shape to choose, drawn with a few stalls.
class _ShapeTile extends StatelessWidget {
  const _ShapeTile(
      {required this.shape, required this.selected, required this.onTap});

  final StallShape shape;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final count = switch (shape) {
      StallShape.line => 6,
      StallShape.road => 10,
      StallShape.l || StallShape.curve => 8,
      StallShape.u => 9,
      _ => 12,
    };
    final corners = BorderRadius.circular(14);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.mintSoft : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: corners,
          side: BorderSide(
              color: selected ? AppColors.forest : AppColors.line,
              width: selected ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: corners,
          onTap: onTap,
          child: SizedBox(
            width: 112,
            height: 98,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 6),
              child: Column(children: [
                Expanded(
                  child: CustomPaint(
                    size: Size.infinite,
                    painter: _SpotsPainter(
                        shape.spots(
                            count: count, width: 50, height: 40, gap: 8),
                        50,
                        40,
                        selected ? AppColors.forest : AppColors.royal),
                  ),
                ),
                const SizedBox(height: 6),
                Text(shape.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Draws stall positions small enough to fit the space.
class _SpotsPainter extends CustomPainter {
  _SpotsPainter(this.spots, this.width, this.height, this.color);

  final List<Spot> spots;
  final double width;
  final double height;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (spots.isEmpty || size.isEmpty) return;
    var left = double.infinity;
    var top = double.infinity;
    var right = -double.infinity;
    var bottom = -double.infinity;
    for (final s in spots) {
      for (final c in corners(s.x, s.y, width, height, s.rotation)) {
        left = math.min(left, c.x);
        right = math.max(right, c.x);
        top = math.min(top, c.y);
        bottom = math.max(bottom, c.y);
      }
    }
    final scale = math.min(0.5,
        math.min(size.width / (right - left), size.height / (bottom - top)));
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    canvas.translate(-(left + right) / 2, -(top + bottom) / 2);
    final box = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: width, height: height),
        const Radius.circular(6));
    final paint = Paint()..color = color;
    for (final s in spots) {
      canvas.save();
      canvas.translate(s.x, s.y);
      canvas.rotate(s.rotation * math.pi / 180);
      canvas.drawRRect(box, paint);
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SpotsPainter oldDelegate) => true;
}

class _ItemSheet extends StatefulWidget {
  const _ItemSheet();

  @override
  State<_ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends State<_ItemSheet> {
  static const _types = {
    'road': 'Road',
    'gate': 'Gate',
    'block': 'Building or pillar',
    'text': 'Label',
  };
  static const _sizes = {
    'road': Size(500, 60),
    'gate': Size(100, 30),
    'block': Size(80, 80),
    'text': Size(180, 30),
  };

  final _label = TextEditingController(text: 'Road');
  String _type = 'road';

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  void _add() {
    final size = _sizes[_type]!;
    final text = _label.text.trim();
    if (_type == 'text' && text.isEmpty) {
      showMessage(context, 'Enter the text for the label.');
      return;
    }
    Navigator.pop(
        context,
        MapItem(_type, label: text)
          ..width = size.width
          ..height = size.height);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Add to the map',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final entry in _types.entries)
            ChoiceChip(
              label: Text(entry.value),
              showCheckmark: false,
              selectedColor: AppColors.mint,
              selected: _type == entry.key,
              onSelected: (_) => setState(() {
                _type = entry.key;
                _label.text = switch (_type) {
                  'road' => 'Road',
                  'gate' => 'Gate',
                  _ => '',
                };
              }),
            ),
        ]),
        const SizedBox(height: 16),
        Field(
            label: 'Name shown on the map', controller: _label, maxLength: 40),
        FilledButton(onPressed: _add, child: const Text('Add to the map')),
      ],
    );
  }
}

class _PieceSheet extends StatefulWidget {
  const _PieceSheet({required this.piece, required this.stalls});

  final MapPiece piece;
  final List<MapStall> stalls;

  @override
  State<_PieceSheet> createState() => _PieceSheetState();
}

class _PieceSheetState extends State<_PieceSheet> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _text;
  int _tables = 1;
  late int _width = widget.piece.width.round();
  late int _height = widget.piece.height.round();

  @override
  void initState() {
    super.initState();
    final piece = widget.piece;
    _text = TextEditingController(
        text: piece is MapStall ? piece.number : (piece as MapItem).label);
    if (piece is MapStall) _tables = piece.tables;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String? _checkNumber(String value) {
    final number = value.trim().toLowerCase();
    if (number.isEmpty) return 'Enter a stall number';
    final used = widget.stalls
        .any((s) => s != widget.piece && s.number.toLowerCase() == number);
    return used ? 'Another stall already has this number' : null;
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(context, (
      text: _text.text.trim(),
      tables: _tables,
      width: _width.toDouble(),
      height: _height.toDouble(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final piece = widget.piece;
    final isStall = piece is MapStall;
    final isSaved = piece is MapStall && piece.id != null;
    final isLane = piece is MapItem && piece.isLane;
    return Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(isStall ? 'Stall ${piece.number}' : 'Edit map item',
              style:
                  const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          if (isSaved)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                  'To change the number or tables, tap the stall in the bazaar and choose Edit stall details.',
                  style: TextStyle(color: AppColors.muted)),
            )
          else if (!isLane)
            Field(
              label: isStall ? 'Stall number' : 'Name shown on the map',
              controller: _text,
              maxLength: isStall ? 30 : 40,
              validator: isStall ? _checkNumber : null,
            ),
          if (isStall && !isSaved)
            CountField(
                label: 'Tables',
                value: _tables,
                onChanged: (v) => setState(() => _tables = v)),
          if (!isLane)
            CountField(
                label: 'Width',
                value: _width,
                min: 10,
                max: 1000,
                step: 10,
                onChanged: (v) => setState(() => _width = v)),
          CountField(
              label: isLane ? 'Road width' : 'Depth',
              value: _height,
              min: 10,
              max: 1000,
              step: 10,
              onChanged: (v) => setState(() => _height = v)),
          const SizedBox(height: 12),
          FilledButton(onPressed: _save, child: const Text('Apply')),
        ],
      ),
    );
  }
}
