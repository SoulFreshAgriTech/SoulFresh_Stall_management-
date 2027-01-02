import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/modern.dart';

typedef _Data = ({
  List<Map<String, dynamic>> requests,
  List<Map<String, dynamic>> staff,
});

/// Main admin only: account requests and sub-admins.
class StaffScreen extends StatelessWidget {
  const StaffScreen({super.key});

  Future<_Data> _load() async {
    final results = await Future.wait([
      api.getList('/subadmins/requests'),
      api.getList('/subadmins/', {'include_inactive': true}),
    ]);
    return (requests: results[0], staff: results[1]);
  }

  Future<void> _reject(BuildContext context, Map<String, dynamic> request,
      VoidCallback reload) async {
    final reason = await showDialog<String>(
        context: context,
        builder: (_) => _RejectDialog(name: '${request['name']}'));
    if (reason == null || !context.mounted) return;
    await attempt(context, () async {
      await api.patch('/subadmins/requests/${request['id']}/reject',
          {'rejection_reason': reason.isEmpty ? null : reason});
    }, success: 'Request rejected');
    reload();
  }

  @override
  Widget build(BuildContext context) {
    return AsyncView<_Data>(
      load: _load,
      builder: (context, data, reload) {
        final active = data.staff.where((s) => s['is_active'] == true).length;
        return RefreshIndicator(
          onRefresh: () async => reload(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              Panel(
                title: 'Account requests',
                child: data.requests.isEmpty
                    ? const Text('No one is waiting for approval.',
                        style: TextStyle(color: AppColors.muted))
                    : Column(children: [
                        for (final r in data.requests)
                          _request(context, r, reload),
                      ]),
              ),
              const SizedBox(height: 16),
              Panel(
                title: 'Sub-admins',
                trailing: Text('$active of 5 active',
                    style: const TextStyle(color: AppColors.muted)),
                child: data.staff.isEmpty
                    ? const Text(
                        'Staff can request an account from the login page.',
                        style: TextStyle(color: AppColors.muted))
                    : Column(children: [
                        for (final s in data.staff)
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            secondary: NameBadge('${s['name']}'),
                            title: Text('${s['name']}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600)),
                            subtitle: Text(
                                '${s['username']}, ${s['is_active'] == true ? 'active' : 'inactive'}'),
                            value: s['is_active'] == true,
                            onChanged: (on) async {
                              await attempt(context, () async {
                                await api.patch('/subadmins/${s['id']}/status',
                                    {'is_active': on});
                              });
                              reload();
                            },
                          ),
                      ]),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _request(
      BuildContext context, Map<String, dynamic> request, VoidCallback reload) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: LayoutBuilder(builder: (context, box) {
        final who = Row(children: [
          NameBadge('${request['name']}'),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${request['name']}',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700)),
                Text(
                    '${request['username']}, asked on ${showDate(request['created_at'])}',
                    style: const TextStyle(color: AppColors.muted)),
              ],
            ),
          ),
        ]);
        final buttons = Row(mainAxisSize: MainAxisSize.min, children: [
          OutlinedButton(
            onPressed: () => _reject(context, request, reload),
            child: const Text('Reject'),
          ),
          const SizedBox(width: 8),
          BusyButton(
            label: 'Approve',
            onPressed: () async {
              await attempt(context, () async {
                await api.patch('/subadmins/requests/${request['id']}/approve');
              }, success: '${request['name']} can now log in');
              reload();
            },
          ),
        ]);
        if (box.maxWidth < 520) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              who,
              const SizedBox(height: 10),
              Align(alignment: Alignment.centerRight, child: buttons),
            ],
          );
        }
        return Row(children: [Expanded(child: who), buttons]);
      }),
    );
  }
}

class _RejectDialog extends StatefulWidget {
  const _RejectDialog({required this.name});

  final String name;

  @override
  State<_RejectDialog> createState() => _RejectDialogState();
}

class _RejectDialogState extends State<_RejectDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Reject ${widget.name}?'),
      content: TextField(
        controller: _reason,
        maxLength: 255,
        decoration: const InputDecoration(labelText: 'Reason (optional)'),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Go back')),
        FilledButton(
            onPressed: () => Navigator.pop(context, _reason.text.trim()),
            child: const Text('Reject request')),
      ],
    );
  }
}
