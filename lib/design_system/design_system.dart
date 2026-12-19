import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models.dart';
import '../platform/halo_bridge.dart';

/// Halo design tokens: warm black, ash, and off-white only.
class HaloTokens {
  static const lightBg = Color(0xFFFBFBF9);
  static const darkBg = Color(0xFF000000);
  static const lightText = Color(0xFF141413);
  static const darkText = Color(0xFFF7F7F3);
  static const lightSecondary = Color(0xFF73726E);
  static const darkSecondary = Color(0xFFA8A8A3);
  static const accentLight = Color(0xFF141413);
  static const accentDark = Color(0xFFF7F7F3);

  /// Legacy names retained for callers; both are now monochrome.
  static const callGreen = Color(0xFF141413);
  static const declineRed = Color(0xFF141413);

  static const spacing = <double>[4, 8, 12, 16, 20, 24, 32];
}

ThemeData haloTheme({required bool dark, bool amoled = false}) {
  final bg = dark
      ? (amoled ? const Color(0xFF000000) : const Color(0xFF101010))
      : HaloTokens.lightBg;
  final fg = dark ? HaloTokens.darkText : HaloTokens.lightText;
  final secondary = dark ? HaloTokens.darkSecondary : HaloTokens.lightSecondary;
  final accent = dark ? HaloTokens.accentDark : HaloTokens.accentLight;
  final glass = dark
      ? Colors.white.withValues(alpha: 0.08)
      : Colors.black.withValues(alpha: 0.045);
  final scheme = ColorScheme(
    brightness: dark ? Brightness.dark : Brightness.light,
    primary: accent,
    onPrimary: dark ? Colors.black : Colors.white,
    secondary: accent,
    onSecondary: dark ? Colors.black : Colors.white,
    surface: bg,
    onSurface: fg,
    surfaceContainerHighest: glass,
    onSurfaceVariant: secondary,
    error: fg,
    onError: dark ? Colors.black : Colors.white,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: bg,
    fontFamily: 'Roboto',
    textTheme:
        (dark
                ? Typography.material2021().white
                : Typography.material2021().black)
            .copyWith(
              bodyLarge: TextStyle(color: fg),
              bodyMedium: TextStyle(color: fg),
              titleLarge: TextStyle(color: fg, fontWeight: FontWeight.w700),
              titleMedium: TextStyle(color: fg, fontWeight: FontWeight.w600),
            ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      foregroundColor: fg,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: glass,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        minimumSize: const Size(48, 48),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        minimumSize: const Size(48, 48),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      filled: true,
      fillColor: dark
          ? Colors.white.withValues(alpha: 0.09)
          : Colors.black.withValues(alpha: 0.045),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: accent),
      ),
    ),
    dividerColor: dark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.06),
  );
}

/// Translucent blurred panel (spec §3.1 Liquid Glass). Falls back to a solid
/// contrast-safe fill when intensity is 0 or backdrop filtering is unavailable.
class GlassPanel extends ConsumerWidget {
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  const GlassPanel({
    super.key,
    required this.child,
    this.radius = 24,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final intensity = MediaQuery.highContrastOf(context)
        ? 0.0
        : settings.glassIntensity.clamp(0.0, 1.0);
    final sheen = Colors.white.withValues(
      alpha: (dark ? .10 : .34) * intensity,
    );
    Widget content = Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? [
                  Color(0xFF3A3A37).withValues(alpha: .38 + .24 * intensity),
                  const Color(0xFF111110)
                      .withValues(alpha: .48 + .20 * intensity),
                ]
              : [
                  Colors.white.withValues(alpha: .40 + .24 * intensity),
                  const Color(0xFFEDEDE8)
                      .withValues(alpha: .48 + .20 * intensity),
                ],
        ),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: dark
              ? Colors.white.withValues(alpha: .16 + .18 * intensity)
              : Colors.black.withValues(alpha: .055 + .025 * intensity),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? .34 : .10),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          Material(type: MaterialType.transparency, child: child),
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(radius * .82),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [sheen, Colors.white.withValues(alpha: 0)],
                    stops: const [0, .48],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    if (intensity > 0.02) {
      content = ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(
            sigmaX: 26 * intensity + 4,
            sigmaY: 26 * intensity + 4,
          ),
          child: content,
        ),
      );
    }
    if (onTap != null) {
      return GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: content,
      );
    }
    return content;
  }
}

