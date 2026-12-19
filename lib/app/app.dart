import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design_system/design_system.dart';
import '../design_system/halo_light.dart';
import '../features/call_preview/call_preview_screen.dart';
import '../features/contacts/contacts_screen.dart';
import '../features/favorites/favorites_screen.dart';
import '../features/keypad/keypad_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/poster_studio/poster_studio.dart';
import '../features/recents/recents_screen.dart';
import '../features/recording_library/recording_screen.dart';
import '../features/settings/settings_screen.dart';
import '../platform/halo_bridge.dart';

/// Unified and classic layouts share the same tab state and dial buffer.
class HaloApp extends ConsumerStatefulWidget {
  const HaloApp({super.key});
  @override
  ConsumerState<HaloApp> createState() => _HaloAppState();
}

class _HaloAppState extends ConsumerState<HaloApp> {
  bool _previewMode = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await ref.read(settingsProvider.notifier).load();
      ref.invalidate(capabilitiesProvider);
    });
  }

  ThemeMode _themeMode(String value) {
    switch (value) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
      case 'amoled':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    return MaterialApp(
      title: 'Halo Dialer',
      debugShowCheckedModeBanner: false,
      theme: haloTheme(dark: false),
      darkTheme: haloTheme(dark: true, amoled: settings.themeMode == 'amoled'),
      themeMode: _themeMode(settings.themeMode),
      home: _RootGate(
        previewMode: _previewMode,
        onContinuePreview: () => setState(() => _previewMode = true),
      ),
      onGenerateRoute: _onGenerateRoute,
    );
  }

  Route<dynamic>? _onGenerateRoute(RouteSettings routeSettings) {
    switch (routeSettings.name) {
      case '/onboarding':
        return MaterialPageRoute<void>(
          builder: (_) => const OnboardingScreen(),
          settings: routeSettings,
        );
      case '/settings':
        return MaterialPageRoute<void>(
          builder: (_) => const SettingsScreen(),
          settings: routeSettings,
        );
      case '/recordings':
        return MaterialPageRoute<void>(
          builder: (_) => const RecordingScreen(),
          settings: routeSettings,
        );
      case '/call':
        return MaterialPageRoute<void>(
          builder: (_) => const CallPreviewScreen(),
          settings: routeSettings,
        );
      case '/poster':
        final args =
            (routeSettings.arguments as Map?)?.cast<String, dynamic>() ??
            const {};
        return MaterialPageRoute<Map<String, dynamic>>(
          builder: (_) => PosterEditorScreen(
            contactRef: args['contactRef']?.toString() ?? '',
            displayName: args['name']?.toString() ?? 'Poster',
            number: args['number']?.toString(),
          ),
          settings: routeSettings,
        );
      default:
        return null;
    }
  }
}

class _RootGate extends ConsumerWidget {
  final bool previewMode;
  final VoidCallback onContinuePreview;
  const _RootGate({required this.previewMode, required this.onContinuePreview});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final capsAsync = ref.watch(capabilitiesProvider);
    final roleHeld = capsAsync.maybeWhen(
      data: (c) => c.roleHeld,
      orElse: () => true,
    );
    if (!previewMode && !capsAsync.hasValue && capsAsync.isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator.adaptive()),
      );
    }
    if (!previewMode && !roleHeld && !capsAsync.isLoading) {
      return OnboardingScreen(onContinue: onContinuePreview);
    }
    return const _Shell();
  }
}

class _Shell extends ConsumerStatefulWidget {
  const _Shell();
  @override
  ConsumerState<_Shell> createState() => _ShellState();
}

class _ShellState extends ConsumerState<_Shell> {
  int _index = 1;
  static const _labels = [
    'Favorites',
    'Recents',
    'Contacts',
    'Keypad',
    'Voicemail',
  ];
  static const _icons = [
    CupertinoIcons.star_fill,
    CupertinoIcons.clock_fill,
    CupertinoIcons.person_crop_circle_fill,
    Icons.dialpad,
    Icons.voicemail_rounded,
  ];

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final settings = ref.watch(settingsProvider);
    final unified = settings.layout == 'unified';
    final tabs = unified ? const [1, 2, 3] : const [0, 1, 2, 3, 4];
    final selected = tabs.indexOf(_index);
    void select(int index) {
      FocusManager.instance.primaryFocus?.unfocus();
      setState(() => _index = index);
    }

