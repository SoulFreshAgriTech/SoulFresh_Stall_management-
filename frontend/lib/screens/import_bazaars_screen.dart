import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/places.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/place_fields.dart';

/// One bazaar that was found in the file.
class _Found {
  _Found(this.json)
      : name = json['name'] as String,
        city = json['city'] as String,
        source = json['location_source'] as String,
        selected = json['status'] != 'SAME';

  final Map<String, dynamic> json;
  String name;
  String city;

  /// How the location was found: file, name, project, existing or empty.
  String source;
  bool selected;

  String get status => json['status'] as String;
  bool get isNew => status == 'NEW';
  bool get needsPlace => city.isEmpty || city == noLocation;
  bool get isGuess => !needsPlace && source == 'project';

  List<String> get days => (json['opening_days'] as List).cast<String>();
  Map<String, String> get caretakers =>
      (json['caretakers'] as Map).cast<String, String>();
  List<String> get notes => (json['notes'] as List).cast<String>();

  Map<String, Object?> get body => {
        'existing_id': json['existing_id'],
        'name': name,
        'city': needsPlace ? '' : city,
        'address': json['address'],
        'opening_days': days,
        'caretakers': caretakers,
      };
}

enum _Show { all, needsPlace, guesses }

/// Reads bazaars from an Excel or PDF file. Nothing is saved until the main
/// admin has seen the list. Returns true when bazaars were saved.
class ImportBazaarsScreen extends StatefulWidget {
  const ImportBazaarsScreen({super.key});

  @override
  State<ImportBazaarsScreen> createState() => _ImportBazaarsScreenState();
}

class _ImportBazaarsScreenState extends State<ImportBazaarsScreen> {
  List<_Found>? _found;
  List<String> _problems = [];
  String _fileName = '';
  int _rows = 0;
  _Show _show = _Show.all;

  Future<void> _choose() async {
    const types = XTypeGroup(
      label: 'Excel or PDF',
      extensions: ['xlsx', 'xlsm', 'pdf'],
      mimeTypes: [
        'application/pdf',
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        'application/vnd.ms-excel.sheet.macroEnabled.12',
      ],
      uniformTypeIdentifiers: [
        'com.adobe.pdf',
        'org.openxmlformats.spreadsheetml.sheet',
      ],
    );
    await attempt(context, () async {
      final file = await openFile(acceptedTypeGroups: const [types]);
      if (file == null) return;
      final data = await api.uploadFile(
          '/locations/import/preview', file.name, await file.readAsBytes());
      if (!mounted) return;
      setState(() {
        _fileName = file.name;
        _rows = data['rows_read'] as int;
        _problems = (data['problems'] as List).cast<String>();
        _found = [
          for (final item in data['items'] as List)
            _Found(item as Map<String, dynamic>),
        ];
        _show = _Show.all;
      });
    });
  }

  Future<void> _edit(_Found item) async {
    final result = await openPage<({String name, String city})>(
        context, _EditFoundScreen(item: item));
    if (result == null || !mounted) return;
    setState(() {
      item.name = result.name;
      if (result.city != item.city) {
        item.city = result.city;
        item.source = 'file';
      }
      item.selected = true;
    });
  }

  Future<void> _save(List<_Found> chosen) async {
    final open = chosen.where((f) => f.needsPlace).length;
    if (open > 0) {
      final yes = await confirm(context,
          title: open == 1
              ? '1 bazaar has no location'
              : '$open bazaars have no location',
          message:
              'You can save now and set it later. Find them in Bazaars under "Other locations".',
          action: 'Save now');
      if (!yes || !mounted) return;
    }
    final ok = await attempt(context, () async {
      final result = await api.post('/locations/import', {
        'items': [for (final f in chosen) f.body],
      });
      if (!mounted) return;
      final added = result['added'] as int;
      final updated = result['updated'] as int;
      showMessage(
          context,
          '${_count(added)} added'
          '${updated == 0 ? '' : ', $updated updated'}');
    });
    if (ok && mounted) Navigator.pop(context, true);
  }

  static String _count(int n) => n == 1 ? '1 bazaar' : '$n bazaars';

  @override
  Widget build(BuildContext context) {
    final found = _found;
    return Scaffold(
      appBar: AppBar(title: const Text('Import bazaars')),
      body: found == null ? _start() : _list(found),
      bottomNavigationBar: found == null ? null : _saveBar(found),
    );
  }

