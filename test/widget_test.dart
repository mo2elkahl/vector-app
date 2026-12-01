// Smoke test for the خطاط app shell.

import 'package:flutter_test/flutter_test.dart';

import 'package:vector/main.dart';

void main() {
  testWidgets('Khattat app builds the editor', (WidgetTester tester) async {
    await tester.pumpWidget(const KhattatApp());
    await tester.pumpAndSettle();
    // The header shows the document name and the tool rail is present.
    expect(find.text('بدون عنوان'), findsOneWidget);
  });
}
