// Examelia রঙ — cool study palette: শান্ত teal-blue ওপরে/নিচে,
// মাঝখানের filter/পড়ার জায়গা সাদা ও হালকা।
// White / Dark / AMOLED — তিন mode-এই একই পরিচয়।

import 'package:flutter/material.dart';

// eo slow: RegExp compile একবারই (প্রতি build/card/PDF-এ নয়)।
final RegExp _eoRe1 = RegExp(r'[0-9]');
final RegExp _eoRe2 = RegExp(r'[\s_-]+');

/// Build marker (akter, 2026-12-25): Settings > About-এ দেখা
/// যাবে — screenshot দেখেই বোঝা যাবে কোন build চলছে, ZIP-এর
/// file সত্যিই পৌঁছেছে কিনা। প্রতি round-এ বদলাতে হবে।
const String kBuildMarker = 'build 2026.12.31-gq';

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
    required this.notice,
    required this.amberFill,
    required this.onAmber,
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

  /// নোটিশের রঙ (আগে author/main-এ hardcoded 0xFFB97A0B
  /// ছিল — dark-এ প্রায় পড়া যেত না)।
  final Color notice;

  /// ভরা amber পৃষ্ঠ (logo/tab) আর তার ওপরের গাঢ় ink —
  /// text-এর kAmber (contrast-এর জন্য গাঢ়) থেকে আলাদা।
  final Color amberFill;
  final Color onAmber;
  final Brightness brightness;
}

const AppPalette kWhitePalette = AppPalette(
  // eg contrast: primary সাদায় 3.34:1 ছিল, এখন 4.68:1।
  // ff M7: soft/amberSoft-এর ওপরেও >=4.5:1 (আগে 4.25)।
  primary: Color(0xFF1A7565),
  primary2: Color(0xFF146B5A),
  appBar: Color(0xFFFFFFFF),
  // eh: সাদায় contrast বাড়াতে গাঢ় amber।
  amber: Color(0xFF8F5E06),
  bg: Color(0xFFFFFFFF),
  surface: Color(0xFFFFFFFF),
  ink: Color(0xFF1F1A14),
  muted: Color(0xFF4E6B63),
  border: Color(0xFF8A8A8A), // ff M7: bg/soft-এ >=3:1
  soft: Color(0xFFF4F4F4),
  amberSoft: Color(0xFFFFF3D6),
  notice: Color(0xFF9A6206),
  amberFill: Color(0xFFF5A400),
  onAmber: Color(0xFF1F1A14),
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
  border: Color(0xFF4A7A8C), // ff M7: bg/surface-এ >=3:1
  soft: Color(0xFF142B32),
  amberSoft: Color(0xFF3B3320),
  notice: Color(0xFFFFC65C),
  amberFill: Color(0xFFF5A400),
  onAmber: Color(0xFF1F1A14),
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
  border: Color(0xFF4A7A8C), // ff M7: bg/surface-এ >=3:1
  soft: Color(0xFF0D2027),
  amberSoft: Color(0xFF3B3320),
  notice: Color(0xFFFFC65C),
  amberFill: Color(0xFFF5A400),
  onAmber: Color(0xFF1F1A14),
  brightness: Brightness.dark,
);

/// Ocean (akter, 2026-12-29): video-র সমুদ্র theme, ভেতরে
/// static রঙ — কোনো নড়াচড়া নেই, slow করবে না।
const AppPalette kOceanPalette = AppPalette(
  // eg contrast: primary2 surface-এ 2.06:1 ছিল, এখন 5.42:1।
  // es contrast: amber surface-এ 4.38:1 ছিল, এখন 4.95:1;
  // border bg-তে 1.91:1 ছিল, এখন 2.93:1 (card/input ধার)।
  primary: Color(0xFF56C8F8),
  primary2: Color(0xFF7DD3FC),
  appBar: Color(0xFF073B4C),
  amber: Color(0xFFFFB03A),
  bg: Color(0xFF0B3C5D),
  surface: Color(0xFF114E6B),
  ink: Color(0xFFF0F9FF),
  muted: Color(0xFFBFE3F2),
  border: Color(0xFF4AA3C7), // ff M7: bg/surface-এ >=3:1
  soft: Color(0xFF0E4A68),
  amberSoft: Color(0xFF3B3320),
  notice: Color(0xFFFFC65C),
  amberFill: Color(0xFFF5A400),
  onAmber: Color(0xFF1F1A14),
  brightness: Brightness.dark,
);

