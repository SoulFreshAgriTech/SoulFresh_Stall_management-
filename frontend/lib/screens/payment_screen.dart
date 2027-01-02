import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/modern.dart';

/// What a payment is for. Shown while paying and on the receipt.
typedef PaymentFor = ({
  int bookingId,
  String customer,
  String mobile,
  String bazaar,
  String stall,
  String date,
});

String paymentModeName(Object? mode) {
  final text = '${mode ?? ''}';
  return text == 'UPI' ? text : titleCase(text);
}

/// Record money received. Closes with true after the payment is saved.
class PaymentScreen extends StatefulWidget {
  const PaymentScreen({super.key, required this.about, required this.pending});

  final PaymentFor about;
  final double pending;

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  static const _modes = [
    ('CASH', Icons.payments_outlined),
    ('UPI', Icons.qr_code_2),
    ('CARD', Icons.credit_card),
    ('BANK TRANSFER', Icons.account_balance_outlined),
  ];

  final _form = GlobalKey<FormState>();
  late final _amount = TextEditingController(text: _plain(widget.pending));
  final _notes = TextEditingController();
  String _mode = 'CASH';
  String? _error;

  static String _plain(double n) =>
      n == n.roundToDouble() ? n.toStringAsFixed(0) : n.toStringAsFixed(2);

  @override
  void dispose() {
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  String? _check(String? value) {
    final text = (value ?? '').trim();
    if (!RegExp(r'^\d{1,8}(\.\d{1,2})?$').hasMatch(text) || toNum(text) <= 0) {
      return 'Enter an amount, for example 500';
    }
    if (toNum(text) > widget.pending + 0.001) {
      return 'Only ${money(widget.pending)} is still to be paid';
    }
    return null;
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _error = null);
    final notes = _notes.text.trim();
    try {
      final saved = await api.post('/payments/', {
        'booking_id': widget.about.bookingId,
        'amount': _amount.text.trim(),
        'payment_mode': _mode,
        'notes': notes.isEmpty ? null : notes,
      });
      if (!mounted) return;
      Navigator.pushReplacement<void, bool>(
        context,
        MaterialPageRoute<void>(
          builder: (_) => ReceiptScreen(
            about: widget.about,
            payment: saved,
            isNew: true,
            pending: widget.pending - toNum(saved['amount']),
          ),
        ),
        result: true,
      );
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Widget _quick(String label, double amount) => ActionChip(
        label: Text('$label ${money(amount)}'),
        onPressed: () => setState(() => _amount.text = _plain(amount)),
      );

  @override
  Widget build(BuildContext context) {
    final about = widget.about;
    final half = (widget.pending / 2).floorToDouble();
    return Scaffold(
      appBar: AppBar(title: const Text('Add payment')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Narrow(
            width: 480,
            child: FormCard(
                child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: CircleAvatar(
                      radius: 32,
                      backgroundColor: AppColors.mint,
                      child: Text(
                          about.customer.isEmpty
                              ? '?'
                              : about.customer.characters.first.toUpperCase(),
                          style: const TextStyle(
                              fontSize: 26,
                              color: AppColors.ink,
                              fontWeight: FontWeight.w700)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text('From ${about.customer}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.w700)),
                  Text('Stall ${about.stall}, ${about.bazaar}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.muted)),
                  const SizedBox(height: 18),
                  TextFormField(
                    controller: _amount,
                    validator: _check,
                    textAlign: TextAlign.center,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(
                        fontSize: 40,
                        height: 1.2,
                        color: AppColors.ink,
                        fontWeight: FontWeight.w700),
                    decoration: const InputDecoration(
                      labelText: 'Amount received (₹)',
                      floatingLabelAlignment: FloatingLabelAlignment.center,
                      floatingLabelBehavior: FloatingLabelBehavior.always,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _quick('Full', widget.pending),
                      if (half >= 1) _quick('Half', half),
                    ],
                  ),
                  const SizedBox(height: 22),
                  const Text('Paid by',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  for (final (mode, icon) in _modes) _modeTile(mode, icon),
                  const SizedBox(height: 10),
                  Field(
                      label: 'Note (optional)',
                      controller: _notes,
                      maxLength: 255),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(_error!,
                          style: const TextStyle(color: AppColors.error)),
                    ),
                  BusyButton(
                      label: 'Save payment',
                      icon: Icons.check,
                      onPressed: _save),
                ],
              ),
            )),
          ),
        ),
      ),
    );
  }

  Widget _modeTile(String mode, IconData icon) {
    final selected = _mode == mode;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? AppColors.mintSoft : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
              color: selected ? AppColors.forest : AppColors.line,
              width: selected ? 2 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          selected: selected,
          selectedColor: AppColors.forest,
          leading: Icon(icon),
          title: Text(paymentModeName(mode),
              style: const TextStyle(fontWeight: FontWeight.w600)),
          trailing: selected ? const Icon(Icons.check_circle) : null,
          onTap: () => setState(() => _mode = mode),
        ),
      ),
    );
  }
}

/// The receipt of one payment.
class ReceiptScreen extends StatelessWidget {
  const ReceiptScreen({
    super.key,
    required this.about,
    required this.payment,
    this.isNew = false,
    this.pending,
  });

  final PaymentFor about;
  final Map<String, dynamic> payment;
  final bool isNew;

  /// Known only right after paying.
  final double? pending;

  List<(String, String)> get _rows => [
        ('Receipt number', '${payment['id']}'),
        ('Received on', showDate(payment['payment_date'])),
        ('Paid by', paymentModeName(payment['payment_mode'])),
        ('Customer', about.customer),
        ('Mobile', about.mobile),
        ('Bazaar', about.bazaar),
        ('Stall', about.stall),
        ('Booked for', about.date),
        ('Booking number', '${about.bookingId}'),
        if ('${payment['notes'] ?? ''}'.isNotEmpty)
          ('Note', '${payment['notes']}'),
        if (pending != null)
          ('Still to pay', money(pending! < 0.01 ? 0 : pending)),
      ];

  Future<void> _share(BuildContext context) async {
    final text = [
      'Payment receipt',
      'Amount: ${money(payment['amount'])}',
      for (final (label, value) in _rows) '$label: $value',
    ].join('\n');
    try {
      await Share.share(text, subject: 'Payment receipt');
    } catch (_) {
      if (context.mounted) {
        showMessage(context, 'Sharing is not available on this device.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Receipt')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Narrow(
            width: 480,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Panel(
                  padding: const EdgeInsets.all(24),
                  child: Column(children: [
                    const CircleAvatar(
                      radius: 34,
                      backgroundColor: AppColors.mint,
                      child: Icon(Icons.check, size: 40, color: AppColors.free),
                    ),
                    const SizedBox(height: 12),
                    Text(isNew ? 'Payment saved' : 'Payment received',
                        style: const TextStyle(
                            fontSize: 16, color: AppColors.muted)),
                    Text(money(payment['amount']),
                        style: const TextStyle(
                            fontSize: 38,
                            height: 1.2,
                            fontWeight: FontWeight.w700)),
                    const Divider(height: 32),
                    for (final (label, value) in _rows) InfoRow(label, value),
                  ]),
                ),
                const SizedBox(height: 18),
                OutlinedButton.icon(
                  onPressed: () => _share(context),
                  icon: const Icon(Icons.share_outlined, size: 20),
                  label: const Text('Share receipt'),
                ),
                const SizedBox(height: 10),
                FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Done')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
