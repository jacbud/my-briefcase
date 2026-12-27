import 'appearance.dart';
import 'package:flutter/material.dart';

const ink = Color(0xff0c273b);
const green = Color(0xff08775f);
const paper = Color(0xfff4f7f8);
const mint = Color(0xff78e6c1);
const muted = Color(0xff566b79);
const edge = Color(0xffdce5e8);

ThemeData briefcaseTheme({bool dark = false}) {
  final surface = dark ? const Color(0xff162e40) : Colors.white;
  final text = dark ? const Color(0xffedf5f7) : ink;
  final border = dark ? const Color(0xff385365) : edge;
  final secondary = dark ? const Color(0xffb0c6d3) : muted;
  final accent = dark ? mint : green;
  final scheme = ColorScheme.fromSeed(
    seedColor: green,
    brightness: dark ? Brightness.dark : Brightness.light,
    primary: accent,
    onPrimary: dark ? ink : Colors.white,
    surface: surface,
    onSurface: text,
    onSurfaceVariant: secondary,
    secondaryContainer: dark
        ? const Color(0xff164957)
        : const Color(0xffd5f6ea),
    onSecondaryContainer: dark ? mint : const Color(0xff065b48),
    outlineVariant: border,
  );
  final radius = BorderRadius.circular(12);
  final shape = RoundedRectangleBorder(borderRadius: radius);
  final line = OutlineInputBorder(
    borderRadius: radius,
    borderSide: BorderSide(color: dark ? border : const Color(0xffcbd7dc)),
  );
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Segoe UI',
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? const Color(0xff091d2b) : paper,
    dividerColor: border,
    dividerTheme: DividerThemeData(color: border, thickness: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: surface,
      foregroundColor: text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontFamily: 'Segoe UI',
        color: text,
        fontWeight: FontWeight.w700,
        fontSize: 20,
        letterSpacing: -.5,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: shape,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        textStyle: const TextStyle(
          fontFamily: 'Segoe UI',
          fontWeight: FontWeight.w600,
          fontSize: 15,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: shape,
        side: BorderSide(color: border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      border: line,
      enabledBorder: line,
      focusedBorder: line.copyWith(
        borderSide: BorderSide(color: accent, width: 1.6),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
      prefixIconColor: secondary,
    ),
    iconTheme: IconThemeData(color: secondary),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
  );
}

class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 42});
  final double size;
  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/brand.png',
    width: size,
    height: size,
    filterQuality: FilterQuality.high,
    excludeFromSemantics: true,
  );
}

class BrandHeader extends StatelessWidget {
  const BrandHeader({super.key});
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) => Row(
      children: [
        BrandMark(size: box.maxWidth.clamp(0, 42).toDouble()),
        if (box.maxWidth >= 200) ...[
          const SizedBox(width: 10),
          const Flexible(
            child: Text(
              'MyBriefcase',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w700,
                letterSpacing: -.65,
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

class VaultFrame extends StatelessWidget {
  const VaultFrame({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return Container(
      decoration: context.night
          ? const BoxDecoration(color: ink)
          : const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xffe1f4ee),
                  Color(0xfff5f8f8),
                  Color(0xffe1eaf2),
                ],
              ),
            ),
      child: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(wide ? 40 : 14),
          child: Container(
            constraints: BoxConstraints(maxWidth: wide ? 920 : 486),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: context.palette.surface,
              borderRadius: BorderRadius.circular(26),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x140c273b),
                  blurRadius: 46,
                  offset: Offset(0, 16),
                ),
              ],
            ),
            child: Stack(
              children: [
                if (wide)
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: 344,
                    child: CustomPaint(
                      painter: const _Fold(),
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            BrandMark(size: 84),
                            SizedBox(height: 12),
                            Text(
                              'MyBriefcase',
                              style: TextStyle(
                                fontSize: 32,
                                color: Colors.white,
                                letterSpacing: -1,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            SizedBox(height: 12),
                            Text(
                              tr('Your private document library'),
                              style: TextStyle(
                                fontSize: 17,
                                color: Color(0xffc6d9e3),
                              ),
                            ),
                            Spacer(),
                            Row(
                              children: [
                                Icon(
                                  Icons.shield_outlined,
                                  color: mint,
                                  size: 19,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  tr('Encrypted on this device'),
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    wide ? 394 : 20,
                    wide ? 40 : 22,
                    wide ? 50 : 20,
                    wide ? 32 : 22,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!wide && MediaQuery.sizeOf(context).height < 690) ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            BrandMark(size: 38),
                            SizedBox(width: 8),
                            Text(
                              'MyBriefcase',
                              style: TextStyle(
                                color: context.palette.onSurface,
                                fontWeight: FontWeight.w700,
                                fontSize: 21,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                      ] else if (!wide) ...[
                        const Center(child: BrandMark(size: 58)),
                        SizedBox(height: 6),
                        Text(
                          'MyBriefcase',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            color: context.palette.onSurface,
                            letterSpacing: -.6,
                          ),
                        ),
                        const SizedBox(height: 20),
                      ],
                      child,
                    ],
                  ),
                ),
                const Positioned(right: 4, top: 4, child: AppearanceButton()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Fold extends CustomPainter {
  const _Fold();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = ink);
    final w = size.width, h = size.height;
    final path = Path()
      ..moveTo(0, h * .48)
      ..lineTo(w * .50, h * .69)
      ..lineTo(w, h * .48)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(0xff174657));
    final fold = Path()
      ..moveTo(0, h * .90)
      ..lineTo(w, h * .48)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      fold,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xff08775f), Color(0xff104153)],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_Fold old) => false;
}

class FileBadge extends StatelessWidget {
  const FileBadge(this.name, {super.key});
  final String name;
  @override
  Widget build(BuildContext context) {
    final ext = name.split('.').last.toLowerCase();
    final (base, icon) = switch (ext) {
      'pdf' => (const Color(0xffb0423c), Icons.picture_as_pdf_outlined),
      'xlsx' || 'csv' => (green, Icons.table_chart_outlined),
      'docx' => (const Color(0xff3467b7), Icons.description_outlined),
      'jpg' ||
      'jpeg' ||
      'png' ||
      'webp' ||
      'bmp' ||
      'tif' ||
      'tiff' => (const Color(0xff7959ac), Icons.image_outlined),
      _ => (muted, Icons.insert_drive_file_outlined),
    };
    final color = Color.lerp(base, Colors.white, context.night ? 0.45 : 0)!;
    return Container(
      width: 42,
      height: 46,
      decoration: BoxDecoration(
        color: color.withValues(alpha: .09),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Icon(icon, color: color, size: 23),
    );
  }
}
