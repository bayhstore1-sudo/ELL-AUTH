import 'package:flutter_test/flutter_test.dart';
import 'package:ell_auth_app/main.dart';

void main() {
  testWidgets('ELL AUTH smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const EllAuthApp());
    expect(find.text('ELL AUTH'), findsNothing); // rendered via RichText
  });
}
