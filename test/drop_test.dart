import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_briefcase/document_library.dart';

void main() {
  testWidgets(
    'Explorer drop reuses import, skips failures and rejects stale drops',
    (tester) async {
      const channel = MethodChannel('mybriefcase/files');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      Future<void> event(String method, [List<String>? files]) async {
        await messenger.handlePlatformMessage(
          channel.name,
          const StandardMethodCodec().encodeMethodCall(
            MethodCall(method, files),
          ),
          (_) {},
        );
        await tester.pumpAndSettle();
      }

      final imports = <String>[];
      final docs = <Map<String, dynamic>>[];
      await tester.pumpWidget(
        MaterialApp(
          home: DocumentLibrary(
            lock: () {},
            request: (q) async {
              if (q['action'] == 'pick') fail('The picker must not open');
              if (q['action'] == 'readText') return 'indexed';
              if (q['action'] == 'import') {
                expect(q['token'], 'active');
                imports.add(q['value']);
                if (q['value'] == 'C:/folder') throw StateError('Not a file');
                docs.add({
                  'id': q['value'],
                  'name': q['value'].split('/').last,
                  'trash': false,
                  'size': 1,
                  'catalog': '',
                  'pending': true,
                });
              }
              return {'docs': docs, 'catalogs': [], 'token': 'active'};
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await event('enter');
      expect(find.text('Drop files to import'), findsOneWidget);
      await event('leave');
      expect(find.text('Drop files to import'), findsNothing);
      await event('drop', ['C:/stale']);
      expect(imports, isEmpty);
      await event('enter');
      await event('drop', ['C:/Łódź.pdf', 'C:/folder', 'C:/bill.txt']);
      expect(imports.length, 3);
      expect(find.text('Łódź.pdf'), findsOneWidget);
      expect(find.textContaining('2 imported'), findsOneWidget);
      expect(find.textContaining('1 failed'), findsOneWidget);
      await event('enter');
      await tester.pumpWidget(const MaterialApp(home: Text('Locked')));
      await event('drop', ['C:/locked.pdf']);
      expect(imports.length, 3);
    },
  );
}
