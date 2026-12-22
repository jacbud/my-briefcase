import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_briefcase/document_library.dart';

void main() {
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
}
