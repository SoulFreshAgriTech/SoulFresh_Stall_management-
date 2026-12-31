import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/models.dart';
import '../core/stall_types.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/stall_type_widgets.dart';

/// Main admin: give many stalls a type at once. Closes with true if any stall
/// was changed.
class StallTypesScreen extends StatefulWidget {
  const StallTypesScreen({super.key, required this.stalls});

  final List<MapStall> stalls;

  @override
  State<StallTypesScreen> createState() => _StallTypesScreenState();
}

class _StallTypesScreenState extends State<StallTypesScreen> {
  final _other = TextEditingController();
  final Set<MapStall> _chosen = {};
  StallType _type = stallTypes.first;
  bool _changed = false;

  @override
  void dispose() {
    _other.dispose();
    super.dispose();
  }

  String get _text => _type == otherType ? _other.text.trim() : _type.name;

  Future<void> _save() async {
    final text = _text;
    if (text.isEmpty) {
      showMessage(context, 'Enter what these stalls sell.');
      return;
    }
    if (_chosen.isEmpty) {
      showMessage(context, 'Choose the stalls first.');
      return;
    }
    final stalls = _chosen.toList();
    // The server saves one stall at a time. If one fails, the rest stay chosen.
    await attempt(context, () async {
      for (final stall in stalls) {
        await api.put('/stalls/${stall.id}', {
          'stall_number': stall.number,
          'stall_size': stall.size.isEmpty ? null : stall.size,
          'category': text,
          'total_table_count': stall.tables,
        });
        stall.category = text;
        _chosen.remove(stall);
        _changed = true;
      }
    }, success: '${stallsText(stalls.length)} saved as $text');
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final empty =
        widget.stalls.where((s) => s.category.trim().isEmpty).toList();
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Set stall types')),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Narrow(
              width: 640,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                      'If a customer has "Products sold" filled in, that is '
                      'shown on the days they book, not the type set here.',
                      style: TextStyle(color: AppColors.muted)),
                  const SizedBox(height: 18),
                  const Text('1. Choose a type',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final type in [...stallTypes, otherType])
                      ChoiceChip(
                        avatar: TypeDot(type),
                        label: Text(type.name),
                        showCheckmark: false,
                        selectedColor: AppColors.mint,
                        selected: _type == type,
                        onSelected: (_) => setState(() => _type = type),
                      ),
                  ]),
                  if (_type == otherType) ...[
                    const SizedBox(height: 16),
                    Field(
                        label: 'What do they sell?',
                        controller: _other,
                        maxLength: 100,
                        hint: 'Toys, footwear'),
                  ],
                  const SizedBox(height: 24),
                  const Text('2. Choose the stalls',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Wrap(children: [
                    TextButton(
                        onPressed: () =>
                            setState(() => _chosen.addAll(widget.stalls)),
                        child: const Text('All')),
                    if (empty.isNotEmpty)
                      TextButton(
                          onPressed: () => setState(() => _chosen
                            ..clear()
                            ..addAll(empty)),
                          child: Text('Without a type (${empty.length})')),
                    TextButton(
                        onPressed: () => setState(_chosen.clear),
                        child: const Text('None')),
                  ]),
                  const SizedBox(height: 6),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final stall in widget.stalls)
                      FilterChip(
                        avatar: TypeDot(typeOf(stall.category)),
                        label: Text(stall.number),
                        tooltip: stall.category.isEmpty
                            ? 'Type not set'
                            : stall.category,
                        showCheckmark: false,
                        selectedColor: AppColors.mint,
                        selected: _chosen.contains(stall),
                        onSelected: (on) => setState(() =>
                            on ? _chosen.add(stall) : _chosen.remove(stall)),
                      ),
                  ]),
                  const SizedBox(height: 24),
                  BusyButton(
                      label: 'Save type for ${stallsText(_chosen.length)}',
                      onPressed: _save),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
