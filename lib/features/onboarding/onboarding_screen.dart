import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models.dart';
import '../../design_system/design_system.dart';
import '../../design_system/halo_light.dart';
import '../../platform/halo_bridge.dart';

/// Onboarding (spec §3.3): explains the default-dialer role, requests it through
/// the system UI, and requests permissions just-in-time. Preview mode is allowed
/// when the role is declined — no deceptive prompts, no fake role claim.
class OnboardingScreen extends ConsumerStatefulWidget {
  final VoidCallback? onContinue;
  const OnboardingScreen({super.key, this.onContinue});
  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  DeviceCapabilities? _caps;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      final caps = await ref.read(haloBridgeProvider).getCapabilities();
      if (!mounted) return;
      setState(() {
        _caps = caps;
        _error = null;
      });
      ref.invalidate(capabilitiesProvider);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not read device capabilities: $e');
    }
  }

  Future<void> _requestRole() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final held = await ref.read(haloBridgeProvider).requestDialerRole();
      await _refresh();
      if (!mounted) return;
      setState(() => _busy = false);
      if (held) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Halo is now your default phone app.')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Default phone app not set. You can continue in preview mode; calls will not work until Halo is default.',
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _requestPermissions() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Just-in-time, documented set only (spec §5.1). Photo Picker avoids broad
      // gallery access, so no storage permission is requested.
      await ref.read(haloBridgeProvider).requestPermissions(const [
        'android.permission.CALL_PHONE',
        'android.permission.READ_CONTACTS',
        'android.permission.READ_CALL_LOG',
        'android.permission.POST_NOTIFICATIONS',
        'android.permission.READ_PHONE_STATE',
      ]);
      await _refresh();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final caps = _caps;
    final roleHeld = caps?.roleHeld ?? false;
    return Scaffold(
      body: HaloLight(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(28, 32, 28, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Image.asset(
                          'assets/halo.png',
                          width: 104,
                          height: 104,
                          excludeFromSemantics: true,
                        ),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'Halo Dialer',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 36,
                          letterSpacing: -1,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        roleHeld ? 'Halo is your default phone app.' : 'Set Halo as your default phone app to make and answer calls.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 17,
                          height: 1.4,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 36),
                      GlassPanel(
                        padding: EdgeInsets.zero,
                        child: Column(
                          children: [
                            ListTile(
                              leading: Icon(
                                Icons.phone_in_talk_rounded,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              title: const Text('Incoming calls'),
                              subtitle: Text(
                                caps == null
                                    ? 'Checking access…'
                                    : caps.canUseFullScreenIntent
                                    ? 'Full-screen alerts allowed'
                                    : 'Notification alerts only',
                              ),
                            ),
                            Divider(
                              height: 1,
                              indent: 56,
                              color: Theme.of(context).dividerColor,
                            ),
                            ListTile(
                              leading: Icon(
                                Icons.people_rounded,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              title: const Text('Contacts & history'),
                              subtitle: Text(
                                caps == null
                                    ? 'Checking access…'
                                    : caps.hasReadContacts &&
                                          caps.hasReadCallLog
                                    ? 'Access granted'
                                    : 'Allow names and recent calls',
                              ),
                              trailing: const Icon(Icons.chevron_right_rounded),
                              onTap: _busy ? null : _requestPermissions,
                            ),
                          ],
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 16),
                        Text(
                          _error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurface,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      const SizedBox(height: 36),
                      FilledButton(
                        onPressed: _busy
                            ? null
                            : roleHeld
                            ? _requestPermissions
                            : _requestRole,
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          textStyle: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        child: Text(
                          _busy
                              ? 'Please wait…'
                              : roleHeld
                              ? 'Review permissions'
                              : 'Use Halo for calls',
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          if (widget.onContinue != null) {
                            widget.onContinue!();
                          } else {
                            Navigator.of(context).pop();
                          }
                        },
                        child: Text(
                          roleHeld ? 'Continue' : 'Continue in preview mode',
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'You can switch back anytime in Android Settings under Default apps.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
