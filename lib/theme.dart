// Examelia রঙ — cool study palette: শান্ত teal-blue ওপরে/নিচে,
// মাঝখানের filter/পড়ার জায়গা সাদা ও হালকা।
// White / Dark / AMOLED — তিন mode-এই একই পরিচয়।

import 'package:flutter/material.dart';

/// Build marker (akter, 2026-12-25): Settings > About-এ দেখা
/// যাবে — screenshot দেখেই বোঝা যাবে কোন build চলছে, ZIP-এর
/// file সত্যিই পৌঁছেছে কিনা। প্রতি round-এ বদলাতে হবে।
const String kBuildMarker = 'build 2026.12.29-cq';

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
  primary: Color(0xFF2F9D86),
  primary2: Color(0xFF1F8271),
  appBar: Color(0xFFFFF7E8),
  amber: Color(0xFFB97A0B),
  bg: Color(0xFFFFF7E8),
  surface: Color(0xFFFFFDF5),
  ink: Color(0xFF1F1A14),
  muted: Color(0xFF4E6B63),
  border: Color(0xFFE7D9BE),
  soft: Color(0xFFF3EAD3),
  amberSoft: Color(0xFFF3EAD3),
  brightness: Brightness.light,
);

const AppPalette kDarkPalette = AppPalette(
  primary: Color(0xFF6FD3BE),
  primary2: Color(0xFF4FB7A5),
  appBar: Color(0xFF04100F),
  amber: Color(0xFFF5A400),
  bg: Color(0xFF04100F),
  surface: Color(0xFF102228),
  ink: Color(0xFFEAF4F1),
  muted: Color(0xFFA7C0BB),
  border: Color(0xFF23414A),
  soft: Color(0xFF142B32),
  amberSoft: Color(0xFF3B3320),
  brightness: Brightness.dark,
);

const AppPalette kAmoledPalette = AppPalette(
  primary: Color(0xFF6FD3BE),
  primary2: Color(0xFF4FB7A5),
  appBar: Color(0xFF000000),
  amber: Color(0xFFF5A400),
  bg: Color(0xFF020A09),
  surface: Color(0xFF102228),
  ink: Color(0xFFEAF4F1),
  muted: Color(0xFFA7C0BB),
  border: Color(0xFF1D343B),
  soft: Color(0xFF0D2027),
  amberSoft: Color(0xFF3B3320),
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

bool get kDarkMode => currentPalette.brightness == Brightness.dark;
Color modeColor(Color light, Color dark) => kDarkMode ? dark : light;
Color get kOnPrimary => kDarkMode ? const Color(0xFF06231E) : Colors.white;
Color get kSky => modeColor(const Color(0xFF326B86), const Color(0xFF9FD2E4));
Color get kSage => modeColor(const Color(0xFF527544), const Color(0xFFB9D9B4));
Color get kGood => modeColor(const Color(0xFF21633A), const Color(0xFFA9ECC5));
Color get kGoodBg =>
    modeColor(const Color(0xFFE5F5E9), const Color(0xFF123B2D));
Color get kBad => modeColor(const Color(0xFF8F3B32), const Color(0xFFF3B7B0));
Color get kBadBg => modeColor(const Color(0xFFFBE9E7), const Color(0xFF3A2428));

/// বাংলা Version / English Version menu (akter, ২০২৬-১২-২২):
/// বিষয় তালিকার ওপরে দুটো menu, default বাংলা Version।
/// English Version-এ চাপ দিলে শুধু English Version বই দেখাবে —
/// দুই version-এর বই এক তালিকায় মিশবে না। সব জায়গায় একই widget।
class VersionMenu extends StatelessWidget {
  const VersionMenu({
    super.key,
    required this.englishVersion,
    required this.onChanged,
    this.banglaCount,
    this.englishCount,
  });

  /// false = বাংলা Version (default), true = English Version।
  final bool englishVersion;
  final ValueChanged<bool> onChanged;
  final int? banglaCount;
  final int? englishCount;

  @override
  Widget build(BuildContext context) {
    Widget tab(String label, bool value, int? count) {
      final bool on = englishVersion == value;
      return Expanded(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: on ? null : () => onChanged(value),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 11),
              decoration: BoxDecoration(
                color: on ? kAmber : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                count == null ? label : '$label · $count',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: on ? const Color(0xFF1F1A14) : kInk,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: kSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kBorder),
      ),
      child: Row(
        children: <Widget>[
          tab('বাংলা ভার্সন', false, banglaCount),
          const SizedBox(width: 4),
          tab('English Version', true, englishCount),
        ],
      ),
    );
  }
}
