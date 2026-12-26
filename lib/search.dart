import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'office.dart';

typedef Request = Future<dynamic> Function(Map<String, dynamic>);

/// Index one file at a time and discard late results after lock.
class TextQueue {
  TextQueue(this.request, this.notify);
  final Request request;
  final void Function() notify;
  final text = <String, String>{};
  final failures = <String>{};
  final pending = <String, String>{};
  String? active;
  bool closed = false;
  Process? worker;
  String token = '';
  static bool supports(String name) =>
      isOffice(name) ||
      const {
        'txt',
        'csv',
        'pdf',
        'jpg',
        'jpeg',
        'png',
        'tif',
        'tiff',
        'bmp',
        'webp',
      }.contains(name.split('.').last.toLowerCase());

  void sync(List docs, String session) {
    if (closed) return;
    token = session;
    final live = {
      for (final d in docs)
        if (d['trash'] == false && supports(d['name']))
          d['id'] as String: d['name'] as String,
    };
    pending.removeWhere((k, v) => !live.containsKey(k));
    text.removeWhere((k, v) => !live.containsKey(k));
    failures.removeWhere((k) => !live.containsKey(k));
    for (final entry in live.entries) {
      if (!text.containsKey(entry.key) &&
          !failures.contains(entry.key) &&
          active != entry.key)
        pending[entry.key] = entry.value;
    }
    if (active == null) unawaited(drain());
  }

  void dispose() {
    closed = true;
    worker?.kill();
    pending.clear();
    text.clear();
    failures.clear();
  }

  Future<dynamic> call(String action, String id, [String value = '']) =>
      request({'action': action, 'id': id, 'token': token, 'value': value});
  Future<String> extract(String id, String name) async {
    final Uint8List data = await call('preview', id);
    if (closed) throw StateError('Locked');
    if (isOffice(name)) {
      final result = await Isolate.run(
        () => parseOffice(data, name, images: false).text,
      );
      if (closed) throw StateError('Locked');
      await call('cacheText', id, result);
      return result;
    }
    final dir = File(
      const bool.hasEnvironment('BRIEFCASE_TEST_DLL')
          ? const String.fromEnvironment('BRIEFCASE_TEST_DLL')
          : Platform.resolvedExecutable,
    ).parent.path;
    final process = await Process.start('$dir/ocr/extract.exe', [
      name.split('.').last.toLowerCase(),
    ], workingDirectory: '$dir/ocr');
    worker = process;
    if (closed) {
      process.kill();
      throw StateError('Locked');
    }
    final timeout = Timer(const Duration(minutes: 2), () => process.kill());
    try {
      final output = process.stdout.transform(utf8.decoder).join();
      unawaited(process.stderr.drain<void>());
      try {
        process.stdin.add(data);
        await process.stdin.close();
      } on IOException {
        process.kill();
      }
      final result = await output;
      if (await process.exitCode != 0 || closed)
        throw StateError('Extraction failed');
      await call('cacheText', id, result);
      return result;
    } finally {
      timeout.cancel();
      worker = null;
      process.kill();
    }
  }

  Future<void> drain() async {
    while (!closed && pending.isNotEmpty) {
      final id = pending.keys.first;
      final name = pending.remove(id)!;
      active = id;
      try {
        String? cached;
        try {
          cached = await call('readText', id) as String;
        } on StateError {
          cached = null;
        }
        if (closed) return;
        final result = cached ?? await extract(id, name);
        if (!closed) text[id] = result;
      } catch (_) {
        if (!closed) failures.add(id);
      }
      active = null;
      if (!closed) notify();
    }
  }
}

String fold(String input) {
  const polish = 'ąćęłńóśźż';
  return input.toLowerCase().replaceAllMapped(
    RegExp('[ąćęłńóśźż]'),
    (m) => 'acelnoszz'[polish.indexOf(m[0]!)],
  );
}

bool oneEdit(String a, String b) {
  if ((a.length - b.length).abs() > 1) return false;
  var i = 0, j = 0, changes = 0;
  while (i < a.length && j < b.length) {
    if (a[i] == b[j]) {
      i++;
      j++;
      continue;
    }
    if (++changes > 1) return false;
    if (a.length >= b.length) i++;
    if (b.length >= a.length) j++;
  }
  return changes + a.length - i + b.length - j <= 1;
}

class MatchInfo {
  const MatchInfo(this.score, this.start, this.length);
  final int score, start, length;
}

MatchInfo? matchText(String name, String catalog, String text, String query) {
  if (query.isEmpty) return const MatchInfo(0, -1, 0);
  final title = fold(name);
  late final folder = fold(catalog), body = fold(text);
  var score = 0, start = -1, length = 0;
  for (final term in fold(query).split(RegExp(r'\s+'))) {
    if (title.contains(term)) {
      score += title.startsWith(term) ? 12 : 10;
      continue;
    }
    if (folder.contains(term)) {
      score += 6;
      continue;
    }
    var pos = body.indexOf(term), size = term.length;
    if (pos < 0 &&
        term.length >= 5 &&
        term.length <= 40 &&
        RegExp(r'^[a-z]+$').hasMatch(term)) {
      for (final word in RegExp(r'[a-z]+').allMatches(body)) {
        if (oneEdit(term, word[0]!)) {
          pos = word.start;
          size = word.end - word.start;
          break;
        }
      }
    } else {
      score += 2;
    }
    if (pos < 0) return null;
    if (start < 0) {
      start = pos;
      length = size;
    }
    score++;
  }
  return MatchInfo(score, start, length);
}
