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
    print('Vault bridge passed');
  } finally {
    await call(0);
    dir.deleteSync(recursive: true);
  }
}