class SurfaceAction extends StatelessWidget {
  const SurfaceAction({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });
  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return IconButton(
      tooltip: tooltip,
      style: IconButton.styleFrom(
        backgroundColor: dark
            ? Colors.white.withValues(alpha: .13)
            : Colors.white.withValues(alpha: .62),
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        shadowColor: Colors.black.withValues(alpha: .12),
        elevation: 2,
        minimumSize: const Size(40, 40),
      ),
      icon: Icon(icon, size: 22),
      onPressed: onPressed,
    );
  }
}

class PhoneHeader extends StatelessWidget {
  final String title;
  final Widget? action;
  const PhoneHeader(this.title, {super.key, this.action});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 12, 12, 4),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 34,
                height: 1.15,
                letterSpacing: -.95,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        ?action,
        SurfaceAction(
          tooltip: 'Settings',
          icon: CupertinoIcons.gear_alt,
          onPressed: () => Navigator.pushNamed(context, '/settings'),
        ),
      ],
    ),
  );
}

class SectionHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;
  const SectionHeader(this.title, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) {
    final secondary = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 16, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: secondary,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
  });
  @override
  Widget build(BuildContext context) {
    final secondary = Theme.of(context).colorScheme.onSurfaceVariant;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Theme.of(context).colorScheme.primary
                    .withValues(alpha: .09),
              ),
              child: Icon(
                icon,
                size: 40,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 8),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, color: secondary, height: 1.4),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    );
  }
}

