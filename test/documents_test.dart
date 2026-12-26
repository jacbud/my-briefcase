import 'dart:async';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_briefcase/document_library.dart';

void main() {
  testWidgets('Can leave a slow preview and change backup settings', (t) async {
    await t.binding.setSurfaceSize(const Size(390, 800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final pending = Completer<Uint8List>();
    await t.pumpWidget(
      MaterialApp(
        home: DocumentLibrary(
          lock: () {},
          request: (q) async {
            if (q['action'] == 'pdf') return pending.future;
            if (q['action'] == 'readText') return 'indexed';
            return {
              'docs': [
                {
                  'id': 'one',
                  'name': 'slow.pdf',
                  'size': 1,
                  'catalog': '',
                  'trash': false,
                },
              ],
              'catalogs': [],
              'token': 'demo',
            };
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('slow.pdf'));
    await t.pump();
    await t.tap(find.text('Back to library'));
    await t.pumpAndSettle();
    expect(find.text('slow.pdf'), findsOneWidget);
    pending.complete(Uint8List(5));
    await t.pump();
    await t.tap(find.byTooltip('Backup and reminder settings'));
    await t.pumpAndSettle();
    await t.tap(find.text('Off').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Daily').last);
    await t.pumpAndSettle();
    expect(find.text('Choose backup folder'), findsOneWidget);
    final fields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(InputDecorator),
    );
    expect(
      t.getTopLeft(fields.at(2)).dy - t.getBottomLeft(fields.at(1)).dy,
      greaterThanOrEqualTo(16),
    );
  });

  testWidgets('import, trash and restore in a narrow library', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final docs = <Map<String, dynamic>>[];
    await tester.pumpWidget(
      MaterialApp(
        home: DocumentLibrary(
          lock: () {},
          request: (q) async {
            if (q['action'] == 'pick') return ['C:/note.txt'];
            if (q['action'] == 'import')
              docs.add({
                'id': '1',
                'name': 'note.txt',
                'catalog': '',
                'size': 7,
                'trash': false,
              });
            if (q['action'] == 'trash') docs.first['trash'] = true;
            if (q['action'] == 'restore') docs.first['trash'] = false;
            return {'docs': docs, 'catalogs': [], 'token': 'sample'};
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final label in [
      'Import',
      'note.txt',
      'Move to trash',
      'Trash',
      'note.txt',
      'Restore',
      'All documents',
    ]) {
      await tester.tap(find.text(label).first);
      await tester.pumpAndSettle();
    }
    expect(find.text('note.txt'), findsOneWidget);
    expect(docs.single['trash'], false);
  });
  testWidgets('full window preview zooms, changes pages and returns to detail', (
    tester,
  ) async {
    var locked = false;
    final requests = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: DocumentLibrary(
          lock: () {
            locked = true;
          },
          request: (q) async {
            if (q['action'] == 'pdf') requests.add(q['page']);
            if (q['action'] == 'pdf')
              return Uint8List.fromList([
                2,
                0,
                0,
                0,
                ...base64Decode(
                  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVQYV2NgAAIAAAUAAarVyFEAAAAASUVORK5CYII=',
                ),
              ]);
            return {
              'docs': [
                {
                  'id': 'a',
                  'name': 'invoice.pdf',
                  'size': 1,
                  'catalog': '',
                  'trash': false,
                },
              ],
              'catalogs': [],
              'token': 'demo',
            };
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final label in ['invoice.pdf', 'Full preview']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(
      tester.getSize(find.byType(InteractiveViewer)).height,
      greaterThan(380),
    );
    await tester.tap(find.byTooltip('Zoom in'));
    await tester.pumpAndSettle();
    expect(find.text('125%'), findsOneWidget);
    expect(requests, [0, 1]);
    await tester.tap(find.byTooltip('Next page'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Previous page'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Next page'));
    expect(requests, [0, 1]);
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Full preview'), findsOneWidget);
    expect(find.text('2 / 2'), findsOneWidget);
    final preview = find.byType(InteractiveViewer);
    await tester.ensureVisible(preview);
    await tester.pumpAndSettle();
    await tester.drag(preview, const Offset(60, 0));
    await tester.pumpAndSettle();
    expect(find.text('Full preview'), findsOneWidget);
    await tester.tap(preview);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Close preview'), findsOneWidget);
    expect(find.text('2 / 2'), findsOneWidget);
    await tester.tap(find.byTooltip('Lock vault'));
    expect(locked, isTrue);
  });
  testWidgets('text preview opens on tap but not drag', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DocumentLibrary(
          lock: () {},
          request: (q) async {
            if (q['action'] == 'preview') return utf8.encode('Sample report');
            if (q['action'] == 'readText') return 'Sample report';
            return {
              'token': 'test',
              'catalogs': [],
              'docs': [
                {
                  'id': '1',
                  'name': 'report.txt',
                  'size': 13,
                  'catalog': '',
                  'trash': false,
                },
              ],
            };
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('report.txt'));
    await tester.pumpAndSettle();
    final text = find.byType(SelectableText);
    await tester.ensureVisible(text);
    await tester.drag(text, const Offset(60, 0));
    await tester.pumpAndSettle();
    expect(find.text('Full preview'), findsOneWidget);
    await tester.tap(text);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Close preview'), findsOneWidget);
  });
  testWidgets('backup publishes only after verification', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: DocumentLibrary(
          lock: () {},
          request: (q) async {
            if (q['action'] == 'saveBackup') return 'C:/snap.mbb';
            if (q['action'] == 'backup') {
              calls++;
              expect(q['token'], 'sample');
              expect(q['value'], 'C:/snap.mbb');
              return true;
            }
            return {'docs': [], 'catalogs': [], 'token': 'sample'};
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Create encrypted backup'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.textContaining('Backup verified'), findsOneWidget);
  });
}
