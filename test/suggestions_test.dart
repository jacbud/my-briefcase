import 'package:flutter_test/flutter_test.dart';
import 'package:my_briefcase/suggestions.dart';

void main() {
  test('Polish invoice fields and matching catalog', () {
    final s = suggest(
      'scan.pdf',
      'Faktura VAT nr FV/12/2026\nSprzedawca: Energia Łódź\nData wystawienia: 12.02.2026\nDo zapłaty: 1 234,56 PLN\nTermin płatności: 28.02.2026',
      ['Finanse'],
    );
    expect(s.kind, 'Invoice');
    expect(s.catalog, 'Finanse');
    expect(s.title, contains('FV/12/2026'));
    expect(s.fields['Issuer'], 'Energia Łódź');
    expect(s.fields['Issue date'], '2026-02-12');
    expect(s.fields['Due date'], '2026-02-28');
    expect(s.fields['Amount'], '1234.56 PLN');
  });
  test('English policy and invalid dates', () {
    final s = suggest(
      'scan.pdf',
      'Insurance policy number AX-229\nInsurer: Example Ltd\nValid until: 2027-02-29',
      [],
    );
    expect(s.kind, 'Insurance policy');
    expect(s.fields['Reference'], 'AX-229');
    expect(s.fields.containsKey('Expiry date'), false);
    expect(s.catalog, '');
  });
  test('plain text stays generic', () {
    final s = suggest('notes.txt', 'We should talk about this soon.', []);
    expect(s.kind, 'Generic');
    expect(s.title, 'notes.txt');
    expect(s.fields, isEmpty);
  });
}
