// Examelia UI language — বাংলা (bn, default) / English (en).
// Settings থেকে বদলানো যায়; Store.language-এ থাকে আর persist হয়।
// প্রশ্ন/অধ্যায়/বিষয়ের নাম data, তাই সেগুলো বদলায় না — শুধু app-এর
// নিজের লেখা (বাটন, শিরোনাম, filter label ইত্যাদি) বদলায়।

import 'package:flutter/material.dart';

import 'data.dart';
import 'store.dart';
import 'theme.dart';

// eo slow: RegExp compile একবারই (প্রতি build/card/PDF-এ নয়)।
final RegExp _eoRe1 = RegExp(r'(?<![0-9])(19|20)\d\d(?![0-9])');
final RegExp _eoRe2 = RegExp(r'[A-Za-z]');
final RegExp _eoRe3 = RegExp(r'[\)\]\s]+$');
final RegExp _eoRe4 = RegExp(r'[\u0980-\u09FF]');
final RegExp _eoRe5 = RegExp(r'[\u09E6-\u09EF]');
final RegExp _eoRe6 = RegExp(r'[_-]+');
final RegExp _eoRe7 =
    RegExp(r'\s*(education\s+)?board\s*$', caseSensitive: false);
final RegExp _eoRe8 = RegExp(r'\s*(শিক্ষা\s*)?বোর্ড\s*$');
final RegExp _eoRe9 = RegExp(r'\s+');
final RegExp _eoRe10 = RegExp(r'^(.*?)\s*\(([^()]*)\)\s*$');
final RegExp _eoRe11 = RegExp(r'^(19|20)\d\d$');
final RegExp _eoRe12 = RegExp(r'^(\(?|\[?)([কখগঘঙa-eA-E])([.)\]]?)$');
final RegExp _eoRe13 = RegExp(r'^[0-9০-৯]+$');
final RegExp _eoRe14 = RegExp(r'^[A-Z]{2,6}$');
final RegExp _eoRe15 = RegExp(r'^[A-Za-z]{2,6}$');
final RegExp _eoRe16 = RegExp(r'^[\[\(\s]+');
final RegExp _eoRe17 = RegExp(r'^[\[\(]+|[\]\)]+$');
final RegExp _eoRe18 =
    RegExp(r'^\(?\s*(i{1,3}|iv|v)\s*[.)]?$', caseSensitive: false);
final RegExp _eoRe19 = RegExp(r'board', caseSensitive: false);

bool get isEn => Store.instance.language == 'en';

/// UI লেখা: বাংলা মোডে [bn], English মোডে [en]।
String tr(String bn, String en) => isEn ? en : bn;

/// সংখ্যা: বাংলা মোডে বাংলা সংখ্যা (৯), English মোডে ইংরেজি (9)।
String numStr(int n) => isEn ? '$n' : bnNum(n);

/// ক্লাসের নাম: SSC / HSC / ক্লাস ৩ — English মোডে Class 3।
String classLabel(int classNo) {
  final int c = normalizeClassNo(classNo);
  if (c == 9) return 'SSC';
  if (c == 11) return 'HSC';
  if (c == 13) return 'Admission';
  if (c == 14) return isEn ? 'Job / BCS / Bank' : 'চাকরি';
  return isEn ? 'Class $c' : 'ক্লাস ${bnNum(c)}';
}

/// ছোট লেবেল (chip/tile): SSC / HSC / ৩ — English মোডে 3।
String classShortLabel(int classNo) {
  final int c = normalizeClassNo(classNo);
  if (c == 9) return 'SSC';
  if (c == 11) return 'HSC';
  if (c == 13) return 'Admission';
  if (c == 14) return isEn ? 'Job' : 'চাকরি';
  return numStr(c);
}

const Map<String, String> _divisionEn = <String, String>{
  'সাধারণ': 'General',
  'বিজ্ঞান': 'Science',
  'মানবিক': 'Humanities',
  'ব্যবসায় শিক্ষা': 'Business Studies',
  'কারিগরি': 'Vocational (Technical)',
  'BCS': 'BCS',
  'ব্যাংক': 'Bank',
  'NTRCA': 'NTRCA',
  'অন্যান্য চাকরি': 'Other jobs',
};

