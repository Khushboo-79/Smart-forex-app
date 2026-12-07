import 'package:flutter/material.dart';

/// Exact "Dark Crystal" color tokens extracted from smartforex.online.
abstract final class SFColors {
  static const Color bg = Color(0xFF06070B);
  static const Color brandNavy = Color(0xFF0B1F3A);
  static const Color surface = Color(0xFF11141C);
  static const Color surfaceElevated = Color(0xFF161A25);

  static const Color glassTop = Color(0x0EFFFFFF);
  static const Color glassBottom = Color(0x05FFFFFF);
  static const Color glassBorder = Color(0x16FFFFFF);
  static const Color hairline = Color(0x12FFFFFF);
  static const Color gridLine = Color(0x0FFFFFFF);
  static const Color chartGrid = Color(0x0BFFFFFF);
  static const Color axis = Color(0x29FFFFFF);

  static const Color ink = Color(0xFFEEF1F7);
  static const Color inkSecondary = Color(0xFF99A2B7);
  static const Color muted = Color(0xFF768096);

  static const Color accent = Color(0xFF4D9DFA);
  static const Color accentCyan = Color(0xFF7EE0FF);
  static const Color brandBlue = Color(0xFF1E6FD9);
  static const Color heroLavender = Color(0xFFC9A4FF);
  static const Color accentGlow = Color(0x734D9DFA);

  static const Color good = Color(0xFF22C55E);
  static const Color critical = Color(0xFFEF5350);
  static const Color held = Color(0xFF3987E5);
  static const Color borrowed = Color(0xFFD95926);

  static const Color actorUser = Color(0xFF4D9DFA);
  static const Color actorAi = Color(0xFFB48CFF);
  static const Color riskAmber = Color(0xFFF5A95B);
  static const Color riskAmberLight = Color(0xFFFFE0B8);

  static const LinearGradient primaryButtonGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accent, accentCyan],
  );

  static const LinearGradient heroHeadlineGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    stops: [0.0, 0.6, 1.0],
    colors: [accent, accentCyan, heroLavender],
  );

  static const LinearGradient glassSurfaceGradient = LinearGradient(
    begin: Alignment(-0.7, -1.0),
    end: Alignment(0.7, 1.0),
    colors: [glassTop, glassBottom],
  );
}
