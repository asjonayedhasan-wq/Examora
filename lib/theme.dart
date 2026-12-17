// Examelia রঙ — পড়তে ইচ্ছা করে এমন উষ্ণ teal + amber, নরম cream পটভূমি।
// White / Dark / AMOLED — তিন mode-এই একই পরিচয়।

import 'package:flutter/material.dart';

class AppPalette {
  const AppPalette({
    required this.primary,
    required this.primary2,
    required this.appBar,
    required this.amber,
    required this.bg,
    required this.surface,
    required this.ink,
    required this.muted,
    required this.border,
    required this.soft,
    required this.amberSoft,
    required this.brightness,
  });
  final Color primary;
  final Color primary2;
  final Color appBar;
  final Color amber;
  final Color bg;
  final Color surface;
  final Color ink;
  final Color muted;
  final Color border;
  final Color soft;
  final Color amberSoft;
  final Brightness brightness;
}

const AppPalette kWhitePalette = AppPalette(
  primary: Color(0xFF0E7569),
  primary2: Color(0xFF0A5C53),
  appBar: Color(0xFF0E7569),
  amber: Color(0xFFF0A51E),
  bg: Color(0xFFFBF6EA),
  surface: Color(0xFFFFFFFF),
  ink: Color(0xFF141414),
  muted: Color(0xFF66766E),
  border: Color(0xFFE3DCC8),
  soft: Color(0xFFEAF4EF),
  amberSoft: Color(0xFFFFF3D6),
  brightness: Brightness.light,
);

const AppPalette kDarkPalette = AppPalette(
  primary: Color(0xFF35C4A8),
  primary2: Color(0xFF7ADBC6),
  appBar: Color(0xFF0C3831),
  amber: Color(0xFFFFB52E),
  bg: Color(0xFF13201B),
  surface: Color(0xFF1D2C26),
  ink: Color(0xFFF2EFE6),
  muted: Color(0xFFA8B8AF),
  border: Color(0xFF31473E),
  soft: Color(0xFF24382F),
  amberSoft: Color(0xFF3A2E14),
  brightness: Brightness.dark,
);

const AppPalette kAmoledPalette = AppPalette(
  primary: Color(0xFF35C4A8),
  primary2: Color(0xFF7ADBC6),
  appBar: Color(0xFF000000),
  amber: Color(0xFFFFB52E),
  bg: Color(0xFF000000),
  surface: Color(0xFF0B0B0B),
  ink: Color(0xFFFFFFFF),
  muted: Color(0xFFA3A3A3),
  border: Color(0xFF2A2A2A),
  soft: Color(0xFF161616),
  amberSoft: Color(0xFF2A2008),
  brightness: Brightness.dark,
);

/// বর্তমান palette — Store settings বদলালে এটা বদলে যায়, UI rebuild হয়।
AppPalette currentPalette = kWhitePalette;

AppPalette paletteFor(String themeName) {
  if (themeName == 'dark') return kDarkPalette;
  if (themeName == 'amoled') return kAmoledPalette;
  return kWhitePalette;
}

Color get kPrimary => currentPalette.primary;
Color get kPrimary2 => currentPalette.primary2;
Color get kAmber => currentPalette.amber;
Color get kBg => currentPalette.bg;
Color get kSurface => currentPalette.surface;
Color get kInk => currentPalette.ink;
Color get kMuted => currentPalette.muted;
Color get kBorder => currentPalette.border;
Color get kSoft => currentPalette.soft;
Color get kAmberSoft => currentPalette.amberSoft;
