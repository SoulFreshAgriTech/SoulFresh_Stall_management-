import 'package:flutter_test/flutter_test.dart';
import 'package:stall_management/core/scene3d.dart';

void main() {
  test('a tap is matched to the right place from every side', () {
    for (var turn = -3.0; turn <= 3; turn += 0.5) {
      final camera = Camera(turn);
      final p = camera.project(123, -45, roofMiddle);
      final back = camera.unproject(p.x, p.y, roofMiddle);
      expect(back.x, closeTo(123, 0.001));
      expect(back.y, closeTo(-45, 0.001));
    }
  });
}
