import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/places.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/modern.dart';
import '../widgets/date_bar.dart';
import '../widgets/place_fields.dart';

/// Add or edit a bazaar. Returns its city when something was saved.
class BazaarFormScreen extends StatefulWidget {
  const BazaarFormScreen({super.key, this.bazaar, this.city});

  final Bazaar? bazaar;
  final String? city;

  @override
  State<BazaarFormScreen> createState() => _BazaarFormScreenState();
}

class _BazaarFormScreenState extends State<BazaarFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.bazaar?.name);
  late final _place = PlaceController(
      widget.bazaar?.city ?? widget.city ?? corporations.first.name);
  late final _caretakers = {
    for (final day in weekDays)
      day: TextEditingController(text: widget.bazaar?.caretakers[day]),
  };
  late final _address = TextEditingController(text: widget.bazaar?.address);
  late final _type = TextEditingController(text: widget.bazaar?.marketType);
  late final Set<String> _days = {...?widget.bazaar?.openingDays};
  late DateTime? _planned = widget.bazaar?.plannedOpening;
  late DateTime? _actual = widget.bazaar?.actualOpening;
  late bool _active = widget.bazaar?.isActive ?? true;
  late bool _open = widget.bazaar?.isBookingOpen ?? true;

  @override
  void dispose() {
    for (final c in [_name, _address, _type, ..._caretakers.values]) {
      c.dispose();
    }
    _place.dispose();
    super.dispose();
  }

  String get _city => _place.city;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final old = widget.bazaar;
    final type = _type.text.trim();
    final body = {
      'location_name': _name.text.trim(),
      'city': _city,
      'address': _address.text.trim(),
      'market_type': type.isEmpty ? null : type,
      'opening_days': weekDays.where(_days.contains).toList(),
      'caretakers': {
        for (final day in weekDays)
          if (_days.contains(day) && _caretakers[day]!.text.trim().isNotEmpty)
            day: _caretakers[day]!.text.trim(),
      },
      'planned_opening_date': _planned == null ? null : isoDate(_planned!),
      'actual_opening_date': _actual == null ? null : isoDate(_actual!),
    };
    final ok = await attempt(context, () async {
      if (old == null) {
        await api.post('/locations/', body);
      } else {
        await api.put('/locations/${old.id}', body);
      }
    }, success: old == null ? 'Bazaar added' : 'Bazaar saved');
    if (ok && mounted) Navigator.pop(context, _city);
  }

  Future<void> _setActive(bool value) async {
    final id = widget.bazaar!.id;
    if (!value) {
      final yes = await confirm(context,
          title: 'Deactivate this bazaar?',
          message:
              'New bookings will stop. Existing bookings and payments stay.',
          action: 'Deactivate');
      if (!yes || !mounted) return;
    }
    await attempt(context, () async {
      final data =
          await api.patch('/locations/$id/status', {'is_active': value});
      _applyStatus(data);
    });
  }

  Future<void> _setOpen(bool value) => attempt(context, () async {
        final data = await api.patch(
            '/locations/${widget.bazaar!.id}/booking-status',
            {'is_booking_open': value});
        _applyStatus(data);
      });

  void _applyStatus(Map<String, dynamic> data) {
    if (!mounted) return;
    setState(() {
      _active = data['is_active'] as bool;
      _open = data['is_booking_open'] as bool;
      _changed = true;
    });
  }

  bool _changed = false;

  Widget _dateField(
      String label, DateTime? value, ValueChanged<DateTime?> onChanged) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () async {
              final picked = await pickDate(context, value ?? today());
              if (picked != null) onChanged(picked);
            },
            icon: const Icon(Icons.calendar_today_outlined, size: 18),
            label:
                Text('$label: ${value == null ? 'not set' : shortDate(value)}'),
          ),
        ),
        if (value != null)
          IconButton(
            tooltip: 'Clear $label',
            onPressed: () => onChanged(null),
            icon: const Icon(Icons.close),
          ),
      ]),
    );
  }

  /// One box for each day the bazaar is open.
  Widget _caretakerFields() {
    final days = weekDays.where(_days.contains).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Caretaker (optional)',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
        const SizedBox(height: 10),
        if (days.isEmpty)
          const Text('Choose the opening days first.',
              style: TextStyle(color: AppColors.muted)),
        for (final day in days)
          Field(
              key: ValueKey(day),
              label: titleCase(day),
              controller: _caretakers[day]!,
              maxLength: 100),
        const SizedBox(height: 8),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.bazaar == null;
    String? needText(String v) =>
        v.trim().length < 2 ? 'Enter at least 2 characters' : null;
    return PopScope(
      canPop: !_changed,
      onPopInvokedWithResult: (didPop, _) {
        // The switches save at once, so tell the list to reload.
        if (!didPop) Navigator.pop(context, widget.bazaar!.city);
      },
      child: Scaffold(
        appBar: AppBar(title: Text(isNew ? 'Add bazaar' : 'Edit bazaar')),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Narrow(
            child: FormCard(
                child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!isNew) ...[
                    Panel(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(children: [
                        SwitchListTile(
                          title: const Text('Bazaar is active'),
                          value: _active,
                          onChanged: _setActive,
                        ),
                        SwitchListTile(
                          title: const Text('Bookings are open'),
                          value: _open,
                          onChanged: _active ? _setOpen : null,
                        ),
                      ]),
                    ),
                    const SizedBox(height: 20),
                  ],
                  Field(
                      label: 'Bazaar name',
                      controller: _name,
                      maxLength: 150,
                      validator: needText),
                  PlaceFields(controller: _place),
                  Field(
                      label: 'Address',
                      controller: _address,
                      maxLength: 255,
                      validator: needText),
                  Field(
                      label: 'Bazaar type (optional)',
                      controller: _type,
                      maxLength: 20,
                      hint: 'Weekly, daily, festival'),
                  const Text('Open on',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final day in weekDays)
                      FilterChip(
                        label: Text(titleCase(day).substring(0, 3)),
                        selected: _days.contains(day),
                        selectedColor: AppColors.mint,
                        onSelected: (on) => setState(
                            () => on ? _days.add(day) : _days.remove(day)),
                      ),
                  ]),
                  const SizedBox(height: 20),
                  _caretakerFields(),
                  _dateField('Planned opening', _planned,
                      (d) => setState(() => _planned = d)),
                  _dateField('Actual opening', _actual,
                      (d) => setState(() => _actual = d)),
                  const SizedBox(height: 8),
                  BusyButton(
                      label: isNew ? 'Add bazaar' : 'Save changes',
                      onPressed: _save),
                ],
              ),
            )),
          ),
        ),
      ),
    );
  }
}
