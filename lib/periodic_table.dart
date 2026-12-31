// পর্যায় সারণী / Periodic Table (akter, ২০২৬-১২-২৪):
// রসায়ন সূত্রের ভেতরে + Home menu-র নিচে। 118 মৌল, রঙিন,
// search (প্রতীক/English/বাংলা/সংখ্যা), zoom, tap-এ বিস্তারিত।
// English নাম প্রধান, বাংলা নাম detail/search-এও আছে।
// পুরোপুরি offline — কোনো download/SQL লাগে না।

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'auth_service.dart';
import 'paper_pdf.dart' show exameliaPdfWatermark, savePdfBytes;
import 'i18n.dart';
import 'theme.dart';

// eo slow: RegExp compile একবারই (প্রতি build/card/PDF-এ নয়)।
final RegExp _eoRe1 = RegExp(r'[০-৯]');
final RegExp _eoRe2 = RegExp(r'\bchem(istry)?\b', caseSensitive: false);
final RegExp _eoRe3 = RegExp(r'\s+');

class _El {
  const _El(this.z, this.sym, this.en, this.bn, this.mass, this.group,
      this.period, this.row, this.cat);
  final int z;
  final String sym;
  final String en;
  final String bn;
  final double mass;
  final int group;
  final int period;
  final int row; // display row (9/10 = lanthanide/actinide)
  final String cat;

  // ef: f-block-এ group আসলে display column (Ce=4 মানে
  // chemical group 4 নয়) — detail-এ group দেখানো যাবে না।
  bool get isFBlock => row >= 9 || cat == 'lanthanide' || cat == 'actinide';

  _El copyWith(
          {double? mass, String? en, String? bn, int? group, int? period}) =>
      _El(z, sym, en ?? this.en, bn ?? this.bn, mass ?? this.mass,
          group ?? this.group, period ?? this.period, row, cat);
}

/// Cell-এর round figure ভর (testable): edit না হলে Cl=35.5,
/// Cu=63.5 (SSC বই); edit হলে edited mass থেকেই round
/// figure (.5 থাকলে .5-ই দেখাবে)।
/// Pinch zoom range: initial fit = scale 1, তাই min তার
/// অনেক নিচে — zoom in-এর পর pinch out-এ পুরো সারণী
/// আবার ছোট হয়ে ফিরবে (আগে min 0.8 + boundary-তে
/// আটকে যেত, akter ২০২৬-১২-২৫)।
const double periodicMinScale = 0.3;
const double periodicMaxScale = 6;

/// Cell-এর দুই কোণার সংখ্যার (পারমাণবিক সংখ্যা ও ভর সংখ্যা)
/// একই font size (akter, ২০২৬-১২-২৬): আগে দুটো আলাদা
/// FittedBox-এ ছিল বলে লম্বা ভর (55.85, 101.07) নিজে
/// বেশি ছোট হয়ে যেত, পারমাণবিক সংখ্যা বড় থেকে যেত —
/// দুটো দুই মাপের দেখাত। এখন দুটোর মধ্যে যেটা লম্বা,
/// তার হিসাবেই একটাই মাপ ঠিক হয়: দুটোই হুবহু এক size,
/// cell-এর অর্ধেক জায়গায় দুটোই বসে, overflow হয় না।
/// Pinch/zoom আগের মতোই (cell বড় হলে মাপও বড়)।
final Map<String, double> _periodicCornerSizeCache = <String, double>{};

