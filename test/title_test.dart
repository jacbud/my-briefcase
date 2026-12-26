import 'package:flutter_test/flutter_test.dart';
import 'package:my_briefcase/suggestions.dart';

void main() {
  test('Word heading and subject win over a prominent letterhead', () {
    expect(
      suggest(
        'file.docx',
        'NORTHSTAR GROUP\nEquipment upgrades',
        [],
        wordHeading: 'Equipment upgrades',
      ).title,
      'Equipment upgrades',
    );
    expect(
      suggest(
        'file.pdf',
        'NORTHSTAR GROUP\nSubject: Renewal of broadband services',
        [],
      ).title,
      'Renewal of broadband services',
    );
    expect(
      suggest(
        'scan.pdf',
        'Invoice\nACME ENERGY\nIssuer: Acme Energy\nInvoice number AB-123',
        [],
      ).title,
      'Invoice · AB-123 · Acme Energy',
    );
  });
  String title(String text) => suggest('scan.pdf', text, []).title;
  test('explicit document titles outrank letterheads, fields and type', () {
    expect(
      title(
        'NORTHSTAR LTD\nInvoice\nDocument title: Solar installation — Phase 2\nTotal: 125.00 USD',
      ),
      'Solar installation — Phase 2',
    );
    expect(
      title(
        'Strona 1 z 2\nTytuł dokumentu:\nProtokół odbioru mieszkania nr 7\nWystawca: ABC',
      ),
      'Protokół odbioru mieszkania nr 7',
    );
    expect(
      title('Sheet1\nTitle\tAnnual maintenance budget'),
      'Annual maintenance budget',
    );
  });
  test('descriptive headings survive Polish OCR, mixed case and letterheads', () {
    expect(
      title(
        'ENERGIA S.A.\nwww.example.pl\nFAKTURA ZA ENERGIĘ ELEKTRYCZNĄ\nTermin płatności: 10.02.2026',
      ),
      'FAKTURA ZA ENERGIĘ ELEKTRYCZNĄ',
    );
    expect(
      title(
        'CONFIDENTIAL\nResidential Tenancy Agreement\nThis agreement is made between the following parties.',
      ),
      'Residential Tenancy Agreement',
    );
    expect(
      title(
        'UMOWA\no świadczenie usług internetowych\nZawarta dnia 2026-03-01',
      ),
      'UMOWA o świadczenie usług internetowych',
    );
    expect(
      title('Quarterly Operations Review\nWe discussed staffing.'),
      'Quarterly Operations Review',
    );
  });
  test(
    'generic invoice gains identifying details without copying payment data',
    () {
      expect(
        title(
          'Invoice\nInvoice No: A-91\nSupplier: Example Ltd\nDue date: 2026-04-04',
        ),
        'Invoice · A-91 · Example Ltd',
      );
      expect(
        title(
          'Faktura VAT\nSprzedawca: Łódź Power\nData wystawienia: 12.02.2026',
        ),
        'Faktura VAT · Łódź Power · 2026-02-12',
      );
      expect(
        title('Invoice\nDescription: Kitchen renovation\nIBAN: PL123456789'),
        'Invoice · Kitchen renovation',
      );
      expect(
        title(
          'Page 1 of 3\nwww.example.org\nIBAN: 123456789\nThank you for your business.',
        ),
        'scan.pdf',
      );
      expect(title('Invoice\nAccount number: 123456789'), 'scan.pdf');
    },
  );
}
