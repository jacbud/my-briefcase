import 'appearance.dart';
import 'brand.dart';
import 'dart:math';
import 'package:flutter/material.dart';
import 'suggestions.dart';
import 'smart.dart';

String displayTitle(Map d) => d['details']?['title'] ?? d['name'];
String metadata(Map doc, Map entities) {
  final info = doc['details'];
  if (info == null) return '';
  return [
    kindLabel(info['kind']),
    ...info['tags'],
    for (final value in info['fields'].values)
      entities[value]?['name'] ?? value,
    for (final id in info['links']) entities[id]?['name'],
  ].whereType<String>().join(' ');
}

class ReviewSheet extends StatefulWidget {
  const ReviewSheet({
    super.key,
    required this.doc,
    required this.history,
    required this.text,
    required this.latestText,
    this.wordHeading,
    required this.catalogs,
    required this.templates,
    required this.entities,
    required this.preview,
    required this.save,
  });
  final Map doc, templates, entities;
  final String text;
  final String Function() latestText;
  final String? wordHeading;
  final List catalogs, history;
  final Widget preview;
  final Future<bool> Function(Map) save;
  @override
  State<ReviewSheet> createState() => _ReviewState();
}

class _ReviewState extends State<ReviewSheet> {
  final form = GlobalKey<FormState>();
  late String kind, catalog, tags;
  final title = TextEditingController();
  final fields = <String, String>{};
  final links = <String>{};
  final templates = <String, Map<String, String>>{};
  final entities = <String, Map<String, String>>{};
  final changed = <String>{}, newEntities = <String>{};
  bool saving = false;
  String error = '', reason = '', recognized = '';
  @override
  void initState() {
    super.initState();
    final d = widget.doc;
    final old = d['details'];
    final hint = suggest(
      d['name'],
      widget.text,
      widget.catalogs,
      wordHeading: widget.wordHeading,
    );
    title.text =
        old?['title'] ?? (d['pending'] == true ? hint.title : d['name']);
    kind = old?['kind'] ?? hint.kind;
    tags = (old?['tags'] ?? hint.tags).join(', ');
    catalog = d['catalog'];

    fields.addAll(Map<String, String>.from(old?['fields'] ?? hint.fields));
    links.addAll(List<String>.from(old?['links'] ?? []));
    if (old == null && d['pending'] == true) {
      final learned = learnFiling(
        hint,
        d['name'],
        widget.text,
        widget.history,
        widget.catalogs,
        widget.entities,
      );
      if (catalog.isEmpty) {
        catalog = learned.catalog;
        reason = learned.reason;
      }
      if (learned.issuer.isNotEmpty) {
        fields['Issuer'] = learned.issuer;
        if (learned.entity != null) {
          links.add(learned.entity!);
          recognized =
              tr('Suggested entity: ') +
              learned.issuer +
              tr('. Uncheck it below to remove the link.');
        }
      }
    }
    for (final e in {...defaultTemplates, ...widget.templates}.entries) {
      templates[e.key] = Map<String, String>.from(e.value);
    }
    for (final e in widget.entities.entries) {
      entities[e.key] = Map<String, String>.from(e.value);
    }
  }

  @override
  void dispose() {
    title.dispose();
    super.dispose();
  }

