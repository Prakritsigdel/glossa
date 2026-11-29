import 'package:flutter/material.dart';

/// Color constants measured from the Hero UI design exports.
abstract final class GlossaColors {
  // ─── Primary palette ──────────────────────────────────────
  static const Color creamBackground = Color(0xFFFFF5D1);
  static const Color creamPale = Color(0xFFFFF9E0);
  static const Color blueDeep = Color(0xFF0B4A8C);
  static const Color blueBrand = Color(0xFF0F5AA8);
  static const Color blueBright = Color(0xFF1469BC);
  static const Color blueNavy = Color(0xFF0B2545);
  static const Color blueDarkest = Color(0xFF0B274A);
  static const Color loadingBackground = Color(0xFF263A89);
  static const Color loadingSegmentEmpty = Color(0xFF5278B4);
  static const Color yellowPrimary = Color(0xFFFFE680);
  static const Color redAction = Color(0xFFFF0033);
  static const Color white = Color(0xFFFFFFFF);

  // ─── Derived / contextual ─────────────────────────────────
  static const Color textDark = Color(0xFF0B2545);
  static const Color textOnDark = Color(0xFFFFFFFF);
  static const Color textSubtle = Color(0xFF4A6A8A);
  static const Color inputBorder = Color(0xFF0B2545);
  static const Color inputBackground = Color(0xFFFFFFFF);
  static const Color disabledGray = Color(0xFFBBBBBB);
  static const Color successGreen = Color(0xFF2ECC71);
  static const Color errorRed = Color(0xFFE8112D);
  static const Color streakGreen = Color(0xFF27AE60);
  static const Color progressTrack = Color(0xFFFFF5D1);
  static const Color cardShadow = Color(0x1A000000);
  static const BoxShadow hardCardShadow = BoxShadow(
    color: blueNavy,
    offset: Offset(6, 7),
    blurRadius: 0,
  );
  static const Color overlayDark = Color(0x80000000);

  // ─── Greek key border ─────────────────────────────────────
  static const Color greekKeyGold = Color(0xFFFFE680);
  static const Color greekKeyBlue = Color(0xFF0B4A8C);
}
