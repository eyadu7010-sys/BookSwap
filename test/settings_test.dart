import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shelfcircle/screens/settings.dart';

void main() {
  testWidgets('Settings offers updates and gates password recovery by build', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));
    expect(find.text('Check for updates'), findsOneWidget);
    expect(
      find.text('Forgot password?'),
      const bool.fromEnvironment('UPDATE_DEMO_BASELINE')
          ? findsNothing
          : findsOneWidget,
    );
  });
}
