import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models.dart';
import '../../design_system/design_system.dart';
import '../../platform/halo_bridge.dart';

const _keys = '123456789*0#';
const _letters = [
  '',
  'ABC',
  'DEF',
  'GHI',
  'JKL',
  'MNO',
  'PQRS',
  'TUV',
  'WXYZ',
  '',
  '+',
  '',
];
String t9Encode(String input) => input
    .toUpperCase()
    .replaceAll(RegExp('[^A-Z0-9]'), '')
    .replaceAllMapped(
      RegExp('[A-Z]'),
      (m) => _keys[_letters.indexWhere((s) => s.contains(m[0]!))],
    );

bool t9Matches(String queryDigits, Contact contact) =>
    queryDigits.isNotEmpty &&
    (contact.numbers.any(
          (n) => n.replaceAll(RegExp(r'\D'), '').contains(queryDigits),
        ) ||
        t9Encode(contact.displayName).contains(queryDigits));

class KeypadScreen extends ConsumerStatefulWidget {
  final VoidCallback? onDialIntent;
  const KeypadScreen({super.key, this.onDialIntent});
  @override
  ConsumerState<KeypadScreen> createState() => _KeypadScreenState();
}

class _KeypadScreenState extends ConsumerState<KeypadScreen> {
  final _number = TextEditingController();
  List<Contact> _contacts = [], _matches = [];
  Timer? _timer;
  bool _busy = false;
  String _last = '';
  @override
  void initState() {
    super.initState();
    _number.addListener(_changed);
    _load();
  }

  Future<void> _load() async {
    final bridge = ref.read(haloBridgeProvider);
    try {
      final initial = await bridge.getInitialDialNumber();
      if (mounted && initial != null && _number.text.isEmpty) {
        _number.text = initial;
        widget.onDialIntent?.call();
      }
    } catch (_) {
      /* Dial intent is optional. */
    }
    try {
      final contacts = await bridge.queryContacts(limit: 500);
      if (!mounted) return;
      _contacts = contacts.where((c) => c.numbers.isNotEmpty).toList()
        ..sort(
          (a, b) => a.isFavorite == b.isFavorite
              ? a.displayName.compareTo(b.displayName)
              : a.isFavorite
              ? -1
              : 1,
        );
      _changed();
    } catch (_) {
      /* Numeric dialing works without contacts permission. */
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _number.dispose();
    super.dispose();
  }

  void _changed() {
    _timer?.cancel();
    setState(() => _matches = []);
    final digits = _number.text.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty || _contacts.isEmpty) return;
    _timer = Timer(
      const Duration(milliseconds: 150),
      () => setState(
        () => _matches = _contacts
            .where((c) => t9Matches(digits, c))
            .take(5)
            .toList(),
      ),
    );
  }

  void _feedback() {
    if (ref.read(settingsProvider).haptics) HapticFeedback.lightImpact();
  }

  void _edit(String insert, {bool delete = false}) {
    _feedback();
    final s = _number.selection;
    final end = s.isValid ? s.end : _number.text.length;
    var start = s.isValid ? s.start : end;
    if (delete && start == end && start > 0) start--;
    _number.value = TextEditingValue(
      text: _number.text.replaceRange(start, end, insert),
      selection: TextSelection.collapsed(offset: start + insert.length),
    );
  }

  Future<void> _call() async {
    if (_busy) return;
    final number = _number.text.trim();
    if (number.isEmpty) {
      if (_last.isNotEmpty) _number.text = _last;
      return;
    }
    _busy = true;
    _feedback();
    try {
      String? preferred;
      try {
        preferred =
            (await ref.read(haloBridgeProvider).getContactPref(number: number))
                ?.preferredAccount;
      } catch (_) {}
      if (!mounted || _number.text.trim() != number) return;
      _last = number;
      await placeCallWithSimChoice(
        context,
        ref,
        number,
        preferredAccountId: preferred,
      );
    } finally {
      _busy = false;
    }
  }

