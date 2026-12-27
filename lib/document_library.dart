import 'file_drop_region.dart';
import 'brand.dart';
import 'dart:typed_data' show Endian;
import 'filters.dart';
import 'review_sheet.dart';
import 'search.dart';
import 'smart.dart';
import 'full_preview.dart';
import 'office.dart';
import 'office_view.dart';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';

import 'dart:async';
import 'suggestions.dart' show isoDate;
part 'organization.dart';
part 'document_grid.dart';
part 'filing.dart';

typedef LibraryCall = Future<dynamic> Function(Map<String, dynamic>);

class DocumentLibrary extends StatefulWidget {
  const DocumentLibrary({
    super.key,
    required this.lock,
    required this.request,
    this.onSessionSettings,
  });
  final VoidCallback lock;
  final LibraryCall request;
  final void Function(int, bool)? onSessionSettings;
  @override
  State<DocumentLibrary> createState() => _DocumentLibraryState();
}

class _DocumentLibraryState extends State<DocumentLibrary> {
  final search = TextEditingController();
  final searchFocus = FocusNode();
  bool home = true;
  bool grid = false;
  List relationships = [];
  Future<List<Candidate>>? comparisons;
  Map<String, dynamic>? undoMove;
  final thumbnails = _Thumbnails();
  final matches = <String, ({String body, MatchInfo? hit})>{};
  String? matchedQuery;

  Map options = {};
  final checked = <String>{};
  bool selecting = false, checking = false;
  String warning = '';
  Timer? timer;
  void resetBatch() {
    selecting = false;
    checked.clear();
  }

  void change(VoidCallback fn) => setState(fn);
  Criteria filters = {};
  List pins = [];
  Map searches = {};
  String? activeSearch;
  bool get inbox => filters.containsKey('pending');
  bool get starred => filters.containsKey('favorite');
  int get awaiting =>
      docs.where((d) => d['pending'] == true && !d['trash']).length;
  Map templates = {}, entities = {};

  List docs = [], catalogs = [];
  String token = '', notice = '', query = '';
  String? get catalog => filters['catalog'];
  bool expanded = false;
  bool trash = false, busy = false, confirmDelete = false;
  Map? selected;
  Uint8List? bytes;
  late final TextQueue queue = TextQueue(widget.request, () {
    if (mounted)
      setState(() {
        if (queue.pending.isEmpty) comparisons = null;
      });
  });
  int page = 0, pages = 0;
  bool opening = false;
  OfficeDocument? office;
  int activeSheet = 0;
  int previewSession = 0;
  final rendered = <int, Uint8List>{};
  final pendingPages = <int, Future<Uint8List>>{};

  void resetPreview() {
    office = null;
    activeSheet = 0;
    previewSession++;
    opening = false;
    pendingPages.clear();
    for (final image in rendered.values) {
      MemoryImage(image).evict();
    }
    rendered.clear();
  }

  Future<Uint8List> renderPage(int index) async {
    final session = previewSession;
    try {
      final Uint8List result = await send('pdf', index: index);
      final image = Uint8List.sublistView(result, 4);
      if (mounted && session == previewSession) {
        pages = ByteData.sublistView(result).getUint32(0, Endian.little);
        rendered[index] = image;
        if (rendered.length > 3) {
          final farthest = rendered.keys.reduce(
            (a, b) => (a - index).abs() > (b - index).abs() ? a : b,
          );
          MemoryImage(rendered.remove(farthest)!).evict();
        }
      }
      return image;
    } finally {
      if (session == previewSession) pendingPages.remove(index);
    }
  }

  Future<Uint8List> readPage(int index) =>
      pendingPages.putIfAbsent(index, () => renderPage(index));

  Future<void> prepareNext(int current) async {
    final next = current + 1;
    if (next >= pages ||
        rendered.containsKey(next) ||
        pendingPages.containsKey(next))
      return;
    final session = previewSession;
    try {
      final image = await readPage(next);
      if (mounted && session == previewSession)
        await precacheImage(MemoryImage(image), context, onError: (_, __) {});
    } catch (_) {
      // A foreground request can retry a failed speculative render.
    }
  }