double periodicCornerFontSize({
  required double cell,
  required double pad,
  required String zLabel,
  required String massLabel,
  TextScaler textScaler = TextScaler.noScaling,
}) {
  final double base = (cell * 0.16).clamp(6.0, 14.0);
  // প্রতি কোণার জায়গা: cell-এর ভেতরের প্রস্থের অর্ধেক
  // (মাঝের gap বাদে)।
  final double avail = ((cell - 4) - pad * 3) / 2;
  if (avail <= 0) return base;
  final String key =
      '${cell.toStringAsFixed(1)}|${pad.toStringAsFixed(1)}|$zLabel|$massLabel|${textScaler.scale(10).toStringAsFixed(2)}';
  final double? cached = _periodicCornerSizeCache[key];
  if (cached != null) return cached;
  double widthOf(String t) {
    final TextPainter painter = TextPainter(
      text: TextSpan(
        text: t,
        style:
            TextStyle(fontSize: base, height: 1, fontWeight: FontWeight.w700),
      ),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    return painter.width;
  }

  final double widest = widthOf(zLabel) > widthOf(massLabel)
      ? widthOf(zLabel)
      : widthOf(massLabel);
  // 0.98: মাপের সামান্য হেরফেরেও যেন গায়ে না লাগে।
  final double size = widest <= avail ? base : base * (avail / widest) * 0.98;
  if (_periodicCornerSizeCache.length > 600) {
    _periodicCornerSizeCache.clear();
  }
  _periodicCornerSizeCache[key] = size;
  return size;
}

/// PDF cell-এর (42pt) দুই কোণার সংখ্যার একই font size:
/// app cell-এর একই নিয়ম — লম্বা ভর (55.85, 294.123)
/// থাকলে দুটোই একসঙ্গে ছোট হয়, গায়ে লাগে/overflow হয়
/// না। PDF font-এর আনুমানিক অক্ষর-প্রস্থ ধরে হিসাব
/// (digit ≈ 0.60em, '.' ≈ 0.30em, bold-এ একটু বেশি ধরে
/// 0.62/0.32)।
double periodicPdfCornerFontSize({
  required String zLabel,
  required String massLabel,
}) {
  const double cell = 42;
  const double base = 7;
  // প্রতি কোণা: দুই পাশে 3pt করে ছেড়ে অর্ধেক, মাঝে gap।
  const double avail = (cell - 6) / 2 - 2;
  double units(String t) {
    double u = 0;
    for (final int c in t.codeUnits) {
      u += c == 46 ? 0.32 : 0.62; // '.' বাদে digit/অন্য
    }
    return u;
  }

  final double widest =
      units(zLabel) > units(massLabel) ? units(zLabel) : units(massLabel);
  if (widest <= 0) return base;
  final double size = avail / widest;
  return size >= base ? base : size;
}

String periodicCellMassLabel(String sym, double mass, {bool edited = false}) {
  // eo: NaN/Infinity/ঋণাত্মক ভরে 'NaN'/'-5' cell-এ নয়।
  if (!mass.isFinite || mass <= 0) return '—';
  if (edited) {
    // Edit করা ভর cell-এ হুবহু দেখাবে — round করলে
    // 55.845→55.85 বদল cell-এ বোঝাই যেত না (list-এ
    // দেখা যেত, cell-এ নয় — akter ২০২৬-১২-২৫)।
    String t = mass.toStringAsFixed(3);
    while (t.endsWith('0')) {
      t = t.substring(0, t.length - 1);
    }
    if (t.endsWith('.')) t = t.substring(0, t.length - 1);
    return t;
  }
  if (sym == 'Cl') return '35.5';
  if (sym == 'Cu') return '63.5';
  final double frac = mass - mass.floorToDouble();
  if ((frac - 0.5).abs() < 0.001) {
    return mass.toStringAsFixed(1);
  }
  return '${mass.round()}';
}

const List<_El> _elements = <_El>[
  _El(1, 'H', 'Hydrogen', 'হাইড্রোজেন', 1.008, 1, 1, 1, 'nonmetal'),
  _El(2, 'He', 'Helium', 'হিলিয়াম', 4.003, 18, 1, 1, 'noble'),
  _El(3, 'Li', 'Lithium', 'লিথিয়াম', 6.94, 1, 2, 2, 'alkali'),
  _El(4, 'Be', 'Beryllium', 'বেরিলিয়াম', 9.012, 2, 2, 2, 'alkaline'),
  _El(5, 'B', 'Boron', 'বোরন', 10.81, 13, 2, 2, 'metalloid'),
  _El(6, 'C', 'Carbon', 'কার্বন', 12.011, 14, 2, 2, 'nonmetal'),
  _El(7, 'N', 'Nitrogen', 'নাইট্রোজেন', 14.007, 15, 2, 2, 'nonmetal'),
  _El(8, 'O', 'Oxygen', 'অক্সিজেন', 15.999, 16, 2, 2, 'nonmetal'),
  _El(9, 'F', 'Fluorine', 'ফ্লোরিন', 18.998, 17, 2, 2, 'halogen'),
  _El(10, 'Ne', 'Neon', 'নিয়ন', 20.180, 18, 2, 2, 'noble'),
  _El(11, 'Na', 'Sodium', 'সোডিয়াম', 22.990, 1, 3, 3, 'alkali'),
  _El(12, 'Mg', 'Magnesium', 'ম্যাগনেসিয়াম', 24.305, 2, 3, 3, 'alkaline'),
  _El(13, 'Al', 'Aluminium', 'অ্যালুমিনিয়াম', 26.982, 13, 3, 3, 'post'),
  _El(14, 'Si', 'Silicon', 'সিলিকন', 28.085, 14, 3, 3, 'metalloid'),
  _El(15, 'P', 'Phosphorus', 'ফসফরাস', 30.974, 15, 3, 3, 'nonmetal'),
  _El(16, 'S', 'Sulfur', 'সালফার', 32.06, 16, 3, 3, 'nonmetal'),
  _El(17, 'Cl', 'Chlorine', 'ক্লোরিন', 35.45, 17, 3, 3, 'halogen'),
  _El(18, 'Ar', 'Argon', 'আর্গন', 39.948, 18, 3, 3, 'noble'),
  _El(19, 'K', 'Potassium', 'পটাশিয়াম', 39.098, 1, 4, 4, 'alkali'),
  _El(20, 'Ca', 'Calcium', 'ক্যালসিয়াম', 40.078, 2, 4, 4, 'alkaline'),
  _El(21, 'Sc', 'Scandium', 'স্ক্যান্ডিয়াম', 44.956, 3, 4, 4, 'transition'),
  _El(22, 'Ti', 'Titanium', 'টাইটানিয়াম', 47.867, 4, 4, 4, 'transition'),
  _El(23, 'V', 'Vanadium', 'ভ্যানাডিয়াম', 50.942, 5, 4, 4, 'transition'),
  _El(24, 'Cr', 'Chromium', 'ক্রোমিয়াম', 51.996, 6, 4, 4, 'transition'),
  _El(25, 'Mn', 'Manganese', 'ম্যাঙ্গানিজ', 54.938, 7, 4, 4, 'transition'),
  _El(26, 'Fe', 'Iron', 'লোহা', 55.845, 8, 4, 4, 'transition'),
  _El(27, 'Co', 'Cobalt', 'কোবাল্ট', 58.933, 9, 4, 4, 'transition'),
  _El(28, 'Ni', 'Nickel', 'নিকেল', 58.693, 10, 4, 4, 'transition'),
  _El(29, 'Cu', 'Copper', 'তামা', 63.546, 11, 4, 4, 'transition'),
  _El(30, 'Zn', 'Zinc', 'দস্তা', 65.38, 12, 4, 4, 'transition'),
  _El(31, 'Ga', 'Gallium', 'গ্যালিয়াম', 69.723, 13, 4, 4, 'post'),
  _El(32, 'Ge', 'Germanium', 'জার্মেনিয়াম', 72.630, 14, 4, 4, 'metalloid'),
  _El(33, 'As', 'Arsenic', 'আর্সেনিক', 74.922, 15, 4, 4, 'metalloid'),
  _El(34, 'Se', 'Selenium', 'সেলেনিয়াম', 78.971, 16, 4, 4, 'nonmetal'),
  _El(35, 'Br', 'Bromine', 'ব্রোমিন', 79.904, 17, 4, 4, 'halogen'),
  _El(36, 'Kr', 'Krypton', 'ক্রিপ্টন', 83.798, 18, 4, 4, 'noble'),
  _El(37, 'Rb', 'Rubidium', 'রুবিডিয়াম', 85.468, 1, 5, 5, 'alkali'),
  _El(38, 'Sr', 'Strontium', 'স্ট্রনশিয়াম', 87.62, 2, 5, 5, 'alkaline'),
  _El(39, 'Y', 'Yttrium', 'ইট্রিয়াম', 88.906, 3, 5, 5, 'transition'),
  _El(40, 'Zr', 'Zirconium', 'জিরকোনিয়াম', 91.224, 4, 5, 5, 'transition'),
  _El(41, 'Nb', 'Niobium', 'নায়োবিয়াম', 92.906, 5, 5, 5, 'transition'),
  _El(42, 'Mo', 'Molybdenum', 'মলিবডেনাম', 95.95, 6, 5, 5, 'transition'),
  _El(43, 'Tc', 'Technetium', 'টেকনেশিয়াম', 98, 7, 5, 5, 'transition'),
  _El(44, 'Ru', 'Ruthenium', 'রুথেনিয়াম', 101.07, 8, 5, 5, 'transition'),
  _El(45, 'Rh', 'Rhodium', 'রোডিয়াম', 102.91, 9, 5, 5, 'transition'),
  _El(46, 'Pd', 'Palladium', 'প্যালাডিয়াম', 106.42, 10, 5, 5, 'transition'),
  _El(47, 'Ag', 'Silver', 'রুপা', 107.87, 11, 5, 5, 'transition'),
  _El(48, 'Cd', 'Cadmium', 'ক্যাডমিয়াম', 112.41, 12, 5, 5, 'transition'),
  _El(49, 'In', 'Indium', 'ইন্ডিয়াম', 114.82, 13, 5, 5, 'post'),
  _El(50, 'Sn', 'Tin', 'টিন', 118.71, 14, 5, 5, 'post'),
  _El(51, 'Sb', 'Antimony', 'অ্যান্টিমনি', 121.76, 15, 5, 5, 'metalloid'),
  _El(52, 'Te', 'Tellurium', 'টেলুরিয়াম', 127.60, 16, 5, 5, 'metalloid'),
  _El(53, 'I', 'Iodine', 'আয়োডিন', 126.90, 17, 5, 5, 'halogen'),
  _El(54, 'Xe', 'Xenon', 'জেনন', 131.29, 18, 5, 5, 'noble'),
  _El(55, 'Cs', 'Caesium', 'সিজিয়াম', 132.91, 1, 6, 6, 'alkali'),
  _El(56, 'Ba', 'Barium', 'বেরিয়াম', 137.33, 2, 6, 6, 'alkaline'),
  _El(57, 'La', 'Lanthanum', 'ল্যান্থানাম', 138.91, 3, 6, 9, 'lanthanide'),
  _El(58, 'Ce', 'Cerium', 'সেরিয়াম', 140.12, 4, 6, 9, 'lanthanide'),
  _El(59, 'Pr', 'Praseodymium', 'প্রাসিওডিমিয়াম', 140.91, 5, 6, 9,
      'lanthanide'),
  _El(60, 'Nd', 'Neodymium', 'নিওডিমিয়াম', 144.24, 6, 6, 9, 'lanthanide'),
  _El(61, 'Pm', 'Promethium', 'প্রমিথিয়াম', 145, 7, 6, 9, 'lanthanide'),
  _El(62, 'Sm', 'Samarium', 'সামারিয়াম', 150.36, 8, 6, 9, 'lanthanide'),
  _El(63, 'Eu', 'Europium', 'ইউরোপিয়াম', 151.96, 9, 6, 9, 'lanthanide'),
  _El(64, 'Gd', 'Gadolinium', 'গ্যাডোলিনিয়াম', 157.25, 10, 6, 9, 'lanthanide'),
  _El(65, 'Tb', 'Terbium', 'টার্বিয়াম', 158.93, 11, 6, 9, 'lanthanide'),
  _El(66, 'Dy', 'Dysprosium', 'ডিসপ্রোসিয়াম', 162.50, 12, 6, 9, 'lanthanide'),
  _El(67, 'Ho', 'Holmium', 'হোলমিয়াম', 164.93, 13, 6, 9, 'lanthanide'),
  _El(68, 'Er', 'Erbium', 'আরবিয়াম', 167.26, 14, 6, 9, 'lanthanide'),
  _El(69, 'Tm', 'Thulium', 'থুলিয়াম', 168.93, 15, 6, 9, 'lanthanide'),
  _El(70, 'Yb', 'Ytterbium', 'ইটারবিয়াম', 173.05, 16, 6, 9, 'lanthanide'),
  _El(71, 'Lu', 'Lutetium', 'লুটেশিয়াম', 174.97, 17, 6, 9, 'lanthanide'),
  _El(72, 'Hf', 'Hafnium', 'হ্যাফনিয়াম', 178.49, 4, 6, 6, 'transition'),
  _El(73, 'Ta', 'Tantalum', 'ট্যান্টালাম', 180.95, 5, 6, 6, 'transition'),
  _El(74, 'W', 'Tungsten', 'টাংস্টেন', 183.84, 6, 6, 6, 'transition'),
  _El(75, 'Re', 'Rhenium', 'রেনিয়াম', 186.21, 7, 6, 6, 'transition'),
  _El(76, 'Os', 'Osmium', 'অসমিয়াম', 190.23, 8, 6, 6, 'transition'),
  _El(77, 'Ir', 'Iridium', 'ইরিডিয়াম', 192.22, 9, 6, 6, 'transition'),
  _El(78, 'Pt', 'Platinum', 'প্লাটিনাম', 195.08, 10, 6, 6, 'transition'),
  _El(79, 'Au', 'Gold', 'সোনা', 196.97, 11, 6, 6, 'transition'),
  _El(80, 'Hg', 'Mercury', 'পারদ', 200.59, 12, 6, 6, 'transition'),
  _El(81, 'Tl', 'Thallium', 'থ্যালিয়াম', 204.38, 13, 6, 6, 'post'),
  _El(82, 'Pb', 'Lead', 'সিসা', 207.2, 14, 6, 6, 'post'),
  _El(83, 'Bi', 'Bismuth', 'বিসমাথ', 208.98, 15, 6, 6, 'post'),
  _El(84, 'Po', 'Polonium', 'পোলোনিয়াম', 209, 16, 6, 6, 'metalloid'),
  _El(85, 'At', 'Astatine', 'অ্যাস্টাটিন', 210, 17, 6, 6, 'halogen'),
  _El(86, 'Rn', 'Radon', 'রেডন', 222, 18, 6, 6, 'noble'),
  _El(87, 'Fr', 'Francium', 'ফ্রান্সিয়াম', 223, 1, 7, 7, 'alkali'),
  _El(88, 'Ra', 'Radium', 'রেডিয়াম', 226, 2, 7, 7, 'alkaline'),
  _El(89, 'Ac', 'Actinium', 'অ্যাক্টিনিয়াম', 227, 3, 7, 10, 'actinide'),
  _El(90, 'Th', 'Thorium', 'থোরিয়াম', 232.04, 4, 7, 10, 'actinide'),
  _El(91, 'Pa', 'Protactinium', 'প্রোট্যাক্টিনিয়াম', 231.04, 5, 7, 10,
      'actinide'),
  _El(92, 'U', 'Uranium', 'ইউরেনিয়াম', 238.03, 6, 7, 10, 'actinide'),
  _El(93, 'Np', 'Neptunium', 'নেপচুনিয়াম', 237, 7, 7, 10, 'actinide'),
  _El(94, 'Pu', 'Plutonium', 'প্লুটোনিয়াম', 244, 8, 7, 10, 'actinide'),
  _El(95, 'Am', 'Americium', 'অ্যামেরিসিয়াম', 243, 9, 7, 10, 'actinide'),
  _El(96, 'Cm', 'Curium', 'কিউরিয়াম', 247, 10, 7, 10, 'actinide'),
  _El(97, 'Bk', 'Berkelium', 'বার্কেলিয়াম', 247, 11, 7, 10, 'actinide'),
  _El(98, 'Cf', 'Californium', 'ক্যালিফোর্নিয়াম', 251, 12, 7, 10, 'actinide'),
  _El(99, 'Es', 'Einsteinium', 'আইনস্টাইনিয়াম', 252, 13, 7, 10, 'actinide'),
  _El(100, 'Fm', 'Fermium', 'ফার্মিয়াম', 257, 14, 7, 10, 'actinide'),
  _El(101, 'Md', 'Mendelevium', 'মেন্ডেলেভিয়াম', 258, 15, 7, 10, 'actinide'),
  _El(102, 'No', 'Nobelium', 'নোবেলিয়াম', 259, 16, 7, 10, 'actinide'),
  _El(103, 'Lr', 'Lawrencium', 'লরেনসিয়াম', 266, 17, 7, 10, 'actinide'),
  _El(104, 'Rf', 'Rutherfordium', 'রাদারফোর্ডিয়াম', 267, 4, 7, 7,
      'transition'),
  _El(105, 'Db', 'Dubnium', 'ডুবনিয়াম', 268, 5, 7, 7, 'transition'),
  _El(106, 'Sg', 'Seaborgium', 'সিবোর্গিয়াম', 269, 6, 7, 7, 'transition'),
  _El(107, 'Bh', 'Bohrium', 'বোহরিয়াম', 270, 7, 7, 7, 'transition'),
  _El(108, 'Hs', 'Hassium', 'হ্যাসিয়াম', 277, 8, 7, 7, 'transition'),
  _El(109, 'Mt', 'Meitnerium', 'মাইটনেরিয়াম', 278, 9, 7, 7, 'transition'),
  _El(110, 'Ds', 'Darmstadtium', 'ডার্মস্টাডটিয়াম', 281, 10, 7, 7,
      'transition'),
  _El(111, 'Rg', 'Roentgenium', 'রন্টজেনিয়াম', 282, 11, 7, 7, 'transition'),
  _El(112, 'Cn', 'Copernicium', 'কোপার্নিসিয়াম', 285, 12, 7, 7, 'transition'),
  _El(113, 'Nh', 'Nihonium', 'নিহোনিয়াম', 286, 13, 7, 7, 'post'),
  _El(114, 'Fl', 'Flerovium', 'ফ্লেরোভিয়াম', 289, 14, 7, 7, 'post'),
  _El(115, 'Mc', 'Moscovium', 'মস্কোভিয়াম', 290, 15, 7, 7, 'post'),
  _El(116, 'Lv', 'Livermorium', 'লিভারমোরিয়াম', 293, 16, 7, 7, 'post'),
  _El(117, 'Ts', 'Tennessine', 'টেনেসিন', 294, 17, 7, 7, 'halogen'),
  _El(118, 'Og', 'Oganesson', 'ওগানেসন', 294, 18, 7, 7, 'noble'),
];

int get periodicElementCount => _elements.length;

/// Override মান type-safe পড়া: server pack-এ ভুল type
/// (যেমন string ভর) থাকলে cast crash নয়, built-in মানই
/// থাকবে।
double? _overrideNum(Object? v) => v is num && v.isFinite ? v.toDouble() : null;

String? _overrideName(Object? v) =>
    v is String && v.trim().isNotEmpty ? v : null;

_El _applyPeriodicOverride(_El e, Map<int, Map<String, dynamic>> overrides) {
  final Map<String, dynamic>? o = overrides[e.z];
  if (o == null) return e;
  return e.copyWith(
    mass: _overrideNum(o['mass']),
    en: _overrideName(o['en']),
    bn: _overrideName(o['bn']),
    group: _overrideNum(o['group'])?.toInt(),
    period: _overrideNum(o['period'])?.toInt(),
  );
}

/// Override pack পরিষ্কার করা (screen + PDF একই নিয়ম):
/// অজানা z, ভুল type/range-এর group/period/mass/নাম বাদ;
/// আর দুটো মৌল একই জায়গায় গেলে সরানো মৌলের
/// group/period বাদ — সে নিজের জায়গাতেই থাকবে, কোনো
/// মৌল সারণী থেকে হারাবে না। আগের পরিষ্কারে শুধু আগের
/// মৌলের জায়গায় সরলে ধরা পড়ত; পরের মৌলের জায়গায়
/// সরলে (যেমন Fe→Co-এর জায়গা) byPos-এ একটা হারাত।
Map<int, Map<String, dynamic>> _cleanPeriodicOverrides(
    Map<int, Map<String, dynamic>> loaded) {
  final Map<int, Map<String, dynamic>> clean = <int, Map<String, dynamic>>{};
  loaded.forEach((int z, Map<String, dynamic> o) {
    if (z < 1 || z > _elements.length) return;
    // ff: শুধু জানা key — অজানা key থাকলেই 'edited' নয়।
    final Map<String, dynamic> m = <String, dynamic>{
      for (final String k in <String>['mass', 'en', 'bn', 'group', 'period'])
        if (o.containsKey(k)) k: o[k],
    };
    final double? mass = _overrideNum(m['mass']);
    // eo: বিশাল ভর (1e308) cell/PDF overflow করত — আসল
    // মৌলের ভর ১০০০-এর ভেতরেই।
    if (m.containsKey('mass') && (mass == null || mass <= 0 || mass > 1000)) {
      m.remove('mass');
    }
    // eo: নামে newline/অতিরিক্ত লম্বা লেখা cell/PDF ভাঙত —
    // এক লাইনে, সীমার ভেতরে।
    for (final String nameKey in <String>['en', 'bn']) {
      final String? name = _overrideName(m[nameKey]);
      if (m.containsKey(nameKey) && name == null) {
        m.remove(nameKey);
      } else if (name != null) {
        m[nameKey] = name.replaceAll(_eoRe3, ' ').trim().length > 60
            ? name.replaceAll(_eoRe3, ' ').trim().substring(0, 60)
            : name.replaceAll(_eoRe3, ' ').trim();
      }
    }
    final double? group = _overrideNum(m['group']);
    if (m.containsKey('group') &&
        (group == null ||
            group != group.roundToDouble() ||
            group < 1 ||
            group > 18)) {
      m.remove('group');
    }
    final double? period = _overrideNum(m['period']);
    if (m.containsKey('period') &&
        (period == null ||
            period != period.roundToDouble() ||
            period < 1 ||
            period > 7)) {
      m.remove('period');
    }
    // eo: সব field বাদ গেলে ফাঁকা override রাখা নয় —
    // containsKey দেখে 'edited' ধরে Cl-এর ভর 35.450
    // দেখাত, যদিও কিছুই edit হয়নি।
    if (m.isNotEmpty) clean[z] = m;
  });
  int rowOf(_El raw, {required bool home}) {
    if (raw.cat == 'lanthanide') return 9;
    if (raw.cat == 'actinide') return 10;
    if (home) return raw.period;
    return _overrideNum(clean[raw.z]?['period'])?.toInt() ?? raw.period;
  }

  String posOf(_El raw, {required bool home}) {
    final int group = home
        ? raw.group
        : (_overrideNum(clean[raw.z]?['group'])?.toInt() ?? raw.group);
    return '${rowOf(raw, home: home)}-$group';
  }

  bool changed = true;
  while (changed) {
    changed = false;
    final Map<String, List<_El>> byPos = <String, List<_El>>{};
    for (final _El raw in _elements) {
      byPos.putIfAbsent(posOf(raw, home: false), () => <_El>[]).add(raw);
    }
    for (final List<_El> dup in byPos.values) {
      if (dup.length < 2) continue;
      // নিজের জায়গার মৌলই থাকবে; না থাকলে (দুটোই সরানো)
      // প্রথমটা থাকবে, বাকিরা নিজের জায়গায় ফিরবে।
      final _El keeper = dup.firstWhere(
          (_El raw) => posOf(raw, home: false) == posOf(raw, home: true),
          orElse: () => dup.first);
      for (final _El raw in dup) {
        if (raw.z == keeper.z) continue;
        final Map<String, dynamic>? m = clean[raw.z];
        if (m == null) continue;
        final bool hadGroup = m.remove('group') != null;
        final bool hadPeriod = m.remove('period') != null;
        if (hadGroup || hadPeriod) changed = true;
      }
    }
  }
  // ff: collision-এ সব field গেলে খালি map বাদ।
  clean.removeWhere((int z, Map<String, dynamic> m) => m.isEmpty);
  return clean;
}

/// পুরো পর্যায় সারণী landscape A4 PDF (akter,
/// ২০২৬-১২-২৫): Candy Bright রঙ, square cell,
/// পারমাণবিক সংখ্যা ওপর-বাঁ, round ভর ওপর-ডান, প্রতীক
/// মাঝখানে, legendসহ; author override প্রতিফলিত হয়।
/// Offline তৈরি হয় — কোনো network লাগে না।
Future<List<int>> buildPeriodicTablePdfBytes(
    Map<int, Map<String, dynamic>> overrides) async {
  // Screen-এর একই পরিষ্কার নিয়ম — collision/range-ভুল
  // override-এ PDF থেকেও কোনো মৌল হারাবে না।
  final Map<int, Map<String, dynamic>> cleanOverrides =
      _cleanPeriodicOverrides(overrides);
  _El eff(_El e) => _applyPeriodicOverride(e, cleanOverrides);

  final Map<String, _El> byPos = <String, _El>{
    for (final _El raw in _elements)
      '${raw.cat == 'lanthanide' ? 9 : raw.cat == 'actinide' ? 10 : eff(raw).period}-${eff(raw).group}':
          eff(raw),
  };
  PdfColor pdfColor(Color c) => PdfColor.fromInt(c.toARGB32());
  const double cell = 42;
  pw.Widget cellWidget(_El? e, String placeholder) {
    if (e == null) {
      return pw.Container(
        width: cell,
        height: cell,
        margin: const pw.EdgeInsets.all(1),
        alignment: pw.Alignment.center,
        child: placeholder.isEmpty
            ? null
            : pw.Text(placeholder,
                style:
                    pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
      );
    }
    // দুই কোণার সংখ্যা PDF-এও হুবহু এক font size (akter,
    // ২০২৬-১২-২৬): লম্বা decimal ভরে দুটোই একসঙ্গে ছোট।
    final String pdfMassLabel = periodicCellMassLabel(e.sym, e.mass,
        edited: cleanOverrides[e.z]?.containsKey('mass') ?? false);
    final pw.TextStyle corner = pw.TextStyle(
        fontSize: periodicPdfCornerFontSize(
            zLabel: '${e.z}', massLabel: pdfMassLabel),
        fontWeight: pw.FontWeight.bold);
    return pw.Container(
      width: cell,
      height: cell,
      margin: const pw.EdgeInsets.all(1),
      decoration: pw.BoxDecoration(
        color: pdfColor(_catColors[e.cat]!),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(2)),
      ),
      child: pw.Stack(children: <pw.Widget>[
        pw.Positioned(top: 2, left: 3, child: pw.Text('${e.z}', style: corner)),
        pw.Positioned(
            top: 2, right: 3, child: pw.Text(pdfMassLabel, style: corner)),
        pw.Center(
            child: pw.Text(e.sym,
                style: pw.TextStyle(
                    fontSize: 15, fontWeight: pw.FontWeight.bold))),
        pw.Positioned(
            bottom: 2,
            left: 1,
            right: 1,
            child: pw.Text(e.en,
                textAlign: pw.TextAlign.center,
                maxLines: 1,
                style: const pw.TextStyle(fontSize: 5.5))),
      ]),
    );
  }

  final pw.Document doc = pw.Document(title: 'Periodic Table');
  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a4.landscape,
    margin: const pw.EdgeInsets.all(18),
    build: (pw.Context ctx) => pw.Stack(children: <pw.Widget>[
      pw.Positioned.fill(child: pw.Center(child: exameliaPdfWatermark())),
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: <pw.Widget>[
          pw.Text('Periodic Table',
              style:
                  pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          pw.Wrap(spacing: 5, runSpacing: 4, children: <pw.Widget>[
            for (final String cat in _catColors.keys)
              pw.Container(
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: pw.BoxDecoration(
                  color: pdfColor(_catColors[cat]!),
                  borderRadius:
                      const pw.BorderRadius.all(pw.Radius.circular(8)),
                ),
                child: pw.Text(_catNames(cat).$1,
                    style: pw.TextStyle(
                        fontSize: 8, fontWeight: pw.FontWeight.bold)),
              ),
          ]),
          pw.SizedBox(height: 8),
          for (final int row in <int>[1, 2, 3, 4, 5, 6, 7, 9, 10])
            pw.Row(children: <pw.Widget>[
              for (int g = 1; g <= 18; g++)
                cellWidget(
                    byPos['$row-$g'],
                    (row == 6 && g == 3)
                        ? '57-71'
                        : (row == 7 && g == 3)
                            ? '89-103'
                            : ''),
            ]),
        ],
      ),
    ]),
  ));
  return doc.save();
}