/// বিভাগের দেখানোর নাম (ভিতরের মান বাংলাতেই থাকে)।
String divisionLabel(String division) {
  // eo: variant ('কারিগরি বোর্ড'/'Technical'/'ব্যবসায়')
  // canonical করে label — আগে English UI-তে বাংলা variant
  // আর বাংলা UI-তে English variant হুবহু থেকে যেত।
  final String canon = canonicalDivision(division);
  final String base = canon.isEmpty ? division.trim() : canon;
  return isEn ? (_divisionEn[base] ?? base) : base;
}

const Map<String, String> _sourceEn = <String, String>{
  'general': 'General',
  // ef: book/admission/english_version আগে ছিল না — English
  // UI-তে বাংলা label মিশে থাকত।
  'book': 'Book Questions',
  'admission': 'Admission Questions',
  'english_version': 'English Version',
  'textbook': 'Textbook Questions',
  'board': 'Board Questions',
  'school': 'School Questions',
  'college': 'College Questions',
  'extra': 'Extra Question',
  'akkharpatra': 'Akkharpatra',
  'mahbub': 'Mahbubur Rahman',
};

/// উৎসের দেখানোর নাম; অজানা source key হলে পরিষ্কার
/// করা নামটাই দেখায় (dc: '2extra'/'oneExtra' → Extra)।
String sourceLabelOf(String source) {
  final String cleaned = cleanSourceLabel(source);
  // canonical রূপ ('Board Question'/'বোর্ড প্রশ্ন' → board)
  // — আগে key মিলত না, English UI-তে বাংলা label আসত।
  final String key = canonicalSource(cleaned);
  if (isEn) {
    // Fallback-এ sourceNames (বাংলা) নয় — key-টাই
    // মানুষের পড়ার মতো করে ('test_paper' → 'Test Paper')।
    return _sourceEn[key] ?? _humanizeKey(key);
  }
  return sourceNames[key] ?? cleaned;
}

/// অজানা key-র পড়ার মতো রূপ: underscore/hyphen বাদ,
/// প্রতি শব্দের প্রথম অক্ষর বড়।
String _humanizeKey(String key) {
  final String t = key.replaceAll(_eoRe6, ' ').trim();
  if (t.isEmpty) return key;
  return t.split(_eoRe9).map((String w) {
    if (w.isEmpty) return w;
    // eo: প্রথম code unit নয়, প্রথম rune — emoji/জোড়া
    // অক্ষরে অর্ধেক surrogate ভাঙত।
    final int first = w.runes.first;
    final String head = String.fromCharCode(first);
    return '${head.toUpperCase()}${w.substring(head.length)}';
  }).join(' ');
}

const Map<String, String> _typeEn = <String, String>{
  'mcq': 'MCQ',
  'cq': 'Creative (CQ)',
  'short': 'Short',
  'textbook': 'Textbook Question',
  // eh: passage type আগে raw 'passage' দেখাত।
  'passage': 'Passage',
};

const Map<String, String> _typeBn = <String, String>{
  'mcq': 'MCQ',
  'cq': 'সৃজনশীল',
  'short': 'সংক্ষিপ্ত',
  'textbook': 'টেক্সটবুক প্রশ্ন',
  'passage': 'অনুচ্ছেদ',
};

/// প্রশ্নের ধরনের দেখানোর নাম।
String typeLabel(String type) {
  // canonical রূপ ('creative'/'SQ' → cq/short); English
  // fallback-এ questionTypes (বাংলা) নয়।
  final String key = canonicalQuestionType(type);
  return isEn
      ? (_typeEn[key] ?? _humanizeKey(key))
      : (_typeBn[key] ?? questionTypes[key] ?? type);
}

const Map<String, String> _boardEn = <String, String>{
  'ঢাকা': 'Dhaka',
  'রাজশাহী': 'Rajshahi',
  'কুমিল্লা': 'Cumilla',
  'যশোর': 'Jashore',
  'চট্টগ্রাম': 'Chattogram',
  'বরিশাল': 'Barishal',
  'সিলেট': 'Sylhet',
  'দিনাজপুর': 'Dinajpur',
  'ময়মনসিংহ': 'Mymensingh',
  'আলিম': 'Alim',
  'মাদরাসা': 'Madrasa',
  'মাদ্রাসা': 'Madrasa',
  'দাখিল': 'Dakhil',
  'কারিগরি': 'Technical',
  'ভোকেশনাল': 'Vocational',
};

