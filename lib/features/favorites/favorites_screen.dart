import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models.dart';
import '../../design_system/design_system.dart';
import '../../platform/halo_bridge.dart';

class _FavoriteItem {
  final ContactPref pref;
  final Contact? contact;
  _FavoriteItem(this.pref, this.contact);
  String get name =>
      contact?.displayName ?? pref.numbers.firstOrNull ?? 'Unknown';
  String? get number =>
      pref.numbers.firstOrNull ?? contact?.numbers.firstOrNull;
}

/// Favorites (spec §3.3): poster thumbnails, reorder, remove, explicit call.
class FavoritesScreen extends ConsumerStatefulWidget {
  final VoidCallback? onBrowse;
  final bool active;
  final bool strip;
  const FavoritesScreen({
    super.key,
    this.onBrowse,
    this.active = true,
    this.strip = false,
  });
  @override
  ConsumerState<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends ConsumerState<FavoritesScreen> {
  List<_FavoriteItem> _items = const [];
  bool _loading = true;
  String? _error;

  @override
  void didUpdateWidget(FavoritesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _load();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final bridge = ref.read(haloBridgeProvider);
      final raw = await bridge.getFavorites();
      List<Contact> starred = const [];
      try {
        starred = await bridge.starredContacts();
      } on HaloBridgeException {
        /* Keep local favorites if the provider is unavailable. */
      }
      final byKey = {for (final c in starred) c.lookupKey: c};
      final items = <_FavoriteItem>[];
      for (final entry in raw) {
        final pref = ContactPref.fromMap(entry);
        Contact? contact = byKey.remove(pref.lookupKey);
        final number = pref.numbers.isEmpty ? null : pref.numbers.first;
        if (contact == null && number != null) {
          try {
            contact = await bridge.lookupContact(number);
          } catch (_) {}
        }
        items.add(_FavoriteItem(pref, contact));
        if (contact != null) byKey.remove(contact.lookupKey);
      }
      for (final contact in byKey.values) {
        final pref = await bridge.getContactPref(
          lookupKey: contact.lookupKey,
          number: contact.numbers.firstOrNull,
        );
        items.add(
          _FavoriteItem(
            pref ??
                ContactPref(
                  id: 'star:${contact.lookupKey}',
                  lookupKey: contact.lookupKey,
                  numbers: contact.numbers,
                ),
            contact,
          ),
        );
      }
      if (!mounted) return;
      setState(() {
        _items = items;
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

  Future<void> _persistOrder() async {
    final bridge = ref.read(haloBridgeProvider);
    for (var i = 0; i < _items.length; i++) {
      final item = _items[i];
      try {
        await bridge.saveContactPref({
          'id': item.pref.id,
          'lookupKey': item.pref.lookupKey,
          'numbers': item.pref.numbers,
          'favoriteRank': i,
          'preferredAccount': item.pref.preferredAccount,
          'ringtoneRef': item.pref.ringtoneRef,
          'activePosterId': item.pref.activePosterId,
          'blocked': item.pref.blocked,
        });
      } catch (_) {}
    }
  }

  Future<void> _remove(_FavoriteItem item) async {
    if (item.contact?.isFavorite == true) {
      final ok = await ref
          .read(haloBridgeProvider)
          .setContactFavorite(item.contact!.id, false);
      if (!mounted) return;
      if (!ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Remove the star in your Contacts app or allow contact edits.',
            ),
          ),
        );
        return;
      }
    }
    await ref.read(haloBridgeProvider).saveContactPref({
      'id': item.pref.id,
      'lookupKey': item.pref.lookupKey,
      'numbers': item.pref.numbers,
      'preferredAccount': item.pref.preferredAccount,
      'ringtoneRef': item.pref.ringtoneRef,
      'activePosterId': item.pref.activePosterId,
      'blocked': item.pref.blocked,
    });
    if (!mounted) return;
    setState(
      () => _items = _items.where((e) => e.pref.id != item.pref.id).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.strip) {
      final size = ((MediaQuery.sizeOf(context).width - 76) / 4).clamp(
        67.0,
        94.0,
      );
      if (_loading && _items.isEmpty) return const SizedBox.shrink();
      if (_items.isEmpty) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.add_circle_rounded),
              label: const Text('Add a favorite'),
              onPressed: widget.onBrowse,
            ),
          ),
        );
      }
      return SizedBox(
        height: size * 1.43 + 35,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
          itemCount: _items.length + 1,
          separatorBuilder: (_, _) => const SizedBox(width: 12),
          itemBuilder: (context, i) {
            final item = i == _items.length ? null : _items[i];
            final number = item?.number;
            return SizedBox(
              width: size,
              child: Semantics(
                button: true,
                label: item == null ? 'Add favorite' : 'Call ${item.name}',
                excludeSemantics: true,
                child: GestureDetector(
                  onTap: item == null
                      ? widget.onBrowse
                      : number == null
                      ? null
                      : () => placeCallWithSimChoice(
                          context,
                          ref,
                          number,
                          preferredAccountId: item.pref.preferredAccount,
                        ),
                  child: Column(
                    children: [
                      if (item == null)
                        Container(
                          height: size * 1.43,
                          width: size,
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .inputDecorationTheme
                                .fillColor,
                            borderRadius: BorderRadius.circular(size * .24),
                          ),
                          child: Icon(
                            Icons.add_rounded,
                            size: 30,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        )
                      else
                        PosterAvatar(
                          name: item.name,
                          number: number,
                          size: size,
                          portrait: true,
                        ),
                      const SizedBox(height: 5),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            children: [
                              if (item != null)
                                const Icon(Icons.call_rounded, size: 11),
                              const SizedBox(width: 3),
                              Text(
                                item?.name.split(' ').first ?? 'Add',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      );
    }
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          children: [
            const PhoneHeader('Favorites'),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return EmptyState(
        icon: Icons.error_outline,
        title: 'Could not load favorites',
        subtitle: _error,
        action: FilledButton(onPressed: _load, child: const Text('Retry')),
      );
    }
    if (_items.isEmpty) {
      return EmptyState(
        icon: Icons.star_rounded,
        action: FilledButton(
          onPressed: widget.onBrowse,
          child: const Text('Browse contacts'),
        ),
        title: 'No favorites yet',
        subtitle: 'Open a contact and turn on Favorite to pin them here.',
      );
    }
    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      itemCount: _items.length,
      // onReorderItem already adjusts newIndex for the removed item.
      onReorderItem: (oldIndex, newIndex) {
        setState(() {
          final item = _items.removeAt(oldIndex);
          _items.insert(newIndex, item);
        });
        _persistOrder();
      },
      itemBuilder: (context, index) {
        final item = _items[index];
        return Material(
          key: ValueKey(item.pref.id),
          color: Colors.transparent,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(vertical: 5),
            leading: PosterAvatar(
              name: item.name,
              number: item.number,
              size: 54,
            ),
            title: Text(
              item.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 17),
            ),
            subtitle: Text(
              item.number ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: Icon(
                    Icons.call,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  tooltip: 'Call',
                  onPressed: () {
                    final number = item.number;
                    if (number != null) {
                      placeCallWithSimChoice(
                        context,
                        ref,
                        number,
                        preferredAccountId: item.pref.preferredAccount,
                      );
                    }
                  },
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_horiz),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'poster', child: Text('Edit poster')),
                    PopupMenuItem(
                      value: 'remove',
                      child: Text('Remove from favorites'),
                    ),
                  ],
                  onSelected: (action) {
                    if (action == 'remove') {
                      _remove(item);
                      return;
                    }
                    Navigator.of(context)
                        .pushNamed(
                          '/poster',
                          arguments: {
                            'contactRef':
                                item.pref.lookupKey ?? item.number ?? '',
                            'name': item.name,
                            'number': item.number,
                          },
                        )
                        .then((_) {
                          if (mounted) _load();
                        });
                  },
                ),
              ],
            ),
            onTap: () {
              final number = item.number;
              if (number != null) {
                placeCallWithSimChoice(
                  context,
                  ref,
                  number,
                  preferredAccountId: item.pref.preferredAccount,
                );
              }
            },
          ),
        );
      },
    );
  }
}

extension _FirstOrNull<T> on List<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