  Future<void> showPage(int index) async {
    if (opening || busy) return;
    final session = previewSession;
    final pdf = extension == 'pdf';
    final cached = rendered[index];
    if (cached == null)
      setState(() {
        opening = true;
        notice = '';
      });
    try {
      final Uint8List image =
          cached ?? (pdf ? await readPage(index) : await send('preview'));
      if (!mounted || session != previewSession) return;
      setState(() {
        bytes = image;
        page = index;
        opening = false;
        notice = '';
      });
      if (pdf) unawaited(prepareNext(index));
    } catch (_) {
      if (mounted && session == previewSession)
        setState(() {
          opening = false;
          notice =
              'Preview unavailable. The document may be damaged or protected.';
        });
    }
  }

  @override
  void initState() {
    super.initState();
    perform('start');
    timer = Timer.periodic(const Duration(minutes: 1), (_) => checkDue());
  }

  @override
  void dispose() {
    timer?.cancel();
    resetPreview();
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    thumbnails.dispose();
    matches.clear();
    queue.dispose();
    search.dispose();
    searchFocus.dispose();
    super.dispose();
  }

  void clearSelection() {
    resetPreview();
    resetBatch();
    expanded = false;
    selected = null;
    comparisons = null;
    bytes = null;
    page = pages = 0;
  }

  void browse(
    String? value, {
    bool deleted = false,
    bool start = false,
    Criteria? criteria,
    String? saved,
  }) {
    setState(() {
      clearSelection();
      trash = deleted;
      home = start;
      filters = {if (value != null) 'catalog': value, ...?criteria};
      activeSearch = saved;
      query = filters.remove('query') ?? '';
      search.text = query;
      confirmDelete = false;

      notice = '';
    });
  }

