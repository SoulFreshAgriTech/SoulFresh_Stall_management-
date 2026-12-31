import 'package:flutter_test/flutter_test.dart';
import 'package:stall_management/core/places.dart';

void main() {
  test('reads the place of new and old bazaars', () {
    void check(String city, String corporation, String location) {
      final place = Place.parse(city);
      expect(place.corporation, corporation, reason: city);
      expect(place.location, location, reason: city);
    }

    check('Shivajinagar, PMC', 'PMC', 'Shivajinagar');
    check('Kothrud, Pune', 'PMC', 'Kothrud');
    check('Wakad, pcmc', 'PCMC', 'Wakad');
    check('Shivaji Nagar', 'PMC', 'Shivaji Nagar');
    check('MG Road, Camp, PMC', 'PMC', 'MG Road, Camp');
    check('Pune', 'PMC', '');
    check('Dadar, Mumbai', 'Mumbai', 'Dadar');
    check('Nashik', '', 'Nashik');
    check('Hinjewadi, PMRDA', 'PMRDA', 'Hinjewadi');
    check(noLocation, '', noLocation);
  });

  test('saving and reading again gives the same place', () {
    for (final c in corporations) {
      for (final location in c.locations) {
        final again = Place.parse(Place(c.name, location).city);
        expect(again.corporation, c.name);
        expect(again.location, location);
      }
    }
  });
}
