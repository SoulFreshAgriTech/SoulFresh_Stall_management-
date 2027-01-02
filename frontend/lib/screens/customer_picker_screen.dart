import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/models.dart';
import '../widgets/common.dart';
import 'customer_form_screen.dart';
import 'customers_screen.dart';

/// Search for a customer while booking, or add a new one. Active only.
class CustomerPickerScreen extends StatefulWidget {
  const CustomerPickerScreen({super.key});

  @override
  State<CustomerPickerScreen> createState() => _CustomerPickerScreenState();
}

class _CustomerPickerScreenState extends State<CustomerPickerScreen> {
  String _search = '';

  Future<void> _add() async {
    final digits = _search.trim();
    final isMobile = RegExp(r'^\d+$').hasMatch(digits);
    final added = await openPage<Customer>(
        context,
        CustomerFormScreen(
          mobile: isMobile ? digits : null,
          name: isMobile || digits.isEmpty ? null : digits,
        ));
    if (added != null && mounted) Navigator.pop(context, added);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Choose customer')),
      body: SafeArea(
        child: Narrow(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: TextField(
                  autofocus: true,
                  onChanged: (v) => setState(() => _search = v),
                  decoration: const InputDecoration(
                    labelText: 'Mobile number, name or business',
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: OutlinedButton.icon(
                  onPressed: _add,
                  icon: const Icon(Icons.person_add_alt),
                  label: const Text('Add new customer'),
                ),
              ),
              Expanded(
                child: AsyncView<List<Customer>>(
                  load: () async => (await api.getList('/customers/'))
                      .map(Customer.fromJson)
                      .toList(),
                  builder: (context, all, _) {
                    final shown = all.where((c) => c.matches(_search)).toList();
                    if (shown.isEmpty) {
                      return const EmptyState(
                        icon: Icons.person_search_outlined,
                        title: 'No customer found',
                        message: 'Add them as a new customer.',
                      );
                    }
                    return ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: shown.length,
                      itemBuilder: (context, i) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: CustomerTile(
                          customer: shown[i],
                          onTap: () => Navigator.pop(context, shown[i]),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
