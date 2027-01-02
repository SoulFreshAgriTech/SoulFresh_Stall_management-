import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/modern.dart';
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
          Expanded(
            child: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
                    child: Row(children: [
                      Expanded(
                        child: Text(current.title,
                            style: const TextStyle(
                                fontSize: 30,
                                height: 1.2,
                                fontWeight: FontWeight.w700)),
                      ),
                      const Icon(Icons.calendar_today_outlined,
                          size: 17, color: AppColors.muted),
                      const SizedBox(width: 8),
                      Text(longDate(today()),
                          style: const TextStyle(
                              color: AppColors.muted, fontSize: 15)),
                    ]),
                  ),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      child: body,
                    ),
                  ),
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
      color: AppColors.night,
      child: SafeArea(
        right: false,
        child: SizedBox(
          width: 236,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AwningEdge(color: AppColors.coral, height: 20),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 22, 16, 22),
                child: Row(children: [
                  IconBadge(Icons.storefront, color: AppColors.amber, size: 40),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text('Stall Management',
                        style: TextStyle(
                            color: Colors.white,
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
                        padding: const EdgeInsets.only(bottom: 4),
                        child: ListTile(
                          selected: i == index,
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                          selectedTileColor: Colors.white,
                          selectedColor: AppColors.royalDeep,
                          textColor: const Color(0xFFD5E0F2),
                          iconColor: const Color(0xFF9DB4DA),
                          hoverColor: i == index
                              ? Colors.white
                              : const Color(0xFF23427B),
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
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 8, 16),
                child: Row(children: [
                  NameBadge(session.user?.name ?? '', size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(session.user?.name ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w600)),
                        Text(session.isMainAdmin ? 'Main admin' : 'Sub-admin',
                            style: const TextStyle(
                                color: Color(0xFFAFC2E2), fontSize: 13)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Log out',
                    onPressed: _logout,
                    color: const Color(0xFFD5E0F2),
                    icon: const Icon(Icons.logout),
                  ),
                ]),
              ),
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
