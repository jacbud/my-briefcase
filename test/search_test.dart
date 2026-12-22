import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_briefcase/document_library.dart';

void main() {
  testWidgets(
    'accent insensitive content, filename priority and trash isolation',
    (tester) async {
      final docs = [
        for (final n in ['paper.pdf', 'lodz.txt', 'hidden.txt'])
          {
            'id': n,
            'name': n,
            'catalog': '',
            'size': 1,
            'trash': n == 'hidden.txt',
          },
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: DocumentLibrary(
            lock: () {},
            request: (q) async {
              if (q['action'] == 'readText') {
                expect(q['id'], isNot('hidden.txt'));
                return q['id'] == 'paper.pdf'
                    ? 'Faktura Łódź • electricity invoice'
                    : 'Other text';
              }
              return {'docs': docs, 'catalogs': [], 'token': 'sample'};
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'lodz');
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('lodz.txt')).dy,
        lessThan(tester.getTopLeft(find.text('paper.pdf')).dy),
      );
      expect(find.text('hidden.txt'), findsNothing);
      await tester.enterText(find.byType(TextField).first, 'faktura invoce');
      await tester.pumpAndSettle();
      expect(find.text('paper.pdf'), findsOneWidget);
      expect(find.text('lodz.txt'), findsNothing);
      expect(
        find.textContaining('electricity', findRichText: true),
        findsOneWidget,
      );
    },
  );
}
