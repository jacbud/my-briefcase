import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_briefcase/office.dart';
import 'package:my_briefcase/office_view.dart';
import 'package:my_briefcase/search.dart';
import 'package:my_briefcase/suggestions.dart';

Uint8List package(Map<String, String> parts) {
  final a = Archive();
  for (final e in parts.entries) {
    final data = utf8.encode(e.value);
    a.addFile(ArchiveFile(e.key, data.length, data));
  }
  return Uint8List.fromList(ZipEncoder().encode(a)!);
}

final word = package({
  'word/document.xml':
      '''<w:document xmlns:w="word" xmlns:r="rel" xmlns:a="shape"><w:body>
 <w:p><w:pPr><w:pStyle w:val="Heading1"/></w:pPr><w:r><w:rPr><w:b/></w:rPr><w:t>Faktura </w:t></w:r><w:r><w:t>Łódź</w:t></w:r></w:p>
 <w:tbl><w:tr><w:tc><w:p><w:r><w:t>Issuer: Example</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>42 PLN</w:t></w:r></w:p></w:tc></w:tr></w:tbl>
 <w:p><w:r><w:drawing><a:blip r:embed="photo"/><a:blip r:embed="external"/></w:drawing></w:r></w:p>
 </w:body></w:document>''',
  'word/_rels/document.xml.rels':
      '<Relationships><Relationship Id="photo" Target="media/a.png"/><Relationship Id="external" TargetMode="External" Target="https://invalid.example/a.png"/></Relationships>',
  'word/media/a.png': 'image',
});
final book = package({
  'xl/workbook.xml':
      '<workbook xmlns:r="rel"><sheets><sheet name="Bills" r:id="idA"/><sheet name="Other" r:id="idB"/></sheets></workbook>',
  'xl/_rels/workbook.xml.rels':
      '<Relationships><Relationship Id="idA" Target="/xl/worksheets/first.xml"/><Relationship Id="idB" Target="worksheets/last.xml"/></Relationships>',
  'xl/sharedStrings.xml':
      '<sst><si><r><t>Insur</t></r><r><t>ance policy</t></r></si></sst>',
  'xl/styles.xml':
      '<styleSheet><cellXfs><xf numFmtId="0"/><xf numFmtId="14"/></cellXfs></styleSheet>',
  'xl/worksheets/first.xml':
      '<worksheet><sheetData><row r="7"><c r="A7" t="s"><v>0</v></c><c r="C7"><f>40+2</f><v>42</v></c><c r="AA7" s="1"><v>45292</v></c></row></sheetData></worksheet>',
  'xl/worksheets/last.xml':
      '<worksheet><sheetData><row r="2"><c r="A2" t="inlineStr"><is><t>Budget</t></is></c><c r="B2"><f>SUM(A1:A2)</f></c></row></sheetData></worksheet>',
});
void main() {
  test(
    'Word formatting, image relationships, classification and table order',
    () async {
      final doc = await openOffice(word, 'test.DOCX');
      expect(doc.blocks.first.single.single.heading, isTrue);
      expect(doc.blocks.first.single.single.runs.first.bold, isTrue);
      expect(doc.blocks[1].length, 2);
      expect(
        doc.blocks.last.single.single.runs.single.image,
        utf8.encode('image'),
      );
      expect(doc.text, 'Faktura Łódź\nIssuer: Example\n42 PLN\n');
      expect(matchText('', '', doc.text, 'lodz'), isNotNull);
      final proposal = suggest('test.docx', doc.text, []);
      expect(proposal.kind, 'Invoice');
      expect(proposal.fields['Issuer'], 'Example');
    },
  );
  test('Workbook sheet order, sparse cells, dates and cached values', () {
    final doc = parseOffice(book, 'file.xlsx');
    expect(doc.sheets.first.rows[7], {
      1: 'Insurance policy',
      3: '42',
      27: '2024-01-01',
    });
    expect(columnName(27), 'AA');
    expect(
      suggest('file.xlsx', 'Invoice\nIssuer\tNorthstar', []).fields['Issuer'],
      'Northstar',
    );
    expect(doc.text, contains('Budget\t=SUM(A1:A2)'));
    expect(suggest('file.xlsx', doc.text, []).kind, 'Insurance policy');
  });
  test('Office queue sends only extracted text to the vault cache', () async {
    final cached = <String, String>{};
    final queue = TextQueue((q) async {
      switch (q['action']) {
        case 'readText':
          throw StateError('missing');
        case 'preview':
          return q['id'] == '1' ? word : book;
        case 'cacheText':
          cached[q['id']] = q['value'];
          return true;
        default:
          fail('Unexpected action');
      }
    }, () {});
    addTearDown(queue.dispose);
    queue.sync([
      {'id': '1', 'name': 'a.docx', 'trash': false},
      {'id': '2', 'name': 'b.xlsx', 'trash': false},
    ], 'token');
    while (queue.active != null) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(cached['1'], contains('42 PLN'));
    expect(cached['2'], contains('Budget'));
  });
  test('Invalid or unsafe documents fail gracefully', () {
    expect(() => parseOffice(Uint8List(20), 'test.xlsx'), throwsA(anything));
    expect(
      () => parseOffice(
        package({'word/document.xml': '<!DOCTYPE a><a/>'}),
        'file.docx',
      ),
      throwsFormatException,
    );
  });
  testWidgets('Word preview displays heading and table at narrow width', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(390, 640));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        home: OfficeView(
          document: parseOffice(word, 'bill.docx', images: false),
          title: 'bill.docx',
          lock: () {},
          full: true,
        ),
      ),
    );
    expect(find.byType(Table), findsOneWidget);
    expect(find.text('42 PLN', findRichText: true), findsOneWidget);
    await t.tap(find.byTooltip('Zoom in'));
    await t.pumpAndSettle();
    expect(find.text('125%'), findsOneWidget);
  });
  testWidgets('Switch sheets, inspect a cell and zoom on narrow screens', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(390, 640));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        home: OfficeView(
          document: parseOffice(book, 'book.xlsx'),
          title: 'book.xlsx',
          lock: () {},
          full: true,
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Insurance policy'), findsOneWidget);
    await t.tap(find.text('Other'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Zoom in'));
    await t.pumpAndSettle();
    expect(find.text('125%'), findsOneWidget);
    await t.tap(find.text('Budget'));
    await t.pumpAndSettle();
    expect(find.text('A2'), findsOneWidget);
  });
}