/// বোর্ডের দেখানোর নাম (ভিতরের মান বাংলাতেই থাকে)।
/// Board/university নামের আগের stray সংখ্যা/code বাদ
/// (akter, 2026-12-29: "1DU" নয়, শুধু "DU") — সব label
/// একই root থেকে পরিষ্কার হবে।
String cleanSourceLabel(String label) {
  String out = label.trim();
  // eg audit: '1st Paper'/'2nd Paper' আসল নাম — stray
  // সংখ্যা ভেবে কেটে শুধু 'Paper' করা যাবে না।
  final String bare = out.replaceAll(_eoRe17, '').trim();
  if (RegExp(r'^(1st|2nd|3rd|first|second|third|১ম|২য়|৩য়)\s+(paper|পত্র)$',
          caseSensitive: false)
      .hasMatch(bare)) {
    return bare;
  }
  // dc (akter): কোনো source/board/university label-এর
  // আগে stray সংখ্যা থাকবে না — English/Bangla digit,
  // ordinal (1st/2nd/১ম/২য়), সংখ্যা-শব্দ (one/two/এক/দুই)
  // সবই। '2Extra'→'Extra', '1DU'→'DU', '১ঢাকা'→'ঢাকা',
  // 'oneExtra'→'Extra', 'two Textbook'→'Textbook'।
  // সংখ্যা-শব্দ শুধু পরিচিত label-শব্দের আগে/জুড়ে থাকলেই
  // কাটে — আসল নামের অংশ হলে নয়।
  const String known =
      r'(?:Extra|Textbook|Board|School|College|University|General|Admission|'
      r'এক্সট্রা|টেক্সটবুক|বোর্ড|স্কুল|কলেজ|বিশ্ববিদ্যালয়|সাধারণ|'
      r'DB|CTGB|CB|RB|JB|BB|SB|DinB|MB|MadB|TB|NU|DU|CU|RU|JU|KU|BUET|KUET|RUET|CUET|Dhaka|Rajshahi|Cumilla|Jashore|Chattogram|Barishal|Sylhet|Dinajpur|Mymensingh|ঢাকা|রাজশাহী|কুমিল্লা|যশোর|চট্টগ্রাম|বরিশাল|সিলেট|দিনাজপুর|ময়মনসিংহ)';
  for (int i = 0; i < 5; i++) {
    final String next = out
        .replaceFirst(_eoRe16, '')
        // digit/ordinal prefix: 2, ১, 1st, 2nd, ১ম, ২য় …
        .replaceFirst(
            RegExp(r'^[0-9\u09E6-\u09EF]+(?:st|nd|rd|th|ম|য়|য়)?[\s._\-]*',
                caseSensitive: false),
            '')
        // সংখ্যা-শব্দ জুড়ে: oneExtra, twoTextbook, একExtra
        .replaceFirst(
            RegExp(
                r'^(?:one|two|three|four|five|six|seven|eight|nine|ten|এক|দুই|তিন|চার|পাঁচ|ছয়|সাত|আট|নয়|দশ)(?=' +
                    known +
                    r'\b|Extra|Textbook|Board|School|College|University|DB|CTGB|NU|DU)',
                caseSensitive: false),
            '')
        // সংখ্যা-শব্দ + ফাঁক: two Textbook, এক বোর্ড
        .replaceFirst(
            RegExp(
                r'^(?:one|two|three|four|five|six|seven|eight|nine|ten|first|second|third|এক|দুই|তিন|চার|পাঁচ|ছয়|সাত|আট|নয়|দশ|প্রথম|দ্বিতীয়)[\s._\-]+(?=' +
                    known +
                    r')',
                caseSensitive: false),
            '')
        // eo: '(Dhaka)'-র শেষ ')'-ও যাবে — আগে '(' থাকলেই
        // trailing ')' রাখা হতো, label হতো 'Dhaka)'।
        .replaceFirst(_eoRe3, '')
        .trim();
    if (next == out) break;
    out = next;
  }
  // eh: শুধু সংখ্যা/code হলে ফাঁকা নয় — আসল লেখাটাই
  // থাকবে (ফাঁকা label-এ chip/tag ভাঙত)।
  return out.isEmpty ? label.trim() : out;
}

String cleanBoardName(String board) => cleanSourceLabel(board);

