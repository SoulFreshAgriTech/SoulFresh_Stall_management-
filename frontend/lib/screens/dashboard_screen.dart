import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/cards.dart';
import 'booking_detail_screen.dart';

typedef _Data = ({
  Map<String, dynamic> summary,
  Map<String, dynamic> revenue,
  List<Map<String, dynamic>> recent,
});

Future<_Data> _load() async {
  final results = await Future.wait([
    api.getMap('/dashboard/summary'),
    api.getMap('/dashboard/revenue'),
    api.getMap('/dashboard/recent-bookings', {'limit': 6}),
  ]);
  return (
    summary: results[0],
    revenue: results[1],
    recent: (results[2]['bookings'] as List).cast<Map<String, dynamic>>(),
  );
}

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key, required this.onOpenBazaars});

  final VoidCallback onOpenBazaars;

  @override
  Widget build(BuildContext context) {
    return AsyncView<_Data>(
      load: _load,
      builder: (context, data, reload) => RefreshIndicator(
        onRefresh: () async => reload(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            _TodayBand(summary: data.summary, onOpenBazaars: onOpenBazaars),
            const SizedBox(height: 16),
            LayoutBuilder(builder: (context, c) {
              final chart = _RevenuePanel(revenue: data.revenue);
              final recent = _RecentPanel(rows: data.recent, reload: reload);
              if (c.maxWidth < 820) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [chart, const SizedBox(height: 16), recent],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: chart),
                  const SizedBox(width: 16),
                  Expanded(flex: 2, child: recent),
                ],
              );
            }),
          ],
        ),
      ),
    );
  }
}

/// Today's collection as the one big number, then four small figures.
class _TodayBand extends StatelessWidget {
  const _TodayBand({required this.summary, required this.onOpenBazaars});

  final Map<String, dynamic> summary;
  final VoidCallback onOpenBazaars;

  @override
  Widget build(BuildContext context) {
    final figures = [
      ('Bookings today', '${summary['today_confirmed_bookings']}'),
      ('Still to collect', money(summary['pending_payment_amount'])),
      ('Active stalls', '${summary['active_stalls']}'),
      ('Active customers', '${summary['active_customers']}'),
    ];
    return LayoutBuilder(builder: (context, box) {
      final columns = box.maxWidth < 640 ? 2 : 4;
      final width = (box.maxWidth - 12 * (columns - 1)) / columns;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _collection(),
        const SizedBox(height: 12),
        Wrap(spacing: 12, runSpacing: 12, children: [
          for (final (label, value) in figures)
            SizedBox(
              width: width,
              child: Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppColors.muted)),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(value,
                          style: const TextStyle(
                              fontSize: 24,
                              height: 1.2,
                              fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
              ),
            ),
        ]),
      ]);
    });
  }

  Widget _collection() {
    return Panel(
      padding: const EdgeInsets.all(24),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.end,
        spacing: 20,
        runSpacing: 18,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Collected today, ${shortDate(today())}',
                  style: const TextStyle(fontSize: 16, color: AppColors.muted)),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(money(summary['today_collection']),
                    style: const TextStyle(
                        fontSize: 48,
                        height: 1.2,
                        fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          FilledButton(
            onPressed: onOpenBazaars,
            child: const Text('Book a stall'),
          ),
        ],
      ),
    );
  }
}

class _RevenuePanel extends StatefulWidget {
  const _RevenuePanel({required this.revenue});

  final Map<String, dynamic> revenue;

  @override
  State<_RevenuePanel> createState() => _RevenuePanelState();
}

class _RevenuePanelState extends State<_RevenuePanel> {
  String _period = 'daily';

  List<(String, double)> get _bars {
    final rows = (widget.revenue[_period] as List).cast<Map<String, dynamic>>();
    return [
      for (final row in rows) (_label(row), toNum(row['collection'])),
    ];
  }

  String _label(Map<String, dynamic> row) {
    if (_period == 'monthly') {
      return monthName(int.parse('${row['month']}'.split('-')[1]));
    }
    final d = parseDate(row[_period == 'daily' ? 'date' : 'week_start'])!;
    return _period == 'daily'
        ? titleCase(weekDays[d.weekday - 1]).substring(0, 3)
        : '${d.day}/${d.month}';
  }

  @override
  Widget build(BuildContext context) {
    final bars = _bars;
    final top = bars.fold<double>(0, (m, b) => math.max(m, b.$2));
    final total = bars.fold<double>(0, (s, b) => s + b.$2);
    final caption = switch (_period) {
      'daily' => 'in the last 7 days',
      'weekly' => 'in the last 8 weeks',
      _ => 'in the last 12 months',
    };
    return Panel(
      title: 'Collection',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 'daily', label: Text('Days')),
            ButtonSegment(value: 'weekly', label: Text('Weeks')),
            ButtonSegment(value: 'monthly', label: Text('Months')),
          ],
          selected: {_period},
          onSelectionChanged: (v) => setState(() => _period = v.first),
        ),
        const SizedBox(height: 12),
        Text('${money(total)} $caption',
            style: const TextStyle(color: AppColors.muted)),
        const SizedBox(height: 12),
        SizedBox(
          height: 190,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final bar in bars)
              Expanded(
                child: Tooltip(
                  message: '${bar.$1}: ${money(bar.$2)}',
                  triggerMode: TooltipTriggerMode.tap,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      ChartBar(
                          height:
                              top == 0 ? 2 : math.max(2, 150 * bar.$2 / top)),
                      const SizedBox(height: 6),
                      Text(bar.$1,
                          maxLines: 1,
                          softWrap: false,
                          style: const TextStyle(
                              fontSize: 12, color: AppColors.muted)),
                    ],
                  ),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _RecentPanel extends StatelessWidget {
  const _RecentPanel({required this.rows, required this.reload});

  final List<Map<String, dynamic>> rows;
  final VoidCallback reload;

  @override
  Widget build(BuildContext context) {
    return Panel(
      title: 'Latest bookings',
      child: rows.isEmpty
          ? const Text('No bookings yet. Book a stall to see it here.',
              style: TextStyle(color: AppColors.muted))
          : Column(children: [
              for (final row in rows)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${row['customer_name']}',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(
                      '${row['location_name']}, stall ${row['stall_number']}\n${showDate(row['booking_date'])}'),
                  trailing: row['booking_status'] == 'CONFIRMED'
                      ? Text(money(row['total_charges']),
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w600))
                      : const Pill('Cancelled'),
                  onTap: () async {
                    await openPage<void>(
                        context,
                        BookingDetailScreen(
                            bookingId: row['booking_id'] as int));
                    reload();
                  },
                ),
            ]),
    );
  }
}
