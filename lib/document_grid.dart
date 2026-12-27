part of 'document_library.dart';

// A single worker keeps thumbnail decoding from competing with other
// thumbnails. Disposed cards are skipped before any vault read.
class _Thumbnails {
  final cache = <String, Uint8List?>{};
  Future<void> tail = Future.value();
  bool closed = false;
  Set<String> live = {};
  void sync(List docs) {
    live = {
      for (final d in docs)
        if (!d['trash']) d['id'] as String,
    };
    for (final id in cache.keys.where((id) => !live.contains(id)).toList()) {
      evict(id);
    }
  }

  void evict(String id) {
    final bytes = cache.remove(id);
    if (bytes != null) MemoryImage(bytes).evict();
  }

  void dispose() {
    closed = true;
    cache.clear();
    live.clear();
  }

  Future<Uint8List?> load(
    String id,
    Future<dynamic> Function() read,
    bool Function() visible,
  ) {
    final task = tail.then<Uint8List?>((_) async {
      if (closed || !live.contains(id) || !visible()) return null;
      if (cache.containsKey(id)) {
        final value = cache.remove(id);
        cache[id] = value;
        return value;
      }
      Uint8List? bytes;
      try {
        final result = await read();
        if (result is Uint8List && result.isNotEmpty) bytes = result;
      } catch (_) {
        // The original is still accessible if the thumbnail cannot be rendered.
      }
      if (closed || !live.contains(id)) return null;
      if (cache.length >= 32) evict(cache.keys.first);
      cache[id] = bytes;
      return bytes;
    });
    tail = task.then<void>((_) {});
    return task;
  }
}

class _Thumbnail extends StatefulWidget {
  const _Thumbnail({
    required super.key,
    required this.store,
    required this.id,
    required this.read,
    required this.fallback,
  });
  final _Thumbnails store;
  final String id;
  final Future<dynamic> Function() read;
  final Widget fallback;
  @override
  State<_Thumbnail> createState() => _ThumbnailState();
}

class _ThumbnailState extends State<_Thumbnail> {
  late final Future<Uint8List?> image = widget.store.load(
    widget.id,
    widget.read,
    () => mounted,
  );
  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
    future: image,
    builder: (_, snapshot) {
      final data = snapshot.data;
      if (data == null) return widget.fallback;
      return Image.memory(
        data,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => widget.fallback,
      );
    },
  );
}

extension GridCards on _DocumentLibraryState {
  Widget gridCard(Map d, MatchInfo hit) {
    final id = d['id'] as String;
    final name = d['name'] as String;
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    final marked = selecting && checked.contains(id);
    final star = d['favorite'] == true;
    final tone = switch (ext) {
      'pdf' => const Color(0xffa54032),
      'docx' => const Color(0xff285e99),
      'xlsx' || 'csv' => const Color(0xff12634f),
      _ => const Color(0xff43596f),
    };
    final text = trash ? '' : queue.text[id] ?? '';
    final fallback = text.isEmpty
        ? Icon(
            switch (ext) {
              'xlsx' || 'csv' => Icons.table_chart_outlined,
              'pdf' => Icons.picture_as_pdf_outlined,
              _ => Icons.description_outlined,
            },
            size: 42,
            color: tone,
          )
        : Container(
            width: 132,
            height: 128,
            color: Colors.white,
            padding: const EdgeInsets.all(10),
            child: Text(
              text.substring(0, text.length.clamp(0, 320)),
              maxLines: 8,
              overflow: TextOverflow.fade,
              style: TextStyle(fontSize: 9, height: 1.4, color: tone),
            ),
          );
    final visual =
        !trash &&
        const {
          'pdf',
          'jpg',
          'jpeg',
          'png',
          'bmp',
          'webp',
          'tiff',
          'tif',
        }.contains(ext);
    final session = token;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      elevation: 0,
      color: marked
          ? context.palette.secondaryContainer
          : context.palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: marked ? const Color(0xff12634f) : const Color(0xffdbe3df),
          width: marked ? 2 : 1,
        ),
      ),
      child: InkWell(
        onTap: () => selecting ? toggle(id) : select(d),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(
                    color: const Color(0xffedf1ef),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 10,
                        horizontal: 6,
                      ),
                      child: Center(
                        child: visual
                            ? _Thumbnail(
                                key: ValueKey(id),
                                id: id,
                                store: thumbnails,
                                read: () => widget.request({
                                  'action': 'thumbnail',
                                  'token': session,
                                  'id': id,
                                  'value': ext,
                                }),
                                fallback: fallback,
                              )
                            : fallback,
                      ),
                    ),
                  ),
                  if (ext.isNotEmpty)
                    Positioned(
                      left: 8,
                      bottom: 8,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 72),
                        decoration: BoxDecoration(
                          color: tone,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 3,
                        ),
                        child: Text(
                          ext.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  if (selecting || !trash)
                    Positioned(
                      right: 4,
                      top: 4,
                      child: Material(
                        color: Colors.white,
                        shape: const CircleBorder(),
                        child: selecting
                            ? Checkbox(
                                value: marked,
                                onChanged: (_) => toggle(id),
                              )
                            : IconButton(
                                tooltip: star
                                    ? tr('Remove from favorites')
                                    : tr('Add to favorites'),
                                onPressed: () => preference('favorite', id: id),
                                icon: Icon(
                                  star ? Icons.star : Icons.star_border,
                                  color: star
                                      ? const Color(0xffae701e)
                                      : const Color(0xff526660),
                                  size: 20,
                                ),
                              ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Tooltip(
                    message: name,
                    child: Text(
                      displayTitle(d),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 36,
                    child: DefaultTextStyle(
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: context.palette.onSurfaceVariant,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      child: snippet(d, hit),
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