  Future<void> suggestTitle() async {
    final name = widget.doc['name'] as String;
    final proposed = suggest(
      name,
      widget.latestText(),
      widget.catalogs,
      wordHeading: widget.wordHeading,
    ).title;
    final available = proposed != name && proposed != title.text.trim();
    final apply = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Suggested title')),
        content: Text(
          proposed == name
              ? tr(
                  'No clear title found. If indexing is still in progress, try again when it finishes.',
                )
              : proposed == title.text.trim()
              ? tr('Your title already matches the suggestion.')
              : proposed,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(available ? tr('Keep current') : tr('Close')),
          ),
          if (available)
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(tr('Use title')),
            ),
        ],
      ),
    );
    if (mounted && apply == true) title.text = proposed;
  }

  Future<void> save() async {
    if (saving || !form.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = '';
    });
    final clean = {
      for (final f in fields.entries)
        if (f.value.trim().isNotEmpty) f.key: f.value.trim(),
    };
    final ok = await widget.save({
      'catalog': catalog,
      'details': {
        'title': title.text.trim(),
        'kind': kind,
        'tags': tags
            .split(',')
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toSet()
            .toList(),
        'fields': clean,
        'links': links.toList(),
      },
      'templates': {for (final k in changed) k: templates[k]},
      'entities': {for (final id in newEntities) id: entities[id]},
    });
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() {
        saving = false;
        error = tr('Could not save. Check the fields and try again.');
      });
    }
  }

  String fieldLabel(String name) =>
      defaultTemplates[kind]?.containsKey(name) == true ? tr(name) : name;
  Future<void> add(String what) async {
    final field = what == 'field', entity = what == 'entity';
    var label = '', type = field ? 'Text' : 'Person', extra = '', message = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: Text(
            field
                ? tr('Add field')
                : entity
                ? tr('New entity')
                : tr('New template'),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  autofocus: true,
                  maxLength: 80,
                  decoration: InputDecoration(labelText: tr('Name')),
                  onChanged: (v) => label = v.trim(),
                ),
                if (field)
                  DropdownButtonFormField<String>(
                    value: type,
                    decoration: InputDecoration(labelText: tr('Field type')),
                    items: [
                      for (final f in [
                        'Text',
                        'Date',
                        'Number',
                        'Currency',
                        'Checkbox',
                        'Long text',
                        'Choice',
                        'Entity',
                      ])
                        DropdownMenuItem(value: f, child: Text(tr(f))),
                    ],
                    onChanged: (v) => refresh(() => type = v!),
                  ),
                if (entity)
                  TextFormField(
                    initialValue: type,
                    decoration: InputDecoration(
                      labelText: tr('Type'),
                      helperText: tr(
                        'Person, vehicle, property or your own type',
                      ),
                    ),
                    onChanged: (v) => type = v.trim(),
                  ),
                if (entity || type == 'Choice')
                  TextField(
                    decoration: InputDecoration(
                      labelText: entity
                          ? tr('Notes')
                          : tr('Choices separated by commas'),
                    ),
                    onChanged: (v) => extra = v.trim(),
                  ),
                if (message.isNotEmpty) Text(message),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('Cancel')),
            ),
            FilledButton(
              onPressed: () {
                if (label.isEmpty ||
                    type.isEmpty ||
                    (field && templates[kind]!.containsKey(label)) ||
                    (!entity && !field && templates.containsKey(label)) ||
                    (type == 'Choice' &&
                        field &&
                        (extra.contains('|') ||
                            extra
                                    .split(',')
                                    .map((e) => e.trim())
                                    .where((e) => e.isNotEmpty)
                                    .toSet()
                                    .length <
                                2))) {
                  refresh(
                    () => message = tr('Check the name, type and choices.'),
                  );
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: Text(tr('Add')),
            ),
          ],
        ),
      ),
    );
    if (!mounted || ok != true) return;
    setState(() {
      if (entity) {
        final random = Random.secure();
        final id = List.generate(
          16,
          (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
        ).join();
        entities[id] = {'name': label, 'kind': type, 'notes': extra};
        links.add(id);
        newEntities.add(id);
      } else if (field) {
        templates[kind]![label] = type == 'Choice'
            ? 'Choice|' +
                  extra
                      .split(',')
                      .map((v) => v.trim())
                      .where((v) => v.isNotEmpty)
                      .toSet()
                      .join('|')
            : type;
        changed.add(kind);
      } else {
        templates[label] = {};
        kind = label;
        changed.add(kind);
      }
    });
  }

  Future<void> archiveField(String label) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          tr('Remove ') +
              fieldLabel(label) +
              tr(' from ') +
              kindLabel(kind) +
              '?',
        ),
        content: Text(
          tr(
            'Existing values will be kept under Other saved values. This change takes effect when you save the document.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('Remove field')),
          ),
        ],
      ),
    );
    if (ok == true && mounted)
      setState(() {
        templates[kind]!.remove(label);
        changed.add(kind);
      });
  }

  Widget input(String label, String type) {
    final value = fields[label] ?? '';
    if (type == 'Checkbox')
      return CheckboxListTile(
        title: Text(fieldLabel(label)),
        value: value == 'Yes',
        onChanged: (v) => setState(() => fields[label] = v! ? 'Yes' : 'No'),
      );
    if (type == 'Entity' || type.startsWith('Choice|')) {
      final options = type == 'Entity'
          ? entities.keys.toList()
          : type.split('|').skip(1).toList();
      return DropdownButtonFormField<String>(
        key: ValueKey([kind, label, type].join('/')),
        isExpanded: true,
        value: options.contains(value) ? value : '',
        decoration: InputDecoration(labelText: fieldLabel(label)),
        items: [
          for (final item in ['', ...options])
            DropdownMenuItem(
              value: item,
              child: Text(
                item.isEmpty
                    ? tr('None')
                    : type == 'Entity'
                    ? entities[item]!['name']!
                    : item,
              ),
            ),
        ],
        onChanged: (v) => setState(() {
          fields[label] = v!;
          if (type == 'Entity' && v.isNotEmpty) links.add(v);
        }),
      );
    }
    return TextFormField(
      key: ValueKey([kind, label, type].join('/')),
      initialValue: value,
      onChanged: (v) => fields[label] = v,
      maxLines: type == 'Long text' ? 3 : 1,
      decoration: InputDecoration(
        labelText: fieldLabel(label),
        hintText: switch (type) {
          'Date' => tr('YYYY-MM-DD'),
          'Currency' => '120.00 PLN',
          _ => null,
        },
      ),
      validator: (v) {
        final s = v!.trim();
        if (s.isEmpty) return null;
        if (type == 'Date' && isoDate(s) == null) return tr('Use YYYY-MM-DD');
        if (type == 'Number' &&
            num.tryParse(s.replaceAll(',', '.'))?.isFinite != true)
          return tr('Enter a number');
        if (type == 'Currency' &&
            !RegExp(r'^-?\d+(?:[.,]\d{1,2})?\s+[a-zA-Z]{3}$').hasMatch(s))
          return tr('Include a currency code, e.g. 120 PLN');
        return null;
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final doc = widget.doc;
    final controls = <Widget>[
      Text(
        tr(
          'Check the suggested details against the original. Changes are saved on approval.',
        ),
        style: Theme.of(context).textTheme.bodyMedium,
      ),
      TextFormField(
        key: const Key('reviewTitle'),
        controller: title,
        decoration: InputDecoration(
          labelText: tr('Title'),
          suffixIcon: IconButton(
            tooltip: tr('Suggest title from document'),
            icon: Icon(Icons.auto_awesome_outlined),
            onPressed: suggestTitle,
          ),
        ),
        validator: (v) => v!.trim().isEmpty ? tr('Enter a title') : null,
      ),
      DropdownButtonFormField<String>(
        key: ValueKey(kind),
        value: kind,
        isExpanded: true,
        decoration: InputDecoration(labelText: tr('Document type')),
        items: [
          for (final k in templates.keys)
            DropdownMenuItem(value: k, child: Text(kindLabel(k))),
        ],
        onChanged: (v) => setState(() => kind = v!),
      ),
      DropdownButtonFormField<String>(
        value: catalog,
        isExpanded: true,
        decoration: InputDecoration(labelText: tr('Catalog')),
        items: [
          for (final c in ['', ...widget.catalogs])
            DropdownMenuItem(
              value: c,
              child: Text(c.isEmpty ? tr('Unfiled') : c),
            ),
        ],
        onChanged: (v) => setState(() {
          catalog = v!;
          reason = '';
        }),
      ),
      if (reason.isNotEmpty)
        Text(reason, style: Theme.of(context).textTheme.bodySmall),
      if (recognized.isNotEmpty) Text(recognized),
      TextFormField(
        initialValue: tags,
        decoration: InputDecoration(
          labelText: tr('Keywords (comma separated)'),
        ),
        onChanged: (v) => tags = v,
      ),
      Wrap(
        children: [
          TextButton(
            onPressed: () => add('template'),
            child: Text(tr('New template')),
          ),
          TextButton(
            onPressed: () => add('field'),
            child: Text(tr('Add field')),
          ),
        ],
      ),
      for (final e in templates[kind]!.entries)
        Row(
          children: [
            Expanded(child: input(e.key, e.value)),
            IconButton(
              tooltip: tr('Remove field'),
              onPressed: () => archiveField(e.key),
              icon: Icon(Icons.remove_circle_outline),
            ),
          ],
        ),
      if (fields.keys.any((f) => !templates[kind]!.containsKey(f)))
        ExpansionTile(
          title: Text(tr('Other saved values')),
          children: [
            for (final f in fields.keys.where(
              (f) => !templates[kind]!.containsKey(f),
            ))
              input(f, 'Text'),
          ],
        ),
      Text(
        tr('Related entities'),
        style: Theme.of(context).textTheme.titleMedium,
      ),
      Wrap(
        spacing: 6,
        children: [
          for (final e in entities.entries)
            FilterChip(
              label: Text([e.value['name'], e.value['kind']].join(' · ')),
              tooltip: e.value['notes']!.isEmpty ? null : e.value['notes'],
              selected: links.contains(e.key),
              onSelected: (on) => setState(() {
                if (on) {
                  links.add(e.key);
                } else {
                  links.remove(e.key);
                }
              }),
            ),
          ActionChip(
            label: Text(tr('New entity')),
            onPressed: () => add('entity'),
          ),
        ],
      ),
    ];
    final source = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            FileBadge(doc['name']),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                doc['name'],
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        widget.preview,
      ],
    );
    final wide = MediaQuery.sizeOf(context).width >= 850;
    final panel = SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Form(
        key: form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!wide)
              ExpansionTile(
                title: Text(tr('Original document')),
                children: [source],
              ),
            for (final c in controls)
              Padding(padding: const EdgeInsets.only(bottom: 14), child: c),
          ],
        ),
      ),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(
          doc['pending'] == true ? tr('Review document') : tr('Edit details'),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: IgnorePointer(
                ignoring: saving,
                child: Row(
                  children: [
                    if (wide)
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(22),
                          child: source,
                        ),
                      ),
                    Expanded(
                      child: ColoredBox(
                        color: context.palette.surface,
                        child: panel,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (error.isNotEmpty) Text(error),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(
                alignment: WrapAlignment.end,
                children: [
                  TextButton(
                    onPressed: saving ? null : () => Navigator.pop(context),
                    child: Text(tr('Later')),
                  ),
                  FilledButton(
                    onPressed: saving ? null : save,
                    child: Text(
                      doc['pending'] == true
                          ? tr('Approve & file')
                          : tr('Save details'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
