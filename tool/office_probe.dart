import 'dart:io';
import 'package:my_briefcase/office.dart';
import 'package:my_briefcase/search.dart';
import 'package:my_briefcase/vault_bridge.dart';

// Pass a DOCX and an XLSX, each followed by an expected search term.
Future<void> main(List<String> args) async {
  if (args.length != 4) throw ArgumentError('Expected DOCX, term, XLSX, term');
  final temp = Directory.systemTemp.createTempSync('briefcase-office');
  final path = temp.path + '/vault';
  const password = 'sample office password';
  void check(bool valid) {
    if (!valid) throw StateError('Office bridge check failed');
  }

  try {
    check((await vaultCall(1, path, password, '')).length == 64);
    var library = await documents({'action': 'start'});
    final expected = <String, String>{};
    for (int i = 0; i < 4; i += 2) {
      final source = File(args[i]).absolute;
      library = await documents({
        'action': 'import',
        'token': library['token'],
        'value': source.path,
      });
      final doc = library['docs'].first;
      final id = doc['id'] as String;
      expected[id] = args[i + 1];
      final bytes = await documents({
        'action': 'preview',
        'token': library['token'],
        'id': id,
      });
      final parsed = await openOffice(bytes, doc['name']);
      check(matchText('', '', parsed.text, args[i + 1]) != null);
      print(
        'Preview passed with ' +
            parsed.blocks.length.toString() +
            ' blocks and ' +
            parsed.sheets.length.toString() +
            ' sheets',
      );
    }
    final queue = TextQueue(documents, () {});
    try {
      queue.sync(library['docs'], library['token']);
      for (var i = 0; i < 600 && queue.active != null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      check(queue.text.length == 2);
    } finally {
      queue.dispose();
    }
    check(await vaultCall(0, path, '', '') == 'ok');
    check(await vaultCall(2, path, password, '') == 'ok');
    library = await documents({'action': 'start'});
    for (final e in expected.entries) {
      final text = await documents({
        'action': 'readText',
        'token': library['token'],
        'id': e.key,
      });
      check(matchText('', '', text, e.value) != null);
    }
    print('Office import, preview and encrypted search after unlock passed');
  } finally {
    await vaultCall(0, path, '', '');
    temp.deleteSync(recursive: true);
  }
}