// ইলেকট্রন বিন্যাস (item 6): Aufbau (Madelung) ক্রমে হিসাব,
// তার ওপর প্রকৃত ground-state ব্যতিক্রমগুলো। Noble-gas
// shorthand, superscript সংখ্যা: Fe = [Ar] 3d⁶ 4s²।
// Subshell সাজানো হয় প্রধান শক্তিস্তর (n) অনুযায়ী।
const List<String> _aufbauOrder = <String>[
  '1s',
  '2s',
  '2p',
  '3s',
  '3p',
  '4s',
  '3d',
  '4p',
  '5s',
  '4d',
  '5p',
  '6s',
  '4f',
  '5d',
  '6p',
  '7s',
  '5f',
  '6d',
  '7p',
];
const Map<String, int> _subshellCap = <String, int>{
  's': 2,
  'p': 6,
  'd': 10,
  'f': 14,
};
// (core symbol, core Z) — নিজের চেয়ে ছোট শেষ noble gas।
const List<(String, int)> _nobleCores = <(String, int)>[
  ('He', 2),
  ('Ne', 10),
  ('Ar', 18),
  ('Kr', 36),
  ('Xe', 54),
  ('Rn', 86),
];
// Madelung-এর বাইরে প্রকৃত ground state (core-এর পরের অংশটুকু
// পুরোটা): Cr, Cu, Nb, Mo, Ru, Rh, Pd, Ag, La, Ce, Gd, Pt, Au,
// Ac, Th, Pa, U, Np, Cm, Lr। Ds/Rg পরিমাপ হয়নি — প্রচলিত
// textbook predicted রূপ (Pt/Au-এর অনুরূপ 7s¹)।
const Map<int, Map<String, int>> _configExceptions = <int, Map<String, int>>{
  24: <String, int>{'3d': 5, '4s': 1}, // Cr
  29: <String, int>{'3d': 10, '4s': 1}, // Cu
  41: <String, int>{'4d': 4, '5s': 1}, // Nb
  42: <String, int>{'4d': 5, '5s': 1}, // Mo
  44: <String, int>{'4d': 7, '5s': 1}, // Ru
  45: <String, int>{'4d': 8, '5s': 1}, // Rh
  46: <String, int>{'4d': 10}, // Pd (5s খালি)
  47: <String, int>{'4d': 10, '5s': 1}, // Ag
  57: <String, int>{'5d': 1, '6s': 2}, // La
  58: <String, int>{'4f': 1, '5d': 1, '6s': 2}, // Ce
  64: <String, int>{'4f': 7, '5d': 1, '6s': 2}, // Gd
  78: <String, int>{'4f': 14, '5d': 9, '6s': 1}, // Pt
  79: <String, int>{'4f': 14, '5d': 10, '6s': 1}, // Au
  89: <String, int>{'6d': 1, '7s': 2}, // Ac
  90: <String, int>{'6d': 2, '7s': 2}, // Th
  91: <String, int>{'5f': 2, '6d': 1, '7s': 2}, // Pa
  92: <String, int>{'5f': 3, '6d': 1, '7s': 2}, // U
  93: <String, int>{'5f': 4, '6d': 1, '7s': 2}, // Np
  96: <String, int>{'5f': 7, '6d': 1, '7s': 2}, // Cm
  103: <String, int>{'5f': 14, '7s': 2, '7p': 1}, // Lr
  110: <String, int>{'5f': 14, '6d': 9, '7s': 1}, // Ds (predicted)
  111: <String, int>{'5f': 14, '6d': 10, '7s': 1}, // Rg (predicted)
};

