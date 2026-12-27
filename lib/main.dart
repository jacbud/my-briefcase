import 'appearance.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'dart:io';
import 'brand.dart';
import 'vault_bridge.dart';
import 'vault_screen.dart';
import 'package:flutter/material.dart';

void main() {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  final root =
      Platform.environment['LOCALAPPDATA'] ??
      Platform.environment['HOME'] ??
      Directory.systemTemp.parent.path;
  appearance.load(
    File('$root/MyBriefcase/preferences.json'),
    binding.platformDispatcher.locale.languageCode,
  );
  runApp(Briefcase(vaults: Platform.isWindows));
}

const catalogs = ['Vehicles', 'Property', 'Finance'];
const icons = [
  Icons.directions_car_outlined,
  Icons.house_outlined,
  Icons.account_balance_outlined,
];
typedef Doc = ({String title, String folder, String body});
String normalize(String s) {
  var result = s.toLowerCase();
  const from = 'ąćęłńóśźż';
  for (var i = 0; i < from.length; i++) {
    result = result.replaceAll(from[i], 'acelnoszz'[i]);
  }
  return result;
}

class Briefcase extends StatelessWidget {
  const Briefcase({super.key, this.vaults = false});
  final bool vaults;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: appearance,
    builder: (_, __) => MaterialApp(
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('en'), Locale('pl')],
      locale: Locale(appearance.language),
      themeMode: appearance.mode,
      darkTheme: briefcaseTheme(dark: true),
      debugShowCheckedModeBanner: false,
      title: 'MyBriefcase',
      theme: briefcaseTheme(),
      home: vaults
          ? VaultScreen(
              call: vaultCall,
              documents: documents,
              root:
                  "${Platform.environment['LOCALAPPDATA']}/MyBriefcase-Personal",
              demo: const Scaffold(
                body: SafeArea(
                  child: Column(
                    children: [
                      BackButton(),
                      Expanded(child: Library()),
                    ],
                  ),
                ),
              ),
            )
          : Library(),
    ),
  );
}

class Library extends StatefulWidget {
  const Library({super.key});
  @override
  State<Library> createState() => _LibraryState();
}

class _LibraryState extends State<Library> {
  final docs = <Doc>[
    (
      title: 'Motor insurance 2026',
      folder: 'Vehicles',
      body: 'Toyota Corolla · PZU\nValid until 11 January 2027',
    ),
    (
      title: 'Purchase agreement',
      folder: 'Property',
      body: 'Apartment · Warsaw\nSigned 14 March 2024',
    ),
    (
      title: 'Annual statement',
      folder: 'Finance',
      body: 'Savings account · 2025\nClosing balance 8,000 PLN',
    ),
  ];
  final pending = <Doc>[
    (
      title: 'Electricity invoice',
      folder: 'Property',
      body: 'Łódź · PGE\nElectricity · January 2026\nAmount due 184.50 PLN',
    ),
  ];
  final search = TextEditingController();
  final title = TextEditingController();
  String page = 'Home', folder = 'Property';
  @override
  void dispose() {
    search.dispose();
    title.dispose();
    super.dispose();
  }

