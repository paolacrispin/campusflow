import 'package:flutter/material.dart';

abstract final class CampusColors {
  static const green = Color(0xFF126448);
  static const emerald = Color(0xFF19805A);
  static const lime = Color(0xFFC8EE91);
  static const forest = Color(0xFF18392D);
  static const mint = Color(0xFFE3F3E9);
  static const canvas = Color(0xFFF5F7F5);
  static const surface = Color(0xFFFFFFFF);
  static const secondaryText = Color(0xFF5E7064);
  static const border = Color(0xFFDCE6DE);

  static const success = green;
  static const warning = Color(0xFF895617);
  static const danger = Color(0xFFA83244);
  static const info = Color(0xFF40548E);

  static const softLime = Color(0xFFE9F4D3);
  static const softBlue = Color(0xFFDFE6FA);
  static const lavender = Color(0xFFEEE2F5);
  static const amber = Color(0xFFFCEBCF);
  static const pink = Color(0xFFFBE8EB);
  static const sky = Color(0xFFDCEEF5);
}

enum CampusTone {
  success,
  warning,
  danger,
  info,
  neutral;

  Color get foreground => switch (this) {
        success => CampusColors.success,
        warning => CampusColors.warning,
        danger => CampusColors.danger,
        info => CampusColors.info,
        neutral => CampusColors.forest,
      };

  Color get background => switch (this) {
        success => CampusColors.mint,
        warning => CampusColors.amber,
        danger => CampusColors.pink,
        info => CampusColors.softBlue,
        neutral => CampusColors.canvas,
      };
}

abstract final class CampusSpace {
  static const xxs = 4.0;
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 20.0;
  static const xl = 24.0;
  static const xxl = 32.0;
  static const xxxl = 40.0;
}

abstract final class CampusRadius {
  static const control = 12.0;
  static const card = 16.0;
  static const featured = 24.0;
}

enum CampusLayout { mobile, tablet, desktop }

abstract final class CampusBreakpoints {
  static const tablet = 600.0;
  static const desktop = 1024.0;

  static CampusLayout ofWidth(double width) {
    if (width >= desktop) return CampusLayout.desktop;
    if (width >= tablet) return CampusLayout.tablet;
    return CampusLayout.mobile;
  }
}
