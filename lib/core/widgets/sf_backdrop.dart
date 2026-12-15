import 'package:flutter/material.dart';
import '../theme/sf_colors.dart';

/// Ambient Dark Crystal aurora backdrop with 3 radial glows and faint 56px grid mesh.
class SFBackdrop extends StatelessWidget {
  const SFBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(color: SFColors.bg),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _AuroraGridPainter(),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _AuroraGridPainter extends CustomPainter {
  const _AuroraGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Subtle 56x56 grid mesh fading vertically.
    const step = 56.0;
    final gridPaint = Paint()..strokeWidth = 1;
    for (double x = 0; x <= size.width; x += step) {
      gridPaint.color = const Color(0x07FFFFFF);
      canvas.drawLine(Offset(x, 0), Offset(x, size.height * 0.65), gridPaint);
    }
    for (double y = 0; y <= size.height * 0.65; y += step) {
      final fade = (1.0 - (y / (size.height * 0.65))).clamp(0.0, 1.0);
      gridPaint.color = Colors.white.withValues(alpha: 0.028 * fade);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // 2. Three radial ambient glows matching smartforex.online.
    _drawGlow(
      canvas,
      center: Offset(size.width * 0.14, size.height * 0.08),
      radius: size.width * 0.72,
      color: const Color(0x4D4B8FF5),
    );
    _drawGlow(
      canvas,
      center: Offset(size.width * 0.88, size.height * 0.14),
      radius: size.width * 0.62,
      color: const Color(0x337EE0FF),
    );
    _drawGlow(
      canvas,
      center: Offset(size.width * 0.5, size.height * 0.88),
      radius: size.width * 0.78,
      color: const Color(0x2122C55E),
    );
  }

  void _drawGlow(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required Color color,
  }) {
    final rect = Rect.fromCircle(center: center, radius: radius);
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [color, color.withValues(alpha: 0)],
      ).createShader(rect);
    canvas.drawCircle(center, radius, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
