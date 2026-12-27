part of 'document_library.dart';

typedef _Move = Map<String, String>;

extension Filing on _DocumentLibraryState {
  Widget draggableDoc(Map d, List visible, Widget child) {
    if (!wide || trash) return child;
    final group = selecting && checked.contains(d['id']);
    final data = <String, String>{
      if (group)
        for (final item in visible)
          if (checked.contains(item['id'])) item['id']: item['catalog'],
      if (!group) d['id']: d['catalog'],
    };
    return Draggable<_Move>(
      data: data,
      maxSimultaneousDrags: 1,
      feedback: Material(
        color: const Color(0xff12634f),
        elevation: 6,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 280),
          padding: const EdgeInsets.all(14),
          child: Text(
            data.length > 1 ? documentCount(data.length) : displayTitle(d),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ),
      child: child,
    );
  }

  Widget destination(String folder, Widget child) => DragTarget<_Move>(
    onWillAcceptWithDetails: (e) =>
        !busy && e.data.values.any((s) => s != folder),
    onAcceptWithDetails: (e) => fileGroup(e.data, folder),
    builder: (_, candidates, __) => Material(
      color: candidates.isEmpty ? Colors.transparent : const Color(0xff19795f),
      borderRadius: BorderRadius.circular(10),
      child: child,
    ),
  );

  Future<void> fileGroup(_Move origins, String folder) async {
    if (busy) return;
    final moved = origins.entries.where((e) => e.value != folder);
    if (moved.isEmpty) return;
    final forward = {
      for (final e in moved) e.key: {'before': e.value, 'after': folder},
    };
    await perform('file', value: jsonEncode(forward));
    if (mounted && notice.isEmpty)
      change(
        () => undoMove = {
          for (final e in moved) e.key: {'before': folder, 'after': e.value},
        },
      );
  }

  Future<void> relate(Map a, Map b, String kind) async {
    await preference(
      'relate',
      id: a['id'],
      value: jsonEncode({'from': a['id'], 'to': b['id'], 'kind': kind}),
    );
  }

