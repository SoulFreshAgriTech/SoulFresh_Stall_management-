import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/geometry.dart';
import '../core/models.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/stall_map.dart';
import 'add_stalls_sheet.dart';
import 'copy_layout_screen.dart';

typedef _Snapshot = ({
  List<MapStall> stalls,
  List<MapItem> items,
  Set<int> removed,
});

/// Creates the stall map of any bazaar from a few numbers,
/// then lets the admin drag, turn and delete single stalls.
class LayoutEditorScreen extends StatefulWidget {
  const LayoutEditorScreen({super.key, required this.bazaarId});

  final int bazaarId;

  @override
  State<LayoutEditorScreen> createState() => _LayoutEditorScreenState();
}

class _LayoutEditorScreenState extends State<LayoutEditorScreen> {
  final _map = GlobalKey<StallMapState>();
  final _undo = <_Snapshot>[];

  List<MapStall> _stalls = [];
  List<MapItem> _items = [];
  Set<int> _removed = {};
  Set<MapPiece> _selected = {};
  Set<MapStall> _clashes = {};

  String _name = '';
  String? _error;
  bool _loading = true;
  bool _dirty = false;
  bool _selectMany = false;

  /// True while each tap on the map places one stall.
  bool _placing = false;

  /// Not null while the admin is drawing a line.
  List<Offset>? _line;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final layout = BazaarLayout.fromJson(
          await api.getMap('/locations/${widget.bazaarId}/layout'));
      if (!mounted) return;
      final unplaced = layout.unplaced;
      setState(() {
        _name = layout.name;
        _items = layout.items;
        _stalls = layout.placed;
        _loading = false;
        _error = null;
        if (unplaced.isNotEmpty) _placeOldStalls(unplaced);
        _findClashes();
      });
      if (unplaced.isNotEmpty) {
        showMessage(context,
            '${unplaced.length} existing stalls were placed in rows. Move them, then save.');
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    }
  }

  /// Stalls made before the map existed get a place in simple rows.
  void _placeOldStalls(List<MapStall> old) {
    final perRow = math.min(10, old.length);
    final spots = rowSpots(
      rows: (old.length / perRow).ceil(),
      perRow: perRow,
      width: 50,
      height: 40,
      gap: 6,
    );
    for (var i = 0; i < old.length; i++) {
      old[i]
        ..isPlaced = true
        ..x = spots[i].x
        ..y = spots[i].y
        ..rotation = spots[i].rotation;
    }
    _addBelow(old);
    _stalls.addAll(old);
    _selected = {...old};
    _dirty = true;
  }

  /// Moves new pieces under everything that is already on the map.
  void _addBelow(List<MapPiece> pieces) {
    final present = boundsOf([..._items, ..._stalls]);
    final added = boundsOf(pieces);
    if (added == null) return;
    final left = present?.left ?? 40;
    final top = present == null ? 40.0 : present.bottom + 50;
    for (final p in pieces) {
      p.moveBy(left - added.left, top - added.top);
    }
  }

  void _findClashes() {
    final shapes = [
      for (final s in _stalls) corners(s.x, s.y, s.width, s.height, s.rotation),
    ];
    final clashes = <MapStall>{};
    for (var i = 0; i < _stalls.length; i++) {
      for (var j = i + 1; j < _stalls.length; j++) {
        final a = _stalls[i];
        final b = _stalls[j];
        final reach = (a.width + a.height + b.width + b.height) / 2;
        if ((a.x - b.x).abs() > reach || (a.y - b.y).abs() > reach) continue;
        if (rectanglesOverlap(shapes[i], shapes[j])) {
          clashes
            ..add(a)
            ..add(b);
        }
      }
    }
    _clashes = clashes;
  }

  void _remember() {
    _undo.add((
      stalls: [for (final s in _stalls) s.copy()],
      items: [for (final i in _items) i.copy()],
      removed: {..._removed},
    ));
    if (_undo.length > 40) _undo.removeAt(0);
  }

  /// Every change goes through here, so it can be undone.
  void _change(VoidCallback work) {
    _remember();
    setState(() {
      work();
      _dirty = true;
      _findClashes();
    });
  }

  void _undoLast() {
    if (_undo.isEmpty) return;
    final last = _undo.removeLast();
    setState(() {
      _stalls = last.stalls;
      _items = last.items;
      _removed = last.removed;
      _selected = {};
      _findClashes();
    });
  }

  // ---------- Adding ----------

  Future<void> _addStalls() async {
    final plan = await showAddStalls(context, _stalls);
    if (plan == null || !mounted) return;
    final pieces = <MapPiece>[...plan.stalls, ...plan.items];
    _change(() {
      _addBelow(pieces);
      _stalls.addAll(plan.stalls);
      _items.addAll(plan.items);
      _selected = {...pieces};
    });
    _map.currentState?.fit();
  }

  Future<void> _finishLine() async {
    final points = _line!;
    if (points.length < 2) {
      showMessage(context, 'Tap at least 2 points on the map.');
      return;
    }
    final line = smoothLine([for (final p in points) Pt(p.dx, p.dy)]);
    final plan = await showLineStalls(context, _stalls, line);
    if (plan == null || !mounted) return;
    _change(() {
      _line = null;
      _stalls.addAll(plan.stalls);
      _items.addAll(plan.items);
      _selected = {...plan.stalls, ...plan.items};
    });
  }

  /// Places one stall where the admin tapped. It copies the last stall's size
  /// and letter, so only the position has to be chosen.
  void _placeStall(Offset point) {
    final last = _stalls.isEmpty ? null : _stalls.last;
    final prefix =
        last == null ? 'A' : last.number.replaceFirst(RegExp(r'\d+$'), '');
    _change(() => _stalls.add(MapStall(
        number: '$prefix${nextNumber(_stalls, prefix)}',
        tables: last?.tables ?? 4)
      ..x = point.dx
      ..y = point.dy
      ..width = last?.width ?? 50
      ..height = last?.height ?? 40
      ..rotation = last?.rotation ?? 0));
  }

  Future<void> _addItem() async {
    final item = await showAddItem(context);
    if (item == null || !mounted) return;
    _change(() {
      _addBelow([item]);
      _items.add(item);
      _selected = {item};
    });
    _map.currentState?.fit();
  }

  Future<void> _copyFrom() async {
    final source = await openPage<BazaarLayout>(
        context, CopyLayoutScreen(exceptId: widget.bazaarId));
    if (source == null || !mounted) return;
    final used = {for (final s in _stalls) s.number.toLowerCase()};
    final stalls = [
      for (final s in source.placed)
        if (!used.contains(s.number.toLowerCase()))
          MapStall(number: s.number, tables: s.tables)
            ..x = s.x
            ..y = s.y
            ..width = s.width
            ..height = s.height
            ..rotation = s.rotation,
    ];
    final skipped = source.placed.length - stalls.length;
    final pieces = <MapPiece>[...stalls, ...source.items];
    _change(() {
      _addBelow(pieces);
      _stalls.addAll(stalls);
      _items.addAll(source.items);
      _selected = {...pieces};
    });
    _map.currentState?.fit();
    showMessage(
        context,
        skipped == 0
            ? 'Copied ${stalls.length} stalls from ${source.name}.'
            : 'Copied ${stalls.length} stalls. $skipped were skipped because their numbers are already used.');
  }

  // ---------- Changing the selection ----------

  void _tap(MapPiece piece) {
    setState(() {
      if (_selectMany) {
        if (!_selected.remove(piece)) _selected.add(piece);
      } else {
        _selected = {piece};
      }
    });
  }

  void _grab(MapPiece piece) {
    _remember();
    setState(() {
      _dirty = true;
      if (!_selected.contains(piece)) {
        _selected = _selectMany ? {..._selected, piece} : {piece};
      }
    });
  }

  void _drag(Offset delta) {
    setState(() {
      for (final p in _selected) {
        p.moveBy(delta.dx, delta.dy);
      }
      _findClashes();
    });
  }

  /// Turns the whole selection around its own middle.
  void _rotate(double degrees) {
    final bounds = boundsOf(_selected);
    if (bounds == null) return;
    final c = bounds.center;
    final r = degrees * math.pi / 180;
    Offset turn(double x, double y) {
      final dx = x - c.dx;
      final dy = y - c.dy;
      return Offset(c.dx + dx * math.cos(r) - dy * math.sin(r),
          c.dy + dx * math.sin(r) + dy * math.cos(r));
    }

    _change(() {
      for (final p in _selected) {
        final to = turn(p.x, p.y);
        p
          ..x = to.dx
          ..y = to.dy
          ..rotation = normalAngle(p.rotation + degrees);
        if (p is MapItem) {
          p.points = [for (final q in p.points) turn(q.dx, q.dy)];
        }
      }
    });
  }

  Future<void> _editPiece() async {
    final piece = _selected.first;
    final result = await showEditPiece(context, piece, _stalls);
    if (result == null || !mounted) return;
    _change(() {
      piece
        ..width = result.width
        ..height = result.height;
      if (piece is MapStall && piece.id == null) {
        piece
          ..number = result.text
          ..tables = result.tables;
      }
      if (piece is MapItem) piece.label = result.text;
    });
  }

  void _delete() {
    _change(() {
      for (final p in _selected) {
        if (p is MapStall && p.id != null) _removed.add(p.id!);
      }
      _stalls.removeWhere(_selected.contains);
      _items.removeWhere(_selected.contains);
      _selected = {};
    });
  }

  // ---------- Saving ----------

  Future<void> _save() async {
    if (_clashes.isNotEmpty) {
      final yes = await confirm(context,
          title: 'Some stalls overlap',
          message:
              '${_clashes.length} stalls touch another stall. You can save now and fix them later.',
          action: 'Save anyway',
          cancel: 'Fix them');
      if (!yes) {
        if (mounted) setState(() => _selected = {..._clashes});
        return;
      }
    }
    if (!mounted) return;
    const margin = 40.0;
    final bounds = boundsOf([..._items, ..._stalls]);
    final dx = bounds == null ? 0.0 : margin - bounds.left;
    final dy = bounds == null ? 0.0 : margin - bounds.top;
    int side(double? length) =>
        ((length ?? 0) + margin * 2).ceil().clamp(200, 10000).toInt();
    final ok = await attempt(context, () async {
      await api.put('/locations/${widget.bazaarId}/layout', {
        'layout_width': side(bounds?.width),
        'layout_height': side(bounds?.height),
        'layout_items': [for (final i in _items) i.toJson(dx, dy)],
        'stalls': [for (final s in _stalls) s.toJson(dx, dy)],
        'removed_stall_ids': _removed.toList(),
      });
    }, success: 'Structure saved');
    if (ok && mounted) Navigator.pop(context, true);
  }

  Future<void> _leave() async {
    final yes = await confirm(context,
        title: 'Leave without saving?',
        message: 'Your changes to this structure will be lost.',
        action: 'Leave',
        cancel: 'Keep editing');
    if (yes && mounted) Navigator.pop(context, false);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_name.isEmpty ? 'Edit structure' : _name),
          actions: [
            IconButton(
              tooltip: 'Undo',
              onPressed: _undo.isEmpty || _line != null ? null : _undoLast,
              icon: const Icon(Icons.undo),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: BusyButton(
                  label: 'Save',
                  onPressed: _dirty && _line == null ? _save : null),
            ),
          ],
        ),
        body: SafeArea(child: _body()),
      ),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return EmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'Could not load this bazaar',
        message: _error!,
        action: 'Try again',
        onAction: () {
          setState(() {
            _error = null;
            _loading = true;
          });
          _load();
        },
      );
    }
    final isEmpty =
        _stalls.isEmpty && _items.isEmpty && _line == null && !_placing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_line != null)
          _hint(
              'Tap along the road or lane. Tap Done when the line is complete.')
        else if (_placing)
          _hint('Tap the map to place a stall. Tap Done when you finish.')
        else if (_clashes.isNotEmpty)
          _hint('${_clashes.length} stalls overlap.',
              action: 'Show them',
              onAction: () => setState(() => _selected = {..._clashes})),
        Expanded(
          child: isEmpty
              ? EmptyState(
                  icon: Icons.grid_view_outlined,
                  title: 'Start with a shape',
                  message:
                      'Straight, two lines, L, square, U, curve, circle or rows. For any other shape, use Draw a line or Place one by one below.',
                  action: 'Choose a shape',
                  onAction: _addStalls,
                )
              : StallMap(
                  key: _map,
                  editing: true,
                  stalls: _stalls,
                  items: _items,
                  selected: _selected,
                  draft: _line ?? const [],
                  // While placing, a tap on a stall must not add one on top.
                  onTapPiece: _placing
                      ? (_) {}
                      : _line == null
                          ? _tap
                          : null,
                  onTapEmpty: (point) {
                    if (_placing) return _placeStall(point);
                    setState(() {
                      if (_line != null) {
                        _line!.add(point);
                      } else if (!_selectMany) {
                        _selected = {};
                      }
                    });
                  },
                  onGrab: _grab,
                  onDrag: _line == null ? _drag : null,
                ),
        ),
        Material(
          color: AppColors.surface,
          elevation: 8,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(children: _tools()),
          ),
        ),
      ],
    );
  }

  Widget _hint(String text, {String? action, VoidCallback? onAction}) =>
      Container(
        color: AppColors.notice,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(children: [
          Expanded(child: Text(text)),
          if (action != null)
            TextButton(onPressed: onAction, child: Text(action)),
        ]),
      );

  List<Widget> _tools() {
    Widget tool(IconData icon, String label, VoidCallback? onTap,
            {bool active = false}) =>
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: TextButton.icon(
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              backgroundColor: active ? AppColors.blueSoft : null,
            ),
            onPressed: onTap,
            icon: Icon(icon, size: 21),
            label: Text(label),
          ),
        );

    final line = _line;
    if (line != null) {
      return [
        tool(Icons.check, 'Done', _finishLine),
        tool(Icons.undo, 'Remove last point',
            line.isEmpty ? null : () => setState(line.removeLast)),
        tool(Icons.close, 'Cancel', () => setState(() => _line = null)),
      ];
    }
    if (_placing) {
      return [
        tool(
            Icons.check,
            'Done',
            () => setState(() {
                  _placing = false;
                  _selected = {};
                })),
        tool(Icons.undo, 'Undo', _undo.isEmpty ? null : _undoLast),
      ];
    }
    if (_selected.isNotEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Text('${_selected.length} selected',
              style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
        if (_selected.length == 1) tool(Icons.tune, 'Edit', _editPiece),
        tool(Icons.rotate_left, 'Turn left', () => _rotate(-15)),
        tool(Icons.rotate_right, 'Turn right', () => _rotate(15)),
        tool(Icons.library_add_check_outlined, 'Select more',
            () => setState(() => _selectMany = !_selectMany),
            active: _selectMany),
        tool(Icons.delete_outline, 'Delete', _delete),
        tool(
            Icons.close,
            'Clear selection',
            () => setState(() {
                  _selected = {};
                  _selectMany = false;
                })),
      ];
    }
    return [
      tool(Icons.add_business_outlined, 'Choose a shape', _addStalls),
      tool(Icons.gesture, 'Draw a line', () => setState(() => _line = [])),
      tool(Icons.touch_app_outlined, 'Place one by one',
          () => setState(() => _placing = true)),
      tool(Icons.signpost_outlined, 'Road, gate or label', _addItem),
      tool(Icons.copy_all_outlined, 'Copy a bazaar', _copyFrom),
      tool(Icons.select_all, 'Select all',
          () => setState(() => _selected = {..._stalls, ..._items})),
    ];
  }
}
