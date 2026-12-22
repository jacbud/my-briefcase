import 'dart:ffi';
import 'dart:io';

void main(List<String> args) {
  final library = DynamicLibrary.open(File(args.single).absolute.path);
  final version = library.lookupFunction<Uint32 Function(), int Function()>(
    'briefcase_abi_version',
  )();
  if (version != 1) throw StateError('Unexpected ABI version $version');
  stdout.writeln('MyBriefcase ABI $version');
}
