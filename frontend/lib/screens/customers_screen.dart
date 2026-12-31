import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/models.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'customer_form_screen.dart';

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  String _search = '';
  bool _inactive = false;

  Future<void> _open(Customer? customer, VoidCallback reload) async {
    await openPage<Customer>(context, CustomerFormScreen(customer: customer));
    reload();
  }

  @override
  Widget build(BuildContext context) {
    return AsyncView<List<Customer>>(
      key: ValueKey(_inactive),
      load: () async =>
          (await api.getList('/customers/', {'include_inactive': _inactive}))
              .map(Customer.fromJson)
              .toList(),
      builder: (context, all, reload) {
        final shown = all.where((c) => c.matches(_search)).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    initialValue: _search,
                    onChanged: (v) => setState(() => _search = v),
                    decoration: const InputDecoration(
                      labelText: 'Search name, mobile or business',
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilledButton.icon(
                        onPressed: () => _open(null, reload),
                        icon: const Icon(Icons.person_add_alt),
                        label: const Text('Add customer'),
                      ),
                      FilterChip(
                        label: const Text('Show inactive'),
                        selected: _inactive,
                        selectedColor: AppColors.mint,
                        onSelected: (v) => setState(() => _inactive = v),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: shown.isEmpty
                  ? EmptyState(
                      icon: Icons.people_outline,
                      title: all.isEmpty
                          ? 'No customers yet'
                          : 'No customer matches',
                      message: all.isEmpty
                          ? 'Add the first customer to start booking stalls.'
                          : 'Check the spelling, or add a new customer.',
                    )
                  : RefreshIndicator(
                      onRefresh: () async => reload(),
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                        itemCount: shown.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, i) => Panel(
                          padding: EdgeInsets.zero,
                          child: CustomerTile(
                            customer: shown[i],
                            onTap: () => _open(shown[i], reload),
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class CustomerTile extends StatelessWidget {
  const CustomerTile({super.key, required this.customer, required this.onTap});

  final Customer customer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final extra = [customer.business, customer.product]
        .where((t) => t.isNotEmpty)
        .join(' · ');
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: AppColors.mintSoft,
        foregroundColor: AppColors.forest,
        child: Text(customer.name.isEmpty
            ? '?'
            : customer.name.characters.first.toUpperCase()),
      ),
      title: Text(customer.name,
          style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle:
          Text(extra.isEmpty ? customer.mobile : '${customer.mobile}\n$extra'),
      trailing: customer.isActive
          ? const Icon(Icons.chevron_right)
          : const Pill('Inactive'),
      onTap: onTap,
    );
  }
}
