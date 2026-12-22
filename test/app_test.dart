import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_briefcase/main.dart';

void main() {
  for (final width in [390.0, 1240.0]) {
    testWidgets('review and find a document at $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 850));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(const Briefcase());
      await tester.tap(find.text('Review'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('title')), 'January bill');
      await tester.tap(find.text('Approve & file'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('search')), 'lodz');
      await tester.pumpAndSettle();
      expect(find.text('January bill'), findsOneWidget);
      expect(find.text('Motor insurance 2026'), findsNothing);
      await tester.tap(find.text('January bill'));
      await tester.pumpAndSettle();
      expect(find.textContaining('184.50 PLN'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
