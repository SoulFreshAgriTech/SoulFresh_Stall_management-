import 'package:flutter_test/flutter_test.dart';
import 'package:stall_management/core/stall_types.dart';

void main() {
  test('finds the type in different words', () {
    const expected = {
      'Fresh vegetables': 'Vegetables',
      'भाजी': 'Vegetables',
      'Fruits, vegetables': 'Fruits',
      'फळे': 'Fruits',
      'Ladies garments': 'Clothes',
      'कपडे': 'Clothes',
      'Vada pav': 'Food',
      'Tea': 'Food',
      'Teak furniture': 'Other',
      'Toys': 'Other',
      '  ': 'Not set',
    };
    expected
        .forEach((text, type) => expect(typeOf(text).name, type, reason: text));
  });

  test('counts stalls, most first', () {
    final counts = countTypes([
      for (var i = 0; i < 4; i++) (type: noType, booked: false),
      (type: typeOf('Clothes'), booked: true),
      for (var i = 0; i < 3; i++) (type: typeOf('Fruits'), booked: i == 0),
      for (var i = 0; i < 5; i++) (type: typeOf('Vegetables'), booked: true),
    ]);
    expect(counts.map((c) => '${c.type.name} ${c.total} ${c.booked}'), [
      'Vegetables 5 5',
      'Fruits 3 1',
      'Clothes 1 1',
      'Not set 4 0',
    ]);
  });
}
