import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:archive/archive.dart' hide ZLibDecoder;
import 'package:xml/xml.dart';

typedef WordRun = ({
  String text,
  bool bold,
  bool italic,
  bool underline,
  Uint8List? image,
});
typedef Paragraph = ({List<WordRun> runs, bool heading});
typedef WordBlock = List<List<Paragraph>>;
typedef Sheet = ({String name, Map<int, Map<int, String>> rows, int columns});

class OfficeDocument {
  String? get heading {
    for (final block in blocks.take(12)) {
      if (block.length != 1) continue;
      for (final p in block.first) {
        if (!p.heading) continue;
        final value = p.runs.map((r) => r.text).join().trim();
        if (value.isNotEmpty) return value;
      }
    }
    return null;
  }

  final blocks = <WordBlock>[];
  final sheets = <Sheet>[];
  final _index = StringBuffer();
  int _remaining = 524288;
  bool truncated = false;
  String get text => _index.toString();
  void addText(String value) {
    if (value.isEmpty || truncated) return;
    final line = '$value\n';
    final bytes = utf8.encode(line);
    if (bytes.length > _remaining) {
      truncated = true;
      var end = _remaining;
      while (end > 0 && (bytes[end] & 192) == 128) {
        end--;
      }
      _index.write(utf8.decode(bytes.sublist(0, end)));
    } else {
      _index.write(line);
      _remaining -= bytes.length;
    }
  }
}

bool isOffice(String name) =>
    const {'docx', 'xlsx'}.contains(name.split('.').last.toLowerCase());

Future<OfficeDocument> openOffice(Uint8List data, String name) =>
    Isolate.run(() => parseOffice(data, name));

OfficeDocument parseOffice(Uint8List data, String name, {bool images = true}) {
  final package = _Package(data);
  final result = OfficeDocument();
  if (name.toLowerCase().endsWith('.docx')) {
    _word(package, result, images);
  } else if (name.toLowerCase().endsWith('.xlsx')) {
    _excel(package, result);
  } else {
    throw const FormatException('Unknown Office format');
  }
  return result;
}

Never _invalid() =>
    throw const FormatException('Unsupported or oversized Office file');

// Limit actual expanded bytes, even when the ZIP metadata is inaccurate.
class _LimitedSink implements Sink<List<int>> {
  final int limit;
  final bytes = BytesBuilder();
  _LimitedSink(this.limit);
  @override
  void add(List<int> chunk) {
    if (bytes.length + chunk.length > limit) _invalid();
    bytes.add(chunk);
  }

  @override
  void close() {}
}

class _Package {
  final files = <String, ZipFileHeader>{};
  int budget = 32 * 1024 * 1024;
  _Package(Uint8List data) {
    final directory = ZipDirectory.read(InputStream(data));
    if (directory.fileHeaders.length > 4096) _invalid();
    for (final h in directory.fileHeaders) {
      if (files.containsKey(h.filename)) _invalid();
      files[h.filename] = h;
    }
  }
  Uint8List read(String path, int max) {
    final h = files[path] ?? _invalid();
    final f = h.file!;
    final size = h.uncompressedSize!;
    if (size < 0 || size > max || size > budget || f.flags & 1 != 0) _invalid();
    budget -= size;
    final raw = f.rawContent!.toUint8List();
    Uint8List data;
    if (f.compressionMethod == 8) {
      final sink = _LimitedSink(size);
      final decoder = ZLibDecoder(raw: true).startChunkedConversion(sink);
      for (var i = 0; i < raw.length; i += 4096) {
        decoder.addSlice(raw, i, (i + 4096).clamp(0, raw.length), false);
      }
      decoder.close();
      data = sink.bytes.takeBytes();
    } else if (f.compressionMethod == 0) {
      data = raw;
    } else {
      _invalid();
    }
    if (data.length != size || getCrc32(data) != h.crc32) _invalid();
    return data;
  }

