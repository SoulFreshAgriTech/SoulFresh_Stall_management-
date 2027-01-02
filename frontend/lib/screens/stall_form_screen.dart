import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/models.dart';
import '../widgets/common.dart';
import '../widgets/modern.dart';
import '../widgets/stall_type_widgets.dart';

/// Details of one stall. Its place on the map is changed in the editor.
class StallFormScreen extends StatefulWidget {
  const StallFormScreen({super.key, required this.stall});

  final MapStall stall;

  @override
  State<StallFormScreen> createState() => _StallFormScreenState();
}

class _StallFormScreenState extends State<StallFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _number = TextEditingController(text: widget.stall.number);
  late final _size = TextEditingController(text: widget.stall.size);
  late final _category = TextEditingController(text: widget.stall.category);
  late int _tables = widget.stall.tables;
  late bool _active = widget.stall.isActive;

  @override
  void dispose() {
    _number.dispose();
    _size.dispose();
    _category.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final stall = widget.stall;
    final size = _size.text.trim();
    final category = _category.text.trim();
    final ok = await attempt(context, () async {
      await api.put('/stalls/${stall.id}', {
        'stall_number': _number.text.trim(),
        'stall_size': size.isEmpty ? null : size,
        'category': category.isEmpty ? null : category,
        'total_table_count': _tables,
      });
      if (_active != stall.isActive) {
        await api.patch('/stalls/${stall.id}/status', {'is_active': _active});
      }
    }, success: 'Stall saved');
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Stall ${widget.stall.number}')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Narrow(
          width: 480,
          child: FormCard(
              child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Field(
                  label: 'Stall number',
                  controller: _number,
                  maxLength: 30,
                  validator: (v) =>
                      v.trim().isEmpty ? 'Enter a stall number' : null,
                ),
                Field(
                    label: 'Size (optional)',
                    controller: _size,
                    maxLength: 50,
                    hint: '10 x 10 ft'),
                Field(
                    label: 'What it sells (optional)',
                    controller: _category,
                    maxLength: 100,
                    hint: 'Vegetables, clothes, food'),
                TypeSuggestions(_category),
                CountField(
                  label: 'Table capacity',
                  value: _tables,
                  onChanged: (v) => setState(() => _tables = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Stall is active'),
                  subtitle: const Text('Inactive stalls cannot be booked'),
                  value: _active,
                  onChanged: (v) => setState(() => _active = v),
                ),
                const SizedBox(height: 16),
                BusyButton(label: 'Save changes', onPressed: _save),
              ],
            ),
          )),
        ),
      ),
    );
  }
}
