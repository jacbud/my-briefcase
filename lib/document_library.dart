import 'review_sheet.dart';
import 'search.dart';
import 'full_preview.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';

typedef LibraryCall = Future<dynamic> Function(Map<String, dynamic>);

class DocumentLibrary extends StatefulWidget {
  const DocumentLibrary({super.key, required this.lock, required this.request});
  final VoidCallback lock;
  final LibraryCall request;
  @override
  State<DocumentLibrary> createState() => _DocumentLibraryState();
}

class _DocumentLibraryState extends State<DocumentLibrary> {
  final search = TextEditingController(), name = TextEditingController();
  bool inbox = false;
  Map templates = {}, entities = {};
  String? entityFilter;
  List docs = [], catalogs = [];
  String token = '', notice = '', query = '';
  String? catalog;
  bool expanded = false;
  bool trash = false, busy = false, adding = false, confirmDelete = false;
  Map? selected;
  Uint8List? bytes;
  late final queue = TextQueue(widget.request, () {
    if (mounted) setState(() {});
  });
  int page = 0, pages = 0;
  @override
  void initState() {
    super.initState();
    perform('start');
  }

  @override
  void dispose() {
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    queue.dispose();
    search.dispose();
    name.dispose();
    super.dispose();
  }

  void clearSelection() {
    expanded = false;
    selected = null;
    bytes = null;
    page = pages = 0;
  }

  void browse(String? value, {bool deleted = false}) {
    setState(() {
      clearSelection();
      trash = deleted;
      inbox = false;
      entityFilter = null;
      catalog = value;
      query = '';
      search.clear();
      confirmDelete = false;
      adding = false;
      notice = '';
    });
  }

  void update(Map data) {
    docs = data['docs'];
    templates = data['templates'] ?? {};
    entities = data['entities'] ?? {};
    catalogs = data['catalogs'];
    token = data['token'];
    queue.sync(docs, token);
  }

  Future<dynamic> send(String action, {String? value, int index = 0}) =>
      widget.request({
        'action': action,
        'id': selected?['id'] ?? '',
        'token': token,
        'value': value ?? '',
        'page': index,
      });
  Future<void> perform(String action, {String? value, int index = 0}) async {
    if (busy) return;
    setState(() {
      busy = true;
      notice = '';
    });
    try {
      if (action == 'backup') {
        final destination = await send('saveBackup');
        if (!mounted || destination == null) return;
        setState(() => notice = 'Writing and verifying encrypted backup…');
        await send('backup', value: destination);
        notice = 'Backup verified and saved to $destination';
      } else if (action == 'import') {
        final files = await send('pick') as List;
        int failed = 0;
        for (final path in files) {
          if (!mounted) return;
          try {
            update(await send('import', value: path));
          } catch (_) {
            failed++;
          }
        }
        if (!mounted || files.isEmpty) return;
        browse(null);
        notice =
            '${files.length - failed} imported' +
            (failed > 0
                ? ' · $failed failed. Check file access and the 64 MiB limit.'
                : '');
      } else if (action == 'export') {
        final dest = await send('save', value: selected!['name']);
        if (dest == null || !mounted) return;
        await send('export', value: dest);
        notice = 'Unencrypted copy exported.';
      } else if (action == 'preview' || action == 'pdf') {
        final Uint8List data = await send(action, index: index);
        if (!mounted) return;
        if (action == 'pdf') {
          pages = ByteData.sublistView(data).getUint32(0, Endian.little);
          page = index;
          bytes = Uint8List.sublistView(data, 4);
        } else {
          bytes = data;
        }
      } else {
        final response = await send(action, value: value);
        if (!mounted) return;
        update(response);
        clearSelection();
        if (action == 'create') {
          browse(value!.trim());
          name.clear();
        }
        if (action == 'deleteCatalog') browse(null);
      }
    } catch (_) {
      notice = switch (action) {
        'backup' =>
          'Backup failed. Choose a new filename outside the vault and check storage space and vault integrity.',
        'export' => 'Export failed. Choose a new filename outside the vault.',
        'preview' || 'pdf' =>
          'Preview unavailable. The document may be damaged or protected.',
        'create' => 'Choose a unique catalog name of 1–80 characters.',
        _ =>
          'Unable to complete this operation. Check the vault and try again.',
      };
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String get extension =>
      selected!['name'].toString().split('.').last.toLowerCase();
  void select(Map doc) {
    setState(() {
      clearSelection();
      selected = doc;
      notice = '';
    });
    if (trash) return;
    if (extension == 'pdf') {
      perform('pdf');
    } else if ([
      'txt',
      'csv',
      'jpg',
      'jpeg',
      'png',
      'webp',
    ].contains(extension)) {
      perform('preview');
    }
  }

  void openPreview() => setState(() => expanded = true);

  void inspectFromReview() {
    final doc = selected!;
    final isText = ['txt', 'csv'].contains(extension);
    var current = page;
    var image = bytes!;
    var loading = false;
    var message = '';
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (route) => StatefulBuilder(
          builder: (ctx, refresh) => FullPreview(
            data: image,
            title: doc['name'],
            text: isText,
            page: current,
            pages: pages,
            lock: widget.lock,
            busy: loading,
            notice: message,
            close: () => Navigator.pop(ctx),
            changePage: (index) async {
              refresh(() {
                loading = true;
                message = '';
              });
              try {
                final Uint8List result = await send('pdf', index: index);
                if (ctx.mounted) {
                  image = Uint8List.sublistView(result, 4);
                  current = index;
                }
              } catch (_) {
                message = 'Could not load this page.';
              } finally {
                if (ctx.mounted) refresh(() => loading = false);
              }
            },
          ),
        ),
      ),
    );
  }