/// Board label-এর সাল (akter 2026-12-29: "MB" সাল ছাড়া):
/// year ঘর ফাঁকা/0 হলে board লেখার ভেতরে লুকানো সাল
/// ("MB 2023", "ময়মনসিংহ বোর্ড ২০২৩", "Dhaka Board-24"
/// নয় — শুধু পূর্ণ 19xx/20xx) বের করে। সাল কোথাও না
/// থাকলে ফাঁকা — সাল বানানো হয় না (HOLD)।
String boardYearOf(String board, String year) {
  final String y = year.trim().replaceAllMapped(
      _eoRe5, (Match m) => '${m.group(0)!.codeUnitAt(0) - 0x09E6}');
  // eo: '20235' পাঁচ অঙ্কের সংখ্যাকে 2023 বানানো নয় —
  // সাল ঠিক চার অঙ্কের হলেই।
  if (_eoRe11.hasMatch(y)) return y;
  final String bn = board.replaceAllMapped(
      _eoRe5, (Match m) => '${m.group(0)!.codeUnitAt(0) - 0x09E6}');
  // eo: লম্বা সংখ্যার ভেতরের অংশ ('12023') সাল নয়।
  final RegExpMatch? m = _eoRe1.firstMatch(bn);
  return m?.group(0) ?? '';
}

/// "MB 2023" — board+সাল এক root থেকে, সব জায়গায় একই।
String boardYearLabel(String board, String year) {
  final String name = boardTitle(board);
  final String y = boardYearOf(board, year);
  return y.isEmpty ? name : '$name $y';
}

String boardLabel(String board) {
  final String cleaned = cleanBoardName(board);
  if (!isEn) return cleaned;
  // Suffix strip: 'ঢাকা বোর্ড'/'মাদরাসা শিক্ষা বোর্ড'/
  // 'Dhaka Education Board' — suffix বাদ দিয়ে মূল নামের
  // English রূপ, নাহলে পুরো বাংলা নামটাই English UI-তে
  // থেকে যেত।
  String base = cleaned.replaceAll(_eoRe8, '').replaceAll(_eoRe7, '').trim();
  if (base.isEmpty) base = cleaned;
  return _boardEn[base] ?? _boardEn[cleaned] ?? base;
}

/// Board নাম সব জায়গায় short form-এ (akter, 2026-12-26):
/// DB, CTGB (Chattogram; CB নয়, CB Cumilla), RB, JB, BB,
/// SB, DinB, MB, MadB — প্রতিটা আলাদা বোঝা যায় এমন।
/// ভিতরের মান (database/filter) বদলায় না, শুধু দেখানো।
String boardShortName(String board) {
  board = cleanBoardName(board);
  final String b = board.toLowerCase();
  // dc: board ঘরে source-শব্দ ('Extra'/'2Textbook'/
  // 'oneSchool') থাকলে সেটা board নয় — initials ('EB'/
  // 'TB') বানানো নয়, পরিষ্কার নামটাই।
  const Set<String> nonBoard = <String>{
    'extra',
    'textbook',
    'school',
    'college',
    'general',
    'admission',
    'university',
  };
  if (nonBoard.contains(b)) {
    return b[0].toUpperCase() + b.substring(1);
  }
  // eh: university board code নয় — 'Dhaka University'
  // আগে DB (ঢাকা বোর্ড) হয়ে যেত। পরিচিত university
  // code-ই, নইলে পরিষ্কার নামটাই।
  const Map<String, String> universities = <String, String>{
    'dhaka university': 'DU',
    'university of dhaka': 'DU',
    'ঢাকা বিশ্ববিদ্যালয়': 'DU',
    'chittagong university': 'CU',
    'chattogram university': 'CU',
    'university of chittagong': 'CU',
    'rajshahi university': 'RU',
    'university of rajshahi': 'RU',
    'jahangirnagar university': 'JU',
    'khulna university': 'KU',
    'national university': 'NU',
    'jagannath university': 'JnU',
    'comilla university': 'CoU',
    'cumilla university': 'CoU',
    'islamic university': 'IU',
    'shahjalal university': 'SUST',
  };
  final String uniKey = b.replaceAll(_eoRe9, ' ').trim();
  if (universities.containsKey(uniKey)) return universities[uniKey]!;
  if (b.contains('university') || board.contains('বিশ্ববিদ্যালয়')) {
    return board;
  }
  // মাদরাসা/কারিগরি আগে: 'ঢাকা মাদরাসা বোর্ড' শহরের নামে
  // DB হয়ে যেত, 'কারিগরি বোর্ড, ঢাকা'-ও তাই।
  if (b.contains('madrasah') ||
      b.contains('madrasa') ||
      b.contains('মাদরাসা') ||
      b.contains('মাদ্রাসা') ||
      b.contains('আলিম') ||
      b.contains('alim') ||
      b.contains('দাখিল') ||
      b.contains('dakhil')) {
    return 'MadB';
  }
  if (b.contains('technical') ||
      b.contains('vocational') ||
      b.contains('কারিগরি') ||
      b.contains('ভোকেশনাল')) {
    return 'TB';
  }
  if (b.contains('dhaka') || b.contains('ঢাকা')) return 'DB';
  if (b.contains('chattogram') ||
      b.contains('chittagong') ||
      b.contains('চট্টগ্রাম')) {
    return 'CTGB';
  }
  if (b.contains('cumilla') ||
      b.contains('comilla') ||
      b.contains('কুমিল্লা')) {
    return 'CB';
  }
  if (b.contains('rajshahi') || b.contains('রাজশাহী')) return 'RB';
  if (b.contains('jashore') || b.contains('jessore') || b.contains('যশোর')) {
    return 'JB';
  }
  if (b.contains('barishal') || b.contains('barisal') || b.contains('বরিশাল')) {
    return 'BB';
  }
  if (b.contains('sylhet') || b.contains('সিলেট')) return 'SB';
  if (b.contains('dinajpur') || b.contains('দিনাজপুর')) return 'DinB';
  if (b.contains('mymensingh') || b.contains('ময়মনসিংহ')) return 'MB';
  final List<String> words = board
      .replaceAll(_eoRe19, '')
      .replaceAll('বোর্ড', '')
      .trim()
      .split(_eoRe9)
      // eo: সাল/শুধু-সংখ্যা শব্দ initials-এ নয়
      // ('Foo Board 2023' → 'F2B' হতো)।
      .where((String w) => w.isNotEmpty && !_eoRe13.hasMatch(w))
      .toList();
  if (words.isEmpty) return '';
  // cw: NU/DU-র মতো তৈরি abbreviation যেমন আছে তেমনই
  // (আগে NU→NB, DU→DB হয়ে যেত)।
  // eo: ছোট হাতের abbreviation-ও ('du'→'DB' হতো,
  // 'nu'→'NB', 'buet'→'BB') — বড় হাতের রূপটাই।
  if (words.length == 1 &&
      _eoRe15.hasMatch(words.first) &&
      words.first == words.first.toLowerCase() &&
      const <String>{
        'du',
        'nu',
        'cu',
        'ru',
        'ju',
        'ku',
        'buet',
        'kuet',
        'ruet',
        'cuet',
        'sust',
        'jnU',
        'jnu'
      }.contains(words.first)) {
    return words.first.toUpperCase();
  }
  if (words.length == 1 && _eoRe14.hasMatch(words.first)) {
    return words.first;
  }
  return '${words.map((String w) => w[0].toUpperCase()).join()}B';
}

