import 'package:flutter/services.dart';
import 'package:my_briefcase/search.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_briefcase/document_library.dart';

void main() {
  testWidgets('Unavailable Windows notifications leave the deadline on Home', (
    t,
  ) async {
    const alerts = MethodChannel('mybriefcase/alerts');
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(alerts, (
      call,
    ) async {
      expect(call.arguments, 'Check your document reminders.');
      throw PlatformException(code: 'unavailable');
    });
    final doc = {
      'id': 'a',
      'name': 'book.bin',
      'size': 1,
      'catalog': '',
      'trash': false,
      'reminder': {
        'date': '2025-01-01',
        'offsets': [0],
        'state': 'active',
      },
    };
    await t.pumpWidget(
      MaterialApp(
        home: DocumentLibrary(
          lock: () {},
          request: (q) async => {
            'token': 'test',
            'docs': [doc],
            'catalogs': [],
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('Windows alerts unavailable'), findsOneWidget);
    expect(find.text('Deadlines'), findsOneWidget);
    await t.tap(find.byTooltip('Manage reminder'));
    await t.pumpAndSettle();
    expect(find.text('Snooze until tomorrow'), findsOneWidget);
  });
  test('title prefixes outrank embedded matches', () {
    expect(
      matchText('bill 123', '', '', 'bill')!.score,
      greaterThan(matchText('rebilling', '', '', 'bill')!.score),
    );
  });
  test('Only active deadlines alert once per threshold and respect snooze', () {
    final r = {
      'date': '2027-03-01',
      'offsets': [7, 1, 0],
      'state': 'active',
    };
    final d = {'trash': false, 'reminder': r};
    final today = DateTime(2027, 2, 28);
    expect(alertKey(d, today), '2027-02-28');
    expect(alertKey({...d, 'trash': true}, today), isNull);
    r['notified'] = '2027-02-28';
    expect(alertKey(d, today), isNull);
    expect(alertKey(d, DateTime(2027, 3, 2)), '2027-03-01');
    r['snooze'] = '2027-03-03';
    expect(alertKey(d, today), isNull);
    expect(alertKey(d, DateTime(2027, 3, 3)), '2027-03-03');
    r['state'] = 'done';
    expect(alertKey(d, DateTime(2027, 3, 4)), isNull);
  });
  testWidgets('Skip a duplicate and select visible documents for a batch', (
    t,
  ) async {
    final doc = {
      'id': 'a',
      'name': 'book.bin',
      'size': 1,
      'catalog': '',
      'trash': false,
    };
    final calls = <String>[];
    await t.pumpWidget(
      MaterialApp(
        home: DocumentLibrary(
          lock: () {},
          request: (q) async {
            calls.add(q['action']);
            if (q['action'] == 'pick') return ['copy.bin'];
            if (q['action'] == 'import') return {'duplicate': doc};
            return {
              'token': 'test',
              'docs': [doc],
              'catalogs': [],
            };
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Import'));
    // Import remains busy while the duplicate dialog is open.
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    for (final f in [
      find.text('Skip'),
      find.byTooltip('Select documents'),
      find.text('Select all'),
      find.byTooltip('Batch actions'),
      find.text('Add to favorites'),
    ]) {
      await t.tap(f);
      await t.pumpAndSettle();
    }
    expect(calls, contains('batch'));
    expect(calls, isNot(contains('importCopy')));
  });
}
