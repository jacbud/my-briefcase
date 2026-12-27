import 'appearance.dart';
import 'dart:convert';
import 'brand.dart';
import 'document_library.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

typedef SessionCall = Future<String> Function(int, String, String, String);

class VaultScreen extends StatefulWidget {
  const VaultScreen({
    super.key,
    required this.call,
    required this.root,
    required this.demo,
    this.documents,
  });
  final SessionCall call;
  final String root;
  final Widget demo;
  final LibraryCall? documents;
  @override
  State<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends State<VaultScreen> with WidgetsBindingObserver {
  final path = TextEditingController(),
      password = TextEditingController(),
      confirm = TextEditingController(),
      keyInput = TextEditingController();
  String archive = '', previousPath = '';
  bool useKey = false;
  Future<void> chooseBackup({bool parent = false}) async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final chosen = await widget.documents!({
        'polish': isPolish,
        'action': parent ? 'pickParent' : 'pickBackup',
      });
      if (!mounted || chosen == null) return;
      if (parent) {
        path.text = '$chosen/Restored-${DateTime.now().millisecondsSinceEpoch}';
      } else {
        previousPath = path.text;
        clear();
        path.clear();
        archive = chosen;
        useKey = false;
        op = 4;
      }
    } catch (_) {
      error = tr('Unable to open the file picker.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  int op = 2;
  bool busy = false, open = false, saved = false, hidden = false;
  String error = '', code = '';
  String copyStatus = '';
  Timer? timer;
  int idleMinutes = 5;
  bool lockHidden = true;
  DateTime? deadline;
  void sessionSettings(int minutes, bool hide) {
    if (!open || busy || code.isNotEmpty) return;
    if (idleMinutes == minutes && lockHidden == hide) return;
    idleMinutes = minutes;
    lockHidden = hide;
    resetTimer();
  }

  void pointerActivity(PointerEvent e) {
    if (e is PointerDownEvent ||
        e is PointerMoveEvent ||
        e is PointerSignalEvent ||
        e is PointerPanZoomUpdateEvent)
      activity();
  }

  bool keyboardActivity(KeyEvent e) {
    if (!e.synthesized && e is! KeyUpEvent) activity();
    return false;
  }

  bool get expired => deadline != null && !DateTime.now().isBefore(deadline!);
  void activity() {
    if (!open || busy || hidden || idleMinutes == 0) return;
    if (expired) {
      submit(0);
      return;
    }
    resetTimer();
  }

  @override
  void initState() {
    super.initState();
    path.text = widget.root;
    WidgetsBinding.instance.addObserver(this);
    GestureBinding.instance.pointerRouter.addGlobalRoute(pointerActivity);
    HardwareKeyboard.instance.addHandler(keyboardActivity);
  }

  Future<void> copyRecoveryKey() async {
    if (busy || code.isEmpty) return;
    var message = tr('Recovery key copied');
    try {
      await Clipboard.setData(ClipboardData(text: code));
    } on PlatformException {
      message = tr('Copy failed. Select the key and copy it manually.');
    }
    if (!mounted || code.isEmpty) return;
    setState(() => copyStatus = message);
  }

  void clear() {
    password.clear();
    confirm.clear();
    keyInput.clear();
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(pointerActivity);
    HardwareKeyboard.instance.removeHandler(keyboardActivity);
    for (final c in [path, password, confirm, keyInput]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    hidden =
        state == AppLifecycleState.hidden || state == AppLifecycleState.paused;
    if (open && !busy && ((hidden && lockHidden) || expired)) {
      submit(0);
    }
  }

  void resetTimer() {
    timer?.cancel();
    deadline = null;
    if (open && idleMinutes > 0) {
      final timeout = Duration(minutes: idleMinutes);
      deadline = DateTime.now().add(timeout);
      timer = Timer(timeout, () => submit(0));
    }
  }

  Future<void> submit(int action) async {
    if (busy) return;
    if (action == 0) Navigator.of(context).popUntil((route) => route.isFirst);
    final creating = action == 1 || action == 3 || (action == 4 && useKey);
    if (action == 4 && useKey && keyInput.text.trim().isEmpty) {
      setState(() => error = "Enter the recovery key.");
      return;
    }
    if (creating &&
        (password.text.runes.length < 12 || password.text != confirm.text)) {
      setState(
        () => error = tr('Enter matching passwords of at least 12 characters.'),
      );
      return;
    }
    if (action != 0 && (path.text.trim().isEmpty || password.text.isEmpty)) {
      setState(() => error = tr('Enter a vault folder and password.'));
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    String result;
    try {
      final dir = path.text.trim();
      result = await widget.call(
        action,
        dir,
        password.text,
        action == 4
            ? jsonEncode({
                'archive': archive,
                if (useKey) 'key': keyInput.text.trim(),
              })
            : keyInput.text,
      );
    } catch (_) {
      result = 'error';
    }
    if (!mounted) return;
    clear();
    setState(() {
      busy = false;
      if (result == 'ok' || result.length == 64) {
        open = action != 0;
        // Protect the recovery screen and fall back safely if settings cannot load.
        idleMinutes = 5;
        lockHidden = true;
        saved = false;
        copyStatus = '';
        code = result.length == 64 ? result : '';
        op = 2;
      } else {
        error = action == 4
            ? switch (result) {
                'invalid' => tr('Incorrect credentials or damaged backup.'),
                'busy' => tr(
                  'Choose a new folder that does not already exist.',
                ),
                'missing' => tr(
                  'Check the backup file and destination parent folder.',
                ),
                _ => tr(
                  'Restore failed. Check the backup, destination and available space.',
                ),
              }
            : switch (result) {
                'invalid' => tr('Check your credentials or vault integrity.'),
                'busy' => tr('Folder already exists or vault is in use.'),
                'missing' => tr('Vault folder or header not found.'),
                _ => tr(
                  'Could not access the vault. Check the folder, permissions and native library.',
                ),
              };
      }
    });
    resetTimer();
    if (hidden && open && action != 0) {
      await submit(0);
    }
  }

  Widget field(
    String label,
    TextEditingController controller, {
    bool secret = true,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: controller,
      enabled: !busy,
      obscureText: secret,
      enableSuggestions: false,
      autocorrect: false,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(
          secret ? Icons.lock_outline : Icons.folder_open_outlined,
        ),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) =>
      open && code.isEmpty && widget.documents != null
      ? (busy
            ? const Scaffold(body: Center(child: CircularProgressIndicator()))
            : DocumentLibrary(
                lock: () => submit(0),
                request: widget.documents!,
                onSessionSettings: sessionSettings,
              ))
      : Scaffold(
          body: SafeArea(
            child: VaultFrame(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!open &&
                      op != 4 &&
                      MediaQuery.sizeOf(context).width >= 900) ...[
                    Text(
                      switch (op) {
                        1 => tr('Create a vault'),
                        3 => tr('Recover your vault'),
                        _ => tr('Welcome back'),
                      },
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 27,
                        letterSpacing: -.7,
                        color: context.palette.onSurface,
                      ),
                    ),
                    SizedBox(height: 22),
                  ],
                  if (!open) ...[
                    if (op == 4) ...[
                      Text(
                        tr('Restore encrypted backup'),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      Text(archive),
                      Text(
                        tr(
                          'A new vault will be created. Use the password from the time of backup or reset it with your recovery key.',
                        ),
                      ),
                      TextButton.icon(
                        onPressed: busy
                            ? null
                            : () => chooseBackup(parent: true),
                        icon: Icon(Icons.folder_open),
                        label: Text(tr('Choose parent folder')),
                      ),
                      field(tr('New vault folder'), path, secret: false),
                      CheckboxListTile(
                        value: useKey,
                        onChanged: busy
                            ? null
                            : (v) => setState(() {
                                clear();
                                useKey = v!;
                              }),
                        title: Text(tr('Use recovery key')),
                      ),
                      if (useKey) field(tr('Recovery key'), keyInput),
                      field(
                        useKey
                            ? tr('New password (12+ characters)')
                            : tr('Backup password'),
                        password,
                      ),
                      if (useKey) field(tr('Confirm password'), confirm),
                      FilledButton(
                        onPressed: busy ? null : () => submit(4),
                        child: Text(tr('Restore and unlock')),
                      ),
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => setState(() {
                                clear();
                                path.text = previousPath;
                                op = 2;
                                error = '';
                              }),
                        child: Text(tr('Cancel')),
                      ),
                    ] else ...[
                      SegmentedButton<int>(
                        showSelectedIcon: false,
                        style: SegmentedButton.styleFrom(
                          side: BorderSide(
                            color: context.palette.outlineVariant,
                          ),
                          selectedBackgroundColor: context.night
                              ? context.palette.secondaryContainer
                              : ink,
                          selectedForegroundColor: Colors.white,
                        ),
                        segments: [
                          ButtonSegment(value: 2, label: Text(tr('Unlock'))),
                          ButtonSegment(value: 1, label: Text(tr('Create'))),
                          ButtonSegment(value: 3, label: Text(tr('Recover'))),
                        ],
                        selected: {op},
                        onSelectionChanged: busy
                            ? null
                            : (s) => setState(() {
                                clear();
                                op = s.first;
                                error = '';
                              }),
                      ),
                      SizedBox(height: 24),
                      field(
                        op == 1 ? tr('New vault folder') : tr('Vault folder'),
                        path,
                        secret: false,
                      ),
                      if (op == 3) field(tr('Recovery key'), keyInput),
                      field(
                        op == 2
                            ? tr('Master password')
                            : tr('New password (12+ characters)'),
                        password,
                      ),
                      if (op != 2) field(tr('Confirm password'), confirm),
                      SizedBox(height: 4),
                      SizedBox(
                        height: 48,
                        child: FilledButton(
                          onPressed: busy ? null : () => submit(op),
                          child: Text(
                            [
                              '',
                              tr('Create vault'),
                              tr('Unlock vault'),
                              tr('Reset password'),
                            ][op],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextButton(
                        onPressed: busy
                            ? null
                            : () {
                                clear();
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => widget.demo,
                                  ),
                                );
                              },
                        child: Text(tr('Explore sample library')),
                      ),
                      if (widget.documents != null)
                        TextButton.icon(
                          onPressed: busy ? null : () => chooseBackup(),
                          icon: Icon(Icons.restore),
                          label: Text(tr('Restore backup')),
                        ),
                    ],
                    Text(
                      tr(
                        'Preview build · Use test files only. Keep your originals and recovery key separate.',
                      ),
                      style: TextStyle(
                        color: context.palette.onSurfaceVariant,
                        fontSize: 12,
                        height: 1.45,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ] else if (code.isNotEmpty) ...[
                    Text(
                      tr('Save your recovery key'),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      tr(
                        'Keep this key separate from the vault. Anyone with it can reset your password. This screen closes after five minutes or when minimized.',
                      ),
                    ),
                    const SizedBox(height: 16),
                    SelectableText(
                      code,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 18,
                      ),
                    ),
                    SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: busy ? null : copyRecoveryKey,
                      icon: Icon(Icons.copy_outlined),
                      label: Text(tr('Copy recovery key')),
                    ),
                    if (copyStatus.isNotEmpty)
                      Semantics(
                        liveRegion: true,
                        child: Text(copyStatus, textAlign: TextAlign.center),
                      ),
                    Text(
                      tr('Clipboard history may keep a copy of your key.'),
                      textAlign: TextAlign.center,
                    ),
                    CheckboxListTile(
                      value: saved,
                      onChanged: (v) => setState(() => saved = v!),
                      title: Text(tr('I saved the key separately')),
                    ),
                    FilledButton(
                      onPressed: saved ? () => setState(() => code = '') : null,
                      child: Text(tr('Continue')),
                    ),
                  ] else ...[
                    Text(tr('Vault unlocked'), textAlign: TextAlign.center),
                    Text(path.text, textAlign: TextAlign.center),
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        tr(
                          'The vault locks after five minutes of inactivity or when minimized.',
                        ),
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: busy ? null : () => submit(0),
                      icon: Icon(Icons.lock_outline),
                      label: Text(tr('Lock vault')),
                    ),
                  ],
                  if (busy) const LinearProgressIndicator(),
                  if (error.isNotEmpty)
                    Text(
                      error,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
}
