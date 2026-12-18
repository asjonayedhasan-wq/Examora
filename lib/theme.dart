// Examelia রঙ — cool study palette: শান্ত teal-blue ওপরে/নিচে,
// মাঝখানের filter/পড়ার জায়গা সাদা ও হালকা।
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
  primary: Color(0xFF1D6F77),
  primary2: Color(0xFF154E5A),
  appBar: Color(0xFF1D6F77),
  amber: Color(0xFF5FA8A0),
  bg: Color(0xFFF4F8F8),
  surface: Color(0xFFFFFFFF),
  ink: Color(0xFF1B2A33),
  muted: Color(0xFF5F737E),
  border: Color(0xFFD7E3E6),
  soft: Color(0xFFE3EEF0),
  amberSoft: Color(0xFFE0EFEC),
  brightness: Brightness.light,
);

const AppPalette kDarkPalette = AppPalette(
  primary: Color(0xFF6FC3BD),
  primary2: Color(0xFFA8DCD6),
  appBar: Color(0xFF123A42),
  amber: Color(0xFF8FC9C2),
  bg: Color(0xFF101E24),
  surface: Color(0xFF1A2B33),
  ink: Color(0xFFEDF4F4),
  muted: Color(0xFFA7BCC2),
  border: Color(0xFF2C424B),
  soft: Color(0xFF22363F),
  amberSoft: Color(0xFF1E3838),
  brightness: Brightness.dark,
);

const AppPalette kAmoledPalette = AppPalette(
  primary: Color(0xFF6FC3BD),
  primary2: Color(0xFFA8DCD6),
  appBar: Color(0xFF000000),
  amber: Color(0xFF8FC9C2),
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