String initialsOf(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((s) => s.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '?';
  return parts.take(2).map((p) => p.characters.first.toUpperCase()).join();
}

int _hash(String s) {
  var h = 0;
  for (final c in s.codeUnits) {
    h = (h * 31 + c) % 360;
  }
  return h;
}

/// Deterministic gradient avatar (initials fallback when no poster/photo).
class InitialsAvatar extends StatelessWidget {
  final String name;
  final double size;
  final String? posterPath;
  const InitialsAvatar({
    super.key,
    required this.name,
    this.size = 48,
    this.posterPath,
  });

  @override
  Widget build(BuildContext context) {
    if (posterPath != null && File(posterPath!).existsSync()) {
      return ClipOval(
        child: Image.file(
          File(posterPath!),
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _initials(context),
        ),
      );
    }
    return _initials(context);
  }

  Widget _initials(BuildContext context) {
    final shade = _hash(name) % 4;
    final top = HSLColor.fromAHSL(1, 0, 0, .34 + shade * .035).toColor();
    final bottom = HSLColor.fromAHSL(1, 0, 0, .16 + shade * .025).toColor();
    final gradient = LinearGradient(
      colors: [top, bottom],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, gradient: gradient),
      alignment: Alignment.center,
      child: Text(
        initialsOf(name),
        style: TextStyle(
          color: Colors.white,
          fontSize: size * 0.36,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Avatar that resolves the active poster thumbnail through the bridge.
class PosterAvatar extends ConsumerStatefulWidget {
  final bool portrait;
  final String name;
  final String? number;
  final double size;
  const PosterAvatar({
    this.portrait = false,
    super.key,
    required this.name,
    this.number,
    this.size = 48,
  });
  @override
  ConsumerState<PosterAvatar> createState() => _PosterAvatarState();
}

class _PosterAvatarState extends ConsumerState<PosterAvatar> {
  Uint8List? _photo;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(PosterAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.number != widget.number) {
      _photo = null;
      _load();
    }
  }

  Future<void> _load() async {
    final number = widget.number;
    if (number == null || number.isEmpty) return;
    try {
      final bridge = ref.read(haloBridgeProvider);
      final data = await bridge.callerThumbnail(number);
      if (mounted && widget.number == number && data != null) {
        setState(() => _photo = data);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final fallback = widget.portrait
        ? DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: const [Color(0xFF8E8E89), Color(0xFF3A3A37)],
              ),
            ),
            child: Center(
              child: InitialsAvatar(name: widget.name, size: size * .67),
            ),
          )
        : InitialsAvatar(name: widget.name, size: size);
    return ClipRRect(
      borderRadius: BorderRadius.circular(
        widget.portrait ? size * .24 : size / 2,
      ),
      child: SizedBox(
        width: size,
        height: widget.portrait ? size * 1.43 : size,
        child: _photo == null
            ? fallback
            : Image.memory(
                _photo!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback,
              ),
      ),
    );
  }
}

/// Shared SIM chooser + call placement (spec §5.4). Returns chosen account id,
/// or null when the user cancels. Single-account devices skip the dialog.
Future<String?> chooseAccount(
  BuildContext context,
  List<PhoneAccount> accounts, {
  String? preferredId,
}) async {
  if (accounts.isEmpty) return null;
  if (accounts.length == 1) return accounts.first.id;
  final usable = accounts.where((a) => a.isEnabled).toList();
  if (usable.length == 1) return usable.first.id;
  if (preferredId != null && usable.any((a) => a.id == preferredId)) {
    return preferredId;
  }
  final chosen = await showModalBottomSheet<PhoneAccount>(
    context: context,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Call with SIM',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
          ),
          for (final account in usable)
            ListTile(
              leading: Icon(
                Icons.sim_card,
                color: Theme.of(sheetContext).colorScheme.primary,
              ),
              title: Text(account.label),
              subtitle: const Text('Tap to call'),
              onTap: () => Navigator.of(sheetContext).pop(account),
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  return chosen?.id;
}

/// Place a call with SIM selection. Shows honest errors (spec §5.2/§8).
Future<void> placeCallWithSimChoice(
  BuildContext context,
  WidgetRef ref,
  String number, {
  String? preferredAccountId,
}) async {
  final bridge = ref.read(haloBridgeProvider);
  final messenger = ScaffoldMessenger.of(context);
  try {
    final caps = await bridge.getCapabilities();
    if (!caps.roleHeld) {
      messenger.showSnackBar(
        SnackBar(
          content: const Text(
            'Halo is not the default phone app yet. Set it as default to place calls.',
          ),
          action: SnackBarAction(
            label: 'Set up',
            onPressed: () => Navigator.of(context).pushNamed('/onboarding'),
          ),
        ),
      );
      return;
    }
    if (!caps.hasCallPhone) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Phone permission is required to place calls. Grant it in Settings → Permissions, or reopen onboarding.',
          ),
        ),
      );
      return;
    }
    final accounts = await bridge.getPhoneAccounts();
    final settings = ref.read(settingsProvider);
    var accountId = preferredAccountId ?? settings.defaultAccountId;
    if (accountId == null && accounts.length > 1 && context.mounted) {
      accountId = await chooseAccount(
        context,
        accounts,
        preferredId: preferredAccountId,
      );
      if (accountId == null) return; // cancelled
    }
    await bridge.placeCall(number, accountId: accountId);
    if (!context.mounted) return;
    Navigator.of(context).pushNamed('/call');
  } on HaloBridgeException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(_friendlyError(e))));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Could not place call: $e')));
  }
}

String friendlyBridgeError(HaloBridgeException e) => _friendlyError(e);

String _friendlyError(HaloBridgeException e) {
  switch (e.code) {
    case 'roleMissing':
      return 'Halo is not the default phone app. Open onboarding to set it up.';
    case 'permissionDenied':
      return 'Permission denied. Grant it to continue.';
    case 'noAccount':
      return 'That SIM is unavailable. Choose another SIM or let the system decide.';
    case 'staleCall':
      return 'That call has already ended.';
    case 'unsupported':
      return 'Not supported for this call on this device.';
    case 'storageFull':
      return 'Not enough storage.';
    case 'modelUnavailable':
      return 'Segmentation model unavailable right now. Manual masking still works.';
    case 'systemRejected':
      return 'The system could not complete that action.';
    default:
      return e.message;
  }
}

/// Eligibility summary shown across screens.
String formatDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  final s = d.inSeconds.remainder(60);
  String two(int n) => n.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
}

String formatCallDate(DateTime dt) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(dt.year, dt.month, dt.day);
  final diff = today.difference(day).inDays;
  final time =
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  if (diff == 0) return 'Today $time';
  if (diff == 1) return 'Yesterday $time';
  return '${dt.day}/${dt.month}/${dt.year} $time';
}