  Future<void> _shortcut() async {
    if (_number.text.isEmpty) {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final clean = data?.text?.replaceAll(RegExp('[^0-9+*#]'), '') ?? '';
      if (mounted && clean.isNotEmpty) _edit(clean);
    } else {
      final ok = await ref.read(haloBridgeProvider).createContact(_number.text);
      if (mounted && !ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No contact editor available.')),
        );
      }
    }
  }

  Widget _display() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            SurfaceAction(
              tooltip: _number.text.isEmpty
                  ? 'Paste number'
                  : 'Add to contacts',
              icon: _number.text.isEmpty
                  ? CupertinoIcons.doc_on_clipboard
                  : CupertinoIcons.person_badge_plus,
              onPressed: _shortcut,
            ),
            SurfaceAction(
              tooltip: 'Settings',
              icon: CupertinoIcons.gear_alt,
              onPressed: () => Navigator.pushNamed(context, '/settings'),
            ),
          ],
        ),
        SizedBox(
          height: 56,
          child: Center(
            child: TextField(
              controller: _number,
              keyboardType: TextInputType.none,
              textAlign: TextAlign.center,
              textDirection: TextDirection.ltr,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[0-9+*#,;]')),
              ],
              style: TextStyle(
                fontSize: _number.text.length > 12 ? 26 : 38,
                letterSpacing: -0.8,
                height: 1.1,
              ),
              decoration: const InputDecoration(
                isCollapsed: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                semanticCounterText: 'Phone number',
              ),
            ),
          ),
        ),
        SizedBox(
          height: 48,
          child: Center(
            child: ListView.separated(
              shrinkWrap: true,
              scrollDirection: Axis.horizontal,
              itemCount: _matches.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final c = _matches[i];
                final digits = _number.text.replaceAll(RegExp(r'\D'), '');
                final n = c.numbers.firstWhere(
                  (s) => s.replaceAll(RegExp(r'\D'), '').contains(digits),
                  orElse: () => c.numbers.first,
                );
                return TextButton.icon(
                  icon: PosterAvatar(name: c.displayName, number: n, size: 28),
                  label: Text(
                    c.displayName,
                    style: const TextStyle(fontSize: 16),
                  ),
                  onPressed: () => _number.value = TextEditingValue(
                    text: n,
                    selection: TextSelection.collapsed(offset: n.length),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _key(int i, double size) {
    final d = _keys[i];
    final settings = ref.watch(settingsProvider);
    final speed = settings.speedDial[d];
    final dark = Theme.of(context).brightness == Brightness.dark;
    final depth = MediaQuery.highContrastOf(context)
        ? 0.0
        : settings.glassIntensity.clamp(0.0, 1.0);
    return Semantics(
      button: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: dark
                ? [
                    const Color(0xff454542)
                        .withValues(alpha: .26 + .30 * depth),
                    const Color(0xff171716)
                        .withValues(alpha: .34 + .24 * depth),
                  ]
                : [
                    Colors.white.withValues(alpha: .52 + .26 * depth),
                    const Color(0xffedede8)
                        .withValues(alpha: .55 + .25 * depth),
                  ],
          ),
          border: Border.all(
            color: dark
                ? Colors.white.withValues(alpha: .10 + .22 * depth)
                : Colors.black.withValues(alpha: .07 + .05 * depth),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .07 + .12 * depth),
              blurRadius: 20,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: ClipOval(
          child: depth > .02
              ? BackdropFilter(
                  filter: ui.ImageFilter.blur(
                    sigmaX: 10 * depth + 2,
                    sigmaY: 10 * depth + 2,
                  ),
                  child: _keySurface(d, size, speed),
                )
              : _keySurface(d, size, speed),
        ),
      ),
    );
  }

  Widget _keySurface(String d, double size, String? speed) {
    final i = _keys.indexOf(d);
    return Material(
      shape: const CircleBorder(),
      color: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _edit(d),
        onLongPress: d == '0'
            ? () => _edit('+')
            : speed != null && speed.isNotEmpty
            ? () {
                _number.text = speed;
                _call();
              }
            : null,
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (d == '*')
                  Icon(
                    Icons.emergency_rounded,
                    size: size * .33,
                    semanticLabel: 'Star',
                  )
                else
                  Text(
                    d,
                    style: TextStyle(
                      fontSize: size * .44,
                      height: 1.05,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                if (i < 9 || i == 10)
                  Text(
                    _letters[i],
                    style: TextStyle(
                      fontSize: i == 10 ? size * .18 : size * .135,
                      height: 1.15,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 2,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pad(double size) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final has = _number.text.isNotEmpty;
    final gap = size * .24;
    return SizedBox(
      width: size * 3.6,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int r = 0; r < 4; r++) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (int c = 0; c < 3; c++)
                  SizedBox.square(
                    dimension: size,
                    child: _key(3 * r + c, size),
                  ),
              ],
            ),
            SizedBox(height: gap),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              SizedBox.square(dimension: size),
              SizedBox.square(
                dimension: size,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: dark
                          ? [Colors.white, const Color(0xffd8d8d2)]
                          : [const Color(0xff333331), const Color(0xff050505)],
                    ),
                    border: Border.all(
                      color: dark
                          ? Colors.white.withValues(alpha: .35)
                          : Colors.black.withValues(alpha: .25),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: .22),
                        blurRadius: 18,
                        offset: const Offset(0, 7),
                      ),
                    ],
                  ),
                  child: IconButton(
                    tooltip: has ? 'Call' : 'Recall last number',
                    onPressed: has || _last.isNotEmpty ? _call : null,
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      disabledBackgroundColor: Colors.transparent,
                      foregroundColor: dark ? Colors.black : Colors.white,
                      disabledForegroundColor: dark
                          ? Colors.black
                          : Colors.white,
                    ),
                    icon: Icon(Icons.call_rounded, size: size * .435),
                  ),
                ),
              ),
              SizedBox.square(
                dimension: size,
                child: has
                    ? Center(
                        child: IconButton(
                          tooltip: 'Delete',
                          onPressed: () => _edit('', delete: true),
                          onLongPress: _number.clear,
                          icon: const Icon(
                            CupertinoIcons.delete_left_fill,
                            size: 28,
                          ),
                        ),
                      )
                    : null,
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.transparent,
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 500 && box.maxHeight < 550;
            final width = wide ? box.maxWidth * .52 : box.maxWidth;
            final size = math
                .min(width / 3.6, (box.maxHeight - (wide ? 8 : 176)) / 5.96)
                .clamp(48.0, 78.0);
            final pad = _pad(size);
            if (wide) {
              return Row(
                children: [
                  Expanded(child: SingleChildScrollView(child: _display())),
                  SizedBox(
                    width: width,
                    child: Center(child: SingleChildScrollView(child: pad)),
                  ),
                ],
              );
            }
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [_display(), pad, const SizedBox(height: 8)],
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
}