  XmlElement xml(String path) {
    final source = utf8.decode(read(path, 12 * 1024 * 1024));
    if (source.contains('<!DOCTYPE') ||
        source.contains('<!ENTITY') ||
        '<'.allMatches(source).length > 600000)
      _invalid();
    return XmlDocument.parse(source).rootElement;
  }

  Map<String, String> links(String part) {
    final base = Uri.parse(part);
    final path = base.resolve('_rels/' + base.pathSegments.last + '.rels').path;
    if (!files.containsKey(path)) return {};
    final result = <String, String>{};
    for (final rel in xml(path).childrenNamed('Relationship')) {
      if (rel.attr('TargetMode') == 'External') continue;
      final uri = base.resolve(rel.attr('Target'));
      if (uri.hasScheme || uri.hasAuthority) continue;
      result[rel.attr('Id')] = uri.pathSegments.join('/');
    }
    return result;
  }
}

extension on XmlElement {
  String attr(String key) =>
      attributes.where((a) => a.name.local == key).firstOrNull?.value ?? '';
  Iterable<XmlElement> childrenNamed(String tag) =>
      childElements.where((e) => e.name.local == tag);
  XmlElement? child(String tag) => childrenNamed(tag).firstOrNull;
  Iterable<XmlElement> all(String tag) =>
      descendants.whereType<XmlElement>().where((e) => e.name.local == tag);
  bool flag(String tag) {
    final node = child(tag);
    return node != null &&
        !['0', 'false', 'off', 'none'].contains(node.attr('val'));
  }
}

void _word(_Package p, OfficeDocument doc, bool images) {
  const part = 'word/document.xml';
  final body = p.xml(part).child('body') ?? _invalid();
  final links = p.links(part);
  final media = <String, Uint8List>{};
  Paragraph paragraph(XmlElement node) {
    final runs = <WordRun>[];
    final style =
        node.child('pPr')?.child('pStyle')?.attr('val').toLowerCase() ?? '';
    final line = StringBuffer();
    for (final r in node.all('r')) {
      final props = r.child('rPr');
      for (final item in r.childElements) {
        final value = switch (item.name.local) {
          't' => item.innerText,
          'tab' => '\t',
          'br' || 'cr' => '\n',
          _ => '',
        };
        if (value.isNotEmpty) {
          line.write(value);
          runs.add((
            text: value,
            bold: props?.flag('b') ?? false,
            italic: props?.flag('i') ?? false,
            underline: props?.flag('u') ?? false,
            image: null,
          ));
        }
        if (images && item.name.local == 'drawing') {
          for (final blip in item.all('blip')) {
            final path = links[blip.attr('embed')];
            if (path == null ||
                !path.startsWith('word/media/') ||
                !p.files.containsKey(path) ||
                !RegExp(
                  r'\.(png|jpe?g|webp|gif)$',
                  caseSensitive: false,
                ).hasMatch(path))
              continue;
            if (p.files[path]!.uncompressedSize! > 8 * 1024 * 1024 ||
                p.files[path]!.uncompressedSize! > p.budget)
              continue;
            final image = media.putIfAbsent(
              path,
              () => p.read(path, 8 * 1024 * 1024),
            );
            runs.add((
              text: '',
              bold: false,
              italic: false,
              underline: false,
              image: image,
            ));
          }
        }
      }
    }
    doc.addText(line.toString());
    return (
      runs: runs,
      heading: style.startsWith('heading') || style == 'title',
    );
  }

  for (final block in body.childElements) {
    if (block.name.local == 'p') {
      doc.blocks.add([
        [paragraph(block)],
      ]);
    } else if (block.name.local == 'tbl') {
      for (final row in block.childrenNamed('tr')) {
        final cells = [
          for (final c in row.childrenNamed('tc'))
            c.all('p').map(paragraph).toList(),
        ];
        if (cells.isNotEmpty) doc.blocks.add(cells);
      }
    } else {
      for (final node in block.all('p')) {
        doc.blocks.add([
          [paragraph(node)],
        ]);
      }
    }
  }
}

