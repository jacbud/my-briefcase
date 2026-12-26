import 'dart:convert';
import 'package:my_briefcase/search.dart';
import 'dart:io';
import 'package:my_briefcase/vault_bridge.dart';

Future<void> main() async {
  final dir = Directory.systemTemp.createTempSync('briefcase-test');
  final path = '${dir.path}/test';
  Future<String> call(int op, [String password = '', String code = '']) =>
      vaultCall(op, path, password, code);
  void check(bool result) {
    if (!result) throw StateError('Vault bridge check failed');
  }

  try {
    final key = await call(1, 'sample password A');
    check(key.length == 64);
    check(await call(2, 'sample password A') == 'busy');
    check(await call(0) == 'ok');
    check(await call(2, 'incorrect') == 'invalid');
    check(await call(3, 'sample password B', key) == 'ok');
    check(await call(0) == 'ok');
    check(await call(2, 'sample password B') == 'ok');
    final source = File('${dir.path}/receipt.txt')
      ..writeAsStringSync('demo invoice');
    final lib = await documents({'action': 'start'});
    final token = lib['token'];
    final imported = await documents({
      'action': 'import',
      'token': token,
      'value': source.path,
    });
    final id = imported['docs'].single['id'];
    check(
      String.fromCharCodes(
            await documents({'action': 'preview', 'token': token, 'id': id}),
          ) ==
          'demo invoice',
    );
    final queue = TextQueue(documents, () {});
    queue.sync(imported['docs'], token);
    for (var i = 0; i < 200 && queue.active != null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    check(queue.text[id] == 'demo invoice');
    queue.dispose();
    final pdf = File('${dir.path}/test.pdf');
    var body = '%PDF-1.4\n';
    final offsets = <int>[];
    for (final item in [
      '<< /Type /Catalog /Pages 2 0 R >>',
      '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
      '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 400] /Resources << >> >>',
    ]) {
      offsets.add(body.length);
      body += '${offsets.length} 0 obj\n$item\nendobj\n';
    }
    final start = body.length;
    body += 'xref\n0 4\n0000000000 65535 f \n';
    for (final offset in offsets) {
      body += '${offset.toString().padLeft(10, "0")} 00000 n \n';
    }
    pdf.writeAsStringSync(
      '${body}trailer\n<< /Size 4 /Root 1 0 R >>\nstartxref\n$start\n%%EOF\n',
    );
    final updated = await documents({
      'action': 'import',
      'token': token,
      'value': pdf.path,
    });
    final page = await documents({
      'action': 'pdf',
      'token': token,
      'id': updated['docs'].first['id'],
    });
    check(page[0] == 1 && page.length > 100);
    final thumb = await documents({
      'action': 'thumbnail',
      'token': token,
      'id': updated['docs'].first['id'],
      'value': 'pdf',
    });
    check(thumb.length > 50 && thumb.length < page.length);
    final out = File('${dir.path}/copy.txt');
    await documents({
      'action': 'export',
      'token': token,
      'id': id,
      'value': out.path,
    });
    check(out.readAsStringSync() == 'demo invoice');
    check(await call(0) == 'ok');
    check(await call(2, 'sample password B') == 'ok');
    final reopened = await documents({'action': 'start'});
    check(
      await documents({
            'action': 'readText',
            'token': reopened['token'],
            'id': id,
          }) ==
          'demo invoice',
    );
    var rejected = false;
    try {
      await documents({'action': 'list', 'token': token});
    } catch (_) {
      rejected = true;
    }
    check(rejected);
    check(reopened['docs'].first['pending'] == true);
    final approved = await documents({
      'action': 'approve',
      'token': reopened['token'],
      'id': id,
      'value': jsonEncode({
        'catalog': '',
        'details': {
          'title': 'Reviewed electricity bill',
          'kind': 'Utilities',
          'tags': ['house'],
          'fields': {'Account': 'A-402'},
          'links': ['home'],
        },
        'templates': {
          'Utilities': {'Account': 'Text'},
        },
        'entities': {
          'home': {'name': 'Apartment', 'kind': 'Property', 'notes': ''},
        },
      }),
    });
    check(approved['docs'].last['pending'] != true);
    check(
      approved['docs'].last['details']['title'] == 'Reviewed electricity bill',
    );
    Future<dynamic> prefs(String action, String key, String value) => documents(
      {'action': action, 'id': key, 'value': value, 'token': reopened['token']},
    );
    await prefs('create', '', 'Household');
    await prefs('pin', '', 'Household');
    await prefs('favorite', id, '');
    await prefs(
      'saveSearch',
      'House bills',
      jsonEncode({'favorite': '1', 'tag': 'house'}),
    );
    check((await prefs('import', '', source.path))['duplicate']['id'] == id);
    await prefs(
      'reminder',
      id,
      jsonEncode({
        'date': '2028-03-10',
        'state': 'active',
        'offsets': [7, 0],
      }),
    );
    await prefs(
      'batch',
      '',
      jsonEncode({
        'ids': [id],
        'op': 'move',
        'catalog': 'Household',
      }),
    );
    await prefs(
      'configure',
      '',
      jsonEncode({
        'idle_minutes': 15,
        'lock_hidden': true,
        'days': 7,
        'keep': 5,
        'privacy': 'private',
        'folder': dir.path,
      }),
    );
    check(await prefs('runDue', '', '') == true);
    check(await prefs('runDue', '', '') == false);
    final photo = File(dir.path + '/photo.png')
      ..writeAsBytesSync(
        base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVQYV2NgAAIAAAUAAarVyFEAAAAASUVORK5CYII=',
        ),
      );
    final photoLib = await prefs('import', '', photo.path);
    final tiny = await prefs('thumbnail', photoLib['docs'].first['id'], 'png');
    check(tiny.length > 24 && tiny[0] == 137);
    final photoId = photoLib['docs'].first['id'];
    await prefs(
      'file',
      '',
      jsonEncode({
        photoId: {'before': '', 'after': 'Household'},
      }),
    );
    await prefs(
      'relate',
      id,
      jsonEncode({'from': id, 'to': photoId, 'kind': 'related'}),
    );
    final archive = '${dir.path}/snapshot.mbb';
    check(
      await documents({
            'action': 'backup',
            'token': reopened['token'],
            'value': archive,
          }) ==
          true,
    );
    check(await call(0) == 'ok');
    check(await call(2, 'sample password B') == 'ok');
    final opts = (await documents({'action': 'start'}))['settings'];
    check(opts['idle_minutes'] == 15 && opts['lock_hidden'] == true);
    check(await call(0) == 'ok');
    for (final recover in [false, true]) {
      final fresh = '${dir.path}/restored-$recover';
      final options = jsonEncode({'archive': archive, if (recover) 'key': key});
      check(
        await vaultCall(
              4,
              fresh,
              recover ? 'third sample password' : 'sample password B',
              options,
            ) ==
            'ok',
      );
      final copy = await documents({'action': 'start'});
      check(copy['docs'].last['details']['fields']['Account'] == 'A-402');
      check(copy['docs'].last['favorite'] == true);
      check(copy['settings']['days'] == 0);
      check(
        copy['settings']['idle_minutes'] == 0 &&
            copy['settings']['lock_hidden'] == false,
      );
      check(copy['docs'].last['reminder']['date'] == '2028-03-10');
      check(copy['docs'].last['catalog'] == 'Household');
      check(copy['relationships'].single['to'] == photoId);
      check(copy['docs'].first['catalog'] == 'Household');
      check(copy['pins'].single == 'Household');
      check(copy['searches']['House bills']['tag'] == 'house');
      check(copy['entities']['home']['name'] == 'Apartment');
      check(copy['templates']['Utilities']['Account'] == 'Text');
      final restored = File('${dir.path}/restored-$recover.pdf');
      await documents({
        'action': 'export',
        'token': copy['token'],
        'id': updated['docs'].first['id'],
        'value': restored.path,
      });
      check(
        base64Encode(restored.readAsBytesSync()) ==
            base64Encode(pdf.readAsBytesSync()),
      );
      check(await call(0) == 'ok');
    }
    print('Vault, document, review and backup bridge passed');
  } finally {
    await call(0);
    dir.deleteSync(recursive: true);
  }
}
