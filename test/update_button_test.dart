import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shelfcircle/widgets/update_button.dart';

void main() {
  for (final installed in [1, 2, 3]) {
    testWidgets('compares installed build $installed to released build 2', (
      tester,
    ) async {
      const channel = MethodChannel('shelfcircle/updates');
      final calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        calls.add(call);
        return call.method == 'installedBuild' ? installed : null;
      });
      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            const MaterialApp(home: Scaffold(body: UpdateButton())),
          );
          await tester.tap(find.text('Check for updates'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          if (installed < 2) {
            expect(find.text('Download update'), findsOneWidget);
            await tester.tap(find.text('Download update'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));
            expect(calls.last.arguments, {'tag': 'v1.0.1+2'});
          } else {
            expect(find.text('ShelfCircle is up to date.'), findsOneWidget);
          }
        },
        () => MockClient(
          (_) async => http.Response(
            '{"tag_name":"v1.0.1+2","assets":[{"name":"ShelfCircle.apk","state":"uploaded"}]}',
            200,
          ),
        ),
      );
    });
  }
}
