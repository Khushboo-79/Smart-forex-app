import 'dart:math';

import 'package:flutter/material.dart';
import '../theme/sf_colors.dart';

/// Exact SMARTFOREX brand icon + wordmark painted natively (no external SVG asset needed).
class SFBrandLogo extends StatelessWidget {
  const SFBrandLogo({super.key, this.iconSize = 30, this.showWordmark = true});

  final double iconSize;
  final bool showWordmark;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (iconSize > 0) ...[
          SizedBox(
            width: iconSize,
            height: iconSize,
            child: const CustomPaint(painter: _BrandIconPainter()),
          ),
          if (showWordmark) const SizedBox(width: 10),
        ],
        if (showWordmark)
          RichText(
            text: const TextSpan(
              children: [
                TextSpan(
                  text: 'SMART',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                    color: SFColors.ink,
                  ),
                ),
                TextSpan(
                  text: 'FOREX',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.4,
                    color: SFColors.muted,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _BrandIconPainter extends CustomPainter {
  const _BrandIconPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.width * 0.24),
    );
    canvas.drawRRect(rrect, Paint()..color = SFColors.brandNavy);
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = const Color(0x28FFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    // 4 stacked market-depth bars on left side
    final barColors = [
      const Color(0xFF8A9AB0),
      const Color(0xFFB6C1D0),
      const Color(0xFFD7DEE8),
      const Color(0xFFF2F4F7),
    ];
    final widths = [0.24, 0.34, 0.42, 0.30];
    final h = size.height * 0.09;
    for (int i = 0; i < 4; i++) {
      final y = size.height * (0.24 + i * 0.145);
      final barRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * 0.18, y, size.width * widths[i], h),
        Radius.circular(h / 2),
      );
      canvas.drawRRect(barRect, Paint()..color = barColors[i]);
    }

    // Right-pointing cyan -> blue gradient chevron
    final chevron = Path()
      ..moveTo(size.width * 0.56, size.height * 0.25)
      ..lineTo(size.width * 0.84, size.height * 0.50)
      ..lineTo(size.width * 0.56, size.height * 0.75)
      ..lineTo(size.width * 0.47, size.height * 0.66)
      ..lineTo(size.width * 0.65, size.height * 0.50)
      ..lineTo(size.width * 0.47, size.height * 0.34)
      ..close();

    final chevPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [SFColors.accentCyan, SFColors.brandBlue],
      ).createShader(Offset.zero & size);
    canvas.drawPath(chevron, chevPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Crisp native vector currency flag badge for G10 carry rate rows and cards.
class SFCurrencyFlagBadge extends StatelessWidget {
  const SFCurrencyFlagBadge({super.key, required this.code, this.size = 24});

  final String code;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: SFColors.glassBorder, width: 1.1),
      ),
      child: ClipOval(
        child: CustomPaint(
          size: Size.square(size),
          painter: _CurrencyFlagPainter(code.toUpperCase()),
        ),
      ),
    );
  }
}

class _CurrencyFlagPainter extends CustomPainter {
  const _CurrencyFlagPainter(this.code);
  final String code;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final full = Offset.zero & size;