  void update(Map data) {
    options = data['settings'] ?? {};
    if (data['settings'] != null)
      widget.onSessionSettings?.call(
        options['idle_minutes'] ?? 0,
        options['lock_hidden'] ?? false,
      );
    docs = data['docs'];
    relationships = data['relationships'] ?? [];
    comparisons = null;
    undoMove = null;
    pins = data['pins'] ?? [];
    searches = data['searches'] ?? {};
    templates = data['templates'] ?? {};
    entities = data['entities'] ?? {};
    catalogs = data['catalogs'];
    token = data['token'];
    matches.clear();
    thumbnails.sync(docs);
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
  Future<void> perform(
    String action, {
    String? value,
    int index = 0,
    List<String>? dropped,
  }) async {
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
        final files = dropped ?? (await send('pick') as List);
        int failed = 0, skipped = 0;
        for (final path in files) {
          if (!mounted) return;
          try {
            var result = await send('import', value: path);
            if (!mounted) return;
            if (result['duplicate'] != null) {
              if (!await keepCopy(result['duplicate'], path)) {
                skipped++;
                continue;
              }
              if (!mounted) return;
              result = await send('importCopy', value: path);
            }
            if (!mounted) return;
            update(result);
          } catch (_) {
            failed++;
          }
        }
        if (!mounted || files.isEmpty) return;
        browse(null);
        notice =
            '${files.length - failed - skipped} imported' +
            (skipped > 0 ? ' / $skipped skipped' : '') +
            (failed > 0
                ? ' · $failed failed. Choose readable files up to 64 MiB each. Folders are skipped.'
                : '');
      } else if (action == 'export') {
        final dest = await send('save', value: selected!['name']);
        if (dest == null || !mounted) return;
        await send('export', value: dest);
        notice = 'Unencrypted copy exported.';
      } else {
        final response = await send(action, value: value);
        if (!mounted) return;
        update(response);
        if (action == 'start')
          WidgetsBinding.instance.addPostFrameCallback((_) => checkDue());
        clearSelection();
        if (action == 'create') {
          browse(value!.trim());
        }
        if (action == 'deleteCatalog') browse(null);
      }
    } catch (_) {
      notice = switch (action) {
        'backup' =>
          'Backup failed. Choose a new filename outside the vault and check storage space and vault integrity.',
        'export' => 'Export failed. Choose a new filename outside the vault.',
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
    if (isOffice(doc['name'])) {
      loadOffice(doc['name']);
    } else if (extension == 'pdf') {
      showPage(0);
    } else if ([
      'txt',
      'csv',
      'jpg',
      'jpeg',
      'png',
      'webp',
    ].contains(extension)) {
      showPage(0);
    }
  }

  Future<void> loadOffice(String name) async {
    final session = previewSession;
    setState(() => opening = true);
    try {
      final Uint8List data = await send('preview');
      if (!mounted || session != previewSession) return;
      final parsed = await openOffice(data, name);
      if (mounted && session == previewSession) setState(() => office = parsed);
    } catch (_) {
      if (mounted && session == previewSession)
        setState(
          () => notice =
              'Office preview unavailable. The file may be protected, damaged or too large.',
        );
    } finally {
      if (mounted && session == previewSession) setState(() => opening = false);
    }
  }

  void openPreview() {
    final document = office;
    if (document == null) {
      setState(() => expanded = true);
      return;
    }
    final title = selected!['name'] as String;
    final lock = widget.lock;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OfficeView(
          document: document,
          initialSheet: activeSheet,
          title: title,
          lock: lock,
          full: true,
        ),
      ),
    );
  }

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
                final result = rendered[index] ?? await readPage(index);
                if (ctx.mounted) {
                  image = result;
                  unawaited(prepareNext(index));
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
    if (office != null)
      return MouseRegion(
        cursor: SystemMouseCursors.zoomIn,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: openPreview,
          child: OfficeView(
            document: office!,
            initialSheet: activeSheet,
            onSheet: (i) => activeSheet = i,
            title: selected!['name'],
            lock: widget.lock,
          ),
        ),
      );
    final data = bytes;
    if (data == null)
      return Text(opening ? 'Opening…' : 'No inline preview available.');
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
              cacheWidth: extension == 'pdf' ? null : 1600,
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
          history: docs,
          text: queue.text[doc['id']] ?? office?.text ?? '',
          latestText: () => queue.text[doc['id']] ?? office?.text ?? '',
          wordHeading: office?.heading,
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
              onPressed: () => editReminder(selected!),
              icon: const Icon(Icons.notifications_none),
              label: Text(
                selected!['reminder'] == null
                    ? 'Set reminder'
                    : 'Reminder ' + selected!['reminder']['date'],
              ),
            ),
            TextButton.icon(
              onPressed: opening ? null : review,
              icon: const Icon(Icons.edit_note),
              label: Text(
                selected!['pending'] == true
                    ? 'Review suggestions'
                    : 'Edit details',
              ),
            ),
            if (bytes != null || office != null)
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
        if (docs.length > 1) relationshipPanel(selected!),
        status(),
        const Divider(height: 28),
        if (pages > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                onPressed: opening || page == 0
                    ? null
                    : () => showPage(page - 1),
                icon: const Icon(Icons.chevron_left),
              ),
              Text('${page + 1} / $pages'),
              IconButton(
                onPressed: opening || page + 1 >= pages
                    ? null
                    : () => showPage(page + 1),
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

  bool get wide => MediaQuery.sizeOf(context).width >= 960;
  bool get dashboard => home && query.isEmpty;
  Criteria get criteria => {...filters, if (query.isNotEmpty) 'query': query};
  String get heading =>
      activeSearch ??
      (trash
          ? 'Trash'
          : dashboard
          ? 'Home'
          : query.isNotEmpty
          ? 'Search results'
          : inbox
          ? 'Inbox'
          : starred
          ? 'Favorites'
          : catalog == ''
          ? 'Unfiled'
          : catalog ?? 'All documents');
  void openSaved(String key) =>
      browse(null, criteria: Criteria.from(searches[key]), saved: key);

  Future<void> preference(
    String action, {
    String id = '',
    String value = '',
  }) async {
    if (busy) return;
    setState(() {
      busy = true;
      notice = '';
    });
    try {
      final result = await widget.request({
        'action': action,
        'id': id,
        'token': token,
        'value': value,
      });
      if (!mounted) return;
      setState(() {
        update(result);
        if (selected != null)
          selected = docs.firstWhere((d) => d['id'] == selected!['id']);
        if (action == 'configure' || action == 'reminder')
          WidgetsBinding.instance.addPostFrameCallback((_) => checkDue());
        if (action == 'saveSearch') {
          activeSearch = id;
          home = false;
          notice = 'Search saved';
        }
        if (action == 'removeSearch' && activeSearch == id) activeSearch = null;
      });
    } catch (_) {
      if (mounted)
        notice = action == 'saveSearch'
            ? 'Could not save search. Choose a unique name.'
            : 'Could not save this change.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> saveSearch() async {
    var label = '';
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save search'),
        content: TextField(
          autofocus: true,
          maxLength: 80,
          decoration: const InputDecoration(labelText: 'Collection name'),
          onChanged: (v) => label = v.trim(),
          onSubmitted: (v) {
            if (v.trim().isNotEmpty) Navigator.pop(ctx, v.trim());
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (label.isNotEmpty) Navigator.pop(ctx, label);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (mounted && result != null)
      await preference('saveSearch', id: result, value: jsonEncode(criteria));
  }

  Future<void> removeSaved(String key) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove “' + key + '”?'),
        content: const Text('All documents will stay in the vault.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (mounted && ok == true) await preference('removeSearch', id: key);
  }

  Future<void> filter() async {
    final spec = await chooseFilters(
      context,
      filters,
      docs,
      catalogs,
      entities,
      templates,
    );
    if (spec != null && mounted)
      browse(null, criteria: {...spec, 'query': query});
  }

  Future<void> newCatalog() async {
    var label = '';
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New catalog'),
        content: TextField(
          autofocus: true,
          maxLength: 80,
          decoration: const InputDecoration(labelText: 'Catalog name'),
          onChanged: (v) => label = v.trim(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (label.isNotEmpty) Navigator.pop(ctx, label);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
    if (mounted && result != null) await perform('create', value: result);
  }

  List<({String label, IconData icon, VoidCallback tap, bool active})>
  get destinations => [
    (
      label: 'Home',
      icon: Icons.home_outlined,
      tap: () => browse(null, start: true),
      active: dashboard,
    ),
    (
      label: 'All documents',
      icon: Icons.description_outlined,
      tap: () => browse(null),
      active: !home && !trash && filters.isEmpty && query.isEmpty,
    ),
    (
      label: 'Inbox ($awaiting)',
      icon: Icons.inbox_outlined,
      tap: () => browse(null, criteria: {'pending': '1'}),
      active: inbox,
    ),
    (
      label: 'Favorites',
      icon: Icons.star_outline,
      tap: () => browse(null, criteria: {'favorite': '1'}),
      active: starred,
    ),
    (
      label: 'Trash',
      icon: Icons.delete_outline,
      tap: () => browse(null, deleted: true),
      active: trash,
    ),
  ];
  Widget sidebar() {
    Widget item(
      String label,
      IconData icon,
      VoidCallback tap,
      bool on, {
      Widget? trailing,
    }) => ListTile(
      dense: true,
      minTileHeight: 46,
      horizontalTitleGap: 10,
      minLeadingWidth: 22,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      selected: on,
      selectedTileColor: const Color(0xff164957),
      selectedColor: mint,
      iconColor: Colors.white70,
      textColor: Colors.white,
      leading: Icon(icon, size: 20),
      title: Text(
        label,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 14,
          fontWeight: on ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
      trailing: trailing,
      onTap: tap,
    );
    Widget section(String label) => Padding(
      padding: const EdgeInsets.fromLTRB(12, 20, 0, 8),
      child: Text(
        label,
        style: const TextStyle(
          color: Color(0xffb5c5d5),
          fontWeight: FontWeight.w600,
          fontSize: 12,
          letterSpacing: 1.2,
        ),
      ),
    );
    return Material(
      color: ink,
      child: SizedBox(
        width: 238,
        child: IgnorePointer(
          ignoring: busy,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
            children: [
              for (final d in destinations)
                item(d.label, d.icon, d.tap, d.active && activeSearch == null),
              section('CATALOGS'),
              destination(
                '',
                item(
                  'Unfiled',
                  Icons.folder_open_outlined,
                  () => browse(''),
                  catalog == '',
                ),
              ),
              for (final c in catalogs)
                destination(
                  c,
                  item(
                    c,
                    Icons.folder_outlined,
                    () => browse(c),
                    catalog == c && activeSearch == null,
                    trailing: pins.contains(c)
                        ? const Icon(Icons.push_pin, size: 15)
                        : null,
                  ),
                ),
              item(
                'New catalog',
                Icons.create_new_folder_outlined,
                newCatalog,
                false,
              ),
              if (searches.isNotEmpty) section('SMART COLLECTIONS'),
              for (final key in searches.keys)
                item(
                  key,
                  Icons.bookmark_border,
                  () => openSaved(key),
                  activeSearch == key,
                  trailing: IconButton(
                    tooltip: 'Remove saved search',
                    constraints: const BoxConstraints.tightFor(
                      width: 30,
                      height: 36,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: () => removeSaved(key),
                    icon: const Icon(Icons.close, size: 16),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget compactNav() => Column(
    children: [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final d in destinations.take(3))
              TextButton(onPressed: d.tap, child: Text(d.label)),
          ],
        ),
      ),
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final d in destinations.skip(3))
            TextButton(onPressed: d.tap, child: Text(d.label)),
          PopupMenuButton<String>(
            tooltip: 'Catalogs',
            onSelected: (key) {
              if (key == 'new') {
                newCatalog();
              } else {
                browse(key.substring(1));
              }
            },
            itemBuilder: (_) => [
              for (final c in ['', ...catalogs])
                PopupMenuItem(
                  value: '/' + c,
                  child: Text(c == '' ? 'Unfiled' : c),
                ),
              const PopupMenuItem(value: 'new', child: Text('New catalog')),
            ],
            icon: const Icon(Icons.folder_outlined),
          ),
          if (searches.isNotEmpty)
            PopupMenuButton<String>(
              tooltip: 'Smart collections',
              onSelected: openSaved,
              itemBuilder: (_) => [
                for (final key in searches.keys)
                  PopupMenuItem(value: key, child: Text(key)),
              ],
              icon: const Icon(Icons.bookmarks_outlined),
            ),
        ],
      ),
    ],
  );
  Widget sectionTitle(String value) => Text(
    value,
    style: const TextStyle(
      letterSpacing: -.4,
      fontSize: 19,
      color: Color(0xff102338),
      fontWeight: FontWeight.bold,
    ),
  );
  Widget homePanel() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (wide) ...[
        Row(
          children: [
            const Expanded(
              child: Text(
                'Your library',
                style: TextStyle(
                  color: ink,
                  fontWeight: FontWeight.w700,
                  fontSize: 28,
                  letterSpacing: -.9,
                ),
              ),
            ),
            const Icon(Icons.shield_outlined, size: 16, color: green),
            const SizedBox(width: 6),
            const Text(
              'Local vault',
              style: TextStyle(fontWeight: FontWeight.w500, color: green),
            ),
          ],
        ),
        const SizedBox(height: 16),
      ],
      ...deadlinePanel(),
      if (awaiting > 0)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Material(
            color: const Color(0xffd9f6ec),
            borderRadius: BorderRadius.circular(14),
            child: ListTile(
              leading: const Icon(
                Icons.inbox_outlined,
                color: Color(0xff066348),
              ),
              title: Text(
                awaiting == 1
                    ? '1 document to review'
                    : '$awaiting documents to review',
              ),
              trailing: const Icon(Icons.arrow_forward_rounded, color: green),
              onTap: destinations[2].tap,
            ),
          ),
        ),
      sectionTitle('Pinned catalogs'),
      const SizedBox(height: 10),
      if (pins.isEmpty)
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton.icon(
              onPressed: catalogs.isEmpty ? newCatalog : () => pinPicker(),
              icon: const Icon(Icons.add),
              label: Text(catalogs.isEmpty ? 'New catalog' : 'Pin a catalog'),
            ),
          ],
        )
      else
        Wrap(
          spacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          runSpacing: 8,
          children: [
            for (final (index, c) in pins.indexed)
              _PinnedFolder(
                label: c,
                count: docs
                    .where((d) => !d['trash'] && d['catalog'] == c)
                    .length,
                index: index,
                onTap: () => browse(c),
              ),
            if (pins.length < catalogs.length)
              IconButton(
                tooltip: 'Pin a catalog',
                onPressed: pinPicker,
                icon: const Icon(Icons.add),
              ),
          ],
        ),
      const SizedBox(height: 16),
      sectionTitle('Recent documents'),
      const SizedBox(height: 8),
    ],
  );
  Future<void> pinPicker() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Pin a catalog'),
        children: [
          for (final c in catalogs.where((v) => !pins.contains(v)))
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, c),
              child: Text(c),
            ),
        ],
      ),
    );
    if (mounted && choice != null) await preference('pin', value: choice);
  }

  String describe(String key, String value) => switch (key) {
    'pending' => 'Awaiting review',
    'favorite' => 'Starred',
    'issuer' => 'Issuer / ' + value,
    'entity' => entities[value]?['name'] ?? 'Related entity',
    'catalog' => value.isEmpty ? 'Unfiled' : value,
    'dateField' => value,
    'from' => 'From ' + value,
    'until' => 'Through ' + value,
    'min' => 'Minimum ' + value,
    'max' => 'Maximum ' + value,
    _ => value,
  };
  void focusSearch() {
    if (busy) return;
    if (selected != null) browse(null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      searchFocus.requestFocus();
      search.selection = TextSelection(
        baseOffset: 0,
        extentOffset: search.text.length,
      );
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  MatchInfo? searchHit(Map d, String id) {
    final body = trash ? '' : queue.text[id] ?? '';
    final cached = matches[id];
    if (cached != null && identical(cached.body, body)) return cached.hit;
    final hit = matchText(
      trash ? d['name'] : [displayTitle(d), d['name']].join(' '),
      trash ? d['catalog'] : [d['catalog'], metadata(d, entities)].join(' '),
      body,
      query,
    );
    matches[id] = (body: body, hit: hit);
    return hit;
  }

  Widget library() {
    if (matchedQuery != query) {
      matches.clear();
      matchedQuery = query;
    }
    final visible = <dynamic>[];
    final hits = <String, MatchInfo>{};
    for (final d in docs) {
      if (d['trash'] != trash ||
          (filters.isNotEmpty && !matchesFilters(d, filters)))
        continue;
      final id = d['id'];
      final hit = query.isEmpty ? const MatchInfo(0, -1, 0) : searchHit(d, id);
      if (hit != null) {
        visible.add(d);
        hits[id] = hit;
      }
      if (dashboard && visible.length == 6) break;
    }
    if (query.isNotEmpty)
      visible.sort(
        (a, b) => hits[b['id']]!.score.compareTo(hits[a['id']]!.score),
      );
    final pinned = pins.contains(catalog);
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            wide ? 28 : 12,
            wide ? 24 : 12,
            wide ? 24 : 12,
            wide ? 14 : 6,
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: search,
                  focusNode: searchFocus,
                  onChanged: (v) => setState(() {
                    resetBatch();
                    query = v.trim().toLowerCase();
                    activeSearch = null;
                  }),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: trash ? 'Search filenames' : 'Search documents',
                    suffixIcon: query.isEmpty
                        ? (wide
                              ? const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 14),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'Ctrl + K',
                                        style: TextStyle(
                                          color: muted,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : null)
                        : IconButton(
                            tooltip: 'Clear search',
                            onPressed: () {
                              resetBatch();
                              search.clear();
                              setState(() {
                                query = '';
                                activeSearch = null;
                              });
                            },
                            icon: const Icon(Icons.clear),
                          ),
                  ),
                ),
              ),
              IconButton(
                tooltip: grid ? 'List view' : 'Grid view',
                onPressed: () => setState(() => grid = !grid),
                icon: Icon(
                  grid ? Icons.view_list_outlined : Icons.grid_view_rounded,
                ),
              ),
              if (visible.isNotEmpty || selecting)
                IconButton(
                  tooltip: selecting ? 'Cancel selection' : 'Select documents',
                  onPressed: () => setState(() {
                    if (selecting) {
                      resetBatch();
                    } else {
                      selecting = true;
                    }
                  }),
                  icon: Icon(selecting ? Icons.close : Icons.checklist),
                ),
              if (!trash)
                IconButton(
                  tooltip: 'Filters',
                  onPressed: filter,
                  icon: const Icon(Icons.tune),
                ),
              if (!trash && criteria.isNotEmpty)
                IconButton(
                  tooltip: 'Save search',
                  onPressed: saveSearch,
                  icon: const Icon(Icons.bookmark_add_outlined),
                ),
            ],
          ),
        ),
        if (!wide) compactNav(),
        if (selecting) batchBar(visible),
        if (queue.active != null)
          Text(
            'Indexing locally · ' +
                (queue.pending.length + 1).toString() +
                ' remaining',
          ),
        Expanded(
          child: LayoutBuilder(
            builder: (_, box) {
              final inset = wide ? 28.0 : 16.0;
              final columns = grid
                  ? ((box.maxWidth - 2 * inset + 12) / 176).floor().clamp(1, 5)
                  : 1;
              final rows = (visible.length / columns).ceil();
              return ListView.builder(
                key: PageStorageKey([heading, catalog, trash, grid].join('/')),
                padding: EdgeInsets.fromLTRB(
                  wide ? 28 : 16,
                  8,
                  wide ? 28 : 16,
                  28,
                ),
                itemCount: rows + 2,
                itemBuilder: (_, i) {
                  if (i == 0)
                    return dashboard
                        ? homePanel()
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(child: sectionTitle(heading)),
                                  if (!wide && activeSearch != null)
                                    IconButton(
                                      tooltip: 'Remove saved search',
                                      onPressed: () =>
                                          removeSaved(activeSearch!),
                                      icon: const Icon(
                                        Icons.bookmark_remove_outlined,
                                      ),
                                    ),
                                  if (catalog != null && catalog != '') ...[
                                    IconButton(
                                      tooltip: pinned
                                          ? 'Unpin catalog'
                                          : 'Pin catalog',
                                      onPressed: () =>
                                          preference('pin', value: catalog!),
                                      icon: Icon(
                                        pinned
                                            ? Icons.push_pin
                                            : Icons.push_pin_outlined,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Delete catalog',
                                      onPressed: () => setState(
                                        () => confirmDelete = !confirmDelete,
                                      ),
                                      icon: const Icon(Icons.delete_outline),
                                    ),
                                  ],
                                ],
                              ),
                              if (confirmDelete)
                                Wrap(
                                  children: [
                                    TextButton(
                                      onPressed: () => perform(
                                        'deleteCatalog',
                                        value: catalog,
                                      ),
                                      child: const Text(
                                        'Delete catalog and its saved searches. Keep documents in Unfiled.',
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () =>
                                          setState(() => confirmDelete = false),
                                      child: const Text('Cancel'),
                                    ),
                                  ],
                                ),
                              Wrap(
                                spacing: 6,
                                children: [
                                  for (final e in filters.entries)
                                    InputChip(
                                      label: Text(describe(e.key, e.value)),
                                      onDeleted: () => setState(() {
                                        filters.remove(e.key);
                                        activeSearch = null;
                                        confirmDelete = false;
                                      }),
                                    ),
                                ],
                              ),
                              Text(
                                visible.length == 1
                                    ? '1 document'
                                    : '${visible.length} documents',
                              ),
                            ],
                          );
                  if (i > rows)
                    return visible.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.all(24),
                            child: Center(
                              child: Text(
                                busy
                                    ? 'Loading…'
                                    : trash
                                    ? 'Trash is empty'
                                    : criteria.isNotEmpty
                                    ? 'No matching documents'
                                    : 'Import a document to get started.',
                              ),
                            ),
                          )
                        : dashboard
                        ? TextButton(
                            onPressed: () => browse(null),
                            child: const Text('View all documents'),
                          )
                        : const SizedBox.shrink();
                  if (grid) {
                    final start = (i - 1) * columns;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: SizedBox(
                        height: 236,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var n = start; n < start + columns; n++) ...[
                              if (n > start) const SizedBox(width: 12),
                              Expanded(
                                child: n >= visible.length
                                    ? const SizedBox.shrink()
                                    : draggableDoc(
                                        visible[n],
                                        visible,
                                        gridCard(
                                          visible[n],
                                          hits[visible[n]['id']]!,
                                        ),
                                      ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  }
                  final d = visible[i - 1];
                  final star = d['favorite'] == true;
                  return draggableDoc(
                    d,
                    visible,
                    Column(
                      children: [
                        ListTile(
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: wide ? 16 : 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.vertical(
                              top: i == 1
                                  ? const Radius.circular(14)
                                  : Radius.zero,
                              bottom: i == visible.length
                                  ? const Radius.circular(14)
                                  : Radius.zero,
                            ),
                          ),
                          tileColor: Colors.white,
                          hoverColor: const Color(0xffe8f7f2),
                          subtitleTextStyle: const TextStyle(
                            fontFamily: 'Segoe UI',
                            fontSize: 13,
                            height: 1.45,
                            color: muted,
                          ),
                          leading: selecting
                              ? Checkbox(
                                  value: checked.contains(d['id']),
                                  onChanged: (_) => toggle(d['id']),
                                )
                              : FileBadge(d['name']),
                          title: Text(
                            displayTitle(d),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: snippet(d, hits[d['id']]!),
                          trailing: selecting
                              ? null
                              : trash
                              ? const Icon(Icons.chevron_right)
                              : IconButton(
                                  tooltip: star
                                      ? 'Remove from favorites'
                                      : 'Add to favorites',
                                  onPressed: () =>
                                      preference('favorite', id: d['id']),
                                  icon: Icon(
                                    star ? Icons.star : Icons.star_border,
                                    color: star
                                        ? const Color(0xffae701e)
                                        : const Color(0xff61716e),
                                  ),
                                ),
                          onTap: () => selecting ? toggle(d['id']) : select(d),
                        ),
                        if (i != visible.length)
                          const Divider(height: 1, color: edge),
                      ],
                    ),
                  );
                },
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
          changePage: (i) => showPage(i),
          close: () => setState(() => expanded = false),
          lock: widget.lock,
          busy: busy || opening,
          notice: notice,
        )
      : FileDropRegion(
          enabled: token.isNotEmpty && !busy,
          onFiles: (files) => perform('import', dropped: files),
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.keyK, control: true):
                  focusSearch,
              const SingleActivator(LogicalKeyboardKey.keyK, meta: true):
                  focusSearch,
            },
            child: Focus(
              autofocus: true,
              child: Scaffold(
                appBar: AppBar(
                  backgroundColor: Colors.white,
                  foregroundColor: ink,
                  toolbarHeight: wide ? 72 : 60,
                  titleSpacing: wide ? 22 : 12,
                  shape: const Border(bottom: BorderSide(color: edge)),
                  title: const BrandHeader(),
                  actions: [
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: green,
                        foregroundColor: Colors.white,
                        padding: EdgeInsets.symmetric(
                          horizontal: wide ? 20 : 12,
                          vertical: 12,
                        ),
                      ),
                      onPressed: busy || token.isEmpty
                          ? null
                          : () => perform('import'),
                      icon: const Icon(Icons.add),
                      label: const Text('Import'),
                    ),
                    SizedBox(width: wide ? 16 : 4),
                    IconButton(
                      tooltip: 'Create encrypted backup',
                      icon: const Icon(Icons.backup_outlined),
                      onPressed: busy || token.isEmpty
                          ? null
                          : () => perform('backup'),
                    ),
                    IconButton(
                      tooltip: 'Vault settings',
                      onPressed: busy || token.isEmpty ? null : settingsDialog,
                      icon: const Icon(Icons.settings_outlined),
                    ),
                    IconButton(
                      tooltip: 'Lock vault',
                      onPressed: widget.lock,
                      icon: const Icon(Icons.lock_outline),
                    ),
                    SizedBox(width: wide ? 18 : 4),
                  ],
                ),
                body: Row(
                  children: [
                    if (wide) sidebar(),
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1040),
                          child: Column(
                            children: [
                              if (busy || opening)
                                const LinearProgressIndicator(),
                              if (warning.isNotEmpty) Text(warning),
                              if (undoMove != null)
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      undoMove!.length.toString() + ' moved',
                                    ),
                                    TextButton(
                                      onPressed: busy
                                          ? null
                                          : () => perform(
                                              'file',
                                              value: jsonEncode(undoMove),
                                            ),
                                      child: const Text('Undo'),
                                    ),
                                  ],
                                ),
                              if (notice.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: Text(notice),
                                ),
                              Expanded(
                                child: IgnorePointer(
                                  ignoring: busy,
                                  child: selected == null
                                      ? library()
                                      : detail(),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
}

class _PinnedFolder extends StatelessWidget {
  const _PinnedFolder({
    required this.label,
    required this.count,
    required this.index,
    required this.onTap,
  });
  final String label;
  final int count, index;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    const colors = [
      green,
      Color(0xff4764aa),
      Color(0xff996324),
      Color(0xff765299),
    ];
    final tone = colors[index % colors.length];
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: ink,
        side: const BorderSide(color: edge),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: tone.withValues(alpha: .1),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(Icons.folder_rounded, size: 19, color: tone),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(label, overflow: TextOverflow.ellipsis, maxLines: 1),
          ),
          const SizedBox(width: 14),
          Text(
            count.toString(),
            style: const TextStyle(color: muted, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
