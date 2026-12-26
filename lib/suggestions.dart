import 'search.dart';

const common = {'Issuer': 'Text', 'Reference': 'Text', 'Issue date': 'Date'};
const defaultTemplates = {
  'Generic': common,
  'Invoice': {...common, 'Due date': 'Date', 'Amount': 'Currency'},
  'Receipt': {...common, 'Amount': 'Currency'},
  'Insurance policy': {...common, 'Expiry date': 'Date', 'Premium': 'Currency'},
  'Contract': {...common, 'Start date': 'Date', 'Expiry date': 'Date'},
  'Warranty': {...common, 'Expiry date': 'Date', 'Product': 'Text'},
  'Certificate': {...common, 'Expiry date': 'Date'},
  'Identity document': {...common, 'Expiry date': 'Date'},
  'Medical document': {...common, 'Provider': 'Text'},
  'Bank statement': {...common, 'Balance': 'Currency'},
  'Tax document': {...common, 'Tax year': 'Number'},
};
const rules = {
  'Insurance policy':
      r'\b(insurance policy|policy number|polisa|ubezpieczenie)\b',
  'Bank statement':
      r'\b(bank statement|account statement|wyciag bankowy|wyciag z konta)\b',
  'Tax document': r'\b(tax return|pit[- ]?\d+|zeznanie podatkowe)\b',
  'Invoice': r'\b(invoice|faktura)\b',
  'Receipt': r'\b(receipt|paragon)\b',
  'Warranty': r'\b(warranty|gwarancja|karta gwarancyjna)\b',
  'Contract': r'\b(umowa|contract|agreement)\b',
  'Identity document': r'\b(passport|paszport|dowod osobisty|identity card)\b',
  'Medical document': r'\b(prescription|medical report|recepta|wyniki badan)\b',
  'Certificate': r'\b(certificate|certyfikat|zaswiadczenie)\b',
};
const folders = {
  'Invoice': ['finance', 'finanse', 'faktury', 'invoices', 'bills'],
  'Receipt': ['receipts', 'paragony', 'purchases', 'zakupy'],
  'Warranty': ['warranties', 'gwarancje'],
  'Contract': ['contracts', 'umowy'],
  'Tax document': ['tax', 'taxes', 'podatki'],
  'Medical document': ['health', 'zdrowie'],
  'Insurance policy': ['insurance', 'ubezpieczenia'],
  'Bank statement': ['banking', 'bank', 'finanse', 'finance'],
  'Identity document': ['personal', 'osobiste'],
};
typedef Suggestion = ({
  String title,
  String kind,
  String catalog,
  Map<String, String> fields,
  List<String> tags,
});
String? isoDate(String input) {
  final parts = input.split(RegExp(r'[./-]'));
  if (parts.length != 3) return null;
  final iso = parts.first.length == 4
      ? parts.join('-')
      : parts.reversed.join('-');
  final date = DateTime.tryParse(iso);
  return date != null && date.toIso8601String().startsWith(iso + 'T')
      ? iso
      : null;
}

Suggestion suggest(String filename, String content, List catalogs) {
  final raw = content.substring(0, content.length.clamp(0, 24000));
  final head = fold(
    raw.substring(0, raw.length.clamp(0, 1200)) +
        ' ' +
        filename.replaceAll('_', ' '),
  );
  var type = 'Generic', earliest = head.length;
  for (final rule in rules.entries) {
    final hit = RegExp(rule.value).firstMatch(head);
    if (hit != null && hit.start < earliest) {
      type = rule.key;
      earliest = hit.start;
    }
  }
  final fields = <String, String>{};
  final allowed = defaultTemplates[type]!;
  void put(String key, String? value) {
    if (value != null && value.isNotEmpty && allowed.containsKey(key))
      fields.putIfAbsent(key, () => value);
  }

  for (final line in raw.split('\n').take(150)) {
    final original = line.trim();
    final norm = fold(original);
    final issuer = RegExp(
      r'^(?:seller|issuer|insurer|supplier|sprzedawca|wystawca|ubezpieczyciel)(?:\s*[:\-]|\t)\s*(.{2,100})$',
    ).firstMatch(norm);
    if (issuer != null)
      put(
        'Issuer',
        original
            .substring(issuer.start + issuer[0]!.length - issuer[1]!.length)
            .trim(),
      );
    final ref = RegExp(
      r'^(?:(?:insurance )?policy|invoice|faktura(?: vat)?|polisa|umowa|contract|reference|numer faktury|nr faktury)\s*(?:number|no\.?|nr\.?|numer)?\s*[:#-]?\s*([a-z0-9][a-z0-9./_-]{1,60})\b',
    ).firstMatch(norm);
    if (ref != null && RegExp(r'\d').hasMatch(ref[1]!))
      put('Reference', original.substring(ref.end - ref[1]!.length, ref.end));
    final date = RegExp(
      r'\b(\d{4}-\d{2}-\d{2}|\d{2}[./-]\d{2}[./-]\d{4})\b',
    ).firstMatch(norm);
    if (date != null) {
      final value = isoDate(date[1]!);
      if (RegExp('due date|payment due|termin platnosci').hasMatch(norm)) {
        put('Due date', value);
      } else if (RegExp(
        'valid until|expires|expiry|wazn.*do|koniec ochrony',
      ).hasMatch(norm)) {
        put('Expiry date', value);
      } else if (RegExp(
        'issue date|date of issue|invoice date|data wystawienia',
      ).hasMatch(norm)) {
        put('Issue date', value);
      } else if (RegExp(
        'start date|valid from|data rozpoczecia',
      ).hasMatch(norm)) {
        put('Start date', value);
      }
    }
    final amount = RegExp(
      r'^(?:total(?: due)?|amount due|do zaplaty|razem|suma|premium|skladka|balance|saldo)\s*:?\s*([0-9 ]{1,20}[.,]\d{2})\s*(pln|zl|eur|usd|gbp)\b',
    ).firstMatch(norm);
    if (amount != null) {
      final currency = amount[2] == 'zl' ? 'PLN' : amount[2]!.toUpperCase();
      final value =
          amount[1]!.replaceAll(' ', '').replaceAll(',', '.') + ' ' + currency;
      put(
        type == 'Insurance policy'
            ? 'Premium'
            : type == 'Bank statement'
            ? 'Balance'
            : 'Amount',
        value,
      );
    }
  }
  final matches = catalogs
      .where((c) => folders[type]?.contains(fold(c)) ?? false)
      .toList();
  final tags = <String>{if (type != 'Generic') type};
  for (final word in [
    'electricity',
    'energia',
    'rent',
    'czynsz',
    'car',
    'pojazd',
    'internet',
    'leasing',
    'mortgage',
    'kredyt',
    'travel',
    'podroz',
  ]) {
    if (RegExp('\\b' + word + '\\b').hasMatch(head)) tags.add(word);
  }
  final title = type == 'Generic'
      ? filename
      : [
          type,
          fields['Reference'],
          fields['Issuer'],
        ].whereType<String>().join(' · ');
  return (
    title: title,
    kind: type,
    catalog: matches.length == 1 ? matches.first as String : '',
    fields: fields,
    tags: tags.toList(),
  );
}
