import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/stall_types.dart';
import '../core/theme.dart';

String stallsText(int n) => n == 1 ? '1 stall' : '$n stalls';

List<TypeCount> countStalls(
        Iterable<MapStall> stalls, Map<int, Customer> people) =>
    countTypes(stalls.map(
        (s) => (type: typeOf(s.sells(people)), booked: s.booking != null)));

/// How many stalls sell each type of goods. Tap a bar to choose that type.
class TypeChart extends StatelessWidget {
  const TypeChart(
      {super.key, required this.counts, this.selected, this.onSelect});

  final List<TypeCount> counts;
  final StallType? selected;
  final ValueChanged<StallType>? onSelect;

  @override
  Widget build(BuildContext context) {
    final all = counts.fold<int>(0, (sum, c) => sum + c.total);
    final most = counts.fold<int>(1, (m, c) => c.total > m ? c.total : m);
    return Column(children: [
      for (final c in counts) _row(c, all, most),
    ]);
  }

  Widget _row(TypeCount c, int all, int most) {
    final quiet = selected != null && selected != c.type;
    final percent = (c.total * 100 / all).round();
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(children: [
        SizedBox(
          width: 92,
          child: Text(c.type.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontWeight:
                      selected == c.type ? FontWeight.w700 : FontWeight.w400)),
        ),
        Expanded(
          child: Opacity(
            opacity: quiet ? 0.35 : 1,
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: c.total / most,
                child: Container(
                  height: 20,
                  decoration: BoxDecoration(
                    color: Color(c.type.color),
                    borderRadius: const BorderRadius.horizontal(
                        right: Radius.circular(4)),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 104,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(stallsText(c.total),
                  style: const TextStyle(
                      height: 1.2, fontWeight: FontWeight.w700)),
              Text('${c.booked} booked',
                  style: const TextStyle(
                      fontSize: 13, height: 1.2, color: AppColors.muted)),
            ],
          ),
        ),
      ]),
    );
    return Tooltip(
      message: '${c.type.name}: ${c.total} of $all stalls ($percent%), '
          '${c.booked} booked',
      child: onSelect == null
          ? row
          : InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => onSelect!(c.type),
              child: row,
            ),
    );
  }
}

/// A coloured dot for a type.
class TypeDot extends StatelessWidget {
  const TypeDot(this.type, {super.key});

  final StallType type;

  @override
  Widget build(BuildContext context) => Container(
        width: 14,
        height: 14,
        decoration: BoxDecoration(
            color: Color(type.color), borderRadius: BorderRadius.circular(4)),
      );
}

/// Ready-made types for a text box. Typing other words is still possible.
class TypeSuggestions extends StatelessWidget {
  const TypeSuggestions(this.controller, {super.key});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final type in stallTypes)
            ActionChip(
              avatar: TypeDot(type),
              label: Text(type.name),
              onPressed: () => controller.text = type.name,
            ),
        ]),
      );
}
