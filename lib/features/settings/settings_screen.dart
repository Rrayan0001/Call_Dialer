import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoSlidingSegmentedControl;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models.dart';
import '../../design_system/design_system.dart';
import '../../platform/halo_bridge.dart';

/// Settings (spec §3.3/§7): appearance incl. AMOLED, glass/motion/haptics,
/// SIM defaults, lock-screen privacy, speed dial, spam library, recordings,
/// backup, redacted diagnostics, permissions.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});
  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  List<PhoneAccount> _accounts = const [];
  List<String> _blocked = const [];
  Map<String, dynamic> _diagnostics = const {};
  DeviceCapabilities? _caps;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final bridge = ref.read(haloBridgeProvider);
    try {
      final accounts = await bridge.getPhoneAccounts();
      final blocked = await bridge.getBlockedNumbers();
      final diagnostics = await bridge.getDiagnostics();
      final caps = await bridge.getCapabilities();
      if (!mounted) return;
      setState(() {
        _accounts = accounts;
        _blocked = blocked;
        _diagnostics = diagnostics;
        _caps = caps;
      });
    } catch (_) {}
  }

  Future<void> _editSpeedDial(String digit) async {
    final current = ref.read(settingsProvider).speedDial[digit] ?? '';
    final controller = TextEditingController(text: current);
    final saved = await showDialog<String?>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Speed dial $digit'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            hintText: 'Number (blank to clear)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(null),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved != null) {
      await ref
          .read(settingsProvider.notifier)
          .setSpeedDial(digit, saved.isEmpty ? null : saved);
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final caps = _caps;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          const SectionHeader('Appearance'),
          _segmented<String>(
            context,
            value: settings.themeMode,
            options: const {
              'system': 'System',
              'light': 'Light',
              'dark': 'Dark',
              'amoled': 'AMOLED',
            },
            onChanged: (v) => notifier.update(settings.copyWith(themeMode: v)),
          ),
          ListTile(
            title: const Text('Glass intensity'),
            subtitle: Slider(
              value: settings.glassIntensity,
              divisions: 10,
              onChanged: (v) =>
                  notifier.update(settings.copyWith(glassIntensity: v)),
            ),
          ),
          SwitchListTile.adaptive(
            title: const Text('Reduce motion'),
            value: settings.reduceMotion,
            onChanged: (v) =>
                notifier.update(settings.copyWith(reduceMotion: v)),
          ),
          SwitchListTile.adaptive(
            title: const Text('Haptics'),
            subtitle: const Text('Vibrate on key presses'),
            value: settings.haptics,
            onChanged: (v) => notifier.update(settings.copyWith(haptics: v)),
          ),
          const SectionHeader('Calling'),
          if (_accounts.length > 1)
            ListTile(
              leading: const Icon(Icons.sim_card_outlined),
              title: const Text('Default SIM'),
              subtitle: Text(
                _accounts
                        .where((a) => a.id == settings.defaultAccountId)
                        .map((a) => a.label)
                        .firstOrNull ??
                    'Ask each time / system choice',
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
                          leading: const Icon(Icons.help_outline),
                          title: const Text('Ask each time'),
                          onTap: () => Navigator.of(sheetContext).pop(null),
                        ),
                        for (final a in _accounts)
                          ListTile(
                            leading: const Icon(Icons.sim_card),
                            title: Text(a.label),
                            subtitle: Text(
                              a.isEnabled ? 'Enabled' : 'Disabled',
                            ),
                            trailing: a.id == settings.defaultAccountId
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
                await notifier.update(
                  settings.copyWith(
                    defaultAccountId: chosen?.id,
                    clearDefaultAccount: chosen == null,
                  ),
                );
                if (mounted) setState(() {});
              },
            ),
          ListTile(
            leading: const Icon(Icons.lock_outline),
            title: const Text('Lock-screen caller display'),
            subtitle: Text(switch (settings.lockPrivacy) {
              'nameOnly' => 'Name and number only',
              'generic' => 'Generic “Phone call”',
              _ => 'Full poster and name',
            }),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final chosen = await showModalBottomSheet<String>(
                context: context,
                builder: (sheetContext) => SafeArea(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final entry in const {
                        'full': (
                          'Full poster',
                          'Poster image and name on the lock screen',
                        ),
                        'nameOnly': (
                          'Name only',
                          'Poster hidden; name and number visible',
                        ),
                        'generic': ('Private', 'Shows only “Phone call”'),
                      }.entries)
                        ListTile(
                          title: Text(entry.value.$1),
                          subtitle: Text(entry.value.$2),
                          trailing: settings.lockPrivacy == entry.key
                              ? Icon(
                                  Icons.check,
                                  color: Theme.of(sheetContext)
                                      .colorScheme
                                      .primary,
                                )
                              : null,
                          onTap: () =>
                              Navigator.of(sheetContext).pop(entry.key),
                        ),
                    ],
                  ),
                ),
              );
              if (chosen != null) {
                await notifier.update(settings.copyWith(lockPrivacy: chosen));
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.dialpad),
            title: const Text('Speed dial'),
            subtitle: Text(
              settings.speedDial.isEmpty
                  ? 'Long-press 2–9 on the keypad'
                  : '${settings.speedDial.length} number(s) set',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              await showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (sheetContext) => SafeArea(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          'Speed dial (long-press on keypad)',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      for (var d = 2; d <= 9; d++)
                        ListTile(
                          leading: CircleAvatar(child: Text('$d')),
                          title: Text(settings.speedDial['$d'] ?? 'Not set'),
                          trailing: const Icon(Icons.edit_outlined),
                          onTap: () {
                            Navigator.of(sheetContext).pop();
                            _editSpeedDial('$d');
                          },
                        ),
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
              );
            },
          ),
          const SectionHeader('Spam & recording'),
          ListTile(
            leading: const Icon(Icons.block_outlined),
            title: const Text('Blocked numbers'),
            subtitle: Text(
              _blocked.isEmpty
                  ? 'Your local blocklist is empty'
                  : '${_blocked.length} blocked',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              await showModalBottomSheet<void>(
                context: context,
                builder: (sheetContext) => SafeArea(
                  child: _blocked.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(32),
                          child: Text(
                            'No blocked numbers. Block a number from Contacts or Recents.',
                          ),
                        )
                      : ListView(
                          children: [
                            for (final number in _blocked)
                              ListTile(
                                leading: Icon(
                                  Icons.block,
                                  color: Theme.of(sheetContext)
                                      .colorScheme
                                      .onSurface,
                                ),
                                title: Text(number),
                                trailing: TextButton(
                                  child: const Text('Unblock'),
                                  onPressed: () async {
                                    await ref
                                        .read(haloBridgeProvider)
                                        .unblockNumber(number);
                                    if (sheetContext.mounted) {
                                      Navigator.of(sheetContext).pop();
                                    }
                                    await _load();
                                  },
                                ),
                              ),
                          ],
                        ),
                ),
              );
              await _load();
            },
          ),
          ListTile(
            leading: const Icon(Icons.mic_outlined),
            title: const Text('Call recordings'),
            subtitle: Text(
              caps?.recording.state == 'unavailable'
                  ? 'Live recording unavailable — import & library'
                  : 'Recording library',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).pushNamed('/recordings'),
          ),
          const SectionHeader('Data'),
          ListTile(
            leading: const Icon(Icons.backup_outlined),
            title: const Text('Export backup'),
            subtitle: const Text(
              'Posters, prefs & settings (zip, you choose the location)',
            ),
            onTap: () async {
              final ok = await ref.read(haloBridgeProvider).exportBackup();
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(ok ? 'Backup exported.' : 'Backup cancelled.'),
                ),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.restore_outlined),
            title: const Text('Restore backup'),
            subtitle: const Text('Validates the archive before importing'),
            onTap: () async {
              try {
                final message = await ref
                    .read(haloBridgeProvider)
                    .importBackup();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(message ?? 'Restore cancelled.')),
                );
                await _load();
              } on HaloBridgeException catch (e) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Restore failed: ${e.message}')),
                );
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.delete_sweep_outlined),
            title: const Text('Clear orphaned poster cache'),
            onTap: () async {
              await ref.read(haloBridgeProvider).clearPosterCache();
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Cache cleaned. Active posters are kept.'),
                ),
              );
            },
          ),
          const SectionHeader('Phone app & diagnostics'),
          ListTile(
            leading: Icon(
              caps?.roleHeld == true
                  ? Icons.check_circle
                  : Icons.phone_android_outlined,
              color: caps?.roleHeld == true
                  ? Theme.of(context).colorScheme.primary
                  : null,
            ),
            title: Text(
              caps?.roleHeld == true
                  ? 'Halo is the default phone app'
                  : 'Halo is not the default phone app',
            ),
            subtitle: const Text(
              'Tap to request the role through the system dialog',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              await ref.read(haloBridgeProvider).requestDialerRole();
              ref.invalidate(capabilitiesProvider);
              await _load();
            },
          ),
          ListTile(
            leading: const Icon(Icons.vpn_key_outlined),
            title: const Text('Permissions'),
            subtitle: Text(
              caps == null
                  ? 'Checking…'
                  : 'Phone ${caps.hasCallPhone ? '✓' : '✗'} · Contacts ${caps.hasReadContacts ? '✓' : '✗'} · History ${caps.hasReadCallLog ? '✓' : '✗'} · Alerts ${caps.hasPostNotifications ? '✓' : '✗'}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).pushNamed('/onboarding'),
          ),
          if (_diagnostics.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.bug_report_outlined),
              title: const Text('Diagnostics (redacted)'),
              subtitle: Text(
                '${_diagnostics['model'] ?? ''} · Android ${_diagnostics['apiLevel'] ?? ''} · ${_diagnostics['accountCount'] ?? 0} account(s)',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                final text = _diagnostics.entries
                    .map((e) => '${e.key}: ${e.value}')
                    .join('\n');
                await showDialog<void>(
                  context: context,
                  builder: (dialogContext) => AlertDialog(
                    title: const Text('Diagnostics'),
                    content: SingleChildScrollView(
                      child: SelectableText(
                        text,
                        style: const TextStyle(
                          fontSize: 13,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: text));
                          if (dialogContext.mounted) {
                            Navigator.of(dialogContext).pop();
                          }
                        },
                        child: const Text('Copy'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        child: const Text('Close'),
                      ),
                    ],
                  ),
                );
              },
            ),
          const SectionHeader('About'),
          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('Halo Dialer'),
            subtitle: Text(
              'Every call has a personality.\nVersion 1.0.0 · Works offline · No account, ads, or analytics.\nTo switch back, use Android Settings → Apps → Default apps → Phone app.',
            ),
          ),
        ],
      ),
    );
  }

  Widget _segmented<T extends Object>(
    BuildContext context, {
    required T value,
    required Map<T, String> options,
    required ValueChanged<T> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: CupertinoSlidingSegmentedControl<T>(
        groupValue: value,
        children: {
          for (final e in options.entries)
            e.key: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  e.value,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ),
        },
        onValueChanged: (v) {
          if (v != null) onChanged(v);
        },
      ),
    );
  }
}
