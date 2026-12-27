import 'appearance.dart';
import 'dart:isolate';
import 'search.dart';
import 'suggestions.dart';

String normalized(String s) =>
    fold(s).replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ').trim();

String issuerOf(Map doc) =>
    doc['details']?['fields']?['Issuer']?.toString().trim() ?? '';

typedef FilingHint = ({
  String catalog,
  String reason,
  String issuer,
  String? entity,
});
FilingHint learnFiling(
  Suggestion hint,
  String filename,
  String text,
  List docs,
  List catalogs,
  Map entities,
) {
  final history = docs.where(
    (d) => d['trash'] != true && d['pending'] != true && d['details'] != null,
  );
  final issuers = <String, String>{};
  for (final d in history) {
    final name = issuerOf(d);
    if (name.isNotEmpty) issuers[normalized(name)] = name;
  }
  var issuer = hint.fields['Issuer'] ?? '';
  if (issuer.isEmpty) {
    final lines = text.split('\n').take(14).map(normalized).toSet();
    final found = issuers.keys
        .where((s) => s.length >= 4 && lines.contains(s))
        .toList();
    if (found.length == 1) issuer = issuers[found.single]!;
  }
  final key = normalized(issuer);
  final ids = entities.keys
      .where((id) => key.isNotEmpty && normalized(entities[id]['name']) == key)
      .toList();
  final words = normalized(
    filename + ' ' + text.substring(0, text.length.clamp(0, 2000)),
  ).split(' ').toSet();
  final votes = <String, int>{};
  final reasons = <String, Set<String>>{};
  for (final d in history) {
    final folder = d['catalog'] as String;
    if (folder.isEmpty || !catalogs.contains(folder)) continue;
    final info = d['details'];
    final same = key.isNotEmpty && normalized(issuerOf(d)) == key;
    final type = hint.kind != 'Generic' && hint.kind == info['kind'];
    final terms =
        normalized([d['name'], info['title'], ...?info['tags']].join(' '))
            .split(' ')
            .where(
              (s) =>
                  s.length >= 4 &&
                  !RegExp(r'\d').hasMatch(s) &&
                  !const {
                    'docx',
                    'xlsx',
                    'scan',
                    'invoice',
                    'faktura',
                    'document',
                    'receipt',
                    'contract',
                    'generic',
                  }.contains(s),
            )
            .toSet()
            .intersection(words);
    if (!same && !type && terms.isEmpty) continue;
    final score = (same ? 8 : 0) + (type ? 2 : 0) + terms.length.clamp(0, 3);
    votes[folder] = (votes[folder] ?? 0) + score;
    reasons.putIfAbsent(folder, () => {}).addAll({
      if (same) tr('same issuer'),
      if (type) tr('same type'),
      if (terms.isNotEmpty) tr('shared keywords'),
    });
  }
  var folder = hint.catalog,
      reason = folder.isEmpty
          ? ''
          : tr('Catalog name matches ') + kindLabel(hint.kind);
  final ranked = votes.keys.toList()
    ..sort((a, b) => votes[b]!.compareTo(votes[a]!));
  if (ranked.isNotEmpty) {
    final top = ranked.first,
        score = votes[top]!,
        next = ranked.length > 1 ? votes[ranked[1]]! : 0;
    if (score >= 4 && score > next * 1.5) {
      folder = top;
      final strong = reasons[top]!.contains(tr('same issuer')) && score >= 10;
      reason =
          (strong ? tr('High') : tr('Moderate')) +
          tr(' confidence from approved documents / ') +
          reasons[top]!.join(', ');
    } else if (next > 0 && score <= next * 1.5) {
      folder = '';
      reason = '';
    }
  }
  return (
    catalog: folder,
    reason: reason,
    issuer: issuer,
    entity: ids.length == 1 ? ids.single as String : null,
  );
}

class Fingerprint {
  Fingerprint(Map doc, String text) {
    final name = (doc['name'] as String).replaceFirst(RegExp(r'\.[^.]+$'), '');
    final version = RegExp(
      r'[\s_.-]+(?:v|version|rev)[ ._-]*(\d+)$',
      caseSensitive: false,
    ).firstMatch(name);
    revision = int.tryParse(version?[1] ?? '');
    stem = normalized(
      name
          .substring(0, version?.start ?? name.length)
          .replaceFirst(
            RegExp(r'(\s*\(\d+\)|[-_ ]copy)$', caseSensitive: false),
            '',
          ),
    );
    final fields = doc['details']?['fields'];
    final issuer = normalized(issuerOf(doc));
    final ref = normalized(fields?['Reference'] ?? '');
    if (issuer.isNotEmpty && ref.isNotEmpty) reference = issuer + ' / ' + ref;
    final words = normalized(
      text.substring(0, text.length.clamp(0, 6000)),
    ).split(' ').take(450).toList();
    for (var i = 2; i < words.length; i++) {
      phrases.add(words.sublist(i - 2, i + 1).join(' '));
    }
  }
  late final String stem;
  late final int? revision;
  String? reference;
  final phrases = <String>{};
  String? compare(Fingerprint other) {
    if (stem.length >= 3 && stem == other.stem) {
      if (revision != null &&
          other.revision != null &&
          revision != other.revision)
        return revision! > other.revision!
            ? 'Higher version number on this document'
            : 'Higher version number on the other document';
      return 'Matching filename';
    }
    if (reference != null && reference == other.reference)
      return 'Same issuer and reference';
    if (phrases.length < 8 || other.phrases.length < 8) return null;
    final overlap = phrases.intersection(other.phrases).length;
    final ratio = overlap / (phrases.length + other.phrases.length - overlap);
    return ratio >= 0.72 ? 'Similar text in opening section' : null;
  }
}

typedef Candidate = ({Map doc, String? reason});

Future<List<Candidate>> rankCandidates(
  Map current,
  List others,
  Map<String, String> text,
) {
  // Only the opening section is used. Avoid copying the full OCR cache.
  final samples = <String, String>{};
  for (final d in [current, ...others]) {
    final id = d['id'] as String;
    final body = text[id] ?? '';
    samples[id] = body.substring(0, body.length.clamp(0, 6000));
  }
  return Isolate.run(() {
    final target = Fingerprint(current, samples[current['id']]!);
    final related = <Candidate>[], rest = <Candidate>[];
    for (final other in others) {
      final reason = target.compare(Fingerprint(other, samples[other['id']]!));
      (reason == null ? rest : related).add((
        doc: other as Map,
        reason: reason,
      ));
    }
    return [...related, ...rest];
  });
}
