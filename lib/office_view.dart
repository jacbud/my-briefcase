import 'appearance.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'office.dart';

class OfficeView extends StatefulWidget {
  const OfficeView({
    super.key,
    required this.document,
    required this.title,
    required this.lock,
    this.full = false,
    this.initialSheet = 0,
    this.onSheet,
  });
  final OfficeDocument document;
  final String title;
  final VoidCallback lock;
  final bool full;
  final int initialSheet;
  final ValueChanged<int>? onSheet;
  @override
  State<OfficeView> createState() => _OfficeState();
}

class _OfficeState extends State<OfficeView> {
  late int selected = widget.initialSheet;
  double scale = 1;
  OfficeDocument get doc => widget.document;
  static const ink = Color(0xff143f37);
  static const tint = Color(0xffe6f0eb);

  Widget picture(Uint8List data) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Image.memory(
      data,
      cacheWidth: 1200,
      fit: BoxFit.contain,
      height: 260 * scale,
      errorBuilder: (_, __, ___) => Text(tr('Image unavailable')),
    ),
  );
  Widget paragraph(Paragraph p) => Text.rich(
    TextSpan(
      children: [
        for (final r in p.runs)
          if (r.image != null)
            WidgetSpan(child: picture(r.image!))
          else
            TextSpan(
              text: r.text,
              style: TextStyle(
                fontWeight: r.bold ? FontWeight.bold : null,
                fontStyle: r.italic ? FontStyle.italic : null,
                decoration: r.underline ? TextDecoration.underline : null,
              ),
            ),
      ],
    ),
    style: TextStyle(
      color: p.heading ? ink : const Color(0xff222e39),
      fontSize: (p.heading ? 22 : 16) * scale,
      fontWeight: p.heading ? FontWeight.w700 : FontWeight.normal,
      height: 1.45,
    ),
  );
  Widget word() {
    if (doc.blocks.isEmpty)
      return Center(child: Text(tr('No readable paragraphs')));
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
        child: ColoredBox(
          color: Colors.white,
          child: ListView.builder(
            primary: false,
            padding: EdgeInsets.all(widget.full ? 32 : 16),
            itemCount: doc.blocks.length,
            itemBuilder: (c, i) {
              final row = doc.blocks[i];
              if (row.length == 1)
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: row.first.map(paragraph).toList(),
                  ),
                );
              final width = (row.length * 148 * scale)
                  .clamp(0, 20000)
                  .toDouble();
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: width,
                  child: Table(
                    border: TableBorder.all(color: const Color(0xffcedad5)),
                    children: [
                      TableRow(
                        children: [
                          for (final cell in row)
                            Padding(
                              padding: const EdgeInsets.all(8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: cell.map(paragraph).toList(),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget sheet(Sheet data) {
    if (data.rows.isEmpty) return Center(child: Text(tr('Empty sheet')));
    final keys = data.rows.keys.toList();
    final w = 156 * scale, h = 38 * scale, gutter = 78 * scale;
    Widget cell(String value, double width, {bool heading = false}) =>
        Container(
          width: width,
          height: h,
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: heading ? tint : Colors.white,
            border: Border.all(color: const Color(0xffdce6e2), width: 0.5),
          ),
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14 * scale,
              color: ink,
              fontWeight: heading ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        );
    return _SheetScroll(
      key: ValueKey(selected),
      width: gutter + w * data.columns,
      builder: (offset, viewport) {
        final first =
            ((offset - gutter) / w).floor().clamp(0, data.columns - 1) + 1;
        final last = ((offset + viewport) / w).ceil().clamp(
          first,
          data.columns,
        );
        Widget row(int? number) => SizedBox(
          height: h,
          child: Stack(
            children: [
              cell(number?.toString() ?? '', gutter, heading: true),
              for (int col = first; col <= last; col++)
                Positioned(
                  left: gutter + (col - 1) * w,
                  child: number == null
                      ? cell(columnName(col), w, heading: true)
                      : InkWell(
                          onTap: widget.full
                              ? () {
                                  final value = data.rows[number]![col];
                                  if (value != null)
                                    showDialog<void>(
                                      context: context,
                                      builder: (c) => AlertDialog(
                                        scrollable: true,
                                        title: Text(
                                          columnName(col) + number.toString(),
                                        ),
                                        content: SelectableText(value),
                                        actions: [
                                          TextButton(
                                            onPressed: () => Navigator.pop(c),
                                            child: Text(tr('Close')),
                                          ),
                                        ],
                                      ),
                                    );
                                }
                              : null,
                          child: cell(data.rows[number]![col] ?? '', w),
                        ),
                ),
            ],
          ),
        );
        return Column(
          children: [
            row(null),
            Expanded(
              child: ListView.builder(
                primary: false,
                itemExtent: h,
                itemCount: keys.length,
                itemBuilder: (_, i) => row(keys[i]),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = Material(
      color: const Color(0xfff0f3f2),
      child: Column(
        children: [
          if (doc.sheets.isNotEmpty)
            Container(
              color: Colors.white,
              height: 50,
              child: ListView.separated(
                primary: false,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                itemCount: doc.sheets.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) => ChoiceChip(
                  label: Text(doc.sheets[i].name),
                  selected: selected == i,
                  onSelected: (_) {
                    setState(() => selected = i);
                    widget.onSheet?.call(i);
                  },
                ),
              ),
            ),
          Expanded(
            child: doc.sheets.isEmpty ? word() : sheet(doc.sheets[selected]),
          ),
          if (doc.truncated)
            Text(tr('Search covers the first 512 KiB of text.')),
          if (widget.full)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: tr('Zoom out'),
                  onPressed: scale <= 0.5
                      ? null
                      : () => setState(() => scale -= 0.25),
                  icon: Icon(Icons.remove),
                ),
                TextButton(
                  onPressed: () => setState(() => scale = 1),
                  child: Text((scale * 100).round().toString() + '%'),
                ),
                IconButton(
                  tooltip: tr('Zoom in'),
                  onPressed: scale >= 3
                      ? null
                      : () => setState(() => scale += 0.25),
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
        ],
      ),
    );
    if (!widget.full) return SizedBox(height: 380, child: body);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.pop(context),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(
            backgroundColor: const Color(0xff102338),
            foregroundColor: Colors.white,
            leading: IconButton(
              tooltip: tr('Close preview'),
              icon: Icon(Icons.close),
              onPressed: () => Navigator.pop(context),
            ),
            title: Text(widget.title),
            actions: [
              IconButton(
                tooltip: tr('Lock vault'),
                onPressed: widget.lock,
                icon: const Icon(Icons.lock_outline),
              ),
            ],
          ),
          body: body,
        ),
      ),
    );
  }
}

// Build only visible columns, even when a sheet has a distant populated cell.
class _SheetScroll extends StatefulWidget {
  const _SheetScroll({super.key, required this.width, required this.builder});
  final double width;
  final Widget Function(double, double) builder;
  @override
  State<_SheetScroll> createState() => _SheetScrollState();
}

class _SheetScrollState extends State<_SheetScroll> {
  final scroll = ScrollController();
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) => Scrollbar(
      controller: scroll,
      thumbVisibility: widget.width > box.maxWidth,
      notificationPredicate: (n) => n.metrics.axis == Axis.horizontal,
      child: SingleChildScrollView(
        controller: scroll,
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: widget.width,
          child: ListenableBuilder(
            listenable: scroll,
            builder: (_, __) => widget.builder(
              scroll.hasClients ? scroll.offset : 0,
              box.maxWidth,
            ),
          ),
        ),
      ),
    ),
  );
}