/// বর্তমান palette — Store settings বদলালে এটা বদলে যায়, UI rebuild হয়।
AppPalette currentPalette = kWhitePalette;

/// ef: UI ভাষা English কিনা — main.dart root build-এ Store
/// থেকে বসায় (theme i18n/store import করলে cycle হতো)।
/// VersionMenu-র label দুই ভাষাতেই ঠিক থাকার জন্য।
bool appIsEn = false;

String _trTheme(String bn, String en) => appIsEn ? en : bn;

/// eh: count বাংলা মোডে বাংলা সংখ্যায় (theme i18n import
/// করলে cycle, তাই appIsEn flag দিয়েই)।
String _countLabel(int count) => appIsEn
    // eo: ঋণাত্মক count (ভাঙা server হিসাব) '-৫' দেখাত —
    // count কখনো ঋণাত্মক নয়, ০-তেই থামবে।
    ? '${count < 0 ? 0 : count}'
    // em: ঋণাত্মক count-এ '-' int.parse crash করত।
    : '${count < 0 ? 0 : count}'.replaceAllMapped(
        _eoRe1,
        (Match m) => '০১২৩৪৫৬৭৮৯'[int.parse(m.group(0)!)],
      );

AppPalette paletteFor(String themeName) {
  // Normalize: save করা মানের case/ফাঁকা জায়গা/alias যাই
  // হোক একই palette — ' Dark ' বা 'AMOLED' আগে White
  // হয়ে যেত।
  switch (themeName.trim().toLowerCase().replaceAll(_eoRe2, '')) {
    case 'dark':
    case 'darkmode':
      return kDarkPalette;
    case 'amoled':
    case 'amoledblack':
    case 'black':
      return kAmoledPalette;
    case 'ocean':
    case 'oceanblue':
    case 'sea':
      return kOceanPalette;
    case 'white':
    case 'whitemode':
    case 'light':
    case 'lightmode':
      return kWhitePalette;
    default:
      // ff L2: অজানা/ভুল save মানে চুপচাপ White নয় —
      // চলতি palette-ই থাকে, বাছাই হারায় না।
      return currentPalette;
  }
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
Color get kNotice => currentPalette.notice;
Color get kAmberFill => currentPalette.amberFill;
Color get kOnAmber => currentPalette.onAmber;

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

/// kBad ভরা বাটনের ওপরের লেখা: light-এ সাদা, dark-এ
/// kBad হালকা গোলাপি বলে গাঢ় ink (legal delete বাটন)।
Color get kOnBad => modeColor(Colors.white, const Color(0xFF3A1410));

/// es contrast: disabled লেখা/icon — muted-এর 0.75 alpha
/// (Ocean surface-এ 4.53:1), enabled থেকে স্পষ্ট আলাদা
/// কিন্তু পড়া যায়। আগে জায়গায় জায়গায় 0.45–0.55 alpha
/// ছিল (2.62–3.18:1)।
Color get kDisabledText =>
    kMuted.withValues(alpha: kDarkMode ? 0.75 : 0.95); // ff M7 White >=4.5:1

/// ভরা danger পৃষ্ঠ (delete বাটন) — ওপরে সাদা লেখা 4.98:1।
/// লেখা/icon হিসেবে এটা নয়, kBad (Ocean surface-এ 5.25:1);
/// এই লাল লেখা হিসেবে Ocean-এ মাত্র 1.81:1 ছিল।
const Color kDangerFill = Color(0xFFD32F2F);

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
    this.karigari = false,
    this.onKarigari,
    this.karigariCount,
  });

  /// false = বাংলা Version (default), true = English Version।
  final bool englishVersion;
  final ValueChanged<bool> onChanged;
  final int? banglaCount;
  final int? englishCount;

  /// কারিগরি (akter, 2026-12-30): বাংলা/English-এর পাশে
  /// তৃতীয় option; onKarigari দিলেই tab আসবে।
  final bool karigari;
  final VoidCallback? onKarigari;
  final int? karigariCount;

  @override
  Widget build(BuildContext context) {
    Widget tab(String label, bool value, int? count, {double stair = 0}) {
      final bool on = !karigari && englishVersion == value;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          label: label,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: on ? () {} : () => onChanged(value), // ff L1 disabled নয়
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOut,
                margin: EdgeInsets.only(top: stair),
                padding: const EdgeInsets.symmetric(
                  vertical: 14,
                  horizontal: 6,
                ),
                decoration: BoxDecoration(
                  gradient: on
                      ? const LinearGradient(
                          colors: <Color>[Color(0xFF146B5A), Color(0xFF1F8271)],
                        )
                      : null,
                  // eh dark contrast: unselected সাদা-আভা bg-তে
                  // হালকা kInk পড়া যেত না — dark-এ গাঢ় surface।
                  color: on
                      ? null
                      : kDarkMode
                      ? kSurface.withValues(alpha: 0.85)
                      : Colors.white.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: on
                        ? const Color(0xFF146B5A)
                        : kDarkMode
                        ? Colors.white.withValues(alpha: 0.35)
                        : Colors.white.withValues(alpha: 0.9),
                    width: on ? 2 : 1,
                  ),
                  boxShadow: on
                      ? const <BoxShadow>[
                          BoxShadow(
                            color: Color(0x40146B5A),
                            blurRadius: 12,
                            offset: Offset(0, 5),
                          ),
                        ]
                      : const <BoxShadow>[],
                ),
                // eh: পুরো নাম (কাটা নয়) — নাম ওপরে, সংখ্যা নিচে।
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        softWrap: false,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: on ? 16.5 : 15,
                          fontWeight: FontWeight.w900,
                          color: on ? Colors.white : kInk,
                        ),
                      ),
                    ),
                    if (count != null) ...<Widget>[
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: on
                              ? const Color(0xFF1F1A14)
                              : kAmber.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          _countLabel(count),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                            color: on ? kAmberFill : kInk,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        // eg: সাদা white glass, সিঁড়ির মতো tab।
        color: Colors.white.withValues(alpha: kDarkMode ? 0.10 : 0.72),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withValues(alpha: kDarkMode ? 0.25 : 0.95),
        ),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: <Widget>[
          tab(
            _trTheme('বাংলা ভার্সন', 'Bangla Version'),
            false,
            banglaCount,
            stair: 8,
          ),
          const SizedBox(width: 4),
          tab('English Version', true, englishCount, stair: 4),
          if (onKarigari != null) ...<Widget>[
            const SizedBox(width: 4),
            Expanded(
              // ff L1: কারিগরি tab-এও বাংলা/English-এর মতো Semantics।
              child: Semantics(
                button: true,
                selected: karigari,
                label: _trTheme('কারিগরি', 'Vocational'),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: karigari ? () {} : onKarigari, // ff L1
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOut,
                      margin: const EdgeInsets.only(top: 0),
                      padding: const EdgeInsets.symmetric(
                        vertical: 14,
                        horizontal: 6,
                      ),
                      decoration: BoxDecoration(
                        gradient: karigari
                            ? const LinearGradient(
                                colors: <Color>[
                                  Color(0xFF146B5A),
                                  Color(0xFF1F8271),
                                ],
                              )
                            : null,
                        color: karigari
                            ? null
                            : kDarkMode
                            ? kSurface.withValues(alpha: 0.85)
                            : Colors.white.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: karigari
                              ? const Color(0xFF146B5A)
                              : kDarkMode
                              ? Colors.white.withValues(alpha: 0.35)
                              : Colors.white.withValues(alpha: 0.9),
                          width: karigari ? 2 : 1,
                        ),
                        boxShadow: karigari
                            ? const <BoxShadow>[
                                BoxShadow(
                                  color: Color(0x40146B5A),
                                  blurRadius: 12,
                                  offset: Offset(0, 5),
                                ),
                              ]
                            : const <BoxShadow>[],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              _trTheme('কারিগরি', 'Vocational'),
                              maxLines: 1,
                              softWrap: false,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: karigari ? 16.5 : 15,
                                fontWeight: FontWeight.w900,
                                color: karigari ? Colors.white : kInk,
                              ),
                            ),
                          ),
                          if (karigariCount != null) ...<Widget>[
                            const SizedBox(height: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: karigari
                                    ? const Color(0xFF1F1A14)
                                    : kAmber.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                _countLabel(karigariCount!),
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w900,
                                  color: karigari ? kAmberFill : kInk,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
