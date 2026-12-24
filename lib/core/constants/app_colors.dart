import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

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
  static const Color navy = Color(0xFF2A0F4F);
  static const Color title = Color(0xFF2A0F4F);
  static const Color heading = Color(0xFF2A0F4F);
  static const Color sayHelloBg = Color(0xFFEDDDFA);
  static const Color sayHelloText = Color(0xFF5B1F8A);
  static const Color packButton = Color(0xFF2A0F4F);
  static const Color packBestValue = Color(0xFFE2257F);
  static const Color textPrimary = Color(0xFF2A0F4F);
  static const Color textSecondary = Color(0xFF5F5273);
  static const Color divider = Color(0xFFF1E8F7);
  static const Color border = Color(0xFFEFE1F8);
  static const Color gold = Color(0xFFF5B90B);
  static const Color goldLight = Color(0xFFFFE08A);
  static const Color goldDeep = Color(0xFFB7791F);
  static const Color vipDark = Color(0xFF1C0838);
  static const Color vipDarkSoft = Color(0xFF2E1D4D);
  static const Color shimmerBase = Color(0xFFEFE6F5);
  static const Color shimmerHighlight = Color(0xFFFFFFFF);
  static const Color online = Color(0xFF2ECC71);
  static const Color onlineText = Color(0xFF17713C);
  static const Color offline = Color(0xFF9E9AA7);
  static const Color white = Colors.white;

  /// Text on gold surfaces.
  static const Color onGold = Color(0xFF4A2E00);

  static const LinearGradient splashGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF3A1264), Color(0xFF8E24B5), Color(0xFFB03AA8)],
    stops: [0.0, 0.55, 1.0],
  );

  /// My own chat bubbles (dark enough for small white text).
  static const LinearGradient bubbleGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFE2257F), Color(0xFFC40E67)],
  );

  /// Ringing screen background when there is no photo.
  static const LinearGradient nightGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF4A1A7A), Color(0xFF2A0F4F), Color(0xFF1C0838)],
  );

  static const LinearGradient buttonGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFF63AD), Color(0xFFF0268A)],
  );

  static const LinearGradient goldGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFFF1B8), Color(0xFFFFD24A), Color(0xFFEDAA14)],
  );

  static const LinearGradient walletCardGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFFF3C4), Color(0xFFFFD964), Color(0xFFF2B21B)],
    stops: [0, 0.45, 1],
  );
}
