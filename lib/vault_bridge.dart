import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'package:ffi/ffi.dart';

typedef _Native =
    Int32 Function(Uint32, Pointer<Uint8>, UintPtr, Pointer<Uint8>);
typedef _Call = int Function(int, Pointer<Uint8>, int, Pointer<Uint8>);

Future<String> vaultCall(
  int op,
  String path,
  String password,
  String recovery,
) => Isolate.run(() {
  if ([path, password, recovery].any((s) => s.contains('\x00'))) return 'error';
  final dll = DynamicLibrary.open(
    const bool.hasEnvironment('BRIEFCASE_TEST_DLL')
        ? const String.fromEnvironment('BRIEFCASE_TEST_DLL')
        : '${File(Platform.resolvedExecutable).parent.path}/briefcase_core.dll',
  );
  final call = dll.lookupFunction<_Native, _Call>('briefcase_session');
  final bytes = utf8.encode('$path\x00$password\x00$recovery');
  final data = calloc<Uint8>(bytes.length);
  final code = calloc<Uint8>(64);
  try {
    data.asTypedList(bytes.length).setAll(0, bytes);
    final status = call(op, data, bytes.length, code);
    if (status == 0 && op == 1) return ascii.decode(code.asTypedList(64));
    return ['ok', 'invalid', 'busy', 'missing', 'error'][status];
  } finally {
    bytes.fillRange(0, bytes.length, 0);
    data.asTypedList(bytes.length).fillRange(0, bytes.length, 0);
    code.asTypedList(64).fillRange(0, 64, 0);
    calloc.free(data);
    calloc.free(code);
  }
});
