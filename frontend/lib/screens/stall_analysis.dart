import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/models.dart';
import '../core/stall_types.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/stall_type_widgets.dart';

/// What a bazaar sells: a chart by type, then every stall with its owner.
class StallAnalysis extends StatefulWidget {
  const StallAnalysis({
    super.key,
    required this.stalls,
    required this.people,
    required this.date,
    required this.onTapStall,
    this.onSetTypes,
  });

  final List<MapStall> stalls;
  final Map<int, Customer> people;
  final DateTime date;
  final ValueChanged<MapStall> onTapStall;
  final VoidCallback? onSetTypes;

  @override
  State<StallAnalysis> createState() => _StallAnalysisState();
}

class _StallAnalysisState extends State<StallAnalysis> {
  StallType? _chosen;

  StallType _typeOf(MapStall stall) => typeOf(stall.sells(widget.people));

  @override
  Widget build(BuildContext context) {
    final counts = countStalls(widget.stalls, widget.people);
    // The chosen type can disappear when the date changes.
    final chosen = counts.any((c) => c.type == _chosen) ? _chosen : null;
    final shown = [
      for (final s in widget.stalls)
        if (chosen == null || _typeOf(s) == chosen) s,
    ];
    final booked = widget.stalls.where((s) => s.booking != null).length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Narrow(
          width: 760,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Panel(
                title: 'Stalls by type',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        '${stallsText(widget.stalls.length)}, $booked booked '
                        'on ${longDate(widget.date)}',
                        style: const TextStyle(color: AppColors.muted)),
                    const SizedBox(height: 8),
                    TypeChart(
                      counts: counts,
                      selected: chosen,
                      onSelect: (type) => setState(
                          () => _chosen = chosen == type ? null : type),
                    ),
                    if (widget.onSetTypes != null) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: widget.onSetTypes,
                        icon: const Icon(Icons.sell_outlined, size: 20),
                        label: const Text('Set stall types'),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Row(children: [
                Expanded(
                  child: Text(
                      chosen == null
                          ? 'Every stall'
                          : '${chosen.name}: ${stallsText(shown.length)}',
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w700)),
                ),
                if (chosen != null)
                  TextButton(
                      onPressed: () => setState(() => _chosen = null),
                      child: const Text('Show all')),
              ]),
              const SizedBox(height: 8),
              Panel(
                padding: EdgeInsets.zero,
                child: Column(children: [
                  for (var i = 0; i < shown.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    StallRow(
                      stall: shown[i],
                      people: widget.people,
                      onTap: () => widget.onTapStall(shown[i]),
                    ),
                  ],
                ]),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One stall: its number, what it sells and who has it.
class StallRow extends StatelessWidget {
  const StallRow(
      {super.key,
      required this.stall,
      required this.people,
      required this.onTap});

  final MapStall stall;
  final Map<int, Customer> people;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final sells = stall.sells(people);
    final booking = stall.booking;
    final business = stall.owner(people)?.business ?? '';
    return ListTile(
      leading: SizedBox(
          width: 20, height: 40, child: Center(child: TypeDot(typeOf(sells)))),
      title: Text(
          'Stall ${stall.number}: ${sells.isEmpty ? 'type not set' : sells}',
          style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(booking == null
          ? 'No customer on this date'
          : '${booking.customerName}'
              '${business.isEmpty ? '' : ', $business'}'
              '\n${booking.customerMobile}'),
      trailing: !stall.isActive
          ? const Pill('Inactive')
          : booking == null
              ? const Pill.free('Free')
              : const Pill.booked('Booked'),
      onTap: onTap,
    );
  }
}
