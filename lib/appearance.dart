import 'suggestions.dart' show defaultTemplates;
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'polish.dart';

final appearance = Appearance();
bool get isPolish => appearance.language == 'pl';
String tr(String value) => isPolish ? polishStrings[value] ?? value : value;
String kindLabel(String kind) =>
    defaultTemplates.containsKey(kind) ? tr(kind) : kind;
String documentCount(int n) {
  if (!isPolish) return '$n documents';
  final noun = n == 1
      ? 'dokument'
      : n % 10 >= 2 && n % 10 <= 4 && !(n % 100 >= 12 && n % 100 <= 14)
      ? 'dokumenty'
      : 'dokumentów';
  return '$n $noun';
}

class Appearance extends ChangeNotifier {
  String language = 'en';
  ThemeMode mode = ThemeMode.system;
  File? file;
  void load(File path, String system) {
    file = path;
    language = system == 'pl' ? 'pl' : 'en';
    mode = ThemeMode.system;
    try {
      final data = jsonDecode(path.readAsStringSync());
      if (data is! Map) return;
      if (data['language'] == 'en' || data['language'] == 'pl')
        language = data['language'];
      for (final m in ThemeMode.values) {
        if (m.name == data['theme']) mode = m;
      }
    } on Exception {
      /* Missing or malformed preferences use defaults. */
    }
  }

  void save(String lang, ThemeMode theme) {
    file?.parent.createSync(recursive: true);
    file?.writeAsStringSync(
      jsonEncode({'language': lang, 'theme': theme.name}),
    );
    language = lang;
    mode = theme;
    notifyListeners();
  }
}

class AppearanceButton extends StatelessWidget {
  const AppearanceButton({super.key});
  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    return IconButton(
      tooltip: tr('Language and appearance'),
      icon: const Icon(Icons.tune_rounded),
      onPressed: () {
        var lang = appearance.language;
        var mode = appearance.mode;
        showDialog<void>(
          context: context,
          builder: (ctx) => StatefulBuilder(
            builder: (ctx, update) => AlertDialog(
              title: Text(tr('Language and appearance')),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    value: lang,
                    decoration: InputDecoration(labelText: tr('Language')),
                    items: const [
                      DropdownMenuItem(value: 'en', child: Text('English')),
                      DropdownMenuItem(value: 'pl', child: Text('Polski')),
                    ],
                    onChanged: (v) => update(() => lang = v!),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<ThemeMode>(
                    value: mode,
                    decoration: InputDecoration(labelText: tr('Appearance')),
                    items: [
                      for (final m in ThemeMode.values)
                        DropdownMenuItem(
                          value: m,
                          child: Text(
                            tr(m.name[0].toUpperCase() + m.name.substring(1)),
                          ),
                        ),
                    ],
                    onChanged: (v) => update(() => mode = v!),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(tr('Cancel')),
                ),
                FilledButton(
                  onPressed: () {
                    try {
                      appearance.save(lang, mode);
                    } on FileSystemException {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            tr('Could not save preferences on this device.'),
                          ),
                        ),
                      );
                    }
                    Navigator.pop(ctx);
                  },
                  child: Text(tr('Save')),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

extension Palette on BuildContext {
  ColorScheme get palette => Theme.of(this).colorScheme;
  bool get night => palette.brightness == Brightness.dark;
}

String fileSize(int size) {
  if (size < 1024) return '$size B';
  final mb = size >= 1048576;
  final n = (size / (mb ? 1048576 : 1024)).toStringAsFixed(1);
  return (isPolish ? n.replaceAll('.', ',') : n) + (mb ? ' MB' : ' KB');
}