String _superscript(int n) {
  const String digits = '⁰¹²³⁴⁵⁶⁷⁸⁹';
  return '$n'.split('').map((String d) => digits[int.parse(d)]).join();
}

/// মৌলের ইলেকট্রন বিন্যাস, noble-gas shorthand + superscript:
/// 1 → '1s¹', 26 → '[Ar] 3d⁶ 4s²', 46 → '[Kr] 4d¹⁰'।
/// সব ১১৮টির electron যোগফল = পারমাণবিক সংখ্যা (test-এ যাচাই)।
String electronConfiguration(int z) {
  // eo: সীমার বাইরের z-এ ভুল/অর্ধেক বিন্যাস নয় — ফাঁকা।
  if (z < 1 || z > 118) return '';
  (String, int)? core;
  for (final (String, int) c in _nobleCores) {
    if (c.$2 < z) core = c;
  }
  final int coreZ = core?.$2 ?? 0;
  Map<String, int> valence;
  final Map<String, int>? exception = _configExceptions[z];
  if (exception != null) {
    valence = Map<String, int>.of(exception);
  } else {
    // Core পর্যন্ত ভরা subshell বাদ দিয়ে বাকিটা Aufbau ক্রমে।
    valence = <String, int>{};
    int remaining = z;
    for (final String sub in _aufbauOrder) {
      if (remaining <= 0) break;
      final int cap = _subshellCap[sub[1]]!;
      final int take = remaining < cap ? remaining : cap;
      if (remaining > z - coreZ) {
        // এই subshell পুরোপুরি core-এর ভেতরে।
        remaining -= take;
        continue;
      }
      valence[sub] = take;
      remaining -= take;
    }
  }
  const Map<String, int> lOrder = <String, int>{
    's': 0,
    'p': 1,
    'd': 2,
    'f': 3,
  };
  final List<String> subs = valence.keys.toList()
    ..sort((String a, String b) {
      final int byN = int.parse(a[0]).compareTo(int.parse(b[0]));
      return byN != 0 ? byN : lOrder[a[1]]!.compareTo(lOrder[b[1]]!);
    });
  final String body =
      subs.map((String s) => '$s${_superscript(valence[s]!)}').join(' ');
  return core == null ? body : '[${core.$1}] $body';
}

bool isChemistrySubject(String subject) =>
    subject.contains('রসায়ন') ||
    // eo: 'Scheme'/'Alchemy'-তে 'chem' থাকলেই রসায়ন নয়।
    _eoRe2.hasMatch(subject);

// Candy Bright (akter preview 4 confirm): pastel candy, dark ink text.
const Map<String, Color> _catColors = <String, Color>{
  'alkali': Color(0xFFFF8FAB),
  'alkaline': Color(0xFFFFB26B),
  'transition': Color(0xFFFFD93D),
  'post': Color(0xFF8CE99A),
  'metalloid': Color(0xFF63E6BE),
  'nonmetal': Color(0xFF74C0FC),
  'halogen': Color(0xFFB197FC),
  'noble': Color(0xFFDA77F2),
  'lanthanide': Color(0xFFFAA2C1),
  'actinide': Color(0xFFFFA8A8),
};
const Color _candyInk = Color(0xFF2B2D42);

/// Category নাম দুই ভাষাতেই: legend box-এ ওপরে English,
/// নিচে বাংলা (akter, ২০২৬-১২-২৪) — app-এর ভাষা যাই হোক।
(String, String) _catNames(String cat) => switch (cat) {
      'alkali' => ('Alkali metals', 'ক্ষার ধাতু'),
      'alkaline' => ('Alkaline earth metals', 'মৃৎক্ষার ধাতু'),
      'transition' => ('Transition metals', 'অবস্থান্তর ধাতু'),
      'post' => ('Post-transition metals', 'অবস্থান্তর-পরবর্তী ধাতু'),
      'metalloid' => ('Metalloids', 'অপধাতু'),
      'nonmetal' => ('Non-metals', 'অধাতু'),
      'halogen' => ('Halogens', 'হ্যালোজেন'),
      'noble' => ('Noble gases', 'নিষ্ক্রিয় গ্যাস'),
      'lanthanide' => ('Lanthanides', 'ল্যান্থানাইড'),
      _ => ('Actinides', 'অ্যাক্টিনাইড'),
    };