/// Board-এর দেখানোর নাম এখন short form-ই (DB/CTGB/CB…)।
String boardTitle(String board) => boardShortName(board);

/// MCQ অপশনের অক্ষর: ক খ গ ঘ ঙ / a b c d e।
/// UI ভাষা দিয়ে নয় — বিষয়ের ভাষা দিয়ে (akter,
/// ২০২৬-১২-২৬): English বিষয়ে বাংলা UI-তেও a b c d,
/// বাংলা বিষয়ে English UI-তেও ক খ গ ঘ। English Version
/// বিষয় (Chemistry 1st Paper জাতীয়) a b c d; ICT বাংলা
/// মাধ্যমের বই বলে ক খ গ ঘ (English Version নামটা লম্বা
/// রূপে এলে a b c d)। বিষয় জানা না থাকলে (Live Exam-এর
/// পুরনো data) প্রশ্নের লেখার ভাষা দেখে ঠিক হয়।
bool subjectUsesEnglishOptionLetters(String? subject,
    {String sampleText = ''}) {
  final String s = canonicalSubject((subject ?? '').trim());
  final String low = s.toLowerCase();
  if (low == 'english' ||
      low.startsWith('english ') ||
      s == 'ইংরেজি' ||
      s.startsWith('ইংরেজি ')) {
    return true;
  }
  if (s.startsWith('বাংলা')) return false;
  if (isEnglishVersionSubject(s)) return true;
  if (s.isNotEmpty) {
    if (s == 'ICT') return false;
    final bool banglaScript = _eoRe4.hasMatch(s);
    if (!banglaScript && _eoRe2.hasMatch(s)) return true;
    return false;
  }
  if (sampleText.isNotEmpty) {
    final int latin = _eoRe2.allMatches(sampleText).length;
    final int bangla = _eoRe4.allMatches(sampleText).length;
    return latin > bangla;
  }
  return false;
}

