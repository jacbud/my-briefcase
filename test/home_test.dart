import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_briefcase/document_library.dart';
import 'package:my_briefcase/filters.dart';

void main() {
  test('combined filters use approved dates and compatible currencies', () {
    final doc = {
      'name': 'Bill.PDF',
      'catalog': 'Work',
      'favorite': true,
      'details': {
        'kind': 'Invoice',
        'fields': {'Issue date': '06.03.2026', 'Amount': '125,50 PLN'},
        'links': ['e'],
        'tags': ['Łódź'],
      },
    };
    final criteria = {
      'catalog': 'Work',
      'kind': 'Invoice',
      'entity': 'e',
      'format': 'pdf',
      'tag': 'lodz',
      'from': '2026-03-01',
      'until': '2026-03-06',
      'min': '125.50',
      'max': '130',
      'currency': 'PLN',
      'favorite': '1',
    };
    expect(matchesFilters(doc, criteria), isTrue);
    for (final key in [
      'currency',
      'entity',
      'format',
      'catalog',
      'tag',
      'kind',
    ]) {
      expect(matchesFilters(doc, {...criteria, key: 'wrong'}), isFalse);
    }
    expect(matchesFilters(doc, {...criteria, 'min': '126'}), isFalse);
    expect(matchesFilters(doc, {...criteria, 'until': '2026-03-05'}), isFalse);
    expect(matchesFilters({'name': 'other.txt'}, criteria), isFalse);
  });
  testWidgets('wide home uses live pins and replays saved searches', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1240, 880);
    expect(tester.view.physicalSize.width, 1240);
    addTearDown(tester.view.reset);
    final docs = [
      for (final n in ['May.pdf', 'April.pdf'])
        <String, dynamic>{
          'id': n,
          'name': n,
          'size': 1,
          'catalog': 'Work',
          'trash': false,
        },
    ];
    final saved = <String, dynamic>{};
    final pins = ['Work'];
    await tester.pumpWidget(
      MaterialApp(
        home: DocumentLibrary(
          lock: () {},
          request: (q) async {
            if (q['action'] == 'readText') return '';
            if (q['action'] == 'favorite') docs.first['favorite'] = true;
            if (q['action'] == 'saveSearch')
              saved[q['id']] = jsonDecode(q['value']);
            if (q['action'] == 'pin') pins.clear();
            return {
              'token': 'test',
              'docs': docs,
              'catalogs': ['Work'],
              'pins': pins,
              'searches': saved,
            };
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(Finder f) async {
      await tester.tap(f.first);
      await tester.pumpAndSettle();
    }

    expect(find.text('Recent documents'), findsOneWidget);
    expect(find.text('Pinned catalogs'), findsOneWidget);
    await tap(find.byTooltip('Add to favorites'));
    await tap(find.text('Favorites'));
    expect(find.text('May.pdf'), findsOneWidget);
    expect(find.text('April.pdf'), findsNothing);
    await tap(find.byTooltip('Save search'));
    await tester.enterText(find.byType(TextField).last, 'Starred');
    await tap(find.text('Save'));
    expect(saved.keys, contains('Starred'));
    await tap(find.text('Home'));
    expect(find.text('SMART COLLECTIONS'), findsOneWidget);
    docs.last['favorite'] = true;
    await tap(find.text('Starred'));
    expect(find.text('April.pdf'), findsOneWidget);
    await tap(find.text('Work'));
    await tap(find.byTooltip('Unpin catalog'));
    expect(pins, isEmpty);
  });
  testWidgets('compact filters and saved navigation stay usable', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 800);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: DocumentLibrary(
          lock: () {},
          request: (q) async {
            if (q['action'] == 'readText') return '';
            return {
              'docs': [
                for (final n in ['Bill.pdf', 'Note.txt'])
                  {
                    'name': n,
                    'id': n,
                    'trash': false,
                    'size': 1,
                    'catalog': '',
                    'pending': n == 'Bill.pdf',
                  },
              ],
              'token': 'test',
              'catalogs': [],
              'searches': {
                'PDF only': {'format': 'pdf'},
              },
            };
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(Finder f) async {
      await tester.tap(f.first);
      await tester.pumpAndSettle();
    }

    await tap(find.byTooltip('Filters'));
    await tap(find.text('Awaiting review'));
    await tap(find.text('Apply'));
    expect(find.text('Bill.pdf'), findsOneWidget);
    expect(find.text('Note.txt'), findsNothing);
    await tap(find.byTooltip('Smart collections'));
    await tap(find.text('PDF only'));
    expect(find.text('Bill.pdf'), findsOneWidget);
    expect(find.text('Note.txt'), findsNothing);
    await tap(find.text('All documents'));
    expect(find.text('Note.txt'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