  Widget preview({bool inReview = false}) {
    final data = bytes;
    if (data == null)
      return Text(busy ? 'Opening…' : 'No inline preview available.');
    if (['txt', 'csv'].contains(extension)) {
      return SelectableText(
        utf8.decode(data.take(65536).toList(), allowMalformed: true) +
            (data.length > 65536 ? '\n… Preview truncated' : ''),
        onTap: inReview ? inspectFromReview : openPreview,
      );
    }
    return MouseRegion(
      cursor: SystemMouseCursors.zoomIn,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: inReview ? inspectFromReview : openPreview,
        child: SizedBox(
          height: 380,
          child: InteractiveViewer(
            child: Image.memory(
              data,
              cacheWidth: 1600,
              fit: BoxFit.contain,
              errorBuilder: (_, e, s) =>
                  const Text('Cannot display this image.'),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> review() async {
    final doc = selected!;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReviewSheet(
          doc: doc,
          text: queue.text[doc['id']] ?? '',
          templates: templates,
          entities: entities,
          catalogs: catalogs,
          preview: preview(inReview: true),
          save: (payload) async {
            try {
              final response = await send(
                'approve',
                value: jsonEncode(payload),
              );
              if (!mounted) return false;
              setState(() {
                update(response);
                clearSelection();
                notice = 'Document saved';
              });
              return true;
            } catch (_) {
              return false;
            }
          },
        ),
      ),
    );
  }

  Widget detail() => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => setState(clearSelection),
          icon: const Icon(Icons.arrow_back),
          label: const Text('Back to library'),
        ),
      ),
      Text(
        displayTitle(selected!),
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      if (selected!['details'] != null) ...[
        Text(selected!['name']),
        Text(metadata(selected!, entities)),
      ],
      Text("${selected!['size']} bytes"),
      const SizedBox(height: 14),
      if (trash)
        FilledButton(
          onPressed: () => perform('restore'),
          child: const Text('Restore'),
        )
      else ...[
        DropdownButtonFormField<String>(
          value: selected!['catalog'],
          isExpanded: true,
          decoration: InputDecoration(labelText: 'Catalog'),
          items: [
            for (final c in ['', ...catalogs])
              DropdownMenuItem(value: c, child: Text(c == '' ? 'Unfiled' : c)),
          ],
          onChanged: (v) => perform('move', value: v),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          children: [
            TextButton.icon(
              onPressed: review,
              icon: const Icon(Icons.edit_note),
              label: Text(
                selected!['pending'] == true
                    ? 'Review suggestions'
                    : 'Edit details',
              ),
            ),
            if (bytes != null)
              FilledButton.icon(
                onPressed: openPreview,
                icon: const Icon(Icons.fullscreen),
                label: const Text('Full preview'),
              ),
            OutlinedButton.icon(
              onPressed: () => perform('export'),
              icon: const Icon(Icons.save_alt),
              label: const Text('Export unencrypted copy'),
            ),
            TextButton(
              onPressed: () => perform('trash'),
              child: const Text('Move to trash'),
            ),
          ],
        ),
        status(),
        const Divider(height: 28),
        if (pages > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                onPressed: page == 0
                    ? null
                    : () => perform('pdf', index: page - 1),
                icon: const Icon(Icons.chevron_left),
              ),
              Text('${page + 1} / $pages'),
              IconButton(
                onPressed: page + 1 >= pages
                    ? null
                    : () => perform('pdf', index: page + 1),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        preview(),
      ],
    ],
  );
  Widget snippet(Map d, MatchInfo hit) {
    final body = queue.text[d['id']] ?? '';
    if (hit.start < 0 || hit.start + hit.length > body.length)
      return Text(
        [
          if (d['pending'] == true && !trash) 'Inbox',
          if (d['details'] != null) d['details']['kind'],
          d['catalog'] == '' ? 'Unfiled' : d['catalog'],
        ].join(' · '),
      );
    final a = hit.start, b = a + hit.length;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: body.substring((a - 35).clamp(0, a), a)),
          TextSpan(
            text: body.substring(a, b),
            style: const TextStyle(
              backgroundColor: Color(0xffffe59c),
              fontWeight: FontWeight.bold,
            ),
          ),
          TextSpan(text: body.substring(b, (b + 64).clamp(b, body.length))),
        ],
      ),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget status() {
    final id = selected!['id'];
    if (!TextQueue.supports(selected!['name']))
      return const Text('Filename search only');
    if (queue.failures.contains(id))
      return TextButton(
        onPressed: () => setState(() {
          queue.failures.remove(id);
          queue.sync(docs, token);
        }),
        child: const Text('Text extraction failed · Retry'),
      );
    final text = queue.text[id];
    if (text == null) return const Text('Preparing searchable text…');
    if (text.isEmpty) return const Text('No text detected');
    return ExpansionTile(
      title: const Text('Searchable text'),
      children: [
        SelectableText(
          text.substring(0, text.length.clamp(0, 8000)) +
              (text.length > 8000 ? '…' : ''),
        ),
      ],
    );
  }

  Widget library() {
    final visible = <dynamic>[];
    final hits = <String, MatchInfo>{};
    for (final d in docs) {
      if (d['trash'] != trash || (catalog != null && catalog != d['catalog']))
        continue;
      if (inbox && d['pending'] != true) continue;
      if (entityFilter != null &&
          d['details']?['links']?.contains(entityFilter) != true)
        continue;
      final id = d['id'];
      final hit = matchText(
        trash ? d['name'] : [displayTitle(d), d['name']].join(' '),
        trash ? d['catalog'] : [d['catalog'], metadata(d, entities)].join(' '),
        trash ? '' : queue.text[id] ?? '',
        query,
      );
      if (hit != null) {
        visible.add(d);
        hits[id] = hit;
      }
    }
    if (query.isNotEmpty)
      visible.sort(
        (a, b) => hits[b['id']]!.score.compareTo(hits[a['id']]!.score),
      );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            controller: search,
            onChanged: (v) => setState(() => query = v.trim().toLowerCase()),
            decoration: InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: trash
                  ? 'Search filenames'
                  : 'Search names, catalogs and document text',
            ),
          ),
        ),
        if (queue.active != null)
          Text(
            'Indexing locally · ' +
                (queue.pending.length + 1).toString() +
                ' remaining',
          ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              const SizedBox(width: 16),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(
                    'Inbox (' +
                        docs
                            .where(
                              (d) =>
                                  d['pending'] == true && d['trash'] == false,
                            )
                            .length
                            .toString() +
                        ')',
                  ),
                  selected: inbox,
                  onSelected: (_) {
                    browse(null);
                    setState(() => inbox = true);
                  },
                ),
              ),
              for (final c in [null, '', ...catalogs])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(c == '' ? 'Unfiled' : c ?? 'All documents'),
                    selected:
                        !inbox &&
                        !trash &&
                        entityFilter == null &&
                        catalog == c,
                    onSelected: (_) => browse(c),
                  ),
                ),
              const SizedBox(width: 16),
            ],
          ),
        ),
        Wrap(
          children: [
            ChoiceChip(
              label: const Text('Trash'),
              selected: trash,
              onSelected: (_) => browse(null, deleted: true),
            ),
            TextButton.icon(
              onPressed: () => setState(() => adding = !adding),
              icon: const Icon(Icons.create_new_folder_outlined),
              label: const Text('New catalog'),
            ),
            if (entities.isNotEmpty)
              PopupMenuButton<String>(
                tooltip: 'Filter by entity',
                onSelected: (id) {
                  browse(null);
                  setState(() => entityFilter = id);
                },
                itemBuilder: (_) => [
                  for (final id in entities.keys)
                    PopupMenuItem(
                      value: id,
                      child: Text(
                        [
                          entities[id]['name'],
                          entities[id]['kind'],
                        ].join(' · '),
                      ),
                    ),
                ],
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    entityFilter == null
                        ? 'Related entities ▾'
                        : entities[entityFilter]['name'],
                  ),
                ),
              ),
            if (catalog != null && catalog != '')
              TextButton(
                onPressed: () => setState(() => confirmDelete = !confirmDelete),
                child: const Text('Delete catalog'),
              ),
          ],
        ),
        if (adding)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: name,
                    decoration: InputDecoration(labelText: 'Catalog name'),
                  ),
                ),
                TextButton(
                  onPressed: () => perform('create', value: name.text),
                  child: const Text('Create'),
                ),
              ],
            ),
          ),
        if (confirmDelete)
          TextButton(
            onPressed: () => perform('deleteCatalog', value: catalog),
            child: const Text('Confirm deletion and keep files in Unfiled'),
          ),
        Expanded(
          child: visible.isEmpty
              ? Center(
                  child: Text(
                    busy
                        ? 'Loading…'
                        : trash
                        ? 'Trash is empty'
                        : query.isNotEmpty
                        ? 'No matching documents'
                        : 'No documents here yet.',
                  ),
                )
              : ListView.builder(
                  itemCount: visible.length,
                  itemBuilder: (context, i) {
                    final d = visible[i];
                    return ListTile(
                      leading: const Icon(Icons.description_outlined),
                      title: Text(displayTitle(d)),
                      subtitle: snippet(d, hits[d['id']]!),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => select(d),
                    );
                  },
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => expanded && bytes != null
      ? FullPreview(
          data: bytes!,
          title: selected!['name'],
          text: ['txt', 'csv'].contains(extension),
          page: page,
          pages: pages,
          changePage: (i) => perform('pdf', index: i),
          close: () => setState(() => expanded = false),
          lock: widget.lock,
          busy: busy,
          notice: notice,
        )
      : Scaffold(
          appBar: AppBar(
            backgroundColor: const Color(0xff102338),
            foregroundColor: Colors.white,
            title: const Text('MyBriefcase'),
            actions: [
              FilledButton.icon(
                onPressed: busy || token.isEmpty
                    ? null
                    : () => perform('import'),
                icon: const Icon(Icons.add),
                label: const Text('Import'),
              ),
              IconButton(
                tooltip: 'Create encrypted backup',
                icon: const Icon(Icons.backup_outlined),
                onPressed: busy || token.isEmpty
                    ? null
                    : () => perform('backup'),
              ),
              IconButton(
                tooltip: 'Lock vault',
                onPressed: widget.lock,
                icon: const Icon(Icons.lock_outline),
              ),
            ],
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1040),
              child: Column(
                children: [
                  if (busy) const LinearProgressIndicator(),
                  if (notice.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(notice),
                    ),
                  Expanded(
                    child: IgnorePointer(
                      ignoring: busy,
                      child: selected == null ? library() : detail(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
}
