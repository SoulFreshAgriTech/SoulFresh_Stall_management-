import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/places.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/modern.dart';
import '../widgets/date_bar.dart';
import '../widgets/bazaar_card.dart';
import '../widgets/cards.dart';
import 'bazaar_form_screen.dart';
import 'day_bazaars.dart';
import 'import_bazaars_screen.dart';

/// Step 1: corporation (PMC, PCMC). Step 2: location. Step 3: bazaar.
/// Or choose a weekday to see all its bazaars.
/// Then the structure page shows the stall map of that bazaar.
class BazaarsScreen extends StatefulWidget {
  const BazaarsScreen({super.key});

  @override
  State<BazaarsScreen> createState() => _BazaarsScreenState();
}

/// One location and the bazaars in it.
class _Spot {
  _Spot(this.name);

  final String name;
  final List<Bazaar> bazaars = [];
}

class _BazaarsScreenState extends State<BazaarsScreen> {
  DateTime _date = today();

  /// Null on step 1. An empty text is the group without a corporation.
  String? _corporation;

  /// Null on steps 1 and 2.
  String? _location;
  String _search = '';

  /// True while all bazaars of the weekday of [_date] are shown.
  bool _byDay = false;

  Future<List<Bazaar>> _load() async =>
      (await api.getList('/areas/bazaars', {'date': isoDate(_date)}))
          .map(Bazaar.fromJson)
          .toList();

  void _goTo(String? corporation, [String? location]) => setState(() {
        _byDay = false;
        _corporation = corporation;
        _location = location;
        _search = '';
      });

  /// Shows the next date with this weekday. 0 is Monday.
  void _goToDay(int weekday) => setState(() {
        final now = today();
        _date = addDays(now, (weekday - (now.weekday - 1)) % 7);
        _byDay = true;
        _corporation = null;
        _location = null;
      });

  void _back() => _goTo(_location == null ? null : _corporation);

  Future<void> _add(VoidCallback reload) async {
    final corporation = _corporation;
    final start =
        corporation == null ? null : Place(corporation, _location ?? '').city;
    final city = await openPage<String>(context, BazaarFormScreen(city: start));
    if (city == null || !mounted) return;
    final place = Place.parse(city);
    _goTo(place.corporation, place.location);
    reload();
  }

  Future<void> _import(VoidCallback reload) async {
    final saved = await openPage<bool>(context, const ImportBazaarsScreen());
    if (saved != true || !mounted) return;
    _goTo(null);
    reload();
  }

  static bool _same(String a, String b) => placeKey(a) == placeKey(b);

  static String _corporationTitle(String name) =>
      name.isEmpty ? 'Other locations' : name;

  static String _locationTitle(String name) =>
      name.isEmpty ? 'Location not set' : name;

  static String _count(int n) => n == 1 ? '1 bazaar' : '$n bazaars';

