import 'appearance.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class FullPreview extends StatefulWidget {
  const FullPreview({
    super.key,
    required this.data,
    required this.title,
    required this.text,
    required this.page,
    required this.pages,
    required this.changePage,
    required this.close,
    required this.lock,
    required this.busy,
    required this.notice,
  });
  final Uint8List data;
  final String title, notice;
  final bool text, busy;
  final int page, pages;
  final ValueChanged<int> changePage;
  final VoidCallback close, lock;
  @override
  State<FullPreview> createState() => _FullPreviewState();
}

class _FullPreviewState extends State<FullPreview> {
  final transform = TransformationController();
  double zoom = 1;
  late final String content = widget.text
      ? utf8.decode(widget.data.take(65536).toList(), allowMalformed: true) +
            (widget.data.length > 65536 ? '\n… Preview truncated' : '')
      : '';
  @override
  void dispose() {
    transform.dispose();
    super.dispose();
  }

  void resize(double desired, Size size) {
    final next = desired.clamp(
      widget.text ? 0.75 : 1.0,
      widget.text ? 4.0 : 8.0,
    );
    if (!widget.text) {
      final focus = transform.toScene(size.center(Offset.zero));
      final dx = (size.width / 2 - focus.dx * next).clamp(
        size.width * (1 - next),
        0.0,
      );
      final dy = (size.height / 2 - focus.dy * next).clamp(
        size.height * (1 - next),
        0.0,
      );
      transform.value = Matrix4.identity()
        ..translate(dx, dy)
        ..scale(next);
    }
    setState(() => zoom = next);
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {const SingleActivator(LogicalKeyboardKey.escape): widget.close},
    child: Focus(
      autofocus: true,
      child: Scaffold(
        backgroundColor: const Color(0xff202d3b),
        appBar: AppBar(
          backgroundColor: const Color(0xff102338),
          foregroundColor: Colors.white,
          leading: IconButton(
            tooltip: tr('Close preview'),
            icon: Icon(Icons.close),
            onPressed: widget.close,
          ),
          title: Text(widget.title, overflow: TextOverflow.ellipsis),
          actions: [
            IconButton(
              tooltip: tr('Lock vault'),
              icon: const Icon(Icons.lock_outline),
              onPressed: widget.lock,
            ),
          ],
        ),
        body: LayoutBuilder(
          builder: (context, box) {
            final controls = box.maxWidth < 460 && widget.pages > 1
                ? 96.0
                : 48.0;
            final size = Size(
              box.maxWidth,
              (box.maxHeight - controls).clamp(0.0, box.maxHeight),
            );
            return Column(
              children: [
                Material(
                  color: const Color(0xfffaf8f3),
                  child: SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (widget.pages > 1)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: tr('Previous page'),
                                onPressed: widget.busy || widget.page == 0
                                    ? null
                                    : () => widget.changePage(widget.page - 1),
                                icon: Icon(Icons.chevron_left),
                              ),
                              Text('${widget.page + 1} / ${widget.pages}'),
                              IconButton(
                                tooltip: tr('Next page'),
                                onPressed:
                                    widget.busy ||
                                        widget.page + 1 >= widget.pages
                                    ? null
                                    : () => widget.changePage(widget.page + 1),
                                icon: Icon(Icons.chevron_right),
                              ),
                            ],
                          ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: tr('Zoom out'),
                              onPressed: () => resize(zoom / 1.25, size),
                              icon: Icon(Icons.remove),
                            ),
                            Text('${(100 * zoom).round()}%'),
                            IconButton(
                              tooltip: tr('Zoom in'),
                              onPressed: () => resize(zoom * 1.25, size),
                              icon: Icon(Icons.add),
                            ),
                            IconButton(
                              tooltip: tr('Reset zoom'),
                              onPressed: () => resize(1, size),
                              icon: const Icon(Icons.fit_screen_outlined),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                if (widget.busy) const LinearProgressIndicator(),
                if (widget.notice.isNotEmpty)
                  Text(
                    widget.notice,
                    style: const TextStyle(color: Colors.white),
                  ),
                Expanded(
                  child: widget.text
                      ? Container(
                          color: Colors.white,
                          width: double.infinity,
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(24),
                            child: SelectableText(
                              content,
                              style: TextStyle(
                                color: Colors.black87,
                                fontSize: 16 * zoom,
                                height: 1.5,
                              ),
                            ),
                          ),
                        )
                      : InteractiveViewer(
                          transformationController: transform,
                          maxScale: 8,
                          onInteractionUpdate: (_) => setState(
                            () => zoom = transform.value.getMaxScaleOnAxis(),
                          ),
                          child: SizedBox.expand(
                            child: Image.memory(
                              widget.data,
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.medium,
                              errorBuilder: (_, e, s) => Center(
                                child: Text(
                                  tr('Cannot display this image.'),
                                  style: TextStyle(color: Colors.white),
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}
