import 'search.dart';

final _label = RegExp(
  r'^(document title|title|tytul dokumentu|tytul|subject|temat|dotyczy|przedmiot umowy|description|opis uslugi|opis)(?: *[:–—-] *| *\t+|$)',
);
final _generic = RegExp(
  r'^(?:(?:tax |vat |sales )?invoice|faktura(?: vat)?|receipt|paragon|umowa|contract|agreement|polisa|insurance policy|certificate|certyfikat|warranty|gwarancja|bank statement|wyciag bankowy|report|raport|document|dokument|title|tytul)$',
);
final _heading = RegExp(
  r'\b(invoice|faktura|umowa|aneks|protokol|zaswiadczenie|potwierdzenie|decyzja|wniosek|raport|zestawienie|rozliczenie|polisa|gwarancja|wyciag|oswiadczenie|zawiadomienie|porozumienie|regulamin|agreement|contract|certificate|statement|report|warranty|confirmation|policy|receipt|summary|notice|budget|proposal|minutes)\b',
);
final _noise = RegExp(
  r'(^((page|strona|sheet|arkusz) *\d|confidential\b|poufne\b|original$|oryginal$|copy$|kopia$|dear |szanown|thank you|this |please |zawarta |niniejsz|(?:invoice |payment |issue |due )?date\b|data |termin |total\b|amount\b|account\b|bank account|numer konta|nr konta|adres\b|nip\b|regon\b|pesel\b|iban\b|swift\b|tel\b|phone\b|fax\b|seller\b|buyer\b|sprzedawca\b|nabywca\b|issuer\b|supplier\b|wystawca\b|reference\b|invoice (?:no\b|number)|nr faktury|numer faktury)|https?://|www\.|@|\d{9}|\b(?:ltd|llc|inc|sp\. z o\.o|s\.a)\.?$)',
);
final _space = RegExp(r'\s+');
final _letters = RegExp(r'[a-z]{3}');

bool _usable(String value) {
  final s = fold(value);
  return value.length <= 130 &&
      _letters.hasMatch(s) &&
      !_generic.hasMatch(s) &&
      !_noise.hasMatch(s) &&
      !RegExp(r'[;!?]$').hasMatch(s);
}

String proposeTitle(
  String filename,
  String raw,
  String kind,
  Map<String, String> fields, {
  String? wordHeading,
}) {
  final lines = raw
      .split(RegExp(r'[\r\n]+'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .take(100)
      .toList();
  String? subject, description, generic, best;
  var bestScore = 0;
  final reference = fields['Reference'];
  final issuer = fields['Issuer'];
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (line.length > 200) continue;
    final label = _label.firstMatch(fold(line));
    if (label != null) {
      var value = line.substring(label.end).trim();
      if (value.isEmpty && i + 1 < lines.length) value = lines[i + 1];
      value = value.split('\t').first.replaceAll(_space, ' ').trim();
      if (!_usable(value) || _label.hasMatch(fold(value))) continue;
      if (label[1]!.contains('title') || label[1]!.contains('tytul'))
        return value;
      if (['description', 'opis', 'opis uslugi'].contains(label[1])) {
        description ??= value;
      } else {
        subject ??= value;
      }
      continue;
    }
    if (i >= 18 || line.contains('\t')) continue;
    var value = line.replaceAll(_space, ' ');
    if (value.startsWith('#'))
      value = value.replaceFirst(RegExp(r'^#{1,6}\s+'), '');
    if (_generic.hasMatch(fold(value))) {
      generic ??= value;
      if (i + 1 >= lines.length ||
          !RegExp(r'^(o|na|za|dla|for|of|to)\s').hasMatch(fold(lines[i + 1])))
        continue;
      value += ' ' + lines[i + 1];
    }
    final norm = fold(value);
    if (!_usable(value) ||
        value.endsWith('.') ||
        (value.contains(':') && !_heading.hasMatch(norm.split(':').first)) ||
        norm == fold(issuer ?? '') ||
        value.split(' ').length > 14)
      continue;
    // A reference alone is better presented alongside the issuer below.
    if (reference != null &&
        norm.endsWith(fold(reference)) &&
        RegExp(
          r'^(invoice|faktura(?: vat)?|insurance policy|polisa|umowa|contract)\s*(?:(?:nr|no|number|numer)\.?\s*)?[:#-]?\s*$',
        ).hasMatch(norm.substring(0, norm.length - fold(reference).length)))
      continue;
    final words = value.split(' ');
    if (words.length < 2) continue;
    final titled = words
        .where((w) => RegExp(r'^[A-ZĄĆĘŁŃÓŚŹŻ]').hasMatch(w))
        .length;
    final score =
        (_heading.hasMatch(norm) ? 60 : 0) +
        (value == value.toUpperCase()
            ? 28
            : titled >= 2 && titled * 2 >= words.length
            ? 24
            : 0) -
        i;
    if (score > bestScore && score >= 20) {
      best = value;
      bestScore = score;
    }
  }
  if (wordHeading != null &&
      _usable(wordHeading) &&
      !_label.hasMatch(fold(wordHeading)))
    return wordHeading;
  if (subject != null && bestScore < 40) return subject;
  if (bestScore < 40 &&
      generic != null &&
      (description != null || reference != null || issuer != null))
    best = null;
  if (best != null) return best;
  final base = generic ?? (kind == 'Generic' ? null : kind);
  final parts = <String>[
    if (base != null) base,
    if (description != null) description,
    if (reference != null) reference,
    if (issuer != null) issuer,
    if (reference == null && fields['Issue date'] != null)
      fields['Issue date']!,
  ];
  if (parts.length < 2) return description ?? filename;
  while (parts.join(' · ').runes.length > 256) {
    parts.removeLast();
  }
  return parts.join(' · ');
}
