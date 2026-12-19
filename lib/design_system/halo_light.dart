import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../platform/halo_bridge.dart';

/// Monochrome glass backdrop: soft ash light behind translucent surfaces.
class HaloLight extends ConsumerWidget {
  const HaloLight({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final depth =
        settings.themeMode == 'amoled' || MediaQuery.highContrastOf(context)
        ? 0.0
        : settings.glassIntensity.clamp(0.0, 1.0);
    return Stack(
      fit: StackFit.expand,
      children: [
        if (depth > 0)
          RepaintBoundary(
            child: CustomPaint(
              painter: _Reflections(
                Theme.of(context).brightness == Brightness.dark,
                depth,
              ),
            ),
          ),
        child,
      ],
    );
  }
}

class _Reflections extends CustomPainter {
  final bool dark;
  final double depth;
  const _Reflections(this.dark, this.depth);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final base = dark ? const Color(0xff0b0b0b) : const Color(0xfffbfbf9);
    final mint = dark ? const Color(0xff3a3a37) : Colors.white;
    final blue = dark ? const Color(0xff1d1d1c) : const Color(0xffd9d9d2);
    canvas.drawRect(rect, Paint()..color = base);
    void glow(double x, double y, Color color, double strength) {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            center: Alignment(x, y),
            radius: 1.12,
            colors: [
              color.withValues(alpha: depth * strength),
              color.withValues(alpha: 0),
            ],
          ).createShader(rect),
      );
    }

    glow(1.1, -.42, mint, dark ? .9 : .72);
    glow(-1.1, .42, blue, dark ? .85 : .62);
    canvas.scale(size.width, size.height);
    final arc = Path()
      ..moveTo(0, .68)
      ..cubicTo(.48, .57, .77, .56, 1, .22)
      ..lineTo(1, 1)
      ..lineTo(0, 1)
      ..close();
    canvas.drawPath(
      arc,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: depth * (dark ? .15 : .74)),
            blue.withValues(alpha: 0),
          ],
        ).createShader(const Rect.fromLTWH(0, .28, 1, .52)),
    );
    final lower = Path()
      ..moveTo(.08, 1)
      ..cubicTo(.36, .58, .95, .88, 1, .51)
      ..lineTo(1, 1)
      ..close();
    canvas.drawPath(
      lower,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            mint.withValues(alpha: depth * (dark ? .55 : .42)),
            base.withValues(alpha: 0),
          ],
        ).createShader(const Rect.fromLTWH(0, .58, 1, .4)),
    );
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .0022
      ..color = Colors.white.withValues(alpha: depth * (dark ? .22 : .62));
    canvas.drawPath(
      Path()
        ..moveTo(-.05, .72)
        ..cubicTo(.38, .61, .76, .59, 1.02, .25),
      rim,
    );
    rim.color = (dark ? Colors.black : Colors.black).withValues(
      alpha: depth * (dark ? .24 : .055),
    );
    canvas.drawPath(
      Path()
        ..moveTo(.08, .97)
        ..cubicTo(.36, .61, .93, .88, 1.02, .55),
      rim,
    );
  }

  @override
  bool shouldRepaint(_Reflections old) =>
      dark != old.dark || depth != old.depth;
}
