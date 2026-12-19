import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models.dart';
import '../../design_system/design_system.dart';
import '../../platform/halo_bridge.dart';

/// Contacts (spec §3.3/§5.4): search, alphabetical sections, multiple numbers,
/// per-contact poster/SIM/ringtone/notes/block settings.
class ContactsScreen extends ConsumerStatefulWidget {
  const ContactsScreen({super.key});
  @override
  ConsumerState<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends ConsumerState<ContactsScreen> {
  final TextEditingController _search = TextEditingController();
  List<Contact> _contacts = const [];
  bool _loading = true;
  String? _error;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _load();
    _search.addListener(() {
      _debounce?.cancel();
      _debounce = Timer(
        const Duration(milliseconds: 300),
        () => _load(query: _search.text),
      );
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({String? query}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final caps = await ref.read(haloBridgeProvider).getCapabilities();
      if (!caps.hasReadContacts) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _contacts = const [];
          _error = 'permission';
        });
        return;
      }
      final contacts = await ref
          .read(haloBridgeProvider)
          .queryContacts(
            query: (query == null || query.isEmpty) ? null : query,
            limit: 500,
          );
      if (!mounted) return;
      setState(() {
        _contacts = contacts;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  String _sectionKey(Contact c) {
    if (c.displayName.isEmpty) return '#';
    final first = c.displayName[0].toUpperCase();
    return RegExp(r'[A-Z]').hasMatch(first) ? first : '#';
  }

  Future<void> _requestPermission() async {
    await ref.read(haloBridgeProvider).requestPermissions(const [
      'android.permission.READ_CONTACTS',
      'android.permission.WRITE_CONTACTS',
    ]);
    _load();
  }

  void _openContact(Contact contact) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => ContactDetailSheet(contact: contact),
    ).then((_) => _load(query: _search.text.isEmpty ? null : _search.text));
  }

  @override
  Widget build(BuildContext context) {
    final capsAsync = ref.watch(capabilitiesProvider);
    final hasPermission = capsAsync.maybeWhen(
      data: (c) => c.hasReadContacts,
      orElse: () => true,
    );
    // Group alphabetically.
    final groups = <String, List<Contact>>{};
    for (final c in _contacts) {
      groups.putIfAbsent(_sectionKey(c), () => []).add(c);
    }
    final sections = groups.keys.toList()..sort();

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          children: [
            PhoneHeader(
              'Contacts',
              action: SurfaceAction(
                tooltip: 'New contact',
                icon: Icons.add_rounded,
                onPressed: () async {
                  final ok = await ref
                      .read(haloBridgeProvider)
                      .createContact('');
                  if (context.mounted && !ok) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('No contact editor available.'),
                      ),
                    );
                  }
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
              child: TextField(
                controller: _search,
                decoration: const InputDecoration(
                  hintText: 'Search contacts',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () =>
                    _load(query: _search.text.isEmpty ? null : _search.text),
                child: _body(sections, groups, hasPermission),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(
    List<String> sections,
    Map<String, List<Contact>> groups,
    bool hasPermission,
  ) {
    if (!hasPermission || _error == 'permission') {
      return ListView(
        children: [
          EmptyState(
            icon: Icons.contacts_outlined,
            title: 'Contacts permission needed',
            subtitle: 'Grant access to see your contacts here. Dialing and receiving calls still work without it — numbers just show as numbers.',
            action: FilledButton(
              onPressed: _requestPermission,
              child: const Text('Grant permission'),
            ),
          ),
        ],
      );
    }
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return ListView(
        children: [
          EmptyState(
            icon: Icons.error_outline,
            title: 'Could not load contacts',
            subtitle: _error,
            action: FilledButton(onPressed: _load, child: const Text('Retry')),
          ),
        ],
      );
    }
    if (_contacts.isEmpty) {
      return ListView(
        children: const [
          EmptyState(
            icon: Icons.person_search,
            title: 'No contacts found',
            subtitle: 'Try a different search, or add contacts in your system contacts app.',
          ),
        ],
      );
    }
    return ListView(
      children: [
        for (final section in sections) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Text(
              section,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          for (final c in groups[section]!) ...[
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              minVerticalPadding: 6,
              leading: PosterAvatar(
                name: c.displayName,
                number: c.numbers.isEmpty ? null : c.numbers.first,
                size: 42,
              ),
              title: Text(
                c.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w500,
                ),
              ),
              subtitle: Text(c.numbers.isEmpty ? '' : c.numbers.first),
              trailing: c.isFavorite
                  ? Icon(
                      Icons.star,
                      color: Theme.of(context).colorScheme.onSurface,
                      size: 18,
                    )
                  : const Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: Colors.grey,
                    ),
              onTap: () => _openContact(c),
            ),
            Divider(
              height: 1,
              thickness: .5,
              indent: 78,
              color: Theme.of(context).dividerColor,
            ),
          ],
        ],
        const SizedBox(height: 24),
      ],
    );
  }
}

class ContactDetailSheet extends ConsumerStatefulWidget {
  final Contact contact;
  const ContactDetailSheet({super.key, required this.contact});
  @override
  ConsumerState<ContactDetailSheet> createState() => _ContactDetailSheetState();
}

class _ContactDetailSheetState extends ConsumerState<ContactDetailSheet> {
  ContactPref? _pref;
  List<PhoneAccount> _accounts = const [];
  List<String> _blocked = const [];
  String _note = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final bridge = ref.read(haloBridgeProvider);
    try {
      final pref = await bridge.getContactPref(
        lookupKey: widget.contact.lookupKey,
        number: widget.contact.numbers.isEmpty
            ? null
            : widget.contact.numbers.first,
      );
      final accounts = await bridge.getPhoneAccounts();
      final blocked = await bridge.getBlockedNumbers();
      final notes = await bridge.getNotes(contactRef: widget.contact.lookupKey);
      if (!mounted) return;
      setState(() {
        _pref = pref;
        _accounts = accounts;
        _blocked = blocked;
        _note = notes.isEmpty ? '' : notes.first['note']?.toString() ?? '';
      });
    } catch (_) {}
  }

