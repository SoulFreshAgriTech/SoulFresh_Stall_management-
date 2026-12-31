import 'package:flutter/material.dart';

import '../core/places.dart';
import '../core/theme.dart';
import 'common.dart';

/// The place that is being typed in [PlaceFields].
class PlaceController {
  PlaceController(String city)
      : _startedUnset = city == noLocation || city.isEmpty,
        _start = Place.parse(city == noLocation || city.isEmpty
            ? corporations.first.name
            : city);

  final bool _startedUnset;
  final Place _start;

  /// Null means a corporation that is not in the list.
  late Corporation? corporation = findCorporation(_start.corporation);
  late final location = TextEditingController(text: _start.location);
  late final otherName = TextEditingController(
      text: corporation == null ? _start.corporation : '');

  /// The text that is saved on the server.
  String get city => location.text.trim().isEmpty && _startedUnset
      ? noLocation
      : Place(corporation?.name ?? otherName.text.trim(), location.text.trim())
          .city;

  /// Null when the text is fine. A place that was never set may stay empty.
  String? check(String text) {
    if (text.trim().isEmpty && _startedUnset) return null;
    return text.trim().length < 2 ? 'Enter at least 2 characters' : null;
  }

  void dispose() {
    location.dispose();
    otherName.dispose();
  }
}

/// Corporation and location, with suggestions of known locations.
class PlaceFields extends StatefulWidget {
  const PlaceFields({super.key, required this.controller});

  final PlaceController controller;

  @override
  State<PlaceFields> createState() => _PlaceFieldsState();
}

class _PlaceFieldsState extends State<PlaceFields> {
  @override
  Widget build(BuildContext context) {
    final place = widget.controller;
    final typed = placeKey(place.location.text);
    final all = place.corporation?.locations ?? const <String>[];
    final exact = all.any((l) => placeKey(l) == typed);
    final suggestions = exact
        ? const <String>[]
        : all.where((l) => placeKey(l).contains(typed)).take(8).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Corporation',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final c in <Corporation?>[...corporations, null])
            ChoiceChip(
              label: Text(c?.name ?? 'Other'),
              showCheckmark: false,
              selectedColor: AppColors.mint,
              selected: identical(c, place.corporation),
              onSelected: (_) => setState(() => place.corporation = c),
            ),
        ]),
        const SizedBox(height: 16),
        if (place.corporation == null)
          Field(
              label: 'City or corporation (optional)',
              controller: place.otherName,
              maxLength: 28),
        Field(
            label: 'Location',
            controller: place.location,
            maxLength: 70,
            hint: 'For example, Shivajinagar',
            onChanged: (_) => setState(() {}),
            validator: place.check),
        if (suggestions.isNotEmpty) ...[
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final name in suggestions)
              ActionChip(
                label: Text(name),
                onPressed: () => setState(() => place.location.text = name),
              ),
          ]),
          const SizedBox(height: 16),
        ],
      ],
    );
  }
}
