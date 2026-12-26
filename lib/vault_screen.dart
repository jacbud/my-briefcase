import 'dart:convert';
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
      error = 'Unable to open the file picker.';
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
    var message = 'Recovery key copied';
    try {
      await Clipboard.setData(ClipboardData(text: code));
    } on PlatformException {
      message = 'Copy failed. Select the key and copy it manually.';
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
        () => error = 'Enter matching passwords of at least 12 characters.',
      );
      return;
    }
    if (action != 0 && (path.text.trim().isEmpty || password.text.isEmpty)) {
      setState(() => error = 'Enter a vault folder and password.');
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
                'invalid' => 'Incorrect credentials or damaged backup.',
                'busy' => 'Choose a new folder that does not already exist.',
                'missing' =>
                  'Check the backup file and destination parent folder.',
                _ =>
                  'Restore failed. Check the backup, destination and available space.',
              }
            : switch (result) {
                'invalid' => 'Check your credentials or vault integrity.',
                'busy' => 'Folder already exists or vault is in use.',
                'missing' => 'Vault folder or header not found.',
                _ =>
                  'Could not access the vault. Check the folder, permissions and native library.',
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
      decoration: InputDecoration(labelText: label),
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
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(
                        Icons.work_outline,
                        size: 38,
                        color: Color(0xff066348),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'MyBriefcase',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(
                              fontFamily: 'Georgia',
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const SizedBox(height: 18),
                      if (!open) ...[
                        if (op == 4) ...[
                          Text(
                            'Restore encrypted backup',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          Text(archive),
                          const Text(
                            'A new vault will be created. Use the password from the time of backup or reset it with your recovery key.',
                          ),
                          TextButton.icon(
                            onPressed: busy
                                ? null
                                : () => chooseBackup(parent: true),
                            icon: const Icon(Icons.folder_open),
                            label: const Text('Choose parent folder'),
                          ),
                          field('New vault folder', path, secret: false),
                          CheckboxListTile(
                            value: useKey,
                            onChanged: busy
                                ? null
                                : (v) => setState(() {
                                    clear();
                                    useKey = v!;
                                  }),
                            title: const Text('Use recovery key'),
                          ),
                          if (useKey) field('Recovery key', keyInput),
                          field(
                            useKey
                                ? 'New password (12+ characters)'
                                : 'Backup password',
                            password,
                          ),
                          if (useKey) field('Confirm password', confirm),
                          FilledButton(
                            onPressed: busy ? null : () => submit(4),
                            child: const Text('Restore and unlock'),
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
                            child: const Text('Cancel'),
                          ),
                        ] else ...[
                          SegmentedButton<int>(
                            segments: const [
                              ButtonSegment(value: 2, label: Text('Unlock')),
                              ButtonSegment(value: 1, label: Text('Create')),
                              ButtonSegment(value: 3, label: Text('Recover')),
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
                          const SizedBox(height: 16),
                          field(
                            op == 1 ? 'New vault folder' : 'Vault folder',
                            path,
                            secret: false,
                          ),
                          if (op == 3) field('Recovery key', keyInput),
                          field(
                            op == 2
                                ? 'Master password'
                                : 'New password (12+ characters)',
                            password,
                          ),
                          if (op != 2) field('Confirm password', confirm),
                          FilledButton(
                            onPressed: busy ? null : () => submit(op),
                            child: Text(
                              [
                                '',
                                'Create vault',
                                'Unlock vault',
                                'Reset password',
                              ][op],
                            ),
                          ),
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
                            child: const Text('Explore sample library'),
                          ),
                          if (widget.documents != null)
                            TextButton.icon(
                              onPressed: busy ? null : () => chooseBackup(),
                              icon: const Icon(Icons.restore),
                              label: const Text('Restore backup'),
                            ),
                        ],
                        const Text(
                          'Preview build · Use test files only. Keep your originals and recovery key separate.',
                          textAlign: TextAlign.center,
                        ),
                      ] else if (code.isNotEmpty) ...[
                        Text(
                          'Save your recovery key',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const Text(
                          'Keep this key separate from the vault. Anyone with it can reset your password. This screen closes after five minutes or when minimized.',
                        ),
                        const SizedBox(height: 16),
                        SelectableText(
                          code,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 18,
                          ),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: busy ? null : copyRecoveryKey,
                          icon: const Icon(Icons.copy_outlined),
                          label: const Text('Copy recovery key'),
                        ),
                        if (copyStatus.isNotEmpty)
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              copyStatus,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        const Text(
                          'Clipboard history may keep a copy of your key.',
                          textAlign: TextAlign.center,
                        ),
                        CheckboxListTile(
                          value: saved,
                          onChanged: (v) => setState(() => saved = v!),
                          title: const Text('I saved the key separately'),
                        ),
                        FilledButton(
                          onPressed: saved
                              ? () => setState(() => code = '')
                              : null,
                          child: const Text('Continue'),
                        ),
                      ] else ...[
                        const Text(
                          'Vault unlocked',
                          textAlign: TextAlign.center,
                        ),
                        Text(path.text, textAlign: TextAlign.center),
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: Text(
                            'The vault locks after five minutes of inactivity or when minimized.',
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: busy ? null : () => submit(0),
                          icon: const Icon(Icons.lock_outline),
                          label: const Text('Lock vault'),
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
            ),
          ),
        );
}
