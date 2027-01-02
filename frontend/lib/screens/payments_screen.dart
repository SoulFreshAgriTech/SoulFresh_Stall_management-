import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/modern.dart';
import '../widgets/date_bar.dart';
import 'booking_detail_screen.dart';
import 'payment_screen.dart';

/// Money still to collect, and money already received.
class PaymentsScreen extends StatefulWidget {
  const PaymentsScreen({super.key});

  @override
  State<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends State<PaymentsScreen> {
  bool _received = false;
  DateTimeRange? _range;

  Future<Map<String, dynamic>> _load() {
    final r = _range;
    return api
        .getMap(_received ? '/reports/payments' : '/reports/outstanding', {
      'start_date': r == null ? null : isoDate(r.start),
      'end_date': r == null ? null : isoDate(r.end),
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
          child: Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, label: Text('To collect')),
                  ButtonSegment(value: true, label: Text('Received')),
                ],
                selected: {_received},
                onSelectionChanged: (v) => setState(() => _received = v.first),
              ),
              RangeButton(
                  range: _range, onChanged: (r) => setState(() => _range = r)),
            ],
          ),
        ),
        Expanded(
          child: AsyncView<Map<String, dynamic>>(
            key: ValueKey('$_received $_range'),
            load: _load,
            builder: (context, data, reload) {
              final rows =
                  (data['records'] as List).cast<Map<String, dynamic>>();
              final total = data[
                  _received ? 'total_collection' : 'total_outstanding_amount'];
              if (rows.isEmpty) {
                return EmptyState(
                  icon: Icons.currency_rupee_outlined,
                  title: _received ? 'No payments found' : 'Nothing to collect',
                  message: _received
                      ? 'Payments you add to bookings appear here.'
                      : 'Every booking in this period is fully paid.',
                );
              }
              return RefreshIndicator(
                onRefresh: () async => reload(),
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                  itemCount: rows.length + 1,
                  itemBuilder: (context, i) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: i == 0
                        ? _total(total, rows.length)
                        : _tile(rows[i - 1], reload),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _total(Object? total, int count) => Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
        decoration: BoxDecoration(
          color: _received ? AppColors.mint : AppColors.amber,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_received ? 'Received' : 'Still to collect',
                    style: const TextStyle(fontSize: 16)),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(money(total),
                      style: const TextStyle(
                          fontSize: 34,
                          height: 1.2,
                          fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
          Text(
              _received
                  ? '$count ${count == 1 ? 'payment' : 'payments'}'
                  : '$count ${count == 1 ? 'booking' : 'bookings'}',
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        ]),
      );

  Widget _tile(Map<String, dynamic> row, VoidCallback reload) {
    return RecordRow(
      name: '${row['customer_name']}',
      subtitle: _received
          ? '${row['location_name']}'
          : '${row['location_name']}, stall ${row['stall_number']}',
      details: _received
          ? [
              (Icons.calendar_today_outlined, showDate(row['payment_date'])),
              (Icons.payments_outlined, paymentModeName(row['payment_mode'])),
            ]
          : [
              (Icons.calendar_today_outlined, showDate(row['booking_date'])),
              (Icons.phone_outlined, '${row['customer_mobile']}'),
            ],
      trailing: Text(
        money(row[_received ? 'amount' : 'pending_amount']),
        style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: _received ? AppColors.free : AppColors.booked),
      ),
      onTap: () async {
        await openPage<void>(
            context, BookingDetailScreen(bookingId: row['booking_id'] as int));
        reload();
      },
    );
  }
}