    final screens = [
      if (unified)
        const SizedBox.shrink()
      else
        FavoritesScreen(onBrowse: () => select(2), active: _index == 0),
      RecentsScreen(active: _index == 1, onBrowse: () => select(2)),
      const ContactsScreen(),
      KeypadScreen(onDialIntent: () => select(3)),
      if (_index == 4)
        const RecentsScreen(voicemail: true)
      else
        const SizedBox.shrink(),
    ];
    return Scaffold(
      extendBody: true,
      body: HaloLight(
        child: IndexedStack(
          index: _index,
          children: [
            for (var i = 0; i < screens.length; i++)
              TickerMode(enabled: i == _index, child: screens[i]),
          ],
        ),
      ),
      bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Theme.of(context).scaffoldBackgroundColor
                        .withValues(alpha: 0),
                    Theme.of(context).scaffoldBackgroundColor
                        .withValues(alpha: .9),
                  ],
                ),
              ),
              child: SafeArea(
                top: false,
                minimum: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Center(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Row(
                      children: [
                        Expanded(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(80),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x22000000),
                                  blurRadius: 8,
                                  offset: Offset(0, 3),
                                ),
                              ],
                            ),
                            child: GlassPanel(
                              radius: 80,
                              padding: const EdgeInsets.all(5),
                              child: Stack(
                                children: [
                                  AnimatedAlign(
                                    heightFactor: 1,
                                    alignment: AlignmentDirectional(
                                      -1 + 2 * selected / (tabs.length - 1),
                                      0,
                                    ),
                                    duration:
                                        settings.reduceMotion ||
                                            MediaQuery.disableAnimationsOf(
                                              context,
                                            )
                                        ? Duration.zero
                                        : const Duration(milliseconds: 260),
                                    curve: Curves.easeOutQuart,
                                    child: FractionallySizedBox(
                                      widthFactor: 1 / tabs.length,
                                      child: Container(
                                        height: 54,
                                        decoration: BoxDecoration(
                                          color: dark
                                              ? Colors.white12
                                              : const Color(0xffebebed),
                                          borderRadius: BorderRadius.circular(
                                            50,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      for (final i in tabs)
                                        Expanded(
                                          child: Semantics(
                                            button: true,
                                            selected: _index == i,
                                            child: GestureDetector(
                                              behavior: HitTestBehavior.opaque,
                                              onTap: () {
                                                FocusManager
                                                    .instance
                                                    .primaryFocus
                                                    ?.unfocus();
                                                setState(() => _index = i);
                                              },
                                              child: Container(
                                                height: 54,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 4,
                                                    ),
                                                child: Column(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.center,
                                                  children: [
                                                    Icon(
                                                      _icons[i],
                                                      size: 25,
                                                      color: _index == i
                                                          ? Theme.of(context)
                                                                .colorScheme
                                                                .primary
                                                          : Theme.of(context)
                                                                .colorScheme
                                                                .onSurface,
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Flexible(
                                                      child: FittedBox(
                                                        fit: BoxFit.scaleDown,
                                                        child: Text(
                                                          unified && i == 1
                                                              ? 'Calls'
                                                              : _labels[i],
                                                          style: TextStyle(
                                                            fontSize: 11,
                                                            fontWeight:
                                                                _index == i
                                                                ? FontWeight
                                                                      .w700
                                                                : FontWeight
                                                                      .w500,
                                                            color: _index == i
                                                                ? Theme.of(
                                                                        context,
                                                                      )
                                                                      .colorScheme
                                                                      .primary
                                                                : Theme.of(
                                                                        context,
                                                                      )
                                                                      .colorScheme
                                                                      .onSurface,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (unified) ...[
                          const SizedBox(width: 12),
                          DecoratedBox(
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Color(0x22000000),
                                  blurRadius: 8,
                                  offset: Offset(0, 3),
                                ),
                              ],
                            ),
                            child: GlassPanel(
                              radius: 50,
                              padding: EdgeInsets.zero,
                              child: SizedBox.square(
                                dimension: 64,
                                child: IconButton(
                                  tooltip: 'Search',
                                  icon: Icon(
                                    CupertinoIcons.search,
                                    size: 27,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface,
                                  ),
                                  onPressed: () => Navigator.push(
                                    context,
                                    MaterialPageRoute<void>(
                                      builder: (_) =>
                                          const RecentsScreen(search: true),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
