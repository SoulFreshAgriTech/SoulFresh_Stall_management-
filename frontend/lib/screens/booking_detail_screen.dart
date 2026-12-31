import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'booking_form_screen.dart';
import 'payment_screen.dart';

typedef _Data = ({
  Map<String, dynamic> booking,
  Map<String, dynamic> bazaar,
  Map<String, dynamic> stall,
  Map<String, dynamic> summary,
  Customer customer,
  List<Map<String, dynamic>> payments,
});

class BookingDetailScreen extends StatelessWidget {
  const BookingDetailScreen({super.key, required this.bookingId});

  final int bookingId;

  Future<_Data> _load() async {
    final booking = await api.getMap('/bookings/$bookingId');
    final maps = await Future.wait([
      api.getMap('/locations/${booking['location_id']}'),
      api.getMap('/stalls/${booking['stall_id']}'),
      api.getMap('/customers/${booking['customer_id']}'),
      api.getMap('/payments/booking/$bookingId/summary'),
    ]);
    final payments = await api.getList('/payments/booking/$bookingId');
    return (
      booking: booking,
      bazaar: maps[0],
      stall: maps[1],
      customer: Customer.fromJson(maps[2]),
      summary: maps[3],
      payments: payments,
    );
  }

  Future<void> _cancel(
      BuildContext context, _Data data, VoidCallback reload) async {
    final paid = toNum(data.summary['total_paid']);
    final yes = await confirm(
      context,
      title: 'Cancel this booking?',
      message: paid > 0
          ? '${money(paid)} was already paid. The payment stays on record; return the money to the customer separately. This cannot be undone.'
          : 'The stall becomes free for this date. This cannot be undone.',
      action: 'Cancel booking',
      cancel: 'Keep booking',
    );
    if (!yes || !context.mounted) return;
    await attempt(context, () async {
      await api.patch('/bookings/$bookingId/cancel');
    }, success: 'Booking cancelled');
    reload();
  }

  Future<void> _edit(
      BuildContext context, _Data data, VoidCallback reload) async {
    final saved = await openPage<bool>(
      context,
      BookingFormScreen.edit(
        booking: data.booking,
        customer: data.customer,
        bazaarId: data.booking['location_id'] as int,
        bazaarName: data.bazaar['location_name'] as String,
        stallId: data.booking['stall_id'] as int,
        stallNumber: data.stall['stall_number'] as String,
        capacity: data.stall['total_table_count'] as int,
        date: parseDate(data.booking['booking_date'])!,
      ),
    );
    if (saved == true) reload();
  }

  PaymentFor _about(_Data data) => (
        bookingId: bookingId,
        customer: data.customer.name,
        mobile: data.customer.mobile,
        bazaar: '${data.bazaar['location_name']}, ${data.bazaar['city']}',
        stall: '${data.stall['stall_number']}',
        date: showDate(data.booking['booking_date']),
      );

  Future<void> _pay(BuildContext context, _Data data, double pending,
      VoidCallback reload) async {
    final saved = await openPage<bool>(
        context, PaymentScreen(about: _about(data), pending: pending));
    if (saved == true) reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Booking #$bookingId')),
      body: AsyncView<_Data>(load: _load, builder: _content),
    );
  }

  Widget _content(BuildContext context, _Data data, VoidCallback reload) {
    final booking = data.booking;
    final confirmed = booking['booking_status'] == 'CONFIRMED';
    final pending = toNum(data.summary['pending_amount']);
    final paid = toNum(data.summary['total_paid']);
    final mayChange =
        session.isMainAdmin || booking['created_by'] == session.user?.id;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Narrow(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Panel(
                title: 'Stall ${data.stall['stall_number']}',
                trailing: confirmed
                    ? const Pill.free('Confirmed')
                    : const Pill('Cancelled'),
                child: Column(children: [
                  InfoRow('Bazaar',
                      '${data.bazaar['location_name']}, ${data.bazaar['city']}'),
                  InfoRow('Date', showDate(booking['booking_date'])),
                  InfoRow('Customer', data.customer.name),
                  InfoRow('Mobile', data.customer.mobile),
                  const Divider(height: 24),
                  InfoRow('Stall charge', money(booking['stall_charge'])),
                  InfoRow('Tables',
                      '${booking['table_count']} × ${money(booking['per_table_charge'])}'),
                  InfoRow('Total', money(booking['total_charges']),
                      strong: true),
                ]),
              ),
              const SizedBox(height: 16),
              Panel(
                title: 'Payments',
                trailing: !confirmed
                    ? null
                    : pending <= 0
                        ? const Pill.free('Paid')
                        : paid > 0
                            ? const Pill.notice('Part paid')
                            : const Pill.booked('Not paid'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    InfoRow('Paid', money(paid)),
                    if (confirmed)
                      InfoRow('Still to collect', money(pending), strong: true),
                    for (final p in data.payments) ...[
                      const Divider(height: 20),
                      InkWell(
                          onTap: () => openPage<void>(context,
                              ReceiptScreen(about: _about(data), payment: p)),
                          child: Row(children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                      '${paymentModeName(p['payment_mode'])} · ${showDate(p['payment_date'])}'),
                                  if ('${p['notes'] ?? ''}'.isNotEmpty)
                                    Text('${p['notes']}',
                                        style: const TextStyle(
                                            color: AppColors.muted)),
                                ],
                              ),
                            ),
                            Text(money(p['amount']),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600)),
                            const Icon(Icons.chevron_right,
                                color: AppColors.muted),
                          ])),
                    ],
                    if (confirmed && pending > 0) ...[
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: () => _pay(context, data, pending, reload),
                        icon: const Icon(Icons.currency_rupee, size: 20),
                        label: const Text('Add payment'),
                      ),
                    ],
                  ],
                ),
              ),
              if (confirmed && mayChange) ...[
                const SizedBox(height: 16),
                Row(children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _edit(context, data, reload),
                      child: const Text('Edit booking'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.error),
                      onPressed: () => _cancel(context, data, reload),
                      child: const Text('Cancel booking'),
                    ),
                  ),
                ]),
              ] else if (confirmed)
                const Padding(
                  padding: EdgeInsets.only(top: 16),
                  child: Text(
                      'Another staff member made this booking, so only they or the main admin can edit or cancel it.',
                      style: TextStyle(color: AppColors.muted)),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