  Widget _start() {
    const quiet = TextStyle(color: AppColors.muted, fontSize: 15);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Narrow(
        width: 560,
        child: Panel(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Add bazaars from a file',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              const Text(
                  'Choose an Excel (.xlsx) or PDF file. You can check everything before it is saved.',
                  style: quiet),
              const SizedBox(height: 20),
              const Text('The file can be a list for each day:',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              _example(const [
                ['SUNDAY'],
                ['1', 'Kamla Nehru', 'Sujit Gade'],
                ['2', 'Aundh', 'Nana Shinde'],
              ]),
              const SizedBox(height: 16),
              const Text('Or a table with headings:',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              _example(const [
                ['Bazaar', 'Day', 'Caretaker', 'Location'],
                ['Aundh', 'Sun, Wed', 'Nana Shinde', 'Aundh'],
              ]),
              const SizedBox(height: 24),
              BusyButton(
                  label: 'Choose file',
                  icon: Icons.upload_file_outlined,
                  onPressed: _choose),
            ],
          ),
        ),
      ),
    );
  }

  Widget _example(List<List<String>> rows) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.ground,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(children: [
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(children: [
                for (final cell in row)
                  Expanded(
                    child: Text(cell,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: row.length == 1
                            ? TextAlign.center
                            : TextAlign.start),
                  ),
              ]),
            ),
        ]),
      );

  Widget _list(List<_Found> found) {
    final open = found.where((f) => f.needsPlace).length;
    final guesses = found.where((f) => f.isGuess).length;
    final shown = found.where((f) => switch (_show) {
          _Show.all => true,
          _Show.needsPlace => f.needsPlace,
          _Show.guesses => f.isGuess,
        });
    Widget filter(_Show value, String label) => ChoiceChip(
          label: Text(label),
          showCheckmark: false,
          selectedColor: AppColors.mint,
          selected: _show == value,
          onSelected: (_) => setState(() => _show = value),
        );
    final rows = shown.toList();
    return CustomScrollView(slivers: [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
        sliver: SliverToBoxAdapter(
          child: Narrow(
            width: 760,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('${_count(found.length)} found',
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.w700)),
                Text('$_fileName, $_rows rows',
                    style: const TextStyle(color: AppColors.muted)),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  filter(_Show.all, 'All (${found.length})'),
                  filter(_Show.needsPlace, 'No location ($open)'),
                  filter(_Show.guesses, 'Check location ($guesses)'),
                ]),
                if (_show == _Show.guesses) ...[
                  const SizedBox(height: 10),
                  const Text(
                      'These locations were found from the name of the society. Please check them.',
                      style: TextStyle(color: AppColors.muted)),
                ],
                for (final problem in _problems) ...[
                  const SizedBox(height: 8),
                  Text(problem, style: const TextStyle(color: AppColors.error)),
                ],
              ],
            ),
          ),
        ),
      ),
      if (rows.isEmpty)
        const SliverToBoxAdapter(
          child: EmptyState(
            icon: Icons.check,
            title: 'Nothing left here',
            message: 'Choose All to see the whole list.',
          ),
        )
      else
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          sliver: SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (context, i) => Narrow(
              width: 760,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _row(rows[i]),
              ),
            ),
          ),
        ),
    ]);
  }

  Widget _row(_Found item) {
    const quiet = TextStyle(color: AppColors.muted);
    final people = caretakersText(item.days, item.caretakers);
    return Panel(
      padding: const EdgeInsets.fromLTRB(4, 8, 8, 10),
      onTap: () => _edit(item),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Checkbox(
          value: item.selected,
          semanticLabel: 'Import ${item.name}',
          onChanged: (on) => setState(() => item.selected = on ?? false),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 6),
              Text(item.name,
                  style: const TextStyle(
                      fontSize: 17, height: 1.3, fontWeight: FontWeight.w700)),
              Text(daysText(item.days), style: quiet),
              Text(people.isEmpty ? 'No caretaker' : 'Caretaker: $people',
                  style: quiet),
              for (final note in item.notes)
                Text(note, style: const TextStyle(color: AppColors.noticeText)),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                if (item.needsPlace)
                  const Pill('Set location',
                      color: AppColors.error, background: AppColors.errorSoft)
                else if (item.isGuess)
                  Pill.notice('${item.city}, check')
                else
                  Pill.free(item.city),
                if (item.status == 'UPDATE') const Pill('Adds to existing'),
                if (item.status == 'SAME') const Pill('Already saved'),
              ]),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.all(10),
          child: Icon(Icons.edit_outlined, size: 20, color: AppColors.muted),
        ),
      ]),
    );
  }

  Widget _saveBar(List<_Found> found) {
    final chosen = found.where((f) => f.selected).toList();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        child: Align(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Row(children: [
              Expanded(
                child: BusyButton(
                    label: 'Other file', outlined: true, onPressed: _choose),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: BusyButton(
                    label: chosen.isEmpty
                        ? 'Nothing selected'
                        : 'Save ${_count(chosen.length)}',
                    onPressed: chosen.isEmpty ? null : () => _save(chosen)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Corrects the name and location before saving.
class _EditFoundScreen extends StatefulWidget {
  const _EditFoundScreen({required this.item});

  final _Found item;

  @override
  State<_EditFoundScreen> createState() => _EditFoundScreenState();
}

class _EditFoundScreenState extends State<_EditFoundScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.item.name);
  late final _place = PlaceController(widget.item.city);

  /// A saved bazaar keeps its name and location. Only a missing location can
  /// be filled in here.
  bool get _canRename => widget.item.isNew;
  bool get _canMove => widget.item.isNew || widget.item.needsPlace;

  @override
  void dispose() {
    _name.dispose();
    _place.dispose();
    super.dispose();
  }

  void _done() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(context, (
      name: _name.text.trim(),
      city: _canMove ? _place.city : widget.item.city,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return Scaffold(
      appBar: AppBar(title: Text(item.name)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Narrow(
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_canRename)
                  Field(
                      label: 'Bazaar name',
                      controller: _name,
                      maxLength: 150,
                      validator: (v) => v.trim().length < 2
                          ? 'Enter at least 2 characters'
                          : null),
                if (_canMove)
                  PlaceFields(controller: _place)
                else
                  InfoRow('Location', item.city),
                InfoRow('Days', daysText(item.days)),
                InfoRow(
                    'Caretaker',
                    item.caretakers.isEmpty
                        ? 'Not set'
                        : caretakersText(item.days, item.caretakers)),
                const SizedBox(height: 8),
                const Text(
                    'After saving, change days and caretakers with Edit on the bazaar.',
                    style: TextStyle(color: AppColors.muted)),
                const SizedBox(height: 20),
                FilledButton(onPressed: _done, child: const Text('Done')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
