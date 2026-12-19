import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models.dart';
import '../../design_system/design_system.dart';
import '../../platform/halo_bridge.dart';

/// Recording (spec §6): live two-way capture is unavailable to a third-party
/// dialer on stock ColorOS, so the library focuses on honest import/playback
/// of recordings exported from the previous dialer. No fake recorder UI.
class RecordingScreen extends ConsumerStatefulWidget {
  const RecordingScreen({super.key});
  @override
  ConsumerState<RecordingScreen> createState() => _RecordingScreenState();
}

class _RecordingScreenState extends ConsumerState<RecordingScreen> {
  RecordingCapabilities? _caps;
  List<RecordingItem> _items = const [];
  bool _loading = true;
  bool _playing = false;
  bool _paused = false;
  late final _bridge = ref.read(haloBridgeProvider);

  @override
  void dispose() {
    _bridge.stopRecording().catchError((_) {});
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final bridge = _bridge;
      final caps = await bridge.getRecordingCapabilities();
      final items = await bridge.listRecordings();
      if (!mounted) return;
      setState(() {
        _caps = caps;
        _items = items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not load recordings: $e')));
    }
  }

  Future<void> _import() async {
    try {
      final id = await ref.read(haloBridgeProvider).importRecording();
      if (!mounted) return;
      if (id != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Recording imported into the encrypted vault.'),
          ),
        );
      }
      await _load();
    } on HaloBridgeException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(friendlyBridgeError(e))));
    }
  }

  String _size(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final caps = _caps;
    return Scaffold(
      appBar: AppBar(title: const Text('Recordings')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                GlassPanel(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.mic_off,
                        color: Theme.of(context).colorScheme.primary,
                        size: 28,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Live call recording unavailable',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              caps?.reasonUnavailable ??
                                  'Live two-way cellular recording is not available to Halo on this device. '
                                      'Android reserves that audio path to privileged OEM apps such as ODialer; '
                                      'the dialer role alone does not grant it. If recording matters most, switch '
                                      'the default phone app back to ODialer in system Settings.',
                              style: TextStyle(
                                fontSize: 14,
                                height: 1.45,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Only one dialer can handle calls at a time. With everyone’s consent, export a recording from your dialer if available, then import it here for encrypted storage.',
                              style: TextStyle(fontSize: 14, height: 1.45),
                            ),
                            TextButton(
                              onPressed: () async {
                                final opened = await _bridge.openDefaultApps();
                                if (context.mounted && !opened) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Open Settings → Apps → Default apps → Phone app.',
                                      ),
                                    ),
                                  );
                                }
                              },
                              child: const Text('Choose default phone app'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _import,
                  icon: const Icon(Icons.file_download_outlined),
                  label: const Text('Import recording'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
                const SizedBox(height: 8),
                if (_playing)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      TextButton.icon(
                        icon: Icon(_paused ? Icons.play_arrow : Icons.pause),
                        label: Text(_paused ? 'Resume' : 'Pause'),
                        onPressed: () async {
                          await (_paused
                              ? _bridge.resumeRecording()
                              : _bridge.pauseRecording());
                          if (mounted) setState(() => _paused = !_paused);
                        },
                      ),
                      TextButton.icon(
                        icon: const Icon(Icons.stop),
                        label: const Text('Stop'),
                        onPressed: () async {
                          await ref.read(haloBridgeProvider).stopRecording();
                          if (mounted) setState(() => _playing = false);
                        },
                      ),
                    ],
                  ),
                const SectionHeader('Library'),
                if (_items.isEmpty)
                  const EmptyState(
                    icon: Icons.library_music_outlined,
                    title: 'No recordings imported yet',
                    subtitle: 'Import audio exported from your previous dialer. Files are encrypted with an Android Keystore key stored only on this device.',
                  )
                else
                  for (final item in _items)
                    Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        leading: const CircleAvatar(
                          child: Icon(Icons.play_arrow),
                        ),
                        title: Text(
                          item.contactLabel ??
                              item.fileName
                                  .replaceFirst(RegExp(r'^\d+_'), '')
                                  .replaceFirst(RegExp(r'\.enc$'), ''),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${formatCallDate(item.date)} · ${formatDuration(Duration(milliseconds: item.durationMs))} · ${_size(item.sizeBytes)} · ${item.provider}',
                        ),
                        trailing: PopupMenuButton<String>(
                          onSelected: (action) async {
                            final bridge = ref.read(haloBridgeProvider);
                            try {
                              switch (action) {
                                case 'play':
                                  await bridge.playRecording(item.id);
                                  if (mounted) {
                                    setState(() {
                                      _playing = true;
                                      _paused = false;
                                    });
                                  }
                                  break;
                                case 'export':
                                  final ok = await bridge.exportRecording(
                                    item.id,
                                    item.fileName,
                                  );
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        ok ? 'Exported.' : 'Export cancelled.',
                                      ),
                                    ),
                                  );
                                  break;
                                case 'delete':
                                  final confirmed = await showDialog<bool>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      title: const Text('Delete recording?'),
                                      content: const Text(
                                        'This removes the encrypted copy from Halo.',
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, false),
                                          child: const Text('Cancel'),
                                        ),
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, true),
                                          child: const Text('Delete'),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (confirmed != true || !mounted) return;
                                  await bridge.stopRecording();
                                  await bridge.deleteRecording(item.id);
                                  if (!mounted) return;
                                  setState(() => _playing = false);
                                  await _load();
                                  break;
                              }
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(
                                  context,
                                ).showSnackBar(SnackBar(content: Text('$e')));
                              }
                            }
                          },
                          itemBuilder: (menuContext) => const [
                            PopupMenuItem(value: 'play', child: Text('Play')),
                            PopupMenuItem(
                              value: 'export',
                              child: Text('Export (decrypted copy)'),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text('Delete'),
                            ),
                          ],
                        ),
                        onTap: () async {
                          try {
                            await ref
                                .read(haloBridgeProvider)
                                .playRecording(item.id);
                            if (mounted) {
                              setState(() {
                                _playing = true;
                                _paused = false;
                              });
                            }
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context)
                                  .showSnackBar(SnackBar(content: Text('$e')));
                            }
                          }
                        },
                      ),
                    ),
              ],
            ),
    );
  }
}
