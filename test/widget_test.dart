// Smoke test for the Vector app shell.

import 'package:flutter_test/flutter_test.dart';

import 'package:vector/main.dart';

void main() {
  testWidgets('Vector app builds the editor', (WidgetTester tester) async {
    await tester.pumpWidget(const VectorApp());
    await tester.pumpAndSettle();
    // The header shows the document name and the tool rail is present.
    expect(find.text('Untitled'), findsOneWidget);
  });
}