  Widget relationshipPanel(Map d) {
    final linked = <String, Map>{};
    for (final edge in relationships) {
      if (edge['from'] == d['id']) linked[edge['to']] = edge;
      if (edge['to'] == d['id']) linked[edge['from']] = edge;
    }
    final issuer = issuerOf(d);
    final matches = comparisons ??= rankCandidates(
      d,
      docs
          .where(
            (other) =>
                !other['trash'] &&
                other['id'] != d['id'] &&
                !linked.containsKey(other['id']),
          )
          .toList(),
      queue.text,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          children: [
            TextButton.icon(
              icon: Icon(Icons.compare_outlined),
              label: Text(tr('Compare or link')),
              onPressed: () => chooseRelated(d, matches),
            ),
            if (issuer.isNotEmpty)
              TextButton.icon(
                icon: Icon(Icons.business_outlined),
                onPressed: () => browse(null, criteria: {'issuer': issuer}),
                label: Text(tr('More from ') + issuer),
              ),
          ],
        ),
        FutureBuilder<List<Candidate>>(
          key: ValueKey(d['id']),
          future: matches,
          builder: (_, snapshot) {
            final item = snapshot.data?.firstOrNull;
            if (snapshot.connectionState != ConnectionState.done ||
                item == null ||
                item.reason == null)
              return const SizedBox.shrink();
            return ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.difference_outlined),
              title: Text(tr('Possible match / ') + displayTitle(item.doc)),
              subtitle: Text(tr(item.reason!)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => compare(d, item.doc),
            );
          },
        ),
        for (final other in docs.where(
          (o) => linked.containsKey(o['id']) && !o['trash'],
        ))
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.link),
            title: Text(displayTitle(other)),
            subtitle: Text(relationLabel(d, linked[other['id']]!)),
            onTap: () => select(other),
            trailing: IconButton(
              tooltip: tr('Remove connection'),
              icon: Icon(Icons.link_off),
              onPressed: () => relate(d, other, 'unlink'),
            ),
          ),
        for (final old in docs.where(
          (o) => o['trash'] && linked[o['id']]?['kind'] == 'version',
        ))
          Text(tr('Version in Trash / ') + displayTitle(old)),
      ],
    );
  }

  String relationLabel(Map doc, Map edge) => switch (edge['kind']) {
    'version' =>
      edge['from'] == doc['id'] ? tr('Earlier version') : tr('Later version'),
    'separate' => tr('Kept separately'),
    _ => tr('Related document'),
  };

  Future<void> chooseRelated(
    Map current,
    Future<List<Candidate>> matches,
  ) async {
    var search = '';
    final chosen = await showDialog<Map>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, refresh) {
          return AlertDialog(
            title: Text(tr('Compare or link')),
            content: SizedBox(
              width: 580,
              height: 420,
              child: Column(
                children: [
                  TextField(
                    decoration: InputDecoration(
                      hintText: tr('Find another document'),
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (v) => refresh(() => search = normalized(v)),
                  ),
                  SizedBox(height: 12),
                  Expanded(
                    child: FutureBuilder<List<Candidate>>(
                      future: matches,
                      builder: (_, snap) {
                        if (snap.hasError)
                          return Text(tr('Comparison unavailable'));
                        if (!snap.hasData)
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        final filtered = snap.data!
                            .where(
                              (item) => normalized(
                                displayTitle(item.doc) + ' ' + item.doc['name'],
                              ).contains(search),
                            )
                            .toList();
                        if (filtered.isEmpty)
                          return Text(tr('No other matching documents'));
                        return ListView.builder(
                          itemCount: filtered.length,
                          itemBuilder: (_, i) {
                            final item = filtered[i];
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                item.reason == null
                                    ? Icons.description_outlined
                                    : Icons.difference_outlined,
                              ),
                              title: Text(displayTitle(item.doc)),
                              subtitle: Text(
                                item.reason == null
                                    ? item.doc['name']
                                    : tr(item.reason!),
                              ),
                              onTap: () => Navigator.pop(c, item.doc),
                            );
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: Text(tr('Cancel')),
              ),
            ],
          );
        },
      ),
    );
    if (!mounted || chosen == null) return;
    await compare(current, chosen);
  }

  Widget comparisonSide(Map d) {
    final id = d['id'] as String;
    final ext = d['name'].toString().split('.').last.toLowerCase();
    final text = queue.text[id] ?? '';
    final session = token;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(displayTitle(d), style: TextStyle(fontWeight: FontWeight.bold)),
        if (displayTitle(d) != d['name']) Text(d['name']),
        Text(
          (d['catalog'] == '' ? tr('Unfiled') : d['catalog']) +
              ' / ' +
              d['size'].toString() +
              tr(' bytes'),
        ),
        if (d['details'] != null) Text(metadata(d, entities)),
        if (const {
          'pdf',
          'jpg',
          'jpeg',
          'png',
          'bmp',
          'webp',
          'tiff',
          'tif',
        }.contains(ext))
          SizedBox(
            height: 154,
            child: _Thumbnail(
              key: ValueKey(id),
              id: id,
              store: thumbnails,
              read: () => widget.request({
                'action': 'thumbnail',
                'token': session,
                'id': id,
                'value': ext,
              }),
              fallback: Icon(Icons.description_outlined),
            ),
          ),
        Divider(),
        SelectableText(
          text.isEmpty
              ? tr('No indexed text available')
              : text.substring(0, text.length.clamp(0, 4000)) +
                    (text.length > 4000 ? '…' : ''),
        ),
      ],
    );
  }

  Future<void> compare(Map a, Map b) async {
    final action = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Compare documents')),
        content: SizedBox(
          width: 820,
          height: 410,
          child: LayoutBuilder(
            builder: (_, box) {
              final sides = [
                for (final doc in [a, b])
                  Expanded(
                    child: SingleChildScrollView(
                      primary: false,
                      child: comparisonSide(doc),
                    ),
                  ),
              ];
              return box.maxWidth < 460
                  ? Column(children: [sides.first, const Divider(), sides.last])
                  : Row(
                      children: [
                        sides.first,
                        const VerticalDivider(),
                        sides.last,
                      ],
                    );
            },
          ),
        ),
        actions: [
          SizedBox(
            width: 820,
            child: Wrap(
              spacing: 6,
              children: [
                for (final option in {
                  'skip': tr('Skip'),
                  'separate': tr('Keep both'),
                  'related': tr('Link documents'),
                  'version': tr('Mark as newer version'),
                  'replace': tr('Replace other…'),
                }.entries)
                  TextButton(
                    onPressed: () => Navigator.pop(c, option.key),
                    child: Text(option.value),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    if (!mounted || action == null || action == 'skip') return;
    if (action == 'replace' || action == 'version') {
      String identify(Map doc) =>
          displayTitle(doc) +
          ' (' +
          doc['name'] +
          ', ' +
          doc['size'].toString() +
          tr(' bytes, ') +
          (doc['catalog'] == '' ? tr('Unfiled') : doc['catalog']) +
          ')';
      final accepted = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(
            action == 'replace'
                ? tr('Replace other document?')
                : tr('Confirm version order'),
          ),
          content: Text(
            tr('Newer: ') +
                identify(a) +
                '\nEarlier: ' +
                identify(b) +
                '\n\n' +
                (action == 'replace'
                    ? tr(
                        'The earlier document and its details will move to Trash. Its reminders will stop. You can restore it later.',
                      )
                    : tr('Both documents will remain in the library.')),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: Text(tr('Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(
                action == 'replace'
                    ? tr('Move earlier to Trash')
                    : tr('Save version link'),
              ),
            ),
          ],
        ),
      );
      if (!mounted || accepted != true) return;
    }
    await relate(a, b, action);
  }
}
