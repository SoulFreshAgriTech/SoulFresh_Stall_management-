import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/date_bar.dart';
import 'booking_detail_screen.dart';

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
                        ? Text(
                            '${money(total)} ${_received ? 'received' : 'to collect'}',
                            style: const TextStyle(
                                fontSize: 24, fontWeight: FontWeight.w700))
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

  Widget _tile(Map<String, dynamic> row, VoidCallback reload) {
    final detail = _received
        ? '${row['location_name']}\n${row['payment_mode']} · ${showDate(row['payment_date'])}'
        : '${row['location_name']}, stall ${row['stall_number']}\n${showDate(row['booking_date'])} · ${row['customer_mobile']}';
    return Panel(
      padding: EdgeInsets.zero,
      child: ListTile(
        title: Text('${row['customer_name']}',
            style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(detail),
        trailing: Text(
          money(row[_received ? 'amount' : 'pending_amount']),
          style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: _received ? AppColors.free : AppColors.booked),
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
