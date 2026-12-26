import 'package:flutter/material.dart';
import 'search.dart';
import 'smart.dart';
import 'suggestions.dart';

typedef Criteria = Map<String, String>;
double? amount(String? raw) =>
    double.tryParse((raw ?? '').replaceAll(',', '.'));
bool matchesFilters(Map d, Criteria f) {
  final details = d['details'] as Map?;
  if (f.containsKey('issuer') &&
      normalized(issuerOf(d)) != normalized(f['issuer']!))
    return false;
  if (f.containsKey('catalog') && d['catalog'] != f['catalog']) return false;
  if (f.containsKey('favorite') && d['favorite'] != true) return false;
  if (f.containsKey('pending') && d['pending'] != true) return false;
  if (f.containsKey('kind') && details?['kind'] != f['kind']) return false;
  if (f.containsKey('entity') &&
      details?['links']?.contains(f['entity']) != true)
    return false;
  if (f.containsKey('format') &&
      !d['name'].toString().toLowerCase().endsWith(
        '.' + f['format']!.toLowerCase(),
      ))
    return false;
  if (f.containsKey('tag') &&
      !(details?['tags'] as List? ?? []).any((v) => fold(v) == fold(f['tag']!)))
    return false;
  final fields = details?['fields'] as Map? ?? {};
  if (f.containsKey('from') || f.containsKey('until')) {
    final date = isoDate(fields[f['dateField'] ?? 'Issue date'] ?? '');
    if (date == null ||
        date.compareTo(f['from'] ?? '') < 0 ||
        date.compareTo(f['until'] ?? '9999-12-31') > 0)
      return false;
  }
  if (f.containsKey('min') ||
      f.containsKey('max') ||
      f.containsKey('currency')) {
    final raw = fields['Amount'] ?? fields['Premium'] ?? fields['Balance'];
    if (raw == null) return false;
    final parts = raw.toString().trim().split(RegExp(r'\s+'));
    final n = amount(parts.first);
    if (n == null ||
        n < (amount(f['min']) ?? double.negativeInfinity) ||
        n > (amount(f['max']) ?? double.infinity))
      return false;
    if (f.containsKey('currency') &&
        parts.last.toUpperCase() != f['currency']!.toUpperCase())
      return false;
  }
  return true;
}

Future<Criteria?> chooseFilters(
  BuildContext context,
  Criteria current,
  List docs,
  List catalogs,
  Map entities,
  Map templates,
) {
  final draft = Criteria.of(current)..remove('query');
  final form = GlobalKey<FormState>();
  final kinds = {
    ...defaultTemplates.keys,
    ...templates.keys,
    for (final d in docs)
      if (d['details'] != null) d['details']['kind'],
  };
  final issuers = {
    for (final d in docs)
      if (!d['trash'] && issuerOf(d).isNotEmpty) issuerOf(d),
  }.toList()..sort();
  final formats = {
    for (final d in docs)
      if (d['name'].contains('.'))
        d['name'].toString().split('.').last.toLowerCase(),
  }..remove('');
  return showDialog<Criteria>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) {
        Widget picker(
          String key,
          String label,
          Iterable values, {
          String Function(String)? display,
        }) {
          const any = '\u0000';
          final options = {...values, if (draft[key] != null) draft[key]};
          return DropdownButtonFormField<String>(
            isExpanded: true,
            value: draft[key] ?? any,
            decoration: InputDecoration(labelText: label),
            items: [
              DropdownMenuItem(
                value: any,
                child: Text(key == 'dateField' ? 'Issue date' : 'Any'),
              ),
              for (final v in options)
                DropdownMenuItem(
                  value: v,
                  child: Text(
                    display?.call(v) ?? v,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (v) {
              if (v == null || v == any) {
                draft.remove(key);
              } else {
                draft[key] = v;
              }
            },
          );
        }

        Widget field(String key, String label, {String? hint}) => TextFormField(
          initialValue: draft[key],
          decoration: InputDecoration(labelText: label, hintText: hint),
          onChanged: (value) {
            final v = value.trim();
            if (v.isEmpty) {
              draft.remove(key);
            } else {
              draft[key] = v;
            }
          },
          validator: (v) {
            if (!draft.containsKey(key)) return null;
            if (['from', 'until'].contains(key)) {
              if (isoDate(draft[key]!) == null) return 'Use YYYY-MM-DD';
              if (key == 'until' &&
                  (isoDate(draft['from'] ?? '') ?? '').compareTo(
                        isoDate(draft[key]!)!,
                      ) >
                      0)
                return 'Before start date';
            }
            if (['min', 'max'].contains(key) &&
                amount(draft[key])?.isFinite != true)
              return 'Enter a number';
            if (key == 'max' &&
                (amount(draft['max']) ?? 0) <
                    (amount(draft['min']) ?? double.negativeInfinity))
              return 'Below minimum';
            if (key == 'currency' &&
                !RegExp(r'^[A-Za-z]{3}$').hasMatch(draft[key]!))
              return 'Use PLN, EUR, etc.';
            return null;
          },
        );
        Widget pair(Widget left, Widget right) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: left),
            const SizedBox(width: 10),
            Expanded(child: right),
          ],
        );
        return AlertDialog(
          title: const Text('Filter documents'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Form(
                key: form,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final child in [
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final k in ['favorite', 'pending'])
                            FilterChip(
                              label: Text(
                                k == 'favorite'
                                    ? 'Favorites only'
                                    : 'Awaiting review',
                              ),
                              selected: draft.containsKey(k),
                              onSelected: (on) => refresh(() {
                                if (on) {
                                  draft[k] = '1';
                                } else {
                                  draft.remove(k);
                                }
                              }),
                            ),
                        ],
                      ),
                      picker('catalog', 'Catalog', [
                        '',
                        ...catalogs,
                      ], display: (v) => v.isEmpty ? 'Unfiled' : v),
                      picker('kind', 'Document type', kinds),
                      if (issuers.isNotEmpty)
                        picker('issuer', 'Issuer', issuers),
                      pair(
                        picker('format', 'Format', formats),
                        field('tag', 'Keyword'),
                      ),
                      if (entities.isNotEmpty)
                        picker(
                          'entity',
                          'Related entity',
                          entities.keys,
                          display: (v) => entities[v]?['name'] ?? v,
                        ),
                      picker('dateField', 'Date to compare', [
                        'Due date',
                        'Expiry date',
                        'Start date',
                      ]),
                      pair(
                        field('from', 'From', hint: 'YYYY-MM-DD'),
                        field('until', 'Through', hint: 'YYYY-MM-DD'),
                      ),
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Text('Amount, premium or balance'),
                      ),
                      pair(field('min', 'Minimum'), field('max', 'Maximum')),
                      field('currency', 'Currency', hint: 'PLN'),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: child,
                      ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, <String, String>{}),
              child: const Text('Clear filters'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (!form.currentState!.validate()) return;
                for (final k in ['from', 'until']) {
                  if (draft.containsKey(k)) draft[k] = isoDate(draft[k]!)!;
                }
                if (!draft.containsKey('from') && !draft.containsKey('until'))
                  draft.remove('dateField');
                Navigator.pop(ctx, draft);
              },
              child: const Text('Apply'),
            ),
          ],
        );
      },
    ),
  );
}