  void go(String next) => setState(() {
    page = next;
    search.clear();
    if (page == 'Inbox' && pending.isNotEmpty) {
      title.text = pending.first.title;
      folder = pending.first.folder;
    }
  });
  Widget heading(String text, double size) => Text(
    text,
    style: TextStyle(
      letterSpacing: -.5,
      fontSize: size,
      fontWeight: FontWeight.bold,
      color: context.palette.onSurface,
    ),
  );
  Widget menu() => Material(
    color: ink,
    child: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: BrandMark(),
            title: Text(
              'MyBriefcase',
              style: TextStyle(
                color: Colors.white,
                fontSize: 19,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const Divider(),
          for (final item in ['Home', 'Inbox', 'All documents', ...catalogs])
            ListTile(
              selected: page == item,
              selectedTileColor: green,
              selectedColor: Colors.white,
              textColor: Colors.white,
              iconColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              leading: Icon(
                catalogs.contains(item)
                    ? icons[catalogs.indexOf(item)]
                    : item == 'Home'
                    ? Icons.home_outlined
                    : item == 'Inbox'
                    ? Icons.inbox_outlined
                    : Icons.description_outlined,
              ),
              title: Text(tr(item)),
              onTap: () {
                if (scaffold.currentState?.isDrawerOpen ?? false) {
                  Navigator.pop(context);
                }
                go(item);
              },
            ),
        ],
      ),
    ),
  );
  Widget preview(Doc d) => Card(
    color: context.palette.surface,
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'SAMPLE PDF   /   ${tr(d.folder)}',
            style: TextStyle(color: green, letterSpacing: 1.5),
          ),
          Divider(height: 32),
          heading(d.title, 23),
          SizedBox(height: 18),
          Text(d.body, style: TextStyle(height: 1.9)),
        ],
      ),
    ),
  );
  Widget review() => pending.isEmpty
      ? Text(tr('Inbox is empty'))
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            preview(pending.first),
            SizedBox(height: 18),
            heading(tr('Suggested details'), 20),
            SizedBox(height: 14),
            TextField(
              key: const Key('title'),
              controller: title,
              decoration: InputDecoration(labelText: tr('Title')),
              onChanged: (_) => setState(() {}),
            ),
            SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: folder,
              decoration: InputDecoration(labelText: tr('Catalog')),
              items: [
                for (final c in catalogs)
                  DropdownMenuItem(value: c, child: Text(tr(c))),
              ],
              onChanged: (v) => setState(() => folder = v!),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: title.text.trim().isEmpty
                  ? null
                  : () {
                      docs.insert(0, (
                        title: title.text.trim(),
                        folder: folder,
                        body: pending.removeAt(0).body,
                      ));
                      go('Home');
                    },
              child: Text(tr('Approve & file')),
            ),
          ],
        );
  final scaffold = GlobalKey<ScaffoldState>();
  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 850;
    final q = normalize(search.text.trim());
    final home = page == 'Home' && q.isEmpty;
    final results = [
      for (final d in [...docs, if (q.isNotEmpty) ...pending])
        if (q.isNotEmpty
            ? normalize('${d.title} ${d.body} ${tr(d.folder)}').contains(q)
            : !catalogs.contains(page) || page == d.folder)
          d,
    ];
    return Scaffold(
      key: scaffold,
      drawer: wide ? null : Drawer(child: menu()),
      appBar: wide ? null : AppBar(title: const BrandHeader()),
      body: SafeArea(
        child: Row(
          children: [
            if (wide) SizedBox(width: 240, child: menu()),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1050),
                  child: ListView(
                    key: ValueKey(page),
                    padding: EdgeInsets.all(wide ? 36 : 16),
                    children: [
                      Text(
                        tr(
                          'DEMO   /   Sample documents only · Changes reset on restart',
                        ),
                        style: TextStyle(
                          color: green,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 18),
                      if (page != 'Inbox')
                        TextField(
                          key: const Key('search'),
                          controller: search,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            prefixIcon: Icon(Icons.search),
                            hintText: tr('Search documents'),
                            suffixIcon: q.isEmpty
                                ? null
                                : IconButton(
                                    icon: Icon(Icons.close),
                                    onPressed: () => setState(search.clear),
                                  ),
                          ),
                        ),
                      SizedBox(height: 20),
                      heading(
                        page == 'Inbox'
                            ? tr('Inbox review')
                            : home
                            ? tr('Personal vault')
                            : q.isNotEmpty
                            ? tr('Search results')
                            : tr(page),
                        32,
                      ),
                      const SizedBox(height: 18),
                      if (page == 'Inbox')
                        review()
                      else ...[
                        if (home) ...[
                          if (pending.isNotEmpty)
                            ListTile(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              tileColor: context.palette.secondaryContainer,
                              leading: Icon(Icons.inbox_outlined),
                              title: Text(tr('1 document ready for review')),
                              trailing: FilledButton(
                                onPressed: () => go('Inbox'),
                                child: Text(tr('Review')),
                              ),
                            ),
                          SizedBox(height: 26),
                          heading(tr('Pinned catalogs'), 21),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              for (var i = 0; i < catalogs.length; i++)
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.all(18),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  onPressed: () => go(catalogs[i]),
                                  icon: Icon(icons[i]),
                                  label: Text(tr(catalogs[i])),
                                ),
                            ],
                          ),
                          SizedBox(height: 28),
                          heading(tr('Recent documents'), 21),
                        ],
                        if (results.isEmpty) Text(tr('No matching documents')),
                        for (final d in results) ...[
                          const Divider(),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const CircleAvatar(
                              backgroundColor: Color(0xffe4eee8),
                              child: Icon(
                                Icons.description_outlined,
                                color: green,
                              ),
                            ),
                            title: Text(d.title),
                            subtitle: Text('PDF · ${tr(d.folder)}'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => showDialog<void>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                content: SingleChildScrollView(
                                  child: preview(d),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx),
                                    child: Text(tr('Close')),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