/// English বিষয় নিজে (English 1st/2nd Paper, ইংরেজি) কিনা।
/// English Version-এর অন্য বিষয় (Chemistry…) এতে পড়ে না।
bool isEnglishSubjectName(String? subject) {
  final String s = canonicalSubject((subject ?? '').trim());
  final String low = s.toLowerCase();
  return low == 'english' ||
      low.startsWith('english ') ||
      s == 'ইংরেজি' ||
      s.startsWith('ইংরেজি ');
}

/// English MCQ option Roman (akter, 2026-12-26): sub-number
/// (a)(b)(c) থাকায় option (a)(b)(c)(d) মিলে যায়, তাই board-এর
/// মতো i. ii. iii. iv. — dot সহ, bracket/circle নয় (render-এ)।
/// বাকি English-letter বিষয়ে a b c d, বাংলায় ক খ গ ঘ আগের মতোই।
const List<String> romanOptionLetters = <String>['i', 'ii', 'iii', 'iv', 'v'];

bool isRomanOptionLetter(String letter) =>
    romanOptionLetters.contains(letter.trim().toLowerCase());

List<String> optionLettersForSubject(String? subject,
    {String sampleText = ''}) {
  if (isEnglishSubjectName(subject)) return romanOptionLetters;
  return subjectUsesEnglishOptionLetters(subject, sampleText: sampleText)
      ? const <String>['a', 'b', 'c', 'd', 'e']
      : const <String>['ক', 'খ', 'গ', 'ঘ', 'ঙ'];
}

/// উত্তর শুধু একটা অপশন-অক্ষর হলে (ক / b / গ. জাতীয়)
/// বিষয়ের ভাষার অক্ষরে দেখায়; পুরো লেখা উত্তর অক্ষত থাকে।
String displayOptionAnswer(String answer, String? subject) {
  final String a = answer.trim();
  // Roman উত্তরও (i / ii. / iii) — English-এ dot সহ ফেরত।
  final RegExpMatch? rm = _eoRe18.firstMatch(a);
  if (rm != null && isEnglishSubjectName(subject)) {
    return '${rm.group(1)!.toLowerCase()}.';
  }
  // eh: (ক) / [a] বন্ধনী রূপও — আগে মিলত না, raw থাকত।
  final RegExpMatch? m = _eoRe12.firstMatch(a);
  if (m == null) return answer;
  final String letter = m.group(2)!;
  final int idx = 'কখগঘঙ'.contains(letter)
      ? 'কখগঘঙ'.indexOf(letter)
      : 'abcde'.indexOf(letter.toLowerCase());
  if (idx < 0) return answer;
  if (isEnglishSubjectName(subject)) {
    return '${romanOptionLetters[idx]}.';
  }
  final String open = m.group(1)!;
  final String close = m.group(3)!;
  final String shown = optionLettersForSubject(subject)[idx];
  if (open == '(' && close == ')') return '($shown)';
  if (open == '[' && close == ']') return '[$shown]';
  return '$shown${close == ')' || close == ']' ? '' : close}';
}

