import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/date_bar.dart';
import 'booking_detail_screen.dart';

/// All bookings, with filters. New bookings start from the stall map.
class BookingsScreen extends StatefulWidget {
  const BookingsScreen({super.key});

  @override
  State<BookingsScreen> createState() => _BookingsScreenState();
}

class _BookingsScreenState extends State<BookingsScreen> {
  DateTimeRange? _range;
  String? _status;
  String _search = '';

  Future<Map<String, dynamic>> _load() {
    final r = _range;
    return api.getMap('/reports/bookings', {
      'start_date': r == null ? null : isoDate(r.start),
      'end_date': r == null ? null : isoDate(r.end),
      'status': _status,
    });
  }

  bool _matches(Map<String, dynamic> row) {
    final text = _search.trim().toLowerCase();
    if (text.isEmpty) return true;
    return ['customer_name', 'customer_mobile', 'location_name', 'stall_number']
        .any((key) => '${row[key]}'.toLowerCase().contains(text));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                onChanged: (v) => setState(() => _search = v),
                decoration: const InputDecoration(
                  labelText: 'Search customer, mobile, bazaar or stall',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  RangeButton(
                      range: _range,
                      onChanged: (r) => setState(() => _range = r)),
                  for (final option in const {
                    null: 'All',
                    'CONFIRMED': 'Confirmed',
                    'CANCELLED': 'Cancelled',
                  }.entries)
                    ChoiceChip(
                      label: Text(option.value),
                      selected: _status == option.key,
                      showCheckmark: false,
                      selectedColor: AppColors.mint,
                      onSelected: (_) => setState(() => _status = option.key),
                    ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: AsyncView<Map<String, dynamic>>(
            key: ValueKey('$_range $_status'),
            load: _load,
            builder: (context, data, reload) {
              final rows = (data['records'] as List)
                  .cast<Map<String, dynamic>>()
                  .where(_matches)
                  .toList();
              if (rows.isEmpty) {
                return const EmptyState(
                  icon: Icons.event_busy_outlined,
                  title: 'No bookings found',
                  message:
                      'Change the filters, or open Bazaars and tap a free stall to book it.',
                );
              }
              return RefreshIndicator(
                onRefresh: () async => reload(),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                  itemCount: rows.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, i) => _tile(rows[i], reload),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _tile(Map<String, dynamic> row, VoidCallback reload) {
    return Panel(
      padding: EdgeInsets.zero,
      child: ListTile(
        title: Text('${row['customer_name']}',
            style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(
            '${row['location_name']}, stall ${row['stall_number']}\n${showDate(row['booking_date'])} · ${row['customer_mobile']}'),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(money(row['total_charges']),
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            Text(titleCase('${row['booking_status']}'),
                style: TextStyle(
                    fontSize: 13,
                    color: row['booking_status'] == 'CONFIRMED'
                        ? AppColors.free
                        : AppColors.muted)),
          ],
        ),
        onTap: () async {
          await openPage<void>(context,
              BookingDetailScreen(bookingId: row['booking_id'] as int));
          reload();
        },
      ),
    );
  }
}