  /// Known locations plus any others that already have a bazaar.
  List<_Spot> _spots(List<Bazaar> bazaars) {
    final spots = <String, _Spot>{
      for (final name
          in findCorporation(_corporation!)?.locations ?? <String>[])
        placeKey(name): _Spot(name),
    };
    for (final b in bazaars) {
      spots
          .putIfAbsent(
              placeKey(b.place.location), () => _Spot(b.place.location))
          .bazaars
          .add(b);
    }
    return spots.values.toList()
      ..sort((a, b) {
        // Locations with bazaars come first.
        final used = (a.bazaars.isEmpty ? 1 : 0) - (b.bazaars.isEmpty ? 1 : 0);
        return used != 0 ? used : a.name.compareTo(b.name);
      });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _corporation == null && !_byDay,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: AsyncView<List<Bazaar>>(
        key: ValueKey(_date),
        load: _load,
        builder: (context, all, reload) {
          final corporation = _corporation;
          final location = _location;
          final inCorporation = corporation == null
              ? all
              : all
                  .where((b) => _same(b.place.corporation, corporation))
                  .toList();
          return RefreshIndicator(
            onRefresh: () async => reload(),
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  sliver: SliverToBoxAdapter(child: _header(all, reload)),
                ),
                if (_byDay)
                  DayBazaars(
                    bazaars: _onDay(all, _date.weekday - 1),
                    withoutDays: all.where((b) => b.openingDays.isEmpty).length,
                    date: _date,
                    onChanged: reload,
                  )
                else if (corporation == null)
                  ..._corporationStep(all)
                else if (location == null)
                  ..._locationStep(inCorporation)
                else
                  ..._bazaarStep(
                      inCorporation
                          .where((b) => _same(b.place.location, location))
                          .toList(),
                      reload),
              ],
            ),
          );
        },
      ),
    );
  }

  static List<Bazaar> _onDay(List<Bazaar> all, int weekday) =>
      all.where((b) => b.openingDays.contains(weekDays[weekday])).toList()
        ..sort((a, b) => a.city.toLowerCase().compareTo(b.city.toLowerCase()));

  Widget _days(List<Bazaar> all) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 4),
      const Text('Bazaars by day',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (var i = 0; i < weekDays.length; i++)
          ChoiceChip(
            label: Text('${titleCase(weekDays[i])} (${_onDay(all, i).length})'),
            showCheckmark: false,
            selectedColor: AppColors.mint,
            selected: _byDay && _date.weekday - 1 == i,
            onSelected: (_) => _goToDay(i),
          ),
      ]),
      const SizedBox(height: 8),
    ]);
  }

  Widget _header(List<Bazaar> all, VoidCallback reload) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(
        spacing: 12,
        runSpacing: 12,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          DateBar(date: _date, onChanged: (d) => setState(() => _date = d)),
          if (session.isMainAdmin)
            Wrap(spacing: 10, runSpacing: 10, children: [
              OutlinedButton.icon(
                onPressed: () => _import(reload),
                icon: const Icon(Icons.upload_file_outlined),
                label: const Text('Import Excel or PDF'),
              ),
              FilledButton.icon(
                onPressed: () => _add(reload),
                icon: const Icon(Icons.add),
                label: const Text('Add bazaar'),
              ),
            ]),
        ],
      ),
      const SizedBox(height: 10),
      if (_byDay)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _back,
            icon: const Icon(Icons.arrow_back),
            label: const Text('All areas'),
          ),
        ),
      if (_corporation == null) _days(all) else _path(),
    ]);
  }

  /// "All areas > PMC > Shivajinagar". Every earlier step can be tapped.
  Widget _path() {
    const current = TextStyle(fontSize: 16, fontWeight: FontWeight.w700);
    final corporation = _corporation!;
    final location = _location;
    return Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
      IconButton(
          tooltip: 'Go back',
          onPressed: _back,
          icon: const Icon(Icons.arrow_back)),
      TextButton(onPressed: () => _goTo(null), child: const Text('All areas')),
      const Icon(Icons.chevron_right, size: 20),
      const SizedBox(width: 6),
      if (location == null)
        Text(_corporationTitle(corporation), style: current)
      else ...[
        TextButton(
            onPressed: () => _goTo(corporation),
            child: Text(_corporationTitle(corporation))),
        const Icon(Icons.chevron_right, size: 20),
        const SizedBox(width: 6),
        Text(_locationTitle(location), style: current),
      ],
    ]);
  }

  Widget _title(String text) => SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
        sliver: SliverToBoxAdapter(
          child: Text(text,
              style:
                  const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        ),
      );

  Widget _grid(int count, double maxWidth, double height,
          Widget Function(int i) item) =>
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        sliver: SliverGrid(
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: maxWidth,
            mainAxisExtent: height,
            mainAxisSpacing: 14,
            crossAxisSpacing: 14,
          ),
          delegate: SliverChildBuilderDelegate((context, i) => item(i),
              childCount: count),
        ),
      );

  // ---------- Step 1 ----------

  List<Widget> _corporationStep(List<Bazaar> all) {
    final names = [for (final c in corporations) c.name];
    for (final b in all) {
      if (!names.any((n) => _same(n, b.place.corporation))) {
        names.add(b.place.corporation);
      }
    }
    const badges = [
      AppColors.royal,
      AppColors.coral,
      AppColors.forest,
      AppColors.amber,
    ];
    return [
      _title('Choose an area'),
      _grid(names.length, 460, 214, (i) {
        final name = names[i];
        final bazaars =
            all.where((b) => _same(b.place.corporation, name)).toList();
        final free = bazaars.fold<int>(0, (sum, b) => sum + b.free);
        final total = bazaars.fold<int>(0, (sum, b) => sum + b.total);
        return PlainCard(
          onTap: () => _goTo(name),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AwningEdge(color: badges[i % badges.length], height: 26),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 10, 22, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_corporationTitle(name),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 28,
                              height: 1.25,
                              fontWeight: FontWeight.w700)),
                      Text(findCorporation(name)?.fullName ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.muted)),
                      const Spacer(),
                      BookedBar(booked: total - free, total: total),
                      const SizedBox(height: 10),
                      Text(
                          bazaars.isEmpty
                              ? 'No bazaars yet'
                              : '${_count(bazaars.length)}, $free of $total stalls free',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      }),
    ];
  }

  // ---------- Step 2 ----------

  List<Widget> _locationStep(List<Bazaar> bazaars) {
    final spots = _spots(bazaars)
        .where((s) => placeKey(s.name).contains(placeKey(_search)))
        .toList();
    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
        sliver: SliverToBoxAdapter(
          child: Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: TextField(
                key: ValueKey('search $_corporation'),
                onChanged: (v) => setState(() => _search = v),
                decoration: const InputDecoration(
                  labelText: 'Search location',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
          ),
        ),
      ),
      if (spots.isEmpty)
        const SliverToBoxAdapter(
          child: EmptyState(
            icon: Icons.wrong_location_outlined,
            title: 'No location found',
            message:
                'Check the spelling. A new location appears here when a bazaar is added in it.',
          ),
        )
      else
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          sliver: SliverToBoxAdapter(
            child: Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: PlainCard(
                  child: Column(children: [
                    for (var i = 0; i < spots.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      _locationRow(spots[i]),
                    ],
                  ]),
                ),
              ),
            ),
          ),
        ),
    ];
  }

  Widget _locationRow(_Spot spot) {
    final has = spot.bazaars.isNotEmpty;
    final free = spot.bazaars.fold<int>(0, (sum, b) => sum + b.free);
    return ListTile(
      title: Text(_locationTitle(spot.name),
          style: TextStyle(
              fontSize: 16,
              color: has ? AppColors.ink : AppColors.muted,
              fontWeight: has ? FontWeight.w700 : FontWeight.w400)),
      subtitle: has ? Text(_count(spot.bazaars.length)) : null,
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(has ? '$free free' : 'No bazaars yet',
            style: TextStyle(
                fontSize: 14,
                fontWeight: has ? FontWeight.w600 : FontWeight.w400,
                color: has ? AppColors.free : AppColors.muted)),
        const SizedBox(width: 6),
        const Icon(Icons.chevron_right, color: AppColors.muted),
      ]),
      onTap: () => _goTo(_corporation, spot.name),
    );
  }

  // ---------- Step 3 ----------

  List<Widget> _bazaarStep(List<Bazaar> bazaars, VoidCallback reload) {
    final name = _locationTitle(_location!);
    if (bazaars.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: EmptyState(
            icon: Icons.storefront_outlined,
            title: 'No bazaars in $name yet',
            message: session.isMainAdmin
                ? 'Add a bazaar here, then create its stall structure.'
                : 'The main admin has not added a bazaar here yet.',
            action: session.isMainAdmin ? 'Add bazaar' : null,
            onAction: () => _add(reload),
          ),
        ),
      ];
    }
    return [
      _title('${_count(bazaars.length)} in $name'),
      _grid(
          bazaars.length,
          420,
          392,
          (i) =>
              BazaarCard(bazaar: bazaars[i], date: _date, onChanged: reload)),
    ];
  }
}