const Map<String, String> _subjectEn = <String, String>{
  'বাংলা': 'Bangla',
  'ইংরেজি': 'English',
  'গণিত': 'Mathematics',
  'প্রাথমিক গণিত': 'Primary Mathematics',
  'উচ্চতর গণিত': 'Higher Mathematics',
  'বিজ্ঞান': 'Science',
  'প্রাথমিক বিজ্ঞান': 'Primary Science',
  'পদার্থবিজ্ঞান': 'Physics',
  'পদার্থ': 'Physics',
  'রসায়ন': 'Chemistry',
  'জীববিজ্ঞান': 'Biology',
  'তথ্য ও যোগাযোগ প্রযুক্তি': 'ICT',
  'বাংলাদেশ ও বিশ্বপরিচয়': 'Bangladesh & Global Studies',
  'বাংলাদেশের ইতিহাস ও বিশ্বসভ্যতা':
      'History of Bangladesh & World Civilization',
  'ইসলাম শিক্ষা': 'Islamic Studies',
  'হিন্দুধর্ম শিক্ষা': 'Hindu Religion Studies',
  'বৌদ্ধধর্ম শিক্ষা': 'Buddhist Religion Studies',
  'খ্রিস্টধর্ম শিক্ষা': 'Christian Religion Studies',
  'ধর্ম শিক্ষা': 'Religion Studies',
  'কৃষি শিক্ষা': 'Agriculture Studies',
  'গার্হস্থ্য বিজ্ঞান': 'Home Science',
  'চারু ও কারুকলা': 'Arts & Crafts',
  'শারীরিক শিক্ষা': 'Physical Education',
  'ক্যারিয়ার শিক্ষা': 'Career Education',
  'সাধারণ জ্ঞান': 'General Knowledge',
  'হিসাববিজ্ঞান': 'Accounting',
  'ফিন্যান্স ও ব্যাংকিং': 'Finance & Banking',
  'ফিন্যান্স, ব্যাংকিং ও বীমা': 'Finance, Banking & Insurance',
  // ef: data.dart-র আসল subject নামে 'বিমা' (বীমা নয়) —
  // ওই spelling-এর key না থাকায় English label বাংলাই থাকত।
  // Subject নাম বদলালে database match ভাঙবে, তাই key-ই ঠিক।
  'ফিন্যান্স, ব্যাংকিং ও বিমা': 'Finance, Banking & Insurance',
  'ব্যবসায় সংগঠন ও ব্যবস্থাপনা': 'Business Organization & Management',
  'ব্যবসায় উদ্যোগ': 'Business Entrepreneurship',
  'বিপণন': 'Marketing',
  'উৎপাদন ব্যবস্থাপনা ও বিপণন': 'Production Management & Marketing',
  'অর্থনীতি': 'Economics',
  'পৌরনীতি ও সুশাসন': 'Civics & Good Governance',
  'যুক্তিবিদ্যা': 'Logic',
  'সমাজকর্ম': 'Social Work',
  'সমাজবিজ্ঞান': 'Sociology',
  'মনোবিজ্ঞান': 'Psychology',
  'ভূগোল': 'Geography',
  'ইতিহাস': 'History',
  'ইসলামের ইতিহাস ও সংস্কৃতি': 'Islamic History & Culture',
  'পরিসংখ্যান': 'Statistics',
  'আরবি': 'Arabic',
  'পালি': 'Pali',
  'সংস্কৃত': 'Sanskrit',
  'সংগীত': 'Music',
  'সঙ্গীত': 'Music',
  // data.dart-র তালিকায় থাকা কিন্তু আগে এখানে না থাকা
  // বিষয় — English UI-তে বাংলাই থেকে যেত।
  'কর্ম ও জীবনমুখী শিক্ষা': 'Work & Life-Oriented Education',
  'ভূগোল ও পরিবেশ': 'Geography & Environment',
  'পৌরনীতি ও নাগরিকতা': 'Civics & Citizenship',
  'কম্পিউটার অ্যাপ্লিকেশন': 'Computer Application',
  'আত্মকর্মসংস্থান ও ব্যবসায় উদ্যোগ':
      'Self-Employment & Business Entrepreneurship',
  'জেনারেল ইলেকট্রনিক্স': 'General Electronics',
  'জেনারেল ইলেকট্রিক্যাল ওয়ার্কস': 'General Electrical Works',
  'মানসিক দক্ষতা': 'Mental Ability',
  'পরিবেশ পরিচিতি': 'Introduction to Environment',
  'চারুকারু': 'Arts & Crafts',
};

/// বিষয়ের দেখানোর নাম; ভিতরের মান (database/filter) বদলায় না।
final Map<String, String> _subjectLabelCache = <String, String>{};
String subjectLabel(String subject) {
  if (!isEn) return subject;
  // eo slow: প্রতি card-এ regex+suffix scan নয়, memo।
  final String? hit = _subjectLabelCache[subject];
  if (hit != null) return hit;
  final String result = _subjectLabelEn(subject);
  if (_subjectLabelCache.length > 512) _subjectLabelCache.clear();
  _subjectLabelCache[subject] = result;
  return result;
}

