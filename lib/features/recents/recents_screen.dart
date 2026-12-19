import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;

import '../../design_system/halo_light.dart';

import '../favorites/favorites_screen.dart';
import '../contacts/contacts_screen.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models.dart';
import '../../design_system/design_system.dart';
import '../../platform/halo_bridge.dart';

/// Recents (spec §3.3): reads the OS call history — never fake records.
/// Grouped by day section, filterable, deletable with confirmation.
class RecentsScreen extends ConsumerStatefulWidget {
  final bool active, search, voicemail;
  final VoidCallback? onBrowse;
  const RecentsScreen({
    super.key,
    this.active = true,
    this.search = false,
    this.voicemail = false,
    this.onBrowse,
  });
  @override
  ConsumerState<RecentsScreen> createState() => _RecentsScreenState();
}

class _RecentsScreenState extends ConsumerState<RecentsScreen> {
  String _filter = 'all';
  bool _editing = false;
  List<Contact> _contacts = const [];
  bool _canIdentify = false;
  int _revision = 0;
  late final AppLifecycleListener _listener;
  List<CallLogEntry> _entries = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(
      onResume: () {
        if (widget.active) _load();
      },
    );
    if (widget.voicemail) _filter = 'voicemail';
    _load();
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(RecentsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    final revision = ++_revision;
    setState(() {
      _loading = _entries.isEmpty;
      _error = null;
    });
    try {
      final bridge = ref.read(haloBridgeProvider);
      final caps = await bridge.getCapabilities();
      if (!mounted || revision != _revision) return;
      _canIdentify = caps.hasReadContacts;
      if (widget.search && _canIdentify) {
        try {
          final contacts = await bridge.queryContacts(limit: 1000);
          if (!mounted || revision != _revision) return;
          _contacts = contacts;
        } catch (_) {
          _contacts = [];
        }
      }
      if (!caps.hasReadCallLog) {
        if (!mounted || revision != _revision) return;
        setState(() {
          _entries = [];
          _loading = false;
          _error = 'permission';
        });
        return;
      }
      final entries = await bridge.queryCallLog(limit: 300);
      if (!mounted || revision != _revision) return;
      setState(() {
        _entries = entries;
        if (!_canIdentify && _filter == 'unknown') _filter = 'all';
        _loading = false;
      });
    } catch (e) {
      if (!mounted || revision != _revision) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _requestPermission() async {
    await ref.read(haloBridgeProvider).requestPermissions(const [
      'android.permission.READ_CALL_LOG',
    ]);
    _load();
  }

  IconData _typeIcon(CallLogEntry e) {
    switch (e.type) {
      case 'incoming':
        return Icons.call_received;
      case 'outgoing':
        return Icons.call_made;
      case 'missed':
        return Icons.call_missed;
      case 'rejected':
        return Icons.call_end;
      case 'blocked':
        return Icons.block;
      case 'voicemail':
        return Icons.voicemail;
      default:
        return Icons.phone;
    }
  }

  Color _typeColor(CallLogEntry e) {
    switch (e.type) {
      case 'missed':
      case 'rejected':
        return Theme.of(context).colorScheme.onSurface;
      default:
        return Theme.of(context).colorScheme.onSurfaceVariant;
    }
  }

  String _dayKey(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return MaterialLocalizations.of(context).formatShortDate(dt);
  }

  Future<void> _openEntry(CallLogEntry entry) async {
    final bridge = ref.read(haloBridgeProvider);
    ContactPref? pref;
    try {
      pref = await bridge.getContactPref(number: entry.number);
    } catch (_) {}
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: PosterAvatar(
                  name: entry.displayName,
                  number: entry.number,
                  size: 72,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                entry.displayName,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                '${formatCallDate(entry.date)} · ${_typeLabel(entry)}'
                '${entry.durationSeconds > 0 ? ' · ${formatDuration(Duration(seconds: entry.durationSeconds))}' : ''}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              if (entry.number.isNotEmpty)
                FilledButton.icon(
                  icon: const Icon(Icons.call),
                  label: const Text('Call back'),
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    placeCallWithSimChoice(
                      context,
                      ref,
                      entry.number,
                      preferredAccountId: pref?.preferredAccount,
                    );
                  },
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Edit poster'),
                onPressed: () {
                  Navigator.of(sheetContext).pop();
                  Navigator.of(context).pushNamed(
                    '/poster',
                    arguments: {
                      'contactRef': pref?.lookupKey ?? entry.number,
                      'name': entry.displayName,
                      'number': entry.number,
                    },
                  );
                },
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.sticky_note_2_outlined),
                      label: const Text('Add note'),
                      onPressed: () async {
                        final controller = TextEditingController();
                        final ok = await showDialog<bool>(
                          context: sheetContext,
                          builder: (dialogContext) => AlertDialog(
                            title: const Text('Call note'),
                            content: TextField(
                              controller: controller,
                              maxLines: 3,
                              decoration: const InputDecoration(
                                hintText: 'Note for this number…',
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () =>
                                    Navigator.of(dialogContext).pop(false),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                onPressed: () =>
                                    Navigator.of(dialogContext).pop(true),
                                child: const Text('Save'),
                              ),
                            ],
                          ),
                        );
                        if (ok == true && controller.text.trim().isNotEmpty) {
                          await bridge.saveNote(
                            number: entry.number,
                            contactRef: pref?.lookupKey,
                            note: controller.text.trim(),
                          );
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.block_outlined),
                      label: const Text('Block'),
                      onPressed: () async {
                        await bridge.blockNumber(entry.number);
                        if (sheetContext.mounted) {
                          Navigator.of(sheetContext).pop();
                        }
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Blocked ${entry.number} (local blocklist)',
                              ),
                            ),
                          );
                        }
                      },
                    ),
                  ),
                ],
              ),
              TextButton.icon(
                icon: Icon(
                  Icons.delete_outline,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
                label: Text(
                  'Delete from history',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                onPressed: () async {
                  final confirmed = await showDialog<bool>(
                    context: sheetContext,
                    builder: (dialogContext) => AlertDialog(
                      title: const Text('Delete this entry?'),
                      content: Text(
                        'Remove ${entry.displayName} (${formatCallDate(entry.date)}) from call history? This needs call-log write permission.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () =>
                              Navigator.of(dialogContext).pop(false),
                          child: const Text('Cancel'),
                        ),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: Theme.of(dialogContext)
                                .colorScheme
                                .primary,
                            foregroundColor: Theme.of(dialogContext)
                                .colorScheme
                                .onPrimary,
                          ),
                          onPressed: () =>
                              Navigator.of(dialogContext).pop(true),
                          child: const Text('Delete'),
                        ),
                      ],
                    ),
                  );
                  if (confirmed == true) {
                    final ok = await bridge.deleteCallLog(entry.id);
                    if (sheetContext.mounted) Navigator.of(sheetContext).pop();
                    if (!mounted) return;
                    if (!ok) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Could not delete — call-log write permission may be missing.',
                          ),
                        ),
                      );
                    }
                    await _load();
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _typeLabel(CallLogEntry e) {
    switch (e.type) {
      case 'incoming':
        return 'Incoming';
      case 'outgoing':
        return 'Outgoing';
      case 'missed':
        return 'Missed';
      case 'rejected':
        return 'Rejected';
      case 'blocked':
        return 'Blocked';
      case 'voicemail':
        return 'Voicemail';
      default:
        return 'Call';
    }
  }

  String _query = '';
  static const _filters = {
    'all': 'Calls',
    'missed': 'Missed',
    'voicemail': 'Voicemail',
    'unknown': 'Unknown callers',
    'incoming': 'Incoming',
    'outgoing': 'Outgoing',
  };

  bool _matches(String name, String number) {
    if (_query.isEmpty || name.toLowerCase().contains(_query)) return true;
    final digits = _query.replaceAll(RegExp(r'\D'), '');
    return digits.isNotEmpty &&
        number.replaceAll(RegExp(r'\D'), '').contains(digits);
  }

  Future<void> _menu(bool unified) async {
    final result = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss call filters',
      barrierColor: Colors.black12,
      transitionDuration: const Duration(milliseconds: 160),
      pageBuilder: (ctx, _, _) {
        final color = Theme.of(ctx).colorScheme;
        return SafeArea(
          child: Align(
            alignment: Alignment.topRight,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 58, 14, 8),
              child: SizedBox(
                width: 255,
                child: GlassPanel(
                  radius: 26,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            for (final mode in ['Classic', 'Unified'])
                              Expanded(
                                child: TextButton(
                                  onPressed: () => Navigator.pop(ctx, mode),
                                  child: Column(
                                    children: [
                                      Icon(
                                        mode == 'Classic'
                                            ? CupertinoIcons.rectangle_grid_1x2
                                            : CupertinoIcons.rectangle_grid_2x2,
                                        size: 30,
                                        color: (mode == 'Unified') == unified
                                            ? color.primary
                                            : color.onSurfaceVariant,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        mode,
                                        style: TextStyle(
                                          color: color.onSurface,
                                        ),
                                      ),
                                      const SizedBox(height: 5),
                                      Icon(
                                        (mode == 'Unified') == unified
                                            ? CupertinoIcons
                                                  .checkmark_circle_fill
                                            : CupertinoIcons.circle,
                                        size: 21,
                                        color: (mode == 'Unified') == unified
                                            ? color.primary
                                            : color.onSurfaceVariant,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                        Divider(height: 8, color: Theme.of(ctx).dividerColor),
                        for (final entry in _filters.entries)
                          if (entry.key != 'unknown' || _canIdentify)
                            ListTile(
                              dense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              leading: Icon(
                                switch (entry.key) {
                                  'missed' => Icons.call_missed,
                                  'voicemail' => Icons.voicemail,
                                  'unknown' => Icons.person_search_outlined,
                                  'incoming' => Icons.call_received,
                                  'outgoing' => Icons.call_made,
                                  _ => CupertinoIcons.phone,
                                },
                                color: color.onSurface,
                                size: 20,
                              ),
                              title: Text(
                                entry.value,
                                style: const TextStyle(fontSize: 16),
                              ),
                              trailing: _filter == entry.key
                                  ? Icon(Icons.check, color: color.primary)
                                  : null,
                              onTap: () => Navigator.pop(ctx, entry.key),
                            ),
                        Divider(height: 8, color: Theme.of(ctx).dividerColor),
                        ListTile(
                          dense: true,
                          leading: const Icon(CupertinoIcons.gear_alt),
                          title: const Text('Settings'),
                          onTap: () => Navigator.pop(ctx, 'settings'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    if (!mounted || result == null) return;
    if (result == 'settings') {
      Navigator.pushNamed(context, '/settings');
      return;
    }
    if (result == 'Classic' || result == 'Unified') {
      final settings = ref.read(settingsProvider);
      ref
          .read(settingsProvider.notifier)
          .update(settings.copyWith(layout: result.toLowerCase()));
    }
    setState(() {
      _filter = _filters.containsKey(result) ? result : 'all';
      if (result == 'Unified') _query = '';
      _editing = false;
    });
  }

  Widget _bar(bool unified) {
    if (widget.search) {
      return Row(
        children: [
          const BackButton(),
          Expanded(
            child: TextField(
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Search contacts and calls',
                prefixIcon: Icon(CupertinoIcons.search),
              ),
              onChanged: (s) => setState(() => _query = s.trim().toLowerCase()),
            ),
          ),
          const SizedBox(width: 16),
        ],
      );
    }
    final title = _filter == 'all' && !unified ? 'Recents' : _filters[_filter]!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
      child: Row(
        children: [
          SizedBox(
            width: 68,
            child: TextButton(
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.onSurface,
                backgroundColor: Theme.of(context)
                    .inputDecorationTheme
                    .fillColor,
                padding: EdgeInsets.zero,
              ),
              onPressed: _entries.isEmpty && (!unified || widget.voicemail)
                  ? null
                  : () => setState(() => _editing = !_editing),
              child: Text(
                _editing ? 'Done' : 'Edit',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                letterSpacing: -.4,
              ),
            ),
          ),
          SizedBox(
            width: 68,
            child: Align(
              alignment: Alignment.centerRight,
              child: SurfaceAction(
                tooltip: widget.voicemail
                    ? 'Voicemail settings'
                    : 'Layout and filters',
                icon: widget.voicemail
                    ? CupertinoIcons.gear_alt
                    : Icons.filter_list_rounded,
                onPressed: widget.voicemail
                    ? _voicemailSettings
                    : () => _menu(unified),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _voicemailSettings() async {
    final opened = await ref.read(haloBridgeProvider).openVoicemailSettings();
    if (mounted && !opened) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Voicemail settings are unavailable on this phone.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final unified = ref.watch(settingsProvider).layout == 'unified';
    final groups = <String, List<CallLogEntry>>{};
    for (final e in _entries) {
      if (_filter == 'unknown'
          ? (e.cachedName?.trim().isNotEmpty ?? false)
          : _filter != 'all' && _filter != e.type) {
        continue;
      }
      if (!_matches(e.displayName, e.number)) {
        continue;
      }
      groups.putIfAbsent(_dayKey(e.date), () => []).add(e);
    }
    final sections = groups.keys
        .toList(); // already newest-first from query order

    final content = SafeArea(
      bottom: false,
      child: Column(
        children: [
          _bar(unified),
          if (!unified && !widget.voicemail && !widget.search)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextField(
                decoration: const InputDecoration(
                  hintText: 'Search calls',
                  prefixIcon: Icon(CupertinoIcons.search),
                ),
                onChanged: (s) =>
                    setState(() => _query = s.trim().toLowerCase()),
              ),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  if (unified && !widget.search && _filter == 'all') ...[
                    SliverToBoxAdapter(
                      child: FavoritesScreen(
                        key: ValueKey(_editing),
                        strip: true,
                        active: widget.active,
                        onBrowse: widget.onBrowse,
                      ),
                    ),
                    if (_editing)
                      SliverToBoxAdapter(
                        child: TextButton(
                          onPressed: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => Scaffold(
                                  appBar: AppBar(
                                    title: const Text('Edit favorites'),
                                  ),
                                  body: FavoritesScreen(
                                    onBrowse: () {
                                      Navigator.pop(context);
                                      widget.onBrowse?.call();
                                    },
                                  ),
                                ),
                              ),
                            );
                            if (mounted) setState(() => _editing = false);
                          },
                          child: const Text('Manage favorites'),
                        ),
                      ),
                  ],
                  if (widget.search && _query.isNotEmpty)
                    SliverList.list(
                      children: [
                        for (final c in _contacts.where(
                          (c) =>
                              c.numbers.any((n) => _matches(c.displayName, n)),
                        ))
                          ListTile(
                            leading: PosterAvatar(
                              name: c.displayName,
                              number: c.numbers.first,
                              size: 40,
                            ),
                            title: Text(c.displayName),
                            subtitle: Text(c.numbers.first),
                            onTap: () => showModalBottomSheet<void>(
                              context: context,
                              isScrollControlled: true,
                              builder: (_) => ContactDetailSheet(contact: c),
                            ),
                          ),
                      ],
                    ),
                  if (_filter == 'all' && (unified || widget.search))
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(20, 14, 20, 4),
                        child: Text(
                          'Recents',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 23,
                            letterSpacing: -.55,
                          ),
                        ),
                      ),
                    ),
                  _body(sections, groups),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: MediaQuery.paddingOf(context).bottom + 16,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: widget.search ? null : Colors.transparent,
      body: widget.search ? HaloLight(child: content) : content,
    );
  }

  Widget _body(List<String> sections, Map<String, List<CallLogEntry>> groups) {
    if (_error == 'permission') {
      return SliverToBoxAdapter(
        child: EmptyState(
          icon: Icons.history,
          title: 'Call history permission needed',
          subtitle: 'Allow Halo to show calls from your phone’s history.',
          action: FilledButton(
            onPressed: _requestPermission,
            child: const Text('Grant permission'),
          ),
        ),
      );
    }
    if (_loading) {
      return const SliverToBoxAdapter(
        child: Center(child: CircularProgressIndicator.adaptive()),
      );
    }
    if (_error != null) {
      return SliverToBoxAdapter(
        child: EmptyState(
          icon: Icons.error_outline,
          title: 'Could not load recents',
          subtitle: _error,
          action: FilledButton(onPressed: _load, child: const Text('Retry')),
        ),
      );
    }
    if (groups.isEmpty && _query.isNotEmpty) {
      return const SliverToBoxAdapter(
        child: EmptyState(icon: Icons.search, title: 'No matching calls'),
      );
    }
    if (groups.isEmpty) {
      if (_filter == 'voicemail') {
        return SliverToBoxAdapter(
          child: EmptyState(
            icon: Icons.voicemail,
            title: 'No voicemail in call history',
            subtitle: 'Your carrier may manage messages separately.',
            action: TextButton(
              onPressed: _voicemailSettings,
              child: const Text('Voicemail settings'),
            ),
          ),
        );
      }
      return const SliverToBoxAdapter(
        child: EmptyState(
          icon: Icons.phone_callback_outlined,
          title: 'No calls yet',
          subtitle: 'Your calls will appear here once you dial or receive one.',
        ),
      );
    }
    return SliverList.list(
      children: [
        for (final section in sections) ...[
          for (final e in groups[section]!) ...[
            ListTile(
              horizontalTitleGap: 10,
              minVerticalPadding: 6,
              contentPadding: const EdgeInsets.only(left: 20, right: 12),
              leading: PosterAvatar(
                name: e.displayName,
                number: e.number,
                size: 48,
              ),
              title: Text(
                e.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: (e.type == 'missed' || e.type == 'rejected')
                      ? Theme.of(context).colorScheme.onSurface
                      : null,
                ),
              ),
              subtitle: Row(
                children: [
                  Icon(_typeIcon(e), size: 15, color: _typeColor(e)),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      '${_typeLabel(e)}'
                      '${e.durationSeconds > 0 ? ' · ${formatDuration(Duration(seconds: e.durationSeconds))}' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    section == 'Today'
                        ? TimeOfDay.fromDateTime(e.date).format(context)
                        : section,
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    style: IconButton.styleFrom(
                      backgroundColor: Theme.of(context)
                          .inputDecorationTheme
                          .fillColor,
                    ),
                    icon: Icon(
                      _editing || e.number.isEmpty
                          ? CupertinoIcons.info
                          : CupertinoIcons.phone_fill,
                      size: 18,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    tooltip: _editing || e.number.isEmpty
                        ? 'Call details'
                        : 'Call back',
                    onPressed: _editing || e.number.isEmpty
                        ? () => _openEntry(e)
                        : () => placeCallWithSimChoice(context, ref, e.number),
                  ),
                ],
              ),
              onTap: () => _openEntry(e),
            ),
            Divider(
              height: 1,
              thickness: .5,
              indent: 82,
              color: Theme.of(context).dividerColor,
            ),
          ],
        ],
        const SizedBox(height: 24),
      ],
    );
  }
}
