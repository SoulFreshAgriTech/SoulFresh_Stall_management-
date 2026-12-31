import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/theme.dart';

/// Previous day, chosen date, next day.
class DateBar extends StatelessWidget {
  const DateBar({super.key, required this.date, required this.onChanged});

  final DateTime date;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) {
    final isToday = date == today();
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          tooltip: 'Previous day',
          onPressed: () => onChanged(addDays(date, -1)),
          icon: const Icon(Icons.chevron_left),
        ),
        TextButton.icon(
          onPressed: () async {
            final picked = await pickDate(context, date);
            if (picked != null) onChanged(picked);
          },
          icon: const Icon(Icons.calendar_today_outlined, size: 18),
          label: Text(isToday ? 'Today, ${shortDate(date)}' : longDate(date),
              style: const TextStyle(
                  fontWeight: FontWeight.w600, color: AppColors.ink)),
        ),
        IconButton(
          tooltip: 'Next day',
          onPressed: () => onChanged(addDays(date, 1)),
          icon: const Icon(Icons.chevron_right),
        ),
      ]),
    );
  }
}

Future<DateTime?> pickDate(BuildContext context, DateTime initial,
    {DateTime? first}) async {
  final start = first ?? DateTime(2020);
  final picked = await showDatePicker(
    context: context,
    initialDate: initial.isBefore(start) ? start : initial,
    firstDate: start,
    lastDate: DateTime(today().year + 3, 12, 31),
  );
  return picked == null
      ? null
      : DateTime(picked.year, picked.month, picked.day);
}

/// Shows the chosen period and opens a calendar to change it.
class RangeButton extends StatelessWidget {
  const RangeButton({super.key, required this.range, required this.onChanged});

  final DateTimeRange? range;
  final ValueChanged<DateTimeRange?> onChanged;

  @override
  Widget build(BuildContext context) {
    final r = range;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Flexible(
        child: OutlinedButton.icon(
          onPressed: () async {
            final picked = await showDateRangePicker(
              context: context,
              initialDateRange: r,
              firstDate: DateTime(2020),
              lastDate: DateTime(today().year + 3, 12, 31),
            );
            if (picked != null) onChanged(picked);
          },
          icon: const Icon(Icons.date_range_outlined, size: 20),
          label: Text(
              r == null
                  ? 'All dates'
                  : '${shortDate(r.start)} – ${shortDate(r.end)}',
              overflow: TextOverflow.ellipsis),
        ),
      ),
      if (r != null)
        IconButton(
          tooltip: 'Show all dates',
          onPressed: () => onChanged(null),
          icon: const Icon(Icons.close),
        ),
    ]);
  }
}
