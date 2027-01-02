import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/api.dart';
import '../core/models.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/modern.dart';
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
  static const _fields = {
    'address': 'Address',
    'product_type': 'Products sold',
    'business_name': 'Business name',
    'alternate_mobile': 'Other mobile number',
    'aadhaar_last4': 'Aadhaar, last 4 digits',
    'pan_number': 'PAN',
    'partner_name': 'Partner name',
    'partner_mobile': 'Partner mobile',
  };
  static const _required = {'address', 'product_type'};
  static const _limits = {
    'business_name': 150,
    'alternate_mobile': 15,
    'address': 255,
    'aadhaar_last4': 4,
    'pan_number': 10,
    'partner_mobile': 15,
  };

  final _form = GlobalKey<FormState>();
  late final _name =
      TextEditingController(text: widget.customer?.name ?? widget.name);
  late final _mobile =
      TextEditingController(text: widget.customer?.mobile ?? widget.mobile);
  late final Map<String, TextEditingController> _more = {
    for (final key in _fields.keys)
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
    if (widget.customer == null) {
      // A new customer has no id yet, so the photo is sent after saving.
      setState(() => _photo = bytes);
      return;
    }
    final ok = await attempt(context, () => api.uploadPhoto(_photoPath, bytes),
        success: 'Photo saved');
    if (ok && mounted) setState(() => _photo = bytes);
  }

  Future<void> _deletePhoto() async {
    if (widget.customer == null) {
      setState(() => _photo = null);
      return;
    }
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

  String? _check(String key, String value) {
    final text = value.trim();
    if (key == 'address' && text.length < 3) return 'Enter the address';
    if (key == 'product_type' && text.length < 2) {
      return 'Enter what they sell, for example Vegetables';
    }
    if (text.isEmpty) return null;
    if (key == 'aadhaar_last4' && !RegExp(r'^\d{4}$').hasMatch(text)) {
      return 'Enter only the last 4 digits';
    }
    if (key == 'pan_number' &&
        !RegExp(r'^[A-Za-z]{5}\d{4}[A-Za-z]$').hasMatch(text)) {
      return 'Enter a PAN like ABCDE1234F';
    }
    return null;
  }

  TextInputType? _keyboard(String key) {
    if (key.endsWith('mobile')) return TextInputType.phone;
    if (key == 'aadhaar_last4') return TextInputType.number;
    return null;
  }

  /// The customer is already saved here, so a photo problem must not make the
  /// user save the same customer twice.
  Future<void> _sendNewPhoto(Customer customer) async {
    final photo = _photo;
    if (photo == null) return;
    try {
      await api.uploadPhoto('/customers/${customer.id}/photo', photo);
    } on ApiException catch (e) {
      if (mounted) {
        showMessage(context,
            'Customer added, but the photo was not saved. ${e.message}');
      }
    }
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
    if (!ok) return;
    if (old == null) await _sendNewPhoto(saved!);
    if (mounted) Navigator.pop(context, saved);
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
          child: FormCard(
              child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _photoRow(),
                const SizedBox(height: 16),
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
                for (final entry in _fields.entries) ...[
                  Field(
                    label: _required.contains(entry.key)
                        ? entry.value
                        : '${entry.value} (optional)',
                    controller: _more[entry.key]!,
                    maxLength: _limits[entry.key] ?? 100,
                    keyboard: _keyboard(entry.key),
                    validator: (v) => _check(entry.key, v),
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
                  ),
                const SizedBox(height: 8),
                BusyButton(
                    label: isNew ? 'Add customer' : 'Save changes',
                    onPressed: _save),
              ],
            ),
          )),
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
          const Padding(
            padding: EdgeInsets.only(left: 12),
            child: SizedBox(
              width: double.infinity,
              child: Text('Photo (optional)',
                  style: TextStyle(color: AppColors.muted)),
            ),
          ),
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
              label: Text(
                  widget.customer == null ? 'Remove photo' : 'Delete photo'),
            ),
        ]),
      ),
    ]);
  }
}
