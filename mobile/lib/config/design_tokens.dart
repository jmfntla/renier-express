import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Android draws the app edge to edge from Android 15 on, so the bars are made
/// transparent and their icons dark to stay legible over the app's light
/// background. Set once at boot and repeated on [AppBarTheme] so pushing a
/// screen with an app bar cannot reset it to the platform default.
const SystemUiOverlayStyle appSystemUiOverlayStyle = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
  systemNavigationBarColor: Colors.transparent,
  systemNavigationBarDividerColor: Colors.transparent,
  systemNavigationBarIconBrightness: Brightness.dark,
  systemNavigationBarContrastEnforced: false,
);

class AppColors {
  static const primary = Color(0xFFD33F49);
  static const primaryPressed = Color(0xFFB32D38);
  static const primaryTint = Color(0xFFFADBDD);

  static const teal = Color(0xFF008474);
  static const tealTint = Color(0xFFE0F5F2);

  static const amber = Color(0xFFF59E0B);
  static const amberTint = Color(0xFFFEF3C7);

  static const background = Color(0xFFFEFCFC);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceAlt = Color(0xFFF9F7F7);

  static const textPrimary = Color(0xFF3D2424);
  static const textSecondary = Color(0xFF7A6363);
  static const textTertiary = Color(0xFFB8A8A8);

  static const border = Color(0xFFF0E8E8);
  static const borderStrong = Color(0xFFE0D4D4);
  static const shadow = Color(0x1F3D2424);
}

class AppSpacing {
  static const xxs = 4.0;
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
}

class AppRadii {
  static const sm = Radius.circular(12);
  static const md = Radius.circular(16);
  static const lg = Radius.circular(24);
}
