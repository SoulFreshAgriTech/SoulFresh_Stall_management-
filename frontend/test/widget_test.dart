import 'package:flutter_test/flutter_test.dart';
import 'package:stall_management/main.dart';

void main() {
  testWidgets('shows the login page and checks empty fields', (tester) async {
    await tester.pumpWidget(const StallApp());
    expect(find.text('Stall Management'), findsOneWidget);
    await tester.ensureVisible(find.text('Log in'));
    await tester.tap(find.text('Log in'));
    await tester.pump();
    expect(find.text('Enter your username'), findsOneWidget);
  });
}
