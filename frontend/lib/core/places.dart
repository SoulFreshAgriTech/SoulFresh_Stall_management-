/// Corporation -> location -> bazaar.
///
/// The server keeps one text for the place of a bazaar (`city`). The app saves
/// it as "Shivajinagar, PMC" and splits it again here. Plain Dart, no Flutter.
class Corporation {
  const Corporation(this.name, this.fullName, this.locations,
      [this.otherNames = const []]);

  final String name;
  final String fullName;

  /// Well-known locations. They are offered while adding a bazaar, and shown
  /// even before they have one. Add or remove names here. The import uses its
  /// own list, in backend/app/services/places.py.
  final List<String> locations;
  final List<String> otherNames;
}

const corporations = [
  Corporation('PMC', 'Pune Municipal Corporation', [
    'Aundh', 'Balewadi', 'Baner', 'Bavdhan', 'Bibwewadi', 'Camp', //
    'Dhankawadi', 'Dhanori', 'Hadapsar', 'Kalyani Nagar', 'Karve Nagar',
    'Katraj', 'Keshav Nagar', 'Kharadi', 'Kondhwa', 'Koregaon Park',
    'Kothrud', 'Lohegaon', 'Magarpatta', 'Mahalunge', 'Manjari', 'Mundhwa',
    'Narhe', 'Pashan', 'Pisoli', 'Shivajinagar', 'Sinhagad Road', 'Sus',
    'Swargate', 'Undri', 'Viman Nagar', 'Vishrantwadi', 'Wadgaon Sheri',
    'Wagholi', 'Wanowrie', 'Warje', 'Yerawada',
  ], [
    'Pune',
    'Pune City',
    'Pune Municipal Corporation',
  ]),
  Corporation('PCMC', 'Pimpri Chinchwad Municipal Corporation', [
    'Akurdi', 'Bhosari', 'Charholi', 'Chikhali', 'Chinchwad', 'Dighi', //
    'Kalewadi', 'Kasarwadi', 'Kiwale', 'Mamurdi', 'Moshi', 'Nigdi',
    'Pimpri', 'Pimple Gurav', 'Pimple Nilakh', 'Pimple Saudagar',
    'Punawale', 'Rahatani', 'Ravet', 'Sangvi', 'Tathawade', 'Thergaon',
    'Wakad',
  ], [
    'Pimpri Chinchwad',
    'Pimpri-Chinchwad Municipal Corporation',
  ]),
  Corporation('PMRDA', 'Pune region outside PMC and PCMC', [
    'Fursungi', 'Hinjewadi', 'Kesnand', 'Lonikand', 'Maan', 'Marunji', //
  ]),
];

/// Saved by the import when a location is not known. The backend uses the
/// same text.
const noLocation = 'Location not set';

/// "Shivaji Nagar", "shivajinagar" and "Shivaji-nagar" are the same place.
String placeKey(String text) =>
    text.toLowerCase().replaceAll(RegExp(r'[\s,.\-_/]+'), '');

Corporation? findCorporation(String text) {
  final key = placeKey(text);
  if (key.isEmpty) return null;
  for (final c in corporations) {
    if (placeKey(c.name) == key ||
        c.otherNames.any((n) => placeKey(n) == key)) {
      return c;
    }
  }
  return null;
}

class Place {
  const Place(this.corporation, this.location);

  factory Place.parse(String city) {
    final text = city.trim();
    final comma = text.lastIndexOf(',');
    if (comma >= 0) {
      final tail = text.substring(comma + 1).trim();
      return Place(
          findCorporation(tail)?.name ?? tail, text.substring(0, comma).trim());
    }
    final whole = findCorporation(text);
    if (whole != null) return Place(whole.name, '');
    // Older bazaars have only a location, such as "Kothrud".
    for (final c in corporations) {
      if (c.locations.any((l) => placeKey(l) == placeKey(text))) {
        return Place(c.name, text);
      }
    }
    return Place('', text);
  }

  /// Empty when it is not known.
  final String corporation;
  final String location;

  /// The text that is saved on the server.
  String get city {
    // Without a corporation, a comma would be read as one the next time.
    if (corporation.isEmpty) return location.replaceAll(',', ' ').trim();
    return location.isEmpty ? corporation : '$location, $corporation';
  }
}