String _subjectLabelEn(String subject) {
  String s = subject.trim();
  String suffix = '';
  // Paren strip: 'গণিত (সাধারণ)'/'বাংলা (১ম পত্র)' —
  // বন্ধনীর অংশ আলাদা করে মূল নাম অনুবাদ হয়, নাহলে
  // পুরো নামটাই বাংলায় থেকে যেত। বন্ধনীর ভেতরটা
  // পরিচিত হলে অনুবাদ, নাহলে যেমন আছে তেমনই থাকে।
  final RegExpMatch? paren = _eoRe10.firstMatch(s);
  if (paren != null && paren.group(1)!.trim().isNotEmpty) {
    final String inner = paren.group(2)!.trim();
    const Map<String, String> innerEn = <String, String>{
      '১ম পত্র': '1st Paper',
      '২য় পত্র': '2nd Paper',
      'সাধারণ': 'General',
      'বিজ্ঞান': 'Science',
      'মানবিক': 'Humanities',
      'ব্যবসায় শিক্ষা': 'Business Studies',
      'কারিগরি': 'Vocational',
      'English Version': 'English Version',
    };
    suffix = ' (${innerEn[inner] ?? inner})';
    s = paren.group(1)!.trim();
  }
  // কারিগরি '-২' রূপ ('বাংলা-২'): মূল নাম অনুবাদ + -2।
  // eo: '-১'/'-1' রূপও (কারিগরি বাংলা-১) — আগে শুধু
  // '-২' চিনত, '-১'সহ পুরো নাম বাংলায় থেকে যেত।
  if (suffix.isEmpty &&
      (s.endsWith('-২') ||
          s.endsWith('-2') ||
          s.endsWith('-১') ||
          s.endsWith('-1'))) {
    suffix = (s.endsWith('-২') || s.endsWith('-2')) ? '-2' : '-1';
    s = s.substring(0, s.length - 2).trim();
  }
  // eh: মেশানো রূপও ('পদার্থবিজ্ঞান 1st Paper') — আগে
  // suffix না মিলে পুরো বাংলা নাম English UI-তে থাকত।
  for (final e in (suffix.isNotEmpty
          ? const <String, String>{}
          : const <String, String>{
              ' ১ম পত্র': ' 1st Paper',
              ' ২য় পত্র': ' 2nd Paper',
              ' 1st Paper': ' 1st Paper',
              ' 2nd Paper': ' 2nd Paper',
              ' 1st paper': ' 1st Paper',
              ' 2nd paper': ' 2nd Paper',
              ' ১ম': ' 1st',
              ' ২য়': ' 2nd',
              ' 1st': ' 1st',
              ' 2nd': ' 2nd'
            })
      .entries) {
    if (s.endsWith(e.key)) {
      suffix = e.value;
      s = s.substring(0, s.length - e.key.length).trim();
      break;
    }
  }
  return (_subjectEn[s] ?? s) + suffix;
}

/// Top bar থেকে font ছোট/বড়: tap করলে মাপ বাছাই আসে,
/// বাছলেই সঙ্গে সঙ্গে পুরো app-এ প্রয়োগ ও save হয়।
Widget fontSizeTopButton() {
  return AnimatedBuilder(
    // eo slow: font/appearance বদলেই, প্রতি Store notify-তে নয়।
    animation: Store.instance.appearanceVersion,
    builder: (BuildContext context, Widget? child) {
      // eo: fontScale NaN/০ হলে menu-র fontSize NaN হয়ে
      // layout crash করত — নিরাপদ মানে আটকাও।
      final double rawCur = Store.instance.fontScale;
      final double cur =
          rawCur.isFinite && rawCur > 0 ? rawCur.clamp(0.5, 2.0) : 0.95;
      final List<(double, String)> sizes = <(double, String)>[
        (0.80, tr('সবচেয়ে ছোট', 'Extra Small')),
        (0.95, tr('খুব ছোট', 'Very Small')),
        (1.15, tr('ছোট', 'Small')),
        (1.35, tr('স্বাভাবিক', 'Normal')),
        (1.51, tr('বড়', 'Large')),
        (1.63, tr('আরো বড়', 'Extra large')),
      ];
      return PopupMenuButton<double>(
        tooltip: tr('Font ছোট/বড়', 'Font size'),
        icon: const Icon(Icons.text_fields),
        padding: EdgeInsets.zero,
        onSelected: (double v) => Store.instance.setFontScale(v),
        itemBuilder: (BuildContext context) => <PopupMenuEntry<double>>[
          for (final (double v, String label) in sizes)
            PopupMenuItem<double>(
              value: v,
              child: Row(children: <Widget>[
                Icon(
                    (cur - v).abs() < 0.03
                        ? Icons.check_circle
                        : Icons.circle_outlined,
                    size: 18,
                    color: kPrimary),
                const SizedBox(width: 10),
                // Global textScaler ইতিমধ্যে cur দিয়ে গুণ
                // করে — preview-র মাপ v অনুযায়ী দেখাতে
                // cur দিয়ে ভাগ, নাহলে দ্বিগুণ scale-এ
                // menu-র লেখা কাটা/বিশাল হতো।
                Flexible(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 14 * v / 1.35 / cur.clamp(0.5, 2.0),
                          fontWeight: FontWeight.w700)),
                ),
              ]),
            ),
        ],
      );
    },
  );
}
