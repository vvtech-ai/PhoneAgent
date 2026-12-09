import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;

import 'android_bundled_font.dart';

/// The effective Flutter 3.32 light palette, shared by both app entry points.
/// Explicit roles preserve the existing UI when SDK color algorithms change.
abstract final class NativeAppTheme {
  static ThemeData light({TargetPlatform? platform}) => ThemeData(
    useMaterial3: true,
    platform: platform,
    fontFamily: AndroidBundledFont.family,
    colorScheme: _colors,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: ZoomPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
      },
    ),
  );

  // Captured before the upgrade; provenance is in flutter_332_app_theme.json.
  static const _colors = ColorScheme(
    brightness: Brightness.light,
    primary: Color(0xFF0A84FF),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFD6E3FF),
    onPrimaryContainer: Color(0xFF001B3E),
    primaryFixed: Color(0xFFD6E3FF),
    primaryFixedDim: Color(0xFFAAC7FF),
    onPrimaryFixed: Color(0xFF001B3E),
    onPrimaryFixedVariant: Color(0xFF274777),
    secondary: Color(0xFF565F71),
    onSecondary: Color(0xFFFFFFFF),
    secondaryContainer: Color(0xFFDAE2F9),
    onSecondaryContainer: Color(0xFF131C2B),
    secondaryFixed: Color(0xFFDAE2F9),
    secondaryFixedDim: Color(0xFFBEC7DC),
    onSecondaryFixed: Color(0xFF131C2B),
    onSecondaryFixedVariant: Color(0xFF3E4759),
    tertiary: Color(0xFF6F5575),
    onTertiary: Color(0xFFFFFFFF),
    tertiaryContainer: Color(0xFFF9D8FD),
    onTertiaryContainer: Color(0xFF28132E),
    tertiaryFixed: Color(0xFFF9D8FD),
    tertiaryFixedDim: Color(0xFFDCBCE0),
    onTertiaryFixed: Color(0xFF28132E),
    onTertiaryFixedVariant: Color(0xFF563E5C),
    error: Color(0xFFBA1A1A),
    onError: Color(0xFFFFFFFF),
    errorContainer: Color(0xFFFFDAD6),
    onErrorContainer: Color(0xFF410002),
    surface: Color(0xFFF9F9FF),
    onSurface: Color(0xFF191C20),
    surfaceDim: Color(0xFFD9D9E0),
    surfaceBright: Color(0xFFF9F9FF),
    surfaceContainerLowest: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFF3F3FA),
    surfaceContainer: Color(0xFFEDEDF4),
    surfaceContainerHigh: Color(0xFFE7E8EE),
    surfaceContainerHighest: Color(0xFFE2E2E9),
    onSurfaceVariant: Color(0xFF44474E),
    outline: Color(0xFF74777F),
    outlineVariant: Color(0xFFC4C6D0),
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
    inverseSurface: Color(0xFF2E3036),
    onInverseSurface: Color(0xFFF0F0F7),
    inversePrimary: Color(0xFFAAC7FF),
    surfaceTint: Color(0xFF405F90),
  );
}
