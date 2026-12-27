import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_briefcase/main.dart';
import 'package:my_briefcase/appearance.dart';

void main() {
  test('Only local language and theme preferences persist', () {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/prefs.json');
    final prefs = Appearance()..load(file, 'pl');
    expect(prefs.language, 'pl');
    prefs.save('en', ThemeMode.dark);
    final saved = Appearance()..load(file, 'pl');
    expect(saved.language, 'en');
    expect(saved.mode, ThemeMode.dark);
    file.writeAsStringSync('invalid');
    saved.load(file, 'pl');
    expect(saved.mode, ThemeMode.system);
  });
  testWidgets('Switch to Polish and dark mode without losing form input', (
    t,
  ) async {
    addTearDown(() => appearance.save('en', ThemeMode.system));
    await t.pumpWidget(const Briefcase(vaults: true));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'unsaved input');
    await t.tap(find.byType(AppearanceButton));
    await t.pumpAndSettle();
    for (final label in ['English', 'Polski', 'System', 'Dark', 'Save']) {
      await t.tap(find.text(label).last);
      await t.pumpAndSettle();
    }
    expect(find.text('Odblokuj sejf'), findsOneWidget);
    expect(find.text('unsaved input'), findsOneWidget);
    expect(
      Theme.of(t.element(find.byType(AppearanceButton))).brightness,
      Brightness.dark,
    );
    expect(documentCount(22), '22 dokumenty');
    expect(documentCount(12), '12 dokumentów');
  });
}
