import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../screens/bazaar_form_screen.dart';
import '../screens/structure_screen.dart';
import 'cards.dart';
import 'common.dart';
import 'modern.dart';
import 'stall_map.dart';

/// One bazaar with a small picture of its structure. A tap opens it.
class BazaarCard extends StatelessWidget {
  const BazaarCard({
    super.key,
    required this.bazaar,
    required this.date,
    required this.onChanged,
    this.showPlace = false,
    this.layout,
    this.loadMap = true,
    this.mapFailed = false,
    this.footer,
  });

  final Bazaar bazaar;
  final DateTime date;
  final VoidCallback onChanged;

  /// Adds the location, for lists that mix locations.
  final bool showPlace;

  /// Given by pages that load the maps themselves, with [loadMap] false.
  final BazaarLayout? layout;
  final bool loadMap;
  final bool mapFailed;

  /// One more line, such as the types of stalls.
  final String? footer;

  Future<void> _open(BuildContext context) async {
    await openPage<void>(
        context,
        Theme(
          data: classicTheme(),
          child: StructureScreen(bazaarId: bazaar.id, date: date),
        ));
    onChanged();
  }

  Future<void> _edit(BuildContext context) async {
    final saved =
        await openPage<String>(context, BazaarFormScreen(bazaar: bazaar));
    if (saved != null) onChanged();
  }

  /// The person on the chosen day. On other days, everyone.
  String get _caretaker {
    final onDay = bazaar.caretakers[weekDays[date.weekday - 1]];
    final names =
        onDay ?? caretakersText(bazaar.openingDays, bazaar.caretakers);
    return names.isEmpty ? 'No caretaker yet' : 'Caretaker: $names';
  }

  Widget get _status {
    if (!bazaar.isActive) return const Pill('Inactive');
    if (!bazaar.isBookingOpen) return const Pill.notice('Bookings closed');
    if (!bazaar.isOpenOn(date)) return const Pill.notice('No bazaar this day');
    if (bazaar.total > 0 && bazaar.free == 0) return const Pill.booked('Full');
    return const Pill.free('Open');
  }

  @override
  Widget build(BuildContext context) {
    const quiet = TextStyle(color: AppColors.muted);
    return PlainCard(
      onTap: () => _open(context),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: loadMap
              ? _MiniMap(bazaar: bazaar, date: date)
              : _picture(bazaar, layout, mapFailed),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 8, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 40,
                child: Row(children: [
                  Expanded(
                    child: Text(bazaar.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w700)),
                  ),
                  if (session.isMainAdmin)
                    IconButton(
                      tooltip: 'Edit ${bazaar.name}',
                      onPressed: () => _edit(context),
                      icon: const Icon(Icons.edit_outlined, size: 20),
                    ),
                ]),
              ),
              Text(
                  showPlace
                      ? '${bazaar.place.city} (${bazaar.address})'
                      : bazaar.address,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: quiet),
              Text(daysText(bazaar.openingDays),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: quiet),
              Text(_caretaker,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: quiet),
              if (footer != null)
                Text(footer!,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: quiet),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.only(right: 8, bottom: 8),
                child: BookedBar(
                    booked: bazaar.total - bazaar.free, total: bazaar.total),
              ),
              Row(children: [
                Expanded(
                  child: Text(
                    bazaar.total == 0
                        ? 'No stalls yet'
                        : '${bazaar.free} of ${bazaar.total} stalls free',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                _status,
                const SizedBox(width: 8),
              ]),
            ],
          ),
        ),
      ]),
    );
  }
}

/// A small picture of the bazaar's structure. Tapping it opens the bazaar.
class _MiniMap extends StatefulWidget {
  const _MiniMap({required this.bazaar, required this.date});

  final Bazaar bazaar;
  final DateTime date;

  @override
  State<_MiniMap> createState() => _MiniMapState();
}

class _MiniMapState extends State<_MiniMap> {
  BazaarLayout? _layout;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_MiniMap old) {
    super.didUpdateWidget(old);
    // The list creates new bazaars after each reload.
    if (!identical(old.bazaar, widget.bazaar)) _load();
  }

  Future<void> _load() async {
    final bazaar = widget.bazaar;
    if (!bazaar.hasLayout) return;
    try {
      final data = await api.getMap(
          '/locations/${bazaar.id}/layout', {'date': isoDate(widget.date)});
      if (!mounted || !identical(bazaar, widget.bazaar)) return;
      setState(() {
        _layout = BazaarLayout.fromJson(data);
        _failed = false;
      });
    } on ApiException {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) =>
      _picture(widget.bazaar, _layout, _failed);
}

Widget _picture(Bazaar bazaar, BazaarLayout? layout, bool failed) {
  if (bazaar.hasLayout && layout != null) {
    return StallMapPicture(stalls: layout.placed, items: layout.items);
  }
  return ColoredBox(
    color: AppColors.ground,
    child: Center(
      child: Text(
          !bazaar.hasLayout
              ? 'No structure yet'
              : failed
                  ? 'Map not available'
                  : 'Loading map',
          style: const TextStyle(color: AppColors.muted)),
    ),
  );
}
