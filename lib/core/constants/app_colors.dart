import 'package:flutter/material.dart';

/// Mitra palette, shared with the Mitra user app, plus the few partner-only
/// tones the partner screens need (status greens, call buttons, tip cards).
class AppColors {
  AppColors._();

  // Brand (same values as the user app).
  static const Color purpleDeep = Color(0xFF3A1264);
  static const Color purpleMid = Color(0xFF6A1F9A);
  static const Color purpleBright = Color(0xFF9B27C9);
  static const Color pinkSoft = Color(0xFFE87FD0);
  static const Color pink = Color(0xFFFF5FA8);
  static const Color pinkDeep = Color(0xFFF0268A);
  static const Color pinkLight = Color(0xFFFFA3D4);
  static const Color pinkTint = Color(0xFFF7E3FB);

  static const Color background = Color(0xFFFBF6FE);
  static const Color surface = Colors.white;
  static const Color heading = Color(0xFF1F1038);
  static const Color textPrimary = Color(0xFF1E1233);
  static const Color textSecondary = Color(0xFF8A829A);
  static const Color divider = Color(0xFFEFE8F5);
  static const Color border = Color(0xFFEBE3F3);
  static const Color gold = Color(0xFFF5B90B);
  static const Color goldLight = Color(0xFFFFE08A);
  static const Color goldDeep = Color(0xFFB7791F);
  static const Color online = Color(0xFF2ECC71);
  static const Color onlineText = Color(0xFF1B8F4C);
  static const Color offline = Color(0xFF9E9AA7);
  static const Color white = Colors.white;

  // Partner app tones.
  static const Color badgePink = Color(0xFFF23FA6);
  static const Color stepInactive = Color(0xFFE2CDEE);
  static const Color iconTint = Color(0xFFF3E4FB);
  static const Color chipBg = Color(0xFFF1DFF8);
  static const Color chipText = Color(0xFF7A1F8F);
  static const Color fieldBorder = Color(0xFFE6DAF0);
  static const Color dashedBorder = Color(0xFFDDB6EE);
  static const Color success = Color(0xFF1B9E55);
  static const Color onlineCard = Color(0xFFE8FCEB);
  static const Color onlineToggle = Color(0xFF18B862);
  static const Color successTint = Color(0xFFDDF6E6);
  static const Color tipBg = Color(0xFFFFF4FA);
  static const Color tipBorder = Color(0xFFF8CFE4);
  static const Color tipTitle = Color(0xFF8B1A6E);
  static const Color tipText = Color(0xFF7A2C6F);
  static const Color privacyBg = Color(0xFFF4E6F8);
  static const Color privacyTitle = Color(0xFF6A1F9A);
  static const Color incomingBubble = Color(0xFFF1E4F6);
  static const Color requestCardBg = Color(0xFFFBF0FC);
  static const Color requestCardBorder = Color(0xFFE5C8F0);
  static const Color decline = Color(0xFFF23E61);
  static const Color accept = Color(0xFF1FCB77);
  static const Color callEnd = Color(0xFFF23E6E);
  static const Color callControl = Color(0xFF241433);
  static const Color kpiGold = Color(0xFFFFE08A);
  static const Color giftTint = Color(0xFFFFE3EF);
  static const Color requestIconBg = Color(0xFFEBD7F6);
  static const Color requestSubtitle = Color(0xFFB0509E);
  static const Color pendingText = Color(0xFFC04BC0);
  static const Color composerBg = Color(0xFFF8F3FB);
  static const Color sendButton = Color(0xFFEE2F98);
  static const Color shutterPink = Color(0xFFF03CA0);
  static const Color selfieFrame = Color(0xFFE2C4EF);
  static const Color avatarRing = Color(0xFFE5CBF0);
  static const Color verifiedBadge = Color(0xFFC72DC0);
  static const Color selectedBorder = Color(0xFFD23CC0);
  static const Color reviewIcon = Color(0xFFFFC8F2);
  static const Color uploadIconBg = Color(0xFFE8D2F5);
  static const Color avatarTint = Color(0xFFDAB0E8);
  static const Color avatarText = Color(0xFF6A1F86);

  /// Lavender page wash used behind every light screen.
  static const LinearGradient pageGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFF8F2FD), Color(0xFFFFFAFE)],
  );

  /// Splash / login / application status / dashboard header.
  static const LinearGradient splashGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF3A1264), Color(0xFF8E24B5), Color(0xFFB03AA8)],
    stops: [0.0, 0.55, 1.0],
  );

  static const LinearGradient dashboardHeaderGradient = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [Color(0xFFA23FC4), Color(0xFF6A1F9A), Color(0xFF5A1A7E)],
    stops: [0.0, 0.5, 1.0],
  );

  static const LinearGradient statusGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF6A1F9A), Color(0xFF8E24B5), Color(0xFFD44AB5)],
    stops: [0.0, 0.45, 1.0],
  );

  static const RadialGradient incomingCallGradient = RadialGradient(
    center: Alignment(0, -0.05),
    radius: 0.9,
    colors: [Color(0xFF732F9E), Color(0xFF45136A)],
  );

  static const LinearGradient buttonGradient = LinearGradient(
    colors: [Color(0xFFFF4FA6), Color(0xFFE81F8F)],
  );

  static const LinearGradient purpleButtonGradient = LinearGradient(
    colors: [Color(0xFFA23FD0), Color(0xFF7A22A8)],
  );

  static const LinearGradient fixedPayGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF7B22C2), Color(0xFFA43AD2)],
  );

  static const LinearGradient giftBonusGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFF62AE), Color(0xFFF0388F)],
  );

  static const LinearGradient summaryCardGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF7B22B0), Color(0xFFB232B8)],
  );

  static const LinearGradient outgoingBubbleGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFA23FD0), Color(0xFF7A22A8)],
  );

  static const LinearGradient remoteTileGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF9B48C8), Color(0xFF5E1F8A)],
  );

  static const LinearGradient goldGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFFD45C), Color(0xFFE99A0C)],
  );
}
