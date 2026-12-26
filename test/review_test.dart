import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_briefcase/document_library.dart';

void main() {
  testWidgets(
    'review can be deferred and only confirmed edits are searchable',
    (tester) async {
      final doc = <String, dynamic>{
        'id': 'a',
        'name': 'scan.txt',
        'size': 50,
        'pending': true,
        'trash': false,
        'catalog': '',
      };
      var saves = 0;
      Map stored = {};
      const invoice = 'Invoice number AX-2026';
      await tester.pumpWidget(
        MaterialApp(
          home: DocumentLibrary(
            lock: () {},
            request: (q) async {
              if (q['action'] == 'readText') return invoice;
              if (q['action'] == 'preview') return utf8.encode(invoice);
              if (q['action'] == 'approve') {
                final payload = jsonDecode(q['value']);
                stored = payload;
                doc['details'] = payload['details'];
                doc['pending'] = false;
                saves++;
              }
              return {
                'token': 'test',
                'docs': [doc],
                'catalogs': [],
                'entities': {},
                'templates': {},
              };
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(String label) async {
        final target = find.text(label).first;
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap('Inbox (1)');
      await tap('scan.txt');
      await tap('Review suggestions');
      expect(find.text('Invoice · AX-2026'), findsOneWidget);
      await tap('Later');
      expect(saves, 0);
      await tap('Review suggestions');
      await tester.enterText(
        find.byKey(const Key('reviewTitle')),
        'Custom bill',
      );
      await tester.tap(find.byTooltip('Suggest title from document'));
      await tester.pumpAndSettle();
      expect(find.text('Invoice · AX-2026'), findsOneWidget);
      await tap('Keep current');
      expect(find.text('Custom bill'), findsOneWidget);
      await tester.tap(find.byTooltip('Suggest title from document'));
      await tester.pumpAndSettle();
      await tap('Use title');
      expect(find.text('Invoice · AX-2026'), findsOneWidget);
      expect(saves, 0);
      await tester.enterText(
        find.byKey(const Key('reviewTitle')),
        'Custom bill',
      );
      await tap('Original document');
      await tap(invoice);
      expect(find.byTooltip('Close preview'), findsOneWidget);
      await tester.tap(find.byTooltip('Close preview'));
      await tester.pumpAndSettle();
      Future<void> add(String action, String name) async {
        await tap(action);
        await tester.enterText(
          find
              .descendant(
                of: find.byType(AlertDialog),
                matching: find.byType(TextField),
              )
              .first,
          name,
        );
        await tap('Add');
      }

      await add('New template', 'Service record');
      await add('Add field', 'Garage');
      await add('New entity', 'Jan Kowalski');
      await tap('Approve & file');
      expect(stored['templates']['Service record']['Garage'], 'Text');
      expect(stored['entities'].values.single['name'], 'Jan Kowalski');
      expect(stored['details']['links'].single, stored['entities'].keys.single);
      expect(saves, 1);
      await tap('All documents');
      await tester.enterText(find.byType(TextField).first, 'custom');
      await tester.pumpAndSettle();
      expect(find.text('Custom bill'), findsOneWidget);
      expect(doc['name'], 'scan.txt');
    },
  );
}
