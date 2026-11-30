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
  static const Color navy = Color(0xFF2A1B4A);
  static const Color title = Color(0xFF3B1570);
  static const Color heading = Color(0xFF1F1038);
  static const Color sayHelloBg = Color(0xFFF3DDF7);
  static const Color sayHelloText = Color(0xFF4A1580);
  static const Color packButton = Color(0xFF2E1F45);
  static const Color packBestValue = Color(0xFFEF5088);
  static const Color textPrimary = Color(0xFF1E1233);
  static const Color textSecondary = Color(0xFF8A829A);
  static const Color divider = Color(0xFFEFE8F5);
  static const Color border = Color(0xFFEBE3F3);
  static const Color gold = Color(0xFFF5B90B);
  static const Color goldLight = Color(0xFFFFE08A);
  static const Color goldDeep = Color(0xFFB7791F);
  static const Color vipDark = Color(0xFF1B1030);
  static const Color vipDarkSoft = Color(0xFF2E1D4D);
  static const Color vipTint = Color(0xFFFFF8E6);
  static const Color shimmerBase = Color(0xFFEFE6F5);
  static const Color shimmerHighlight = Color(0xFFFFFFFF);
  static const Color online = Color(0xFF2ECC71);
  static const Color onlineText = Color(0xFF1B8F4C);
  static const Color offline = Color(0xFF9E9AA7);
  static const Color white = Colors.white;

  static const LinearGradient splashGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF3A1264), Color(0xFF8E24B5), Color(0xFFB03AA8)],
    stops: [0.0, 0.55, 1.0],
  );

  static const LinearGradient headerGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFF4A1580), Color(0xFF7B2AB0)],
  );

  static const LinearGradient buttonGradient = LinearGradient(
    colors: [Color(0xFFFF63AD), Color(0xFFF0268A)],
  );

  static const LinearGradient goldGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFFE08A), Color(0xFFF5B90B), Color(0xFFB7791F)],
  );

  static const LinearGradient walletCardGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF3F1473), Color(0xFF7B2FB5)],
  );
}
