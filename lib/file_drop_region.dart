import 'appearance.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Only the live, unlocked document library owns the desktop drop channel.
class FileDropRegion extends StatefulWidget {
  const FileDropRegion({
    super.key,
    required this.enabled,
    required this.onFiles,
    required this.child,
  });
  final bool enabled;
  final Future<void> Function(List<String>) onFiles;
  final Widget child;
  @override
  State<FileDropRegion> createState() => _FileDropState();
}

class _FileDropState extends State<FileDropRegion> {
  static const channel = MethodChannel('mybriefcase/files');
  bool hovering = false, enabled = false;
  @override
  void initState() {
    super.initState();
    channel.setMethodCallHandler(handle);
  }

  Future<void> signal(bool ready) async {
    try {
      await channel.invokeMethod<void>('enable', ready);
    } on MissingPluginException {
      /* Non-Windows builds retain file selection. */
    }
  }

  void sync() {
    final ready = widget.enabled && ModalRoute.isCurrentOf(context) == true;
    if (enabled == ready) return;
    enabled = ready;
    if (!ready) hovering = false;
    signal(ready);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    sync();
  }

  @override
  void didUpdateWidget(FileDropRegion old) {
    super.didUpdateWidget(old);
    sync();
  }

  @override
  void dispose() {
    channel.setMethodCallHandler(null);
    signal(false);
    super.dispose();
  }

  Future<void> handle(MethodCall call) async {
    if (!mounted || !enabled) return;
    final entered = hovering;
    setState(() => hovering = call.method == 'enter');
    if (entered && call.method == 'drop' && call.arguments is List) {
      final files = (call.arguments as List)
          .whereType<String>()
          .where((s) => s.isNotEmpty)
          .toList();
      if (files.isNotEmpty) await widget.onFiles(files);
    }
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      widget.child,
      if (hovering)
        IgnorePointer(
          child: ColoredBox(
            color: const Color(0x99102338),
            child: Center(
              child: Material(
                color: const Color(0xfff2fbf6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: const BorderSide(color: Color(0xff108164), width: 2),
                ),
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.file_download_outlined,
                        size: 50,
                        color: Color(0xff066348),
                      ),
                      SizedBox(height: 12),
                      Text(
                        tr('Drop files to import'),
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      SizedBox(height: 8),
                      Text(
                        tr('Encrypted copies · 64 MiB per file'),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}
