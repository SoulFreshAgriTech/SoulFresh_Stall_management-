import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/session.dart';
import '../core/stall_types.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/date_bar.dart';
import '../widgets/stall_map.dart';
import '../widgets/stall_type_widgets.dart';
import 'booking_detail_screen.dart';
import 'booking_form_screen.dart';
import 'layout_editor_screen.dart';
import 'stall_analysis.dart';
import 'stall_form_screen.dart';
import 'stall_types_screen.dart';

enum _View { map, list, analysis }

/// The stall structure of one bazaar on one date.
class StructureScreen extends StatefulWidget {
  const StructureScreen(
      {super.key, required this.bazaarId, required this.date});

  final int bazaarId;
  final DateTime date;

  @override
  State<StructureScreen> createState() => _StructureScreenState();
}

class _StructureScreenState extends State<StructureScreen> {
  late DateTime _date = widget.date;
  BazaarLayout? _layout;
  String? _error;
  Map<int, Customer> _people = {};
  _View _view = _View.map;

  /// Colours the map by what each stall sells.
  bool _byType = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final request = ++_request;
    try {
      final data = await api.getMap(
          '/locations/${widget.bazaarId}/layout', {'date': isoDate(_date)});
      final people = await loadPeople();
      if (!mounted || request != _request) return;
      setState(() {
        _layout = BazaarLayout.fromJson(data);
        _people = people;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        // Never leave another day's bookings on screen.
        _layout = null;
        _error = e.message;
      });
    }
  }

  void _setDate(DateTime date) {
    setState(() => _date = date);
    _load();
  }

  /// Both admins may edit the map, but the server decides who can save it. Ask
  /// first, so a sub-admin does not lose finished work. Location 0 does not
  /// exist, so nothing can change: an allowed user gets 404, others get 403.
  Future<bool> _maySave() async {
    if (session.isMainAdmin) return true;
    try {
      await api.put('/locations/0/layout',
          {'layout_width': 200, 'layout_height': 200, 'stalls': <Object>[]});
    } on ApiException catch (e) {
      if (e.status == 404) return true;
      if (mounted) {
        showMessage(
            context,
            e.status == 403
                ? 'The server lets only the main admin save a structure. Ask for sub-admin access to be turned on.'
                : e.message);
      }
    }
    return false;
  }

  /// Why this bazaar cannot be booked on the chosen date, or null if it can.
  String? _blocked(BazaarLayout layout) {
    if (!layout.isActive) return 'This bazaar is inactive.';
    if (!layout.isBookingOpen) return 'Bookings are closed for this bazaar.';
    if (_date.isBefore(today())) return 'This date has passed.';
    return null;
  }

  Future<void> _edit() async {
    if (!await _maySave() || !mounted) return;
    final saved = await openPage<bool>(
        context,
        Theme(
          data: classicTheme(),
          child: LayoutEditorScreen(bazaarId: widget.bazaarId),
        ));
    if (saved == true) _load();
  }

  void _tapStall(BazaarLayout layout, MapStall stall) {
    final blocked = _blocked(layout);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _stallDetails(sheet, layout, stall, blocked),
          ),
        ),
      ),
    );
  }

  List<Widget> _stallDetails(BuildContext sheet, BazaarLayout layout,
      MapStall stall, String? blocked) {
    final booking = stall.booking;
    final sells = stall.sells(_people);
    final business = stall.owner(_people)?.business ?? '';
    return [
      Row(children: [
        Expanded(
          child: Text('Stall ${stall.number}',
              style:
                  const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
        ),
        if (!stall.isActive)
          const Pill('Inactive')
        else if (booking != null)
          const Pill.booked('Booked')
        else
          const Pill.free('Free'),
      ]),
      Text(longDate(_date), style: const TextStyle(color: AppColors.muted)),
      const SizedBox(height: 12),
      InfoRow('Table capacity', '${stall.tables}'),
      if (stall.size.isNotEmpty) InfoRow('Size', stall.size),
      InfoRow('Sells', sells.isEmpty ? 'Not set' : sells),
      if (booking != null) ...[
        const Divider(height: 24),
        InfoRow('Booked by', booking.customerName),
        if (business.isNotEmpty) InfoRow('Business', business),
        InfoRow('Mobile', booking.customerMobile),
        InfoRow('Tables', '${booking.tables}'),
        InfoRow('Total', money(booking.total)),
      ],
      const SizedBox(height: 16),
      if (booking != null)
        FilledButton(
          onPressed: () async {
            Navigator.pop(sheet);
            await openPage<void>(
                context, BookingDetailScreen(bookingId: booking.id));
            _load();
          },
          child: const Text('Open booking'),
        )
      else if (stall.isActive) ...[
        if (blocked != null)
          Text(blocked, style: const TextStyle(color: AppColors.error))
        else ...[
          if (!layout.isOpenOn(_date))
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                  'This bazaar normally opens on ${daysText(layout.openingDays)}. Check the date before you book.',
                  style: const TextStyle(color: AppColors.noticeText)),
            ),
          FilledButton(
            onPressed: () async {
              Navigator.pop(sheet);
              await openPage<void>(
                context,
                BookingFormScreen.create(
                  bazaarId: layout.id,
                  bazaarName: layout.name,
                  stallId: stall.id!,
                  stallNumber: stall.number,
                  capacity: stall.tables,
                  date: _date,
                  openingDays: layout.openingDays,
                ),
              );
              _load();
            },
            child: const Text('Book this stall'),
          ),
        ],
      ],
      if (session.isMainAdmin) ...[
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: () async {
            Navigator.pop(sheet);
            final saved =
                await openPage<bool>(context, StallFormScreen(stall: stall));
            if (saved == true) _load();
          },
          child: const Text('Edit stall details'),
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final layout = _layout;
    return Scaffold(
      appBar: AppBar(
        title: layout == null
            ? const Text('Bazaar')
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(layout.name,
                      style: const TextStyle(
                          fontSize: 19,
                          height: 1.2,
                          fontWeight: FontWeight.w700)),
                  Text(layout.city,
                      style: const TextStyle(
                          fontSize: 14, height: 1.2, color: AppColors.muted)),
                ],
              ),
        actions: [
          if (layout != null && layout.isActive)
            IconButton(
              tooltip: 'Edit structure',
              onPressed: _edit,
              icon: const Icon(Icons.edit_location_alt_outlined),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Wrap(
                spacing: 16,
                runSpacing: 10,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  DateBar(date: _date, onChanged: _setDate),
                  if (layout != null && layout.stalls.isNotEmpty) ...[
                    SegmentedButton<_View>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: _View.map, label: Text('Map')),
                        ButtonSegment(value: _View.list, label: Text('List')),
                        ButtonSegment(
                            value: _View.analysis, label: Text('Analysis')),
                      ],
                      selected: {_view},
                      onSelectionChanged: (v) =>
                          setState(() => _view = v.first),
                    ),
                    if (_view != _View.map)
                      _legend(layout)
                    else if (layout.placed.isNotEmpty)
                      _mapKey(layout),
                  ],
                ],
              ),
            ),
            if (layout != null) ..._notices(layout),
            Expanded(child: _body(layout)),
          ],
        ),
      ),
    );
  }

  /// What the map colours mean, and the switch between the two meanings.
  Widget _mapKey(BazaarLayout layout) {
    Widget choice(String text, bool byType) => ChoiceChip(
          label: Text(text),
          showCheckmark: false,
          selectedColor: AppColors.mint,
          selected: _byType == byType,
          onSelected: (_) => setState(() => _byType = byType),
        );
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        choice('Free or booked', false),
        choice('What they sell', true),
        if (!_byType)
          _legend(layout)
        else
          for (final c in countStalls(layout.active, _people))
            Row(mainAxisSize: MainAxisSize.min, children: [
              TypeDot(c.type),
              const SizedBox(width: 6),
              Text('${c.type.name} ${c.total}',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            ]),
      ],
    );
  }

  Future<void> _setTypes(BazaarLayout layout) async {
    final changed =
        await openPage<bool>(context, StallTypesScreen(stalls: layout.active));
    if (changed == true) _load();
  }

  Widget _legend(BazaarLayout layout) {
    Widget entry(Color fill, Color border, String text) =>
        Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(3),
              border: Border.all(color: border, width: 1.5),
            ),
          ),
          const SizedBox(width: 6),
          Text(text, style: const TextStyle(fontWeight: FontWeight.w600)),
        ]);
    final booked = layout.bookedCount;
    final free = layout.active.length - booked;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      entry(AppColors.freeSoft, AppColors.free, '$free free'),
      const SizedBox(width: 16),
      entry(AppColors.booked, AppColors.booked, '$booked booked'),
    ]);
  }

  List<Widget> _notices(BazaarLayout layout) {
    final blocked = _blocked(layout);
    final unplaced = layout.unplaced.length;
    return [
      if (blocked != null)
        _notice(blocked)
      else if (!layout.isOpenOn(_date))
        _notice('No bazaar on this day. It opens on '
            '${daysText(layout.openingDays)}.'),
      if (unplaced > 0 && layout.placed.isNotEmpty)
        _notice(
            '$unplaced ${unplaced == 1 ? 'stall is' : 'stalls are'} not on the map yet. See the list view.'),
    ];
  }

  Widget _notice(String text) => Container(
        color: AppColors.notice,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Text(text, style: const TextStyle(color: AppColors.noticeText)),
      );

  Widget _body(BazaarLayout? layout) {
    if (_error != null) {
      return EmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'Could not load this bazaar',
        message: _error!,
        action: 'Try again',
        onAction: () {
          setState(() => _error = null);
          _load();
        },
      );
    }
    if (layout == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_view == _View.list && layout.stalls.isNotEmpty) return _list(layout);
    if (_view == _View.analysis && layout.active.isNotEmpty) {
      return StallAnalysis(
        stalls: layout.active,
        people: _people,
        date: _date,
        onTapStall: (stall) => _tapStall(layout, stall),
        // The server lets only the main admin change a stall.
        onSetTypes: session.isMainAdmin ? () => _setTypes(layout) : null,
      );
    }
    if (layout.placed.isEmpty) {
      final canEdit = layout.isActive;
      return EmptyState(
        icon: Icons.grid_view_outlined,
        title: 'No structure yet',
        message: canEdit
            ? 'Choose a shape, enter the number of stalls, and the map is drawn for you.'
            : 'Activate this bazaar before you create its stall map.',
        action: canEdit ? 'Create structure' : null,
        onAction: _edit,
      );
    }
    return StallMap(
      stalls: layout.placed,
      items: layout.items,
      typeOfStall: _byType ? (stall) => typeOf(stall.sells(_people)) : null,
      onTapPiece: (piece) {
        if (piece is MapStall) _tapStall(layout, piece);
      },
    );
  }

  Widget _list(BazaarLayout layout) {
    // Sub-admins do not need inactive stalls.
    final stalls = session.isMainAdmin ? layout.stalls : layout.active;
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      itemCount: stalls.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final stall = stalls[i];
        return Narrow(
          width: 720,
          child: Panel(
            padding: EdgeInsets.zero,
            child: StallRow(
              stall: stall,
              people: _people,
              onTap: () => _tapStall(layout, stall),
            ),
          ),
        );
      },
    );
  }
}
