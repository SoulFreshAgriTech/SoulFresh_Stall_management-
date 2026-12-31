import 'package:flutter_test/flutter_test.dart';
import 'package:stall_management/core/geometry.dart';

void expectNoOverlap(List<Spot> spots, String name) {
  final shapes = [for (final s in spots) corners(s.x, s.y, 50, 40, s.rotation)];
  for (var i = 0; i < shapes.length; i++) {
    for (var j = i + 1; j < shapes.length; j++) {
      expect(rectanglesOverlap(shapes[i], shapes[j]), isFalse,
          reason: '$name: stall ${i + 1} covers stall ${j + 1}');
    }
  }
}

void main() {
  test('ready-made shapes never overlap', () {
    for (var n = 3; n <= 60; n++) {
      final shapes = {
        'road': roadSpots(count: n, width: 50, height: 40, gap: 6),
        'curve':
            arcSpots(count: n, width: 50, height: 40, gap: 6, degrees: 140),
        'circle': arcSpots(count: n, width: 50, height: 40, gap: 6),
        'L': lSpots(count: n, width: 50, height: 40, gap: 6),
        'square': squareSpots(count: n, width: 50, height: 40, gap: 6),
        'U': uSpots(count: n, width: 50, height: 40, gap: 6),
      };
      shapes.forEach((name, spots) {
        expect(spots.length, n);
        expectNoOverlap(spots, '$name with $n');
      });
    }
    final rows = rowSpots(rows: 5, perRow: 8, width: 50, height: 40, gap: 6);
    expect(rows.length, 40);
    expectNoOverlap(rows, 'rows');
  });

  test('stalls follow a drawn line', () {
    final line =
        smoothLine(const [Pt(0, 0), Pt(300, 120), Pt(600, 0), Pt(900, 120)]);
    final count = lineCapacity(line, 50, 6);
    final spots = spotsOnLine(line, count);
    expect(spots.length, count);
    expect(spots.first.x, lessThan(spots.last.x));
  });
}
