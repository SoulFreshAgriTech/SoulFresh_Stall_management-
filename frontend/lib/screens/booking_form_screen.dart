import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/date_bar.dart';
import 'booking_detail_screen.dart';
import 'customer_form_screen.dart';
import 'customer_picker_screen.dart';

/// Book a stall in three steps, or change an existing booking on one page.
class BookingFormScreen extends StatefulWidget {
  const BookingFormScreen.create({
    super.key,
    required this.bazaarId,
    required this.bazaarName,
    required this.stallId,
    required this.stallNumber,
    required this.capacity,
    required this.date,
    this.openingDays = const [],
  })  : booking = null,
        customer = null;

  const BookingFormScreen.edit({
    super.key,
    required Map<String, dynamic> this.booking,
    required Customer this.customer,
    required this.bazaarId,
    required this.bazaarName,
    required this.stallId,
    required this.stallNumber,
    required this.capacity,
    required this.date,
  }) : openingDays = const [];

  final Map<String, dynamic>? booking;
  final Customer? customer;
  final int bazaarId;
  final String bazaarName;
  final int stallId;
  final String stallNumber;
  final int capacity;
  final DateTime date;

  /// Used to warn about a day on which the bazaar is closed.
  final List<String> openingDays;

  @override
  State<BookingFormScreen> createState() => _BookingFormScreenState();
}