int _column(String reference) {
  var n = 0;
  for (final c in reference.codeUnits) {
    if (c < 65 || c > 90) break;
    n = n * 26 + c - 64;
    if (n > 16384) _invalid();
  }
  return n;
}

String columnName(int n) {
  var label = '';
  while (n > 0) {
    n--;
    label = String.fromCharCode(65 + n % 26) + label;
    n = n ~/ 26;
  }
  return label;
}

void _excel(_Package p, OfficeDocument doc) {
  const part = 'xl/workbook.xml';
  final book = p.xml(part);
  final links = p.links(part);
  final shared = <String>[];
  String rich(XmlElement node) => node.all('t').map((e) => e.innerText).join();
  if (p.files.containsKey('xl/sharedStrings.xml')) {
    shared.addAll(p.xml('xl/sharedStrings.xml').childrenNamed('si').map(rich));
  }
  final dateStyles = <int>{};
  if (p.files.containsKey('xl/styles.xml')) {
    final styles = p.xml('xl/styles.xml');
    final formats = {
      for (final f in styles.all('numFmt'))
        f.attr('numFmtId'): f.attr('formatCode'),
    };
    final xfs = styles.child('cellXfs')?.childrenNamed('xf').toList() ?? [];
    for (var i = 0; i < xfs.length; i++) {
      final id = xfs[i].attr('numFmtId');
      if (const {'14', '15', '16', '17', '22'}.contains(id) ||
          RegExp(r'yy|dd', caseSensitive: false).hasMatch(formats[id] ?? ''))
        dateStyles.add(i);
    }
  }
  final mac = [
    '1',
    'true',
  ].contains(book.child('workbookPr')?.attr('date1904'));
  var count = 0, characters = 0;
  for (final sheet in book.all('sheet')) {
    final path = links[sheet.attr('id')];
    if (path == null || !path.startsWith('xl/worksheets/')) continue;
    final name = sheet.attr('name');
    doc.addText(name);
    final rows = <int, Map<int, String>>{};
    int columns = 1, rowNumber = 0;
    for (final row
        in p.xml(path).child('sheetData')?.childrenNamed('row') ??
            <XmlElement>[]) {
      rowNumber = int.tryParse(row.attr('r')) ?? rowNumber + 1;
      final cells = <int, String>{};
      var column = 0;
      for (final cell in row.childrenNamed('c')) {
        final ref = _column(cell.attr('r'));
        column = ref == 0 ? column + 1 : ref;
        final raw = cell.child('v')?.innerText ?? '';
        final type = cell.attr('t');
        var value = switch (type) {
          's' => shared[int.parse(raw)],
          'inlineStr' => rich(cell),
          'b' => raw == '1' ? 'TRUE' : 'FALSE',
          _ => raw,
        };
        if (value.isEmpty && cell.child('f') != null)
          value = '=' + cell.child('f')!.innerText;
        if (value.isEmpty) continue;
        if ((type == '' || type == 'n') &&
            dateStyles.contains(int.tryParse(cell.attr('s')) ?? 0)) {
          final serial = double.tryParse(raw);
          if (serial != null && serial >= 0 && serial < 2957000) {
            final base = mac
                ? DateTime.utc(1904)
                : DateTime.utc(1899, 12, serial < 60 ? 31 : 30);
            final date = base.add(Duration(seconds: (serial * 86400).round()));
            value = date
                .toIso8601String()
                .substring(0, serial % 1 == 0 ? 10 : 19)
                .replaceFirst('T', ' ');
          }
        }
        characters += value.length;
        if (++count > 100000 || characters > 8000000 || column > 16384)
          _invalid();
        cells[column] = value;
        if (column > columns) columns = column;
      }
      if (cells.isNotEmpty) {
        rows[rowNumber] = cells;
        doc.addText(cells.values.join('\t'));
      }
    }
    doc.sheets.add((name: name, rows: rows, columns: columns));
  }
  if (doc.sheets.isEmpty) _invalid();
}
