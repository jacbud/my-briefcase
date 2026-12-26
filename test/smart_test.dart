import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_briefcase/smart.dart';
import 'package:my_briefcase/suggestions.dart';
import 'package:my_briefcase/document_library.dart';

void main() {
  testWidgets(
    'Compare on a compact screen and cancel replacement before linking',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 800);
      addTearDown(t.view.reset);
      final docs = [
        for (final n in ['lease v2.bin', 'lease v1.bin'])
          {'id': n, 'name': n, 'size': 1, 'catalog': '', 'trash': false},
      ];
      final edges = <Map>[];
      await t.pumpWidget(
        MaterialApp(
          home: DocumentLibrary(
            lock: () {},
            request: (q) async {
              if (q['action'] == 'relate') edges.add(jsonDecode(q['value']));
              return {
                'docs': docs,
                'catalogs': [],
                'relationships': edges,
                'token': 'test',
              };
            },
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap(find.text('lease v2.bin'));
      final match = find.textContaining('Possible match');
      for (var i = 0; i < 50 && match.evaluate().isEmpty; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump();
      }
      await tap(match);
      await tap(find.textContaining('Replace other'));
      await tap(find.text('Cancel'));
      expect(edges, isEmpty);
      await tap(match);
      await tap(find.text('Link documents'));
      expect(edges.single['kind'], 'related');
      expect(find.text('Related document'), findsOneWidget);
    },
  );

  test(
    'Only approved active examples guide filing and ambiguous histories abstain',
    () {
      final old = {
        'name': 'invoice.pdf',
        'catalog': 'Home',
        'details': {
          'kind': 'Invoice',
          'title': 'Internet',
          'tags': ['internet'],
          'fields': {'Issuer': 'North-Star Ltd'},
        },
      };
      const text = 'North Star Ltd\nInvoice number 3456\nInternet';
      FilingHint classify(List docs) => learnFiling(
        suggest('new.pdf', text, []),
        'new.pdf',
        text,
        docs,
        ['Home', 'Business'],
        {
          'n': {'name': 'North Star Ltd'},
        },
      );
      final second = {...old, 'catalog': 'Business'};
      final hint = classify([
        old,
        {...second, 'trash': true},
        {...second, 'pending': true},
      ]);
      expect(hint.catalog, 'Home');
      expect(hint.entity, 'n');
      expect(hint.reason, contains('High'));
      expect(classify([old, second]).catalog, isEmpty);
      expect(classify([second]).catalog, 'Business');
    },
  );
  test(
    'Ranks numbered versions and near-identical text without changing documents',
    () async {
      final a = {'id': '1', 'name': 'lease v2.pdf'};
      final other = [
        {'id': '2', 'name': 'unrelated.pdf'},
        {'id': '3', 'name': 'lease_v1.pdf'},
        {'id': '4', 'name': 'amended.docx'},
      ];
      const body =
          'the tenant agrees to pay monthly rental fees on the first day of every month';
      final ranked = await rankCandidates(a, other, {
        '1': body,
        '4': body + ' now',
      });
      expect(ranked.first.reason, contains('Higher version'));
      expect(ranked[1].reason, contains('Similar text'));
      expect(ranked.last.reason, isNull);
    },
  );
  testWidgets(
    'Drag a mixed selection onto the sidebar and undo to original folders',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1240, 880);
      addTearDown(t.view.reset);
      final docs = [
        for (final n in ['a', 'b'])
          <String, dynamic>{
            'id': n,
            'name': n + '.bin',
            'size': 1,
            'trash': false,
            'catalog': n == 'a' ? 'Home' : '',
          },
      ];
      await t.pumpWidget(
        MaterialApp(
          home: DocumentLibrary(
            lock: () {},
            request: (q) async {
              if (q['action'] == 'file') {
                final changes = jsonDecode(q['value']);
                for (final d in docs) {
                  final m = changes[d['id']];
                  expect(m['before'], d['catalog']);
                  d['catalog'] = m['after'];
                }
              }
              return {
                'docs': docs,
                'catalogs': ['Home', 'Business'],
                'token': 'session',
              };
            },
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Select documents'));
      await t.pumpAndSettle();
      await t.tap(find.text('Select all'));
      await t.pumpAndSettle();
      final start = t.getCenter(find.text('a.bin'));
      final end = t.getCenter(find.text('Business'));
      final g = await t.startGesture(start);
      await g.moveBy(const Offset(-35, 0));
      await t.pump();
      await g.moveTo(end);
      await t.pump();
      await g.up();
      await t.pumpAndSettle();
      expect(docs.map((d) => d['catalog']), ['Business', 'Business']);
      await t.tap(find.text('Undo'));
      await t.pumpAndSettle();
      expect(docs.map((d) => d['catalog']), ['Home', '']);
    },
  );
}