class _BookingFormScreenState extends State<BookingFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _stallCharge =
      TextEditingController(text: _plain(widget.booking?['stall_charge']));
  late final _tableCharge =
      TextEditingController(text: _plain(widget.booking?['per_table_charge']));
  late DateTime _date = widget.date;
  late Customer? _customer = widget.customer;
  late int _tables = (widget.booking?['table_count'] as int?) ?? 1;
  String? _customerError;

  /// 0 customer, 1 charges, 2 check. Used only for a new booking.
  int _step = 0;

  bool get _isNew => widget.booking == null;

  static String _plain(Object? value) {
    if (value == null) return '';
    final n = toNum(value);
    return n == n.roundToDouble() ? n.toStringAsFixed(0) : n.toStringAsFixed(2);
  }

  double get _total =>
      toNum(_stallCharge.text.trim()) +
      _tables * toNum(_tableCharge.text.trim());

  @override
  void dispose() {
    _stallCharge.dispose();
    _tableCharge.dispose();
    super.dispose();
  }

  Future<void> _pickCustomer() async {
    var picked =
        await openPage<Customer>(context, const CustomerPickerScreen());
    if (picked == null || !mounted) return;
    // Customers saved before the address became compulsory may not have one.
    if (_isNew && picked.address.isEmpty) {
      showMessage(context, 'Add the address of ${picked.name} before booking.');
      picked = await openPage<Customer>(
          context, CustomerFormScreen(customer: picked));
      if (picked == null || !mounted) return;
    }
    setState(() {
      _customer = picked;
      _customerError = null;
      if (_isNew) _step = 1;
    });
  }

  Future<void> _save() async {
    final customer = _customer;
    setState(() =>
        _customerError = customer == null ? 'Choose a customer first' : null);
    // The amounts of a new booking were checked on step 2.
    final valid = _isNew || _form.currentState!.validate();
    if (!valid || customer == null) return;

    final body = <String, dynamic>{
      'customer_id': customer.id,
      'location_id': widget.bazaarId,
      'stall_id': widget.stallId,
      'booking_date': isoDate(_date),
      'table_count': _tables,
      'stall_charge': _stallCharge.text.trim(),
      'per_table_charge': _tableCharge.text.trim(),
    };
    Map<String, dynamic>? saved;
    final ok = await attempt(context, () async {
      saved = _isNew
          ? await api.post('/bookings/', body)
          : await api.put('/bookings/${widget.booking!['id']}', body);
    }, success: _isNew ? 'Stall booked' : 'Booking saved');
    if (!ok || !mounted) return;
    if (_isNew) {
      // Go straight to the booking, where a payment can be added.
      Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(
          builder: (_) => BookingDetailScreen(bookingId: saved!['id'] as int),
        ),
      );
    } else {
      Navigator.pop(context, true);
    }
  }

  String? _checkMoney(String value) {
    final text = value.trim();
    if (!RegExp(r'^\d{1,7}(\.\d{1,2})?$').hasMatch(text)) {
      return 'Enter an amount, for example 500';
    }
    return null;
  }

  void _next() {
    if (_step == 0 && _customer == null) {
      setState(() => _customerError = 'Choose a customer first');
      return;
    }
    if (_step == 1 && !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _step++);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isNew || _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _step--);
      },
      child: Scaffold(
        appBar: AppBar(title: Text(_isNew ? 'Book a stall' : 'Edit booking')),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Narrow(
              width: 560,
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _isNew
                      ? _steps()
                      : [
                          _stallPanel(),
                          const SizedBox(height: 16),
                          _customerPanel(),
                          const SizedBox(height: 20),
                          ..._charges(),
                          const SizedBox(height: 16),
                          BusyButton(label: 'Save changes', onPressed: _save),
                        ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _steps() {
    final last = _step == 2;
    return [
      _progress(),
      const SizedBox(height: 18),
      ...switch (_step) {
        0 => [_stallPanel(), const SizedBox(height: 16), _customerPanel()],
        1 => _charges(),
        _ => [_review()],
      },
      const SizedBox(height: 20),
      Row(children: [
        if (_step > 0) ...[
          Expanded(
            child: OutlinedButton(
              onPressed: () => setState(() => _step--),
              child: const Text('Back'),
            ),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          flex: 2,
          child: last
              ? BusyButton(
                  label: 'Book stall', icon: Icons.check, onPressed: _save)
              : FilledButton(onPressed: _next, child: const Text('Continue')),
        ),
      ]),
    ];
  }

  Widget _progress() {
    const names = ['Customer', 'Charges', 'Check'];
    return Semantics(
      label: 'Step ${_step + 1} of 3: ${names[_step]}',
      excludeSemantics: true,
      child: Row(children: [
        for (var i = 0; i < names.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 6,
                  decoration: BoxDecoration(
                    color: i <= _step ? AppColors.forest : AppColors.line,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(height: 6),
                Text(names[i],
                    style: TextStyle(
                        fontWeight:
                            i == _step ? FontWeight.w700 : FontWeight.w400,
                        color:
                            i <= _step ? AppColors.forest : AppColors.muted)),
              ],
            ),
          ),
        ],
      ]),
    );
  }

  Widget _stallPanel() {
    final closed = widget.openingDays.isNotEmpty &&
        !widget.openingDays.contains(weekDays[_date.weekday - 1]);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Stall ${widget.stallNumber}',
              style:
                  const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
          Text(widget.bazaarName,
              style: const TextStyle(fontSize: 16, color: AppColors.muted)),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () async {
              final picked = await pickDate(context, _date, first: today());
              if (picked != null && mounted) setState(() => _date = picked);
            },
            icon: const Icon(Icons.calendar_today_outlined, size: 18),
            label: Text(longDate(_date)),
          ),
          if (closed)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                  'This bazaar opens on ${daysText(widget.openingDays)}. Check the date before you book.',
                  style: const TextStyle(color: AppColors.noticeText)),
            ),
        ],
      ),
    );
  }

  Widget _customerPanel() {
    final customer = _customer;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Panel(
        padding: EdgeInsets.zero,
        onTap: _pickCustomer,
        child: ListTile(
          leading: const Icon(Icons.person_outline),
          title: Text(customer?.name ?? 'Choose customer',
              style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(customer?.mobile ?? 'Search by name or mobile number'),
          trailing: const Icon(Icons.chevron_right),
        ),
      ),
      if (_customerError != null)
        Padding(
          padding: const EdgeInsets.only(left: 12, top: 6),
          child: Text(_customerError!,
              style: const TextStyle(color: AppColors.error)),
        ),
    ]);
  }

  List<Widget> _charges() => [
        CountField(
          label: 'Tables (up to ${widget.capacity})',
          value: _tables,
          max: widget.capacity,
          onChanged: (v) => setState(() => _tables = v),
        ),
        const SizedBox(height: 14),
        Field(
          label: 'Stall charge (₹)',
          controller: _stallCharge,
          keyboard: const TextInputType.numberWithOptions(decimal: true),
          validator: _checkMoney,
          onChanged: (_) => setState(() {}),
        ),
        Field(
          label: 'Charge for each table (₹)',
          controller: _tableCharge,
          keyboard: const TextInputType.numberWithOptions(decimal: true),
          validator: _checkMoney,
          onChanged: (_) => setState(() {}),
        ),
        InfoRow('Total', money(_total), strong: true),
      ];

  Widget _review() => Panel(
        title: 'Check the booking',
        child: Column(children: [
          InfoRow('Bazaar', widget.bazaarName),
          InfoRow('Stall', widget.stallNumber),
          InfoRow('Date', longDate(_date)),
          InfoRow('Customer', _customer?.name ?? ''),
          InfoRow('Mobile', _customer?.mobile ?? ''),
          const Divider(height: 24),
          InfoRow('Stall charge', money(_stallCharge.text.trim())),
          InfoRow('Tables', '$_tables × ${money(_tableCharge.text.trim())}'),
          InfoRow('Total', money(_total), strong: true),
        ]),
      );
}
