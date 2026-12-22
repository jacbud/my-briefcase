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
  List docs = [], catalogs = [];
  String token = '', notice = '', query = '';
  String? catalog;
  bool expanded = false;
  bool trash = false, busy = false, adding = false, confirmDelete = false;
  Map? selected;
  Uint8List? bytes;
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
    catalogs = data['catalogs'];
    token = data['token'];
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
      if (action == 'import') {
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

  Widget preview() {
    final data = bytes;
    if (data == null)
      return Text(busy ? 'Opening…' : 'No inline preview available.');
    if (['txt', 'csv'].contains(extension)) {
      return SelectableText(
        utf8.decode(data.take(65536).toList(), allowMalformed: true) +
            (data.length > 65536 ? '\n… Preview truncated' : ''),
      );
    }
    return SizedBox(
      height: 380,
      child: InteractiveViewer(
        child: Image.memory(
          data,
          cacheWidth: 1600,
          fit: BoxFit.contain,
          errorBuilder: (_, e, s) => const Text('Cannot display this image.'),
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
      Text(selected!['name'], style: Theme.of(context).textTheme.headlineSmall),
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
          decoration: const InputDecoration(labelText: 'Catalog'),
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
            if (bytes != null)
              FilledButton.icon(
                onPressed: () => setState(() => expanded = true),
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
  Widget library() {
    final visible = docs
        .where(
          (d) =>
              d['trash'] == trash &&
              (catalog == null || catalog == d['catalog']) &&
              d['name'].toString().toLowerCase().contains(query),
        )
        .toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            controller: search,
            onChanged: (v) => setState(() => query = v.trim().toLowerCase()),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Search filenames',
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              const SizedBox(width: 16),
              for (final c in [null, '', ...catalogs])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(c == '' ? 'Unfiled' : c ?? 'All documents'),
                    selected: !trash && catalog == c,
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
                    decoration: const InputDecoration(
                      labelText: 'Catalog name',
                    ),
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
                      title: Text(d['name']),
                      subtitle: Text(
                        d['catalog'] == '' ? 'Unfiled' : d['catalog'],
                      ),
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
