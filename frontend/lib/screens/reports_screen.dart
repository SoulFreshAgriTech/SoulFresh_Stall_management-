import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/date_bar.dart';

/// Totals for each bazaar, and the Excel export.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  DateTimeRange? _range;
  final Set<String> _sheets = {'Booking Register', 'Payment Register'};

  Map<String, Object?> get _dates {
    final r = _range;
    return {
      'start_date': r == null ? null : isoDate(r.start),
      'end_date': r == null ? null : isoDate(r.end),
    };
  }

  Future<void> _export() async {
    await attempt(context, () async {
      final bytes = await api
          .getBytes('/exports/excel', {..._dates, 'sheets': _sheets.toList()});
      final name = 'stall_report_${isoDate(today())}.xlsx';
      const type =
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
      // Phones open the share sheet; browsers download the file.
      await Share.shareXFiles(
        [XFile.fromData(bytes, mimeType: type, name: name)],
        fileNameOverrides: [name],
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: RangeButton(
              range: _range, onChanged: (r) => setState(() => _range = r)),
        ),
        const SizedBox(height: 16),
        Panel(
          title: 'Each bazaar',
          child: AsyncView<Map<String, dynamic>>(
            key: ValueKey(_range),
            load: () => api.getMap('/reports/location-summary', _dates),
            builder: (context, data, _) => _table(
                (data['locations'] as List).cast<Map<String, dynamic>>()),
          ),
        ),
        const SizedBox(height: 16),
        Panel(
          title: 'Excel report',
          child: AsyncView<Map<String, dynamic>>(
            load: () => api.getMap('/exports/sheets'),
            builder: (context, data, _) =>
                _exportForm((data['available_sheets'] as List).cast<String>()),
          ),
        ),
      ],
    );
  }

  Widget _table(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) {
      return const Text('Add a bazaar to see its totals here.',
          style: TextStyle(color: AppColors.muted));
    }
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: box.maxWidth),
              child: DataTable(
                columnSpacing: 28,
                horizontalMargin: 16,
                headingRowColor: const WidgetStatePropertyAll(AppColors.page),
                headingTextStyle: const TextStyle(
                    fontFamily: 'Mukta',
                    color: AppColors.muted,
                    fontSize: 14,
                    fontWeight: FontWeight.w600),
                dividerThickness: 0.6,
                columns: const [
                  DataColumn(label: Text('Bazaar')),
                  DataColumn(label: Text('Location')),
                  DataColumn(label: Text('Bookings'), numeric: true),
                  DataColumn(label: Text('Cancelled'), numeric: true),
                  DataColumn(label: Text('Booked value'), numeric: true),
                  DataColumn(label: Text('Collected'), numeric: true),
                  DataColumn(label: Text('To collect'), numeric: true),
                ],
                rows: [
                  for (final r in rows)
                    DataRow(cells: [
                      DataCell(Text('${r['location_name']}',
                          style: const TextStyle(fontWeight: FontWeight.w600))),
                      DataCell(Text('${r['city']}')),
                      DataCell(Text('${r['confirmed_bookings']}')),
                      DataCell(Text('${r['cancelled_bookings']}')),
                      DataCell(Text(money(r['confirmed_booking_amount']))),
                      DataCell(Text(money(r['total_collection']))),
                      DataCell(Text(money(r['pending_amount']))),
                    ]),
                ],
              ))),
    );
  }

  Widget _exportForm(List<String> names) {
    final all = _sheets.length == names.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilterChip(
            label: const Text('All sheets'),
            selected: all,
            selectedColor: AppColors.mint,
            onSelected: (on) => setState(() {
              _sheets.clear();
              if (on) _sheets.addAll(names);
            }),
          ),
          for (final name in names)
            FilterChip(
              label: Text(name),
              selected: _sheets.contains(name),
              selectedColor: AppColors.mint,
              onSelected: (on) => setState(() {
                if (on) {
                  _sheets.add(name);
                } else {
                  _sheets.remove(name);
                }
              }),
            ),
        ]),
        const SizedBox(height: 16),
        BusyButton(
          label:
              _sheets.isEmpty ? 'Choose at least one sheet' : 'Get Excel file',
          icon: Icons.download_outlined,
          onPressed: _sheets.isEmpty ? null : _export,
        ),
      ],
    );
  }
}
