import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shelfcircle/screens/auth.dart';
import 'package:shelfcircle/screens/compose.dart';

void main() {
  testWidgets('Guest can open the catalog and return to sign in', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AuthScreen()));
    final guest = find.text('Browse books as a guest');
    await tester.ensureVisible(guest);
    await tester.pumpAndSettle();
    await tester.tap(guest);
    await tester.pumpAndSettle();
    expect(find.text('Scan a book cover'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsOneWidget);
  });

  testWidgets(
    'Cancel reset keeps the original email',
    (tester) async {
      await tester.pumpWidget(const MaterialApp(home: AuthScreen()));
      await tester.enterText(find.byType(TextField).first, 'reader@example.com');
      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'other@example.com');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('reader@example.com'), findsOneWidget);
      expect(find.text('other@example.com'), findsNothing);
    },
    skip: const bool.fromEnvironment('UPDATE_DEMO_BASELINE'),
  );

  testWidgets('Cancel book selection keeps the form and blocks empty listings', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: ComposeScreen()));
    await tester.tap(find.text('I have'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Choose your copy'), findsOneWidget);
    await tester.tap(find.text('Publish listing'));
    await tester.pumpAndSettle();
    expect(find.text('Choose two different books.'), findsOneWidget);
  });
}
