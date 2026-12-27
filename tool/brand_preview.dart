import 'package:my_briefcase/appearance.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
// Run with flutter test tool/brand_preview.dart on Windows to refresh mockups.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_briefcase/brand.dart';
import 'package:my_briefcase/document_library.dart';
import 'package:my_briefcase/vault_screen.dart';

void main() {
  testWidgets('Render MyBriefcase with synthetic documents', (t) async {
    final previous = debugDisableShadows;
    try {
      debugDisableShadows = false;

      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.runAsync(() async {
        final loader = FontLoader('Segoe UI');
        for (final file in ['segoeui', 'seguisb', 'segoeuib']) {
          loader.addFont(
            File(
              'C:/Windows/Fonts/' + file + '.ttf',
            ).readAsBytes().then((b) => ByteData.sublistView(b)),
          );
        }
        await loader.load();
        final icons = FontLoader('MaterialIcons');
        icons.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
        await icons.load();
      });
      final key = GlobalKey();

      Future<void> capture(String name, Widget screen, Size size) async {
        final theme = briefcaseTheme(dark: isPolish);
        t.view.physicalSize = size;
        await t.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              locale: Locale(appearance.language),
              supportedLocales: const [Locale('pl'), Locale('en')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              theme: theme.copyWith(
                textTheme: theme.textTheme.apply(fontFamily: 'Segoe UI'),
                primaryTextTheme: theme.primaryTextTheme.apply(
                  fontFamily: 'Segoe UI',
                ),
              ),
              home: screen,
            ),
          ),
        );
        await t.pumpAndSettle();
        await t.runAsync(() async {
          await precacheImage(
            const AssetImage('assets/brand.png'),
            t.element(find.byType(BrandMark).first),
          );
        });
        await t.pumpAndSettle();
        final view =
            key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        await t.runAsync(() async {
          final image = await view.toImage();
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          File(
            'mockups/' + name + '.png',
          ).writeAsBytesSync(data!.buffer.asUint8List());
          image.dispose();
        });
        await t.pumpWidget(const SizedBox.shrink());
      }

      const desktop = Size(1280, 840);
      final lock = VaultScreen(
        call: (_, a, b, c) async => 'ok',
        root: 'C:/Documents/Personal',
        demo: const SizedBox(),
        documents: (_) async => null,
      );
      final library = DocumentLibrary(
        lock: () {},
        request: (q) async {
          if (q['action'] == 'readText') return '';
          return {
            'docs': [
              for (final (name, folder, star) in [
                ('Home insurance 2026.pdf', 'Property', true),
                ('Electricity statement.pdf', 'Finance', false),
                ('Renovation budget.xlsx', 'Property', true),
                ('Lease agreement.docx', 'Property', false),
                ('Service receipt.jpg', 'Vehicles', false),
                ('Annual report.pdf', 'Finance', false),
              ])
                {
                  'id': name,
                  'name': name,
                  'catalog': folder,
                  'favorite': star,
                  'size': 12345,
                  'trash': false,
                  'pending': name.startsWith('Electricity'),
                },
            ],
            'token': 'sample',
            'catalogs': ['Finance', 'Property', 'Vehicles', 'Personal'],
            'pins': ['Finance', 'Property', 'Vehicles'],
            'searches': {
              'Bills this year': {'kind': 'Invoice'},
            },
          };
        },
      );
      await capture('vault-unlock', lock, desktop);
      await capture('vault-home', library, desktop);
      await capture('vault-compact', library, const Size(390, 844));
      await capture('unlock-compact', lock, const Size(390, 844));
      appearance.language = 'pl';
      await capture('pl-unlock', lock, desktop);
      await capture('pl-library', library, desktop);
      await capture('pl-mobile', library, const Size(390, 844));
      await capture('pl-login-mobile', lock, const Size(390, 844));
    } finally {
      appearance.language = 'en';
      debugDisableShadows = previous;
    }
  });
}