    switch (code) {
      case 'JPY':
        canvas.drawRect(full, Paint()..color = const Color(0xFFF8FAFC));
        canvas.drawCircle(
          Offset(w / 2, h / 2),
          w * 0.28,
          Paint()..color = const Color(0xFFDC2626),
        );
        return;

      case 'CHF':
        canvas.drawRect(full, Paint()..color = const Color(0xFFDC2626));
        final white = Paint()..color = Colors.white;
        canvas.drawRect(
          Rect.fromCenter(center: Offset(w / 2, h / 2), width: w * 0.56, height: h * 0.18),
          white,
        );
        canvas.drawRect(
          Rect.fromCenter(center: Offset(w / 2, h / 2), width: w * 0.18, height: h * 0.56),
          white,
        );
        return;

      case 'EUR':
        canvas.drawRect(full, Paint()..color = const Color(0xFF1E3A8A));
        final gold = Paint()..color = const Color(0xFFFACC15);
        for (int i = 0; i < 12; i++) {
          final angle = (i / 12) * 2 * pi;
          final cx = w / 2 + cos(angle) * w * 0.30;
          final cy = h / 2 + sin(angle) * h * 0.30;
          canvas.drawCircle(Offset(cx, cy), w * 0.045, gold);
        }
        return;

      case 'CAD':
        canvas.drawRect(full, Paint()..color = Colors.white);
        final red = Paint()..color = const Color(0xFFDC2626);
        canvas.drawRect(Rect.fromLTWH(0, 0, w * 0.27, h), red);
        canvas.drawRect(Rect.fromLTWH(w * 0.73, 0, w * 0.27, h), red);
        final leaf = Path()
          ..moveTo(w * 0.50, h * 0.24)
          ..lineTo(w * 0.64, h * 0.48)
          ..lineTo(w * 0.56, h * 0.52)
          ..lineTo(w * 0.59, h * 0.68)
          ..lineTo(w * 0.50, h * 0.62)
          ..lineTo(w * 0.41, h * 0.68)
          ..lineTo(w * 0.44, h * 0.52)
          ..lineTo(w * 0.36, h * 0.48)
          ..close();
        canvas.drawPath(leaf, red);
        return;

      case 'USD':
        canvas.drawRect(full, Paint()..color = Colors.white);
        final stripePaint = Paint()..color = const Color(0xFFDC2626);
        const stripes = 7;
        final sh = h / stripes;
        for (int i = 0; i < stripes; i += 2) {
          canvas.drawRect(Rect.fromLTWH(0, i * sh, w, sh), stripePaint);
        }
        canvas.drawRect(
          Rect.fromLTWH(0, 0, w * 0.52, h * 0.54),
          Paint()..color = const Color(0xFF1E3A8A),
        );
        final starPaint = Paint()..color = Colors.white;
        for (int r = 0; r < 2; r++) {
          for (int c = 0; c < 3; c++) {
            canvas.drawCircle(
              Offset(w * (0.14 + c * 0.13), h * (0.18 + r * 0.18)),
              w * 0.035,
              starPaint,
            );
          }
        }
        return;

      case 'GBP':
        _paintUnionJack(canvas, Rect.fromLTWH(0, 0, w, h));
        return;

      case 'AUD':
      case 'NZD':
        canvas.drawRect(full, Paint()..color = const Color(0xFF0F2B6B));
        _paintUnionJack(canvas, Rect.fromLTWH(0, 0, w * 0.54, h * 0.52));
        final dotColor = code == 'AUD'
            ? const Color(0xFFFFFFFF)
            : const Color(0xFFEF4444);
        final starP = Paint()..color = dotColor;
        if (code == 'AUD') {
          canvas.drawCircle(Offset(w * 0.27, h * 0.74), w * 0.085, starP);
        }
        for (final pt in [
          Offset(w * 0.74, h * 0.25),
          Offset(w * 0.85, h * 0.46),
          Offset(w * 0.65, h * 0.50),
          Offset(w * 0.75, h * 0.76),
        ]) {
          canvas.drawCircle(pt, w * 0.055, Paint()..color = Colors.white);
          if (code == 'NZD') {
            canvas.drawCircle(pt, w * 0.035, starP);
          }
        }
        return;

      default:
        canvas.drawRect(full, Paint()..color = SFColors.surfaceElevated);
    }
  }

  void _paintUnionJack(Canvas canvas, Rect rect) {
    final x = rect.left;
    final y = rect.top;
    final w = rect.width;
    final h = rect.height;
    canvas.drawRect(rect, Paint()..color = const Color(0xFF1E3A8A));
    final whiteStroke = Paint()
      ..color = Colors.white
      ..strokeWidth = w * 0.18;
    final redDiag = Paint()
      ..color = const Color(0xFFDC2626)
      ..strokeWidth = w * 0.08;
    canvas.drawLine(Offset(x, y), Offset(x + w, y + h), whiteStroke);
    canvas.drawLine(Offset(x + w, y), Offset(x, y + h), whiteStroke);
    canvas.drawLine(Offset(x, y), Offset(x + w, y + h), redDiag);
    canvas.drawLine(Offset(x + w, y), Offset(x, y + h), redDiag);

    final whiteBar = Paint()..color = Colors.white;
    final redBar = Paint()..color = const Color(0xFFDC2626);
    canvas.drawRect(Rect.fromLTWH(x, y + h * 0.36, w, h * 0.28), whiteBar);
    canvas.drawRect(Rect.fromLTWH(x + w * 0.36, y, w * 0.28, h), whiteBar);
    canvas.drawRect(Rect.fromLTWH(x, y + h * 0.42, w, h * 0.16), redBar);
    canvas.drawRect(Rect.fromLTWH(x + w * 0.42, y, w * 0.16, h), redBar);
  }

  @override
  bool shouldRepaint(covariant _CurrencyFlagPainter oldDelegate) =>
      oldDelegate.code != code;
}
