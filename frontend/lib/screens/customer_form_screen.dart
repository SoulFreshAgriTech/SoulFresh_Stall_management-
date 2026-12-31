import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/api.dart';
import '../core/models.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/stall_type_widgets.dart';

/// Add or edit a customer. Returns the saved customer.
class CustomerFormScreen extends StatefulWidget {
  const CustomerFormScreen({super.key, this.customer, this.mobile, this.name});

  final Customer? customer;
  final String? mobile;
  final String? name;

  @override
  State<CustomerFormScreen> createState() => _CustomerFormScreenState();
}

class _CustomerFormScreenState extends State<CustomerFormScreen> {
  static const _optional = {
    'business_name': 'Business name',
    'product_type': 'Products sold',
    'alternate_mobile': 'Other mobile number',
    'address': 'Address',
    'pan_number': 'PAN',
    'partner_name': 'Partner name',
    'partner_mobile': 'Partner mobile',
    'partnership_structure': 'Partnership type',
  };
  static const _limits = {
    'business_name': 150,
    'alternate_mobile': 15,
    'address': 255,
    'pan_number': 10,
    'partner_mobile': 15,
  };

  final _form = GlobalKey<FormState>();
  late final _name =
      TextEditingController(text: widget.customer?.name ?? widget.name);
  late final _mobile =
      TextEditingController(text: widget.customer?.mobile ?? widget.mobile);
  late final Map<String, TextEditingController> _more = {
    for (final key in _optional.keys)
      key: TextEditingController(
          text: widget.customer?.json[key] as String? ?? ''),
  };
  late bool _active = widget.customer?.isActive ?? true;
  Uint8List? _photo;

  @override
  void initState() {
    super.initState();
    if (widget.customer != null) _loadPhoto();
  }

  @override
  void dispose() {
    _name.dispose();
    _mobile.dispose();
    for (final c in _more.values) {
      c.dispose();
    }
    super.dispose();
  }

  String get _photoPath => '/customers/${widget.customer!.id}/photo';

  Future<void> _loadPhoto() async {
    try {
      final bytes = await api.getBytes(_photoPath);
      if (mounted) setState(() => _photo = bytes);
    } on ApiException {
      // Most customers have no photo.
    }
  }

  Future<void> _pickPhoto(ImageSource source) async {
    final Uint8List bytes;
    try {
      final file = await ImagePicker()
          .pickImage(source: source, maxWidth: 1200, imageQuality: 85);
      if (file == null) return;
      bytes = await file.readAsBytes();
    } catch (_) {
      if (mounted) {
        showMessage(context,
            'Could not open the photo. Check that the app may use the camera and photos.');
      }
      return;
    }
    if (!mounted) return;
    final ok = await attempt(context, () => api.uploadPhoto(_photoPath, bytes),
        success: 'Photo saved');
    if (ok && mounted) setState(() => _photo = bytes);
  }

  Future<void> _deletePhoto() async {
    final yes = await confirm(context,
        title: 'Delete this photo?',
        message: 'This cannot be undone.',
        action: 'Delete photo');
    if (!yes || !mounted) return;
    final ok = await attempt(context, () => api.delete(_photoPath),
        success: 'Photo deleted');
    if (ok && mounted) setState(() => _photo = null);
  }

  Future<void> _setActive(bool value) async {
    final ok = await attempt(context, () async {
      await api.patch(
          '/customers/${widget.customer!.id}/status', {'is_active': value});
    }, success: value ? 'Customer activated' : 'Customer deactivated');
    if (ok && mounted) setState(() => _active = value);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final body = <String, dynamic>{
      'name': _name.text.trim(),
      'mobile': _mobile.text.trim(),
      for (final entry in _more.entries)
        entry.key:
            entry.value.text.trim().isEmpty ? null : entry.value.text.trim(),
    };
    final old = widget.customer;
    Customer? saved;
    final ok = await attempt(context, () async {
      saved = Customer.fromJson(old == null
          ? await api.post('/customers/', body)
          : await api.patch('/customers/${old.id}', body));
    }, success: old == null ? 'Customer added' : 'Customer saved');
    if (ok && mounted) Navigator.pop(context, saved);
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.customer == null;
    return Scaffold(
      appBar: AppBar(title: Text(isNew ? 'Add customer' : 'Edit customer')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Narrow(
          width: 560,
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!isNew) ...[_photoRow(), const SizedBox(height: 16)],
                Field(
                  label: 'Full name',
                  controller: _name,
                  maxLength: 100,
                  validator: (v) =>
                      v.trim().length < 2 ? 'Enter the customer name' : null,
                ),
                Field(
                  label: 'Mobile number',
                  controller: _mobile,
                  keyboard: TextInputType.phone,
                  maxLength: 15,
                  validator: (v) => RegExp(r'^\+?\d{10,14}$').hasMatch(v.trim())
                      ? null
                      : 'Enter a mobile number with at least 10 digits',
                ),
                for (final entry in _optional.entries) ...[
                  Field(
                    label: '${entry.value} (optional)',
                    controller: _more[entry.key]!,
                    maxLength: _limits[entry.key] ?? 100,
                    keyboard: entry.key.endsWith('mobile')
                        ? TextInputType.phone
                        : null,
                  ),
                  if (entry.key == 'product_type')
                    TypeSuggestions(_more[entry.key]!),
                ],
                if (!isNew)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Customer is active'),
                    subtitle: const Text(
                        'Inactive customers are hidden when booking'),
                    value: _active,
                    onChanged: _setActive,
                  )
                else
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text('You can add a photo after saving.',
                        style: TextStyle(color: AppColors.muted)),
                  ),
                const SizedBox(height: 8),
                BusyButton(
                    label: isNew ? 'Add customer' : 'Save changes',
                    onPressed: _save),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _photoRow() {
    final photo = _photo;
    return Row(children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 96,
          height: 96,
          child: photo == null
              ? const ColoredBox(
                  color: AppColors.blueSoft,
                  child: Icon(Icons.person_outline,
                      size: 44, color: AppColors.royal),
                )
              : Image.memory(photo,
                  fit: BoxFit.cover, semanticLabel: 'Customer photo'),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Wrap(spacing: 4, children: [
          TextButton.icon(
            onPressed: () => _pickPhoto(ImageSource.camera),
            icon: const Icon(Icons.photo_camera_outlined),
            label: const Text('Take photo'),
          ),
          TextButton.icon(
            onPressed: () => _pickPhoto(ImageSource.gallery),
            icon: const Icon(Icons.photo_library_outlined),
            label: const Text('Choose photo'),
          ),
          if (photo != null)
            TextButton.icon(
              onPressed: _deletePhoto,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Delete photo'),
            ),
        ]),
      ),
    ]);
  }
}
