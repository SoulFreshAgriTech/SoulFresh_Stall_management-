import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/cards.dart';
import 'bazaars_screen.dart';
import 'bookings_screen.dart';
import 'customers_screen.dart';
import 'dashboard_screen.dart';
import 'payments_screen.dart';
import 'reports_screen.dart';
import 'staff_screen.dart';

class _Section {
  const _Section(this.title, this.icon, this.page);

  final String title;
  final IconData icon;
  final Widget page;
}

/// Side menu on wide screens, bottom bar on phones.
class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key});

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> {
  int _index = 0;

  List<_Section> get _sections => [
        _Section('Dashboard', Icons.space_dashboard_outlined,
            DashboardScreen(onOpenBazaars: () => _open(1))),
        const _Section('Bazaars', Icons.storefront_outlined, BazaarsScreen()),
        const _Section(
            'Bookings', Icons.event_available_outlined, BookingsScreen()),
        const _Section('Customers', Icons.people_outline, CustomersScreen()),
        const _Section(
            'Payments', Icons.currency_rupee_outlined, PaymentsScreen()),
        const _Section('Reports', Icons.insert_chart_outlined, ReportsScreen()),
        if (session.isMainAdmin)
          const _Section('Staff', Icons.badge_outlined, StaffScreen()),
      ];

  void _open(int index) => setState(() => _index = index);

  Future<void> _logout() async {
    final yes = await confirm(context,
        title: 'Log out?',
        message: 'You will need your username and password to log in again.',
        action: 'Log out');
    if (yes) await session.logout();
  }

  @override
  Widget build(BuildContext context) {
    final sections = _sections;
    final index = _index < sections.length ? _index : 0;
    final current = sections[index];
    final body =
        KeyedSubtree(key: ValueKey(current.title), child: current.page);

    if (MediaQuery.sizeOf(context).width >= 900) {
      return Scaffold(
        body: Row(children: [
          _sideMenu(sections, index),
          const VerticalDivider(width: 1, thickness: 1),
          Expanded(
            child: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                    child: Text(current.title,
                        style: const TextStyle(
                            fontSize: 28, fontWeight: FontWeight.w700)),
                  ),
                  Expanded(child: body),
                ],
              ),
            ),
          ),
        ]),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(current.title,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
      ),
      body: SafeArea(top: false, child: body),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index < 4 ? index : 4,
        onDestinationSelected: (i) => i < 4 ? _open(i) : _showMore(sections),
        destinations: [
          for (final s in sections.take(4))
            NavigationDestination(icon: Icon(s.icon), label: s.title),
          const NavigationDestination(
              icon: Icon(Icons.more_horiz), label: 'More'),
        ],
      ),
    );
  }

  Widget _sideMenu(List<_Section> sections, int index) {
    return Material(
      color: AppColors.surface,
      child: SafeArea(
        right: false,
        child: SizedBox(
          width: 244,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 24, 16, 20),
                child: Row(children: [
                  IconBadge(Icons.storefront, color: AppColors.royal, size: 38),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text('Stall Management',
                        style: TextStyle(
                            fontSize: 18,
                            height: 1.2,
                            fontWeight: FontWeight.w700)),
                  ),
                ]),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (var i = 0; i < sections.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: ListTile(
                          selected: i == index,
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 10),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                          selectedTileColor: AppColors.mintSoft,
                          selectedColor: AppColors.forest,
                          textColor: AppColors.ink,
                          iconColor: AppColors.muted,
                          leading: Icon(sections[i].icon),
                          title: Text(sections[i].title,
                              style: const TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w600)),
                          onTap: () => _open(i),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              ListTile(
                textColor: AppColors.ink,
                iconColor: AppColors.ink,
                title: Text(session.user?.name ?? '',
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(session.isMainAdmin ? 'Main admin' : 'Sub-admin',
                    style: const TextStyle(color: AppColors.muted)),
                trailing: IconButton(
                  tooltip: 'Log out',
                  onPressed: _logout,
                  icon: const Icon(Icons.logout),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  void _showMore(List<_Section> sections) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 4; i < sections.length; i++)
              ListTile(
                leading: Icon(sections[i].icon),
                title: Text(sections[i].title),
                onTap: () {
                  Navigator.pop(sheet);
                  _open(i);
                },
              ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: Text(session.user?.name ?? ''),
              subtitle: Text(
                  '${session.isMainAdmin ? 'Main admin' : 'Sub-admin'} · ${api.baseUrl}'),
            ),
            ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('Log out'),
              onTap: () {
                Navigator.pop(sheet);
                _logout();
              },
            ),
          ]),
        ),
      ),
    );
  }
}
