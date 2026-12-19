import 'dart:async';
import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models.dart';
import '../../design_system/design_system.dart';
import '../../platform/halo_bridge.dart';

/// Flutter mirror of the active call (spec §3.3). The native ongoing-call
/// activity is authoritative on lock screen/background; this screen dispatches
/// the same bridge commands when Halo itself is in the foreground.
class CallPreviewScreen extends ConsumerStatefulWidget {
  const CallPreviewScreen({super.key});
  @override
  ConsumerState<CallPreviewScreen> createState() => _CallPreviewScreenState();
}

class _CallPreviewScreenState extends ConsumerState<CallPreviewScreen> {
  Timer? _ticker;
  bool _showKeypad = false;
  bool _showRoutes = false;
  List<AudioEndpoint> _endpoints = const [];
  String? _posterPath;
  String? _posterForNumber;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _loadPoster(String number) async {
    if (_posterForNumber == number) return;
    _posterForNumber = number;
    _posterPath = null;
    try {
      final path = await ref
          .read(haloBridgeProvider)
          .activePosterPathForNumber(number);
      if (!mounted || number != _posterForNumber) return;
      setState(() => _posterPath = path);
    } catch (_) {}
  }

  Future<void> _loadEndpoints() async {
    try {
      final endpoints = await ref.read(haloBridgeProvider).getAudioEndpoints();
      if (!mounted) return;
      setState(() => _endpoints = endpoints);
    } catch (_) {}
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } on HaloBridgeException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(friendlyBridgeError(e))));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final snapsAsync = ref.watch(callSnapshotsProvider);
    final snaps = snapsAsync.maybeWhen(
      data: (s) => s,
      orElse: () => const <CallSnapshot>[],
    );
    final snap =
        snaps.where((s) => s.isActive).firstOrNull ??
        snaps.where((s) => s.isRinging).firstOrNull ??
        snaps.where((s) => s.isLive).firstOrNull;

    if (snap == null) {
      return Scaffold(
        body: SafeArea(
          child: EmptyState(
            icon: Icons.phone_in_talk,
            title: 'No active call',
            subtitle:
                'Dial a number or answer an incoming call to see it here. '
                'On the lock screen, Halo shows the native call screen instead.',
            action: FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Back to dialer'),
            ),
          ),
        ),
      );
    }

    final number = snap.number;
    if (number != null) {
      _loadPoster(number);
    } else {
      _posterForNumber = null;
      _posterPath = null;
    }

    final bridge = ref.read(haloBridgeProvider);
    final stateText = _stateLabel(snap);

    final poster = _posterPath != null && File(_posterPath!).existsSync();
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (poster)
            Image.file(
              File(_posterPath!),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const ColoredBox(color: Colors.black),
            )
          else
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0xff050505),
                    Color(0xff1b1b1a),
                    Color(0xff2a2a28),
                  ],
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                ),
              ),
            ),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  poster ? Colors.black26 : Colors.white12,
                  Colors.transparent,
                  poster ? Colors.black54 : const Color(0xb8000000),
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) => SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: box.maxHeight),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 24,
                              ),
                              child: Column(
                                children: [
                                  if (snap.accountLabel != null)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: 0.18,
                                        ),
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                      child: Text(
                                        snap.accountLabel!,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                  const SizedBox(height: 8),
                                  Text(
                                    stateText,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                      fontFeatures: [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  if (!poster)
                                    Text(
                                      snap.displayName,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 31,
                                        fontWeight: FontWeight.w500,
                                        letterSpacing: -.8,
                                        shadows: [
                                          Shadow(
                                            color: Colors.black54,
                                            blurRadius: 12,
                                            offset: Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                    ),
                                  if (snap.callerLabel != null &&
                                      snap.number != null &&
                                      !poster)
                                    Text(
                                      snap.number!,
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 17,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (!snap.isRinging && (_showKeypad || _showRoutes))
                              Column(
                                children: [
                                  if (_showKeypad)
                                    _keypad(snap.sessionId)
                                  else
                                    _routes(snap),
                                  TextButton(
                                    onPressed: () => setState(() {
                                      _showRoutes = false;
                                      _showKeypad = false;
                                    }),
                                    child: const Text(
                                      'Hide',
                                      style: TextStyle(
                                        fontSize: 17,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            else if (poster)
                              Text(
                                snap.number ?? snap.displayName,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  shadows: [
                                    Shadow(color: Colors.black, blurRadius: 6),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                if (!snap.isRinging && (_showKeypad || _showRoutes))
                  _endButton(snap.sessionId, bridge)
                else
                  _controls(context, snap, bridge),
                const SizedBox(height: 28),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _stateLabel(CallSnapshot snap) {
    switch (snap.state) {
      case 'ringing':
      case 'new':
        return 'Incoming call';
      case 'dialing':
        return 'Dialing…';
      case 'connecting':
        return 'Connecting…';
      case 'selectingPhoneAccount':
        return 'Selecting SIM…';
      case 'active':
        return formatDuration(snap.elapsed());
      case 'holding':
        return 'On hold';
      case 'disconnecting':
        return 'Ending…';
      default:
        return snap.state;
    }
  }

  Widget _keypad(String sessionId) {
    final bridge = ref.read(haloBridgeProvider);
    const digits = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '*', '0', '#'];
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 48, vertical: 8),
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: .20),
            Colors.black.withValues(alpha: .28),
          ],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: .28)),
        borderRadius: BorderRadius.circular(28),
      ),
      child: GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisExtent: 62,
        children: [
          for (final d in digits)
            GestureDetector(
              onTapDown: (_) => _run(() => bridge.startDtmf(sessionId, d)),
              onTapUp: (_) => _run(() => bridge.stopDtmf(sessionId)),
              onTapCancel: () => _run(() => bridge.stopDtmf(sessionId)),
              child: Center(
                child: Text(
                  d,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _routes(CallSnapshot snap) {
    final bridge = ref.read(haloBridgeProvider);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 32, vertical: 8),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: .20),
            Colors.black.withValues(alpha: .28),
          ],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: .28)),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_endpoints.isEmpty)
            Text(
              'Audio route: ${snap.audioRoute}',
              style: const TextStyle(color: Colors.white70),
            )
          else
            for (final ep in _endpoints)
              ListTile(
                dense: true,
                leading: Icon(
                  ep.isCurrent ? Icons.volume_up : Icons.speaker_phone,
                  color: Colors.white,
                ),
                title: Text(
                  '${ep.isCurrent ? '● ' : ''}${ep.name}',
                  style: const TextStyle(color: Colors.white),
                ),
                onTap: () => _run(() async {
                  await bridge.requestAudioEndpoint(ep.id);
                  await _loadEndpoints();
                }),
              ),
        ],
      ),
    );
  }

  Widget _controls(BuildContext context, CallSnapshot snap, HaloBridge bridge) {
    final sessionId = snap.sessionId;
    Widget col(
      IconData icon,
      String label,
      bool enabled,
      String reason,
      VoidCallback onTap,
    ) {
      return Expanded(
        child: Opacity(
          opacity: enabled ? 1 : 0.4,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: enabled
                ? onTap
                : () =>
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text(reason))),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: [
                  ClipOval(
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                      child: Container(
                        width: 68,
                        height: 68,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: .34),
                          ),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors:
                                label == 'End' ||
                                    label == 'Unmute' ||
                                    label == 'Resume'
                                ? [Colors.white, const Color(0xffd8d8d2)]
                                : [
                                    Colors.white.withValues(alpha: .30),
                                    Colors.white.withValues(alpha: .09),
                                  ],
                          ),
                        ),
                        child: Icon(
                          icon,
                          color:
                              label == 'End' ||
                                  label == 'Unmute' ||
                                  label == 'Resume'
                              ? Colors.black
                              : Colors.white,
                          size: 28,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          if (!snap.isRinging) ...[
            Row(
              children: [
                col(Icons.volume_up_rounded, 'Audio', true, '', () {
                  setState(() {
                    _showRoutes = true;
                    _endpoints = const [];
                  });
                  _loadEndpoints();
                }),
                if (snap.state == 'holding')
                  col(
                    Icons.play_arrow_rounded,
                    'Resume',
                    true,
                    '',
                    () => _run(() => bridge.unhold(sessionId)),
                  )
                else
                  col(
                    Icons.pause_rounded,
                    'Hold',
                    snap.canHold && snap.state == 'active',
                    'Hold is unavailable for this call',
                    () => _run(() => bridge.hold(sessionId)),
                  ),
                col(
                  Icons.mic_off_rounded,
                  snap.isMuted ? 'Unmute' : 'Mute',
                  true,
                  '',
                  () => _run(() => bridge.setMute(!snap.isMuted)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                col(
                  Icons.more_horiz,
                  'More',
                  true,
                  '',
                  () => showModalBottomSheet<void>(
                    context: context,
                    showDragHandle: true,
                    builder: (ctx) => SafeArea(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ListTile(
                            leading: const Icon(Icons.merge),
                            title: const Text('Merge calls'),
                            enabled: snap.canMerge || snap.canConference,
                            onTap: () {
                              Navigator.pop(ctx);
                              _run(() => bridge.merge(sessionId));
                            },
                          ),
                          ListTile(
                            leading: const Icon(Icons.swap_horiz),
                            title: const Text('Swap calls'),
                            enabled: snap.canSwap,
                            onTap: () {
                              Navigator.pop(ctx);
                              _run(() => bridge.swap(sessionId));
                            },
                          ),
                          ListTile(
                            leading: const Icon(Icons.keyboard_arrow_down),
                            title: const Text('Return to dialer'),
                            onTap: () {
                              Navigator.pop(ctx);
                              Navigator.maybePop(context);
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                col(
                  Icons.call_end_rounded,
                  'End',
                  true,
                  '',
                  () => _disconnect(sessionId, bridge),
                ),
                col(
                  Icons.dialpad,
                  'Keypad',
                  true,
                  '',
                  () => setState(() => _showKeypad = true),
                ),
              ],
            ),
          ],
          if (snap.isRinging)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _roundButton(
                    'Decline',
                    Colors.white,
                    () => _run(() => bridge.reject(sessionId)),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(48),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                        child: Material(
                          color: Colors.black38,
                          child: InkWell(
                            onTap: () => _run(() => bridge.answer(sessionId)),
                            child: const Padding(
                              padding: EdgeInsets.all(5),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 31,
                                    backgroundColor: Colors.white,
                                    child: Icon(
                                      Icons.call_rounded,
                                      size: 30,
                                      color: Colors.black,
                                    ),
                                  ),
                                  Expanded(
                                    child: Text(
                                      'Answer',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 18,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                  SizedBox(width: 24),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _roundButton(String label, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 72,
        height: 72,
        decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        alignment: Alignment.center,
        child: Icon(
          label == 'Answer' ? Icons.call_rounded : Icons.call_end_rounded,
          semanticLabel: label,
          size: 34,
          color: color.computeLuminance() > .55 ? Colors.black : Colors.white,
        ),
      ),
    );
  }

  Future<void> _disconnect(String sessionId, HaloBridge bridge) =>
      _run(() async {
        await bridge.disconnect(sessionId);
        if (mounted && ModalRoute.of(context)?.isCurrent == true) {
          Navigator.maybePop(context);
        }
      });

  Widget _endButton(String sessionId, HaloBridge bridge) {
    return GestureDetector(
      onTap: () => _disconnect(sessionId, bridge),
      child: Container(
        width: 78,
        height: 78,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white,
        ),
        child: const Icon(Icons.call_end, color: Colors.black, size: 34),
      ),
    );
  }
}

extension _WhereFirstOrNull on Iterable<CallSnapshot> {
  CallSnapshot? get firstOrNull => isEmpty ? null : first;
}
