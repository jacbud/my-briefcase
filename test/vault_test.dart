import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_briefcase/vault_screen.dart';

void main() {
  testWidgets('creation requires confirmation and saved recovery code', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: VaultScreen(
          call: (op, path, password, key) async {
            calls++;
            return op == 1 ? 'a' * 64 : 'ok';
          },
          root: 'C:/test',
          demo: const SizedBox(),
        ),
      ),
    );
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(1), 'sample password');
    await tester.tap(find.text('Create vault'));
    await tester.pumpAndSettle();
    expect(calls, 0);
    await tester.enterText(find.byType(TextField).at(2), 'sample password');
    await tester.tap(find.text('Create vault'));
    await tester.pumpAndSettle();
    expect(find.text('Save your recovery key'), findsOneWidget);
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = call.arguments['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.tap(find.text('Copy recovery key'));
    await tester.pumpAndSettle();
    expect(copied, 'a' * 64);
    expect(find.text('Recovery key copied'), findsOneWidget);
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lock vault'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('Unlock vault'), findsOneWidget);
  });
}