  Future<void> _savePref(Map<String, dynamic> patch) async {
    final base = <String, dynamic>{
      'id': _pref?.id ?? '',
      'lookupKey': widget.contact.lookupKey,
      'numbers': widget.contact.numbers,
      'favoriteRank': _pref?.favoriteRank,
      'preferredAccount': _pref?.preferredAccount,
      'ringtoneRef': _pref?.ringtoneRef,
      'activePosterId': _pref?.activePosterId,
      'blocked': _pref?.blocked ?? false,
    }..addAll(patch);
    // Remove nulls the native layer treats as "unchanged" only for rank; keep JSON clean.
    base.removeWhere(
      (k, v) =>
          v == null &&
          k != 'preferredAccount' &&
          k != 'ringtoneRef' &&
          k != 'activePosterId',
    );
    try {
      await ref.read(haloBridgeProvider).saveContactPref(base);
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not save: $e')));
      }
    }
  }

  bool get _isBlocked =>
      widget.contact.numbers.any((n) => _blocked.contains(n)) ||
      (_pref?.blocked ?? false);

  Future<void> _toggleFavorite(bool value) async {
    final ok = await ref
        .read(haloBridgeProvider)
        .setContactFavorite(widget.contact.id, value);
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Favorites need contacts write permission. Grant it and try again.',
          ),
        ),
      );
    }
    await _savePref({
      'favoriteRank': value
          ? DateTime.now().millisecondsSinceEpoch % 100000
          : null,
    });
  }

  Future<void> _editPoster() async {
    final result = await Navigator.of(context).pushNamed<Map<String, dynamic>>(
      '/poster',
      arguments: {
        'contactRef': widget.contact.lookupKey,
        'name': widget.contact.displayName,
        'number': widget.contact.numbers.isEmpty
            ? null
            : widget.contact.numbers.first,
      },
    );
    if (!mounted) return;
    if (result != null) await _load();
  }

  Future<void> _pickRingtone() async {
    final bridge = ref.read(haloBridgeProvider);
    try {
      final uri = await bridge.pickRingtone();
      if (uri == null) return;
      final ok = await bridge.setContactRingtone(widget.contact.id, uri);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok ? 'Ringtone updated.' : 'Could not set ringtone (permission?).',
          ),
        ),
      );
      await _savePref({'ringtoneRef': uri});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Ringtone picker failed: $e')));
      }
    }
  }

  Future<void> _editNotes() async {
    final controller = TextEditingController();
    final notes = await ref
        .read(haloBridgeProvider)
        .getNotes(contactRef: widget.contact.lookupKey);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Notes'),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (notes.isNotEmpty)
                ...notes
                    .take(5)
                    .map(
                      (n) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text('• ${n['note'] ?? ''}'),
                      ),
                    ),
              TextField(
                controller: controller,
                maxLines: 3,
                decoration: const InputDecoration(hintText: 'Add a note…'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: () async {
              final text = controller.text.trim();
              if (text.isNotEmpty) {
                await ref
                    .read(haloBridgeProvider)
                    .saveNote(
                      contactRef: widget.contact.lookupKey,
                      number: widget.contact.numbers.isEmpty
                          ? null
                          : widget.contact.numbers.first,
                      note: text,
                    );
              }
              if (dialogContext.mounted) Navigator.of(dialogContext).pop();
            },
            child: const Text('Save note'),
          ),
        ],
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _toggleBlock() async {
    final bridge = ref.read(haloBridgeProvider);
    final number = widget.contact.numbers.isEmpty
        ? null
        : widget.contact.numbers.first;
    if (number == null) return;
    try {
      if (_isBlocked) {
        await bridge.unblockNumber(number);
      } else {
        await bridge.blockNumber(number);
      }
      await _savePref({'blocked': !_isBlocked});
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _isBlocked
                  ? 'Unblocked $number'
                  : 'Blocked $number (local blocklist)',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Block change failed: $e')));
      }
    }
  }

  Widget _headerAction(IconData icon, String tooltip, VoidCallback? onPressed) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: scheme.onSurface.withValues(alpha: .10),
        foregroundColor: scheme.onSurface,
        minimumSize: const Size(54, 54),
      ),
      icon: Icon(icon, size: 24),
    );
  }

  Widget _card({required Widget child}) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).inputDecorationTheme.fillColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: scheme.onSurface.withValues(alpha: .06)),
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
  }

  @override
  Widget build(BuildContext context) {
    final contact = widget.contact;
    final scheme = Theme.of(context).colorScheme;
    final firstNumber = contact.numbers.isEmpty ? null : contact.numbers.first;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    scheme.surfaceContainerHighest,
                    scheme.surface.withValues(alpha: .55),
                  ],
                ),
                border: Border.all(
                  color: scheme.onSurface.withValues(alpha: .07),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                child: Column(
                  children: [
                    PosterAvatar(
                      name: contact.displayName,
                      number: firstNumber,
                      size: 92,
                      portrait: true,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      contact.displayName,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.6,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _headerAction(
                          Icons.chat_bubble_rounded,
                          'Message',
                          firstNumber == null
                              ? null
                              : () async {
                                  final messenger = ScaffoldMessenger.of(
                                    context,
                                  );
                                  final ok = await ref
                                      .read(haloBridgeProvider)
                                      .openSms(firstNumber);
                                  if (mounted && !ok) {
                                    messenger.showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'No messaging app available.',
                                        ),
                                      ),
                                    );
                                  }
                                },
                        ),
                        const SizedBox(width: 18),
                        _headerAction(
                          Icons.call_rounded,
                          'Call',
                          firstNumber == null
                              ? null
                              : () => placeCallWithSimChoice(
                                  context,
                                  ref,
                                  firstNumber,
                                  preferredAccountId: _pref?.preferredAccount,
                                ),
                        ),
                        const SizedBox(width: 18),
                        _headerAction(Icons.share_rounded, 'Share', () async {
                          final messenger = ScaffoldMessenger.of(context);
                          final text = [
                            contact.displayName,
                            ?firstNumber,
                          ].join(' · ');
                          final ok = await ref
                              .read(haloBridgeProvider)
                              .shareText(text);
                          if (mounted && !ok) {
                            messenger.showSnackBar(
                              const SnackBar(
                                content: Text('Sharing is unavailable.'),
                              ),
                            );
                          }
                        }),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            _card(
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                leading: PosterAvatar(
                  name: contact.displayName,
                  number: firstNumber,
                  size: 38,
                  portrait: true,
                ),
                title: const Text(
                  'Contact Photo & Poster',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  _pref?.activePosterId != null
                      ? 'Poster set'
                      : 'Add a photo or poster',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _editPoster,
              ),
            ),
            const SizedBox(height: 14),
            if (contact.numbers.isNotEmpty)
              _card(
                child: Column(
                  children: [
                    for (var i = 0; i < contact.numbers.length; i++) ...[
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 4,
                        ),
                        title: Text(
                          i < contact.labels.length &&
                                  contact.labels[i].isNotEmpty
                              ? contact.labels[i][0].toUpperCase() +
                                    contact.labels[i].substring(1)
                              : 'Phone',
                          style: TextStyle(
                            fontSize: 13,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        subtitle: Text(
                          contact.numbers[i],
                          style: const TextStyle(fontSize: 17),
                        ),
                        trailing: IconButton(
                          tooltip: 'Call',
                          icon: Icon(Icons.call_rounded, color: scheme.primary),
                          onPressed: () => placeCallWithSimChoice(
                            context,
                            ref,
                            contact.numbers[i],
                            preferredAccountId: _pref?.preferredAccount,
                          ),
                        ),
                        onTap: () => placeCallWithSimChoice(
                          context,
                          ref,
                          contact.numbers[i],
                          preferredAccountId: _pref?.preferredAccount,
                        ),
                      ),
                      if (i != contact.numbers.length - 1)
                        Divider(
                          height: 1,
                          indent: 16,
                          endIndent: 16,
                          color: Theme.of(context).dividerColor,
                        ),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: 14),
            _card(
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                title: const Text(
                  'Notes',
                  style: TextStyle(fontSize: 13, color: Colors.grey),
                ),
                subtitle: Text(
                  _note.isEmpty ? 'Add a note' : _note,
                  style: const TextStyle(fontSize: 16),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _editNotes,
              ),
            ),
            const SizedBox(height: 10),
            ListTile(
              leading: const Icon(Icons.star_outline),
              title: const Text('Favorite'),
              trailing: Switch(
                value: contact.isFavorite || _pref?.favoriteRank != null,
                onChanged: _toggleFavorite,
              ),
            ),
            if (_accounts.length > 1)
              ListTile(
                leading: const Icon(Icons.sim_card_outlined),
                title: const Text('Preferred SIM'),
                subtitle: Text(
                  _accounts
                          .where((a) => a.id == _pref?.preferredAccount)
                          .map((a) => a.label)
                          .firstOrNull ??
                      'System choice',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  final chosen = await showModalBottomSheet<PhoneAccount?>(
                    context: context,
                    builder: (sheetContext) => SafeArea(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ListTile(
                            leading: const Icon(Icons.phone_android),
                            title: const Text('System choice'),
                            onTap: () => Navigator.of(sheetContext).pop(null),
                          ),
                          for (final a in _accounts)
                            ListTile(
                              leading: const Icon(Icons.sim_card),
                              title: Text(a.label),
                              trailing: a.id == _pref?.preferredAccount
                                  ? Icon(
                                      Icons.check,
                                      color: Theme.of(sheetContext)
                                          .colorScheme
                                          .primary,
                                    )
                                  : null,
                              onTap: () => Navigator.of(sheetContext).pop(a),
                            ),
                        ],
                      ),
                    ),
                  );
                  await _savePref({'preferredAccount': chosen?.id});
                },
              ),
            ListTile(
              leading: const Icon(Icons.music_note_outlined),
              title: const Text('Ringtone'),
              subtitle: const Text('Uses the system ringtone picker'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _pickRingtone,
            ),
            ListTile(
              leading: Icon(
                _isBlocked ? Icons.block : Icons.block_outlined,
                color: _isBlocked
                    ? Theme.of(context).colorScheme.onSurface
                    : null,
              ),
              title: Text(_isBlocked ? 'Unblock' : 'Block number'),
              subtitle: const Text(
                'Local blocklist — screening role required for call-time blocking',
              ),
              onTap: _toggleBlock,
            ),
          ],
        ),
      ),
    );
  }
}
