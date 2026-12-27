import 'appearance.dart';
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
            decoration: InputDecoration(labelText: tr(label)),
            items: [
              DropdownMenuItem(
                value: any,
                child: Text(key == 'dateField' ? tr('Issue date') : tr('Any')),
              ),
              for (final v in options)
                DropdownMenuItem(
                  value: v,
                  child: Text(
                    display?.call(v) ??
                        (key == 'kind'
                            ? kindLabel(v)
                            : key == 'dateField'
                            ? tr(v)
                            : v),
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
          decoration: InputDecoration(labelText: tr(label), hintText: hint),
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
              if (isoDate(draft[key]!) == null) return tr('Use YYYY-MM-DD');
              if (key == 'until' &&
                  (isoDate(draft['from'] ?? '') ?? '').compareTo(
                        isoDate(draft[key]!)!,
                      ) >
                      0)
                return tr('Before start date');
            }
            if (['min', 'max'].contains(key) &&
                amount(draft[key])?.isFinite != true)
              return tr('Enter a number');
            if (key == 'max' &&
                (amount(draft['max']) ?? 0) <
                    (amount(draft['min']) ?? double.negativeInfinity))
              return tr('Below minimum');
            if (key == 'currency' &&
                !RegExp(r'^[A-Za-z]{3}$').hasMatch(draft[key]!))
              return tr('Use PLN, EUR, etc.');
            return null;
          },
        );
        Widget pair(Widget left, Widget right) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: left),
            SizedBox(width: 10),
            Expanded(child: right),
          ],
        );
        return AlertDialog(
          title: Text(tr('Filter documents')),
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
                                    ? tr('Favorites only')
                                    : tr('Awaiting review'),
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
                      picker(
                        'catalog',
                        tr('Catalog'),
                        ['', ...catalogs],
                        display: (v) => v.isEmpty ? tr('Unfiled') : v,
                      ),
                      picker('kind', tr('Document type'), kinds),
                      if (issuers.isNotEmpty)
                        picker('issuer', 'Issuer', issuers),
                      pair(
                        picker('format', tr('Format'), formats),
                        field('tag', tr('Keyword')),
                      ),
                      if (entities.isNotEmpty)
                        picker(
                          'entity',
                          tr('Related entity'),
                          entities.keys,
                          display: (v) => entities[v]?['name'] ?? v,
                        ),
                      picker('dateField', tr('Date to compare'), [
                        'Due date',
                        'Expiry date',
                        'Start date',
                      ]),
                      pair(
                        field('from', tr('From'), hint: tr('YYYY-MM-DD')),
                        field('until', tr('Through'), hint: tr('YYYY-MM-DD')),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(tr('Amount, premium or balance')),
                      ),
                      pair(
                        field('min', tr('Minimum')),
                        field('max', tr('Maximum')),
                      ),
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
              child: Text(tr('Clear filters')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('Cancel')),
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
              child: Text(tr('Apply')),
            ),
          ],
        );
      },
    ),
  );
}
