import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/theme.dart';
import '../widgets/bazaar_card.dart';
import '../widgets/common.dart';
import '../widgets/stall_type_widgets.dart';

/// Every bazaar on one weekday: what they sell together, then each bazaar with
/// its location and structure. A sliver, for use in a scrolling page.
class DayBazaars extends StatefulWidget {
  const DayBazaars({
    super.key,
    required this.bazaars,
    required this.withoutDays,
    required this.date,
    required this.onChanged,
  });

  /// Only the bazaars of this day.
  final List<Bazaar> bazaars;

  /// Bazaars whose opening days are not entered yet.
  final int withoutDays;
  final DateTime date;
  final VoidCallback onChanged;

  @override
  State<DayBazaars> createState() => _DayBazaarsState();
}

class _DayBazaarsState extends State<DayBazaars> {
  Map<int, Customer> _people = {};
  final Map<int, BazaarLayout> _layouts = {};
  bool _loading = true;
  int _failed = 0;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(DayBazaars old) {
    super.didUpdateWidget(old);
    final same = old.bazaars.length == widget.bazaars.length &&
        [
          for (var i = 0; i < widget.bazaars.length; i++)
            identical(old.bazaars[i], widget.bazaars[i]),
        ].every((x) => x);
    // The page creates new bazaars after each reload.
    if (!same) _load();
  }

  Future<void> _load() async {
    final request = ++_request;
    _layouts.clear();
    _failed = 0;
    _loading = true;
    final people = await loadPeople();
    if (!mounted || request != _request) return;
    _people = people;
    final wanted = widget.bazaars.where((b) => b.total > 0).toList();
    // A few at a time, so many bazaars do not overload the server.
    for (var i = 0; i < wanted.length; i += 6) {
      await Future.wait(wanted.skip(i).take(6).map((b) async {
        try {
          final data = await api.getMap(
              '/locations/${b.id}/layout', {'date': isoDate(widget.date)});
          if (request == _request) _layouts[b.id] = BazaarLayout.fromJson(data);
        } on ApiException {
          if (request == _request) _failed++;
        }
      }));
      if (!mounted || request != _request) return;
      setState(() {});
    }
    setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final day = titleCase(weekDays[widget.date.weekday - 1]);
    final bazaars = widget.bazaars;
    final note = widget.withoutDays == 0
        ? null
        : '${widget.withoutDays} ${widget.withoutDays == 1 ? 'bazaar has' : 'bazaars have'}'
            ' no opening days yet. Edit the bazaar and choose its days to see it here.';
    if (bazaars.isEmpty) {
      return SliverToBoxAdapter(
        child: EmptyState(
          icon: Icons.event_busy_outlined,
          title: 'No bazaars on $day',
          message: note ?? 'Choose another day.',
        ),
      );
    }
    return SliverMainAxisGroup(slivers: [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
        sliver: SliverToBoxAdapter(child: _summary(day)),
      ),
      if (note != null)
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          sliver: SliverToBoxAdapter(
            child: Text(note, style: const TextStyle(color: AppColors.muted)),
          ),
        ),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        sliver: SliverGrid(
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 420,
            mainAxisExtent: 426,
            mainAxisSpacing: 14,
            crossAxisSpacing: 14,
          ),
          delegate: SliverChildBuilderDelegate((context, i) {
            final layout = _layouts[bazaars[i].id];
            return BazaarCard(
              bazaar: bazaars[i],
              date: widget.date,
              onChanged: widget.onChanged,
              showPlace: true,
              // While loading, the card must not ask for the map again.
              layout: layout,
              loadMap: false,
              mapFailed: !_loading && layout == null,
              footer: layout == null
                  ? ''
                  : countStalls(layout.active, _people)
                      .take(3)
                      .map((c) => '${c.type.name} ${c.total}')
                      .join(', '),
            );
          }, childCount: bazaars.length),
        ),
      ),
    ]);
  }

  Widget _summary(String day) {
    final stalls = [for (final l in _layouts.values) ...l.active];
    final booked = stalls.where((s) => s.booking != null).length;
    final count = widget.bazaars.length;
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Panel(
          title: 'What is sold on $day',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                  '$count ${count == 1 ? 'bazaar' : 'bazaars'}, '
                  '${stallsText(stalls.length)}, $booked booked '
                  'on ${longDate(widget.date)}',
                  style: const TextStyle(color: AppColors.muted)),
              const SizedBox(height: 8),
              if (stalls.isNotEmpty)
                TypeChart(counts: countStalls(stalls, _people))
              else if (!_loading)
                const Text('These bazaars have no stalls yet.'),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: LinearProgressIndicator(),
                ),
              if (_failed > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                      '$_failed ${_failed == 1 ? 'bazaar' : 'bazaars'} could not be loaded and '
                      '${_failed == 1 ? 'is' : 'are'} not counted.',
                      style: const TextStyle(color: AppColors.error)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
