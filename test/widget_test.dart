import 'package:flutter_test/flutter_test.dart';
import 'package:noxflix/main.dart';

void main() {
  testWidgets('NoxFlix App smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const NoxFlixApp());
    expect(find.byType(NoxFlixApp), findsOneWidget);
  });
}
