import 'package:flutter_test/flutter_test.dart';
import 'package:stall_management/core/format.dart';

void main() {
  test('names one caretaker, or each with the days', () {
    expect(caretakersText(['MONDAY'], {}), '');
    expect(caretakersText(['MONDAY', 'FRIDAY'], {'MONDAY': 'A', 'FRIDAY': 'A'}),
        'A');
    expect(caretakersText(['MONDAY', 'FRIDAY'], {'MONDAY': 'A'}), 'A (Mon)');
    expect(
        caretakersText(['MONDAY', 'THURSDAY', 'SATURDAY'],
            {'SATURDAY': 'B', 'MONDAY': 'A', 'THURSDAY': 'B'}),
        'A (Mon), B (Thu, Sat)');
  });
}
