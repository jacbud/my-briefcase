import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_briefcase/vault_screen.dart';

Future<void> unlock(
  WidgetTester t, {
  int minutes = 0,
  bool hide = false,
}) async {
  var settings = {'idle_minutes': minutes, 'lock_hidden': hide};
  await t.pumpWidget(
    MaterialApp(
      home: VaultScreen(
        root: 'C:/example',
        demo: const SizedBox(),
        call: (op, path, password, key) async => 'ok',
        documents: (q) async {
          if (q['action'] == 'configure')
            settings = Map<String, Object>.from(jsonDecode(q['value']));
          return {
            'token': 'active',
            'settings': settings,
            'docs': [],
            'catalogs': [],
          };
        },
      ),
    ),
  );
  await t.enterText(find.byType(TextField).at(1), 'sample password');
  await t.tap(find.text('Unlock vault'));
  await t.pumpAndSettle();
  expect(find.byTooltip('Lock vault'), findsOneWidget);
}

void main() {
  testWidgets(
    'Default stays open while minimized and manual lock still works',
    (t) async {
      await unlock(t);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await t.pump(const Duration(hours: 6));
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Lock vault'));
      await t.pumpAndSettle();
      expect(find.text('Unlock vault'), findsOneWidget);
    },
  );
  testWidgets('Minimize lock is independent of idle timeout', (t) async {
    await unlock(t, hide: true);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(find.text('Unlock vault'), findsOneWidget);
  });
  testWidgets(
    'Saving the timeout applies immediately and input resets it across dialogs',
    (t) async {
      await unlock(t);
      await t.tap(find.byTooltip('Vault settings'));
      await t.pumpAndSettle();
      await t.tap(find.text('Never'));
      await t.pumpAndSettle();
      await t.tap(find.text('1 minute').last);
      await t.pumpAndSettle();
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 45));
      await t.sendKeyEvent(LogicalKeyboardKey.shiftLeft);
      await t.pump(const Duration(seconds: 40));
      expect(find.byTooltip('Lock vault'), findsOneWidget);
      await t.tap(find.byTooltip('Vault settings'));
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 40));
      expect(find.byType(AlertDialog), findsOneWidget);
      await t.pump(const Duration(seconds: 21));
      await t.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Unlock vault'), findsOneWidget);
    },
  );
}
