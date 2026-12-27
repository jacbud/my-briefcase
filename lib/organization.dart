part of 'document_library.dart';

String day(DateTime t) => t.toIso8601String().substring(0, 10);
DateTime calendar(DateTime t) => DateTime.utc(t.year, t.month, t.day);

String? alertKey(Map doc, DateTime now) {
  final r = doc['reminder'];
  if (doc['trash'] == true || r == null || r['state'] != 'active') return null;
  final today = day(now);
  final snooze = r['snooze'] ?? '';
  if (today.compareTo(snooze) < 0) return null;
  final due = DateTime.parse(r['date'] + 'T00:00:00Z');
  final dates = <String>[
    snooze,
    for (final n in r['offsets']) day(due.subtract(Duration(days: n))),
  ]..sort();
  final latest = dates.lastWhere((s) => s.compareTo(today) <= 0);
  return latest.compareTo(r['notified'] ?? '') > 0 ? latest : null;
}

extension Organization on _DocumentLibraryState {
  Future<bool> keepCopy(Map existing, String path) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(tr('Duplicate document')),
          content: Text(
            path.split(RegExp(r'[\\/]')).last +
                tr(' has identical contents to ') +
                existing['name'] +
                (existing['trash'] ? tr(' in Trash.') : '.'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(tr('Skip')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(tr('Keep both')),
            ),
          ],
        ),
      ) ??
      false;

  void toggle(String id) => change(() {
    if (!checked.remove(id)) checked.add(id);
  });
  Widget batchBar(List visible) {
    final ids = visible.map<String>((d) => d['id']).toSet();
    final chosen = checked.intersection(ids);
    final actions = trash
        ? {'restore': tr('Restore')}
        : {
            'move': tr('Move to catalog'),
            'star': tr('Add to favorites'),
            'unstar': tr('Remove from favorites'),
            'trash': tr('Move to Trash'),
          };
    return Row(
      children: [
        TextButton(
          onPressed: () => change(() {
            checked.clear();
            if (chosen.length != ids.length) checked.addAll(ids);
          }),
          child: Text(
            chosen.length == ids.length ? tr('Clear all') : tr('Select all'),
          ),
        ),
        Text(chosen.length.toString() + tr(' selected')),
        const Spacer(),
        PopupMenuButton<String>(
          tooltip: tr('Batch actions'),
          enabled: chosen.isNotEmpty,
          itemBuilder: (_) => [
            for (final e in actions.entries)
              PopupMenuItem(value: e.key, child: Text(e.value)),
          ],
          onSelected: (op) async {
            String? dest = '';
            if (op == 'move')
              dest = await showDialog<String>(
                context: context,
                builder: (c) => SimpleDialog(
                  title: Text(tr('Move to catalog')),
                  children: [
                    for (final name in ['', ...catalogs])
                      SimpleDialogOption(
                        onPressed: () => Navigator.pop(c, name),
                        child: Text(name == '' ? tr('Unfiled') : name),
                      ),
                  ],
                ),
              );
            if (mounted && dest != null)
              await perform(
                'batch',
                value: jsonEncode({
                  'ids': chosen.toList(),
                  'op': op,
                  'catalog': dest,
                }),
              );
          },
        ),
      ],
    );
  }

  List<Widget> deadlinePanel() {
    final today = day(DateTime.now());
    final upcoming =
        docs
            .where(
              (d) =>
                  !d['trash'] &&
                  d['reminder']?['state'] == 'active' &&
                  today.compareTo(d['reminder']['snooze'] ?? '') >= 0,
            )
            .toList()
          ..sort(
            (a, b) => a['reminder']['date'].compareTo(b['reminder']['date']),
          );
    return [
      if (upcoming.isNotEmpty) sectionTitle(tr('Deadlines')),
      for (final d in upcoming)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            Icons.event_outlined,
            color: today.compareTo(d['reminder']['date']) > 0
                ? Colors.deepOrange
                : context.palette.primary,
          ),
          title: Text(
            displayTitle(d),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            (today.compareTo(d['reminder']['date']) > 0
                    ? tr('Overdue / ')
                    : today == d['reminder']['date']
                    ? tr('Today / ')
                    : tr('Due / ')) +
                d['reminder']['date'],
          ),
          trailing: IconButton(
            tooltip: tr('Manage reminder'),
            onPressed: () => editReminder(d),
            icon: const Icon(Icons.notifications_none),
          ),
          onTap: () => select(d),
        ),
    ];
  }

  Future<void> editReminder(Map d) async {
    final r = d['reminder'];
    final fields = d['details']?['fields'] ?? {};
    String date =
        r?['date'] ??
        isoDate(fields['Due date'] ?? '') ??
        isoDate(fields['Expiry date'] ?? '') ??
        '';
    final offsets = Set<int>.from(
      r?['offsets'] ??
          (d['details']?['kind'] == 'Invoice' ? [3, 0] : [30, 7, 0]),
    );
    final answer = await showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, refresh) {
          void save(String state) {
            final valid = isoDate(date.trim());
            if (valid == null || offsets.isEmpty) return;
            Navigator.pop(
              c,
              jsonEncode({
                'date': valid,
                'offsets': offsets.toList(),
                'state': state,
                'snooze': '',
                'notified': '',
              }),
            );
          }

          return AlertDialog(
            title: Text(tr('Document reminder')),
            scrollable: true,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (r != null)
                  Text(
                    tr('Status / ') +
                        tr(r['state']) +
                        ((r['snooze'] ?? '') == ''
                            ? ''
                            : tr(' until ') + r['snooze']),
                  ),
                TextFormField(
                  initialValue: date,
                  onChanged: (s) => refresh(() => date = s),
                  decoration: InputDecoration(
                    labelText: tr('Deadline'),
                    hintText: tr('YYYY-MM-DD'),
                    errorText: date.isNotEmpty && isoDate(date.trim()) == null
                        ? tr('Use YYYY-MM-DD')
                        : null,
                  ),
                ),
                SizedBox(height: 16),
                Text(tr('Remind me before the deadline')),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final n in [30, 14, 7, 3, 1, 0])
                      FilterChip(
                        label: Text(
                          n == 0
                              ? tr('On date')
                              : n == 1
                              ? tr('1 day')
                              : n.toString() + tr(' days'),
                        ),
                        selected: offsets.contains(n),
                        onSelected: (on) => refresh(() {
                          if (on) {
                            offsets.add(n);
                          } else {
                            offsets.remove(n);
                          }
                        }),
                      ),
                  ],
                ),
                if (r != null)
                  Wrap(
                    children: [
                      if (r['state'] == 'active') ...[
                        TextButton(
                          onPressed: () => Navigator.pop(
                            c,
                            jsonEncode({
                              ...r,
                              'snooze': day(
                                calendar(
                                  DateTime.now(),
                                ).add(const Duration(days: 1)),
                              ),
                            }),
                          ),
                          child: Text(tr('Snooze until tomorrow')),
                        ),
                        for (final state in ['done', 'dismissed'])
                          TextButton(
                            onPressed: () => Navigator.pop(
                              c,
                              jsonEncode({...r, 'state': state, 'snooze': ''}),
                            ),
                            child: Text(
                              state == 'done' ? tr('Complete') : tr('Dismiss'),
                            ),
                          ),
                      ],
                      TextButton(
                        onPressed: () => Navigator.pop(c, ''),
                        child: Text(tr('Remove')),
                      ),
                    ],
                  ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: Text(tr('Cancel')),
              ),
              FilledButton(
                onPressed: isoDate(date.trim()) == null || offsets.isEmpty
                    ? null
                    : () => save('active'),
                child: Text(
                  r != null && r['state'] != 'active'
                      ? tr('Reactivate')
                      : tr('Save'),
                ),
              ),
            ],
          );
        },
      ),
    );
    if (mounted && answer != null)
      await preference('reminder', id: d['id'], value: answer);
  }

  Future<void> settingsDialog() async {
    final draft = {
      'idle_minutes': 0,
      'lock_hidden': false,
      'days': 0,
      'keep': 5,
      'privacy': 'private',
      'folder': '',
      ...options,
    };
    final result = await showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, refresh) {
          Widget choice(String key, String title, Map entries) =>
              DropdownButtonFormField<dynamic>(
                value: draft[key],
                decoration: InputDecoration(
                  labelText: title,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 18,
                  ),
                ),
                isExpanded: true,
                items: [
                  for (final e in entries.entries)
                    DropdownMenuItem(value: e.key, child: Text(e.value)),
                ],
                onChanged: (v) => refresh(() => draft[key] = v),
              );
          return AlertDialog(
            scrollable: true,
            title: Text(tr('Vault settings')),
            titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
            contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
            actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
            content: SizedBox(
              width: 360,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      tr('Session'),
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  SizedBox(height: 16),
                  choice('idle_minutes', tr('Auto-lock after inactivity'), {
                    0: tr('Never'),
                    1: tr('1 minute'),
                    5: tr('5 minutes'),
                    15: tr('15 minutes'),
                    30: tr('30 minutes'),
                    60: tr('1 hour'),
                    240: tr('4 hours'),
                  }),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(tr('Lock when minimized')),
                    value: draft['lock_hidden'] == true,
                    onChanged: (value) =>
                        refresh(() => draft['lock_hidden'] = value),
                  ),
                  Text(
                    draft['idle_minutes'] == 0 && draft['lock_hidden'] == false
                        ? tr(
                            'Anyone using this computer can access your open vault until you lock it or close the app.',
                          )
                        : tr(
                            'Closing the app always locks the vault. Inactivity includes time minimized.',
                          ),
                  ),
                  Divider(height: 32),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      tr('Backups and reminders'),
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    tr(
                      'Checks run while unlocked and catch up on next unlock.',
                    ),
                  ),
                  SizedBox(height: 20),
                  choice('days', tr('Encrypted backup'), {
                    0: tr('Off'),
                    1: tr('Daily'),
                    7: tr('Weekly'),
                    30: tr('Every 30 days'),
                  }),
                  if (draft['days'] != 0) ...[
                    const SizedBox(height: 8),
                    TextButton.icon(
                      icon: const Icon(Icons.folder_open),
                      onPressed: () async {
                        final path = await send('pickSchedule');
                        if (c.mounted && path != null)
                          refresh(() => draft['folder'] = path);
                      },
                      label: Text(
                        draft['folder'] == ''
                            ? tr('Choose backup folder')
                            : draft['folder'],
                      ),
                    ),
                    SizedBox(height: 12),
                    choice('keep', tr('Keep automatic backups'), {
                      2: tr('Latest 2'),
                      5: tr('Latest 5'),
                      10: tr('Latest 10'),
                      30: tr('Latest 30'),
                    }),
                  ],
                  SizedBox(height: 20),
                  choice('privacy', tr('Windows notifications'), {
                    'private': tr('Generic message'),
                    'detailed': tr('Include document title'),
                    'off': tr('Off'),
                  }),
                  if (draft['privacy'] == 'detailed') ...[
                    SizedBox(height: 12),
                    Text(
                      tr(
                        'Titles may remain in Windows notification history after locking.',
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: Text(tr('Cancel')),
              ),
              FilledButton(
                onPressed: draft['days'] != 0 && draft['folder'] == ''
                    ? null
                    : () => Navigator.pop(c, jsonEncode(draft)),
                child: Text(tr('Save')),
              ),
            ],
          );
        },
      ),
    );
    if (mounted && result != null) await preference('configure', value: result);
  }

  Future<void> checkDue() async {
    if (!mounted ||
        busy ||
        checking ||
        token.isEmpty ||
        ModalRoute.of(context)?.isCurrent != true)
      return;
    checking = true;
    bool notifying = false;
    try {
      final now = DateTime.now();
      final due = {
        for (final d in docs)
          if (alertKey(d, now) != null) d: alertKey(d, now),
      };
      if (due.isNotEmpty && options['privacy'] != 'off') {
        notifying = true;
        change(() => busy = true);
        final message = options['privacy'] == 'detailed'
            ? displayTitle(due.keys.first) +
                  ' / ' +
                  due.keys.first['reminder']['date']
            : tr('Check your document reminders.');
        try {
          await const MethodChannel(
            'mybriefcase/alerts',
          ).invokeMethod<void>('notify', message);
        } catch (_) {
          if (mounted)
            notice = tr('Windows alerts unavailable. Check Deadlines on Home.');
        }
        for (final e in due.entries) {
          if (!mounted) return;
          final response = await widget.request({
            'action': 'reminder',
            'token': token,
            'id': e.key['id'],
            'value': jsonEncode({...e.key['reminder'], 'notified': e.value}),
          });
          if (!mounted) return;
          update(response);
        }
      }
      if (!mounted) return;
      notifying = false;
      change(() {
        busy = false;
        warning = '';
      });
      if ((options['days'] ?? 0) > 0) {
        final saved = await send('runDue');
        if (mounted && saved == true)
          change(() => notice = tr('Automatic backup verified.'));
      }
    } catch (_) {
      if (mounted)
        change(() {
          if (notifying) {
            busy = false;
            notice = tr('Reminder check failed.');
          } else {
            warning = tr(
              'Automatic check failed. Check the backup drive and vault. Retrying in one minute.',
            );
          }
        });
    } finally {
      checking = false;
    }
  }
}
