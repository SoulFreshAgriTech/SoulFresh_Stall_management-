import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/models.dart';
import '../widgets/common.dart';

/// Pick another bazaar and reuse its structure.
class CopyLayoutScreen extends StatelessWidget {
  const CopyLayoutScreen({super.key, required this.exceptId});

  final int exceptId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Copy structure from')),
      body: AsyncView<List<Bazaar>>(
        load: () async => (await api.getList('/areas/bazaars'))
            .map(Bazaar.fromJson)
            .where((b) => b.hasLayout && b.id != exceptId)
            .toList(),
        builder: (context, bazaars, _) {
          if (bazaars.isEmpty) {
            return const EmptyState(
              icon: Icons.copy_all_outlined,
              title: 'Nothing to copy yet',
              message: 'No other bazaar has a stall structure.',
            );
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final b in bazaars)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Narrow(
                    child: Panel(
                      padding: EdgeInsets.zero,
                      child: ListTile(
                        title: Text(b.name),
                        subtitle: Text('${b.city} · ${b.total} stalls'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => attempt(context, () async {
                          final layout = BazaarLayout.fromJson(
                              await api.getMap('/locations/${b.id}/layout'));
                          if (context.mounted) Navigator.pop(context, layout);
                        }),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