String _catLabel(String cat) => isEn ? _catNames(cat).$1 : _catNames(cat).$2;

/// Home menu-র নিচে + রসায়ন সূত্রের ভেতরে সুন্দর entry card।
class PeriodicTableCard extends StatelessWidget {
  const PeriodicTableCard({super.key});

  @override
  Widget build(BuildContext context) {
    const List<String> mini = <String>['H', 'He', 'Li', 'C', 'O', 'Fe', 'Au'];
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => const PeriodicTableScreen())),
        child: Ink(
          decoration: BoxDecoration(
            // cz: alpha gradient-এর বদলে solid tint — scroll-এ
            // পেছনের dot layer-এর সাথে blend লাগে না।
            color: modeColor(const Color(0xFFF3EAD2), const Color(0xFF14302B)),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: kBorder),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(tr('পর্যায় সারণী', 'Periodic Table'),
                          style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w900,
                              color: kInk)),
                      const SizedBox(height: 3),
                      Text(
                          tr('১১৮টি মৌল · রঙিন সারণী, search ও বিস্তারিত',
                              '118 elements · colourful table, search & details'),
                          style: TextStyle(fontSize: 13, color: kMuted)),
                      const SizedBox(height: 9),
                      Wrap(
                        spacing: 5,
                        children: <Widget>[
                          for (int i = 0; i < mini.length; i++)
                            Container(
                              width: 34,
                              height: 34,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: _catColors.values
                                    .elementAt(i % _catColors.length)
                                    .withValues(alpha: 0.95),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(mini[i],
                                  style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w900,
                                      color: _candyInk)),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: kMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class PeriodicTableScreen extends StatefulWidget {
  const PeriodicTableScreen({super.key});
  @override
  State<PeriodicTableScreen> createState() => _PeriodicTableScreenState();
}

class _PeriodicTableScreenState extends State<PeriodicTableScreen> {
  String _q = '';
  final TextEditingController _searchCtl = TextEditingController();
  Timer? _searchTimer;
  AnimationController? _centreAnim;
  // eg audit: একই centre controller দুবার dispose নয় —
  // আগেরটা বদলানো/screen dispose-এর পরেও তার
  // whenComplete আবার dispose ডাকত।
  final Expando<bool> _centreAnimDisposed = Expando<bool>();

  void _disposeCentreAnim(AnimationController? anim) {
    if (anim == null || _centreAnimDisposed[anim] == true) return;
    _centreAnimDisposed[anim] = true;
    anim.dispose();
  }

  String? _cat;
  // null = পুরো সারণী screen-এ fit (সব মৌল একসঙ্গে দেখা
  // যায়); zoom বাটনে manual আকার (akter, ২০২৬-১২-২৪)।
  double? _cellManual;
  double _cell = 56;
  bool _landscape = false;
  final ScrollController _legendScroll = ScrollController();
  // Tap/selected মৌল screen-এর মাঝখানে আনা (akter,
  // ২০২৬-১২-২৫): mobile InteractiveViewer transform,
  // web দুই ScrollController।
  final TransformationController _viewCtl = TransformationController();
  final ScrollController _webVScroll = ScrollController();
  final ScrollController _webHScroll = ScrollController();
  final GlobalKey _tableAreaKey = GlobalKey();
  // Perf: table widget cache — legend/search ছাড়া অন্য
  // rebuild-এ 118 cell আবার বানানো হয় না।
  Widget? _cachedTable;
  String _cachedTableSig = '';

  // পরিচালনা edit mode (akter, ২০২৬-১২-২৫): default বন্ধ,
  // screen সাধারণ user-এর মতোই। উপরের একটাই management
  // icon (শুধু author দেখে) চাপলে edit চালু হয়; তখনই
  // মৌলে tap করে ভর/নাম/group/period বদলানো যায়। প্রতি
  // মৌলের পাশে আলাদা pencil নয় — অন্য screen-এর একই নিয়ম।
  bool _editMode = false;
  Map<int, Map<String, dynamic>> _overrides = <int, Map<String, dynamic>>{};

  @override
  void initState() {
    super.initState();
    unawaited(_loadOverrides());
  }

  Future<void> _loadOverrides() async {
    // eh: load fail হলে unhandled async error নয় —
    // built-in সারণীই থাকবে, app চলবে।
    try {
      final Map<int, Map<String, dynamic>> loaded =
          await AuthController.instance.loadPeriodicOverrides();
      if (!mounted || loaded.isEmpty) return;
      // Collision/range/type পরিষ্কার একই shared নিয়মে
      // (PDF-ও তাই) — কোনো মৌল সারণী থেকে হারাবে না।
      final Map<int, Map<String, dynamic>> clean =
          _cleanPeriodicOverrides(loaded);
      setState(() {
        // ff: load দেরিতে ফিরলে সদ্য করা স্থানীয় edit
        // হারাবে না — স্থানীয়টাই জিতবে।
        _overrides = <int, Map<String, dynamic>>{...clean, ..._overrides};
      });
    } catch (_) {
      // Built-in data-ই যথেষ্ট; override পরে আবার আসবে।
    }
  }

  /// Override বসানো মৌল (না থাকলে built-in-ই)।
  _El _eff(_El e) => _applyPeriodicOverride(e, _overrides);

  // fj audit: শুধু ভর edit হলেই decimal label; নাম edit-এ নয়।
  bool _isEdited(_El e) => _overrides[e.z]?.containsKey('mass') ?? false;

  Future<void> _editElement(_El raw) async {
    final _El e = _eff(raw);
    // Edit field-এ হুবহু ভর: _massLabel display-তে ≥100
    // ভর ১ decimal করে (Ru 101.07→101.1) — সেটা prefill
    // হলে নাম বদলে সেভ করলেও ভর বদলে যেত।
    final TextEditingController massCtl = TextEditingController(
        text: periodicCellMassLabel(e.sym, e.mass, edited: true));
    final TextEditingController enCtl = TextEditingController(text: e.en);
    final TextEditingController bnCtl = TextEditingController(text: e.bn);
    final TextEditingController groupCtl =
        TextEditingController(text: '${e.group}');
    final TextEditingController periodCtl =
        TextEditingController(text: '${e.period}');
    final bool? go = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text(
            tr('পরিচালনা: ${e.sym} edit করো', 'Management: edit ${e.sym}')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(
                controller: massCtl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                    labelText:
                        tr('পারমাণবিক ভর (decimal)', 'Atomic mass (decimal)')),
              ),
              TextField(
                controller: enCtl,
                decoration: InputDecoration(
                    labelText: tr('English নাম', 'English name')),
              ),
              TextField(
                controller: bnCtl,
                decoration:
                    InputDecoration(labelText: tr('বাংলা নাম', 'Bangla name')),
              ),
              TextField(
                controller: groupCtl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                    labelText: e.isFBlock
                        ? tr('কলাম (display)', 'Column (display)')
                        : tr('গ্রুপ', 'Group')),
              ),
              TextField(
                controller: periodCtl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: tr('পর্যায়', 'Period')),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(tr('বাদ দাও', 'Cancel'))),
          ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(tr('সেভ করো', 'Save'))),
        ],
      ),
    );
    // Dialog বন্ধ — লেখা নিয়ে controllerগুলো dispose
    // (আগে প্রতি edit-এ ৫টা controller leak হতো)।
    final String massText = massCtl.text;
    final String enText = enCtl.text;
    final String bnText = bnCtl.text;
    final String groupText = groupCtl.text;
    final String periodText = periodCtl.text;
    massCtl.dispose();
    enCtl.dispose();
    bnCtl.dispose();
    groupCtl.dispose();
    periodCtl.dispose();
    if (go != true || !mounted) return;
    // eo: বাংলা অঙ্কে লিখলেও (৫৫.৮৫) সেভ হবে — আগে
    // tryParse fail করে ভুল বার্তা দিত।
    String asciiNum(String t) => t.replaceAllMapped(
        _eoRe1, (Match m) => '${'০১২৩৪৫৬৭৮৯'.indexOf(m.group(0)!)}');
    final double? mass =
        double.tryParse(asciiNum(massText.trim()).replaceAll(',', '.'));
    // ef: NaN/Infinity পেরিয়ে যেত (NaN <= 0 false)।
    if (mass == null || !mass.isFinite || mass <= 0 || mass > 1000) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('পারমাণবিক ভর ঠিক করে লেখো (যেমন 55.85)',
              'Enter a valid atomic mass (e.g. 55.85)'))));
      return;
    }
    // ef: group/period range validation — ভুল মানে মৌল
    // সারণীর বাইরে হারিয়ে যেত।
    final int? group = int.tryParse(asciiNum(groupText.trim()));
    final int? period = int.tryParse(asciiNum(periodText.trim()));
    if (group == null ||
        group < 1 ||
        group > 18 ||
        period == null ||
        period < 1 ||
        period > 7) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('গ্রুপ ১–১৮ আর পর্যায় ১–৭-এর মধ্যে লেখো',
              'Group must be 1-18 and period 1-7'))));
      return;
    }
    // eh: ফাঁকা নাম সেভ নয় (আগে ফাঁকা সেভ হয়ে পুরনো
    // নামই দেখাত, বিভ্রান্তি)।
    if (enText.trim().isEmpty || bnText.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('English ও বাংলা নাম দুটোই লেখো',
              'Enter both the English and Bangla names'))));
      return;
    }
    // eh override collision: অন্য মৌলের জায়গায় বসালে
    // সেটা সারণী থেকে হারাত — সেভের আগেই আটকাও।
    final int targetRow = e.cat == 'lanthanide'
        ? 9
        : e.cat == 'actinide'
            ? 10
            : period;
    for (final _El otherRaw in _elements) {
      if (otherRaw.z == e.z) continue;
      final _El other = _eff(otherRaw);
      final int otherRow = otherRaw.cat == 'lanthanide'
          ? 9
          : otherRaw.cat == 'actinide'
              ? 10
              : other.period;
      if (otherRow == targetRow && other.group == group) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(tr(
                'ওই জায়গায় ${other.sym} আছে — অন্য group/period দাও',
                '${other.sym} is already there — choose another group/period'))));
        return;
      }
    }
    final Map<String, dynamic> fields = <String, dynamic>{
      'mass': mass,
      'en': enText.trim(),
      'bn': bnText.trim(),
      'group': group,
      'period': period,
    };
    try {
      // Server override pack-এ উঠলেই সফল — সব user পাবে।
      await AuthController.instance.savePeriodicOverride(e.z, fields);
      if (!mounted) return;
      setState(() {
        _overrides = <int, Map<String, dynamic>>{
          ..._overrides,
          e.z: <String, dynamic>{...?_overrides[e.z], ...fields},
        };
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('${e.sym} সেভ হয়েছে ✓ — সবাই নতুনটাই দেখবে',
              '${e.sym} saved ✓ — everyone will see the update'))));
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr(
              'সেভ হয়নি — internet/session দেখে আবার চেষ্টা করো। (${err is StateError ? err.message : err.runtimeType})',
              'Save failed — check internet/session and retry. (${err is StateError ? err.message : err.runtimeType})'))));
    }
  }

  bool _pdfBusy = false;

  /// সারণী PDF download (সব user, offline): ব্যর্থ হলে
  /// codeসহ বার্তা — কখনো চুপচাপ নয়।
  Future<void> _downloadPdf() async {
    if (_pdfBusy) return;
    setState(() => _pdfBusy = true);
    try {
      final List<int> bytes = await buildPeriodicTablePdfBytes(_overrides);
      if (!mounted) return;
      await savePdfBytes(context,
          bytes: Uint8List.fromList(bytes),
          filename: 'examelia-periodic-table.pdf');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr(
              'PDF download হয়নি — আবার চেষ্টা করো। (PT-DL-${e.runtimeType})',
              'PDF download failed — retry. (PT-DL-${e.runtimeType})'))));
    } finally {
      if (mounted) setState(() => _pdfBusy = false);
    }
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    // ed: চলমান centre-animation থামাও — নাহলে dispose-এর
    // পরেও listener disposed _viewCtl-এ লিখত (crash)।
    _disposeCentreAnim(_centreAnim);
    _centreAnim = null;
    _searchCtl.dispose();
    _legendScroll.dispose();
    _viewCtl.dispose();
    _webVScroll.dispose();
    _webHScroll.dispose();
    // Screen ছাড়লেই orientation আগের মতো সবদিকে।
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }

  Future<void> _toggleRotate() async {
    _landscape = !_landscape;
    await SystemChrome.setPreferredOrientations(_landscape
        ? <DeviceOrientation>[
            DeviceOrientation.landscapeLeft,
            DeviceOrientation.landscapeRight,
          ]
        : <DeviceOrientation>[DeviceOrientation.portraitUp]);
    if (!mounted) {
      // Rotate শেষ হওয়ার আগেই screen ছাড়লে dispose-এর
      // reset-এর পরেও landscape লেগে থাকত — আবার reset।
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
      return;
    }
    setState(() {});
  }

  String get _qLower => _q.toLowerCase();

  /// Legend select/deselect (akter, ২০২৬-১২-২৫): selected
  /// category-তে আবার tap = deselect (সব মৌল full colour);
  /// অন্য category-তে tap = switch। বাইরে tap-এ deselect
  /// নয় — শুধু selected-এ আবার tap (akter override)।
  void _toggleCat(String cat) {
    setState(() => _cat = _cat == cat ? null : cat);
    if (_cat != null) {
      // Selected category পাশে পড়ে থাকলে মাঝখানে আনো।
      for (final _El raw in _elements) {
        if (raw.cat == cat) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _centreOn(raw));
          break;
        }
      }
    }
  }

  /// মৌলের cell screen-এর মাঝখানে smooth pan করে আনো।
  void _centreOn(_El raw) {
    final _El e = _eff(raw);
    final int row = raw.cat == 'lanthanide'
        ? 9
        : raw.cat == 'actinide'
            ? 10
            : e.period;
    const List<int> rows = <int>[1, 2, 3, 4, 5, 6, 7, 9, 10];
    final int rowIdx = rows.indexOf(row);
    if (rowIdx < 0) return;
    final double cx = 12 + (e.group - 1) * _cell + _cell / 2;
    final double cy = 12 + rowIdx * _cell + _cell / 2;
    final RenderBox? box =
        _tableAreaKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final Size view = box.size;
    if (kIsWeb) {
      if (_webHScroll.hasClients) {
        _webHScroll.animateTo(
            (cx - view.width / 2)
                .clamp(0.0, _webHScroll.position.maxScrollExtent),
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOut);
      }
      if (_webVScroll.hasClients) {
        _webVScroll.animateTo(
            (cy - view.height / 2)
                .clamp(0.0, _webVScroll.position.maxScrollExtent),
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOut);
      }
      return;
    }
    final double scale = _viewCtl.value.getMaxScaleOnAxis();
    final Matrix4 target = Matrix4.identity()
      ..translateByDouble(
          view.width / 2 - cx * scale, view.height / 2 - cy * scale, 0, 1)
      ..scaleByDouble(scale, scale, scale, 1);
    // ed: আগের animation চললে থামাও — দ্রুত পরপর tap-এ
    // দুটো animation একই _viewCtl নিয়ে টানাটানি করত।
    _disposeCentreAnim(_centreAnim);
    final AnimationController anim = AnimationController(
        vsync: Navigator.of(context).overlay!,
        duration: const Duration(milliseconds: 350));
    _centreAnim = anim;
    final Animation<Matrix4> tween =
        Matrix4Tween(begin: _viewCtl.value, end: target)
            .animate(CurvedAnimation(parent: anim, curve: Curves.easeOut));
    tween.addListener(() {
      if (mounted && identical(_centreAnim, anim)) {
        _viewCtl.value = tween.value;
      }
    });
    anim.forward().whenComplete(() {
      if (identical(_centreAnim, anim)) _centreAnim = null;
      _disposeCentreAnim(anim);
    });
  }

  bool _match(_El e, String q) {
    if (_cat != null && e.cat != _cat) return false;
    if (q.isEmpty) return true;
    // eh: বাংলা সংখ্যায় খোঁজা (২৬) — আগে মিলত না।
    String asciiDigits(String t) => t.replaceAllMapped(
        _eoRe1, (Match m) => '${'০১২৩৪৫৬৭৮৯'.indexOf(m.group(0)!)}');
    final String qq = asciiDigits(q);
    // eo: ১-২ অক্ষরের খোঁজে English নামের ভেতরে মিল
    // ('fe' → Fermium/Life জাতীয়) নয় — প্রতীক/সংখ্যা/
    // বাংলা নামেই মিলবে, লম্বা খোঁজে নামের অংশও চলবে।
    return e.sym.toLowerCase() == qq ||
        (qq.length >= 3 && e.en.toLowerCase().contains(qq)) ||
        e.bn.contains(_q) ||
        asciiDigits(e.bn).contains(qq) ||
        '${e.z}' == qq;
  }

  /// মৌলের বিস্তারিত (item 7): bottom sheet নয়, মাঝখানে
  /// popup card — card-এর রঙ ওই মৌলের category-র Candy
  /// Bright রঙের tint→রঙ gradient, লেখা গাঢ় ink-এ, তাই
  /// White/Dark/AMOLED সব mode-এই পড়া যায়। বাইরে tap বা
  /// ✕ বাটনে বন্ধ; ছোট phone-এ card-এর ভেতরে scroll হয়।
  void _detail(_El raw) {
    final _El e = _eff(raw);
    final Color c = _catColors[e.cat]!;
    final (String, String) cat = _catNames(e.cat);
    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext ctx) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        child: Container(
          key: const ValueKey<String>('periodic-element-detail-card'),
          constraints: BoxConstraints(
            maxWidth: 420,
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.88,
          ),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[
                Color.lerp(c, Colors.white, 0.55)!,
                c,
              ],
            ),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(
                color: _candyInk.withValues(alpha: 0.18), width: 1.2),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 12, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Container(
                      width: 84,
                      height: 84,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.38),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color: _candyInk.withValues(alpha: 0.16)),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text(e.sym,
                              maxLines: 1,
                              softWrap: false,
                              style: const TextStyle(
                                  fontSize: 40,
                                  fontWeight: FontWeight.w900,
                                  color: _candyInk)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(e.en,
                                style: const TextStyle(
                                    fontSize: 24,
                                    height: 1.1,
                                    fontWeight: FontWeight.w900,
                                    color: _candyInk)),
                            const SizedBox(height: 2),
                            Text(e.bn,
                                style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                    color: _candyInk.withValues(alpha: 0.82))),
                            const SizedBox(height: 5),
                            Text('${cat.$1} · ${cat.$2}',
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: _candyInk.withValues(alpha: 0.75))),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: tr('বন্ধ করো', 'Close'),
                      icon: const Icon(Icons.close, color: _candyInk),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const SizedBox(height: 14),
                      Divider(
                          height: 1, color: _candyInk.withValues(alpha: 0.18)),
                      const SizedBox(height: 8),
                      _row(
                          tr('পারমাণবিক সংখ্যা', 'Atomic number'), numStr(e.z)),
                      _row(tr('পারমাণবিক ভর', 'Atomic mass'),
                          _massLabel(e.mass)),
                      // ef: f-block-এ display column-কে group
                      // বলে দেখানো নয়।
                      if (!e.isFBlock)
                        _row(tr('গ্রুপ', 'Group'), numStr(e.group)),
                      _row(tr('পর্যায়', 'Period'), numStr(e.period)),
                      _configRow(e),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: <Widget>[
          Expanded(
              child: Text(k,
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: _candyInk.withValues(alpha: 0.78)))),
          const SizedBox(width: 12),
          // eo: লম্বা মানে row overflow নয়।
          Flexible(
            child: Text(v,
                textAlign: TextAlign.end,
                style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: _candyInk)),
          ),
        ]),
      );

  /// ইলেকট্রন বিন্যাস: সাদা-আভা box-এ label ওপরে,
  /// superscript সহ বড় bold বিন্যাস নিচে; লম্বা বিন্যাস
  /// (Og পর্যন্ত) wrap হয়, overflow নয়।
  Widget _configRow(_El e) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.38),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _candyInk.withValues(alpha: 0.14)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(tr('ইলেকট্রন বিন্যাস', 'Electron configuration'),
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: _candyInk.withValues(alpha: 0.78))),
              const SizedBox(height: 3),
              Text(electronConfiguration(e.z),
                  style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: _candyInk)),
            ],
          ),
        ),
      );

  /// ভর সংখ্যা cell-এ বসার মতো precision-এ: ছোট ভরে
  /// 3 decimal পর্যন্ত (1.008, 55.845; শেষের শূন্য বাদ),
  /// বড় ভরে (≥100) 1 decimal, পূর্ণসংখ্যা ভর যেমন আছে
  /// তেমনই (98, 294) — মান _El.mass থেকেই, বানানো নয়।
  static String _massLabel(double mass) {
    if (!mass.isFinite || mass <= 0) return '—';
    if (mass == mass.roundToDouble()) return '${mass.toInt()}';
    if (mass >= 100) {
      final String s = mass.toStringAsFixed(1);
      return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
    }
    String s = mass.toStringAsFixed(3);
    while (s.endsWith('0')) {
      s = s.substring(0, s.length - 1);
    }
    if (s.endsWith('.')) s = s.substring(0, s.length - 1);
    return s;
  }

  /// Cell-এ round figure ভর (akter, ২০২৬-১২-২৫): SSC
  /// রসায়ন বইয়ের সারণীর মতো নিকটতম পূর্ণসংখ্যা (H=1,
  /// Fe=56, Pb=207); Cl=35.5 ও Cu=63.5 বইয়ের মতো .5
  /// থাকবে। পূর্ণ decimal ভর detail popup ও element
  /// list-এ আগের মতোই (_massLabel)।
  String _cellMassLabel(_El e) =>
      periodicCellMassLabel(e.sym, e.mass, edited: _isEdited(e));

  Widget _cellWidget(_El raw, String q) {
    final _El e = _eff(raw);
    final bool ok = _match(e, q);
    final Color c = _catColors[e.cat]!;
    // Cell (akter, ২০২৬-১২-২৫): পারমাণবিক সংখ্যা ওপর-বাঁ
    // কোণে, ভর সংখ্যা ওপর-ডান কোণে, প্রতীক মাঝখানে।
    // Fit-to-screen-এ cell খুব ছোট — FittedBox(scaleDown)
    // দিয়ে লেখা নিজে ছোট হয়ে বসে, overflow হয় না;
    // pinch zoom-এ পুরো সারণী বড় হলে পড়া যায়।
    // Web/wide-এ Stack-এর absolute অবস্থানে সংখ্যা, প্রতীক আর
    // নাম গায়ে গায়ে লেগে যেত (akter, ২০২৬-১২-২৫) — এখন
    // Column: ওপরে দুই কোণে সংখ্যা (মাঝে ফাঁক), মাঝখানে
    // প্রতীক, নিচে নাম; প্রতিটির মাঝে নিশ্চিত gap, যেকোনো
    // cell মাপে (zoom out-সহ) লেখা ছোঁয় না।
    final double dim = ok ? 1 : 0.18;
    final double pad = (_cell * 0.07).clamp(2.0, 6.0);
    // দুই কোণার সংখ্যা হুবহু এক font size (akter,
    // ২০২৬-১২-২৬): লম্বা ভর (55.85) থাকলে দুটোই একসঙ্গে
    // ছোট হয়, একটা বড় একটা ছোট নয়। আলাদা FittedBox
    // থাকলে লম্বাটাই শুধু ছোট হয়ে যেত — তাই মাপ আগেই
    // হিসাব করে দুটোতেই একই style।
    final String massLabel = _cellMassLabel(e);
    final TextStyle cornerStyle = TextStyle(
        fontSize: periodicCornerFontSize(
          cell: _cell,
          pad: pad,
          zLabel: '${e.z}',
          massLabel: massLabel,
          textScaler: MediaQuery.textScalerOf(context),
        ),
        height: 1,
        fontWeight: FontWeight.w700,
        color: _candyInk.withValues(alpha: 0.8 * dim));
    // Perf: 118 cell-এ Opacity layer নয় — dim রঙ/লেখার
    // alpha দিয়েই (zoom/pan frame হালকা থাকে)।
    return Container(
      key: ValueKey<String>('periodic-cell-${e.z}'),
      width: _cell - 4,
      height: _cell - 4,
      margin: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.95 * dim),
        borderRadius: BorderRadius.circular(2),
      ),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        // eo web check: cell tap-এ detail-ই খুলবে (Fe-তেও) —
        // আগে শুধু centre হতো, detail list থেকেই আসত।
        onTap: _editMode ? () => _editElement(raw) : () => _detail(raw),
        child: Padding(
          padding: EdgeInsets.all(pad),
          child: Column(
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text('${e.z}',
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.clip,
                          style: cornerStyle),
                    ),
                  ),
                  SizedBox(width: pad),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Text(massLabel,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.clip,
                          style: cornerStyle),
                    ),
                  ),
                ],
              ),
              Expanded(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(e.sym,
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(
                            fontSize: (_cell * 0.30).clamp(9.0, 26.0),
                            height: 1.05,
                            fontWeight: FontWeight.w900,
                            color: _candyInk.withValues(alpha: dim))),
                  ),
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(e.en,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                        fontSize: (_cell * 0.14).clamp(5.5, 12.0),
                        height: 1,
                        color: _candyInk.withValues(alpha: dim))),
              ),
            ],
          ),
        ),
      ),
    );
  }

  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    // Override-এর group/period-ও cell-এর অবস্থানে
    // প্রতিফলিত হবে — একই _eff source list/detail/cell।
    final Map<String, _El> byPos = <String, _El>{
      for (final _El raw in _elements)
        '${raw.cat == 'lanthanide' ? 9 : raw.cat == 'actinide' ? 10 : _eff(raw).period}-${_eff(raw).group}':
            raw,
    };
    final String q = _qLower;
    // পুরো সারণী fit: ১৮ column × ৯ row screen-এর ভেতরে।
    // Landscape-এ search/legend লুকিয়ে থাকে বলে জায়গা বেশি।
    final Size size = MediaQuery.sizeOf(context);
    // ff: আসল orientation-ও ধরা — ফোন নিজে ঘোরালেও
    // search/legend লুকাবে, chrome হিসাব ঠিক থাকবে।
    // (বড় পর্দা/tablet landscape-এ search থাকবে — শুধু
    // ছোট উচ্চতার ফোন landscape-এ লুকাবে।)
    final bool landscape = _landscape ||
        (MediaQuery.orientationOf(context) == Orientation.landscape &&
            size.height < 500);
    // Legend এক লাইনেই (akter, ২০২৬-১২-২৫ override):
    // Wrap-এ জায়গা খেয়ে সারণী ছোট হতো — এখন এক row,
    // পাশে drag/wheel/swipe করে সব category পৌঁছানো যায়,
    // সারণীর জায়গা একটুও কমে না।
    final double legendH =
        (43 * MediaQuery.textScalerOf(context).scale(1)).clamp(43.0, 80.0);
    final double chromeH = landscape ? 56 : 56 + 66 + legendH + 46;
    final double fitCell = ((size.width - 24) / 18)
        .clamp(12.0, 96.0)
        .clamp(12.0, ((size.height - chromeH - 24) / 9).clamp(12.0, 96.0));
    // Cell একটু বড় (akter, ২০২৬-১২-২৫): web + mobile
    // দুটোতেই fit-এর চেয়ে ~30% বড়, বাকিটা pan/scroll;
    // zoom out বাটন/pinch-এ পুরো fit-এ ফেরা যায়।
    _cell = (_cellManual ?? (fitCell * 1.3).clamp(fitCell, 96.0))
        .clamp(fitCell, 96.0);
    // ef: শুধু overrides.length নয় — একই মৌল re-edit করলে
    // length একই থেকে stale table দেখাত। Content-ই signature।
    final List<int> ovKeys = _overrides.keys.toList()..sort();
    final String ovSig = ovKeys
        .map((int z) =>
            '$z:${_overrides[z]!.entries.map((MapEntry<String, dynamic> e) => '${e.key}=${e.value}').join(',')}')
        .join(';');
    // eg audit: theme/language/font বদলালে cached table-ও
    // বদলাবে — নাহলে পুরনো রঙ/লেখা/মাপ থেকে যেত।
    final String tableSig = '$_cell|$_cat|$q|$_editMode|$ovSig|'
        '${currentPalette.brightness}|${currentPalette.bg}|'
        '${currentPalette.ink}|$isEn|'
        '${MediaQuery.textScalerOf(context).scale(10)}';
    final Widget table = _cachedTableSig == tableSig && _cachedTable != null
        ? _cachedTable!
        : RepaintBoundary(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  for (final int row in <int>[1, 2, 3, 4, 5, 6, 7, 9, 10])
                    Row(
                      children: <Widget>[
                        for (int g = 1; g <= 18; g++)
                          if (byPos['$row-$g'] != null)
                            _cellWidget(byPos['$row-$g']!, q)
                          else if ((row == 6 && g == 3) || (row == 7 && g == 3))
                            Container(
                              width: _cell - 4,
                              height: _cell - 4,
                              margin: const EdgeInsets.all(2),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                // Category selected থাকলে placeholder-ও
                                // অন্য non-selected cell-এর মতো dim
                                // (akter, ২০২৬-১২-২৫)।
                                color: (row == 6
                                        ? _catColors['lanthanide']!
                                        : _catColors['actinide']!)
                                    .withValues(
                                        alpha: _cat == null ||
                                                _cat ==
                                                    (row == 6
                                                        ? 'lanthanide'
                                                        : 'actinide')
                                            ? 0.8
                                            : 0.14),
                                borderRadius: BorderRadius.circular(2),
                              ),
                              child: Text(row == 6 ? '57–71' : '89–103',
                                  style: TextStyle(
                                      fontSize: _cell * 0.2,
                                      fontWeight: FontWeight.w900,
                                      // eo: pastel cell-এ dark mode-এর
                                      // হালকা kInk পড়া যেত না।
                                      color: _candyInk)),
                            )
                          else
                            SizedBox(width: _cell, height: _cell),
                      ],
                    ),
                ],
              ),
            ),
          );
    _cachedTable = table;
    _cachedTableSig = tableSig;
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        title: Text(tr('পর্যায় সারণী', 'Periodic Table')),
        actions: <Widget>[
          fontSizeTopButton(),
          IconButton(
              tooltip: tr('সারণী PDF download করো', 'Download table PDF'),
              icon: const Icon(Icons.download_outlined),
              onPressed: _pdfBusy ? null : _downloadPdf),
          // পরিচালনা: উপরে একটাই icon, শুধু author; default
          // বন্ধ — সাধারণ user এই icon-ও দেখে না।
          AnimatedBuilder(
            animation: AuthController.instance,
            builder: (BuildContext context, Widget? child) =>
                AuthController.instance.isAuthor
                    ? IconButton(
                        tooltip: _editMode
                            ? tr('পরিচালনা: edit বন্ধ করো',
                                'Management: turn edit off')
                            : tr('পরিচালনা: edit চালু করো',
                                'Management: turn edit on'),
                        icon: Icon(
                          _editMode ? Icons.edit : Icons.edit_outlined,
                          color: _editMode ? kAmber : null,
                        ),
                        onPressed: () => setState(() => _editMode = !_editMode),
                      )
                    : const SizedBox.shrink(),
          ),
          // ff: সরু ফোনে title চেপে যাবে না — zoom/rotate
          // overflow menu-তে।
          PopupMenuButton<String>(
            tooltip: tr('আরো', 'More'),
            onSelected: (String v) {
              if (v == 'zoomOut') {
                setState(() {
                  final double next = _cell - 8;
                  if (next <= fitCell) {
                    _cellManual = fitCell;
                    _viewCtl.value = Matrix4.identity();
                    if (_webHScroll.hasClients) _webHScroll.jumpTo(0);
                    if (_webVScroll.hasClients) _webVScroll.jumpTo(0);
                  } else {
                    _cellManual = next;
                  }
                });
              } else if (v == 'zoomIn') {
                setState(
                    () => _cellManual = (_cell + 8).clamp(fitCell, 96.0));
              } else if (v == 'rotate') {
                _toggleRotate();
              }
            },
            itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: 'zoomOut',
                child: ListTile(
                  leading: const Icon(Icons.remove_circle_outline),
                  title: Text(tr('ছোট করো', 'Zoom out')),
                ),
              ),
              PopupMenuItem<String>(
                value: 'zoomIn',
                child: ListTile(
                  leading: const Icon(Icons.add_circle_outline),
                  title: Text(tr('বড় করো', 'Zoom in')),
                ),
              ),
              PopupMenuItem<String>(
                value: 'rotate',
                child: ListTile(
                  leading: Icon(_landscape
                      ? Icons.stay_current_portrait_outlined
                      : Icons.screen_rotation_outlined),
                  title: Text(_landscape
                      ? tr('Portrait করো', 'Back to portrait')
                      : tr('Landscape করো', 'Rotate to landscape')),
                ),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          if (!landscape)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
              child: TextField(
                // ff: controller — rotate করে ফিরলেও লেখা থাকে।
                controller: _searchCtl,
                onChanged: (String v) {
                  _searchTimer?.cancel();
                  _searchTimer = Timer(const Duration(milliseconds: 180), () {
                    if (mounted) setState(() => _q = v.trim());
                  });
                },
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: tr(
                      'খোঁজো: Fe, Iron, লোহা বা 26', 'Search: Fe, Iron or 26'),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16)),
                  isDense: true,
                ),
              ),
            ),
          if (!landscape)
            // Legend/category box: ওপরে English নাম, নিচে বাংলা
            // নাম একই box-এ; tap করলে ওই category highlight,
            // আবার tap করলে সব ফিরে আসে (আগের মতোই)।
            // এক লাইনের legend row: web-এ mouse drag +
            // wheel, mobile-এ swipe — সব category পৌঁছানো
            // যায়; deselect শুধু selected category-তে আবার
            // tap করলেই — বাইরে tap-এ নয়।
            SizedBox(
              // ff: বড় textScaler-এ legend overflow নয়।
              height: (60 * MediaQuery.textScalerOf(context).scale(1))
                  .clamp(60.0, 110.0),
              child: Listener(
                onPointerSignal: (PointerSignalEvent e) {
                  if (e is PointerScrollEvent && _legendScroll.hasClients) {
                    final double next = (_legendScroll.offset +
                            e.scrollDelta.dy +
                            e.scrollDelta.dx)
                        .clamp(0.0, _legendScroll.position.maxScrollExtent);
                    _legendScroll.jumpTo(next);
                  }
                },
                child: ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context).copyWith(
                    dragDevices: <PointerDeviceKind>{
                      PointerDeviceKind.mouse,
                      PointerDeviceKind.touch,
                      PointerDeviceKind.trackpad,
                      PointerDeviceKind.stylus,
                    },
                    scrollbars: false,
                  ),
                  child: SingleChildScrollView(
                    key: const ValueKey<String>('periodic-legend-row'),
                    controller: _legendScroll,
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(12, 2, 12, 2),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: <Widget>[
                        for (final String cat in _catColors.keys)
                          InkWell(
                            key: ValueKey<String>('periodic-legend-$cat'),
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => _toggleCat(cat),
                            child: Container(
                              margin: const EdgeInsets.only(right: 6),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 7),
                              decoration: BoxDecoration(
                                color: _catColors[cat]!.withValues(
                                    alpha: _cat == null || _cat == cat
                                        ? 0.95
                                        : 0.35),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: _cat == cat
                                      ? _candyInk
                                      : Colors.transparent,
                                  width: 2,
                                ),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(_catNames(cat).$1,
                                      style: TextStyle(
                                          fontSize: 12,
                                          height: 1.3,
                                          fontWeight: FontWeight.w900,
                                          color: (_cat != null &&
                                                  _cat != cat &&
                                                  kDarkMode)
                                              ? kInk
                                              : _candyInk)),
                                  Text(_catNames(cat).$2,
                                      style: TextStyle(
                                          fontSize: 11.5,
                                          height: 1.35,
                                          fontWeight: FontWeight.w700,
                                          color: (_cat != null &&
                                                  _cat != cat &&
                                                  kDarkMode)
                                              ? kInk
                                              : _candyInk.withValues(
                                                  alpha: 0.8))),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (!landscape)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
              child: Row(children: <Widget>[
                Expanded(
                    child: ChoiceChip(
                        label: Text(tr('পর্যায় সারণী দেখা', 'View table')),
                        selected: _tab == 0,
                        onSelected: (_) => setState(() => _tab = 0))),
                const SizedBox(width: 8),
                Expanded(
                    child: ChoiceChip(
                        label: Text(tr('মৌল দেখা', 'View elements')),
                        selected: _tab == 1,
                        onSelected: (_) => setState(() => _tab = 1))),
              ]),
            ),
          Expanded(
            flex: _tab == 1 && !landscape ? 1 : 0,
            child: _tab == 1 && !landscape
                ? Builder(builder: (BuildContext ctx) {
                    // Perf: filter একবারই (আগে প্রতি item-এ
                    // পুরো তালিকা আবার scan হতো)।
                    final List<_El> shown =
                        _elements.where((e) => _match(_eff(e), q)).toList();
                    // eo: কোনো মৌল না মিললে ফাঁকা পর্দা নয়,
                    // স্পষ্ট বার্তা।
                    if (shown.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            tr('কোনো মৌল মেলেনি — প্রতীক, নাম বা সংখ্যা দিয়ে খোঁজো',
                                'No element matched — search by symbol, name or number'),
                            textAlign: TextAlign.center,
                            style: TextStyle(color: kMuted, height: 1.45),
                          ),
                        ),
                      );
                    }
                    return ListView.builder(
                      itemCount: shown.length,
                      itemBuilder: (BuildContext ctx, int i) {
                        final _El rawEl = shown[i];
                        final _El e = _eff(rawEl);
                        return ListTile(
                          // Subtitle ২ লাইন (category + ইলেকট্রন
                          // বিন্যাস) — না দিলে দ্বিতীয় লাইন কেটে যায়।
                          isThreeLine: true,
                          leading: Container(
                              width: 48,
                              height: 48,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                  color: _catColors[e.cat],
                                  borderRadius: BorderRadius.circular(2)),
                              child: Text(e.sym,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      color: _candyInk))),
                          title: Text('${numStr(e.z)}. ${e.en} · ${e.bn}'),
                          subtitle: Text(
                              '${_catLabel(e.cat)} · ${tr('ভর', 'Mass')} ${_massLabel(e.mass)}\n${electronConfiguration(e.z)}'),
                          onTap: () =>
                              _editMode ? _editElement(rawEl) : _detail(rawEl),
                        );
                      },
                    );
                  })
                : const SizedBox.shrink(),
          ),
          if (_tab == 0 || landscape)
            Expanded(
              // Mobile: pinch zoom + pan (akter, ২০২৬-১২-২৫)।
              // Web: mouse wheel = up/down scroll, zoom নয় —
              // scrollview-ই থাকে, zoom +/- বাটনে।
              // Deselect শুধু selected category-তে আবার tap
              // (akter, ২০২৬-১২-২৫): বাইরে/table-এ tap-এ
              // selection ওঠে না।
              child: GestureDetector(
                key: _tableAreaKey,
                behavior: HitTestBehavior.translucent,
                child: kIsWeb
                    ? SingleChildScrollView(
                        controller: _webVScroll,
                        child: SingleChildScrollView(
                          controller: _webHScroll,
                          scrollDirection: Axis.horizontal,
                          child: table,
                        ),
                      )
                    : InteractiveViewer(
                        transformationController: _viewCtl,
                        constrained: false,
                        minScale: periodicMinScale,
                        maxScale: periodicMaxScale,
                        scaleEnabled: true,
                        panEnabled: true,
                        // eo: অসীম boundary-তে সারণী টেনে পুরো
                        // পর্দার বাইরে হারিয়ে যেত, ফেরার পথ ছিল না।
                        boundaryMargin: const EdgeInsets.all(240),
                        child: table,
                      ),
              ),
            ),
        ],
      ),
    );
  }
}
