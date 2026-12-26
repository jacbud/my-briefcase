import 'dart:typed_data';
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
  final dll = _library();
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
DynamicLibrary _library() => DynamicLibrary.open(
  const bool.hasEnvironment('BRIEFCASE_TEST_DLL')
      ? const String.fromEnvironment('BRIEFCASE_TEST_DLL')
      : '${File(Platform.resolvedExecutable).parent.path}/briefcase_core.dll',
);

typedef _Documents =
    Pointer<Uint8> Function(Pointer<Uint8>, UintPtr, Pointer<UintPtr>);
typedef _Release = Void Function(Pointer<Uint8>, UintPtr);
Future<dynamic> documents(Map<String, dynamic> request) => Isolate.run(() {
  final dll = _library();
  final run = dll
      .lookupFunction<
        _Documents,
        Pointer<Uint8> Function(Pointer<Uint8>, int, Pointer<UintPtr>)
      >('briefcase_documents');
  final release = dll
      .lookupFunction<_Release, void Function(Pointer<Uint8>, int)>(
        'briefcase_free',
      );
  final bytes = utf8.encode(jsonEncode(request));
  final input = calloc<Uint8>(bytes.length);
  final len = calloc<UintPtr>();
  Pointer<Uint8> data = nullptr;
  try {
    input.asTypedList(bytes.length).setAll(0, bytes);
    data = run(input, bytes.length, len);
    if (data == nullptr) throw StateError('Document operation failed');
    final result = data.asTypedList(len.value);
    if (['preview', 'pdf', 'thumbnail'].contains(request['action']))
      return Uint8List.fromList(result);
    return jsonDecode(utf8.decode(result));
  } finally {
    if (data != nullptr) release(data, len.value);
    input.asTypedList(bytes.length).fillRange(0, bytes.length, 0);
    calloc.free(input);
    calloc.free(len);
  }
});
