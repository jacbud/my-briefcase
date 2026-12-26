import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_briefcase/document_library.dart';

void main() {
  testWidgets(
    'Compact grid keeps search, selection and cached previews across switches',
    (t) async {
      await t.binding.setSurfaceSize(const Size(390, 850));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final requests = <String>[];
      final docs = [
        for (final name in ['Bill.pdf', 'Notes.docx', 'Table.xlsx'])
          {'id': name, 'name': name, 'size': 1, 'catalog': '', 'trash': false},
      ];
      await t.pumpWidget(
        MaterialApp(
          home: DocumentLibrary(
            lock: () {},
            request: (q) async {
              if (q['action'] == 'readText')
                return q['id'] == 'Bill.pdf'
                    ? 'paid yesterday'
                    : 'Other content';
              if (q['action'] == 'thumbnail') {
                requests.add(q['id']);
                throw StateError('Damaged file');
              }
              return {'token': 'test', 'docs': docs, 'catalogs': []};
            },
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(requests, isEmpty);
      Future<void> tap(String tooltip) async {
        await t.tap(find.byTooltip(tooltip));
        await t.pumpAndSettle();
      }

      await tap('Grid view');
      expect(requests, ['Bill.pdf']);
      expect(
        t.getTopLeft(find.text('Bill.pdf')).dy,
        t.getTopLeft(find.text('Notes.docx')).dy,
      );
      await t.enterText(find.byType(TextField).first, 'paid');
      await t.pumpAndSettle();
      expect(find.text('Notes.docx'), findsNothing);
      await tap('Select documents');
      await t.tap(find.text('Bill.pdf'));
      await t.pumpAndSettle();
      expect(find.text('1 selected'), findsOneWidget);
      await tap('List view');
      expect(find.text('1 selected'), findsOneWidget);
      await tap('Grid view');
      expect(requests, ['Bill.pdf']);
      await tap('Cancel selection');
      await tap('Clear search');
      expect(find.text('Notes.docx'), findsOneWidget);
    },
  );
  testWidgets('Leaving the library cancels queued thumbnail reads', (t) async {
    final pending = Completer<dynamic>();
    final reads = <String>[];
    await t.pumpWidget(
      MaterialApp(
        home: DocumentLibrary(
          lock: () {},
          request: (q) async {
            if (q['action'] == 'readText') return '';
            if (q['action'] == 'thumbnail') {
              reads.add(q['id']);
              return pending.future;
            }
            return {
              'token': 'test',
              'docs': [
                for (final n in ['a.pdf', 'b.pdf', 'c.pdf'])
                  {
                    'name': n,
                    'id': n,
                    'trash': false,
                    'size': 1,
                    'catalog': '',
                  },
              ],
              'catalogs': [],
            };
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Grid view'));
    await t.pumpAndSettle();
    expect(reads.length, 1);
    await t.pumpWidget(const SizedBox.shrink());
    pending.complete(null);
    await t.pumpAndSettle();
    expect(reads.length, 1);
  });
}
