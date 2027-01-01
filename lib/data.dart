// Examelia category data.
// এই ফাইলে ক্লাস, বিভাগ, বিষয় আর অধ্যায়ের তালিকা আছে।
// পরে বিষয়/অধ্যায় বদলাতে চাইলে শুধু এই ফাইলটা edit করলেই হবে।

/// SSC (ক্লাস ৯-১০) ও HSC (ক্লাস ১১-১২) বিভাগ।
/// 'সাধারণ' = সব গ্রুপের সাধারণ বিষয়, বাকিগুলো শুধু ওই গ্রুপের বিষয়।
const List<String> divisions = <String>[
  'সাধারণ',
  'বিজ্ঞান',
  'মানবিক',
  'ব্যবসায় শিক্ষা',
  // ee: কারিগরি সব জায়গায় (Auto/Practice/প্রশ্ন বানানো/Self/
  // Live/Board/সূত্র/Search/Author/Download) — আগে এই এক
  // তালিকায় না থাকায় সব picker থেকেই বাদ পড়ত, শুধু Home
  // তাক আর Board tab-এ আলাদা toggle ছিল (akter, 2026-12-30)।
  'কারিগরি'
];

/// hb (akter 2027-01-01): চাকরি category — class_no 14,
/// ভেতরে BCS/ব্যাংক/NTRCA/অন্যান্য চাকরি বিভাগ। নতুন প্রশ্ন
/// Firestore questions_new-এ (classNo=14, division=এই নাম),
/// Supabase-এ নয়।
const int kJobClassNo = 14;
const List<String> jobDivisions = <String>[
  'BCS',
  'ব্যাংক',
  'NTRCA',
  'অন্যান্য চাকরি',
];

/// কারিগরি বিভাগের canonical নাম।
const String kKarigariDivision = 'কারিগরি';

// ff #27/#28: hot function-এ প্রতি call-এ RegExp compile
// নয় — static, আর canonical/normalize ফল ছোট cache-এ
// (index rebuild/filter loop-এ খরচ গুণ হতো)।
final RegExp _ffZwRe = RegExp(r'[\u200b-\u200d\ufeff]');
final RegExp _ffSpaceHyphenRe = RegExp(r'[\s\-_]+');
final RegExp _ffCanonicalKeySepRe = RegExp(r'[\s\-/]+');
final RegExp _ffUnderscoreRunRe = RegExp(r'_+');
final RegExp _ffUnderscoreEdgeRe = RegExp(r'^_|_$');
final RegExp _ffKarigariSuffixRe = RegExp(r'\s*[-–—]?\s*([১২])$');
final RegExp _ffGoddoPoddoRe =
    RegExp(r'^(?:সাহিত্য\s*)?\(?\s*(গদ্য|পদ্য|সহপাঠ)\s*\)?\s*[:\-–—]?\s*(.+)$');
final RegExp _ffAuthorSplitRe = RegExp(r'\s+[—–-]\s+');
final RegExp _ffDigitEndRe = RegExp(r'[0-9]$');
final RegExp _ffFlatRe = RegExp(r'[^a-z0-9]+');
final RegExp _ffEvLabelRe = RegExp(r'(^|[^a-z])ev([^a-z]|$)');
final Map<String, String> _ffCanonicalDivisionCache = <String, String>{};
final Map<String, String> _ffCanonicalSourceCache = <String, String>{};
final Map<String, bool> _ffKarigariSubjectCache = <String, bool>{};
final Map<String, String> _ffNormalizeChapterCache = <String, String>{};

String _ffCached(Map<String, String> cache, String key, String value) {
  if (cache.length > 512) cache.clear();
  cache[key] = value;
  return value;
}

/// Database/import-এ বিভাগ নানা রূপে আসে ('কারিগরি বোর্ড',
/// 'Technical', 'Vocational', 'BM', 'Science'…) — exact match-এ
/// ওই প্রশ্ন/বই সব filter থেকে হারিয়ে যেত। সব রূপ এক
/// canonical নামে মিলবে (boardVariants-এর একই নিয়ম)।
String canonicalDivision(String division) {
  final String? hit = _ffCanonicalDivisionCache[division];
  if (hit != null) return hit;
  // Case/space/hyphen/zw-char ভেদে একই বিভাগ আলাদা হয়ে
  // filter থেকে হারাবে না — আগে normalize, তারপর alias।
  final String d = division
      .trim()
      .replaceAll(_ffZwRe, '')
      .replaceAll(_ffSpaceHyphenRe, ' ')
      .trim();
  if (d.isEmpty) return '';
  const Map<String, String> alias = <String, String>{
    'সাধারণ': 'সাধারণ',
    'সাধারণ বিভাগ': 'সাধারণ',
    'general': 'সাধারণ',
    'general group': 'সাধারণ',
    'common': 'সাধারণ',
    'বিজ্ঞান': 'বিজ্ঞান',
    'বিজ্ঞান বিভাগ': 'বিজ্ঞান',
    'science': 'বিজ্ঞান',
    'science group': 'বিজ্ঞান',
    'sci': 'বিজ্ঞান',
    'মানবিক': 'মানবিক',
    'মানবিক বিভাগ': 'মানবিক',
    'humanities': 'মানবিক',
    'humanities group': 'মানবিক',
    'arts': 'মানবিক',
    'arts group': 'মানবিক',
    'ব্যবসায় শিক্ষা': 'ব্যবসায় শিক্ষা',
    'ব্যবসায় শিক্ষা': 'ব্যবসায় শিক্ষা',
    'ব্যবসায়': 'ব্যবসায় শিক্ষা',
    'ব্যবসায়': 'ব্যবসায় শিক্ষা',
    'ব্যবসায় বিভাগ': 'ব্যবসায় শিক্ষা',
    'commerce': 'ব্যবসায় শিক্ষা',
    'commerce group': 'ব্যবসায় শিক্ষা',
    'business': 'ব্যবসায় শিক্ষা',
    'business studies': 'ব্যবসায় শিক্ষা',
    'business group': 'ব্যবসায় শিক্ষা',
    'কারিগরি': 'কারিগরি',
    'কারিগরি বোর্ড': 'কারিগরি',
    'কারিগরি শিক্ষা': 'কারিগরি',
    'কারিগরি শিক্ষা বোর্ড': 'কারিগরি',
    'কারিগরি বিভাগ': 'কারিগরি',
    'ভোকেশনাল': 'কারিগরি',
    'টেকনিক্যাল': 'কারিগরি',
    'technical': 'কারিগরি',
    'technical board': 'কারিগরি',
    'technical education': 'কারিগরি',
    'vocational': 'কারিগরি',
    'vocational board': 'কারিগরি',
    'tb': 'কারিগরি',
    'bm': 'কারিগরি',
    'বিএম': 'কারিগরি',
    'english version': 'English Version',
    'english medium': 'English Version',
    'bcs': 'BCS',
    'বিসিএস': 'BCS',
    'bank': 'ব্যাংক',
    'banking': 'ব্যাংক',
    'ntrca': 'NTRCA',
    'এনটিআরসিএ': 'NTRCA',
    'job': 'অন্যান্য চাকরি',
    'চাকরি': 'অন্যান্য চাকরি',
    'ev': 'English Version',
    'ইংরেজি ভার্সন': 'English Version',
  };
  return _ffCached(_ffCanonicalDivisionCache, division,
      alias[d] ?? alias[d.toLowerCase()] ?? d);
}

bool isKarigariDivision(String division) =>
    canonicalDivision(division) == kKarigariDivision;

/// eh: source-এর canonical রূপ — database/import/cache-এ
/// 'Board'/'board প্রশ্ন'/'text book' জাতীয় রূপ এলে exact
/// filter-এ প্রশ্ন হারাত। অজানা source ছোট হাতের
/// underscore রূপেই থাকে (নাম বানানো নয়)।
String _canonicalKey(String raw) => raw
    .trim()
    .toLowerCase()
    .replaceAll(_ffZwRe, '')
    .replaceAll(_ffCanonicalKeySepRe, '_')
    .replaceAll(_ffUnderscoreRunRe, '_')
    .replaceAll(_ffUnderscoreEdgeRe, '');

String canonicalSource(String source) {
  final String? hit = _ffCanonicalSourceCache[source];
  if (hit != null) return hit;
  final String t = source.trim();
  if (t.isEmpty) return 'general';
  const Map<String, String> alias = <String, String>{
    'সাধারণ_প্রশ্ন': 'general',
    'সাধারণ': 'general',
    'বইয়ের_প্রশ্ন': 'book',
    'বই': 'book',
    'টেক্সটবুক_প্রশ্ন': 'textbook',
    'টেক্সটবুক': 'textbook',
    'বোর্ড_প্রশ্ন': 'board',
    'বোর্ড': 'board',
    'স্কুল_প্রশ্ন': 'school',
    'স্কুল': 'school',
    'কলেজ_প্রশ্ন': 'college',
    'কলেজ': 'college',
    'এক্সট্রা_প্রশ্ন': 'extra',
    'এক্সট্রা': 'extra',
    'গাইড': 'extra',
    'guide': 'extra',
    'guidebook': 'extra',
    'guide_book': 'extra',
    'model_test': 'extra',
    'model_question': 'extra',
    'text_book': 'textbook',
    'textbook_question': 'textbook',
    'book_question': 'book',
    'board_question': 'board',
    'board_questions': 'board',
    'school_question': 'school',
    'school_test': 'school',
    'college_question': 'college',
    'college_test': 'college',
    'extra_question': 'extra',
    'general_question': 'general',
    'admission_question': 'admission',
    'admission_questions': 'admission',
    'university': 'admission',
    'university_question': 'admission',
    'english_version': 'english_version',
    'ev': 'english_version',
  };
  final String key = _canonicalKey(t);
  return _ffCached(
      _ffCanonicalSourceCache, source, alias[key] ?? key);
}

/// eh: type-এর canonical রূপ ('MCQ'/'SQ'/'creative' জাতীয়
/// রূপ এক নামে)। ফাঁকা type MCQ নয় — অজানা type ফাঁকাই
/// থাকে, নাহলে type-ছাড়া প্রশ্ন MCQ count-এ ঢুকে যেত।
/// অজানা type ছোট হাতের underscore রূপে থাকে।
String canonicalQuestionType(String type) {
  final String t = type.trim();
  if (t.isEmpty) return '';
  const Map<String, String> alias = <String, String>{
    'multiple_choice': 'mcq',
    'multiple_choice_question': 'mcq',
    'objective': 'mcq',
    'বহুনির্বাচনি': 'mcq',
    'বহুনির্বাচনী': 'mcq',
    'creative': 'cq',
    'creative_question': 'cq',
    'সৃজনশীল': 'cq',
    'সৃজনশীল_প্রশ্ন': 'cq',
    'sq': 'short',
    'short_question': 'short',
    'short_questions': 'short',
    'সংক্ষিপ্ত': 'short',
    'সংক্ষিপ্ত_প্রশ্ন': 'short',
    'written': 'written',
    'descriptive': 'written',
    'true_false': 'true_false',
    'truefalse': 'true_false',
  };
  final String key = _canonicalKey(t);
  return alias[key] ?? key;
}

/// ক্লাস অনুযায়ী বিভাগ তালিকা: ক্লাস ১-৮-এ বিভাগ নেই,
/// SSC/HSC/Admission-এ কারিগরিসহ সব বিভাগ সব জায়গায়।
List<String> divisionsFor(int classNo) =>
    // ক্লাস ১-৮: বিভাগ নেই বলে একটাই ফাঁকা বিভাগ — download/
    // pack/author loop-এ ক্লাসটাই বাদ পড়বে না।
    normalizeClassNo(classNo) <= 8 ? const <String>[''] : divisions;

/// Admission (class 13) category (eo, akter 2026-12-30):
/// বিভাগের ভেতরে ভর্তি পরীক্ষার ধরন অনুযায়ী সাজানো —
/// বিজ্ঞানে মেডিকেল/ইঞ্জিনিয়ারিং/ভার্সিটি ক/গুচ্ছ/কৃষি,
/// ব্যবসায় শিক্ষায় IBA BBA/ঢাবি গ/গুচ্ছ/অন্যান্য ভার্সিটি।
/// মানবিক যেমন ছিল তেমনই (category স্তর নেই), সাধারণ ও
/// কারিগরিতেও নেই। Category শুধু entry/filter-এর স্তর:
/// database-এর division/subject/board কিছুই বদলায় না,
/// 'সব ক্যাটাগরি'-তে আগের সব বিষয়/প্রশ্নই থাকে — কোনো
/// প্রশ্নের access ভাঙে না। [subjects] ওই পরীক্ষায় যে
/// বিষয়গুলো আসে (তাকের filter ও ক্রমের জন্য);
/// [matchTerms] প্রশ্নের board/institution/sourceLabel/
/// chapter লেখায় পরীক্ষার পরিচয় মেলানোর জন্য (Admission
/// প্রশ্নে board ফাঁকা থেকে পরিচয় chapter-এই থাকে —
/// যেমন 'GST গুচ্ছ ভর্তি পরীক্ষা…', 'ঢাকা বিশ্ববিদ্যালয়
/// গ-ইউনিট…')। [excludeTerms] থাকলে ওই পরিচয়ের প্রশ্ন
/// এই category-তে ঢুকবে না (যেমন IBA প্রশ্ন ঢাবি গ-তে নয়)।
class AdmissionCategory {
  const AdmissionCategory({
    required this.id,
    required this.division,
    required this.nameBn,
    required this.nameEn,
    required this.subjects,
    required this.matchTerms,
    this.excludeTerms = const <String>[],
  });
  final String id;
  final String division;
  final String nameBn;
  final String nameEn;
  final List<String> subjects;
  final List<String> matchTerms;
  final List<String> excludeTerms;
}

const List<AdmissionCategory> admissionCategories = <AdmissionCategory>[
  // ---- বিজ্ঞান ----
  AdmissionCategory(
    id: 'medical',
    division: 'বিজ্ঞান',
    nameBn: 'মেডিকেল (MBBS/BDS)',
    nameEn: 'Medical (MBBS/BDS)',
    subjects: <String>[
      'জীববিজ্ঞান',
      'রসায়ন',
      'পদার্থবিজ্ঞান',
      'English',
      'সাধারণ জ্ঞান',
    ],
    matchTerms: <String>[
      'medical',
      'mbbs',
      'bds',
      'dental',
      'dgme',
      'afmc',
      'মেডিকেল',
      'ডেন্টাল',
    ],
  ),
  AdmissionCategory(
    id: 'engineering',
    division: 'বিজ্ঞান',
    nameBn: 'ইঞ্জিনিয়ারিং',
    nameEn: 'Engineering',
    subjects: <String>[
      'পদার্থবিজ্ঞান',
      'রসায়ন',
      'উচ্চতর গণিত',
      'English',
    ],
    matchTerms: <String>[
      'engineering',
      'buet',
      'cuet',
      'kuet',
      'ruet',
      'ckruet',
      'butex',
      'mist',
      'iut',
      'duet',
      'ইঞ্জিনিয়ারিং',
      'বুয়েট',
      'চুয়েট',
      'কুয়েট',
      'রুয়েট',
      'বুটেক্স',
    ],
  ),
  AdmissionCategory(
    id: 'varsity_ka',
    division: 'বিজ্ঞান',
    nameBn: 'ভার্সিটি ক (ঢাবি ক)',
    nameEn: 'Varsity Ka (DU Science)',
    subjects: <String>[
      'পদার্থবিজ্ঞান',
      'রসায়ন',
      'জীববিজ্ঞান',
      'উচ্চতর গণিত',
      'বাংলা',
      'English',
      'তথ্য ও যোগাযোগ প্রযুক্তি',
      'ICT',
    ],
    matchTerms: <String>[
      'ঢাবি ক',
      'ঢাকা বিশ্ববিদ্যালয় ক',
      'ঢাকা বিশ্ববিদ্যালয়',
      'ঢাবি',
      'du ka',
      'dhaka university',
    ],
    excludeTerms: <String>['iba', 'আইবিএ', 'gst', 'গুচ্ছ'],
  ),
  AdmissionCategory(
    id: 'gst_science',
    division: 'বিজ্ঞান',
    nameBn: 'গুচ্ছ বিজ্ঞান (GST A)',
    nameEn: 'GST Science (A)',
    subjects: <String>[
      'পদার্থবিজ্ঞান',
      'রসায়ন',
      'জীববিজ্ঞান',
      'উচ্চতর গণিত',
      'বাংলা',
      'English',
      'তথ্য ও যোগাযোগ প্রযুক্তি',
      'ICT',
    ],
    matchTerms: <String>['gst', 'গুচ্ছ', 'cluster'],
    // কৃষি গুচ্ছ আলাদা category — GST-তে মিশবে না।
    excludeTerms: <String>['কৃষি', 'agriculture'],
  ),
  AdmissionCategory(
    id: 'agriculture',
    division: 'বিজ্ঞান',
    nameBn: 'কৃষি গুচ্ছ',
    nameEn: 'Agriculture Cluster',
    subjects: <String>[
      'জীববিজ্ঞান',
      'রসায়ন',
      'পদার্থবিজ্ঞান',
      'উচ্চতর গণিত',
      'English',
    ],
    matchTerms: <String>[
      'কৃষি গুচ্ছ',
      'কৃষি বিশ্ববিদ্যালয়',
      'agriculture',
      'acas',
      'bau',
    ],
  ),
  AdmissionCategory(
    id: 'varsity_science',
    division: 'বিজ্ঞান',
    nameBn: 'অন্যান্য ভার্সিটি বিজ্ঞান',
    nameEn: 'Other Varsity Science',
    subjects: <String>[
      'পদার্থবিজ্ঞান',
      'রসায়ন',
      'জীববিজ্ঞান',
      'উচ্চতর গণিত',
      'বাংলা',
      'English',
      'সাধারণ জ্ঞান',
      'তথ্য ও যোগাযোগ প্রযুক্তি',
      'ICT',
    ],
    matchTerms: <String>[
      'রাজশাহী বিশ্ববিদ্যালয়',
      'চট্টগ্রাম বিশ্ববিদ্যালয়',
      'জাহাঙ্গীরনগর বিশ্ববিদ্যালয়',
      'খুলনা বিশ্ববিদ্যালয়',
      'জগন্নাথ বিশ্ববিদ্যালয়',
      'bup',
      'ru',
      'cu',
      'ju',
      'jnu',
    ],
    excludeTerms: <String>['gst', 'গুচ্ছ', 'iba', 'আইবিএ'],
  ),
  // ---- ব্যবসায় শিক্ষা ----
  AdmissionCategory(
    id: 'iba_bba',
    division: 'ব্যবসায় শিক্ষা',
    nameBn: 'IBA BBA (ঢাবি)',
    nameEn: 'IBA BBA (DU)',
    subjects: <String>[
      'English',
      'গণিত',
      'মানসিক দক্ষতা',
      'Analytical Skill',
      'Problem Solving Skill',
      'সাধারণ জ্ঞান',
    ],
    matchTerms: <String>[
      'iba',
      'আইবিএ',
      'institute of business administration',
    ],
  ),
  AdmissionCategory(
    id: 'du_ga',
    division: 'ব্যবসায় শিক্ষা',
    nameBn: 'ঢাবি গ (FBS BBA)',
    nameEn: 'DU Ga (FBS BBA)',
    subjects: <String>[
      'বাংলা',
      'English',
      'হিসাববিজ্ঞান',
      'ব্যবসায় সংগঠন ও ব্যবস্থাপনা',
      'ফিন্যান্স, ব্যাংকিং ও বিমা',
      'উৎপাদন ব্যবস্থাপনা ও বিপণন',
      'বিপণন',
    ],
    matchTerms: <String>[
      'ঢাবি গ',
      'ঢাকা বিশ্ববিদ্যালয় গ',
      'ঢাকা বিশ্ববিদ্যালয়',
      'ঢাবি',
      'du ga',
      'fbs',
      'business studies unit',
    ],
    // IBA আলাদা পরীক্ষা — ঢাবি গ-তে মিশবে না।
    excludeTerms: <String>['iba', 'আইবিএ', 'gst', 'গুচ্ছ'],
  ),
  AdmissionCategory(
    id: 'gst_commerce',
    division: 'ব্যবসায় শিক্ষা',
    nameBn: 'গুচ্ছ ব্যবসায় (GST C)',
    nameEn: 'GST Business (C)',
    subjects: <String>[
      'বাংলা',
      'English',
      'হিসাববিজ্ঞান',
      'ব্যবসায় সংগঠন ও ব্যবস্থাপনা',
      'ফিন্যান্স, ব্যাংকিং ও বিমা',
      'উৎপাদন ব্যবস্থাপনা ও বিপণন',
      'বিপণন',
      'তথ্য ও যোগাযোগ প্রযুক্তি',
      'ICT',
    ],
    matchTerms: <String>['gst', 'গুচ্ছ', 'cluster'],
  ),
  AdmissionCategory(
    id: 'varsity_commerce',
    division: 'ব্যবসায় শিক্ষা',
    nameBn: 'অন্যান্য ভার্সিটি ব্যবসায়',
    nameEn: 'Other Varsity Business',
    subjects: <String>[
      'বাংলা',
      'English',
      'হিসাববিজ্ঞান',
      'ব্যবসায় সংগঠন ও ব্যবস্থাপনা',
      'ফিন্যান্স, ব্যাংকিং ও বিমা',
      'উৎপাদন ব্যবস্থাপনা ও বিপণন',
      'বিপণন',
      'গণিত',
      'সাধারণ জ্ঞান',
    ],
    matchTerms: <String>[
      'রাজশাহী বিশ্ববিদ্যালয়',
      'চট্টগ্রাম বিশ্ববিদ্যালয়',
      'জাহাঙ্গীরনগর বিশ্ববিদ্যালয়',
      'খুলনা বিশ্ববিদ্যালয়',
      'জগন্নাথ বিশ্ববিদ্যালয়',
      'bup',
      'ru',
      'cu',
      'ju',
      'jnu',
    ],
    excludeTerms: <String>[
      'iba',
      'আইবিএ',
      'gst',
      'গুচ্ছ',
      'ঢাকা বিশ্ববিদ্যালয়',
      'ঢাবি',
    ],
  ),
  AdmissionCategory(id:'du_kha',division:'মানবিক',nameBn:'ঢাবি খ (মানবিক)',nameEn:'DU Kha (Arts)',subjects:<String>['বাংলা','English','সাধারণ জ্ঞান','ICT','তথ্য ও যোগাযোগ প্রযুক্তি'],matchTerms:<String>['ঢাবি খ','ঢাকা বিশ্ববিদ্যালয় খ','du kha'],excludeTerms:<String>['iba','আইবিএ','gst','গুচ্ছ']),
  AdmissionCategory(id:'gst_humanities',division:'মানবিক',nameBn:'গুচ্ছ মানবিক (GST B)',nameEn:'GST Humanities (B)',subjects:<String>['বাংলা','English','সাধারণ জ্ঞান','ICT','তথ্য ও যোগাযোগ প্রযুক্তি'],matchTerms:<String>['gst','গুচ্ছ','cluster']),
  AdmissionCategory(id:'varsity_humanities',division:'মানবিক',nameBn:'অন্যান্য ভার্সিটি মানবিক',nameEn:'Other Varsity Arts',subjects:<String>['বাংলা','English','সাধারণ জ্ঞান','ICT','তথ্য ও যোগাযোগ প্রযুক্তি'],matchTerms:<String>['রাজশাহী বিশ্ববিদ্যালয়','চট্টগ্রাম বিশ্ববিদ্যালয়','জাহাঙ্গীরনগর বিশ্ববিদ্যালয়','খুলনা বিশ্ববিদ্যালয়','জগন্নাথ বিশ্ববিদ্যালয়'],excludeTerms:<String>['iba','আইবিএ','gst','গুচ্ছ','ঢাকা বিশ্ববিদ্যালয়','ঢাবি']),
];

/// বিভাগের Admission category তালিকা; মানবিক/সাধারণ/
/// কারিগরিতে ফাঁকা (আগের মতোই, category স্তর নেই)।
List<AdmissionCategory> admissionCategoriesFor(String division) {
  final String d = canonicalDivision(division);
  if (d.isEmpty) return List<AdmissionCategory>.of(admissionCategories);
  return admissionCategories
      .where((AdmissionCategory c) => c.division == d)
      .toList();
}

AdmissionCategory? admissionCategoryById(String id) {
  for (final AdmissionCategory c in admissionCategories) {
    if (c.id == id) return c;
  }
  return null;
}

/// বিষয়টা এই category-র পরীক্ষায় আসে কিনা (তাকের filter)।
bool admissionSubjectInCategory(String subject, AdmissionCategory category) =>
    category.subjects.contains(canonicalSubject(subject).trim());

// fj audit P23: regex একবারই, term normalize cache।
final RegExp _admissionNormRe = RegExp(r'[^a-z0-9\u0980-\u09ff]+');
final Map<String, String> _admissionTermCache = <String, String>{};

String _admissionMatchText(String raw) =>
    ' ${raw.toLowerCase().replaceAll(_admissionNormRe, ' ').trim()} ';

bool _admissionTermHit(String paddedText, String term) {
  final String t = _admissionTermCache.putIfAbsent(
      term, () => _admissionMatchText(term).trim());
  return t.isNotEmpty && paddedText.contains(' $t ');
}

/// প্রশ্নের পরিচয় (board/institution/sourceLabel/chapter)
/// এই category-র পরীক্ষার কিনা। ফাঁকা/অজানা category =
/// সব প্রশ্নই (access কখনো ভাঙবে না); পরিচয়হীন প্রশ্ন
/// কোনো নির্দিষ্ট category-তে মিলবে না — সেটা 'সব
/// ক্যাটাগরি'-তেই থাকে, হারায় না।
bool admissionQuestionMatchesCategory(
  String categoryId, {
  String board = '',
  String institution = '',
  String sourceLabel = '',
  String chapter = '',
}) {
  if (categoryId.isEmpty) return true;
  final AdmissionCategory? category = admissionCategoryById(categoryId);
  if (category == null) return true;
  final String text =
      _admissionMatchText('$board $institution $sourceLabel $chapter');
  if (text.trim().isEmpty) return false;
  for (final String term in category.excludeTerms) {
    if (_admissionTermHit(text, term)) return false;
  }
  for (final String term in category.matchTerms) {
    if (_admissionTermHit(text, term)) return true;
  }
  return false;
}


/// fg (akter, 2026-12-30): Admission-এ chapter তালিকায়
/// আসল অধ্যায় আর বিশ্ববিদ্যালয়/সালের প্রশ্নপত্র (chapter
/// field-এই 'ঢাকা বিশ্ববিদ্যালয় ক ইউনিট ভর্তি পরীক্ষা
/// ২০১৭-১৮', 'GST গুচ্ছ ভর্তি পরীক্ষা…' জাতীয় নাম) মিশে
/// ছিল। এই একটাই root check দিয়ে দুই ভাগ: অধ্যায়ভিত্তিক
/// বনাম বিশ্ববিদ্যালয়/সালভিত্তিক। কোনো প্রশ্ন বাদ নয় —
/// মিল না হলে অধ্যায়ের ভাগেই থাকে।
const List<String> _admissionUniversityTerms = <String>[
  'ভর্তি পরীক্ষা',
  'বিশ্ববিদ্যালয়',
  'ইউনিট',
  'গুচ্ছ',
  'মেডিকেল',
  'ডেন্টাল',
  'বুয়েট',
  'চুয়েট',
  'কুয়েট',
  'রুয়েট',
  'বুটেক্স',
  'gst',
  'mbbs',
  'bds',
  'buet',
  'cuet',
  'kuet',
  'ruet',
  'butex',
  'iut',
  'admission test',
];

bool isAdmissionUniversityChapter(String chapter) {
  final String c = chapter.toLowerCase();
  for (final String t in _admissionUniversityTerms) {
    if (c.contains(t)) return true;
  }
  return false;
}

/// বিশ্ববিদ্যালয়/সাল chapter থেকে সাল (২০১৭-১৮ / 2017-18
/// দুই রূপই); না থাকলে 0।
int admissionChapterYear(String chapter) {
  const Map<String, String> bn = <String, String>{
    '০': '0', '১': '1', '২': '2', '৩': '3', '৪': '4',
    '৫': '5', '৬': '6', '৭': '7', '৮': '8', '৯': '9',
  };
  final String ascii = chapter.split('').map((String e) => bn[e] ?? e).join();
  final RegExpMatch? m = RegExp(r'(19|20)\d\d').firstMatch(ascii);
  return m == null ? 0 : int.parse(m.group(0)!);
}

/// Group শিরোনাম: সাল/সেট/ভর্তি পরীক্ষা অংশ বাদ দিয়ে
/// বিশ্ববিদ্যালয়+ইউনিটের নামটাই ('ঢাকা বিশ্ববিদ্যালয়
/// ‘ক’ ইউনিট')। ফাঁকা হলে পুরো নামটাই।
String admissionUniversityGroup(String chapter) {
  String g = chapter
      .replaceAll(RegExp(r'[০-৯0-9]{4}\s*[-–—/]\s*[০-৯0-9]{2,4}'), '')
      .replaceAll(RegExp(r'\(সেট[^)]*\)'), '')
      .replaceAll(RegExp(r'সেট\s*[-:]?\s*[০-৯0-9a-zA-Z]+'), '')
      .replaceAll('ভর্তি পরীক্ষা', '')
      .replaceAll(RegExp(r'[:;]\s*$'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  g = g.replaceAll(RegExp(r'[\s:;,\-–—]+$'), '').trim();
  return g.isEmpty ? chapter.trim() : g;
}

/// SSC (ভোকেশনাল) কারিগরির নিজস্ব বিষয় — BTEB প্রবিধান
/// ২০২৫ (যাচাই 2026-12-30): দশম শ্রেণির -২ বিষয় আগে
/// (SSC চূড়ান্ত বছর), তারপর নবম শ্রেণির -১ বিষয়, ধর্মের
/// সব রূপ, ঐচ্ছিক বিষয়, আর ২৯টি ট্রেড। আগে মাত্র ১১টি
/// ছিল — বাকি ট্রেড/বিষয়ের বই কারিগরি tab/filter/Auto
/// থেকে হারাত। ট্রেড-১..৪ আলাদা নাম নয়, ট্রেডের নামেই
/// প্রশ্ন থাকে বলে ট্রেড নামই তালিকায়।
const List<String> karigariSubjects = <String>[
  'বাংলা-২',
  'ইংরেজি-২',
  'গণিত-২',
  'বাংলাদেশ ও বিশ্বপরিচয়-২',
  'পদার্থবিজ্ঞান-২',
  'রসায়ন-২',
  'কম্পিউটার অ্যাপ্লিকেশন-২',
  'আত্মকর্মসংস্থান ও ব্যবসায় উদ্যোগ',
  'ইসলাম শিক্ষা-২',
  'হিন্দুধর্ম শিক্ষা-২',
  'খ্রিস্টধর্ম শিক্ষা-২',
  'বৌদ্ধধর্ম শিক্ষা-২',
  'উচ্চতর গণিত-২',
  'কৃষি শিক্ষা-২',
  'জীববিজ্ঞান-২',
  'বেসিক ট্রেড-২',
  'বাংলা-১',
  'ইংরেজি-১',
  'গণিত-১',
  'বাংলাদেশ ও বিশ্বপরিচয়-১',
  'পদার্থবিজ্ঞান-১',
  'রসায়ন-১',
  'কম্পিউটার অ্যাপ্লিকেশন-১',
  'ইঞ্জিনিয়ারিং ড্রইং',
  'ইসলাম শিক্ষা-১',
  'হিন্দুধর্ম শিক্ষা-১',
  'খ্রিস্টধর্ম শিক্ষা-১',
  'বৌদ্ধধর্ম শিক্ষা-১',
  'উচ্চতর গণিত-১',
  'কৃষি শিক্ষা-১',
  'জীববিজ্ঞান-১',
  'বেসিক ট্রেড-১',
  // ২৯টি ট্রেড (প্রবিধান ২০২৫)।
  'এগ্রোবেসড ফুড',
  'জেনারেল ইলেকট্রনিক্স',
  'বিল্ডিং মেইনটেন্যান্স',
  'উড ওয়ার্কিং',
  'সিভিল ড্রাফটিং উইথ ক্যাড',
  'মেকানিক্যাল ড্রাফটিং উইথ ক্যাড',
  'ডাইং প্রিন্টিং অ্যান্ড ফিনিশিং',
  'ইলেকট্রিক্যাল মেইনটেন্যান্স ওয়ার্কস',
  'ফার্ম মেশিনারি',
  'ফিস কালচার অ্যান্ড ব্রিডিং',
  'ফুড প্রসেসিং অ্যান্ড প্রিজারভেশন',
  'জেনারেল মেকানিক্স',
  'লাইভস্টক রিয়ারিং অ্যান্ড ফার্মিং',
  'পোল্ট্রি রিয়ারিং অ্যান্ড ফার্মিং',
  'এপারেল ম্যানুফেকচারিং বেসিকস',
  'মেশিন অপারেশন বেসিকস',
  'অটোমোবাইল এন্ড অটো-ইলেকট্রিক বেসিকস',
  'সিভিল কন্সট্রাকশন এন্ড সেফটি',
  'আইটি সাপোর্ট এন্ড আইওটি বেসিকস',
  'পেশেন্ট কেয়ার টেকনিক',
  'জেনারেল ইলেকট্রিক্যাল ওয়ার্কস',
  'প্লাম্বিং অ্যান্ড পাইপ ফিটিং',
  'রেফ্রিজারেশন অ্যান্ড এয়ারকন্ডিশনিং',
  'ফ্রুট অ্যান্ড ভেজিটেবল কাল্টিভেশন',
  'উইভিং',
  'ওয়েল্ডিং অ্যান্ড ফেব্রিকেশন',
  'আর্কিটেকচারাল ড্রাফটিং উইথ অটোক্যাড',
  'নিটিং',
  'শ্রিম্প কালচার অ্যান্ড ব্রিডিং',
];

/// HSC (বিএমটি/বিএম) কারিগরির নিজস্ব বিষয় — BTEB
/// প্রবিধান ২০২২ (যাচাই 2026-12-30): দ্বাদশের -২ আগে,
/// তারপর একাদশের -১, তারপর ৫ স্পেশালাইজেশন/ঐচ্ছিক।
/// আগে এখানে সাধারণ HSC-র বাংলা ১ম/২য় পত্র, English
/// 1st/2nd Paper, ICT, হিসাববিজ্ঞান ১ম/২য় পত্র ছিল —
/// বিএমটিতে ওই নামে কোনো বিষয়ই নেই।
const List<String> karigariHscSubjects = <String>[
  'বাংলা-২',
  'ইংরেজি-২',
  'কম্পিউটার অফিস অ্যাপ্লিকেশন-২',
  'বিজনেস ইংলিশ এন্ড কমিউনিকেশন',
  'হিসাববিজ্ঞান নীতি ও প্রয়োগ-২',
  'অফিস ম্যানেজমেন্ট',
  'ব্যবসায় সংগঠন ও ব্যবস্থাপনা-২',
  'মার্কেটিং নীতি ও প্রয়োগ-২',
  'বাংলা-১',
  'ইংরেজি-১',
  'কম্পিউটার অফিস অ্যাপ্লিকেশন-১',
  'ব্যবসায় গণিত ও পরিসংখ্যান',
  'হিসাববিজ্ঞান নীতি ও প্রয়োগ-১',
  'অর্থনীতি ও বাণিজ্যিক ভূগোল',
  'ব্যবসায় সংগঠন ও ব্যবস্থাপনা-১',
  'মার্কেটিং নীতি ও প্রয়োগ-১',
  // স্পেশালাইজেশন (নৈর্বাচনিক) + ঐচ্ছিক রূপ।
  'কম্পিউটারাইজড একাউন্টিং সিস্টেম-১',
  'কম্পিউটারাইজড একাউন্টিং সিস্টেম-২',
  'ফাইন্যান্সিয়াল প্রাকটিসেস-১',
  'ফাইন্যান্সিয়াল প্রাকটিসেস-২',
  'ডিজিটাল টেকনোলজি ইন বিজনেস-১',
  'ডিজিটাল টেকনোলজি ইন বিজনেস-২',
  'ই-বিজনেস',
  'ই-মার্কেটিং',
  'হিউম্যান রিসোর্স ডেভেলপমেন্ট-১',
  'হিউম্যান রিসোর্স ডেভেলপমেন্ট-২',
  'ফিন্যান্সিয়াল কাস্টমার সার্ভিসেস-১',
  'ফিন্যান্সিয়াল কাস্টমার সার্ভিসেস-২',
  'হিউম্যান রিসোর্স ম্যানেজমেন্ট-১',
  'হিউম্যান রিসোর্স ম্যানেজমেন্ট-২',
];

/// HSC বিএমটি স্পেশালাইজেশন/ঐচ্ছিকের মূল নাম (-১/-২
/// ছাড়া database-এ থাকলেও কারিগরি বলে চিনতে হবে)।
const Set<String> karigariHscSpecializationBases = <String>{
  'কম্পিউটারাইজড একাউন্টিং সিস্টেম',
  'ফাইন্যান্সিয়াল প্রাকটিসেস',
  'ডিজিটাল টেকনোলজি ইন বিজনেস',
  'ই-বিজনেস',
  'ই-মার্কেটিং',
  'হিউম্যান রিসোর্স ডেভেলপমেন্ট',
  'ফিন্যান্সিয়াল কাস্টমার সার্ভিসেস',
  'হিউম্যান রিসোর্স ম্যানেজমেন্ট',
};

/// কারিগরি ইংরেজি বিষয় (ইংরেজি-১/-২, English-1/-2) —
/// সাধারণ SSC/HSC English 1st/2nd Paper নয়, BTEB-র
/// নিজস্ব pattern (চূড়ান্ত ৬০, ধারাবাহিক ৪০ মিলে ১০০)।
bool isKarigariEnglishSubject(String subject) {
  final String t = canonicalSubject(subject).trim().toLowerCase();
  return t == 'ইংরেজি-১' ||
      t == 'ইংরেজি-২' ||
      t == 'ইংরেজি-1' ||
      t == 'ইংরেজি-2' ||
      t == 'english-1' ||
      t == 'english-2';
}

/// কারিগরি বিষয়ের চূড়ান্ত (বোর্ড) তত্ত্বীয় পূর্ণমান।
/// নিয়ম (SSC প্রবিধান ২০২৫ / HSC বিএমটি প্রবিধান ২০২২):
/// তত্ত্বীয় নম্বরের ৬০% চূড়ান্ত পরীক্ষায়, ৪০% ধারাবাহিক
/// মূল্যায়নে। তাই ১০০ তত্ত্বীয় → বোর্ড paper ৬০, ৭৫ → ৪৫,
/// ৫০ → ৩০। শুধু ব্যবহারিক বিষয়ে তত্ত্বীয় paper নেই (০)।
/// অজানা বিষয়ে null — বানানো পূর্ণমান নয়।
int? karigariFinalTheoryMarks(int classNo, String subject) {
  final int c = normalizeClassNo(classNo);
  final String t = canonicalSubject(subject).trim();
  if (c == 9) {
    const Set<String> theory100 = <String>{
      'বাংলা-১',
      'বাংলা-২',
      'ইংরেজি-১',
      'ইংরেজি-২',
      'গণিত-১',
      'গণিত-২',
      'ইসলাম শিক্ষা-১',
      'ইসলাম শিক্ষা-২',
      'হিন্দুধর্ম শিক্ষা-১',
      'হিন্দুধর্ম শিক্ষা-২',
      'খ্রিস্টধর্ম শিক্ষা-১',
      'খ্রিস্টধর্ম শিক্ষা-২',
      'বৌদ্ধধর্ম শিক্ষা-১',
      'বৌদ্ধধর্ম শিক্ষা-২',
    };
    if (theory100.contains(t)) return 60;
    const Set<String> theory75 = <String>{
      'উচ্চতর গণিত-১',
      'উচ্চতর গণিত-২',
      'কৃষি শিক্ষা-১',
      'কৃষি শিক্ষা-২',
      'জীববিজ্ঞান-১',
      'জীববিজ্ঞান-২',
      'বেসিক ট্রেড-১',
      'বেসিক ট্রেড-২',
    };
    if (theory75.contains(t)) return 45;
    const Set<String> theory50 = <String>{
      'বাংলাদেশ ও বিশ্বপরিচয়-১',
      'বাংলাদেশ ও বিশ্বপরিচয়-২',
      'পদার্থবিজ্ঞান-১',
      'পদার্থবিজ্ঞান-২',
      'রসায়ন-১',
      'রসায়ন-২',
      'আত্মকর্মসংস্থান ও ব্যবসায় উদ্যোগ',
    };
    if (theory50.contains(t)) return 30;
    const Set<String> practicalOnly = <String>{
      'কম্পিউটার অ্যাপ্লিকেশন-১',
      'কম্পিউটার অ্যাপ্লিকেশন-২',
      'ইঞ্জিনিয়ারিং ড্রইং',
    };
    if (practicalOnly.contains(t)) return 0;
    // ট্রেড: তত্ত্বীয় ১০০ (চূড়ান্ত ৬০) + ব্যবহারিক ১০০।
    if (karigariSubjects.contains(t)) return 60;
    return null;
  }
  if (c == 11) {
    const Set<String> theory50 = <String>{
      'কম্পিউটার অফিস অ্যাপ্লিকেশন-১',
      'কম্পিউটার অফিস অ্যাপ্লিকেশন-২',
    };
    if (theory50.contains(t)) return 30;
    const Set<String> theory75 = <String>{
      'ব্যবসায় গণিত ও পরিসংখ্যান',
      'হিসাববিজ্ঞান নীতি ও প্রয়োগ-১',
      'হিসাববিজ্ঞান নীতি ও প্রয়োগ-২',
      'বিজনেস ইংলিশ এন্ড কমিউনিকেশন',
      'অফিস ম্যানেজমেন্ট',
    };
    if (theory75.contains(t)) return 45;
    if (karigariHscSubjects.contains(t) ||
        karigariHscSpecializationBases.contains(t)) {
      return 60;
    }
    return null;
  }
  return null;
}

final Set<String> _ffKarigariLower = <String>{
  for (final String k in karigariSubjects) k.toLowerCase(),
  for (final String k in karigariHscSubjects) k.toLowerCase(),
};

bool isKarigariSubject(String subject) {
  final bool? hit = _ffKarigariSubjectCache[subject];
  if (hit != null) return hit;
  final bool out = _isKarigariSubjectUncached(subject);
  if (_ffKarigariSubjectCache.length > 512) {
    _ffKarigariSubjectCache.clear();
  }
  _ffKarigariSubjectCache[subject] = out;
  return out;
}

bool _isKarigariSubjectUncached(String subject) {
  final String t = canonicalSubject(subject).trim();
  if (karigariSubjects.contains(t) ||
      karigariHscSubjects.contains(t) ||
      karigariHscSpecializationBases.contains(t)) {
    return true;
  }
  if (isKarigariEnglishSubject(t)) return true;
  // '-1'/'-2'/' ১'/' ২' রূপ আর ট্রেড নামের case ভেদও
  // কারিগরি — শেষের ' ২' আগে মিলত না, ওই বই কারিগরি
  // tab/filter থেকে হারাত।
  final String flat = t
      .replaceAll('1', '১')
      .replaceAll('2', '২')
      .toLowerCase()
      .replaceAll(_ffKarigariSuffixRe, r'-$1');
  return _ffKarigariLower.contains(flat);
}

/// ক্লাসের সব বিভাগের সব বিষয় একসঙ্গে (সূত্র/download/author/
/// shelf হিসাবের জন্য) — কোনো বিভাগের বই বাদ নয়।
List<String> allSubjectsFor(int classNo) {
  final int c = normalizeClassNo(classNo);
  final Set<String> out = <String>{};
  if (c <= 8) {
    out.addAll(subjectsFor(c, ''));
  } else {
    for (final String d in divisions) {
      out.addAll(subjectsFor(c, d));
    }
  }
  // English Version নামও — নাহলে EV বইয়ের প্রশ্ন/সূত্র
  // author/download/shelf হিসাবে বাদ পড়ত (count কম)।
  final List<String> base = out.toList();
  for (final String sub in base) {
    final String? ev = englishVersionName(sub);
    if (ev != null) out.add(ev);
  }
  if (base.contains('তথ্য ও যোগাযোগ প্রযুক্তি')) out.add('ICT');
  return out.toList();
}

/// যেসব বিষয় একাধিক বিভাগে পড়ানো হয় কিন্তু প্রশ্ন database-এ
/// একবারই (এক বিভাগের নামে) তোলা থাকে। key: 'classNo|subject',
/// value: যেসব বিভাগে বিষয়টা দেখাবে। যেমন SSC বিজ্ঞান মানবিক
/// নামে তোলা থাকলেও ব্যবসায় শিক্ষাতেও দেখাবে; কৃষি শিক্ষা
/// বিজ্ঞান/মানবিক/ব্যবসায় তিন বিভাগেই দেখাবে।
const Map<String, List<String>> sharedSubjectDivisions = <String, List<String>>{
  '9|বিজ্ঞান': <String>['মানবিক', 'ব্যবসায় শিক্ষা'],
  '9|কৃষি শিক্ষা': <String>['বিজ্ঞান', 'মানবিক', 'ব্যবসায় শিক্ষা'],
  // সাধারণ বিষয় সব বিভাগেই দেখাবে (database-এ 'সাধারণ' নামে থাকলেও)।
  '9|বাংলা ১ম পত্র': <String>['সাধারণ', 'বিজ্ঞান', 'মানবিক', 'ব্যবসায় শিক্ষা'],
  '9|বাংলা ২য় পত্র': <String>[
    'সাধারণ',
    'বিজ্ঞান',
    'মানবিক',
    'ব্যবসায় শিক্ষা'
  ],
  '9|English 1st Paper': <String>[
    'সাধারণ',
    'বিজ্ঞান',
    'মানবিক',
    'ব্যবসায় শিক্ষা'
  ],
  '9|English 2nd Paper': <String>[
    'সাধারণ',
    'বিজ্ঞান',
    'মানবিক',
    'ব্যবসায় শিক্ষা'
  ],
  '9|গণিত': <String>['সাধারণ', 'বিজ্ঞান', 'মানবিক', 'ব্যবসায় শিক্ষা'],
  '9|তথ্য ও যোগাযোগ প্রযুক্তি': <String>[
    'সাধারণ',
    'বিজ্ঞান',
    'মানবিক',
    'ব্যবসায় শিক্ষা'
  ],
  '11|বাংলা ১ম পত্র': <String>[
    'সাধারণ',
    'বিজ্ঞান',
    'মানবিক',
    'ব্যবসায় শিক্ষা'
  ],
  '11|বাংলা ২য় পত্র': <String>[
    'সাধারণ',
    'বিজ্ঞান',
    'মানবিক',
    'ব্যবসায় শিক্ষা'
  ],
  '11|English 1st Paper': <String>[
    'সাধারণ',
    'বিজ্ঞান',
    'মানবিক',
    'ব্যবসায় শিক্ষা'
  ],
  '11|English 2nd Paper': <String>[
    'সাধারণ',
    'বিজ্ঞান',
    'মানবিক',
    'ব্যবসায় শিক্ষা'
  ],
  '11|তথ্য ও যোগাযোগ প্রযুক্তি': <String>[
    'সাধারণ',
    'বিজ্ঞান',
    'মানবিক',
    'ব্যবসায় শিক্ষা'
  ],
};

/// [subject]-এর প্রশ্ন (database-এ [storedDivision] নামে তোলা)
/// [wantDivision] বিভাগে দেখাবে কিনা। সাধারণ বিষয়ে বিভাগ
/// হুবহু মিলতে হবে; shared বিষয়ে দুটোই তালিকার ভিতরে থাকলেই হবে।
/// সব বিভাগের common বিষয় (akter, ২০২৬-১২-২৪): বাধ্যতামূলক
/// বাংলা/English/ICT/গণিত + ঐচ্ছিক কৃষি শিক্ষা, গার্হস্থ্য
/// বিজ্ঞান ইত্যাদি যেকোনো বিভাগের ছাত্র নিতে পারে — তাই
/// বিজ্ঞান/মানবিক/ব্যবসায় সব বিভাগেই দেখাবে।
bool isCommonDivisionSubject(String subject, {int classNo = 9}) {
  String base = canonicalSubject(subject).trim();
  for (final String suffix in const <String>[
    ' ১ম পত্র',
    ' ২য় পত্র',
    ' 1st Paper',
    ' 2nd Paper',
  ]) {
    if (base.endsWith(suffix)) {
      base = base.substring(0, base.length - suffix.length).trim();
      break;
    }
  }
  const Set<String> common = <String>{
    'বাংলা',
    'English',
    'ইংরেজি',
    'তথ্য ও যোগাযোগ প্রযুক্তি',
    'ICT',
    'গণিত',
    'কৃষি শিক্ষা',
    'গার্হস্থ্য বিজ্ঞান',
    'চারু ও কারুকলা',
    'শারীরিক শিক্ষা',
    'ক্যারিয়ার শিক্ষা',
    'কর্ম ও জীবনমুখী শিক্ষা',
    'পরিসংখ্যান',
    'সাধারণ জ্ঞান',
  };
  if (common.contains(base)) return true;
  // ধর্ম/আরবি/পালি/সংস্কৃত SSC পর্যন্ত সবার; HSC-তে
  // ইসলাম শিক্ষা মানবিকের বিষয়, বিজ্ঞান/ব্যবসায়ে নয়।
  if (normalizeClassNo(classNo) <= 9) {
    return const <String>{
      'ইসলাম শিক্ষা',
      'হিন্দুধর্ম শিক্ষা',
      'বৌদ্ধধর্ম শিক্ষা',
      'খ্রিস্টধর্ম শিক্ষা',
      'আরবি',
      'পালি',
      'সংস্কৃত',
    }.contains(base);
  }
  return false;
}

bool subjectVisibleInDivision(
    int classNo, String subject, String storedDivision, String wantDivision) {
  // ee: দুই পাশেই canonical — 'কারিগরি বোর্ড'/'Technical' নামে
  // তোলা প্রশ্নও কারিগরিতে দেখাবে, অন্য বিভাগের variant-ও।
  final String want = canonicalDivision(wantDivision);
  // বিভাগ বাছা না থাকলে (সব বিভাগ) সবকিছুই access পাবে।
  if (want.isEmpty) return true;
  String stored = canonicalDivision(storedDivision);
  if (stored.isEmpty) stored = 'সাধারণ';
  if (stored == want) return true;
  // কারিগরি leak guard: common বিষয় বলে কারিগরির প্রশ্ন
  // সাধারণ/বিজ্ঞান বিভাগে, বা সাধারণ বিভাগের সব common
  // বই কারিগরিতে ঢুকবে না। কারিগরিতে শুধু তার নিজের
  // তালিকার বিষয় (নিচে), কারিগরি থেকে বাইরে কিছুই নয়।
  if (stored == kKarigariDivision && want != kKarigariDivision) {
    return false;
  }
  if (want == kKarigariDivision &&
      !isKarigariSubject(subject) &&
      !subjectsFor(classNo, kKarigariDivision)
          .contains(canonicalSubject(subject).trim())) {
    return false;
  }
  // কারিগরির নিজস্ব বিষয় (-২/ট্রেড) অন্য বিভাগে ঢুকবে না,
  // আর কারিগরিতে ওই বিষয় যেকোনো stored বিভাগেই দেখাবে
  // (database-এ সাধারণ নামে তোলা থাকলেও হারাবে না)।
  if (isKarigariSubject(subject)) return want == kKarigariDivision;
  if (want == kKarigariDivision &&
      subjectsFor(classNo, kKarigariDivision)
          .contains(canonicalSubject(subject).trim())) {
    return true;
  }
  // Common/ঐচ্ছিক বিষয় সব বিভাগে (database-এ যেকোনো
  // বিভাগের নামে তোলা থাকলেও)।
  if (isCommonDivisionSubject(subject, classNo: classNo)) return true;
  final List<String>? shared =
      sharedSubjectDivisions['${normalizeClassNo(classNo)}|$subject'];
  if (shared != null && shared.contains(stored) && shared.contains(want)) {
    return true;
  }
  // Database-এ 'সাধারণ' নামে তোলা বিভাগীয় বিষয় (যেমন
  // মানবিকের অর্থনীতি) শুধু তার নিজের বিভাগেই দেখাবে —
  // আগে এই সাধারণ row-এর জন্যই সব বিষয় সব বিভাগে
  // দেখাত (akter, ২০২৬-১২-২৪)। নিজের বিভাগ = ওই
  // বিভাগের বিষয়-তালিকায় নাম আছে।
  if (stored == 'সাধারণ' &&
      subjectsFor(classNo, want).contains(canonicalSubject(subject).trim())) {
    return true;
  }
  return false;
}

/// ক্লাসের তালিকা: ক্লাস ১-৮ আলাদা, তারপর SSC, তারপর HSC।
/// (ক্লাস ১-২ আগে বাদ ছিল, akter-এর কথায় ২০২৬-১২-১৮ আবার যোগ।)
/// ভিতরে SSC = 9, HSC = 11 হিসেবে থাকে (database-এর class_no-ও তাই);
/// পুরনো 10 এলে SSC (9), 12 এলে HSC (11) ধরা হয়।
/// Home tile, filter, search, auto, self-test, dashboard — সবাই
/// এই তালিকা থেকেই ক্লাস পায়, তাই এখানে বদলালেই সব জায়গায় বদলায়।
/// Admission = 13 (HSC-র পরে, ভর্তি পরীক্ষার প্রশ্নের জন্য)।

/// একই বিষয়ের ভিন্ন বানান/নাম এক নামে আনে, যাতে প্রশ্ন দুই
/// বিষয়ে ভাগ হয়ে 'Coming' না দেখায়। Database-এর পুরনো row-ও
/// পড়ার সময় এই নামে মিলে যায়।
String canonicalSubject(String subject) {
  final String t = subject.trim();
  const Map<String, String> alias = <String, String>{
    'খ্রিষ্টধর্ম শিক্ষা': 'খ্রিস্টধর্ম শিক্ষা',
    'খ্রীষ্টধর্ম শিক্ষা': 'খ্রিস্টধর্ম শিক্ষা',
    'বৌদ্ধ ধর্ম শিক্ষা': 'বৌদ্ধধর্ম শিক্ষা',
    'হিন্দু ধর্ম শিক্ষা': 'হিন্দুধর্ম শিক্ষা',
    'English for Today': 'English',
    'প্রাথমিক গণিত': 'গণিত',
    'প্রাথমিক বিজ্ঞান': 'বিজ্ঞান',
  };
  return alias[t] ?? t;
}

/// অধ্যায়ের নাম মিলবে কিনা। Database-এ অধ্যায়ের পুরো নাম থাকে
/// ('অধ্যায় ১: গুণ ও ভাগ'), কিন্তু cache ফাঁকা থাকলে অধ্যায়ের
/// তালিকায় সাধারণ নাম আসে ('অধ্যায় ১') — হুবহু মিল খুঁজলে
/// সরাসরি অধ্যায়ে ঢুকলেই 'কোনো প্রশ্ন নাই' দেখাত, অথচ
/// filter বদলে সব অধ্যায় করলে প্রশ্ন আসত (akter, Class Five
/// গণিত, ২০২৬-১২-২২)। তাই সীমানা (:, ফাঁকা, -) ধরে prefix
/// মিলও চলবে, দুই দিকেই; 'অধ্যায় ১' কিন্তু 'অধ্যায় ১০'-এর
/// সঙ্গে মিলবে না (পরের অক্ষর সংখ্যা, সীমানা নয়)।
/// অধ্যায় নামের সংখ্যা এক রূপে: পাঠ ১ আর পাঠ 1 একই অধ্যায়
/// (Class 3 বাংলা বাংলা সংখ্যা, Class 4 English সংখ্যা —
/// akter, 2026-12-25)। মিল/duplicate দুটোতেই এটা চলবে।
String normalizeChapterDigits(String name) {
  final String? hit = _ffNormalizeChapterCache[name];
  if (hit != null) return hit;
  const Map<int, int> bn = <int, int>{
    0x09E6: 0x30, // ০
    0x09E7: 0x31,
    0x09E8: 0x32,
    0x09E9: 0x33,
    0x09EA: 0x34,
    0x09EB: 0x35,
    0x09EC: 0x36,
    0x09ED: 0x37,
    0x09EE: 0x38,
    0x09EF: 0x39, // ৯
  };
  final String t = name.trim();
  // ff #27: ১০টা replaceAll-এর বদলে এক pass।
  final String out = String.fromCharCodes(
      t.codeUnits.map((int u) => bn[u] ?? u));
  return _ffCached(_ffNormalizeChapterCache, name, out);
}

bool chapterMatches(String stored, String filter) {
  final String a = normalizeChapterDigits(stored);
  final String b = normalizeChapterDigits(filter);
  if (b.isEmpty) return true;
  if (a == b) return true;
  // গদ্য/পদ্য prefix: stored 'সাহিত্য (গদ্য): সুভা — লেখক'
  // vs filter 'গদ্য: সুভা' / 'সুভা' / 'গদ্য সুভা' মিলবে,
  // কিন্তু গদ্য আর পদ্য একে অন্যের সঙ্গে মিলবে না।
  (String, String)? goddoPoddo(String x) {
    final RegExpMatch? m = _ffGoddoPoddoRe.firstMatch(x.trim());
    if (m == null) return null;
    String title = m.group(2)!.trim();
    // লেখকের নাম অংশ (' — রবীন্দ্রনাথ ঠাকুর') title নয়।
    title = title.split(_ffAuthorSplitRe).first.trim();
    return title.isEmpty ? null : (m.group(1)!, title);
  }

  final (String, String)? ga = goddoPoddo(a);
  final (String, String)? gb = goddoPoddo(b);
  if (ga != null || gb != null) {
    final String titleA =
        ga?.$2 ?? a.split(_ffAuthorSplitRe).first.trim();
    final String titleB =
        gb?.$2 ?? b.split(_ffAuthorSplitRe).first.trim();
    final bool kindOk = ga == null || gb == null || ga.$1 == gb.$1;
    if (kindOk &&
        (titleA == titleB ||
            titleA.startsWith('$titleB ') ||
            titleA.startsWith('$titleB:') ||
            titleB.startsWith('$titleA ') ||
            titleB.startsWith('$titleA:'))) {
      return true;
    }
    // দুই পাশেই গদ্য/পদ্য থাকলে kind/title না মিললে
    // নিচের generic contains-এ ভুল match নয়।
    if (ga != null && gb != null) return false;
  }
  bool boundary(String longer, String shorter) {
    if (longer.length <= shorter.length || !longer.startsWith(shorter)) {
      return false;
    }
    final String next = longer[shorter.length];
    if (!': -–—।('.contains(next)) return false;
    // eh: plain topic-এর পরের '(...)' আলাদা অধ্যায়
    // ('পরিমিতি' ≠ 'পরিমিতি (ঘনবস্তু)'); নম্বরওয়ালা
    // অধ্যায়ের subtitle ('Chapter 1 (Intro)') আগের মতোই।
    if (next == '(' && !_ffDigitEndRe.hasMatch(shorter.trim())) {
      return false;
    }
    return true;
  }

  if (boundary(a, b) || boundary(b, a)) return true;
  // eg root access: plain topic ('পরিমিতি', 'পরিমিতি (ঘনবস্তু)')
  // vs full name ('অধ্যায় ১৬: পরিমিতি') দুই দিকেই মিলবে।
  String topicOf(String x) {
    final int i = x.indexOf(':');
    return (i >= 0 ? x.substring(i + 1) : x).trim();
  }

  final String ta = topicOf(a), tb = topicOf(b);
  if (ta.isNotEmpty && tb.isNotEmpty) {
    // eh: topic-এর parenthetical অংশ আলাদা অধ্যায় চেনায় —
    // 'পরিমিতি' আর 'পরিমিতি (ঘনবস্তু)' এক নয় (exact topic
    // মিললেই কেবল)। তাই topic boundary-তে '(' চলবে না;
    // 'অধ্যায় ১৬: পরিমিতি' বনাম 'পরিমিতি' আগের মতোই মিলবে।
    bool topicBoundary(String longer, String shorter) =>
        longer.length > shorter.length &&
        longer.startsWith(shorter) &&
        ': -–—।'.contains(longer[shorter.length]);
    if (ta == tb || topicBoundary(ta, tb) || topicBoundary(tb, ta)) {
      return true;
    }
  }
  // English pattern chapter variant (bw): stored
  // 'Q1 · Fill in the Blanks with Clues [5]' vs filter
  // 'Fill in the Blanks with Clues' — prefix নয়, মাঝখানে।
  // শুধু লম্বা English phrase-এ contains, ছোট নামে নয়।
  String flat(String x) =>
      x.toLowerCase().replaceAll(_ffFlatRe, ' ').trim();
  final String fa = flat(a), fb = flat(b);
  // ef: stored নাম শুধু বাংলা হলে flat ফাঁকা — fb.contains('')
  // সবসময় true হয়ে অপ্রাসঙ্গিক অধ্যায় match হতো।
  // eh: phrase-এর দুই পাশেই শব্দ-সীমানা লাগবে — নাহলে
  // 'chapter 1'/'chapter1'/'lesson 1' flat contains-এ
  // 'chapter 10'/'lesson 10'-এর ভেতরে মিলে যেত।
  bool containsPhrase(String longer, String phrase) =>
      phrase.isNotEmpty && ' $longer '.contains(' $phrase ');
  return fa.isNotEmpty &&
      fb.length >= 8 &&
      (containsPhrase(fa, fb) || containsPhrase(fb, fa));
}

/// ---------- উপ-অধ্যায় (sub-chapter) ----------
/// Stage 1 (akter, ২০২৬-১২-২৪): শুধু গণিত + উচ্চতর গণিত।
/// প্রশ্নের নিজস্ব আলাদা field `subChapter` (database column
/// `sub_chapter`), অধ্যায়ের নামের ভেতরে গুঁজে দেওয়া নয়।
///
/// Canonical stored রূপ: ইংরেজি সংখ্যা + ডট, যেমন '8.1', '8.2'
/// (database/cache/JSON সবখানেই একই)। দেখানোর সময় বাংলা
/// সংখ্যায় '৮.১'। Tag না থাকলে ফাঁকা '' (= সাধারণ/untagged)।
/// Filter-এ '' = সব উপ-অধ্যায় (untaggedসহ), নির্দিষ্ট মান =
/// শুধু ওই tag, আর [kSubChapterGeneral] = শুধু untagged।
const String kSubChapterGeneral = '__general__';

/// যেকোনো বইয়ের লেখা থেকে canonical রূপ:
/// '৮.১' / 'অনুশীলনী ৮.১' / 'Exercise 8.1' / '8-1' -> '8.1',
/// '8B' -> '8.2' (A=১, B=২, C=৩…), 'সাধারণ'/'general'/ফাঁকা -> ''।
/// সংখ্যা-ছাড়া নাম থাকলে (যেমন 'ত্রিকোণমিতি পরিচিতি') নামটাই
/// থাকে (সংখ্যা ইংরেজিতে বদলে), যাতে tag হারিয়ে না যায়।
String normalizeSubChapter(Object? raw) {
  String t = (raw ?? '').toString().trim();
  if (t.isEmpty) return '';
  const Map<String, String> bn = <String, String>{
    '০': '0',
    '১': '1',
    '২': '2',
    '৩': '3',
    '৪': '4',
    '৫': '5',
    '৬': '6',
    '৭': '7',
    '৮': '8',
    '৯': '9',
  };
  bn.forEach((String k, String v) => t = t.replaceAll(k, v));
  // em: অতিরিক্ত লম্বা সংখ্যায় int.parse overflow crash —
  // এমন tag যেমন আছে তেমনই থাকবে, app ভাঙবে না।
  if (RegExp(r'\d{10,}').hasMatch(t)) return t;
  final String low = t.toLowerCase();
  if (low == kSubChapterGeneral ||
      low == 'general' ||
      t == 'সাধারণ' ||
      low == 'untagged' ||
      t == '-') {
    return '';
  }
  // 'অধ্যায় 8 অনুশীলনী 1' / 'Chapter 8 Exercise 1' -> '8.1'।
  final RegExpMatch? chapterEx = RegExp(
          r'^(?:অধ্যায়|অধ্যায়|chapter|unit|পাঠ)\s*(\d+)\s*(?:অনুশীলনী|অনুশীলন|exercise|ex\.?)\s*(\d+)$',
          caseSensitive: false)
      .firstMatch(t);
  if (chapterEx != null) {
    return '${int.parse(chapterEx.group(1)!)}.${int.parse(chapterEx.group(2)!)}';
  }
  // 'অনুশীলনী 8.1' / 'Exercise 8B' জাতীয় prefix বাদ।
  t = t
      .replaceFirst(
          RegExp(
              r'^(অনুশীলনী|অনুশীলন|exercise|ex\.?|unit|অধ্যায়|অধ্যায়|chapter|পাঠ)\s*[:\-]?\s*',
              caseSensitive: false),
          '')
      .trim();
  // শেষে title থাকলে ('8.1 ত্রিকোণমিতি') সংখ্যা অংশটাই tag।
  final RegExpMatch? leadingNum =
      RegExp(r'^(\d+(?:[.\-/:\s]\d+){1,2})(?:\s+[:\-–—]?\s*\S.*)?$')
          .firstMatch(t);
  final String compact = (leadingNum?.group(1) ?? t)
      .replaceAll(RegExp(r'[\s/:_]'), '.')
      .replaceAll(RegExp(r'\.+'), '.');
  final RegExpMatch? dotted =
      RegExp(r'^(\d+)[.\-](\d+)(?:[.\-](\d+))?$').firstMatch(compact);
  if (dotted != null) {
    final List<String> parts = <String>[
      '${int.parse(dotted.group(1)!)}',
      '${int.parse(dotted.group(2)!)}',
      if (dotted.group(3) != null) '${int.parse(dotted.group(3)!)}',
    ];
    return parts.join('.');
  }
  final RegExpMatch? letter = RegExp(r'^(\d+)([A-Za-z])$').firstMatch(compact);
  if (letter != null) {
    final int n = letter.group(2)!.toUpperCase().codeUnitAt(0) - 64;
    if (n >= 1 && n <= 26) return '${int.parse(letter.group(1)!)}.$n';
  }
  // বাংলা অক্ষর রূপ: '8ক' -> '8.1', '8খ' -> '8.2'…
  final RegExpMatch? bnLetter =
      RegExp(r'^(\d+)([কখগঘঙচছজঝঞ])$').firstMatch(compact);
  if (bnLetter != null) {
    const String letters = 'কখগঘঙচছজঝঞ';
    return '${int.parse(bnLetter.group(1)!)}.${letters.indexOf(bnLetter.group(2)!) + 1}';
  }
  if (RegExp(r'^\d+$').hasMatch(compact)) {
    return '${int.parse(compact)}';
  }
  return t;
}

/// Chip-এ দেখানোর নাম: '8.1' -> '৮.১' (English UI-তে '8.1')।
String subChapterLabel(String value, {bool english = false}) {
  final String v = normalizeSubChapter(value);
  if (v.isEmpty) return english ? 'General' : 'সাধারণ';
  if (english) return v;
  const List<String> digits = <String>[
    '০',
    '১',
    '২',
    '৩',
    '৪',
    '৫',
    '৬',
    '৭',
    '৮',
    '৯',
  ];
  return v.split('').map((String c) {
    final int? d = int.tryParse(c);
    return d == null ? c : digits[d];
  }).join();
}

/// সংখ্যার উপ-অধ্যায় সংখ্যা ধরে সাজানো (8.2 < 8.10), নামের
/// উপ-অধ্যায় সংখ্যার পরে বর্ণানুক্রমে।
int compareSubChapters(String a, String b) {
  a = normalizeSubChapter(a);
  b = normalizeSubChapter(b);
  if (a.isEmpty && b.isEmpty) return 0;
  if (a.isEmpty) return -1; // সাধারণ সবার আগে।
  if (b.isEmpty) return 1;
  List<int>? nums(String v) {
    final List<String> parts = v.split('.');
    final List<int> out = <int>[];
    for (final String p in parts) {
      final int? n = int.tryParse(p);
      if (n == null) return null;
      out.add(n);
    }
    return out;
  }

  final List<int>? na = nums(a);
  final List<int>? nb = nums(b);
  if (na != null && nb != null) {
    for (int i = 0; i < na.length && i < nb.length; i++) {
      if (na[i] != nb[i]) return na[i].compareTo(nb[i]);
    }
    return na.length.compareTo(nb.length);
  }
  if (na != null) return -1;
  if (nb != null) return 1;
  return a.compareTo(b);
}

/// অধ্যায়ের নাম থেকে ক্রমিক নম্বর: 'অধ্যায় ৮' / 'অধ্যায় ১০: …' /
/// 'Unit 3' / 'Lesson 2' / 'অনুশীলনী ৮.১' / '8.1' / '৮ম অধ্যায়'
/// — বাংলা ও ইংরেজি সংখ্যা দুটোই। নম্বর না থাকলে null
/// (গল্প/কবিতার নামের অধ্যায় বইয়ের ক্রমেই থাকবে)।
List<int>? chapterNumberKey(String name) {
  const Map<String, String> bn = <String, String>{
    '০': '0',
    '১': '1',
    '২': '2',
    '৩': '3',
    '৪': '4',
    '৫': '5',
    '৬': '6',
    '৭': '7',
    '৮': '8',
    '৯': '9',
  };
  String t = name.trim();
  bn.forEach((String k, String v) => t = t.replaceAll(k, v));
  List<int> parse(String raw) =>
      raw.split('.').map((String e) => int.tryParse(e) ?? 0).toList();
  // অধ্যায়/Unit/Lesson/পাঠ/অনুশীলনী-র পরের নম্বরই আসল ক্রম।
  // ef: word-boundary — 'সহপাঠ: ১৯৭১'-এর ভেতরের 'পাঠ' ধরে
  // key 1971 হয়ে order ভুল হতো; আগের অক্ষর হরফ হলে বাদ।
  bool isLetter(String c) {
    final int u = c.codeUnitAt(0);
    return (u >= 0x41 && u <= 0x5A) ||
        (u >= 0x61 && u <= 0x7A) ||
        (u >= 0x0980 && u <= 0x09FE);
  }

  for (final RegExpMatch labelled in RegExp(
          r'(?:অধ্যায়|অধ্যায়|পরিচ্ছেদ|পাঠ|অনুশীলনী|chapter|unit|lesson|exercise|part|খণ্ড)\s*[:\-]?\s*(\d+(?:\.\d+)?)',
          caseSensitive: false)
      .allMatches(t)) {
    if (labelled.start > 0 && isLetter(t[labelled.start - 1])) continue;
    return parse(labelled.group(1)!);
  }
  // '৮ম অধ্যায়' / '8th chapter' — নম্বর আগে।
  final RegExpMatch? before = RegExp(
          r'^(\d+(?:\.\d+)?)\s*(?:ম|য়|র্থ|st|nd|rd|th)?\s*(?:অধ্যায়|অধ্যায়|পরিচ্ছেদ|পাঠ|chapter|unit|lesson)',
          caseSensitive: false)
      .firstMatch(t);
  if (before != null) return parse(before.group(1)!);
  // শুরুতেই নম্বর: '৮.১ …' / '8. জ্যামিতি' / '৮: …'।
  final RegExpMatch? leading =
      RegExp(r'^(\d+(?:\.\d+)?)(?:\s*[.:\)\-]|\s|$)').firstMatch(t);
  if (leading != null) return parse(leading.group(1)!);
  return null;
}

/// অধ্যায়ের স্বাভাবিক ক্রম (akter, ২০২৬-১২-২৪: ক্লাস ৬ গণিতে
/// ১-এর পর ৮,৭,৬… আসত): নম্বর ধরে ১,২,…,১০ (বর্ণানুক্রমে
/// ১০ আগে নয়), উপ-অধ্যায় ৮.১ < ৮.২ < ৮.১০। নম্বর-ছাড়া
/// অধ্যায় নম্বরওয়ালাদের পরে, নিজেদের মধ্যে আগের ক্রমেই
/// (sortChapterNames stable বলে বইয়ের ক্রম থাকে)।
int compareChapterNames(String a, String b) {
  final List<int>? na = chapterNumberKey(a);
  final List<int>? nb = chapterNumberKey(b);
  if (na != null && nb != null) {
    final int len = na.length > nb.length ? na.length : nb.length;
    for (int i = 0; i < len; i++) {
      final int va = i < na.length ? na[i] : 0;
      final int vb = i < nb.length ? nb[i] : 0;
      if (va != vb) return va.compareTo(vb);
    }
    return 0;
  }
  if (na != null) return -1;
  if (nb != null) return 1;
  return 0;
}

/// অধ্যায়ের তালিকা স্বাভাবিক ক্রমে, stable (সমান হলে আগের
/// ক্রমই থাকে)। সব জায়গায় (Practice/Make/Auto/Self Test/
/// Live/সূত্র/dashboard) এটাই ব্যবহার হবে।
List<String> sortChapterNames(Iterable<String> names) {
  final List<String> list = names.toList();
  // ff #28: প্রতি তুলনায় parse/regex নয় — key একবার।
  final List<List<int>?> keys =
      list.map(chapterNumberKey).toList(growable: false);
  final List<int> order = List<int>.generate(list.length, (int i) => i);
  order.sort((int x, int y) {
    final List<int>? na = keys[x];
    final List<int>? nb = keys[y];
    int c = 0;
    if (na != null && nb != null) {
      final int len = na.length > nb.length ? na.length : nb.length;
      for (int i = 0; i < len && c == 0; i++) {
        final int va = i < na.length ? na[i] : 0;
        final int vb = i < nb.length ? nb[i] : 0;
        c = va.compareTo(vb);
      }
    } else if (na != null) {
      c = -1;
    } else if (nb != null) {
      c = 1;
    }
    return c != 0 ? c : x.compareTo(y);
  });
  return <String>[for (final int i in order) list[i]];
}

/// প্রশ্নটা বাছা উপ-অধ্যায় filter-এ পড়ে কিনা।
/// filter '' = সবাই, [kSubChapterGeneral] = শুধু untagged,
/// নির্দিষ্ট মান = শুধু হুবহু ওই tag।
bool subChapterMatches(String questionSubChapter, String filter) {
  if (filter.trim().isEmpty) return true;
  final String q = normalizeSubChapter(questionSubChapter);
  // 'সাধারণ'/'general' filter = শুধু untagged; নির্দিষ্ট
  // মানের সব রূপ (8/1, ৮.১, Exercise 8.1) এক tag-এ মিলবে।
  final String f = normalizeSubChapter(filter);
  if (filter == kSubChapterGeneral || f.isEmpty) return q.isEmpty;
  return q == f;
}

/// Stage 1 scope: Class 6–8 গণিত, SSC গণিত + উচ্চতর গণিত,
/// HSC উচ্চতর গণিত ১ম/২য় পত্র। English Version নামেও চলবে
/// (একই বই)। এর বাইরে chip/filter দেখাবে না।
bool subChapterScope(int classNo, String subject) {
  final int c = normalizeClassNo(classNo);
  final String base =
      banglaSubjectForEnglishVersion(subject) ?? canonicalSubject(subject);
  if (c >= 6 && c <= 8) return base == 'গণিত';
  if (c == 9) {
    return base == 'গণিত' || base == 'উচ্চতর গণিত' || base == 'গণিত-২';
  }
  if (c == 11) {
    return base == 'উচ্চতর গণিত ১ম পত্র' || base == 'উচ্চতর গণিত ২য় পত্র';
  }
  return false;
}

/// উপ-অধ্যায় taxonomy: key 'classNo|subject' -> অধ্যায়ের নাম ->
/// canonical উপ-অধ্যায় তালিকা। Tagging stage এখানেই বই ধরে
/// ভরবে, যেমন:
///   '9|গণিত': {'অধ্যায় ৮: বৃত্ত': ['8.1', '8.2', '8.3']},
/// এখন ফাঁকা: chip তালিকা আসে প্রশ্নের tag থেকেই (derived);
/// taxonomy ভরলে download/tag ছাড়াও chip দেখাবে। অধ্যায়ের
/// নাম হুবহু বা সাধারণ prefix ('অধ্যায় ৮') দুটোই চলবে।
const Map<String, Map<String, List<String>>> subChapterTaxonomy =
    <String, Map<String, List<String>>>{};

/// Taxonomy থেকে এই অধ্যায়ের উপ-অধ্যায় (না থাকলে ফাঁকা)।
List<String> taxonomySubChapters(int classNo, String subject, String chapter) {
  if (!subChapterScope(classNo, subject) || chapter.trim().isEmpty) {
    return const <String>[];
  }
  final int c = normalizeClassNo(classNo);
  final String base =
      banglaSubjectForEnglishVersion(subject) ?? canonicalSubject(subject);
  for (final String sub in <String>{subject, base}) {
    final Map<String, List<String>>? byChapter = subChapterTaxonomy['$c|$sub'];
    if (byChapter == null) continue;
    for (final MapEntry<String, List<String>> e in byChapter.entries) {
      if (chapterMatches(e.key, chapter) || chapterMatches(chapter, e.key)) {
        return mergeSubChapterOptions(e.value, const <String>[]);
      }
    }
  }
  return const <String>[];
}

/// Taxonomy + প্রশ্ন থেকে পাওয়া tag মিলিয়ে সাজানো, duplicate-
/// ছাড়া chip তালিকা (untagged/ফাঁকা বাদ — ওটা 'সাধারণ' chip)।
List<String> mergeSubChapterOptions(
    Iterable<String> taxonomy, Iterable<String> derived) {
  final Set<String> out = <String>{};
  for (final String v in <String>[...taxonomy, ...derived]) {
    final String n = normalizeSubChapter(v);
    if (n.isNotEmpty) out.add(n);
  }
  return out.toList()..sort(compareSubChapters);
}

const List<int> classOptions = <int>[1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 13, 14];

/// পুরনো ক্লাস ১০ -> SSC (9), ক্লাস ১২ -> HSC (11); বাকি যেমন আছে।
int normalizeClassNo(int classNo) {
  if (classNo == 10) return 9;
  if (classNo == 12) return 11;
  return classNo;
}

/// একমুখী alias (akter, ২০২৬-১২-১৮): Admission (13) প্রশ্ন
/// HSC (11)-তেও দেখাবে, কিন্তু HSC board/textbook/college প্রশ্ন
/// Admission-এ কখনোই দেখাবে না — Admission-এ শুধু Admission প্রশ্ন।
/// তাই class মেলানোর সব জায়গায় সরাসরি
/// `==` না করে এই helper ব্যবহার করতে হবে। বিভাগের নিয়ম আগের
/// মতোই (subjectVisibleInDivision): বিজ্ঞানের প্রশ্ন বিজ্ঞানেই,
/// সাধারণের প্রশ্ন সাধারণেই দেখাবে — দুই class-এই।
bool classVisibleIn(int storedClassNo, int wantClassNo) {
  final int stored = normalizeClassNo(storedClassNo);
  final int want = normalizeClassNo(wantClassNo);
  if (stored == want) return true;
  // একমুখী alias: Admission (13) প্রশ্ন HSC (11)-তেও দেখাবে,
  // কিন্তু HSC প্রশ্ন Admission-এ কখনোই নয়।
  return stored == 13 && want == 11;
}

/// [wantClassNo]-তে দেখা যাওয়া সব stored class_no (server query-র জন্য):
/// SSC-তে পুরনো 10, HSC-তে পুরনো 12 + Admission 13, Admission-এ শুধু 13।
List<int> visibleClassNos(int wantClassNo) {
  final int want = normalizeClassNo(wantClassNo);
  if (want == 9) return const <int>[9, 10];
  if (want == 11) return const <int>[11, 12, 13];
  if (want == 13) return const <int>[13]; // Admission: শুধু Admission
  return <int>[want];
}

/// HSC বিষয়ের (১ম/২য় পত্র) Admission-এ থাকা বিষয়ের নাম।
/// Admission প্রশ্নে পত্র ভাগ থাকে না (যেমন শুধু 'রসায়ন'), তাই
/// HSC-তে Admission-এর আলাদা বই/tile নয় (akter, ২০২৬-১২-১৯):
/// রসায়ন ১ম পত্রের ভেতরে source filter-এ 'Admission প্রশ্ন'
/// বাছলেই ওই প্রশ্ন পাওয়া যাবে। একই নিয়ম সব HSC বিষয়ে।
List<String> admissionSubjectsForHsc(String hscSubject) {
  String base = canonicalSubject(hscSubject).trim();
  // EV নাম এলে বাংলা base-এ ফিরিয়ে alias খোঁজা।
  base = banglaSubjectForEnglishVersion(base) ?? base;
  for (final String suffix in const <String>[
    ' ১ম পত্র',
    ' ২য় পত্র',
    ' 1st Paper',
    ' 2nd Paper',
    ' ১ম',
    ' ২য়',
    ' 1st',
    ' 2nd',
  ]) {
    if (base.toLowerCase().endsWith(suffix.toLowerCase())) {
      base = base.substring(0, base.length - suffix.length).trim();
      break;
    }
  }
  const Map<String, List<String>> alias = <String, List<String>>{
    'English': <String>['English', 'ইংরেজি'],
    'ইংরেজি': <String>['English', 'ইংরেজি'],
    'বাংলা': <String>['বাংলা', 'Bangla'],
    'তথ্য ও যোগাযোগ প্রযুক্তি': <String>[
      'তথ্য ও যোগাযোগ প্রযুক্তি',
      'ICT',
      'Information and Communication Technology'
    ],
    'ICT': <String>[
      'তথ্য ও যোগাযোগ প্রযুক্তি',
      'ICT',
      'Information and Communication Technology'
    ],
    'গণিত': <String>['গণিত', 'Mathematics', 'Math'],
    'উচ্চতর গণিত': <String>[
      'উচ্চতর গণিত',
      'Higher Mathematics',
      'Higher Math',
      'গণিত'
    ],
    'পদার্থবিজ্ঞান': <String>['পদার্থবিজ্ঞান', 'Physics'],
    'রসায়ন': <String>['রসায়ন', 'Chemistry'],
    'জীববিজ্ঞান': <String>['জীববিজ্ঞান', 'Biology'],
    'সাধারণ জ্ঞান': <String>['সাধারণ জ্ঞান', 'General Knowledge', 'GK'],
    'পৌরনীতি ও সুশাসন': <String>[
      'পৌরনীতি ও সুশাসন',
      'পৌরনীতি',
      'Civics and Good Governance'
    ],
    'ব্যবসায় সংগঠন ও ব্যবস্থাপনা': <String>[
      'ব্যবসায় সংগঠন ও ব্যবস্থাপনা',
      'ব্যবসায় সংগঠন',
      'Business Organization and Management'
    ],
    'ফিন্যান্স, ব্যাংকিং ও বিমা': <String>[
      'ফিন্যান্স, ব্যাংকিং ও বিমা',
      'ফিন্যান্স',
      'Finance, Banking and Insurance'
    ],
    'উৎপাদন ব্যবস্থাপনা ও বিপণন': <String>[
      'উৎপাদন ব্যবস্থাপনা ও বিপণন',
      'বিপণন',
      'Production Management and Marketing'
    ],
  };
  final List<String> out = <String>[base, ...?alias[base]];
  final String? ev = englishVersionName(base);
  if (ev != null) out.add(ev);
  return out.toSet().toList();
}

/// প্রশ্নের বিষয় [wantSubject]-এর ভেতরে দেখাবে কিনা।
/// সাধারণত হুবহু মিল (case/alias ভেদে নয়); শুধু Admission
/// (13) প্রশ্ন HSC (11) বিষয়ের ভেতরে পত্র-ছাড়া/EV নামেও
/// মিলবে (উপরে দেখো)।
bool subjectMatchesInClass(int storedClassNo, String storedSubject,
    int wantClassNo, String wantSubject) {
  final String stored = canonicalSubject(storedSubject).trim();
  final String want = canonicalSubject(wantSubject).trim();
  if (stored.toLowerCase() == want.toLowerCase()) return true;
  // EV নাম আর বাংলা নাম একই বই।
  final String? storedBn = banglaSubjectForEnglishVersion(stored);
  final String? wantBn = banglaSubjectForEnglishVersion(want);
  if ((storedBn ?? stored).toLowerCase() == (wantBn ?? want).toLowerCase()) {
    return true;
  }
  if (normalizeClassNo(storedClassNo) == 13 &&
      normalizeClassNo(wantClassNo) == 11) {
    return admissionSubjectsForHsc(want)
        .any((String a) => a.toLowerCase() == stored.toLowerCase());
  }
  return false;
}

/// English Version বইয়ের আলাদা tile (akter, ২০২৬-১২-১৯):
/// একই ছবি/রঙ, কিন্তু tile-এর সব লেখা English-এ, যেমন
/// 'রসায়ন ১ম পত্র' -> 'Chemistry 1st Paper'। বাংলা/English
/// বিষয়ের আলাদা English Version tile নেই (বই একই)।
/// English Version প্রশ্ন চেনার নিয়ম (JSON import-এও এই নিয়ম):
/// subject English নামে (Chemistry 1st Paper), অথবা
/// sourceLabel/division-এ 'English Version' লেখা থাকলে।
const Map<String, String> _englishVersionBase = <String, String>{
  'গণিত': 'Mathematics',
  'উচ্চতর গণিত': 'Higher Mathematics',
  'বিজ্ঞান': 'Science',
  'পদার্থবিজ্ঞান': 'Physics',
  'রসায়ন': 'Chemistry',
  'জীববিজ্ঞান': 'Biology',
  'তথ্য ও যোগাযোগ প্রযুক্তি': 'Information and Communication Technology',
  'বাংলাদেশ ও বিশ্বপরিচয়': 'Bangladesh and Global Studies',
  'ইসলাম শিক্ষা': 'Islamic Studies',
  'হিন্দুধর্ম শিক্ষা': 'Hindu Religion Studies',
  'বৌদ্ধধর্ম শিক্ষা': 'Buddhist Religion Studies',
  'খ্রিস্টধর্ম শিক্ষা': 'Christian Religion Studies',
  'কৃষি শিক্ষা': 'Agriculture Studies',
  'গার্হস্থ্য বিজ্ঞান': 'Home Science',
  'চারু ও কারুকলা': 'Arts and Crafts',
  'শারীরিক শিক্ষা': 'Physical Education',
  'কর্ম ও জীবনমুখী শিক্ষা': 'Work and Life Oriented Education',
  'ক্যারিয়ার শিক্ষা': 'Career Education',
  'আরবি': 'Arabic',
  'পালি': 'Pali',
  'সংস্কৃত': 'Sanskrit',
  'সংগীত': 'Music',
  'বাংলাদেশের ইতিহাস ও বিশ্বসভ্যতা':
      'History of Bangladesh and World Civilization',
  'ভূগোল ও পরিবেশ': 'Geography and Environment',
  'ভূগোল': 'Geography',
  'পৌরনীতি ও নাগরিকতা': 'Civics and Citizenship',
  'পৌরনীতি ও সুশাসন': 'Civics and Good Governance',
  'অর্থনীতি': 'Economics',
  'হিসাববিজ্ঞান': 'Accounting',
  'ফিন্যান্স ও ব্যাংকিং': 'Finance and Banking',
  'ব্যবসায় উদ্যোগ': 'Business Entrepreneurship',
  'ইতিহাস': 'History',
  'যুক্তিবিদ্যা': 'Logic',
  'সমাজকর্ম': 'Social Work',
  'সমাজবিজ্ঞান': 'Sociology',
  'মনোবিজ্ঞান': 'Psychology',
  'ইসলামের ইতিহাস ও সংস্কৃতি': 'Islamic History and Culture',
  'ব্যবসায় সংগঠন ও ব্যবস্থাপনা': 'Business Organization and Management',
  'ফিন্যান্স, ব্যাংকিং ও বিমা': 'Finance, Banking and Insurance',
  'উৎপাদন ব্যবস্থাপনা ও বিপণন': 'Production Management and Marketing',
  'পরিসংখ্যান': 'Statistics',
  'সাধারণ জ্ঞান': 'General Knowledge',
};

/// EV নামের বাড়তি alias (case ভেদে নয়): 'Higher Math',
/// 'ICT', 'BGS' জাতীয় stored নামও EV বই হিসেবে চেনা যাবে।
const Map<String, String> _englishVersionAlias = <String, String>{
  'math': 'গণিত',
  'maths': 'গণিত',
  'mathematics': 'গণিত',
  'higher math': 'উচ্চতর গণিত',
  'higher mathematics': 'উচ্চতর গণিত',
  'ict': 'তথ্য ও যোগাযোগ প্রযুক্তি',
  'information & communication technology': 'তথ্য ও যোগাযোগ প্রযুক্তি',
  'bgs': 'বাংলাদেশ ও বিশ্বপরিচয়',
  'bangladesh and global studies': 'বাংলাদেশ ও বিশ্বপরিচয়',
  'islamic studies': 'ইসলাম শিক্ষা',
  'agriculture': 'কৃষি শিক্ষা',
  'home science': 'গার্হস্থ্য বিজ্ঞান',
  'gk': 'সাধারণ জ্ঞান',
};

/// নাম থেকে '(English Version)'/'EV' চিহ্ন আর পত্র অংশ আলাদা।
(String, String, bool) _splitPaperAndVersion(String subject) {
  String t = canonicalSubject(subject).trim();
  bool markedEv = false;
  final RegExp evMark = RegExp(
      r'[\s\-–—]*\(?\s*(english version|english medium|ev)\s*\)?\s*$',
      caseSensitive: false);
  if (evMark.hasMatch(t) && t.toLowerCase() != 'english version') {
    markedEv = true;
    t = t.replaceAll(evMark, '').trim();
  }
  if (RegExp(r'^english version\s+', caseSensitive: false).hasMatch(t)) {
    markedEv = true;
    t = t
        .replaceFirst(RegExp(r'^english version\s+', caseSensitive: false), '')
        .trim();
  }
  String paper = '';
  final List<(RegExp, String)> papers = <(RegExp, String)>[
    (
      RegExp(r'\s+(১ম পত্র|1st paper|first paper|paper 1|১ম|1st)$',
          caseSensitive: false),
      '1'
    ),
    (
      RegExp(r'\s+(২য় পত্র|2nd paper|second paper|paper 2|২য়|2nd)$',
          caseSensitive: false),
      '2'
    ),
  ];
  for (final (RegExp re, String no) in papers) {
    if (re.hasMatch(t)) {
      paper = no;
      t = t.replaceAll(re, '').trim();
      break;
    }
  }
  return (t, paper, markedEv);
}

/// বাংলা বিষয়ের English Version নাম; না থাকলে null।
/// পত্রের সব রূপ (১ম পত্র/১ম/1st) একই EV নামে যাবে।
String? englishVersionName(String subject) {
  final (String base, String paper, bool _) = _splitPaperAndVersion(subject);
  final String? en =
      _englishVersionBase[base] ?? _englishVersionBase[canonicalSubject(base)];
  if (en == null) return null;
  return paper.isEmpty ? en : '$en ${paper == '1' ? '1st' : '2nd'} Paper';
}

/// English Version নামের বাংলা বিষয়; English Version না হলে null।
/// Case, alias ('Higher Math 1st Paper'), '(English Version)'
/// চিহ্ন — সব রূপেই চেনা যাবে।
String? banglaSubjectForEnglishVersion(String subject) {
  final (String base, String paper, bool markedEv) =
      _splitPaperAndVersion(subject);
  final String low = base.toLowerCase();
  String? bn = _englishVersionAlias[low];
  if (bn == null) {
    for (final MapEntry<String, String> e in _englishVersionBase.entries) {
      if (low == e.value.toLowerCase()) {
        bn = e.key;
        break;
      }
    }
  }
  // বাংলা নামে EV চিহ্ন থাকলেও সেটা EV বই-ই।
  bn ??= markedEv && _englishVersionBase.containsKey(base) ? base : null;
  if (bn == null) return null;
  return paper.isEmpty ? bn : '$bn ${paper == '1' ? '১ম' : '২য়'} পত্র';
}

bool isEnglishVersionSubject(String subject) =>
    banglaSubjectForEnglishVersion(subject) != null;

/// বাংলা Version / English Version আলাদা menu (akter, ২০২৬-১২-২২):
/// দুই version-এর বই এক তালিকায় মিশবে না। ওপরে দুটো menu —
/// default বাংলা Version, English Version-এ চাপ দিলে শুধু
/// English Version বই। নিয়ম:
/// - English নামের বই (Chemistry 1st Paper, Higher Math 1st
///   Paper-এর মতো অজানা English নামও) শুধু English Version-এ।
/// - বাংলা নামের বই যার English Version নাম আছে (রসায়ন ১ম পত্র)
///   শুধু বাংলা Version-এ; English Version menu-তে তার English
///   নামটাই আসবে।
/// - বাংলা/English/ICT পত্রের বই দুই version-এই একই বই, তাই
///   দুই menu-তেই থাকবে।
/// - অজানা বিষয় কোনো menu থেকেই হারাবে না (দুটোতেই থাকে) —
///   আগে অজানা বাংলা বই EV menu-তে, অজানা English বই
///   বাংলা menu-তে পুরোপুরি হারিয়ে যেত (count কম)।
bool subjectInVersion(String subject, {required bool englishVersion}) {
  final String t = subject.trim();
  if (t.isEmpty) return false;
  // ee: কারিগরি বই বাংলা মাধ্যমেরই — English Version menu
  // on থাকলেও কারিগরি বই হারাবে না (সব জায়গায় access)।
  if (isKarigariSubject(t)) return true;
  final String low = t.toLowerCase();
  final bool common = low == 'ict' ||
      low.startsWith('ict ') ||
      low == 'information and communication technology' ||
      low.startsWith('information and communication technology ') ||
      t == 'বাংলা' ||
      t.startsWith('বাংলা ') ||
      t == 'ইংরেজি' ||
      t.startsWith('ইংরেজি ') ||
      low == 'english' ||
      low.startsWith('english ') ||
      low == 'bangla' ||
      low.startsWith('bangla ');
  if (common) return true;
  if (isEnglishVersionSubject(t)) return englishVersion;
  if (englishVersionName(t) != null) return !englishVersion;
  // অজানা বিষয়: দুই version-এই রাখা (হারানো নয়)।
  return true;
}

/// এক version-এর বিষয় তালিকা। English Version-এ বাংলা বইয়ের
/// English নামটাই আসবে (তালিকায় আগে থেকে না থাকলেও), যাতে
/// কোনো বই হারিয়ে না যায়; বাংলা Version-এ English বই বাদ।
/// একই বইয়ের দুই রূপ (ICT + Information and Communication
/// Technology, Chemistry + রসায়ন) একবারই আসবে — duplicate
/// tile/count নয়। অজানা বিষয় দুই version-এই থাকে।
List<String> subjectsForVersion(List<String> subjects,
    {required bool englishVersion}) {
  String identity(String sub) {
    final String bn = banglaSubjectForEnglishVersion(sub) ?? sub;
    return bn.trim().toLowerCase();
  }

  final List<String> out = <String>[];
  final Set<String> seen = <String>{};
  for (final String sub in subjects) {
    final String? candidate;
    if (!englishVersion) {
      candidate = subjectInVersion(sub, englishVersion: false) ? sub : null;
    } else if (subjectInVersion(sub, englishVersion: true)) {
      candidate = sub;
    } else {
      candidate = englishVersionName(sub);
    }
    if (candidate == null || candidate.trim().isEmpty) continue;
    if (seen.add(identity(candidate))) out.add(candidate);
  }
  return out;
}

/// Version বদলালে একই বইয়ের অন্য version-এর নাম; না থাকলে null
/// (বাংলা/English পত্রের মতো common বইয়ে নাম একই থাকে)।
String? versionCounterpart(String subject, {required bool englishVersion}) {
  if (subjectInVersion(subject, englishVersion: englishVersion) &&
      subjectInVersion(subject, englishVersion: !englishVersion)) {
    return subject;
  }
  return englishVersion
      ? englishVersionName(subject)
      : banglaSubjectForEnglishVersion(subject);
}

/// প্রশ্নটা English Version কিনা (উপরের নিয়মে)।
/// sourceLabel/division-এর case/alias রূপও ('english
/// version', 'EV', 'English Medium') চেনা যাবে।
bool questionIsEnglishVersion(
    String subject, String sourceLabel, String division) {
  // ICT/বাংলা/English দুই version-এরই বই — নাম দেখে EV নয়,
  // শুধু label/division চিহ্ন থাকলেই EV।
  final String lowSub = subject.trim().toLowerCase();
  final bool commonBook = lowSub == 'ict' ||
      lowSub.startsWith('information and communication technology') ||
      lowSub == 'english' ||
      lowSub.startsWith('english ') ||
      subject.trim().startsWith('বাংলা') ||
      subject.trim().startsWith('ইংরেজি');
  if (!commonBook && isEnglishVersionSubject(subject)) return true;
  final String label = sourceLabel.toLowerCase();
  if (label.contains('english version') ||
      label.contains('english medium') ||
      _ffEvLabelRe.hasMatch(label)) {
    return true;
  }
  return canonicalDivision(division) == 'English Version';
}

/// পুরনো duplicate built-in id (…-c10-… / …-c12-…) মূল SSC/HSC id-তে বদলায়,
/// যাতে পুরনো saved set / marks ভেঙে না যায়।
String remapQuestionId(String id) {
  if (!id.startsWith('book-')) return id;
  return id.replaceFirst('-c10-', '-c9-').replaceFirst('-c12-', '-c11-');
}

const List<String> boards = <String>[
  'ঢাকা',
  'রাজশাহী',
  'কুমিল্লা',
  'যশোর',
  'চট্টগ্রাম',
  'বরিশাল',
  'সিলেট',
  'দিনাজপুর',
  'ময়মনসিংহ',
  'মাদ্রাসা',
  'আলিম',
  'কারিগরি',
];

/// Database-এ board নাম নানা রূপে আছে ('ঢাকা', 'ঢাকা বোর্ড',
/// 'Dhaka Board', 'মাদ্রাসা বোর্ড', 'আলিম পরীক্ষা') — exact match-এ
/// কিছু board-এর প্রশ্ন বাদ পড়ত/ board-ই আসত না (akter de)।
/// সব রূপ এক canonical নামে মিলবে, filter-এ সব রূপ যাবে।
const Map<String, List<String>> boardVariants = <String, List<String>>{
  'ঢাকা': <String>[
    'ঢাকা',
    'ঢাকা বোর্ড',
    'ঢা.বো.',
    'Dhaka',
    'Dhaka Board',
    'Dhaka Education Board',
    'BISE Dhaka',
    'DB'
  ],
  'রাজশাহী': <String>[
    'রাজশাহী',
    'রাজশাহী বোর্ড',
    'রা.বো.',
    'Rajshahi',
    'Rajshahi Board',
    'RB'
  ],
  'কুমিল্লা': <String>[
    'কুমিল্লা',
    'কুমিল্লা বোর্ড',
    'কু.বো.',
    'Cumilla',
    'Comilla',
    'Cumilla Board',
    'Comilla Board',
    'CB'
  ],
  'যশোর': <String>[
    'যশোর',
    'যশোর বোর্ড',
    'য.বো.',
    'Jashore',
    'Jessore',
    'Jashore Board',
    'Jessore Board',
    'JB'
  ],
  'চট্টগ্রাম': <String>[
    'চট্টগ্রাম',
    'চট্টগ্রাম বোর্ড',
    'চ.বো.',
    'Chattogram',
    'Chittagong',
    'Chattogram Board',
    'Chittagong Board',
    'CTGB'
  ],
  'বরিশাল': <String>[
    'বরিশাল',
    'বরিশাল বোর্ড',
    'ব.বো.',
    'Barishal',
    'Barisal',
    'Barishal Board',
    'Barisal Board',
    'BB'
  ],
  'সিলেট': <String>[
    'সিলেট',
    'সিলেট বোর্ড',
    'সি.বো.',
    'Sylhet',
    'Sylhet Board',
    'SB'
  ],
  'দিনাজপুর': <String>[
    'দিনাজপুর',
    'দিনাজপুর বোর্ড',
    'দি.বো.',
    'Dinajpur',
    'Dinajpur Board',
    'DinB'
  ],
  'ময়মনসিংহ': <String>[
    'ময়মনসিংহ',
    'ময়মনসিংহ বোর্ড',
    'ম.বো.',
    'Mymensingh',
    'Mymensingh Board',
    'MB'
  ],
  'মাদ্রাসা': <String>[
    'মাদ্রাসা',
    'মাদ্রাসা বোর্ড',
    'মাদরাসা',
    'Madrasa',
    'Madrasah',
    'Madrasa Board',
    'MadB',
    'দাখিল'
  ],
  'আলিম': <String>['আলিম', 'আলিম পরীক্ষা', 'Alim'],
  'কারিগরি': <String>[
    'কারিগরি',
    'কারিগরি বোর্ড',
    'কারিগরি শিক্ষা বোর্ড',
    'Technical',
    'Vocational',
    'Vocational Board',
    'Technical Board',
    'TB'
  ],
};

/// eg audit: board নামের case/spacing আর শেষের
/// 'Board'/'বোর্ড'/সাল বাদ দিয়ে মেলানো — ' dhaka  board
/// 2025', 'DHAKA', 'ঢাকা বোর্ড ২০২৫' সবই এক canonical।
String _boardBase(String board) {
  String s = board.trim().replaceAll(RegExp(r'\s+'), ' ');
  for (int i = 0; i < 3; i++) {
    final String next = s
        .replaceFirst(
            RegExp(r'[\s\-–—,]*\(?((19|20)[0-9]{2}|[০-৯]{4})\)?\s*$'), '')
        .replaceFirst(
            RegExp(r'\s+(board|বোর্ড|পরীক্ষা)\s*$', caseSensitive: false), '')
        .trim()
        .replaceFirst(RegExp(r'[\s\-–—,]+$'), '');
    if (next == s || next.isEmpty) break;
    s = next;
  }
  return s;
}

// fj audit P21: variant→canonical map একবারই; ফল cache।
Map<String, String>? _boardCanonMap;
final Map<String, String> _boardCanonCache = <String, String>{};

String canonicalBoard(String board) {
  final String? hit = _boardCanonCache[board];
  if (hit != null) return hit;
  final String base = _boardBase(board);
  String result;
  if (base.isEmpty) {
    result = board.trim();
  } else {
    _boardCanonMap ??= <String, String>{
      for (final MapEntry<String, List<String>> e in boardVariants.entries)
        for (final String v in e.value) _boardBase(v).toLowerCase(): e.key,
    };
    result = _boardCanonMap![base.toLowerCase()] ?? base;
  }
  if (_boardCanonCache.length > 512) _boardCanonCache.clear();
  _boardCanonCache[board] = result;
  return result;
}

bool boardMatches(Set<String> selected, String stored) =>
    stored.trim().isNotEmpty &&
    selected.map(canonicalBoard).contains(canonicalBoard(stored));

/// Server filter-এ board-এর সব stored রূপ: canonical,
/// বাংলা/English বোর্ড-সহ রূপ, abbreviation-এর case রূপ —
/// একটা রূপ বাদ গেলেই ওই board-এর প্রশ্ন count থেকে হারাত।
List<String> expandBoards(Set<String> selected) {
  final Set<String> out = <String>{};
  for (final String b in selected) {
    final String t = b.trim();
    if (t.isEmpty) continue;
    out.add(t);
    final String canon = canonicalBoard(t);
    out.add(canon);
    final List<String>? variants = boardVariants[canon];
    if (variants != null) {
      out.addAll(variants);
      for (final String v in variants) {
        // English রূপের case variant-ও stored থাকতে পারে।
        if (RegExp(r'^[A-Za-z. ]+$').hasMatch(v)) {
          out.add(v.toLowerCase());
          out.add(v.toUpperCase());
        }
      }
    } else {
      // অজানা board: বোর্ড-সহ দুই রূপই filter-এ যাবে।
      out.add('$canon বোর্ড');
      out.add('$canon Board');
      out.add('${canon.toLowerCase()} board');
    }
  }
  return out.toList();
}

/// সালের canonical রূপ (dz audit): database-এ সাল বাংলা
/// ('২০২৫') ও English ('2025') দুই রূপেই আছে — exact
/// match-এ board paper/filter ফাঁকা আসত, আর Board tab-এ
/// int.parse('২০২৫') crash করত। লেখার সময় canonical
/// (English digit), পড়ার/filter-এর সময় দুই রূপই মিলবে।
/// 19xx/20xx না পেলে আসল লেখাটাই (সাল বানানো নয়)।
String canonicalYear(String year) {
  final String y = year.trim().replaceAllMapped(
      RegExp(r'[০-৯]'), (Match m) => '${m.group(0)!.codeUnitAt(0) - 0x09E6}');
  // শুধু standalone সাল: লম্বা সংখ্যার ভেতরের অংশ
  // ('12025', '20255', id/ফোন নম্বর) সাল নয়।
  final RegExpMatch? m =
      RegExp(r'(?<![0-9])(19|20)\d\d(?![0-9])').firstMatch(y);
  return m?.group(0) ?? y;
}

/// Server filter-এ সালের সব রূপ (canonical + বাংলা digit)।
/// সাল না হলে শুধু আসল লেখাটাই — ভুয়া সাল বানানো নয়।
List<String> yearVariants(String year) {
  final String c = canonicalYear(year);
  if (c.isEmpty) return const <String>[];
  if (!RegExp(r'^(19|20)\d\d$').hasMatch(c)) {
    return <String>{year.trim()}.toList();
  }
  const String bn = '০১২৩৪৫৬৭৮৯';
  final String bangla = c.split('').map((String ch) {
    final int? d = int.tryParse(ch);
    return d == null ? ch : bn[d];
  }).join();
  return <String>{c, bangla, year.trim()}.toList();
}

// প্রশ্নের ধরন (type)
const Map<String, String> questionTypes = <String, String>{
  'mcq': 'MCQ',
  'cq': 'সৃজনশীল',
  'short': 'সংক্ষিপ্ত',
  'textbook': 'টেক্সটবুক প্রশ্ন',
};

// প্রশ্নের উৎস (source) — সব ক্লাসের জন্য।
// 'extra' = গাইডের বাড়তি প্রশ্ন; পাশে কোনো প্রকাশনীর নাম দেখানো হয় না,
// শুধু 'এক্সট্রা প্রশ্ন' বিভাগ হিসেবে থাকে (akter, ২০২৬-১২-১৮)।
const Map<String, String> sourceNames = <String, String>{
  'general': 'সাধারণ প্রশ্ন',
  'book': 'বইয়ের প্রশ্ন',
  'textbook': 'টেক্সটবুক প্রশ্ন',
  'board': 'বোর্ড প্রশ্ন',
  'school': 'স্কুল প্রশ্ন',
  'college': 'কলেজ প্রশ্ন',
  'extra': 'এক্সট্রা প্রশ্ন',
  'admission': 'Admission প্রশ্ন',
  'english_version': 'English Version',
  'akkharpatra': 'অক্ষরপত্র',
  'mahbub': 'মাহবুবুর রহমান',
};

/// কোন ক্লাসে কোন কোন source থাকবে।
/// ক্লাস ১-৮: টেক্সটবুক / এক্সট্রা প্রশ্ন (বইয়ের প্রশ্ন database-এ
/// 'textbook' নামেই তোলা; পুরনো 'general' থাকলে filter/dashboard-এ
/// dynamic-ভাবে নিজে নিজেই আসে)।
/// SSC: টেক্সটবুক / বোর্ড / স্কুল / এক্সট্রা প্রশ্ন।
/// HSC: টেক্সটবুক / বোর্ড / কলেজ / এক্সট্রা প্রশ্ন।
/// Admission: সাধারণ / এক্সট্রা প্রশ্ন।
/// বিষয়ভেদে source: উচ্চতর গণিত ১ম ও ২য় পত্রে (HSC) বইয়ের প্রশ্ন অক্ষরপত্র নামে।
/// English 1st/2nd Paper (Class 6+): বইয়ের ভেতরের
/// textbook-internal exercise প্রশ্ন দেখানো যাবে না
/// (akter, ২০২৬-১২-২৫) — শুধু board + test-paper
/// (school/college) + extra। Data server-এ থাকবে,
/// app-এ filter। Class 1-5 unit textbook প্রশ্ন আগের মতোই।
bool _isEnglishPaperName(String subject, {bool? first}) {
  final String sub = canonicalSubject(subject).trim().toLowerCase();
  final bool isFirst = sub == 'english 1st paper' ||
      sub == 'english first paper' ||
      sub == 'english paper 1' ||
      sub == 'english 1st' ||
      sub.contains('ইংরেজি ১ম') ||
      sub.contains('english ১ম') ||
      sub == 'ইংরেজি-১' ||
      sub == 'english-1';
  final bool isSecond = sub == 'english 2nd paper' ||
      sub == 'english second paper' ||
      sub == 'english paper 2' ||
      sub == 'english 2nd' ||
      sub.contains('ইংরেজি ২য়') ||
      sub.contains('english ২য়') ||
      sub == 'ইংরেজি-২' ||
      sub == 'english-2';
  if (first == true) return isFirst;
  if (first == false) return isSecond;
  return isFirst || isSecond;
}

bool isEnglishPaperSubject(int classNo, String subject) {
  if (normalizeClassNo(classNo) < 6) return false;
  return _isEnglishPaperName(subject);
}

const List<String> kEnglishPaperSources = <String>[
  'board',
  'school',
  'college',
  'extra',
];

/// Source policy সব জায়গায় canonical রূপে মিলবে —
/// 'Text Book'/'text_book'/'বইয়ের প্রশ্ন' যেন textbook
/// নিষেধাজ্ঞা ফাঁকি দিয়ে ঢুকতে না পারে।
bool isTextbookInternalSource(String source) {
  final String c = canonicalSource(source);
  return c == 'textbook' || c == 'book' || c == 'general';
}

/// English 1st Paper শুধু SSC/HSC/Admission-এ (akter, ২০২৬-১২-২৫):
/// এই তিন স্তরে textbook প্রশ্ন নিষেধ — dashboard-এ Textbook
/// সারি/option-ই থাকবে না (blank/disabled নয়, অনুপস্থিত),
/// source filter-এও textbook option থাকবে না।
bool isEnglishFirstPaperSubject(int classNo, String subject) {
  final int c = normalizeClassNo(classNo);
  if (c != 9 && c != 11 && c != 13) return false;
  return _isEnglishPaperName(subject, first: true);
}

/// পরিচালনা dashboard-এ এই সারি দেখানো যাবে না:
/// - ক্লাস ১-৮: School/College সারি নয় (blank "Not uploaded
///   yet"-ও নয়) — ওদের school/college প্রশ্ন দরকার নেই।
/// - English 1st (SSC/HSC/Admission): textbook-জাতীয়
///   (textbook/book/general) সারি নয়, database-এ থাকলেও নয়।
bool dashboardSourceHidden(int classNo, String subject, String source) {
  final int c = normalizeClassNo(classNo);
  final String src = canonicalSource(source);
  if (c <= 8 && (src == 'school' || src == 'college')) return true;
  if (isEnglishFirstPaperSubject(c, subject) && isTextbookInternalSource(src)) {
    return true;
  }
  return false;
}

/// Source filter-এ option দেখাবে কিন্তু disabled (ধূসর, select
/// করা যাবে না, default-এও selected নয়): ক্লাস ১-৮-এ
/// School/College (akter, ২০২৬-১২-২৫)।
bool sourceFilterDisabled(int classNo, String source) {
  final String src = canonicalSource(source);
  return normalizeClassNo(classNo) <= 8 &&
      (src == 'school' || src == 'college');
}

List<String> sourcesForSubject(int classNo, String subject) {
  classNo = normalizeClassNo(classNo);
  // EV/alias নামেও একই source policy (Higher Math = উচ্চতর
  // গণিত, ICT = তথ্য ও যোগাযোগ প্রযুক্তি)।
  final String base =
      banglaSubjectForEnglishVersion(subject) ?? canonicalSubject(subject);
  if (isEnglishPaperSubject(classNo, subject)) {
    // Class 6-8 pool textbook/general/school-এ থাকে —
    // board+extra only হলে সব slot 0 (bw live audit)।
    if (classNo <= 8) {
      return const <String>['textbook', 'general', 'school', 'extra', 'board'];
    }
    return kEnglishPaperSources;
  }
  if (classNo >= 11 &&
      (base == 'উচ্চতর গণিত ১ম পত্র' || base == 'উচ্চতর গণিত ২য় পত্র')) {
    return const <String>[
      'akkharpatra',
      'board',
      'textbook',
      'college',
      'extra',
      'book',
      'general'
    ];
  }
  if (classNo >= 11 && base == 'তথ্য ও যোগাযোগ প্রযুক্তি') {
    return const <String>[
      'mahbub',
      'board',
      'textbook',
      'college',
      'extra',
      'book',
      'general'
    ];
  }
  return sourcesForClass(classNo);
}

List<String> sourcesForClass(int classNo) {
  classNo = normalizeClassNo(classNo);
  if (classNo <= 8) {
    return const <String>['textbook', 'school', 'extra', 'general', 'book'];
  }
  if (classNo == 13) {
    return const <String>['general', 'extra', 'book', 'textbook'];
  }
  if (classNo == 9) {
    return const <String>[
      'textbook',
      'board',
      'school',
      'extra',
      'general',
      'book'
    ];
  }
  return const <String>[
    'textbook',
    'board',
    'college',
    'extra',
    'general',
    'book'
  ];
}

/// ── English সাজানো (akter preview v2, ২০২৬-১২-২৫) ──
/// Preview-র section/topic তালিকা এক জায়গায়: Subject shelf-এ
/// Seen/Unseen box-এর নিচে (1st Paper) আর English 2nd /
/// Admission English-এ এই section-গুলোই দেখায়। Topic-এ tap
/// করলে ওই topic-এর প্রশ্নের তালিকা খোলে — chapter filter
/// [resolveEnglishTopicChapter] দিয়ে আসল stored chapter
/// নামের সঙ্গে মিলিয়ে নেওয়া হয়, না মিললে topic-এর নিজের
/// chapter নামেই খোলে (সৎ খালি অবস্থা, ভুয়া প্রশ্ন নয়)।
class EnglishTopic {
  const EnglishTopic(
    this.title, {
    this.subtitle = '',
    this.marks = '',
    this.chapter = '',
    this.keywords = const <String>[],
    this.count = 1,
    this.answerCount = 0,
    this.passageKind = '',
    this.wholeTable = false,
    this.instruction = '',
    this.marksExpression = '',
  });
  final String title;
  final String subtitle;
  final String marks;

  /// প্রশ্ন খোলার chapter filter (ফাঁকা হলে title-ই)।
  final String chapter;

  /// Stored chapter নাম খুঁজতে keyword (taxonomy তালিকায়)।
  final List<String> keywords;

  /// কারিগরি English slot-এর sub-item সংখ্যা/উত্তর সংখ্যা/
  /// passage ধরন — সাধারণ pattern-এ default-ই থাকে,
  /// englishPatternSlots-এর কারিগরি শাখা এগুলো পড়ে।
  final int count;
  final int answerCount;
  final String passageKind;
  final bool wholeTable;
  final String instruction;
  final String marksExpression;
  String get chapterFilter => chapter.isEmpty ? title : chapter;
}

class EnglishSection {
  const EnglishSection(this.title, this.topics, {this.peach = false});
  final String title;
  final List<EnglishTopic> topics;

  /// Preview-র peach (Writing) ভাগ — রঙ আলাদা।
  final bool peach;
}

bool _isEnglishSubjectName(String subject) {
  final String sub = canonicalSubject(subject).trim().toLowerCase();
  // Word-boundary: 'English Version Chemistry'/'English
  // Literature' English বিষয় নয়; শুধু English/ইংরেজি
  // নিজে বা তার paper রূপ।
  return sub == 'english' ||
      sub == 'english for today' ||
      sub == 'ইংরেজি' ||
      _isEnglishPaperName(subject) ||
      RegExp(r'^english (1st|2nd|first|second)( paper)?$').hasMatch(sub);
}

bool isEnglishFirstPaperName(int classNo, String subject) {
  if (!const <int>[6, 7, 8, 9, 11].contains(normalizeClassNo(classNo))) {
    return false;
  }
  return _isEnglishPaperName(subject, first: true);
}

bool isEnglishSecondPaperName(int classNo, String subject) {
  if (!const <int>[6, 7, 8, 9, 11].contains(normalizeClassNo(classNo))) {
    return false;
  }
  return _isEnglishPaperName(subject, first: false);
}

/// Admission English (class 13, subject শুধু 'English'):
/// আলাদা 1st/2nd paper নেই — Admission Grammar + Vocabulary।
bool isAdmissionEnglish(int classNo, String subject) =>
    normalizeClassNo(classNo) == 13 && _isEnglishSubjectName(subject);

const List<EnglishTopic> _admissionGrammarTopics = <EnglishTopic>[
  EnglishTopic('Parts of Speech', keywords: <String>['parts of speech']),
  EnglishTopic('Noun · Number · Gender',
      chapter: 'Noun', keywords: <String>['noun', 'number', 'gender']),
  EnglishTopic('Pronoun', keywords: <String>['pronoun']),
  EnglishTopic('Verb · Tense · Right Form of Verb',
      chapter: 'Right Form of Verb',
      keywords: <String>['right form of verb', 'tense', 'verb']),
  EnglishTopic('Adverb · Adjective',
      chapter: 'Adjective', keywords: <String>['adjective', 'adverb']),
  EnglishTopic('Prepositions',
      chapter: 'Preposition', keywords: <String>['preposition']),
  EnglishTopic('Conjunction', keywords: <String>['conjunction']),
  EnglishTopic('Clause & Phrase · Sentence',
      chapter: 'Phrase, Clause & Idioms',
      keywords: <String>['clause', 'phrase']),
  EnglishTopic('Voice · Narration',
      chapter: 'Narration', keywords: <String>['narration', 'voice']),
  EnglishTopic('Conditional Sentence',
      chapter: 'Conditional', keywords: <String>['conditional']),
  EnglishTopic('Article', chapter: 'Articles', keywords: <String>['article']),
  EnglishTopic('Tag Question', keywords: <String>['tag question']),
  EnglishTopic('Punctuation', keywords: <String>['punctuation']),
  EnglishTopic('Framing WH Question',
      chapter: 'WH Question', keywords: <String>['wh question', 'framing']),
  EnglishTopic('Sentence Correction · Pin-Point Error',
      chapter: 'Correction',
      keywords: <String>['correction', 'pin-point', 'common mistake']),
  EnglishTopic('Correct Spelling',
      chapter: 'Spelling', keywords: <String>['spelling']),
  EnglishTopic('Degree · Transformation of Sentence',
      chapter: 'Transformation of Sentence',
      keywords: <String>['transformation', 'degree']),
  EnglishTopic('Embedded Question', keywords: <String>['embedded question']),
  EnglishTopic('Parallelism · Redundancy · Inversion',
      keywords: <String>['parallelism', 'redundancy', 'inversion']),
  EnglishTopic('Modal Auxiliaries',
      chapter: 'Modal', keywords: <String>['modal']),
  EnglishTopic('Completing Sentence · Fill in the Blanks',
      chapter: 'Completing Sentence',
      keywords: <String>['completing sentence', 'fill in the blank']),
  EnglishTopic('Group Verb', keywords: <String>['group verb']),
  EnglishTopic('Comprehension', keywords: <String>['comprehension']),
  EnglishTopic('Dangling Modifier · Miscellaneous',
      chapter: 'Modifiers',
      keywords: <String>['dangling', 'modifier', 'miscellaneous']),
];

const List<EnglishTopic> _admissionVocabularyTopics = <EnglishTopic>[
  EnglishTopic('Synonym & Antonym',
      chapter: 'Vocabulary', keywords: <String>['synonym', 'antonym']),
  EnglishTopic('Correct Spelling',
      chapter: 'Spelling', keywords: <String>['spelling']),
  EnglishTopic('Group Verb', keywords: <String>['group verb']),
  EnglishTopic('Phrase & Idioms',
      chapter: 'Translation & Idioms', keywords: <String>['idiom', 'phrase']),
  EnglishTopic('One-Word Substitution',
      keywords: <String>['one-word', 'one word substitution']),
  EnglishTopic('Appropriate Preposition',
      chapter: 'Preposition',
      keywords: <String>['appropriate preposition', 'preposition']),
  EnglishTopic('Analogy', keywords: <String>['analogy']),
  EnglishTopic('Translation and Proverb',
      chapter: 'Translation & Idioms',
      keywords: <String>['translation', 'proverb']),
];

List<EnglishSection> _grammar68Sections(List<EnglishTopic> writing) =>
    <EnglishSection>[
      // Sample/marks অনুযায়ী Q1–Q8 (akter, build 171):
      // Q1 Gap with box, Q2 Substitution, Q3 Right form,
      // Q4 Reported speech, Q5 Changing, Q6 Punctuation,
      // তারপর Writing Q7–Q8। Without-clues/Suffix-Prefix
      // এই pattern-এ নেই — screen-এ নয়, data থাকে,
      // পরিচালনায় সব chapter আছে।
      const EnglishSection('Grammar — Q1–Q6', <EnglishTopic>[
        EnglishTopic('Fill in the Blanks with Clues',
            marks: 'Q1 · 5',
            keywords: <String>['with clues', 'gap filling with clues']),
        EnglishTopic('Substitution Table',
            marks: 'Q2 · 5', keywords: <String>['substitution table']),
        EnglishTopic('Right Form of Verbs', marks: 'Q3 · 5', keywords: <String>[
          'right form of verb',
          'right forms of verb',
          'correct form of verb'
        ]),
        EnglishTopic('Changing / Reported Speech',
            marks: 'Q4 · 5',
            chapter: 'Narration',
            keywords: <String>['narration', 'reported speech']),
        EnglishTopic('Changing Sentences',
            marks: 'Q5 · 5',
            keywords: <String>['changing sentence', 'transformation']),
        EnglishTopic('Capitalization & Punctuation',
            marks: 'Q6 · 5',
            keywords: <String>[
              'capitalization',
              'capitalisation',
              'punctuation'
            ]),
      ]),
      EnglishSection('Writing — Q7–Q8', writing, peach: true),
    ];

/// Preview অনুযায়ী section তালিকা। Class 1–5 (একটাই English,
/// Unit passage + unit তালিকা) আর Class 7–8 English 1st
/// (textbook Unit অধ্যায় তালিকা) — এদের আলাদা section নেই,
/// shelf-এর unit/chapter তালিকাই preview-র সাজ।

/// কারিগরি English-এর আসল pattern (BTEB, যাচাই
/// 2026-12-30) — সাধারণ SSC/HSC English 1st/2nd Paper-এর
/// ১০০ নম্বর নয়: মোট ১০০ = ধারাবাহিক ৪০ + চূড়ান্ত
/// (বোর্ড) ৬০। আগে ইংরেজি-২ সাধারণ SSC English 2nd
/// Paper pattern (Grammar ৬০ + Composition ৪০) পেত,
/// ইংরেজি-১ পেত সাধারণ 1st Paper pattern — দুটোই ভুল।
/// - SSC ইংরেজি-২: BTEB ২০২৪ বোর্ড paper + প্রবিধান
///   ২০২৫ syllabus মানবণ্টন মিলিয়ে (Part A ১৮ + B ২৪
///   + C ১৮ = ৬০)।
/// - HSC ইংরেজি-১/-২: BTEB syllabus (HSC Vocational/
///   BMT, ২০২৫-২৬ থেকে কার্যকর) — Part A ২৪ + B ২০ +
///   C ১৬ = ৬০।
/// - SSC ইংরেজি-১: বিস্তারিত slot মানবণ্টন যাচাই হয়নি
///   (held) — ভুল সাধারণ pattern-এর বদলে ফাঁকা, Auto
///   Full Standard-ও আসবে না; generic count চলবে।
List<EnglishSection> karigariEnglishSections(int classNo, String subject) {
  final int c = normalizeClassNo(classNo);
  final String t = canonicalSubject(subject).trim().toLowerCase();
  final bool second = t.endsWith('-২') || t.endsWith('-2');
  if (c == 9 && second) {
    return const <EnglishSection>[
      EnglishSection('Part A—Seen & Unseen Comprehension', <EnglishTopic>[
        EnglishTopic('Seen Passage · MCQ',
            marks: 'Q1 · 4',
            count: 4,
            passageKind: 'seen',
            marksExpression: '1×4=4',
            instruction:
                'Choose the best answer from the four alternatives and put them in a complete sentence.',
            keywords: <String>['seen passage mcq', 'seen mcq']),
        EnglishTopic('Seen Passage · Answering Questions',
            marks: 'Q2 · 5',
            count: 5,
            passageKind: 'seen',
            marksExpression: '1×5=5',
            instruction: 'Answer the following questions in brief.',
            keywords: <String>[
              'seen passage answering',
              'answering questions'
            ]),
        EnglishTopic('Unseen Passage · Gap Filling with Clues',
            marks: 'Q3 · 4',
            passageKind: 'unseen',
            wholeTable: true,
            marksExpression: '1×4=4',
            instruction:
                'Fill in the blanks with suitable words from the box given below.',
            keywords: <String>['unseen', 'gap filling', 'fill in the blanks']),
        EnglishTopic('Unseen Passage · Summary',
            marks: 'Q4 · 5',
            passageKind: 'unseen',
            instruction: 'Summarize the above passage in your own words.',
            keywords: <String>['summary', 'summarize']),
      ]),
      EnglishSection('Part B—Grammar', <EnglishTopic>[
        EnglishTopic('Right Form of Verbs',
            marks: 'Q5 · 4',
            wholeTable: true,
            marksExpression: '1×4=4',
            instruction:
                'Use the right form of verbs in the following sentences (any four).',
            keywords: <String>['right form of verb', 'right forms of verb']),
        EnglishTopic('Changing Speech / Narration',
            marks: 'Q6 · 4',
            chapter: 'Narration',
            wholeTable: true,
            marksExpression: '1×4=4',
            instruction: 'Change the form of speech (any four).',
            keywords: <String>['narration', 'speech', 'reported speech']),
        EnglishTopic('Changing Sentences',
            marks: 'Q7 · 4',
            wholeTable: true,
            marksExpression: '1×4=4',
            instruction:
                'Transform the following sentences as directed (any four).',
            keywords: <String>['changing sentence', 'transformation']),
        EnglishTopic('Tag Questions',
            marks: 'Q8 · 4',
            wholeTable: true,
            marksExpression: '1×4=4',
            instruction:
                'Add appropriate tag questions to the following sentences (any four).',
            keywords: <String>['tag question']),
        EnglishTopic('Capitalization & Punctuation',
            marks: 'Q9 · 4',
            chapter: 'Punctuation',
            wholeTable: true,
            marksExpression: '1×4=4',
            instruction:
                'Use correct punctuation marks and capital letters in the following passage.',
            keywords: <String>['punctuation', 'capitalization']),
        EnglishTopic('Connectors / Linkers',
            marks: 'Q10 · 4',
            chapter: 'Connectors',
            wholeTable: true,
            marksExpression: '1×4=4',
            instruction:
                'Fill in the blanks using connectors given in the box below (any four).',
            keywords: <String>['connector', 'linker']),
      ]),
      EnglishSection(
          'Part C—Composition',
          <EnglishTopic>[
            EnglishTopic('Composition / Completing Story',
                marks: 'Q11 · 9',
                wholeTable: true,
                instruction:
                    'Write a composition on the following topic, or complete the following story.',
                keywords: <String>['composition', 'completing story']),
            EnglishTopic('Dialogue / Describing Graph-Chart',
                marks: 'Q12 · 9',
                chapter: 'Dialogue',
                wholeTable: true,
                instruction:
                    'Write a dialogue on the following topic, or describe the following graph/chart.',
                keywords: <String>['dialogue', 'graph', 'chart']),
          ],
          peach: true),
    ];
  }
  if (c == 11 && !second) {
    return const <EnglishSection>[
      EnglishSection('Part A—Seen & Unseen Comprehension', <EnglishTopic>[
        EnglishTopic('Seen Passage · MCQ',
            marks: 'Q1 · 3',
            count: 6,
            passageKind: 'seen',
            marksExpression: '0.5×6=3',
            instruction: 'Choose the correct answer from the alternatives.',
            keywords: <String>['seen passage mcq', 'seen mcq']),
        EnglishTopic('Seen Passage · Short Answer Questions',
            marks: 'Q2 · 8',
            count: 4,
            passageKind: 'seen',
            marksExpression: '2×4=8',
            instruction: 'Answer the following questions.',
            keywords: <String>[
              'seen passage answering',
              'answering questions',
              'short answer'
            ]),
        EnglishTopic('Seen Passage · Vocabulary Matching',
            marks: 'Q3 · 3',
            passageKind: 'seen',
            wholeTable: true,
            marksExpression: '0.5×6=3',
            instruction:
                'Match the words with their meanings from the passage.',
            keywords: <String>['vocabulary', 'matching']),
        EnglishTopic('Unseen Passage · Gap Filling with Clues',
            marks: 'Q4 · 4',
            passageKind: 'unseen',
            wholeTable: true,
            marksExpression: '0.5×8=4',
            instruction: 'Fill in the gaps with suitable words from the box.',
            keywords: <String>['unseen', 'gap filling', 'fill in the gaps']),
        EnglishTopic('Unseen Passage · Summary',
            marks: 'Q5 · 6',
            passageKind: 'unseen',
            instruction: 'Summarize the passage in your own words.',
            keywords: <String>['summary', 'summarizing']),
      ]),
      EnglishSection('Part B—Grammar', <EnglishTopic>[
        EnglishTopic('Synonym / Antonym',
            marks: 'Q6 · 4',
            wholeTable: true,
            marksExpression: '1×4=4',
            instruction:
                'Write the synonym or antonym of the following words as directed.',
            keywords: <String>['synonym', 'antonym']),
        EnglishTopic('Capitalization & Punctuation',
            marks: 'Q7 · 4',
            chapter: 'Punctuation',
            wholeTable: true,
            marksExpression: '0.5×8=4',
            instruction:
                'Rewrite the following text correcting the errors in capitalization and punctuation.',
            keywords: <String>['punctuation', 'capitalization']),
        EnglishTopic('Right Form of Verbs',
            marks: 'Q8 · 4',
            wholeTable: true,
            marksExpression: '1×4=4',
            instruction:
                'Fill in the gaps with the correct form of verbs as per subject and context.',
            keywords: <String>['right form of verb', 'right forms of verb']),
        EnglishTopic('Voice Change',
            marks: 'Q9 · 4',
            chapter: 'Voice',
            wholeTable: true,
            marksExpression: '1×4=4',
            instruction: 'Change the voice of the following sentences.',
            keywords: <String>['voice']),
        EnglishTopic('Prepositions',
            marks: 'Q10 · 4',
            chapter: 'Preposition',
            wholeTable: true,
            marksExpression: '0.5×8=4',
            instruction: 'Fill in the gaps with appropriate prepositions.',
            keywords: <String>['preposition']),
      ]),
      EnglishSection(
          'Part C—Composition',
          <EnglishTopic>[
            EnglishTopic('Formal Letter',
                marks: 'Q11 · 8',
                wholeTable: true,
                instruction: 'Write a formal letter on the following topic.',
                keywords: <String>['formal letter', 'application', 'letter']),
            EnglishTopic('Paragraph',
                marks: 'Q12 · 8',
                wholeTable: true,
                instruction: 'Write a paragraph on the following topic.',
                keywords: <String>['paragraph']),
          ],
          peach: true),
    ];
  }
  if (c == 11 && second) {
    return const <EnglishSection>[
      EnglishSection('Part A—Seen & Unseen Comprehension', <EnglishTopic>[
        EnglishTopic('Seen Passage · MCQ',
            marks: 'Q1 · 3',
            count: 6,
            passageKind: 'seen',
            marksExpression: '0.5×6=3',
            instruction: 'Choose the correct answer from the alternatives.',
            keywords: <String>['seen passage mcq', 'seen mcq']),
        EnglishTopic('Seen Passage · Short Answer Questions',
            marks: 'Q2 · 6',
            count: 3,
            passageKind: 'seen',
            marksExpression: '2×3=6',
            instruction: 'Answer the following questions.',
            keywords: <String>[
              'seen passage answering',
              'answering questions',
              'short answer'
            ]),
        EnglishTopic('Seen Passage · Flow Chart',
            marks: 'Q3 · 5',
            passageKind: 'seen',
            wholeTable: true,
            marksExpression: '1×5=5',
            instruction:
                'Make a flow chart showing the information in the passage.',
            keywords: <String>['flow chart']),
        EnglishTopic('Unseen Passage · Gap Filling without Clues',
            marks: 'Q4 · 4',
            passageKind: 'unseen',
            wholeTable: true,
            marksExpression: '0.5×8=4',
            instruction:
                'Fill in the blanks with suitable words. Use only one word for each gap.',
            keywords: <String>['unseen', 'gap filling', 'fill in the blanks']),
        EnglishTopic('Unseen Passage · Re-arranging Sentences',
            marks: 'Q5 · 6',
            chapter: 'Rearranging',
            wholeTable: true,
            instruction:
                'Rearrange the following sentences in a coherent order.',
            keywords: <String>['rearrang', 're-arrang']),
      ]),
      EnglishSection('Part B—Grammar', <EnglishTopic>[
        EnglishTopic('Special Uses of Words / Phrases',
            marks: 'Q6 · 3',
            wholeTable: true,
            marksExpression: '0.5×6=3',
            instruction:
                'Complete the sentences with suitable words/phrases given in the box.',
            keywords: <String>['special phrase', 'special use']),
        EnglishTopic('Modifiers',
            marks: 'Q7 · 3',
            wholeTable: true,
            marksExpression: '0.5×6=3',
            instruction:
                'Use the modifiers as directed in the following sentences.',
            keywords: <String>['modifier']),
        EnglishTopic('Changing Speech / Narration',
            marks: 'Q8 · 5',
            chapter: 'Narration',
            wholeTable: true,
            marksExpression: '1×5=5',
            instruction: 'Change the following sentences into indirect speech.',
            keywords: <String>['narration', 'speech', 'reported speech']),
        EnglishTopic('Connectors',
            marks: 'Q9 · 3',
            wholeTable: true,
            marksExpression: '0.5×6=3',
            instruction: 'Complete the passage using suitable connectors.',
            keywords: <String>['connector']),
        EnglishTopic('Changing Sentences',
            marks: 'Q10 · 6',
            wholeTable: true,
            marksExpression: '1×6=6',
            instruction: 'Change the following sentences as directed.',
            keywords: <String>['changing sentence', 'transformation']),
      ]),
      EnglishSection(
          'Part C—Composition',
          <EnglishTopic>[
            EnglishTopic('Job Application with CV',
                marks: 'Q11 · 8',
                chapter: 'CV',
                wholeTable: true,
                instruction:
                    'Write a job application with CV for the following post.',
                keywords: <String>['cv', 'job application', 'application']),
            EnglishTopic('Describing Graphs and Charts',
                marks: 'Q12 · 8',
                chapter: 'Graph / Chart',
                wholeTable: true,
                instruction: 'Describe the following graph/chart.',
                keywords: <String>['graph', 'chart']),
          ],
          peach: true),
    ];
  }
  return const <EnglishSection>[];
}

final Map<String, List<EnglishSection>> _ffSectionsCache =
    <String, List<EnglishSection>>{};

List<EnglishSection> englishSectionsFor(int classNo, String subject) {
  // ff #28: section list প্রতি call-এ নতুন করে বানানো নয়।
  final String cacheKey = '${normalizeClassNo(classNo)}|$subject';
  final List<EnglishSection>? hit = _ffSectionsCache[cacheKey];
  if (hit != null) return hit;
  final List<EnglishSection> out =
      _englishSectionsForUncached(classNo, subject);
  if (_ffSectionsCache.length > 128) _ffSectionsCache.clear();
  _ffSectionsCache[cacheKey] = out;
  return out;
}

List<EnglishSection> _englishSectionsForUncached(
    int classNo, String subject) {
  final int c = normalizeClassNo(classNo);
  // কারিগরি English: BTEB pattern-ই, সাধারণ 1st/2nd
  // Paper section নয় (SSC ইংরেজি-১ held — ফাঁকা)।
  if (isKarigariEnglishSubject(subject)) {
    return karigariEnglishSections(c, subject);
  }
  if (isAdmissionEnglish(c, subject)) {
    return const <EnglishSection>[
      EnglishSection('Admission Grammar — MCQ', _admissionGrammarTopics),
      EnglishSection('Admission Vocabulary — MCQ', _admissionVocabularyTopics,
          peach: true),
    ];
  }
  if (isEnglishFirstPaperName(c, subject)) {
    if (c >= 6 && c <= 8) {
      // Sample/marks Q1–Q13 (akter, build 171): Seen
      // Q1–Q4 + Unseen Q5–Q7 passage box-এ, নিচে
      // Q8 Matching → Q9 Re-arranging → Q10 Poems →
      // Writing Q11 Story → Q12 Paragraph → Q13 Dialogue।
      // আগে Class 7–8-এ এই section-ই ছিল না, Class 6-এ
      // Poems ছিল না আর Writing-এর ক্রম উল্টো ছিল।
      return const <EnglishSection>[
        EnglishSection('Reading — Q8–Q10', <EnglishTopic>[
          EnglishTopic('Matching',
              marks: 'Q8 · 5', keywords: <String>['matching']),
          EnglishTopic('Re-arranging',
              marks: 'Q9 · 8',
              chapter: 'Rearranging',
              keywords: <String>['re-arrang', 'rearrang']),
          EnglishTopic('Questions from Poems',
              marks: 'Q10 · 10', chapter: 'Poems', keywords: <String>['poem']),
        ]),
        EnglishSection(
            'Writing — Q11–Q13',
            <EnglishTopic>[
              EnglishTopic('Completing Story',
                  marks: 'Q11 · 10',
                  keywords: <String>['completing story', 'complete the story']),
              EnglishTopic('Writing Paragraph',
                  marks: 'Q12 · 10',
                  chapter: 'Paragraph',
                  keywords: <String>['paragraph']),
              EnglishTopic('Dialogue Writing',
                  marks: 'Q13 · 10',
                  chapter: 'Dialogue',
                  keywords: <String>['dialogue']),
            ],
            peach: true),
      ];
    }
    if (c == 9) {
      // New pattern only (akter, 2026-12-26): Seen/Unseen
      // box-এ Q1–Q5, নিচে শুধু Q6–Q11। Old-pattern item
      // (Cloze/Letter/Paragraph/Graph) screen-এ নেই —
      // data database-এই থাকে, মুছে ফেলা হয়নি। পুরোনো
      // board প্রশ্ন নতুন Q-slot-এই আসে।
      return const <EnglishSection>[
        EnglishSection('Reading — Q6–Q9', <EnglishTopic>[
          EnglishTopic('Matching',
              marks: 'Q6 · 5', keywords: <String>['matching']),
          EnglishTopic('Rearranging',
              marks: 'Q7 · 8',
              chapter: 'Rearranging',
              keywords: <String>['rearrang', 're-arrang']),
          EnglishTopic('Answering Questions from Poems',
              marks: 'Q8 · 10', chapter: 'Poems', keywords: <String>['poem']),
          EnglishTopic('Answering Questions from Stories',
              marks: 'Q9 · 10',
              chapter: 'Stories',
              keywords: <String>['stories']),
        ]),
        EnglishSection(
            'Written — Q10–Q11',
            <EnglishTopic>[
              EnglishTopic('Completing Story',
                  marks: 'Q10 · 15',
                  keywords: <String>['completing story', 'complete the story']),
              EnglishTopic('Dialogue',
                  marks: 'Q11 · 15', keywords: <String>['dialogue']),
            ],
            peach: true),
      ];
    }
    if (c == 11) {
      // New pattern only (akter, 2026-12-26): Seen Q1 box-এর
      // নিচে Q2 Flow Chart → Q3 Summary → Q4/Q5 Cloze →
      // Q6 Rearranging → Writing Q7–Q11। Report/Letter/
      // Informal/Appreciating screen-এ নেই; data থাকে।
      return const <EnglishSection>[
        EnglishSection('Reading — Q2–Q6', <EnglishTopic>[
          EnglishTopic('Flow Chart',
              marks: 'Q2 · 10',
              chapter: 'Q2: Flow Chart',
              keywords: <String>['flow chart']),
          EnglishTopic('Summary Writing',
              marks: 'Q3 · 10',
              chapter: 'Q3: Summary Writing',
              keywords: <String>['summary', 'summar']),
          EnglishTopic('Fill in the Blanks with Clues',
              marks: 'Q4 · 5',
              chapter: 'Part B: Cloze Test with Clues',
              keywords: <String>['cloze test with clues']),
          EnglishTopic('Fill in the Blanks without Clues',
              marks: 'Q5 · 10',
              chapter: 'Part B: Cloze Test without Clues',
              keywords: <String>['cloze test without clues']),
          EnglishTopic('Rearranging',
              marks: 'Q6 · 10',
              chapter: 'Part B: Rearranging Sentences',
              keywords: <String>['rearrang']),
        ]),
        EnglishSection(
            'Writing — Q7–Q11',
            <EnglishTopic>[
              EnglishTopic('Paragraph',
                  marks: 'Q7 · 10',
                  chapter: 'Writing Paragraph',
                  keywords: <String>['paragraph']),
              EnglishTopic('Completing Story',
                  marks: 'Q8 · 7',
                  keywords: <String>['completing story', 'complete the story']),
              EnglishTopic('E-mail',
                  marks: 'Q9 · 5', keywords: <String>['e-mail', 'email']),
              EnglishTopic('Graph / Chart',
                  marks: 'Q10 · 10',
                  chapter: 'Analysing Graph/Chart/Map (Part C)',
                  keywords: <String>['graph', 'chart']),
              EnglishTopic('Theme of Poem',
                  marks: 'Q11 · 8',
                  chapter: 'Theme',
                  keywords: <String>['theme', 'appreciating']),
            ],
            peach: true),
      ];
    }
    return const <EnglishSection>[];
  }
  if (isEnglishSecondPaperName(c, subject)) {
    if (c == 6) {
      return _grammar68Sections(const <EnglishTopic>[
        EnglishTopic('Letter / Application / E-mail',
            marks: 'Q7 · 8',
            chapter: 'Letter',
            keywords: <String>['letter', 'application', 'e-mail', 'email']),
        EnglishTopic('Writing Composition',
            marks: 'Q8 · 12',
            chapter: 'Composition',
            keywords: <String>['composition']),
      ]);
    }
    if (c == 7 || c == 8) {
      // আসল stored Q7/Q8 chapter নামই filter (audit
      // 2026-12-26): 'Letter writing' দিলে textbook Unit
      // chapter আসত, 'Developing Composition' দিলে Class 8-এ
      // textbook chapter এসে Short Composition (Q8) বাদ পড়ত।
      return _grammar68Sections(<EnglishTopic>[
        const EnglishTopic('Letter / Application / E-mail',
            marks: 'Q7 · 8',
            chapter: 'Letter/Application/Email (Q7)',
            keywords: <String>['letter', 'application', 'e-mail', 'email']),
        EnglishTopic('Composition',
            marks: 'Q8 · 12',
            chapter: c == 8 ? 'Short Composition (Q8)' : 'Composition (Q8)',
            keywords: <String>['composition']),
      ]);
    }
    if (c == 9) {
      // New pattern only (akter, 2026-12-26): Grammar Q1–Q9
      // হুবহু pattern order (Substitution Table Q2-তে),
      // Written Q10–Q12। Narration/Matching/Completing
      // Sentence/Dialogue/Story screen-এ নেই; data থাকে।
      // পুরোনো Cloze-with-Clues প্রশ্ন Q1 slot-এই আসে।
      return const <EnglishSection>[
        EnglishSection('Grammar — Q1–Q9', <EnglishTopic>[
          EnglishTopic('Fill in the Blanks with Box',
              marks: 'Q1 · 10',
              chapter: 'Cloze Test with Clues',
              keywords: <String>[
                'cloze test with clues',
                'fill in the blanks with clues',
                'with clues'
              ]),
          EnglishTopic('Substitution Table',
              marks: 'Q2 · 5', keywords: <String>['substitution table']),
          // Q3 marks 10 (1×10) (akter, 2026-12-27-bf total-100 root; আগে ভুল 5) —
          // Q1/Q2-এর মতোই heading-এ একবার ডানদিকে।
          EnglishTopic('Right Form of Verbs',
              marks: 'Q3 · 10',
              keywords: <String>[
                'right form of verb',
                'right forms of verb',
                'correct form of verb'
              ]),
          EnglishTopic('Changing Sentences',
              marks: 'Q4 · 10',
              keywords: <String>[
                'changing sentence',
                'transformation of sentence',
                'transformation',
                'sentence transformation'
              ]),
          EnglishTopic('Tag Questions',
              marks: 'Q5 · 5', keywords: <String>['tag question']),
          EnglishTopic('Suffix & Prefix',
              marks: 'Q6 · 5',
              chapter: 'Suffixes and Prefixes',
              keywords: <String>['suffix', 'prefix']),
          EnglishTopic('Prepositions',
              marks: 'Q7 · 5',
              chapter: 'Preposition',
              keywords: <String>['preposition']),
          EnglishTopic('Connectors',
              marks: 'Q8 · 5', keywords: <String>['connector']),
          EnglishTopic('Capitalization & Punctuation',
              marks: 'Q9 · 5',
              chapter: 'Punctuation and Capitalization',
              keywords: <String>[
                'punctuation',
                'capitalization',
                'capitalisation'
              ]),
        ]),
        EnglishSection(
            'Written — Q10–Q12',
            <EnglishTopic>[
              EnglishTopic('Paragraph Writing',
                  marks: 'Q10 · 10',
                  chapter: 'Paragraph',
                  keywords: <String>['paragraph']),
              EnglishTopic('Application / Formal Letter',
                  marks: 'Q11 · 10',
                  chapter: 'Formal Letter',
                  keywords: <String>[
                    'formal letter',
                    'application',
                    'letter',
                    'e-mail',
                    'email'
                  ]),
              EnglishTopic('Composition',
                  marks: 'Q12 · 20', keywords: <String>['composition']),
            ],
            peach: true),
      ];
    }
    if (c == 11) {
      // New pattern only (akter, 2026-12-26): HSC 2nd-এ
      // শুধু board Q1–Q16। Admission Grammar/Vocabulary
      // Admission (class 13)-এই থাকে, এখানে নয়।
      return const <EnglishSection>[
        EnglishSection('Board Exam Grammar — Part A · 60 marks', <EnglishTopic>[
          EnglishTopic('Q1 Articles',
              subtitle: 'Gap filling without clues',
              marks: '0.5×10=5',
              chapter:
                  'Question No 1: Gap Filling Activities by Using Articles',
              keywords: <String>['question no 1', 'articles']),
          EnglishTopic('Q2 Prepositions',
              subtitle: 'Gap filling without clues',
              marks: '0.5×10=5',
              chapter:
                  'Question No 2: Gap Filling Activities by Using Suitable Prepositions',
              keywords: <String>['question no 2', 'preposition']),
          EnglishTopic('Q3 Special Phrases',
              subtitle: 'was born · would rather · let alone…',
              marks: '0.5×10=5',
              chapter:
                  'Question No 3: Gap Filling with Clues by Using Some Special Phrases/Words',
              keywords: <String>['question no 3', 'special phrase']),
          EnglishTopic('Q4 Completing Sentences',
              subtitle: 'suitable clauses / phrases',
              marks: '0.5×10=5',
              chapter: 'Question No 4: Completing Sentences',
              keywords: <String>['question no 4', 'completing sentence']),
          EnglishTopic('Q5 Right Form of Verbs',
              subtitle: 'subject ও context অনুযায়ী',
              marks: '0.5×10=5',
              chapter:
                  'Question No 5: Filling in the Gaps by Using Right Form of Verbs',
              keywords: <String>[
                'question no 5',
                'right form of verb',
                'right forms of verb',
                'correct form of verb'
              ]),
          EnglishTopic('Q6 Changing Sentences',
              subtitle: 'simple/complex/compound/voice/degree',
              marks: '1×5=5',
              chapter: 'Question No 6: Changing Sentences',
              keywords: <String>['question no 6', 'changing sentence']),
          EnglishTopic('Q7 Narration',
              subtitle: 'direct → indirect',
              marks: '5',
              chapter: 'Question No 7: Changing Narrative Style',
              keywords: <String>['question no 7', 'narrative', 'narration']),
          EnglishTopic('Q8 Pronoun Reference',
              subtitle: 'unclear pronoun ঠিক করা',
              marks: '1×5=5',
              chapter: 'Question No 8: Pronoun Reference/Pronoun Agreement',
              keywords: <String>['question no 8', 'pronoun reference']),
          EnglishTopic('Q9 Modifiers',
              subtitle: 'pre-modify / post-modify',
              marks: '0.5×10=5',
              chapter: 'Question No 9: Use of Modifiers',
              keywords: <String>['question no 9', 'modifier']),
          EnglishTopic('Q10 Connectors',
              subtitle: 'sentence connectors',
              marks: '0.5×10=5',
              chapter: 'Question No 10: Use of Sentence Connectors',
              keywords: <String>['question no 10', 'connector']),
          EnglishTopic('Q11 Synonym / Antonym',
              subtitle: 'passage থেকে',
              marks: '0.5×10=5',
              chapter: 'Question No 11: Use of Synonym and Antonym',
              keywords: <String>['question no 11', 'synonym']),
          EnglishTopic('Q12 Punctuation',
              subtitle: 'ভুল ঠিক করে আবার লেখা',
              marks: '0.5×10=5',
              chapter: 'Question No 12: Punctuation',
              keywords: <String>['question no 12', 'punctuation']),
        ]),
        EnglishSection(
            'Writing / Composition — Part B · 40 marks',
            <EnglishTopic>[
              EnglishTopic('Q13 Application / Formal Letter',
                  marks: '8',
                  chapter: 'Question No 13: Writing Formal Letter',
                  keywords: <String>['question no 13', 'formal letter']),
              EnglishTopic('Q14 Report Writing',
                  marks: '8',
                  chapter: 'Question No 14: Writing Report',
                  keywords: <String>[
                    'writing report',
                    'report writing',
                    'report'
                  ]),
              EnglishTopic('Q15 Paragraph Writing',
                  subtitle: '150 words',
                  marks: '10',
                  chapter: 'Question No 15: Writing Paragraph',
                  keywords: <String>['writing paragraph', 'paragraph']),
              EnglishTopic('Q16 Composition',
                  subtitle: '200 words',
                  marks: '14',
                  chapter: 'Question No 16: Writing Composition',
                  keywords: <String>['composition']),
            ],
            peach: true),
      ];
    }
  }
  return const <EnglishSection>[];
}

/// English pattern-এর একটাই root model (akter, 2026-12-26
/// build 173): main number (Q1/Q2…) + তার অধীনে sub-number
/// (a)(b)(c)…, আসল marks, section heading (Reading Test /
/// Writing Test) আর instruction — Practice, প্রশ্ন বানানো,
/// Sample, paper preview, PDF সবাই এখান থেকেই নেয়। আগে
/// প্রতিটা জায়গায় আলাদা হিসাব ছিল বলে paper-এ sequential
/// নম্বর (Substitution Q18), সব short-এ marks 2, আর Full
/// Standard-এ slot count 1 হয়ে যেত।
class EnglishPatternSlot {
  const EnglishPatternSlot({
    required this.q,
    required this.label,
    required this.marks,
    required this.count,
    required this.section,
    required this.instruction,
    this.chapter = '',
    this.keywords = const <String>[],
    this.passageKind = '',
    this.passageSection = '',
    this.wholeTable = false,
    this.answerCount = 0,
    this.marksExpression = '',
  });
  final String q; // Q1, Q2…
  final String label;
  final double marks; // পুরো slot-এর marks
  final int count; // sub-item কয়টা (a)(b)…
  final String section; // Reading Test / Writing Test / Grammar…
  final String instruction;
  final String chapter;
  final List<String> keywords;
  final String passageKind; // seen / unseen / ''
  final String passageSection; // Q1, Q2, Q1A…
  final bool wholeTable; // Information Transfer: পুরো টেবিল এক item
  // কয়টার উত্তর দিতে হবে: MCQ 7-এর 7টাই, Poem/Story
  // 8টার মধ্যে any 5। 0 হলে count-ই। আগে count==7 মানেই
  // cap 5 ধরা হতো বলে MCQ 7 marks-এর বদলে 5, Poem/Story
  // 10-এর বদলে 7.14 যোগ হতো (header-এ 80.142857…).
  final int answerCount;
  // Board heading-এর ডানদিকের marks রূপ (SSC Eng1: 1×7=7);
  // ফাঁকা হলে শুধু মোট marks।
  final String marksExpression;

  int get effectiveAnswerCount => answerCount > 0 ? answerCount : count;

  /// Sub-number (a)(b)(c)… root label (akter, 2026-12-27-bs):
  /// Practice, প্রশ্ন বানানো, Sample, A4 preview, PDF — সব
  /// surface এই এক জায়গা থেকেই নেয়, A4-only নয়। SSC Q8
  /// Poems/Q9 Stories (8টা, any five) আর HSC Q1 A/B-সহ
  /// count>1 সব slot-এই সরাসরি নম্বরের বদলে (a)(b)(c)।
  String subLabel(int indexInSlot) =>
      count > 1 ? '(${String.fromCharCode(97 + indexInSlot % 26)})' : '';
  String get key => '$q|$label';
  // Marks গোনার canonical key (2026-12-28-bv): একই Q-এর
  // label রূপ বদলালেও (Poems / Answering Questions from
  // Poems) cap একবারই; HSC Q1A/Q1B আলাদা থাকে।
  String get countKey => passageSection.isNotEmpty ? passageSection : q;
  double get perItemMarks =>
      effectiveAnswerCount <= 1 ? marks : marks / effectiveAnswerCount;
  String get marksText =>
      marksExpression.isNotEmpty ? marksExpression : englishMarksText(marks);
  String get perItemMarksText => englishMarksText(perItemMarks);
  String get heading => '$q. $instruction';
}

/// Matching/Rearranging header-এ marks নয় (akter 2026-12-27):
/// শুধু board name+year একদম ডানদিকে।
bool hideHeaderMarksForChapter(String chapter, {String subject = ''}) {
  final String c = chapter.toLowerCase();
  // English সব প্রশ্নে per-question marks নয় (10BB2023 / 0.5x10=5
  // জাতীয়) — marks শুধু section-এর ওপরে একবার। শুধু আসল
  // English বিষয়ে, 'English Version Chemistry'-তে নয়।
  if (_isEnglishSubjectName(subject)) return true;
  return c.contains('matching') ||
      c.contains('rearrang') ||
      c.contains('re-arrang');
}

String englishMarksText(double marks) {
  if (!marks.isFinite) return '0';
  if (marks == marks.roundToDouble()) return '${marks.round()}';
  // em: 0.25 আগে '0.3' হয়ে যেত (1 decimal) — 2 decimal
  // পর্যন্ত আসল মান, শেষের শূন্য বাদ (0.5 আগের মতোই)।
  return marks
      .toStringAsFixed(2)
      .replaceAll(RegExp(r'0+$'), '')
      .replaceAll(RegExp(r'\.$'), '');
}

double _englishTopicMarks(String marks) {
  final List<RegExpMatch> all =
      RegExp(r'\d+(?:\.\d+)?').allMatches(marks).toList();
  if (all.isEmpty) return 0;
  // 'Q6 · 5' → শেষ সংখ্যা; '0.5×10=5' → শেষ সংখ্যা; '5' → 5।
  return double.tryParse(all.last.group(0)!) ?? 0;
}

String _englishSectionHeading(String sectionTitle) {
  final String s = sectionTitle.toLowerCase();
  if (s.contains('writing') ||
      s.contains('written') ||
      s.contains('composition')) {
    return 'Writing Test';
  }
  if (s.contains('grammar')) return 'Grammar';
  return 'Reading Test';
}

String englishSlotInstruction(String label, String chapter) {
  final String c = '$label $chapter'.toLowerCase();
  if (c.contains('information transfer')) {
    return 'Complete the table below with information from the passage.';
  }
  if (c.contains('flow chart')) {
    return 'Make a flow chart showing the information in the passage. (No. 1 has been done for you.)';
  }
  if (c.contains('summary')) {
    return 'Read the following passage and write a summary of it.';
  }
  if (c.contains('matching')) {
    // SSC board হুবহু (akter, 2026-12-27-aw): columns A, B
    // and C … to write five complete sentences। Class 6–8-এ
    // শুধু A/B — slot তৈরির জায়গায় class ধরে বদলায়।
    return 'Match the parts of sentences given in columns A, B and C to write five complete sentences.';
  }
  if (c.contains('rearrang') || c.contains('re-arrang')) {
    return 'Rearrange the following sentences in a coherent order.';
  }
  if (c.contains('poem') && c.contains('theme')) {
    return 'Write the theme of the following poem.';
  }
  if (c.contains('poem')) {
    return 'Answer the following questions from poems. (Any five)';
  }
  if (c.contains('stories') || c.contains('story questions')) {
    return 'Answer the following questions (any five) from the stories of your text book:';
  }
  if (c.contains('substitution')) {
    return 'Make five sentences using parts of sentences from each column of the table below.';
  }
  if (c.contains('true/false')) {
    return 'Read the following passage and write true or false beside the statements.';
  }
  // HSC Q11 Synonym/Antonym (2026-12-27-bp): board instruction হুবহু।
  if (c.contains('vocabulary') || c.contains('synonym')) {
    return 'Read the passage and then write the synonym or antonym of the words as directed below.';
  }
  // HSC Q3 Special Phrases (2026-12-27-bp): chapter-এ
  // 'with clues'/'box' থাকলেও Cloze instruction নয় —
  // আগে না রাখলে নিচের generic box instruction fire হতো।
  if (c.contains('special phrase')) {
    return 'Complete the sentences with suitable words/phrases given in the box.';
  }
  // Right Form আগে (akter, 2026-12-27-be): chapter-এ
  // 'Filling in the Gaps by Using Right Form of Verbs' /
  // top box থাকলেও generic gap/box instruction নয় —
  // board-এর verb instruction-ই heading-এ যাবে।
  if (c.contains('right form') || c.contains('correct form of verb')) {
    return 'Read the text and fill in the gaps with the correct form of verbs as per subject and context.';
  }
  // Cloze-with-clues আগে (akter, 2026-12-27-bc): label-এ
  // 'Fill in the Blanks with Box' থাকায় generic gap
  // instruction আগে fire হয়ে box-এর নির্দেশ হারাত।
  if (c.contains('cloze') && c.contains('without')) {
    return 'Fill in the blanks with suitable words. Use only one word for each gap.';
  }
  if (c.contains('cloze') || c.contains('with clues') || c.contains('box')) {
    return 'Fill in the gaps using suitable words from the box. There are more words than necessary. Make any grammatical change if necessary.';
  }
  if (c.contains('gap filling') || c.contains('fill in')) {
    return 'Fill in the gaps in the following text with suitable words.';
  }
  if (c.contains('mcq')) {
    return 'Read the following passage and choose the correct answer from the alternatives.';
  }
  if (c.contains('answering')) {
    return 'Read the following passage and answer the following questions.';
  }
  if (c.contains('narration') ||
      c.contains('reported speech') ||
      c.contains('narrative')) {
    return 'Change the following sentences into indirect speech.';
  }
  if (c.contains('tag question')) {
    return 'Make tag questions of the following sentences.';
  }
  if (c.contains('connector')) {
    return 'Complete the passage using suitable connectors.';
  }
  if (c.contains('completing sentence')) {
    return 'Complete the sentences using suitable clauses/phrases.';
  }
  if (c.contains('punctuation') ||
      c.contains('capitalization') ||
      c.contains('capitalisation')) {
    return 'Rewrite the following text correcting the errors in capitalization and punctuation.';
  }
  if (c.contains('suffix') || c.contains('prefix')) {
    return 'Complete the text adding suffixes, prefixes or both with the root words given in the parentheses.';
  }
  if (c.contains('preposition')) {
    return 'Fill in the gaps with appropriate prepositions.';
  }
  if (c.contains('synonym') ||
      c.contains('antonym') ||
      c.contains('vocabulary')) {
    return 'Write the synonym or antonym of the following words as directed.';
  }
  if (c.contains('changing sentence') || c.contains('transformation')) {
    return 'Change the following sentences according to directions.';
  }
  if (c.contains('article')) {
    return 'Fill in the blanks with suitable articles.';
  }
  if (c.contains('modifier')) {
    return 'Use the modifiers as directed in the following sentences.';
  }
  if (c.contains('pronoun reference')) {
    return 'Rewrite the following passage correcting the unclear pronoun references.';
  }
  if (c.contains('special phrase')) {
    return 'Fill in the blanks with suitable words/phrases from the box.';
  }
  if (c.contains('dialogue')) {
    return 'Write a dialogue on the following topic.';
  }
  if (c.contains('completing story') || c.contains('complete the story')) {
    return 'Complete the following story.';
  }
  if (c.contains('paragraph')) {
    return 'Write a paragraph on the following topic.';
  }
  if (c.contains('e-mail') || c.contains('email')) {
    return 'Write an e-mail on the following topic.';
  }
  if (c.contains('graph') || c.contains('chart')) {
    return 'Describe the following graph/chart.';
  }
  if (c.contains('theme')) {
    return 'Write the theme of the following poem.';
  }
  if (c.contains('report')) {
    return 'Write a report on the following topic.';
  }
  if (c.contains('letter') || c.contains('application')) {
    return 'Write an application/formal letter/e-mail on the following topic.';
  }
  if (c.contains('composition')) {
    return 'Write a composition on the following topic.';
  }
  return '';
}

/// Sub-item সংখ্যা: poem/story প্রশ্ন আলাদা আলাদা item
/// (8টা, any 5); Matching/Rearranging/Cloze/Substitution/
/// Gap একটাই পুরো প্রশ্ন (ভেতরে a–i / gap থাকে)।
int _englishSlotCount(String label, String chapter) {
  final String c = '$label $chapter'.toLowerCase();
  // Stories Q9 / Poems Q8: board/sample format a–h,
  // any five (2×5=10) (akter, 2026-12-27-ba: Poem-ও 8)।
  if (c.contains('stories')) return 8;
  if (c.contains('poem') && !c.contains('theme')) return 8;
  return 1;
}

/// Class 6–HSC English 1st/2nd-এর পুরো pattern, sample order-এ।
final Map<String, List<EnglishPatternSlot>> _ffSlotsCache =
    <String, List<EnglishPatternSlot>>{};

List<EnglishPatternSlot> englishPatternSlots(int classNo, String subject) {
  final String cacheKey = '${normalizeClassNo(classNo)}|$subject';
  final List<EnglishPatternSlot>? hit = _ffSlotsCache[cacheKey];
  if (hit != null) return hit;
  final List<EnglishPatternSlot> out =
      _englishPatternSlotsUncached(classNo, subject);
  if (_ffSlotsCache.length > 128) _ffSlotsCache.clear();
  _ffSlotsCache[cacheKey] = out;
  return out;
}

List<EnglishPatternSlot> _englishPatternSlotsUncached(
    int classNo, String subject) {
  final int c = normalizeClassNo(classNo);
  if (!const <int>[6, 7, 8, 9, 11].contains(c)) {
    return const <EnglishPatternSlot>[];
  }
  // কারিগরি English: karigariEnglishSections-এর slot-ই
  // (মোট চূড়ান্ত ৬০) — সাধারণ SSC/HSC 1st/2nd Paper-এর
  // ১০০ নম্বরের pattern নয়। SSC ইংরেজি-১ held (ফাঁকা)।
  if (isKarigariEnglishSubject(subject)) {
    return <EnglishPatternSlot>[
      for (final EnglishSection section in karigariEnglishSections(c, subject))
        for (final EnglishTopic topic in section.topics)
          EnglishPatternSlot(
            q: RegExp(r'Q(\d+)').firstMatch(topic.marks)?.group(0) ?? '',
            label: topic.title,
            marks: _englishTopicMarks(topic.marks),
            count: topic.count,
            section: section.title,
            instruction: topic.instruction,
            chapter: topic.chapterFilter,
            keywords: topic.keywords,
            passageKind: topic.passageKind,
            passageSection:
                RegExp(r'Q(\d+)').firstMatch(topic.marks)?.group(0) ?? '',
            wholeTable: topic.wholeTable,
            answerCount: topic.answerCount,
            marksExpression: topic.marksExpression,
          ),
    ];
  }
  final bool first = isEnglishFirstPaperName(c, subject);
  final bool second = isEnglishSecondPaperName(c, subject);
  if (!first && !second) return const <EnglishPatternSlot>[];
  EnglishPatternSlot slot(String q, String label, double marks, int count,
          {String section = 'Reading Test',
          String chapter = '',
          List<String> keywords = const <String>[],
          String passageKind = '',
          String passageSection = '',
          bool wholeTable = false,
          int answerCount = 0,
          String marksExpression = '',
          String instruction = ''}) =>
      EnglishPatternSlot(
        q: q,
        label: label,
        marks: marks,
        count: count,
        section: section,
        instruction: instruction.isNotEmpty
            ? instruction
            : englishSlotInstruction(label, chapter),
        chapter: chapter.isEmpty ? label : chapter,
        keywords: keywords.isNotEmpty
            ? keywords
            : <String>[
                label.split('·').last.trim().toLowerCase(),
                if (label.contains('MCQ')) 'mcq',
                if (label.contains('Vocabulary')) ...<String>[
                  'vocabulary',
                  'synonym',
                  'antonym'
                ],
                if (label.contains('True/False')) 'true/false',
                if (label.contains('Gap')) 'gap filling',
                if (label.contains('Poem')) 'poem',
              ],
        passageKind: passageKind,
        passageSection: passageSection,
        wholeTable: wholeTable,
        answerCount: answerCount,
        marksExpression: marksExpression,
      );
  final List<EnglishPatternSlot> out = <EnglishPatternSlot>[];
  if (first && c >= 6 && c <= 8) {
    // Class 6-8 English 1st sample pattern (akter,
    // 2026-12-27-bs): Part A Reading 70 (Q1-Q10),
    // Part B Writing 30 (Q11-Q13), total 100।
    const String partA = 'Part A—Reading Test';
    out.addAll(<EnglishPatternSlot>[
      slot('Q1', 'Seen Passage · MCQ', 7, 7,
          section: partA,
          chapter: 'Seen Passage MCQ',
          keywords: const <String>['seen passage mcq', 'seen mcq'],
          passageKind: 'seen',
          passageSection: 'Q1',
          marksExpression: '1×7=7',
          instruction: 'Choose the correct answer from the alternatives.'),
      slot('Q2', 'Seen Passage · Answering Questions', 10, 5,
          section: partA,
          chapter: 'Seen Passage Answering Questions',
          keywords: const <String>[
            'seen passage answering',
            'answering questions'
          ],
          passageKind: 'seen',
          passageSection: 'Q2',
          marksExpression: '2×5=10',
          instruction: 'Answer the following questions from the passage.'),
      slot('Q3', 'Seen Passage · Gap Filling', 5, 1,
          section: partA,
          chapter: 'Seen Passage Gap Filling',
          keywords: const <String>['seen passage gap', 'gap filling'],
          passageKind: 'seen',
          passageSection: 'Q3',
          marksExpression: '1×5=5'),
      slot('Q4', 'Seen Passage · Vocabulary', 5, 5,
          section: partA,
          chapter: 'Seen Passage Vocabulary',
          keywords: const <String>['vocabulary', 'synonym', 'antonym'],
          passageKind: 'seen',
          passageSection: 'Q4',
          marksExpression: '1×5=5',
          instruction:
              'Write the synonym or antonym of the following words as directed.'),
      slot('Q5', 'Unseen Passage · Information Transfer', 5, 1,
          section: partA,
          keywords: const <String>['information transfer'],
          passageKind: 'unseen',
          passageSection: 'Q5',
          wholeTable: true,
          marksExpression: '1×5=5',
          instruction:
              'Complete the table below with information from the passage.'),
      slot('Q6', 'Unseen Passage · True/False', 5, 5,
          section: partA,
          chapter: 'Unseen Passage True/False',
          keywords: const <String>['true/false', 'true false'],
          passageKind: 'unseen',
          passageSection: 'Q6',
          marksExpression: '1×5=5'),
      slot('Q7', 'Unseen Passage · Summary', 10, 1,
          section: partA,
          chapter: 'Unseen Passage Summary',
          keywords: const <String>['summary'],
          passageKind: 'unseen',
          passageSection: 'Q7',
          instruction: 'Write a summary of the passage in your own words.'),
    ]);
  } else if (first && c == 9) {
    // SSC English 1st board preview হুবহু (akter,
    // 2026-12-27-bq): Part A Reading 70, Seen instruction
    // শুধু Q1+Q2, Q3 নিজের ছোট text, Unseen Q4+Q5।
    const String partA = 'Part A—Reading Test';
    out.addAll(<EnglishPatternSlot>[
      slot('Q1', 'Seen Passage · MCQ', 7, 7,
          section: partA,
          passageKind: 'seen',
          passageSection: 'Q1',
          marksExpression: '1×7=7',
          instruction: 'Choose the correct answer from the alternatives.'),
      slot('Q2', 'Seen Passage · Answering Questions', 10, 5,
          section: partA,
          passageKind: 'seen',
          passageSection: 'Q2',
          marksExpression: '2×5=10',
          instruction: 'Answer the following questions from the passage.'),
      slot('Q3', 'Seen Passage · Gap Filling', 5, 1,
          section: partA,
          chapter: 'Seen Passage Gap Filling',
          keywords: const <String>['gap filling', 'fill in the gaps'],
          passageKind: 'seen',
          passageSection: 'Q3',
          marksExpression: '1×5=5',
          instruction:
              'Fill in each gap with a suitable word based on the information of the text.'),
      slot('Q4', 'Unseen Passage · Information Transfer', 5, 1,
          section: partA,
          keywords: const <String>['information transfer'],
          passageKind: 'unseen',
          passageSection: 'Q4',
          wholeTable: true,
          marksExpression: '1×5=5',
          instruction:
              'Complete the table below with information from the passage.'),
      slot('Q5', 'Unseen Passage · Summary', 10, 1,
          section: partA,
          keywords: const <String>['summary'],
          passageKind: 'unseen',
          passageSection: 'Q5',
          instruction: 'Write a summary of the passage in your own words.'),
    ]);
  } else if (first && c == 11) {
    // HSC English 1st board pattern (akter, 2026-12-27-bs):
    // Part A Reading 60 (Q1 A MCQ 5 + B Answering 10, Q2
    // Flow 10, Q3 Summary 10, Q4 Cloze clues 5, Q5 Cloze
    // without 10, Q6 Rearranging 10), Part B Guided
    // Writing 40 (Q7–Q11)। Unseen নেই।
    const String partA = 'Part A—Reading Test';
    out.addAll(<EnglishPatternSlot>[
      slot('Q1', 'Seen Passage · MCQ', 5, 5,
          section: partA,
          chapter: 'Seen Passage MCQ',
          keywords: const <String>['seen passage mcq', 'seen mcq'],
          passageKind: 'seen',
          passageSection: 'Q1A',
          marksExpression: '1×5=5',
          instruction: 'A. Choose the correct answer from the alternatives.'),
      slot('Q1', 'Seen Passage · Answering Questions', 10, 5,
          section: partA,
          chapter: 'Seen Passage Answering Questions',
          keywords: const <String>[
            'seen passage answering',
            'answering questions'
          ],
          passageKind: 'seen',
          passageSection: 'Q1B',
          marksExpression: '2×5=10',
          instruction: 'B. Answer the following questions.'),
      slot('Q2', 'Flow Chart', 10, 1,
          section: partA,
          chapter: 'Q2: Flow Chart',
          keywords: const <String>['flow chart'],
          passageKind: 'seen',
          passageSection: 'Q2',
          marksExpression: '2×5=10',
          instruction:
              'Read the following text and make a flow chart showing the information in it. (No. 1 has been done for you.)',
          // HSC Q2 (2026-12-27-bp): passage+বাক্সের টেবিল
          // পুরো একটাই item, marks 10 heading-এ একবার।
          wholeTable: true),
      slot('Q3', 'Summary', 10, 1,
          section: partA,
          chapter: 'Q3: Summary Writing',
          keywords: const <String>['summary'],
          passageKind: 'seen',
          passageSection: 'Q3',
          instruction: 'Write a summary of the following text.'),
    ]);
  }
  for (final EnglishSection section in englishSectionsFor(c, subject)) {
    for (final EnglishTopic topic in section.topics) {
      final RegExpMatch? qm = RegExp(r'Q(\d+)').firstMatch(topic.marks);
      final String q = qm == null
          ? (RegExp(r'^Q\d+').firstMatch(topic.title)?.group(0) ?? '')
          : 'Q${qm.group(1)}';
      if (q.isEmpty) continue;
      // HSC Q2/Q3 passage slot-এ আগেই আছে।
      if (first && c == 11 && (q == 'Q2' || q == 'Q3')) continue;
      final int slotCount = _englishSlotCount(topic.title, topic.chapterFilter);
      // SSC English 1st board preview (2026-12-27-bq):
      // Q6–Q9 Part A Reading, Q10–Q11 Part B Writing;
      // instruction/marks expression board হুবহু।
      final bool ssc1 = first && c == 9;
      // SSC English 2nd board preview (akter, 2026-12-27-br,
      // Dhaka Board 2026): Part A Grammar 60 (Q1–Q9),
      // Part B Composition 40 (Q10–Q12, Writing নয়);
      // instruction/marks expression board হুবহু।
      final bool ssc2 = second && c == 9;
      // HSC board pattern (akter, 2026-12-27-bs): 1st Part A
      // Reading 60 / Part B Guided Writing 40; 2nd Part A
      // Grammar 60 (Q1–Q12) / Part B Composition 40
      // (Q13–Q16)। Admission topic এখানে আসে না।
      final bool c68first = first && c >= 6 && c <= 8;
      final bool c68second = second && c >= 6 && c <= 8;
      final bool hsc1 = first && c == 11;
      final bool hsc2 = second && c == 11;
      final int qNo = int.tryParse(q.substring(1)) ?? 0;
      final String c68Section = c68first
          ? ((q == 'Q11' || q == 'Q12' || q == 'Q13')
              ? 'Part B—Writing Test'
              : 'Part A—Reading Test')
          : c68second
              ? ((q == 'Q7' || q == 'Q8') ? 'Part B—Writing' : 'Part A—Grammar')
              : '';
      final String c68Marks = c68first
          ? switch (q) {
              'Q8' => '1×5=5',
              'Q9' => '1×8=8',
              'Q10' => '2×5=10',
              _ => '',
            }
          : c68second
              ? switch (q) {
                  'Q1' => '0.5×10=5',
                  'Q2' => '1×5=5',
                  'Q5' => '1×5=5',
                  _ => '',
                }
              : '';
      final String hscSection = hsc1
          ? (qNo >= 7 ? 'Part B—Guided Writing' : 'Part A—Reading Test')
          : hsc2
              ? (qNo >= 13 ? 'Part B—Composition' : 'Part A—Grammar')
              : '';
      final String hscMarks = hsc1
          ? switch (q) {
              'Q4' => '0.5×10=5',
              'Q5' => '1×10=10',
              'Q6' => '1×10=10',
              _ => '',
            }
          : hsc2
              ? (topic.marks.contains('×') ? topic.marks : '')
              : '';
      final String hscInstruction = hsc1
          ? switch (q) {
              'Q4' =>
                'Read the following text and fill in the blanks with suitable words from the boxes. There are more words than necessary. Make any grammatical changes if needed :',
              'Q5' => 'Fill in the gaps with appropriate words in each gap :',
              'Q6' =>
                'The following sentences are jumbled. Rearrange them in proper sequence :',
              // Q7–Q11: numbered prompt-টাই heading।
              _ => ' ',
            }
          : hsc2
              ? switch (q) {
                  'Q1' =>
                    'Fill in the blanks with articles (a, an or the). Put a cross (×) where no article is needed.',
                  'Q2' => 'Fill in the blanks with suitable prepositions.',
                  'Q3' =>
                    'Complete the sentences with suitable words/phrases given in the box.',
                  'Q4' =>
                    'Complete the following sentences with suitable clauses/phrases.',
                  'Q5' =>
                    'Read the text and fill in the gaps with the correct form of verbs as per subject and context.',
                  'Q6' => 'Change the following sentences as directed.',
                  'Q7' => 'Change the narrative style of the following text.',
                  'Q8' =>
                    'Rewrite the following passage correcting the unclear pronoun references.',
                  'Q9' =>
                    'Use the modifiers as directed in the following sentences.',
                  'Q10' =>
                    'Use suitable sentence connectors in the blanks of the following passage.',
                  'Q11' =>
                    'Read the passage and then write the synonym or antonym of the words as directed below.',
                  'Q12' =>
                    'Rewrite the following text correcting the errors in capitalization and punctuation.',
                  // Q13–Q16: numbered prompt-টাই heading।
                  _ => ' ',
                }
              : '';
      final String ssc1Section = ssc1
          ? ((q == 'Q10' || q == 'Q11')
              ? 'Part B—Writing Test'
              : 'Part A—Reading Test')
          : ssc2
              ? ((q == 'Q10' || q == 'Q11' || q == 'Q12')
                  ? 'Part B—Composition'
                  : 'Part A—Grammar')
              : '';
      final String ssc1Marks = ssc2
          ? switch (q) {
              'Q1' => '1×10=10',
              'Q2' => '1×5=5',
              'Q3' => '1×10=10',
              'Q4' => '1×10=10',
              'Q5' => '1×5=5',
              'Q6' => '1×5=5',
              'Q7' => '1×5=5',
              'Q8' => '1×5=5',
              _ => '',
            }
          : switch (q) {
              'Q6' => '1×5=5',
              'Q7' => '1×8=8',
              'Q8' => '2×5=10',
              'Q9' => '2×5=10',
              _ => '',
            };
      final String ssc1Instruction = ssc2
          ? switch (q) {
              'Q1' =>
                'Fill in the blanks with the words from the box. You may need to change the forms of some of the words. You may need to use one word more than once :',
              'Q2' =>
                'Make five sentences using parts of sentences from each column of the table below :',
              'Q3' =>
                'Complete the following text with right forms of the verbs given in the box :',
              'Q4' =>
                'Change the following sentences according to directions given in the brackets :',
              'Q5' => 'Make tag questions of these statements :',
              'Q6' =>
                'Complete the text adding suffixes, prefixes or the both to the root words given in the parenthesis :',
              'Q7' => 'Fill in the gaps with appropriate prepositions :',
              'Q8' => 'Complete the passage using suitable connectors :',
              'Q9' =>
                'Use capitals and punctuation marks where necessary in the following text :',
              // Q10–Q12: board-এ numbered prompt-টাই heading
              // (lead sentence + Write a paragraph…), আলাদা
              // generic instruction নয় — ' ' sentinel।
              _ => ' ',
            }
          : switch (q) {
              'Q6' =>
                'Match the parts of sentences given in columns A, B and C to write five complete sentences.',
              'Q7' =>
                'Put the following parts of the story in correct order to rewrite the whole story. Only the corresponding numbers of the sentences need to be written.',
              'Q8' => 'Answer any five of the following questions from poems.',
              'Q9' =>
                'Answer any five of the following questions from stories.',
              'Q10' =>
                'Read the beginning of the story. Add at least ten sentences to complete the story and give a suitable title to it.',
              'Q11' => 'Write a dialogue on the following topic.',
              _ => '',
            };
      out.add(slot(q, topic.title, _englishTopicMarks(topic.marks), slotCount,
          section: (ssc1 || ssc2)
              ? ssc1Section
              : (hsc1 || hsc2)
                  ? hscSection
                  : (c68first || c68second)
                      ? c68Section
                      : _englishSectionHeading(section.title),
          chapter: topic.chapterFilter,
          keywords: topic.keywords,
          marksExpression: (ssc1 || ssc2)
              ? ssc1Marks
              : (hsc1 || hsc2)
                  ? hscMarks
                  : c68Marks,
          // Poem/Story: 8টা প্রশ্ন, any 5-এর উত্তর (marks
          // 10, 16 নয়)। MCQ 7-এর উত্তর 7টাই — আগে count 7
          // মানেই cap 5 ধরা হতো (2026-12-27-bq root fix)।
          answerCount: slotCount == 8 ? 5 : 0,
          // Matching/Substitution: পুরো টেবিল একটাই item —
          // select/paper/answer key-তে row আলাদা হয় না
          // (akter, 2026-12-27-aw Q6)।
          wholeTable: topic.title.toLowerCase().contains('substitution') ||
              topic.title.toLowerCase().contains('matching') ||
              // Cloze-with-clues (Q1, 2026-12-27-bc): heading+
              // clue box+passage পুরো একটাই item — board+year
              // ও marks 5 heading-এ একবার ডানদিকে, ভাঙা/
              // flatten/dedupe ছাড়া।
              topic.chapterFilter.toLowerCase().contains('cloze') &&
                  !topic.chapterFilter.toLowerCase().contains('without') ||
              topic.title.toLowerCase().contains('with box') ||
              topic.title.toLowerCase().contains('with clues') ||
              // Right Form of Verbs (Q3, 2026-12-27-be):
              // heading+top box থাকলে box+gap passage পুরো
              // একটাই item — board+year ও marks 5 heading-এ
              // একবার ডানদিকে, dedupe/group Q1/Q2-এর মতোই।
              topic.title.toLowerCase().contains('right form') ||
              // Changing Sentences (Q4, 2026-12-27-bf): (a)-(j) পুরো এক item, marks 10 heading-এ একবার।
              topic.title.toLowerCase().contains('changing sentence') ||
              // Tag Questions (Q5, 2026-12-27-bg): (a)-(e) পুরো এক item, marks 5 heading-এ একবার।
              topic.title.toLowerCase().contains('tag question') ||
              // Suffix/Prefix (Q6, 2026-12-27-bh): (a)-(j) gap passage পুরো এক item, marks 5 heading-এ একবার।
              topic.title.toLowerCase().contains('suffix') ||
              // Prepositions (Q7, 2026-12-27-bi): (a)-(e) gap passage পুরো এক item, marks 5 heading-এ একবার।
              topic.title.toLowerCase().contains('preposition') ||
              // Connectors (Q8, 2026-12-27-bj): (a)-(e) gap passage পুরো এক item, marks 5 heading-এ একবার।
              topic.title.toLowerCase().contains('connector') ||
              // Punctuation (Q9, 2026-12-27-bk): পুরো text এক item, marks 5 heading-এ একবার।
              topic.title.toLowerCase().contains('punctuation') ||
              // Paragraph (Q10, 2026-12-27-bl): title-only পুরো
              // এক item, marks 10 heading-এ একবার, dedupe।
              topic.title.toLowerCase().contains('paragraph') ||
              // Application/Formal Letter (Q11, 2026-12-27-bm): পুরো এক item, marks 10 heading-এ একবার।
              (c == 9 &&
                  topic.chapterFilter
                      .toLowerCase()
                      .contains('formal letter')) ||
              // Composition (Q12, 2026-12-27-bn): পুরো এক item, marks 20 heading-এ একবার।
              (c == 9 && topic.title.toLowerCase().contains('composition')) ||
              // HSC table sections (2026-12-27-bp): Q3 Special
              // Phrases box+বাক্য, Q11 Synonym/Antonym
              // passage+শব্দতালিকা, Q10 Graph/Chart — পুরো
              // একটাই item, marks heading-এ একবার ডানদিকে।
              // HSC-তে Matching/Substitution নেই (pattern-এই
              // নেই), SSC-র Matching/Substitution অক্ষত।
              (c == 11 &&
                  (topic.title.toLowerCase().contains('special phrase') ||
                      topic.title.toLowerCase().contains('synonym') ||
                      topic.title.toLowerCase().contains('graph') ||
                      topic.title.toLowerCase().contains('flow chart') ||
                      // HSC full pattern (2026-12-27-bs): বাকি
                      // সব slot-ই পুরো এক item — gap passage,
                      // sentence list, writing prompt ভাঙবে না,
                      // marks/board heading-এ একবার।
                      true)),
          instruction: (hsc1 || hsc2) && hscInstruction.isNotEmpty
              ? hscInstruction
              : (ssc1 || ssc2) && ssc1Instruction.isNotEmpty
                  ? ssc1Instruction
                  // Class 6–8 Matching শুধু Column A/B (SSC-তে A/B/C)।
                  : topic.title.toLowerCase().contains('matching') &&
                          c >= 6 &&
                          c <= 8
                      ? 'Match the parts of sentences from columns A and B to make five complete sentences.'
                      // SSC Q9 board instruction হুবহু (2026-12-27-bk);
                      // HSC Q12-এর rewrite instruction আলাদা থাকে।
                      : c == 9 &&
                              topic.title.toLowerCase().contains('punctuation')
                          ? 'Use capitals and punctuation marks where necessary in the following text:'
                          : c == 9 &&
                                  topic.title
                                      .toLowerCase()
                                      .contains('paragraph')
                              ? 'Write a paragraph on the following topic.'
                              : c == 9 &&
                                      topic.chapterFilter
                                          .toLowerCase()
                                          .contains('formal letter')
                                  ? 'Write an application/formal letter/e-mail on the following topic.'
                                  : c == 9 &&
                                          topic.title
                                              .toLowerCase()
                                              .contains('composition')
                                      ? 'Write a composition on the following topic.'
                                      : ''));
    }
  }
  return out;
}

/// প্রশ্নের chapter/stem দেখে তার pattern slot। Chapter-এ
/// 'Q6 · Matching [5]' (standard) বা 'Matching (Q.6)' বা
/// শুধু 'Matching' — সব রূপেই মিলবে। মিল না হলে null।

/// Writing swap root fix (akter, 2026-12-27): chapter ভুল
/// tag হলেও stem-এর স্পষ্ট নির্দেশই আসল type — Completing
/// Story-তে Paragraph, Paragraph-এ Story ইত্যাদি থাকবে না।
/// শুধু স্পষ্ট stem-এ retag, অস্পষ্টে chapter হুবহু।
// eb: pattern মেলানোর RegExp একবারই compile (static) —
// আগে প্রতি প্রশ্নে প্রতি build-এ আবার compile হতো।
final RegExp _writingChapterRe = RegExp(
    r'paragraph|completing story|dialogue|e-?mail|graph|chart|summary|composition|letter|application|report');
final RegExp _storyStemRe = RegExp(
    r'complet\w* (the |a )?(following )?story|story[^\n]{0,40}complet|give (the story )?a suitable ending|write (a suitable|the) ending');
final RegExp _paragraphStemRe = RegExp(
    r'write a paragraph|paragraph (on|about)\b|answering[^\n]*write a paragraph|^\s*(?:\d+\s*[.)]\s*)?paragraph\b');
final RegExp _dialogueStemRe = RegExp(r'write a dialogue|dialogue between');
final RegExp _letterStemRe = RegExp(
    r'write an application|write a (formal |complaint )?letter|application to the|letter to the');
final RegExp _emailStemRe = RegExp(r'write an? e-?mail|send an? e-?mail');
final RegExp _compositionStemRe = RegExp(r'write a composition|composition on');
final RegExp _graphStemRe = RegExp(r'graph|chart|diagram');
final RegExp _graphVerbRe = RegExp(r'describ|interpret|analys');
final RegExp _summaryStemRe =
    RegExp(r'write (a |the )?summary|summarise|summarize');
final RegExp _gapLetterRe = RegExp(r'\(([a-j])\)');
final RegExp _narrationIndirectRe = RegExp(
    r'\b(he|she|they|the teacher|the student) (told|asked|said to|replied that)\b',
    caseSensitive: false);
final RegExp _blankGapRe = RegExp(r'_{2,}|\(\s*[a-j]\s*\)\s*[—–-]');
final RegExp _themePoemRe =
    RegExp(r'theme of (the|this) poem', caseSensitive: false);
final RegExp _stdChapterRe = RegExp(r'^(q\d+)\s*·\s*(.*?)(?:\s*\[[\d.]+\])?$');
final RegExp _nonAlnumSpaceRe = RegExp(r'[^a-z0-9]+');
final RegExp _chapterQNumRe = RegExp(r'q\.?\s*(\d+)', caseSensitive: false);

String englishWritingChapterForStem(String chapter, String stem) {
  final String low = stem.trim().toLowerCase();
  final String ch = chapter.toLowerCase();
  // Flow Chart (HSC Q2) writing নয়: passage-এর ভেতরে
  // graph/describe শব্দ থাকলেই Q10 Graph হয়ে যেত।
  bool writingChapter() =>
      !ch.contains('flow chart') && _writingChapterRe.hasMatch(ch);
  if (!writingChapter()) return chapter;
  String? want;
  // Story আগে (2026-12-27-ba): 'Complete the following
  // story' আগের regex-এ মিলত না ('following' মাঝে), আর
  // story stem-এর শেষে leak হওয়া Paragraph লাইন থাকলে
  // পুরো প্রশ্ন Paragraph হয়ে যেত।
  if (_storyStemRe.hasMatch(low)) {
    want = 'Completing Story';
  } else if (_paragraphStemRe.hasMatch(low)) {
    want = 'Paragraph';
  } else if (_dialogueStemRe.hasMatch(low)) {
    want = 'Dialogue';
  } else if (_letterStemRe.hasMatch(low)) {
    want = 'Formal Letter';
  } else if (_emailStemRe.hasMatch(low)) {
    // SSC 2nd Q11-এ e-mail-ও Formal Letter slot (bm);
    // অন্য pattern-এ E-mail chapter আলাদা থাকবে slot
    // মিলিয়ে — chapter Formal Letter হলে এখানেই রাখা।
    want = ch.contains('formal letter') ? 'Formal Letter' : 'E-mail';
  } else if (_compositionStemRe.hasMatch(low)) {
    want = 'Composition';
  } else if (_graphStemRe.hasMatch(low) && _graphVerbRe.hasMatch(low)) {
    want = 'Graph/Chart';
  } else if (_summaryStemRe.hasMatch(low)) {
    want = 'Summary';
  }
  if (want == null) return chapter;
  if (ch.contains(want.toLowerCase())) return chapter;
  return want;
}

// eb: slot মেলানো LRU cache-এ (সর্বোচ্চ ৫১২) — Practice/
// প্রশ্ন বানানো/PDF-তে একই প্রশ্ন বারবার মেলানো হতো
// (regex + slot scan প্রতি build-এ)। Null ফলও cache হয়
// (containsKey দিয়ে), নাহলে slot-হীন প্রশ্নই বারবার scan।
final Map<String, EnglishPatternSlot?> _englishSlotCache =
    <String, EnglishPatternSlot?>{};

EnglishPatternSlot? englishPatternSlotFor({
  required int classNo,
  required String subject,
  required String chapter,
  String stem = '',
}) {
  final String key = '$classNo\u0000$subject\u0000$chapter\u0000$stem';
  if (_englishSlotCache.containsKey(key)) {
    final EnglishPatternSlot? hit = _englishSlotCache.remove(key);
    _englishSlotCache[key] = hit;
    return hit;
  }
  final EnglishPatternSlot? out = _englishPatternSlotForUncached(
      classNo: classNo, subject: subject, chapter: chapter, stem: stem);
  _englishSlotCache[key] = out;
  while (_englishSlotCache.length > 512) {
    _englishSlotCache.remove(_englishSlotCache.keys.first);
  }
  return out;
}

EnglishPatternSlot? _englishPatternSlotForUncached({
  required int classNo,
  required String subject,
  required String chapter,
  String stem = '',
}) {
  final List<EnglishPatternSlot> slots = englishPatternSlots(classNo, subject);
  if (slots.isEmpty) return null;
  // HOLD/old-pattern retag করা প্রশ্ন কোনো slot পাবে না
  // (akter, 2026-12-27-br: পুরনো pattern paper-এ নয়)।
  // eg audit: HOLD পুরো token হলেই — 'Holding…' জাতীয় আসল
  // chapter নাম hold ভেবে বাদ যাবে না।
  if (RegExp(r'^hold(?=$|[^a-z])').hasMatch(chapter.trim().toLowerCase())) {
    return null;
  }
  // Live data guard (2026-12-28-bv): পুরনো pattern item
  // SQL hide-এর আগেও standard slot পাবে না।
  // SSC Eng2 Q6/Q7 board 2026: 1×5, gap (a)-(e) — ৯/১০-gap
  // পুরনো item (আগের SQL শুধু (j) ধরত, ৯-gap পালাত)।
  final int gapCount =
      _gapLetterRe.allMatches(stem).map((m) => m.group(1)).toSet().length;
  final String chLow = chapter.toLowerCase();
  if (normalizeClassNo(classNo) == 9 &&
      (chLow.contains('suffix') || chLow.contains('preposition')) &&
      gapCount > 5) {
    return null;
  }
  // HSC Eng2 Q1 Articles: 0.5×10 পুরো passage — এক বাক্য/
  // এক blank item slot পাবে না (HOLD, data audit বাকি)।
  // Numbered blank রূপও ('(1) ___ (2) ___…', '1. ___')
  // পুরো passage-ই — শুধু (a)-(j) গুনলে সেগুলো বাদ যেত।
  final int numberedBlankCount = RegExp(
          r'\(\s*(?:[1-9]|10)\s*\)\s*(?:_{2,}|—|–|-)|(?:^|\s)(?:[1-9]|10)\s*[.)]\s*_{2,}')
      .allMatches(stem)
      .length;
  final int underscoreCount = RegExp(r'_{2,}').allMatches(stem).length;
  if (normalizeClassNo(classNo) == 11 &&
      chLow.contains('article') &&
      stem.isNotEmpty &&
      gapCount < 5 &&
      numberedBlankCount < 5 &&
      underscoreCount < 5) {
    return null;
  }
  // HSC Eng2 Q7 Narration: প্রশ্নই indirect হলে ভুল data।
  if (normalizeClassNo(classNo) == 11 &&
      (chLow.contains('narrative') || chLow.contains('narration')) &&
      _narrationIndirectRe.hasMatch(stem) &&
      !stem.contains('"') &&
      !stem.contains('“')) {
    return null;
  }
  // Shape guards (bw live audit): chapter নাম মিললেও ভুল
  // আকারের item slot পাবে না — SSC2 Q1 9-word/10-gap,
  // Q5 7-tag, HSC2 Q5 5-sentence, Q10 gap-এ blank নেই।
  final int blankCount = _blankGapRe.allMatches(stem).length;
  if (normalizeClassNo(classNo) == 9 &&
      chLow.contains('cloze') &&
      gapCount > 0 &&
      gapCount > 10) return null;
  if (normalizeClassNo(classNo) == 9 && chLow.contains('tag') && gapCount > 5)
    return null;
  if (normalizeClassNo(classNo) == 11 &&
      chLow.contains('right form') &&
      stem.isNotEmpty &&
      gapCount > 0 &&
      gapCount < 10 &&
      !chLow.contains('question no 5')) return null;
  // HSC Q4 with-clues vs Q5 without-clues আলাদা (marks 5/10)।
  // Chapter-এ with/without কোনোটাই না থাকলে অনুমান নয় —
  // stem-এ box/clues-এর স্পষ্ট চিহ্ন থাকলেই with, নাহলে
  // ambiguous বলে null (ভুল marks-এর slot নয়)।
  if (normalizeClassNo(classNo) == 11 &&
      isEnglishFirstPaperName(classNo, subject) &&
      (chLow.contains('cloze') ||
          (chLow.contains('fill in the blank') &&
              !chLow.contains('article') &&
              !chLow.contains('preposition')))) {
    final String stemLow = stem.toLowerCase();
    final bool? without =
        chLow.contains('without') || stemLow.contains('without clues')
            ? true
            : (chLow.contains('with clues') ||
                    chLow.contains('with box') ||
                    stemLow.contains('words from the box') ||
                    stemLow.contains('words in the box') ||
                    stemLow.contains('given in the box'))
                ? false
                : null;
    if (without == null) return null;
    for (final EnglishPatternSlot s in slots) {
      if (s.chapter.toLowerCase().contains('cloze') &&
          s.chapter.toLowerCase().contains('without') == without) return s;
    }
    return null;
  }
  // HSC Q11 Theme: chapter 'Poem/Appreciating/Theme' যাই হোক,
  // stem-এ theme নির্দেশ থাকলেই Q11 (numbered 12 নয়)।
  // eg audit: Theme Q11 শুধু English 1st Paper-এ — 2nd
  // Paper-এর Q11 Synonym/Antonym, theme লেখা থাকলেই
  // সেখানে যাবে না।
  if (normalizeClassNo(classNo) == 11 &&
      isEnglishFirstPaperName(classNo, subject) &&
      (chLow.contains('theme') ||
          chLow.contains('appreciating') ||
          _themePoemRe.hasMatch(stem))) {
    for (final EnglishPatternSlot s in slots) {
      if (s.q == 'Q11') return s;
    }
  }
  final String stemChapter = englishWritingChapterForStem(chapter, stem);
  if (stemChapter != chapter) {
    for (final EnglishPatternSlot s in slots) {
      if (s.label.toLowerCase().contains(stemChapter.toLowerCase()) ||
          s.chapter.toLowerCase().contains(stemChapter.toLowerCase())) {
        return s;
      }
    }
    // Stem-এর আসল type এই pattern-এ নেই (SSC 1st-এ
    // Paragraph নেই): ভুল chapter-এর slot-এ ফেরত নয় —
    // Paragraph item Q10 Completing Story হবে না
    // (akter, 2026-12-27-ba)। Slot ছাড়া প্রশ্ন নিজের
    // serial/marks fallback-এ থাকবে, Q10-এর 15 পাবে না।
    return null;
  }
  final String ch = chapter.trim().toLowerCase();
  // Standard chapter: 'Q7 · Paragraph [10]' — q + label মিল।
  final RegExpMatch? std = _stdChapterRe.firstMatch(ch);
  if (std != null) {
    String flat(String x) =>
        x.toLowerCase().replaceAll(_nonAlnumSpaceRe, ' ').trim();
    for (final EnglishPatternSlot s in slots) {
      if (s.q.toLowerCase() == std.group(1) &&
          (flat(s.label) == flat(std.group(2)!) ||
              flat(std.group(2)!).contains(flat(s.label)) ||
              flat(s.label).contains(flat(std.group(2)!)))) {
        return s;
      }
    }
    // Label অন্য slot-এর হলে Q নম্বর দিয়ে জোর করে মেলানো
    // নয় (SSC Q7 Paragraph আসলে HSC slot)।
    final String stdLabel = std.group(2)!.trim();
    for (final EnglishPatternSlot s in slots) {
      if (stdLabel == s.label.toLowerCase() ||
          s.keywords.any((String k) =>
              RegExp('(^|[^a-z])${RegExp.escape(k)}s?([^a-z]|\$)')
                  .hasMatch(stdLabel))) {
        return s;
      }
    }
    // Label আছে কিন্তু এই pattern-এ নেই: null (fallback
    // chapter-এর [marks] ব্যবহার করবে)।
    if (stdLabel.isNotEmpty) return null;
    for (final EnglishPatternSlot s in slots) {
      if (s.q.toLowerCase() == std.group(1)) return s;
    }
  }
  // Word-boundary মিল: 'tag' যেন 'stage'-এ, 'verb' যেন
  // 'adverb'-এ, 'letter' যেন 'newsletter'-এ না মেলে —
  // substring মিলে ভুল slot/count হতো।
  String flat(String x) =>
      ' ${x.toLowerCase().replaceAll(_nonAlnumSpaceRe, ' ').trim()} ';
  final String chFlat = flat(chapter);
  EnglishPatternSlot? best;
  int bestLen = 0;
  for (final EnglishPatternSlot s in slots) {
    final List<String> names = <String>[
      s.chapter,
      s.label,
      ...s.keywords,
      if (s.label.toLowerCase().contains('completing story'))
        'completing a story',
      if (s.label.toLowerCase().contains('theme')) 'appreciating',
    ];
    for (final String name in names) {
      final String n = flat(name).trim();
      if (n.length < 4) continue;
      final bool hit = chFlat.trim() == n ||
          chFlat.contains(' $n ') ||
          chFlat.contains(' $n') && chFlat.trim().endsWith(n) ||
          (n.length >= 8 &&
              ' $n '.contains(chFlat) &&
              chFlat.trim().length >= 6);
      if (hit && n.length > bestLen) {
        bestLen = n.length;
        best = s;
      }
    }
  }
  if (best != null) return best;
  // Chapter-এ Q নম্বর থাকলে ('Poems (Q.8)') ওই slot।
  final RegExpMatch? qm = _chapterQNumRe.firstMatch(chapter);
  if (qm != null) {
    for (final EnglishPatternSlot s in slots) {
      if (s.q == 'Q${qm.group(1)}') return s;
    }
  }
  return null;
}

/// English stem-এর root পরিষ্কার (akter, build 173):
/// * Paragraph: 'by answering the following questions' +
///   নিচের প্রশ্ন তালিকা পুরোপুরি বাদ — শুধু main প্রশ্ন।
/// * Rearranging: (a)…(b)…(i) প্রতিটা আলাদা লাইনে।
/// * Information Transfer row: '(i) —' জাতীয় ফাঁকা label বাদ।
/// অন্য subject/chapter-এ stem হুবহু থাকে।
// ea: stem-clean regex chain প্রতি build-এ চলত (প্রশ্নের কার্ড
// scroll/rebuild)। ফল LRU cache-এ (সর্বোচ্চ ২৫৬) — একই
// stem+subject+chapter আবার এলে সঙ্গে সঙ্গে ফেরত।
final Map<String, String> _normalizeEnglishStemCache = <String, String>{};

String normalizeEnglishStem(String stem,
    {required String subject, String chapter = '', int classNo = 0}) {
  // Strict subject: শুধু আসল English/ইংরেজি বিষয়েই stem
  // পরিষ্কার হবে — 'English Version Chemistry'-র stem-এ
  // English নিয়ম চললে আসল লেখা কেটে যেত।
  if (!_isEnglishSubjectName(subject)) return stem;
  final String key = '$classNo\u0000$subject\u0000$chapter\u0000$stem';
  final String? hit = _normalizeEnglishStemCache.remove(key);
  if (hit != null) {
    _normalizeEnglishStemCache[key] = hit;
    return hit;
  }
  final String out = _normalizeEnglishStemUncached(stem,
      subject: subject, chapter: chapter, classNo: classNo);
  _normalizeEnglishStemCache[key] = out;
  while (_normalizeEnglishStemCache.length > 256) {
    _normalizeEnglishStemCache.remove(_normalizeEnglishStemCache.keys.first);
  }
  return out;
}

String _normalizeEnglishStemUncached(String stem,
    {required String subject, String chapter = '', int classNo = 0}) {
  if (!_isEnglishSubjectName(subject)) return stem;
  String s = stem.trim();
  s = s.replaceFirst(
      RegExp(r'^\s*(?:\[)?Special Model Test \d+[^\].\n]*[\].]\s*',
          caseSensitive: false),
      '');
  // Gap whole-item: trailing 'Gap (a) —' label নয়।
  s = s
      .replaceAll(
          RegExp(r'\n+\s*Gap\s*\([a-e]\)\s*[—-]\s*$', caseSensitive: false), '')
      .trim();
  final String ch = chapter.toLowerCase();
  // Live audit bv: ভাঙা curly quote জোড়া ঠিক, stray
  // 'i. []' sub-item বাদ, একই instruction পরপর দুবার নয়।
  s = s
      .replaceAll('‘', "'")
      .replaceAll('’', "'")
      .replaceAll('“', '"')
      .replaceAll('”', '"');
  {
    final List<String> ls = s
        .split('\n')
        .map((l) => l.replaceAll(RegExp(r'\s*[ivx]+\.\s*\[\s*\]\s*$'), ''))
        .where((l) => l.trim().isNotEmpty)
        .toList();
    if (ls.length > 1 &&
        ls[0].trim().isNotEmpty &&
        ls[0].trim().toLowerCase() == ls[1].trim().toLowerCase()) {
      ls.removeAt(0);
    }
    s = ls.join('\n').trim();
  }
  // OCR-এ ভাঙা marks token instruction-এর শেষে থাকলে বাদ
  // ('1x85', 'TxSe5', '05x10-5', '0.510»') — আসল
  // '1×5=5' রূপ থাকে।
  final List<String> headLines = s.split('\n');
  if (headLines.isNotEmpty && headLines.length > 1) {
    headLines[0] = headLines[0].replaceAllMapped(
        RegExp(r'\s*[:\-]?\s*(?:\S*[x×]\S*\d\S*|0\.5\d+»?)\s*$',
            caseSensitive: false),
        (Match m) => m.group(0)!.contains('=') ? m.group(0)! : '');
    s = headLines.join('\n');
  }
  // Item stem-এর ভেতরে marks expression নয় (2026-12-27-br):
  // '0.5×10=5' জাতীয় পুরনো marks heading-এর আসল marks-এর
  // সঙ্গে সংঘর্ষ করত — marks শুধু heading-এ একবার ডানদিকে।
  {
    final List<String> ls = s.split('\n');
    if (ls.isNotEmpty) {
      ls[0] = ls[0]
          .replaceAll(
              RegExp(
                  r'\s*\(?\s*\d+(?:\.\d+)?\s*[x×]\s*\d+\s*(?:=\s*\d+)?\s*\)?\s*$'),
              '')
          .trimRight();
      s = ls.join('\n');
    }
  }
  if (ch.contains('connector')) {
    s = s.replaceAllMapped(RegExp(r'\(([a-j])\)(?!\s*[—–_])'),
        (Match m) => '(${m.group(1)}) ______');
  }
  final String low = s.toLowerCase();
  // Punctuation (SSC English 2nd Q9, akter 2026-12-27-bk):
  // board format 0.5x10=5, পুরো text এক item। Source নম্বর/
  // marks/board stem-এ নয়, marks 5 heading-এ একবার ডানদিকে,
  // board+year ডানদিকে একবার। Merged Q8/Part B leak কাটা।
  final RegExpMatch? punctAnchor = RegExp(
          r'(?:use (?:capitals?|capital letters?) and punctuation marks where necessary in the following text|use punctuation (?:marks )?and capital letters where necessary in the following text|use punctuation marks where necessary in the following text)[^\n]*',
          caseSensitive: false)
      .firstMatch(s);
  if ((ch.contains('punctuation') || punctAnchor != null) &&
      punctAnchor != null &&
      !ch.contains('question no 12') &&
      !ch.contains('right form')) {
    String body = s.substring(punctAnchor.end).trim();
    body = body
        .replaceFirst(
            RegExp(
                r'^\s*(?:[:\-–—]\s*)?(?:\(?\s*(?:0\.5\s*[x×]\s*10|1\s*[x×]\s*5)\s*(?:=\s*5)?\s*\)?\s*)?(?:\[[^\]]*(?:Board|বোর্ড)[^\]]*\]\s*)?',
                caseSensitive: false),
            '')
        .trim();
    final RegExpMatch? leak = RegExp(
            r'(?:^|\n|\s+)(?:part\s*[bc]\b|write (?:a|an|the) (?:paragraph|composition|letter|application|e-?mail)|suppose,? you are)',
            caseSensitive: false)
        .firstMatch(body);
    if (leak != null && leak.start > 0) {
      body = body.substring(0, leak.start).trim();
    }
    body = body.replaceAll(RegExp(r"^[\s‘’'\u0022“”]+"), '').trim();
    if (body.isNotEmpty) {
      return 'Use capitals and punctuation marks where necessary in the following text:\n$body';
    }
  }
  // Connectors (SSC English 2nd Q8, akter 2026-12-27-bj):
  // board format 1x5=5, (a)-(e) gap passage। Source নম্বর/
  // marks/board stem-এ নয়, marks 5 heading-এ একবার ডানদিকে,
  // board+year ডানদিকে একবার। Merged Q7/Q9 leak দুই দিকেই কাটা।
  final RegExpMatch? connAnchor = RegExp(
          r'(?:complete the (?:following )?(?:passage|text) (?:using|with) (?:suitable |appropriate )?(?:sentence )?connectors?(?=\s*[.:]|\s+1\s*[x×]|\s*\n)|fill in the (?:gaps|blanks) with (?:suitable |appropriate )?connectors?(?=\s*[.:]|\s+1\s*[x×]|\s*\n)|use (?:appropriate |suitable )?(?:sentence )?connectors?[^\n]*?(?=\s*[.:]|\s+1\s*[x×]))[^\n]*',
          caseSensitive: false)
      .firstMatch(s);
  if ((ch.contains('connector') ||
          (connAnchor != null &&
              !ch.contains('preposition') &&
              !ch.contains('suffix') &&
              !ch.contains('tag') &&
              !ch.contains('changing') &&
              !ch.contains('right form') &&
              !ch.contains('punctuation'))) &&
      connAnchor != null) {
    String body = s.substring(connAnchor.end).trim();
    body = body
        .replaceFirst(
            RegExp(
                r'^\s*(?:[:\-–—]\s*)?(?:\(?\s*(?:1\s*[x×]\s*5|0\.5\s*[x×]\s*10)\s*(?:=\s*5)?\s*\)?\s*)?(?:\[[^\]]*(?:Board|বোর্ড)[^\]]*\]\s*)?',
                caseSensitive: false),
            '')
        .trim();
    final RegExpMatch? leak = RegExp(
            r'(?:^|\n|\s+\d+\s*[.)]\s*)(?:\d+\s*[.)]\s*)?(?:fill in the (?:gaps|blanks) with (?:appropriate|suitable) prepositions|complete the (?:text|passage) adding suffixes|rewrite the (?:following )?(?:text|passage)[^\n]*(?:capital|punctuat)|punctuate the following|correct the following[^\n]*punctuat|use capital letters|write (?:a|an|the) (?:paragraph|composition|letter|application|e-?mail)|part\s*[bc]\b)',
            caseSensitive: false)
        .firstMatch(body);
    if (leak != null && leak.start > 0) {
      body = body.substring(0, leak.start).trim();
    }
    if (body.contains('(a)')) {
      return 'Complete the passage using suitable connectors.\n$body';
    }
  }
  // Prepositions (SSC English 2nd Q7, akter 2026-12-27-bi):
  // board format 1x5=5, (a)-(e) gap passage। Source নম্বর/
  // marks/board stem-এ নয়, marks 5 heading-এ একবার ডানদিকে,
  // board+year ডানদিকে একবার। Merged Q6/Q8 leak দুই দিকেই কাটা।
  final RegExpMatch? prepAnchor = RegExp(
          r'(?:fill in the (?:gaps|blanks) with (?:appropriate|suitable) prepositions(?=\s*[.:]|\s+1\s*[x×])|complete the (?:text|passage) with (?:appropriate|suitable) prepositions(?=\s*[.:]|\s+1\s*[x×]))[^\n]*',
          caseSensitive: false)
      .firstMatch(s);
  if ((ch.contains('preposition') ||
          (prepAnchor != null &&
              !ch.contains('suffix') &&
              !ch.contains('tag') &&
              !ch.contains('changing') &&
              !ch.contains('right form') &&
              !ch.contains('connector'))) &&
      prepAnchor != null) {
    String body = s.substring(prepAnchor.end).trim();
    body = body
        .replaceFirst(
            RegExp(
                r'^\s*(?:[:\-–—]\s*)?(?:\(?\s*(?:1\s*[x×]\s*5|0\.5\s*[x×]\s*10)\s*(?:=\s*5)?\s*\)?\s*)?(?:\[[^\]]*(?:Board|বোর্ড)[^\]]*\]\s*)?',
                caseSensitive: false),
            '')
        .trim();
    final RegExpMatch? leak = RegExp(
            r'(?:^|\n)\s*(?:\d+\s*[.)]\s*)?(?:complete the (?:passage|text) (?:using|with) (?:suitable )?(?:connectors?|suffix|prefix)|use (?:appropriate )?(?:sentence )?connectors?|rewrite the following (?:text|passage)[^\n]*(?:capital|punctuat)|write (?:a|an|the) (?:paragraph|composition|letter|application|e-?mail)|part\s*[bc]\b)',
            caseSensitive: false)
        .firstMatch(body);
    if (leak != null && leak.start > 0) {
      body = body.substring(0, leak.start).trim();
    }
    if (body.contains('(a)')) {
      return 'Fill in the gaps with appropriate prepositions.\n$body';
    }
  }
  // Suffix/Prefix (SSC English 2nd Q6, akter 2026-12-27-bh):
  // board format 0.5x10=5, (a)-(j) gap passage। Source নম্বর/
  // marks/board stem-এ নয়, marks 5 heading-এ একবার ডানদিকে,
  // board+year ডানদিকে একবার। Passage lead-in সহ হুবহু।
  final RegExpMatch? suffixAnchor = RegExp(
          r'complete the (?:text|passage) adding suffixes?,? prefixes? or (?:the )?both[^\n]*',
          caseSensitive: false)
      .firstMatch(s);
  if ((ch.contains('suffix') ||
          ch.contains('prefix') ||
          (suffixAnchor != null &&
              !ch.contains('tag') &&
              !ch.contains('connector') &&
              !ch.contains('right form') &&
              !ch.contains('changing'))) &&
      suffixAnchor != null) {
    String body = s.substring(suffixAnchor.end).trim();
    // Instruction লাইনের শেষে marks/board থাকলে বাদ।
    body = body
        .replaceFirst(
            RegExp(
                r'^\s*(?:[:\-–—]\s*)?(?:\(?\s*0\.5\s*[x×]\s*10\s*(?:=\s*5)?\s*\)?\s*)?(?:\[[^\]]*(?:Board|বোর্ড)[^\]]*\]\s*)?',
                caseSensitive: false),
            '')
        .trim();
    final RegExpMatch? leak = RegExp(
            r'(?:^|\n)\s*(?:\d+\s*[.)]\s*)?(?:complete the (?:passage|text) (?:using|with) (?:suitable )?(?:connectors?|prepositions?)|use (?:appropriate )?(?:sentence )?connectors?|make tag questions?|add tag questions?|rewrite the following (?:text|passage)[^\n]*(?:capital|punctuat)|write (?:a|an|the) (?:paragraph|composition|letter|application|e-?mail)|part\s*[bc]\b)',
            caseSensitive: false)
        .firstMatch(body);
    if (leak != null && leak.start > 0) {
      body = body.substring(0, leak.start).trim();
    }
    if (body.contains('(a)')) {
      return 'Complete the text adding suffixes, prefixes or both with the root words given in the parentheses.\n$body';
    }
  }
  // Tag Questions (SSC English 2nd Q5, akter 2026-12-27-bg):
  // merged whole-paper stem-এ Tag instruction-এর আগের
  // Q1-Q4 leak আর (e)-এর পরের Q6+ leak বাদ; source
  // নম্বর/marks/board stem-এ নয়, marks 5 heading-এ
  // একবার ডানদিকে, board+year ডানদিকে একবার। (a)-(e)
  // বাক্য হুবহু, শুধু intro canonical।
  final RegExpMatch? tagAnchor =
      RegExp(r'(?:make|add)\s+tag\s+questions?\b[^\n]*', caseSensitive: false)
          .firstMatch(s);
  if ((ch.contains('tag question') ||
          (tagAnchor != null &&
              !ch.contains('connector') &&
              !ch.contains('right form'))) &&
      (tagAnchor != null || s.contains('(a)'))) {
    final String afterAnchor =
        tagAnchor == null ? s : s.substring(tagAnchor.end);
    final RegExpMatch? aM = RegExp(r'\(a\)\s').firstMatch(afterAnchor);
    if (aM != null) {
      String body = afterAnchor.substring(aM.start).trim();
      // পরের প্রশ্নের leak কাটা: Q6+ instruction লাইন।
      final RegExpMatch? leak = RegExp(
              r'(?:^|\n)\s*(?:\d+\s*[.)]\s*)?(?:complete the (?:passage|text) (?:using|with) (?:suitable )?(?:connectors?|prepositions?|suffix|prefix)|use (?:appropriate )?(?:sentence )?connectors?|add (?:suffix|prefix)|rewrite the following (?:text|passage)[^\n]*(?:capital|punctuat)|write (?:a|an|the) (?:paragraph|composition|letter|application|e-?mail))',
              caseSensitive: false)
          .firstMatch(body);
      if (leak != null && leak.start > 0) {
        body = body.substring(0, leak.start).trim();
      }
      // OCR label মেরামত ক্রম ধরে: (b)-(e) জায়গায়
      // (4)/(©)/(6)/(@) থাকলে ঠিক label।
      final List<String> labels = <String>['b', 'c', 'd', 'e'];
      for (final String lab in labels) {
        if (!body.contains('($lab)')) {
          body = body.replaceFirstMapped(
              RegExp(r'\s+\([4©6@0]\)\s'), (Match mm) => '\n($lab) ');
        }
      }
      final String lined = body.replaceAllMapped(
          RegExp(r'\s+(\([b-e]\))\s'), (Match mm) => '\n${mm.group(1)} ');
      return 'Make tag questions of the following sentences.\n$lined';
    }
  }
  // Right Form of Verbs (SSC English 2nd Q3, akter
  // 2026-12-27-be; HSC Q5 2026-12-27-bo): Q1/Q2-এর মতোই
  // source নম্বর, marks (SSC 1×10=10 / HSC 0.5×10=5 /
  // [5]) আর board+year stem-এ থাকবে না — marks শুধু
  // heading-এ একবার ডানদিকে, board+year ডানদিকে একবার
  // (card/paper নিজে বসায়)। Top box আর (a) — (verb) gap
  // passage হুবহু: শুধু box/gap শুরুর আগের intro অংশ
  // পরিষ্কার হয়, passage-এ হাত নয়। HSC-র দ্বিতীয় রূপ
  // a.–e. বাক্য ('Rewrite the following sentences…'),
  // প্রতি বাক্যের শেষে [DB-2025] জাতীয় board tag — সেগুলোও
  // stem-এ থাকবে না, নইলে board+year বারবার দেখাত।
  if (ch.contains('right form') ||
      ch.contains('correct form of verb') ||
      ((low.contains('right form of verb') ||
              low.contains('correct form of verb')) &&
          (low.contains('(a)') || RegExp(r'(?:^|\n)\s*a\.\s').hasMatch(s)))) {
    int cutAt = -1;
    for (final RegExp re in <RegExp>[
      RegExp(r'(?:^|\n)\s*\|'),
      RegExp(r'\[[^\[\]]*\|'),
      RegExp(r'\bBox\s*:', caseSensitive: false),
      RegExp(r'\(a\)\s*(?:—|–|-|_|\(|\s)'),
      // Sentence রূপ: (a) gap নেই, a. বাক্য দিয়েই শুরু।
      if (!s.contains('(a)')) RegExp(r'(?:^|\n)\s*a\.\s'),
    ]) {
      final RegExpMatch? m = re.firstMatch(s);
      if (m != null && (cutAt < 0 || m.start < cutAt)) cutAt = m.start;
    }
    if (cutAt > 0) {
      String intro = s.substring(0, cutAt).trim();
      String rest = s
          .substring(cutAt)
          .trim()
          // প্রতি বাক্যের board abbreviation tag ([DB-2025],
          // [MB-2025]…) আর passage-শেষের board tag বাদ —
          // board+year heading-এর ডানদিকে একবারই।
          .replaceAll(RegExp(r'\s*\[[A-Za-z]{1,5}[-–—]\d{4}\]'), '')
          .replaceAll(
              RegExp(
                  r'\s*[\[(]\s*[^\])]{0,32}?(?:বো\.?|বোর্ড|Board)\s*[-,·]?\s*[\x27\u2019]?\s*[০-৯0-9]{2,4}\s*[\])]',
                  caseSensitive: false),
              '')
          .trim();
      intro = intro
          .replaceFirst(
              RegExp(
                  r'^\s*(?:q\.?\s*\d+\s*[·\-–—:]\s*)?(?:right forms? of verbs?|correct form of verbs?)\s*(?:\[\d+\])?\s*[-–—:.\n]*',
                  caseSensitive: false),
              '')
          .replaceFirst(
              RegExp(
                  r'^\s*(?:marks?\s*:?\s*)?\(?\d{1,2}\)?\s*[.)\-–—:]?\s+(?=(?:read|fill|use|put|complete|rewrite)\b)',
                  caseSensitive: false),
              '')
          .replaceAll(
              RegExp(
                  r'\s*[\[(]\s*[^\])]{0,32}?(?:বো\.?|বোর্ড|Board)\s*[-,·]?\s*[\x27\u2019]?\s*[০-৯0-9]{2,4}\s*[\])]',
                  caseSensitive: false),
              '')
          .replaceAll(
              RegExp(
                  r'\s*[-–—,]?\s*[A-Za-z\u0980-\u09FF.]+\s+(?:Board|বোর্ড|বো\.?)\s*[-,·]?\s*[\x27\u2019]?\s*[০-৯0-9]{2,4}\b',
                  caseSensitive: false),
              '')
          .replaceAll(
              RegExp(
                  r'\s*\(?\s*(?:marks?\s*:?\s*)?\d+(?:\.\d+)?\s*[x×]\s*\d+\s*(?:=\s*\d+)?\s*\)?',
                  caseSensitive: false),
              '')
          .replaceAll(RegExp(r'\s*[\[(]\s*\d+\s*[\])]\s*$'), '')
          .replaceAllMapped(
              RegExp(r'([.!?])\s*\d+\s*$'), (Match m) => m.group(1)!)
          // Marks/board মুছলে 'context.Health' জুড়ে যেত —
          // বাক্যের ফাঁক ফিরিয়ে দেওয়া, নইলে split-এ
          // passage-এর প্রথম বাক্য instruction-এ ঢুকত।
          .replaceAllMapped(RegExp(r'([.!?])([A-Z])'),
              (Match m) => '${m.group(1)} ${m.group(2)}')
          .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
          .trim();
      // Gap-এর আগে newline নয় — passage একটানা থাকবে;
      // top box-এর আগে newline (টেবিল আলাদা লাইনে)।
      final String sep = rest.startsWith('(a)') ? ' ' : '\n';
      return intro.isEmpty ? rest : '$intro$sep$rest';
    }
    if (cutAt == 0) return s;
  }
  // Cloze with Clues (SSC English 2nd Q1, akter
  // 2026-12-27-bc): instruction-এর আগে/পরে বসা source
  // নম্বর, marks (0.5×10=5 / [5]) আর board+year stem-এ
  // থাকবে না — marks 5 শুধু heading-এ একবার ডানদিকে,
  // board+year ডানদিকে একবার (card/paper নিজে বসায়)।
  // Clue box আর passage হুবহু: শুধু box শুরুর আগের
  // intro অংশ পরিষ্কার হয়, box/passage-এ হাত নয়।
  if ((ch.contains('cloze') && !ch.contains('without')) ||
      (low.contains('words from the box') && low.contains('(a)'))) {
    int boxAt = -1;
    for (final RegExp re in <RegExp>[
      RegExp(r'(?:^|\n)\s*\|'),
      RegExp(r'\[[^\[\]]*\|'),
      RegExp(r'\bBox\s*:', caseSensitive: false),
    ]) {
      final RegExpMatch? m = re.firstMatch(s);
      if (m != null && (boxAt < 0 || m.start < boxAt)) boxAt = m.start;
    }
    if (boxAt > 0) {
      String intro = s.substring(0, boxAt).trim();
      final String rest = s.substring(boxAt).trim();
      intro = intro
          .replaceFirst(
              RegExp(
                  r'^\s*q\.?\s*\d+\s*[·\-–—:]\s*(?:cloze[^\n]*?|fill in the blanks with box)\s*(?:\[\d+\])?\s*[-–—:.\n]*',
                  caseSensitive: false),
              '')
          .replaceFirst(
              RegExp(
                  r'^\s*(?:marks?\s*:?\s*)?\(?\d{1,2}\)?\s*[.)\-–—:]?\s+(?=fill\b)',
                  caseSensitive: false),
              '')
          .replaceAll(
              RegExp(
                  r'\s*[\[(]\s*[^\])]{0,32}?(?:বো\.?|বোর্ড|Board)\s*[-,·]?\s*[\x27\u2019]?\s*[০-৯0-9]{2,4}\s*[\])]',
                  caseSensitive: false),
              '')
          .replaceAll(
              RegExp(
                  r'\s*[-–—,]?\s*[A-Za-z\u0980-\u09FF.]+\s+(?:Board|বোর্ড|বো\.?)\s*[-,·]?\s*[\x27\u2019]?\s*[০-৯0-9]{2,4}\b',
                  caseSensitive: false),
              '')
          .replaceAll(
              RegExp(
                  r'\s*\(?\s*(?:marks?\s*:?\s*)?\d+(?:\.\d+)?\s*[x×]\s*\d+\s*(?:=\s*\d+)?\s*\)?',
                  caseSensitive: false),
              '')
          .replaceAll(RegExp(r'\s*[\[(]\s*\d+\s*[\])]\s*$'), '')
          .replaceAllMapped(
              RegExp(r'([.!?])\s*\d+\s*$'), (Match m) => m.group(1)!)
          .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
          .trim();
      return <String>[if (intro.isNotEmpty) intro, rest].join('\n').trim();
    }
  }
  // Changing Sentences (SSC English 2nd Q4, akter
  // 2026-12-27-bf): source নম্বর/marks/board stem-এ নয়,
  // marks 10 heading-এ একবার ডানদিকে, board+year ডানদিকে
  // একবার। (a)-(j) বাক্য হুবহু, শুধু intro পরিষ্কার।
  if (ch.contains('changing sentence') ||
      ch.contains('transformation') ||
      (low.contains('change the following sentences') && low.contains('(a)'))) {
    final RegExpMatch? m = RegExp(r'\(a\)\s').firstMatch(s);
    if (m != null && m.start > 0) {
      String intro = s.substring(0, m.start).trim();
      final String rest = s.substring(m.start).trim();
      intro = intro
          .replaceFirst(
              RegExp(
                  r'^\s*(?:q\.?\s*\d+\s*[·\-–—:]\s*)?(?:changing sentences?|transformation[^\n]*?)\s*(?:\[\d+\])?\s*[-–—:.\n]*',
                  caseSensitive: false),
              '')
          .replaceFirst(
              RegExp(
                  r'^\s*(?:marks?\s*:?\s*)?\(?\d{1,2}\)?\s*[.)\-–—:]?\s+(?=change\b)',
                  caseSensitive: false),
              '')
          .replaceAll(
              RegExp(
                  r'\s*[\[(]\s*[^\])]{0,32}?(?:বো\.?|বোর্ড|Board)\s*[-,·]?\s*[\x27\u2019]?\s*[০-৯0-9]{2,4}\s*[\])]',
                  caseSensitive: false),
              '')
          .replaceAll(
              RegExp(
                  r'\s*[-–—,]?\s*[A-Za-z\u0980-\u09FF.]+\s+(?:Board|বোর্ড|বো\.?)\s*[-,·]?\s*[\x27\u2019]?\s*[০-৯0-9]{2,4}\b',
                  caseSensitive: false),
              '')
          .replaceAll(
              RegExp(
                  r'\s*\(?\s*(?:marks?\s*:?\s*)?\d+(?:\.\d+)?\s*[x×]\s*\d+\s*(?:=\s*\d+)?\s*\)?',
                  caseSensitive: false),
              '')
          .replaceAll(RegExp(r'\s*[\[(]\s*\d+\s*[\])]\s*$'), '')
          .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
          .trim();
      if (intro.isEmpty) {
        intro = 'Change the following sentences according to directions.';
      }
      final String lined = rest.replaceAllMapped(
          RegExp(r'\s+(\([b-j]\))\s'), (Match mm) => '\n${mm.group(1)} ');
      return '$intro\n$lined';
    }
  }
  // HSC table sections (2026-12-27-bp): source নম্বর/marks/
  // board+year stem-এ নয় — marks heading-এ একবার ডানদিকে,
  // board+year ডানদিকে একবার (card/paper নিজে বসায়)।
  // Flow Chart Q2: instruction-এর topic হুবহু, passage
  // হুবহু, বাক্সের লাইন canonical 'Flow chart: 1. … → 2 …'।
  if (ch.contains('flow chart') || ch.contains('flowchart')) {
    String t = s
        .replaceFirst(
            RegExp(
                r'^\s*(?:q\.?\s*\d+\s*[·\-–—:]\s*)?flow\s*chart\s*(?:\[\d+\])?\s*[-–—:.\n]*',
                caseSensitive: false),
            '')
        .replaceFirst(
            RegExp(
                r'^\s*(?:marks?\s*:?\s*)?\(?\d{1,2}\)?\s*[.)\-–—:]?\s+(?=(?:read|based|make)\b)',
                caseSensitive: false),
            '')
        .replaceAll(
            RegExp(
                r'\s*[\[(]\s*[^\])]{0,40}?(?:বো\.?|বোর্ড|Board)\s*[-,·]?\s*[\x27\u2019]?\s*[০-৯0-9]{2,4}\s*[\])]',
                caseSensitive: false),
            '')
        .replaceAll(
            RegExp(
                r'\s*\(?\s*(?:marks?\s*:?\s*)?\d+(?:\.\d+)?\s*[x×]\s*\d+\s*(?:=\s*\d+)?\s*\)?',
                caseSensitive: false),
            '')
        .trim();
    // 'Passage:' আর 'Flow chart:' নিজের লাইনে — বাক্সের
    // টেবিল parser লাইন ধরেই চেনে, passage-এ হাত নয়।
    t = t
        .replaceAllMapped(RegExp(r'\s+(Passage\s*:)', caseSensitive: false),
            (Match m) => '\n${m.group(1)}')
        .replaceAllMapped(
            RegExp(r'\s+(Flow\s*chart\s*:)', caseSensitive: false),
            (Match m) => '\nFlow chart:');
    return t;
  }
  // HSC English 2nd Q3 Special Phrases: Box: phrase; …
  // হুবহু (টেবিল parser semicolon ধরে), (a)–(j) বাক্য
  // প্রতিটা আলাদা লাইনে, intro canonical।
  if (ch.contains('special phrase')) {
    // Instruction-এর 'given in the box:' নয় — আসল Box লাইন
    // (পরে semicolon phrase তালিকা) ধরতে হবে।
    final RegExpMatch? boxM =
        RegExp(r'(?:^|\n)\s*Box\s*:[^\n]*;', caseSensitive: false)
            .firstMatch(s);
    if (boxM != null) {
      String rest = s.substring(boxM.start).trim();
      rest = rest
          .replaceAll(RegExp(r'\s*\[[A-Za-z]{1,5}[-–—]\d{4}\]'), '')
          .replaceAllMapped(
              RegExp(r'\s+(\([b-n]\))\s'), (Match m) => '\n${m.group(1)} ')
          .trim();
      return 'Complete the sentences with suitable words/phrases given in the box.\n$rest';
    }
  }
  // HSC English 2nd Q11 Synonym/Antonym: passage হুবহু,
  // (a) word (synonym); … তালিকা প্রতিটা আলাদা লাইনে
  // (board numbering হুবহু), intro canonical।
  if (ch.contains('synonym') || ch.contains('antonym')) {
    final RegExpMatch? listM = RegExp(r'\(a\)\s+[A-Za-z]').firstMatch(s);
    if (listM != null &&
        RegExp(r'\((?:synonym|antonym|syn|ant)\)', caseSensitive: false)
            .hasMatch(s)) {
      {
        String passage = s.substring(0, listM.start).trim();
        // শুরুর instruction বাক্য বাদ — canonical intro-ই যাবে।
        passage = passage
            .replaceFirst(
                RegExp(
                    r'^\s*(?:q\.?\s*\d+\s*[·\-–—:]\s*)?(?:\d{1,2}\s*[.)]\s*)?read the passage[^\n]*?(?:directed(?:\s+below)?|synonym|antonym)[^\n]*?[.:]\s*',
                    caseSensitive: false),
                '')
            .trim();
        String list = s.substring(listM.start).trim();
        list = list
            .replaceAllMapped(RegExp(r'[;,]\s*(\([b-n]\))\s'),
                (Match m) => '\n${m.group(1)} ')
            .replaceAllMapped(
                RegExp(r'\((synonym|antonym|syn|ant)\)', caseSensitive: false),
                (Match m) =>
                    '(${m.group(1)!.toLowerCase().startsWith('syn') ? 'synonym' : 'antonym'})')
            .replaceAll(RegExp(r'[;.]\s*$'), '')
            .trim();
        return <String>[
          'Read the passage and then write the synonym or antonym of the words as directed below.',
          if (passage.isNotEmpty) passage,
          list,
        ].join('\n');
      }
    }
  }
  // SSC Eng1 Q8 Poems/Q9 Stories (2026-12-27-bq): sub-
  // প্রশ্ন leak '(b): …' আর শেষের marks/OCR junk বাদ,
  // প্রশ্নটা হুবহু; poem/story text stem-এ থাকলে সেটা
  // paper-এ যাবে না (passage block skip হয়)।
  if (ch.contains('poem') || ch.contains('stories')) {
    String t = s
        .split(RegExp(r'\s+(?:ac\s+)?\(b\)\s*:', caseSensitive: false))
        .first
        .trim();
    t = t
        .replaceAll(RegExp(r"[\s.‘’'{}%]*\d+\?\s*$"), '')
        .replaceAll(RegExp(r'\s+\?\s*$'), '?')
        .trim();
    if (t.isNotEmpty && !t.endsWith('?') && !t.endsWith('.')) t = '$t?';
    return t;
  }
  // SSC Eng1 Q10 Completing Story: beginning-এর শেষে
  // dotted line (board format) না থাকলে বসবে।
  if (ch.contains('completing story') &&
      s.toLowerCase().contains('ten sentences') &&
      !s.contains('....')) {
    return '${s.trim()}\n............';
  }
  // Matching (Q6, akter 2026-12-27-aw): instruction-এর
  // আগে/পরে বসা source নম্বর, marks (5 / 1×5=5 / [5]) আর
  // board+year stem-এ থাকবে না — marks শুধু heading-এ
  // একবার, board+year ডানদিকে একবার (card/paper নিজে
  // বসায়)। টেবিলের cell-এ হাত নয়: শুধু টেবিল শুরুর
  // আগের intro অংশ পরিষ্কার হয়। Pipe টেবিলে Column
  // header না থাকলে board-এর মতো header সারি বসে।
  if (ch.contains('matching') ||
      (low.contains('match the parts') && low.contains('column'))) {
    int tableAt = -1;
    for (final RegExp re in <RegExp>[
      RegExp(r'(?:^|\n)\s*columns?\s*[-–—:]?\s*[abc]\b', caseSensitive: false),
      RegExp(r'(?:^|\n)\s*\|'),
      RegExp(r'\scolumns?\s*[-–—:]?\s*a\b\s*[:\-–—]\s*(?=\()',
          caseSensitive: false),
    ]) {
      final RegExpMatch? m = re.firstMatch(s);
      if (m != null && (tableAt < 0 || m.start < tableAt)) {
        tableAt = m.start;
      }
    }
    String intro = (tableAt < 0 ? s : s.substring(0, tableAt)).trim();
    String table = tableAt < 0 ? '' : s.substring(tableAt).trim();
    intro = intro
        .replaceFirst(
            RegExp(
                r'^\s*q\.?\s*\d+\s*[·\-–—:]\s*matching\s*(?:\[\d+\])?\s*[-–—:.\n]*',
                caseSensitive: false),
            '')
        .replaceFirst(
            RegExp(
                r'^\s*(?:marks?\s*:?\s*)?\(?\d{1,2}\)?\s*[.)\-–—:]?\s+(?=match\b)',
                caseSensitive: false),
            '')
        .replaceAll(
            RegExp(
                r'\s*[\[(]\s*[^\])]{0,32}?(?:বো\.?|বোর্ড|Board)\s*[-,·]?\s*[\x27\u2019]?\s*[০-৯0-9]{2,4}\s*[\])]',
                caseSensitive: false),
            '')
        .replaceAll(
            RegExp(
                r'\s*[-–—,]?\s*[A-Za-z\u0980-\u09FF.]+\s+(?:Board|বোর্ড|বো\.?)\s*[-,·]?\s*[\x27\u2019]?\s*[০-৯0-9]{2,4}\b',
                caseSensitive: false),
            '')
        .replaceAll(
            RegExp(
                r'\s*\(?\s*(?:marks?\s*:?\s*)?\d+(?:\.\d+)?\s*[x×]\s*\d+\s*(?:=\s*\d+)?\s*\)?',
                caseSensitive: false),
            '')
        .replaceAll(RegExp(r'\s*[\[(]\s*\d+\s*[\])]\s*$'), '')
        .replaceAllMapped(
            RegExp(r'([.!?])\s*\d+\s*$'), (Match m) => m.group(1)!)
        .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
        .trim();
    if (table.contains('|')) {
      final List<String> lines = table.split('\n');
      final int firstPipe =
          lines.indexWhere((String l) => l.trim().startsWith('|'));
      if (firstPipe >= 0) {
        List<String> cellsOf(String l) {
          String t = l.trim();
          if (t.startsWith('|')) t = t.substring(1);
          if (t.endsWith('|')) t = t.substring(0, t.length - 1);
          return t.split('|').map((String e) => e.trim()).toList();
        }

        final List<String> firstCells = cellsOf(lines[firstPipe]);
        final bool hasHeader = firstCells.any((String c) =>
            RegExp(r'^column[\s\-–—]*[abc]$', caseSensitive: false)
                .hasMatch(c));
        if (!hasHeader && (firstCells.length == 2 || firstCells.length == 3)) {
          final String header = firstCells.length == 3
              ? '| Column A | Column B | Column C |'
              : '| Column A | Column B |';
          final String sep =
              firstCells.length == 3 ? '|---|---|---|' : '|---|---|';
          final List<String> rest = <String>[
            for (int i = firstPipe; i < lines.length; i++)
              if (!cellsOf(lines[i])
                  .every((String c) => RegExp(r'^:?-+:?$').hasMatch(c)))
                lines[i],
          ];
          table = <String>[
            ...lines.sublist(0, firstPipe),
            header,
            sep,
            ...rest,
          ].join('\n');
        }
      }
    }
    return <String>[if (intro.isNotEmpty) intro, if (table.isNotEmpty) table]
        .join('\n')
        .trim();
  }
  // Completing Story (Q10, akter 2026-12-27-ba): Matching/
  // Rearranging-এর মতোই instruction-এর আগে/পরে বসা source
  // নম্বর, marks (15 / [15] / Marks: 15) আর board+year
  // stem-এ থাকবে না — marks শুধু heading-এ একবার ডানদিকে,
  // board+year ডানদিকে একবার (card/paper নিজে বসায়)।
  // Story-র আসল লেখায় হাত নয়: পরিষ্কার শুধু শুরুর intro
  // অংশে (প্রথম 420 অক্ষর) আর একদম শেষের marks token-এ।
  final String headLow = low.length > 320 ? low.substring(0, 320) : low;
  final bool storyChapter = ch.contains('completing story') ||
      ch.contains('completing a story') ||
      ch.contains('complete the story');
  final bool storyStem = RegExp(
          r'complet\w*\s+(?:the\s+|a\s+)?(?:following\s+)?story|give\s+(?:the\s+story\s+)?a\s+suitable\s+ending|write\s+(?:a\s+suitable|the)\s+ending')
      .hasMatch(headLow);
  if (storyStem ||
      (storyChapter &&
          !RegExp(r'^\s*(?:\d+\s*[.)]\s*)?write a paragraph').hasMatch(low))) {
    // পরের section leak বাদ (Q11 Dialogue / Paragraph…)।
    s = s
        .split(RegExp(
            r'\n\s*(?:part\s*[bc]\b|writing test\b|q\.?\s*1[12]\b|(?:\d{1,2}\s*[.)]\s*)?write a (?:paragraph|dialogue)\b|(?:paragraph|dialogue) writing\b)',
            caseSensitive: false))
        .first
        .trim();
    // 'Q10 · Completing Story [15]' / 'Completing Story:' label।
    s = s.replaceFirst(
        RegExp(
            r'^\s*(?:q\.?\s*\d+\s*[·\-–—:]\s*)?completing\s+(?:a\s+)?story\s*(?:\[\d+\])?\s*[-–—:.\n]*',
            caseSensitive: false),
        '');
    // Double numbering / marks prefix: '10. Complete…',
    // '15 Complete…', 'Marks: 15 Complete…'।
    s = s.replaceFirst(
        RegExp(
            r'^\s*(?:marks?\s*:?\s*)?\(?\d{1,2}\)?\s*[.)\-–—:]?\s+(?=(?:complete|write|give|add)\b)',
            caseSensitive: false),
        '');
    // Instruction ছাড়া stem: '10. Once…' নম্বর, '[15] Once…',
    // '15 Once…' marks — আসল গল্পের লেখা থেকে শুরু।
    s = s
        .replaceFirst(RegExp(r'^\s*(?:q\.?\s*)?\d{1,2}[.)]\s+(?=[A-Z"“])'), '')
        .replaceFirst(RegExp(r'^\s*[\[(]\s*\d{1,2}\s*[\])]\s*'), '')
        .replaceFirst(
            RegExp(r'^\s*(?:marks?\s*:?\s*)?(?:7|10|15)\s+(?=[A-Z"“])'), '');
    final int cut = s.length > 420 ? 420 : s.length;
    String intro = s.substring(0, cut);
    final String rest = s.substring(cut);
    intro = intro
        .replaceAll(
            RegExp(
                r'\s*[\[(]\s*[^\])]{0,32}?(?:বো\.?|বোর্ড|Board)\s*[-,·]?\s*[\x27\u2019]?\s*[০-৯0-9]{2,4}\s*[\])]',
                caseSensitive: false),
            '')
        .replaceAll(
            RegExp(
                r'\s*[-–—,]?\s*[A-Za-z\u0980-\u09FF.]+\s+(?:Board|বোর্ড|বো\.?)\s*[-,·]?\s*[\x27\u2019]?\s*[০-৯0-9]{2,4}\b',
                caseSensitive: false),
            '')
        .replaceAll(
            RegExp(
                r'\s*\(?\s*(?:marks?\s*:?\s*)?\d+(?:\.\d+)?\s*[x×]\s*\d+\s*(?:=\s*\d+)?\s*\)?',
                caseSensitive: false),
            '')
        .replaceAllMapped(
            RegExp(
                r'\b(story|ending|title)\s+(?:marks?\s*:?\s*)?\d{1,2}\s*([.:])',
                caseSensitive: false),
            (Match m) => '${m.group(1)}${m.group(2)}')
        .replaceAllMapped(
            RegExp(
                r'([.:])\s*(?:marks?\s*:?\s*)?[\[(]?\d{1,2}[\])]?\s+(?=[A-Z"“])'),
            (Match m) => '${m.group(1)} ')
        .replaceAll(RegExp(r'\s+[\[(]\d{1,2}[\])](?=[\s.:]|$)'), '')
        .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
        .trim();
    // Cut শব্দের মাঝে পড়লে জোড়া হুবহু, নইলে এক space —
    // trim-এ দুই শব্দ এক হয়ে যাবে না।
    final bool midWord = cut < s.length &&
        cut > 0 &&
        RegExp(r'[A-Za-z0-9]').hasMatch(s[cut - 1]) &&
        RegExp(r'[A-Za-z0-9]').hasMatch(s[cut]);
    s = intro.isEmpty
        ? rest.trim()
        : (rest.isEmpty || midWord ? '$intro$rest' : '$intro $rest');
    // শেষে আলাদা marks token: '…happy life. 15'।
    s = s
        .replaceAllMapped(RegExp(r'([.!?”"])\s*(?:marks?\s*:?\s*)?\d{1,2}\s*$'),
            (Match m) => m.group(1)!)
        .trim();
    return s;
  }
  // Dialogue (Q11, akter 2026-12-27-bb): email/paragraph/
  // story leak, source নম্বর, marks prefix, board+year stem-এ
  // থাকবে না — marks heading-এ 15 একবার, board+year ডানদিকে
  // একবার। Dialogue topic হুবহু board-এর মতো।
  if (ch.contains('dialogue') ||
      RegExp(r'write a dialogue|dialogue between').hasMatch(low)) {
    // আগে email prompt থাকলে dialogue অংশটুকুই নাও।
    final RegExpMatch? dm = RegExp(
            r'(?:^|\n)\s*(?:q\.?\s*\d+\s*[·\-–—:]?\s*)?(?:\d{1,2}\s*[.)]\s*)?(write a dialogue\b.*)',
            caseSensitive: false,
            dotAll: true)
        .firstMatch(s);
    if (dm != null) s = dm.group(1)!.trim();
    // পরে leak: email/paragraph/story/part heading বাদ।
    s = s
        .split(RegExp(
            r'\n\s*(?:part\s*[bc]\b|writing test\b|q\.?\s*\d+\b|(?:\d{1,2}\s*[.)]\s*)?(?:write an? (?:e-?mail|paragraph|composition|letter|application|report)|complete the (?:following )?story)\b)',
            caseSensitive: false))
        .first
        .trim();
    s = s
        .replaceFirst(
            RegExp(
                r'^\s*(?:q\.?\s*\d+\s*[·\-–—:]\s*)?dialogue(?:\s+writing)?\s*(?:\[\d+\])?\s*[-–—:.\n]*',
                caseSensitive: false),
            '')
        .replaceFirst(
            RegExp(
                r'^\s*(?:marks?\s*:?\s*)?\(?\d{1,2}\)?\s*[.)\-–—:]?\s+(?=write a dialogue\b)',
                caseSensitive: false),
            '')
        .replaceAll(
            RegExp(
                r'\s*[\[(]\s*[^\])]{0,32}?(?:বো\.?|বোর্ড|Board)\s*[-,·]?\s*[\x27\u2019]?\s*[০-৯0-9]{2,4}\s*[\])]',
                caseSensitive: false),
            '')
        .replaceAll(
            RegExp(
                r'\s*[-–—,]?\s*[A-Za-z\u0980-\u09FF.]+\s+(?:Board|বোর্ড|বো\.?)\s*[-,·]?\s*[\x27\u2019]?\s*[০-৯0-9]{2,4}\b',
                caseSensitive: false),
            '')
        .replaceAll(RegExp(r'\s*[\[(]\s*\d{1,2}\s*[\])]\s*$'), '')
        .replaceAllMapped(RegExp(r'([.!?])\s*(?:marks?\s*:?\s*)?\d{1,2}\s*$'),
            (Match m) => m.group(1)!)
        .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
        .trim();
    return s;
  }
  // Application/Formal Letter/E-mail (Q11, 2026-12-27-bm):
  // Part B/Q10 আগে, Q12 পরে leak বাদ; Q-label/marks/board
  // bracket বাদ; prompt body হুবহু (class 10 ইত্যাদি অক্ষত)।
  if (ch.contains('formal letter') || ch.contains('application')) {
    String t = s;
    final RegExpMatch? anchor = RegExp(
            r'(suppose\b|imagine\b|on behalf\b|write an application\b|write a (?:formal |complaint )?letter\b|write an? e-?mail\b)',
            caseSensitive: false)
        .firstMatch(t);
    if (anchor != null && anchor.start > 0) t = t.substring(anchor.start);
    final RegExpMatch? leak = RegExp(
            r'\n\s*(?:part\s*[bc]\b|\d{1,2}\s*[.)]\s*write a (?:composition|paragraph)\b|write a composition\b)',
            caseSensitive: false)
        .firstMatch(t);
    if (leak != null) t = t.substring(0, leak.start);
    t = t
        .replaceAll(
            RegExp(r'^\s*(?:q\.?\s*)?\d{1,2}\s*[.)·:-]\s*',
                caseSensitive: false),
            '')
        .replaceAll(
            RegExp(r'^\s*marks?\s*:?\s*\d{1,2}\s*[-–—:]?\s*',
                caseSensitive: false),
            '')
        .replaceAll(
            RegExp(
                r'\s*[\[(][^\])]{0,60}?(?:board|বোর্ড|school|model)[^\])]{0,60}?[\])]\s*$',
                caseSensitive: false),
            '')
        .replaceAll(RegExp(r'\s*[\[(]\s*\d{1,2}\s*[\])]\s*$'), '')
        .replaceAllMapped(RegExp(r'([.!?])\s*(?:marks?\s*:?\s*)?\d{1,2}\s*$'),
            (Match m) => m.group(1)!)
        .trim();
    return t;
  }
  // Composition (Q12, 2026-12-27-bn): Part B/Q10/Q11 আগে leak বাদ;
  // Q-label/marks/board bracket বাদ; topic/hints body হুবহু।
  if (ch.contains('composition')) {
    String t = s;
    final RegExpMatch? anchor =
        RegExp(r'write\s+a\s+(?:short\s+)?composition\b', caseSensitive: false)
            .firstMatch(t);
    if (anchor != null && anchor.start > 0) t = t.substring(anchor.start);
    t = t
        .replaceAll(
            RegExp(r'^\s*(?:q\.?\s*)?\d{1,2}\s*[.)·:-]\s*',
                caseSensitive: false),
            '')
        .replaceAll(
            RegExp(r'^\s*marks?\s*:?\s*\d{1,2}\s*[-–—:]?\s*',
                caseSensitive: false),
            '')
        .replaceAll(
            RegExp(
                r'\s*[\[(][^\])]{0,60}?(?:board|বোর্ড|school|model)[^\])]{0,60}?[\])]\s*$',
                caseSensitive: false),
            '')
        .replaceAll(RegExp(r'\s*[\[(]\s*\d{1,2}\s*[\])]\s*$'), '')
        .replaceAllMapped(RegExp(r'([.!?])\s*(?:marks?\s*:?\s*)?\d{1,2}\s*$'),
            (Match m) => m.group(1)!)
        .trim();
    return t;
  }
  // Paragraph sub-questions বাদ — শুধু SSC/Class 6-8।
  // HSC Q7 board-এ (a)-(e) sub-question থাকেই
  // (All Board 2026, akter 2026-12-27-bs), বাদ নয়।
  if (classNo == 11 &&
      (ch.contains('paragraph') || low.contains('write a paragraph'))) {
    return s
        .replaceFirst(
            RegExp(r'^\s*(?:q\.?\s*)?\d{1,2}\s*[.)]\s*', caseSensitive: false),
            '')
        .trim();
  }
  if (ch.contains('paragraph') || low.contains('write a paragraph')) {
    // Q10 Paragraph (2026-12-27-bl): dirty stem থেকেও শুধু
    // title-only canonical — source নম্বর/Q10 label/marks/
    // board/Part B prefix আর Q11/Q12 leak বাদ, title-এর
    // ভেতরের সংখ্যা (1971) অক্ষত।
    final RegExpMatch? anchor = RegExp(
            r'write\s+a\s+paragraph\s+(?:on|about)\s+(\x27[^\x27\n]+\x27|\x22[^\x22\n]+\x22|[^\n:.]+)',
            caseSensitive: false)
        .firstMatch(s);
    if (anchor != null &&
        !RegExp(r'(?:answering|answers?)\b[^:\n]*questions?',
                caseSensitive: false)
            .hasMatch(s.substring(0, anchor.start))) {
      String topic = anchor.group(1)!.trim();
      topic = topic
          .replaceAll(
              RegExp(r'\s*[\[(][^\])]*?(?:board|বোর্ড)[^\])]*?[\])]\s*$',
                  caseSensitive: false),
              '')
          .replaceAll(RegExp(r'\s+(?:marks?\s*:?\s*)?\d{1,2}\s*$'), '')
          .replaceAll(RegExp(r'[.\s]+$'), '')
          .trim();
      topic = topic
          .split(RegExp(
              r'\s+(?:based on|on the basis of|by answering|by answers|in the light of|with the help of)\b',
              caseSensitive: false))
          .first
          .trim();
      if (topic.isNotEmpty) {
        // Board lead sentence (akter, 2026-12-27-br):
        // 'Load-Shedding has become a part of our life.
        // Write a paragraph on "Load Shedding".' — lead
        // ছোট বাক্য হলে থাকে, instruction/answering নয়।
        String lead = s.substring(0, anchor.start).trim();
        lead = lead
            .replaceFirst(
                RegExp(r'^\s*(?:q\.?\s*)?\d{1,2}\s*[.)·:-]\s*',
                    caseSensitive: false),
                '')
            .replaceAll(RegExp(r'\s*[\[(]\s*\d{1,2}\s*[\])]\s*$'), '')
            .trim();
        final bool leadOk = lead.isNotEmpty &&
            lead.length <= 160 &&
            lead.endsWith('.') &&
            !RegExp(r'answering|following questions|part\s*[ab]\b|paragraph writing',
                    caseSensitive: false)
                .hasMatch(lead);
        return leadOk
            ? '$lead Write a paragraph on $topic.'
            : 'Write a paragraph on $topic.';
      }
    }
    // 'Answer the following questions to write a paragraph
    // on X' / 'By answering …, write a paragraph on X' —
    // শুধু main প্রশ্নটাই থাকবে, topic হুবহু।
    final RegExpMatch? writeAfter = RegExp(
            r'(?:answering|answers?)\b[^:\n]*?\bquestions?\b[^:\n]*?\bwrite\s+a\s+paragraph\s+(?:on|about)\s+([^:\n]+)',
            caseSensitive: false)
        .firstMatch(s);
    if (writeAfter != null && !low.startsWith('write a paragraph')) {
      final String topic = writeAfter
          .group(1)!
          .split(RegExp(r'\.\s+\(?[a-j]\)\s'))
          .first
          .trim()
          .replaceAll(RegExp(r'[.\s]+$'), '');
      if (topic.isNotEmpty) return 'Write a paragraph on $topic.';
    }
    final RegExpMatch? m = RegExp(
            r'\s*(?:by\s+|based\s+on\s+|on\s+the\s+basis\s+of\s+|in\s+the\s+light\s+of\s+|with\s+the\s+help\s+of\s+)?(?:the\s+|your\s+)?(?:answers?\s+to|answering|answers|answer|include[^.]*?answers?\s+(?:of|to))\s+the\s+(?:following\s+)+questions?[^:]*[:.]?|\s*you should include[^.]*following questions?[^.]*\.?',
            caseSensitive: false)
        .firstMatch(s);
    if (m != null && m.start > 0) {
      s = s.substring(0, m.start).trim();
      if (!s.endsWith('.') && !s.endsWith('?')) s = '$s.';
      return s;
    }
    // 'Write a paragraph on X.'-এর পরে a/b/c প্রশ্ন তালিকা।
    final List<String> lines = s.split('\n');
    if (lines.length > 1 &&
        RegExp(r'^write a paragraph', caseSensitive: false)
            .hasMatch(lines.first.trim())) {
      final bool restAreQuestions = lines.skip(1).every((String l) =>
          l.trim().isEmpty ||
          RegExp(r'^\s*(?:\(?[a-j]\)|[a-j][.)])\s+').hasMatch(l) ||
          l.trim().endsWith('?'));
      if (restAreQuestions) return lines.first.trim();
    }
    return s;
  }
  // Rearranging (Q7, akter 2026-12-27-ax): Matching-এর
  // মতোই instruction-এর আগে/পরে বসা source নম্বর, marks
  // (1×8=8 / [8]) আর board+year stem-এ থাকবে না — marks
  // শুধু heading-এ একবার, board+year ডানদিকে একবার
  // (card/paper নিজে বসায়)। (a)–(j) প্রতিটা আলাদা লাইনে।
  if ((ch.contains('rearrang') ||
          low.contains('rearrange the following') ||
          low.contains('re-arrange the following') ||
          low.contains('put the following parts') ||
          low.contains('sentences are jumbled')) &&
      !low.contains('following words')) {
    // পরের section leak বাদ: Part B/Writing/Paragraph/Q10+
    s = s
        .split(RegExp(
            r'\n\s*(?:part\s*b\b|writing test|write a paragraph|q\.?\s*1[01]\b|completing story|dialogue\b)',
            caseSensitive: false))
        .first
        .trim();
    // প্রথম item (a)/(i)/a. থেকে intro আলাদা — শুধু
    // intro পরিষ্কার হয়, item বাক্যে হাত নয়।
    final RegExpMatch? firstItem =
        RegExp(r'(?:^|\s)(\((?:a|i)\)|a[.)])\s', caseSensitive: false)
            .firstMatch(s);
    String intro =
        (firstItem == null ? s : s.substring(0, firstItem.start)).trim();
    String items = firstItem == null ? '' : s.substring(firstItem.start).trim();
    intro = intro
        .replaceFirst(
            RegExp(
                r'^\s*q\.?\s*\d+\s*[·\-–—:]?\s*re-?arrang\w*\s*(?:\[\d+\])?\s*[-–—:.\n]*',
                caseSensitive: false),
            '')
        .replaceFirst(
            RegExp(
                r'^\s*(?:marks?\s*:?\s*)?\(?\d{1,2}\)?\s*[.)\-–—:]?\s+(?=(?:re-?arrange|put|the following)\b)',
                caseSensitive: false),
            '')
        .replaceAll(
            RegExp(
                r'\s*[\[(]\s*[^\])]{0,32}?(?:বো\.?|বোর্ড|Board)\s*[-,·]?\s*[\x27\u2019]?\s*[০-৯0-9]{2,4}\s*[\])]',
                caseSensitive: false),
            '')
        .replaceAll(
            RegExp(
                r'\s*[-–—,]?\s*[A-Za-z\u0980-\u09FF.]+\s+(?:Board|বোর্ড|বো\.?)\s*[-,·]?\s*[\x27\u2019]?\s*[০-৯0-9]{2,4}\b',
                caseSensitive: false),
            '')
        .replaceAll(
            RegExp(
                r'\s*\(?\s*(?:marks?\s*:?\s*)?[0-9Il|]+(?:\.\d+)?\s*[x×]\s*\d+\s*(?:=\s*\d+)?\s*\)?',
                caseSensitive: false),
            '')
        .replaceAll(RegExp(r'\s*[\[(]\s*\d+\s*[\])]\s*$'), '')
        .replaceAllMapped(
            RegExp(r'([.!?:])\s*\d+\s*$'), (Match m) => m.group(1)!)
        .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
        .trim();
    // (a)–(j)/(A)–(J)/roman (i)–(x) প্রতিটা আলাদা লাইনে —
    // space না থাকলেও ('…family.(b) He…')।
    items = items.replaceAllMapped(
        RegExp(
            r'([^\n])\s*(?=\((?:[a-lA-L]|x|ix|viii|vii|vi|iv|v|iii|ii|i)\)\s)'),
        (Match m) => '${m.group(1)}\n');
    // 'a. … b. …' / 'a) … b) …' রূপ।
    items = items.replaceAllMapped(RegExp(r'([^\n])\s+(?=[b-l][.)]\s+[A-Z])'),
        (Match m) => '${m.group(1)}\n');
    return <String>[if (intro.isNotEmpty) intro, if (items.isNotEmpty) items]
        .join('\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }
  // OCR item label মেরামত (Tag Question ইত্যাদি): লাইনের
  // শুরুতে (a) (b) তারপর (6) (@) (©) এলে sequence ধরে
  // (c) (d) (e) — শুধু অক্ষর নয় এমন label বদলায়, আসল
  // অক্ষর label কখনো বদলায় না। Matching/Substitution
  // column label-এ হাত নয়।
  if (!ch.contains('matching') && !ch.contains('substitution')) {
    final List<String> lines = s.split('\n');
    final RegExp labelRe =
        RegExp(r'^\s*[+{\[]?\s*\(([^)]{1,3})\)\s*[,;]?\s*_?\s*');
    final List<int> labelLines = <int>[
      for (int i = 0; i < lines.length; i++)
        if (labelRe.hasMatch(lines[i])) i,
    ];
    if (labelLines.length >= 3) {
      final String first =
          labelRe.firstMatch(lines[labelLines.first])!.group(1)!;
      if (first == 'a') {
        int expected = 0;
        for (final int i in labelLines) {
          final RegExpMatch m = labelRe.firstMatch(lines[i])!;
          final String token = m.group(1)!;
          final String want = String.fromCharCode(97 + expected);
          if (token == want) {
            expected++;
          } else if (!RegExp(r'^[a-z]$').hasMatch(token)) {
            lines[i] = lines[i].replaceFirst(labelRe, '($want) ');
            expected++;
          } else {
            // আসল অক্ষর কিন্তু sequence-এর বাইরে: ছোঁয়া নয়,
            // পরের প্রত্যাশা ওই অক্ষরের পর থেকে।
            expected = token.codeUnitAt(0) - 96;
          }
          if (expected > 25) break;
        }
        s = lines.join('\n');
      }
    }
  }
  return s;
}

/// Topic tap-এ কোন chapter filter খুলবে: taxonomy/cache-এ
/// জানা আসল chapter নাম থাকলে সেটাই (server chapter filter
/// prefix মেলায় — 'Preposition' দিয়ে 'Question No 2: …
/// Prepositions' আসে না), না থাকলে topic-এর নিজের নাম।
/// শুধু জানা তালিকা scan হয়, প্রশ্ন load হয় না।
/// SSC/HSC English-এ Practice/প্রশ্ন বানানোর chapter
/// filter-এ শুধু new-pattern Q-slot-গুলো, pattern order-এ
/// (akter, 2026-12-26: old pattern নয়)। অন্য class/subject-এ
/// ফাঁকা — আগের পুরো chapter তালিকাই চলবে। পরিচালনা/edit
/// এই helper ব্যবহার করে না, সেখানে সব chapter থাকে।
List<String> englishPatternChapters(
    int classNo, String subject, List<String> availableChapters) {
  final int c = normalizeClassNo(classNo);
  if (!const <int>[6, 7, 8, 9, 11].contains(c)) return const <String>[];
  if (!isEnglishFirstPaperName(c, subject) &&
      !isEnglishSecondPaperName(c, subject)) {
    return const <String>[];
  }
  final List<String> out = <String>[];
  for (final EnglishSection section in englishSectionsFor(c, subject)) {
    for (final EnglishTopic topic in section.topics) {
      final String ch = resolveEnglishTopicChapter(topic, availableChapters);
      if (!out.contains(ch)) out.add(ch);
    }
  }
  return out;
}

String resolveEnglishTopicChapter(
    EnglishTopic topic, List<String> availableChapters) {
  final String want = topic.chapterFilter.trim();
  String? exact;
  String? prefix;
  for (final String ch in availableChapters) {
    if (ch.trim().toLowerCase() == want.toLowerCase()) {
      exact = ch;
      continue;
    }
    // আসল লম্বা DB নাম ('Rearranging Sentences') exact
    // synthetic নামের ('Rearranging') পরেও থাকতে পারে —
    // break না করে পুরো তালিকা দেখা হয়।
    // Singular decoy ('Changing Sentence') prefix নয় (cd):
    // server regex boundary চায়, plural stored chapter
    // মিলত না বলে Practice blank হতো। Prefix শুধু
    // boundary-সহ শুরুতে মিললে।
    if (prefix == null &&
        chapterMatches(ch, want) &&
        (ch.trim().toLowerCase().startsWith(want.toLowerCase()) ||
            want.toLowerCase().startsWith(ch.trim().toLowerCase()))) {
      final String cl = ch.trim().toLowerCase();
      final String wl = want.toLowerCase();
      final bool boundaryOk = cl == wl ||
          (cl.length > wl.length && ': -–—।('.contains(cl[wl.length])) ||
          (wl.length > cl.length && ': -–—।('.contains(wl[cl.length]));
      if (boundaryOk) prefix = ch;
    }
  }
  // তালিকায় section-এর নিজের নামও থাকে (filter-এ option
  // দেখানোর জন্য) — কিন্তু DB-তে আসল লম্বা নাম থাকলে
  // ('Rearranging Sentences', 'Poems (Q.8)') সেটাই আগে,
  // নাহলে synthetic exact নাম server filter-এ মিলবে না।
  // Q-marker-ওয়ালা আসল stored নাম ('Letter/Application/
  // Email (Q7)') exact থাকলে সেটাই — prefix-এর ছোট/লম্বা
  // অন্য chapter exact-কে হারাবে না।
  if (exact != null && RegExp(r'\(Q\d+\)$').hasMatch(want)) {
    return exact;
  }
  if (prefix != null && prefix.trim().toLowerCase() != want.toLowerCase()) {
    return prefix;
  }
  // exact synthetic নাম থাকলেও alias stored নাম আগে
  // (C6 'Gap Filling with Clues (Q1)', bx) — নিচে alias
  // খোঁজা হয়, exact শেষ fallback।
  // Alias: import-এ chapter নাম ভিন্ন আকারে থাকলেও section
  // item-এ প্রশ্ন আসবে (akter ২০২৬-১২-২৫: 'Poems (Q.8)',
  // 'Stories (Q.9)', 'Matching (Q.6)' জাতীয় নাম)। চিহ্ন/space
  // বাদ দিয়ে মেলানো হয়, যাতে Q.8 = Q8 = q 8 একই হয়।
  String norm(String x) =>
      x.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\u0980-\u09ff]'), '');
  // Word-boundary alias: 'verb' যেন 'adverb'-এ, 'letter'
  // যেন 'newsletter'-এ, 'poem' যেন অন্য শব্দের ভেতরে না
  // মেলে — substring মিলে ভুল chapter খুলত। Q.8/Q8/q 8
  // একই ধরতে flat রূপে 'q 8' -> 'q8' করা হয়।
  String flat(String x) => x
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9\u0980-\u09ff]+'), ' ')
      .trim()
      .replaceAllMapped(RegExp(r'\bq (\d+)\b'), (Match m) => 'q${m.group(1)}');
  bool phraseHit(String chapterFlat, String phrase) {
    final String ph = flat(phrase);
    if (ph.length < 2) return false;
    return ' $chapterFlat '.contains(' $ph ') ||
        ' $chapterFlat '.contains(' ${ph}s ');
  }

  final String wantNorm = norm(want);
  final List<String> aliases = <String>[
    want,
    ...topic.keywords,
    if (wantNorm.contains('matching')) 'matching',
    if (wantNorm.contains('rearrang')) ...<String>[
      'rearranging',
      're arranging',
      'rearrange'
    ],
    if ((wantNorm.contains('cloze') || wantNorm.contains('fillintheblanks')) &&
        wantNorm.contains('without')) ...<String>[
      'cloze without',
      'gap filling without',
      'without clues'
    ],
    if ((wantNorm.contains('cloze') || wantNorm.contains('fillintheblanks')) &&
        !wantNorm.contains('without')) ...<String>[
      'cloze with',
      'gap filling with',
      'with clues'
    ],
    if (wantNorm.contains('poem')) ...<String>['poems', 'poem'],
    if (wantNorm == 'stories') ...<String>['stories', 'q9'],
    if (wantNorm.contains('dialogue')) 'dialogue',
    if (wantNorm.contains('stories')) ...<String>['stories', 'story questions'],
    if (wantNorm.contains('completing') &&
        wantNorm.contains('story')) ...<String>[
      'completing a story',
      'completing story'
    ],
  ];
  String? aliasHit;
  for (final String ch in availableChapters) {
    final String chNorm = norm(ch);
    final String chFlat = flat(ch);
    // Cloze with/without আলাদা রাখা: without-এর chapter
    // with-এর item-এ আসবে না, উল্টোটাও নয়।
    if (wantNorm.contains('cloze')) {
      final bool wantWithout = wantNorm.contains('without');
      if (chNorm.contains('without') != wantWithout &&
          chNorm.contains('cloze')) {
        continue;
      }
    }
    if (aliases.any((String a) => phraseHit(chFlat, a))) {
      int score(String x) {
        if (flat(x) == flat(want)) return 3;
        if (phraseHit(flat(x), want)) return 2;
        return 1;
      }

      if (aliasHit == null ||
          score(ch) > score(aliasHit) ||
          (score(ch) == score(aliasHit) && ch.length < aliasHit.length)) {
        aliasHit = ch;
      }
    }
  }
  if (aliasHit != null && aliasHit.trim().toLowerCase() != want.toLowerCase()) {
    return aliasHit;
  }
  if (exact != null) return exact;
  if (prefix != null) return prefix;
  if (aliasHit != null) return aliasHit;
  final List<String> kws = <String>[
    ...topic.keywords,
    want.toLowerCase(),
  ].where((String k) => k.trim().length >= 4).toList();
  String? best;
  int bestScore = 0;
  for (final String ch in availableChapters) {
    final String low = ch.toLowerCase();
    int score = 0;
    for (final String kw in kws) {
      final String k = kw.trim().toLowerCase();
      // Word-boundary: keyword অন্য শব্দের ভেতরে মিললে নয়।
      if (RegExp('(^|[^a-z])${RegExp.escape(k)}s?([^a-z]|\$)').hasMatch(low)) {
        score += k.length;
      }
    }
    if (score > bestScore ||
        (score == bestScore &&
            score > 0 &&
            best != null &&
            ch.length < best.length)) {
      best = ch;
      bestScore = score;
    }
  }
  return best ?? want;
}

/// Passage pack load fail-এর সৎ কারণ + ছোট code (akter
/// ২০২৬-১২-২৫ screenshot: সব fail-এ একই "not uploaded /
/// no internet" — কোনটা সত্য বোঝা যেত না)। ফেরত:
/// (code, বাংলা বার্তা, English বার্তা)।
(String, String, String) passagePackErrorInfo(Object error) {
  final String msg = error.toString();
  final String low = msg.toLowerCase();
  if (msg.contains('DL-HTTP-404') ||
      msg.contains('pack download 404') ||
      low.contains('not found')) {
    return (
      'P404',
      'Passage pack এখনো server-এ ওঠেনি (P404) — পরিচালনা → File storage-এ Merge OFF দিয়ে passage JSON upload করলেই আসবে।',
      'Passage pack is not on the server yet (P404) — upload the passage JSON in Management → File storage with Merge OFF.'
    );
  }
  if (msg.contains('DL-NET') ||
      low.contains('socket') ||
      low.contains('timeout') ||
      low.contains('network') ||
      low.contains('connection')) {
    return (
      'PNET',
      'ইন্টারনেটে passage download হয়নি (PNET) — net দেখে আবার চেষ্টা করো।',
      'Passages could not download (PNET) — check internet and retry.'
    );
  }
  if (msg.contains('DL-EMPTY') ||
      msg.contains('DL-VERIFY') ||
      low.contains('empty')) {
    return (
      'PEMPTY',
      'Passage pack ফাঁকা/ভাঙা এসেছে (PEMPTY) — ঠিক JSON আবার upload করতে হবে।',
      'The passage pack arrived empty/broken (PEMPTY) — the JSON needs re-uploading.'
    );
  }
  if (msg.contains('DL-PARSE') || error is FormatException) {
    return (
      'PPARSE',
      'Passage pack পড়া যায়নি (PPARSE) — Retry চাপলে নতুন করে download হবে।',
      'The passage pack could not be read (PPARSE) — tap Retry to download it again.'
    );
  }
  if (msg.contains('DL-SAVE') || low.contains('cache save')) {
    return (
      'PSAVE',
      'Passage ফোনে সেভ হয়নি (PSAVE) — জায়গা দেখে Retry করো।',
      'Passages could not be saved on the phone (PSAVE) — check space and retry.'
    );
  }
  if (msg.contains('DL-TRUNCATED')) {
    return (
      'PTRUNC',
      'Passage অর্ধেক এসে থেমেছে (PTRUNC) — net দেখে Retry করো, পুরোটা আবার নামবে।',
      'The passage download stopped halfway (PTRUNC) — check internet and retry.'
    );
  }
  if (msg.contains('DL-PLATFORM')) {
    return (
      'PPLAT',
      'ফোনের storage পড়া যায়নি (PPLAT) — Retry করো; বারবার হলে code-টা জানাও।',
      'Phone storage could not be read (PPLAT) — retry; if it repeats, report the code.'
    );
  }
  if (msg.contains('DL-FAILED') || msg.trim() == 'Bad state:') {
    return (
      'PFAIL',
      'Passage download শেষ হয়নি (PFAIL) — Retry করো।',
      'The passage download did not finish (PFAIL) — retry.'
    );
  }
  if (msg.contains('DL-HTTP-')) {
    final String code =
        'P${msg.substring(msg.indexOf('DL-HTTP-') + 8).split(RegExp(r'[^0-9]')).first}';
    return (
      code,
      'Server passage দিল না ($code) — একটু পরে আবার চেষ্টা করো।',
      'The server refused the passage pack ($code) — try again shortly.'
    );
  }
  // Generic হলেও আসল detail code-এ থাকবে, যাতে screenshot
  // দেখেই কারণ বোঝা যায় (শুধু PERR নয়)।
  final String detail = msg.replaceAll(RegExp(r'[^A-Za-z0-9:_./-]'), '').trim();
  final String suffix = detail.isEmpty
      ? ''
      : '-${detail.length > 40 ? detail.substring(0, 40) : detail}';
  return (
    'PERR$suffix',
    'Passage load হয়নি (PERR$suffix) — আবার চেষ্টা করো; বারবার হলে code-টা জানাও।',
    'Passages did not load (PERR$suffix) — retry; if it repeats, report the code.'
  );
}

/// নবম ও দশম শ্রেণির গণিত বইয়ের আসল অধ্যায় (১৭টি)।
const List<String> mathChapters910 = <String>[
  'অধ্যায় ১: বাস্তব সংখ্যা',
  'অধ্যায় ২: সেট ও ফাংশন',
  'অধ্যায় ৩: বীজগাণিতিক রাশি',
  'অধ্যায় ৪: সূচক ও লগারিদম',
  'অধ্যায় ৫: এক চলকবিশিষ্ট সমীকরণ',
  'অধ্যায় ৬: রেখা, কোণ ও ত্রিভুজ',
  'অধ্যায় ৭: ব্যাবহারিক জ্যামিতি',
  'অধ্যায় ৮: বৃত্ত',
  'অধ্যায় ৯: ত্রিকোণমিতিক অনুপাত',
  'অধ্যায় ১০: দূরত্ব ও উচ্চতা',
  'অধ্যায় ১১: বীজগাণিতিক অনুপাত ও সমানুপাত',
  'অধ্যায় ১২: দুই চলকবিশিষ্ট সরল সহসমীকরণ',
  'অধ্যায় ১৩: সসীম ধারা',
  'অধ্যায় ১৪: অনুপাত, সদৃশতা ও প্রতিসমতা',
  'অধ্যায় ১৫: ক্ষেত্রফল সম্পর্কিত উপপাদ্য ও সম্পাদ্য',
  'অধ্যায় ১৬: পরিমিতি',
  'অধ্যায় ১৭: পরিসংখ্যান',
];

/// নতুন বই যোগ হলে এখানে অধ্যায়ের তালিকা বসালেই হবে
/// (যেমন উচ্চতর গণিত ৯-১০, বাংলা ১ম পত্র) — বাকি সব নিজে নিজে চলবে।
/// উচ্চতর গণিত নবম ও দশম শ্রেণির বইয়ের আসল অধ্যায় (১৪টি)।
const List<String> higherMathChapters910 = <String>[
  'অধ্যায় ১: সেট ও ফাংশন',
  'অধ্যায় ২: বীজগাণিতিক রাশি',
  'অধ্যায় ৩: জ্যামিতি',
  'অধ্যায় ৪: জ্যামিতিক অঙ্কন',
  'অধ্যায় ৫: সমীকরণ',
  'অধ্যায় ৬: অসমতা',
  'অধ্যায় ৭: অসীম ধারা',
  'অধ্যায় ৮: ত্রিকোণমিতি',
  'অধ্যায় ৯: সূচকীয় ও লগারিদমীয় ফাংশন',
  'অধ্যায় ১০: দ্বিপদী বিস্তৃতি',
  'অধ্যায় ১১: স্থানাঙ্ক জ্যামিতি',
  'অধ্যায় ১২: সমতলীয় ভেক্টর',
  'অধ্যায় ১৩: ঘন জ্যামিতি',
  'অধ্যায় ১৪: সম্ভাবনা',
];

/// বাংলা ১ম পত্রের সহপাঠ অংশ।
const List<String> banglaSahopathChapters910 = <String>[
  'সহপাঠ: ১৯৭১ (উপন্যাস)',
  'সহপাঠ: বহিপীর (নাটক)',
];

/// বাংলা ১ম পত্রের সাহিত্য অংশ: গদ্য ২৫ + পদ্য ২৮ = ৫৩ পাঠ (নবম-দশম)।
const List<String> banglaSahityaChapters910 = <String>[
  'সাহিত্য (গদ্য): প্রত্যুপকার — ঈশ্বরচন্দ্র বিদ্যাসাগর',
  'সাহিত্য (গদ্য): ফুলের বিবাহ — বঙ্কিমচন্দ্র চট্টোপাধ্যায়',
  'সাহিত্য (গদ্য): সুভা — রবীন্দ্রনাথ ঠাকুর',
  'সাহিত্য (গদ্য): লাইব্রেরি — রবীন্দ্রনাথ ঠাকুর',
  'সাহিত্য (গদ্য): বই পড়া — প্রমথ চৌধুরী',
  'সাহিত্য (গদ্য): অভাগীর স্বর্গ — শরৎচন্দ্র চট্টোপাধ্যায়',
  'সাহিত্য (গদ্য): নিরীহ বাঙালি — রোকেয়া সাখাওয়াত হোসেন',
  'সাহিত্য (গদ্য): পল্লিসাহিত্য — মুহম্মদ শহীদুল্লাহ',
  'সাহিত্য (গদ্য): উদ্যম ও পরিশ্রম — মোহাম্মদ লুৎফর রহমান',
  'সাহিত্য (গদ্য): জীবনে শিল্পের স্থান — এস ওয়াজেদ আলি',
  'সাহিত্য (গদ্য): আম-আঁটির ভেঁপু — বিভূতিভূষণ বন্দ্যোপাধ্যায়',
  'সাহিত্য (গদ্য): মানুষ মুহম্মদ (স.) — মোহাম্মদ ওয়াজেদ আলী',
  'সাহিত্য (গদ্য): উপেক্ষিত শক্তির উদ্বোধন — কাজী নজরুল ইসলাম',
  'সাহিত্য (গদ্য): নিমগাছ — বনফুল',
  'সাহিত্য (গদ্য): শিক্ষা ও মনুষ্যত্ব — মোতাহের হোসেন চৌধুরী',
  'সাহিত্য (গদ্য): প্রবাস বন্ধু — সৈয়দ মুজতবা আলী',
  'সাহিত্য (গদ্য): মমতাদি — মানিক বন্দ্যোপাধ্যায়',
  'সাহিত্য (গদ্য): বনমানুষ — আবু ইসহাক',
  'সাহিত্য (গদ্য): একাত্তরের দিনগুলি — জাহানারা ইমাম',
  'সাহিত্য (গদ্য): স্বাধীনতা আমার স্বাধীনতা — মমতাজউদ্দীন আহমদ',
  'সাহিত্য (গদ্য): একুশের গল্প — জহির রায়হান',
  'সাহিত্য (গদ্য): আমাদের সংস্কৃতি — আনিসুজ্জামান',
  'সাহিত্য (গদ্য): সাহিত্যের রূপ ও রীতি — হায়াৎ মামুদ',
  'সাহিত্য (গদ্য): বাঙলা শব্দ — হুমায়ুন আজাদ',
  'সাহিত্য (গদ্য): আমাদের নতুন গৌরবগাথা — সংকলিত',
  'সাহিত্য (পদ্য): বন্দনা — শাহ মুহম্মদ সগীর',
  'সাহিত্য (পদ্য): হামদ — আলাওল',
  'সাহিত্য (পদ্য): বঙ্গবাণী — আবদুল হাকিম',
  'সাহিত্য (পদ্য): কপোতাক্ষ নদ — মাইকেল মধুসূদন দত্ত',
  'সাহিত্য (পদ্য): জীবন-সঙ্গীত — হেমচন্দ্র বন্দ্যোপাধ্যায়',
  'সাহিত্য (পদ্য): প্রাণ — রবীন্দ্রনাথ ঠাকুর',
  'সাহিত্য (পদ্য): জুতা-আবিষ্কার — রবীন্দ্রনাথ ঠাকুর',
  'সাহিত্য (পদ্য): অন্ধবধূ — যতীন্দ্রমোহন বাগচী',
  'সাহিত্য (পদ্য): ঝরনার গান — সত্যেন্দ্রনাথ দত্ত',
  'সাহিত্য (পদ্য): ছায়াবাজি — সুকুমার রায়',
  'সাহিত্য (পদ্য): জীবন বিনিময় — গোলাম মোস্তফা',
  'সাহিত্য (পদ্য): মানুষ — কাজী নজরুল ইসলাম',
  'সাহিত্য (পদ্য): উমর ফারুক — কাজী নজরুল ইসলাম',
  'সাহিত্য (পদ্য): সেইদিন এই মাঠ — জীবনানন্দ দাশ',
  'সাহিত্য (পদ্য): যাব আমি তোমার দেশে — জসীমউদ্দীন',
  'সাহিত্য (পদ্য): একটি কাফি — বিষ্ণু দে',
  'সাহিত্য (পদ্য): আমার দেশ — সুফিয়া কামাল',
  'সাহিত্য (পদ্য): আমি কোনো আগন্তুক নই — আহসান হাবীব',
  'সাহিত্য (পদ্য): বৃষ্টি — ফররুখ আহমদ',
  'সাহিত্য (পদ্য): মে-দিনের কবিতা — সুভাষ মুখোপাধ্যায়',
  'সাহিত্য (পদ্য): আশা — সিকান্দার আবু জাফর',
  'সাহিত্য (পদ্য): পোস্টার — আবুল হোসেন',
  'সাহিত্য (পদ্য): রানার — সুকান্ত ভট্টাচার্য',
  'সাহিত্য (পদ্য): তোমাকে পাওয়ার জন্যে, হে স্বাধীনতা — শামসুর রাহমান',
  'সাহিত্য (পদ্য): অবাক সূর্যোদয় — হাসান হাফিজুর রহমান',
  'সাহিত্য (পদ্য): বোশেখ — আল মাহমুদ',
  'সাহিত্য (পদ্য): চুনিয়া আমার আর্কেডিয়া — রফিক আজাদ',
  'সাহিত্য (পদ্য): মিছিল — রুদ্র মুহম্মদ শহিদুল্লাহ',
];

/// বাংলা ১ম পত্রের সব অধ্যায়: সাহিত্য (গদ্য-পদ্য) + সহপাঠ।
const List<String> banglaChapters910 = <String>[
  ...banglaSahityaChapters910,
  ...banglaSahopathChapters910,
];

/// উচ্চতর গণিত ১ম পত্র (একাদশ-দ্বাদশ, অক্ষরপত্র) অধ্যায় + পরিশিষ্ট।
const List<String> hmInter1Chapters = <String>[
  'অধ্যায় ১: ম্যাট্রিক্স ও নির্ণায়ক',
  'অধ্যায় ২: ভেক্টর',
  'অধ্যায় ৩: সরলরেখা',
  'অধ্যায় ৪: বৃত্ত',
  'অধ্যায় ৫: বিন্যাস ও সমাবেশ',
  'অধ্যায় ৬: ত্রিকোণমিতিক অনুপাত',
  'অধ্যায় ৭: সংযুক্ত কোণের ত্রিকোণমিতিক অনুপাত',
  'অধ্যায় ৮: ফাংশন ও ফাংশনের লেখচিত্র',
  'অধ্যায় ৯: অন্তরীকরণ',
  'অধ্যায় ১০: যোগজীকরণ',
  'পরিশিষ্ট: সমন্বিত অধ্যায়ের প্রশ্ন',
  'পরিশিষ্ট: মজার অঙ্ক',
  'পরিশিষ্ট: ভর্তি পরীক্ষার প্রশ্নপত্র',
  'পরিশিষ্ট: আলিম পরীক্ষার প্রশ্নপত্র',
  'পরিশিষ্ট: এইচএসসি পরীক্ষার প্রশ্নপত্র',
];

/// উচ্চতর গণিত ২য় পত্র (একাদশ-দ্বাদশ, অক্ষরপত্র) অধ্যায় + পরিশিষ্ট।
const List<String> hmInter2Chapters = <String>[
  'অধ্যায় ১: বাস্তব সংখ্যা ও অসমতা',
  'অধ্যায় ২: যোগাশ্রয়ী প্রোগ্রাম',
  'অধ্যায় ৩: জটিল সংখ্যা',
  'অধ্যায় ৪: বহুপদী ও বহুপদী সমীকরণ',
  'অধ্যায় ৫: দ্বিপদী বিস্তৃতি',
  'অধ্যায় ৬: কণিক',
  'অধ্যায় ৭: বিপরীত ত্রিকোণমিতিক ফাংশন ও ত্রিকোণমিতিক সমীকরণ',
  'অধ্যায় ৮: স্থিতিবিদ্যা',
  'অধ্যায় ৯: সমতলে বস্তুকণার গতি',
  'অধ্যায় ১০: বিস্তার পরিমাপ ও সম্ভাবনা',
  'পরিশিষ্ট: সমন্বিত অধ্যায়ের প্রশ্ন',
  'পরিশিষ্ট: ভর্তি পরীক্ষার প্রশ্নপত্র',
  'পরিশিষ্ট: আলিম পরীক্ষার প্রশ্নপত্র',
  'পরিশিষ্ট: এইচএসসি পরীক্ষার প্রশ্নপত্র',
];

/// তথ্য ও যোগাযোগ প্রযুক্তি (একাদশ-দ্বাদশ, মাহবুবুর রহমান) অধ্যায় + পরিশিষ্ট।
const List<String> ictChapters = <String>[
  'অধ্যায় ১: তথ্য ও যোগাযোগ প্রযুক্তি: বিশ্ব ও বাংলাদেশ প্রেক্ষিত',
  'অধ্যায় ২: কমিউনিকেশন সিস্টেমস ও নেটওয়ার্কিং',
  'অধ্যায় ৩: সংখ্যা পদ্ধতি ও ডিজিটাল ডিভাইস',
  'অধ্যায় ৪: ওয়েব ডিজাইন পরিচিতি এবং HTML',
  'অধ্যায় ৫: প্রোগ্রামিং ভাষা',
  'অধ্যায় ৬: ডেটাবেজ ম্যানেজমেন্ট সিস্টেম',
  'পরিশিষ্ট: বোর্ড প্রশ্ন ২০২৫ ও মডেল প্রশ্ন ২০২৬',
];

/// বাংলা ভাষার ব্যাকরণ ও নির্মিতি (নবম-দশম) ৪৯ পরিচ্ছেদ।
const List<String> banglaByakoronChapters910 = <String>[
  'পরিচ্ছেদ ১: ভাষা ও বাংলা ভাষা',
  'পরিচ্ছেদ ২: বাংলা ব্যাকরণ',
  'পরিচ্ছেদ ৩: বাংলা ভাষার রীতি ও বিভাজন',
  'পরিচ্ছেদ ৪: বাগযন্ত্র',
  'পরিচ্ছেদ ৫: ধ্বনি ও বর্ণ',
  'পরিচ্ছেদ ৬: স্বরধ্বনি',
  'পরিচ্ছেদ ৭: ব্যঞ্জনধ্বনি',
  'পরিচ্ছেদ ৮: বর্ণের উচ্চারণ',
  'পরিচ্ছেদ ৯: শব্দ ও পদের গঠন',
  'পরিচ্ছেদ ১০: উপসর্গ দিয়ে শব্দ গঠন',
  'পরিচ্ছেদ ১১: প্রত্যয় দিয়ে শব্দ গঠন',
  'পরিচ্ছেদ ১২: সমাস প্রক্রিয়ায় শব্দ গঠন',
  'পরিচ্ছেদ ১৩: সন্ধি',
  'পরিচ্ছেদ ১৪: শব্দদ্বিত্ব',
  'পরিচ্ছেদ ১৫: নরবাচক ও নারীবাচক শব্দ',
  'পরিচ্ছেদ ১৬: সংখ্যাবাচক শব্দ',
  'পরিচ্ছেদ ১৭: শব্দের শ্রেণিবিভাগ',
  'পরিচ্ছেদ ১৮: বিশেষ্য',
  'পরিচ্ছেদ ১৯: সর্বনাম',
  'পরিচ্ছেদ ২০: বিশেষণ',
  'পরিচ্ছেদ ২১: ক্রিয়া',
  'পরিচ্ছেদ ২২: ক্রিয়াবিশেষণ',
  'পরিচ্ছেদ ২৩: অনুসর্গ',
  'পরিচ্ছেদ ২৪: যোজক',
  'পরিচ্ছেদ ২৫: আবেগ',
  'পরিচ্ছেদ ২৬: নির্দেশক',
  'পরিচ্ছেদ ২৭: বচন',
  'পরিচ্ছেদ ২৮: বিভক্তি',
  'পরিচ্ছেদ ২৯: ক্রিয়াবিভক্তি',
  'পরিচ্ছেদ ৩০: ক্রিয়ার কাল',
  'পরিচ্ছেদ ৩১: বাক্যের অংশ ও শ্রেণিবিভাগ',
  'পরিচ্ছেদ ৩২: বাক্যের বর্গ',
  'পরিচ্ছেদ ৩৩: উদ্দেশ্য ও বিধেয়',
  'পরিচ্ছেদ ৩৪: সরল, জটিল ও যৌগিক বাক্য',
  'পরিচ্ছেদ ৩৫: কারক',
  'পরিচ্ছেদ ৩৬: বাচ্য',
  'পরিচ্ছেদ ৩৭: উক্তি',
  'পরিচ্ছেদ ৩৮: যতিচিহ্ন',
  'পরিচ্ছেদ ৩৯: বাগর্থ',
  'পরিচ্ছেদ ৪০: বাগধারা',
  'পরিচ্ছেদ ৪১: প্রতিশব্দ',
  'পরিচ্ছেদ ৪২: বিপরীত শব্দ',
  'পরিচ্ছেদ ৪৩: শব্দজোড়',
  'পরিচ্ছেদ ৪৪: অনুচ্ছেদ',
  'পরিচ্ছেদ ৪৫: সারাংশ ও সারমর্ম',
  'পরিচ্ছেদ ৪৬: ভাব-সম্প্রসারণ',
  'পরিচ্ছেদ ৪৭: চিঠিপত্র',
  'পরিচ্ছেদ ৪৮: সংবাদ প্রতিবেদন',
  'পরিচ্ছেদ ৪৯: প্রবন্ধ',
];

/// পদার্থবিজ্ঞান (নবম-দশম) অধ্যায়।
const List<String> physicsChapters910 = <String>[
  'অধ্যায় ১: ভৌত রাশি এবং তাদের পরিমাপ',
  'অধ্যায় ২: গতি',
  'অধ্যায় ৩: বল',
  'অধ্যায় ৪: কাজ, ক্ষমতা ও শক্তি',
  'অধ্যায় ৫: পদার্থের অবস্থা ও চাপ',
  'অধ্যায় ৬: বস্তুর ওপর তাপের প্রভাব',
  'অধ্যায় ৭: তরঙ্গ ও শব্দ',
  'অধ্যায় ৮: আলোর প্রতিফলন',
  'অধ্যায় ৯: আলোর প্রতিসরণ',
  'অধ্যায় ১০: স্থির বিদ্যুৎ',
  'অধ্যায় ১১: চল বিদ্যুৎ',
  'অধ্যায় ১২: বিদ্যুতের চৌম্বক ক্রিয়া',
  'অধ্যায় ১৩: তেজস্ক্রিয়তা ও ইলেকট্রনিকস',
];

/// রসায়ন (নবম-দশম) অধ্যায়।
const List<String> chemistryChapters910 = <String>[
  'অধ্যায় ১: রসায়নের ধারণা',
  'অধ্যায় ২: পদার্থের অবস্থা',
  'অধ্যায় ৩: পদার্থের গঠন',
  'অধ্যায় ৪: পর্যায় সারণি',
  'অধ্যায় ৫: রাসায়নিক বন্ধন',
  'অধ্যায় ৬: মোলের ধারণা ও রাসায়নিক গণনা',
  'অধ্যায় ৭: রাসায়নিক বিক্রিয়া',
  'অধ্যায় ৮: রসায়ন ও শক্তি',
  'অধ্যায় ৯: এসিড-ক্ষারক সমতা',
  'অধ্যায় ১০: খনিজ সম্পদ: ধাতু-অধাতু',
  'অধ্যায় ১১: খনিজ সম্পদ: জীবাশ্ম',
  'অধ্যায় ১২: আমাদের জীবনে রসায়ন',
];

const Map<String, List<String>> subjectChapters = <String, List<String>>{
  'উচ্চতর গণিত ১ম পত্র|11': hmInter1Chapters,
  'উচ্চতর গণিত ২য় পত্র|11': hmInter2Chapters,
  'তথ্য ও যোগাযোগ প্রযুক্তি|11': ictChapters,
  'গণিত|9': mathChapters910,
  'উচ্চতর গণিত|9': higherMathChapters910,
  'বাংলা ১ম পত্র|9': banglaChapters910,
  'বাংলা ২য় পত্র|9': banglaByakoronChapters910,
  'পদার্থবিজ্ঞান|9': physicsChapters910,
  'রসায়ন|9': chemistryChapters910,
};

/// অধ্যায়ের তালিকা। বইয়ের আসল অধ্যায় থাকলে সেটা,
/// বাকি সব জায়গায় আপাতত সাধারণ নাম।
/// জানা অধ্যায়ের তালিকা; HSC-র তালিকা Admission-এও (আর উল্টোটা) মিলবে।
List<String>? knownChapters(String subject, int classNo) {
  final int c = normalizeClassNo(classNo);
  List<String>? lookup(String sub, int cls) =>
      subjectChapters['$sub|$cls'] ??
      (cls == 13 ? subjectChapters['$sub|11'] : null) ??
      (cls == 11 ? subjectChapters['$sub|13'] : null);
  final String t = canonicalSubject(subject).trim();
  final List<String>? direct = lookup(t, c);
  if (direct != null) return direct;
  // English Version নামে একই বইয়ের অধ্যায় (Chemistry 1st
  // Paper নয়, রসায়ন-এর তালিকা থাকলে সেটা; ICT/Higher
  // Mathematics-এর ক্ষেত্রে আসল তালিকা)।
  final String? bn = banglaSubjectForEnglishVersion(t);
  if (bn != null) {
    final List<String>? ev = lookup(bn, c);
    if (ev != null) return ev;
  }
  // কারিগরি -২ বিষয়: মূল বইয়ের অধ্যায় তালিকাই (গণিত-২ =
  // গণিত, পদার্থবিজ্ঞান-২ = পদার্থবিজ্ঞান…) — আগে ফাঁকা
  // এসে অধ্যায় filter-ই হারাত।
  if (isKarigariSubject(t)) {
    final String base = t.replaceAll(RegExp(r'[\s\-–—]*[১২12]$'), '').trim();
    final List<String>? kar = lookup(base, c) ?? lookup(base, 9);
    if (kar != null) return kar;
    if (base == 'বাংলা') return banglaChapters910;
  }
  return null;
}

List<String> chaptersFor(String subject, [int classNo = 0]) {
  final List<String>? known = knownChapters(subject, classNo);
  if (known != null) return sortChapterNames(known);
  // ef: জানা তালিকা না থাকলে বানানো 'অধ্যায় ১–১২' নয় (SSC
  // ICT-র আসল ৬ অধ্যায়েও ভুয়া ৭–১২ আসত)। আসল তালিকা
  // database taxonomy/facet থেকেই আসে (chaptersWithRemote /
  // author facet); এখানে ফাঁকা দিলে caller দুটোই নিরাপদ —
  // author filter-এ facet-এর আসল নাম, সূত্র Board MCQ-তে
  // নামটাই fallback। ভুয়া অধ্যায়ে filter করে ফাঁকা ফল নয়।
  return const <String>[];
}

/// ইংরেজি সংখ্যাকে বাংলা সংখ্যায় বদলায়। যেমন 9 -> ৯
String bnNum(int n) {
  const List<String> digits = <String>[
    '০',
    '১',
    '২',
    '৩',
    '৪',
    '৫',
    '৬',
    '৭',
    '৮',
    '৯',
  ];
  return n.toString().split('').map((String c) {
    final int? d = int.tryParse(c);
    return d == null ? c : digits[d];
  }).join();
}

/// দেখানোর নাম: 9/10 = SSC, 11/12 = HSC, বাকি ক্লাস ১-৮।
String className(int classNo) {
  classNo = normalizeClassNo(classNo);
  if (classNo == 9) return 'SSC';
  if (classNo == 11) return 'HSC';
  if (classNo == 13) return 'Admission';
  if (classNo == kJobClassNo) return 'চাকরি';
  return 'ক্লাস ${bnNum(classNo)}';
}

/// ছোট লেবেল (chip/tile): SSC/HSC, নাহলে বাংলা সংখ্যা।
String classShortName(int classNo) {
  classNo = normalizeClassNo(classNo);
  if (classNo == 9) return 'SSC';
  if (classNo == 11) return 'HSC';
  if (classNo == 13) return 'Admission';
  if (classNo == kJobClassNo) return 'চাকরি';
  return bnNum(classNo);
}

/// ক্লাস ও বিভাগ অনুযায়ী বিষয়ের তালিকা।
List<String> subjectsFor(int classNo, String division) {
  classNo = normalizeClassNo(classNo);
  division = canonicalDivision(division);
  if (classNo == kJobClassNo) {
    // hb চাকরি: common বিষয় সব বিভাগে, তারপর বিভাগের নিজের।
    // database/Firestore-এর বাড়তি বিষয় dynamic আসবে।
    const List<String> common = <String>[
      'বাংলা',
      'English',
      'গণিত',
      'সাধারণ জ্ঞান',
      'মানসিক দক্ষতা',
      'কম্পিউটার ও তথ্যপ্রযুক্তি',
    ];
    if (division == 'BCS') {
      return const <String>[
        ...common,
        'বাংলাদেশ বিষয়াবলি',
        'আন্তর্জাতিক বিষয়াবলি',
        'ভূগোল',
        'পরিবেশ ও দুর্যোগ ব্যবস্থাপনা',
        'নৈতিকতা ও সুশাসন',
        'বিজ্ঞান',
      ];
    }
    if (division == 'ব্যাংক') {
      return const <String>[...common, 'ব্যাংকিং', 'হিসাববিজ্ঞান', 'ফিন্যান্স'];
    }
    if (division == 'NTRCA') {
      return const <String>[...common, 'শিক্ষা ও শিক্ষকতা', 'বিষয়ভিত্তিক জ্ঞান'];
    }
    if (division == 'অন্যান্য চাকরি') return common;
    if (division == 'সাধারণ') return common;
    // বিভাগ বাছা নেই: সব বিভাগের union।
    return <String>{
      for (final String d in jobDivisions) ...subjectsFor(classNo, d),
    }.toList();
  }
  if (classNo <= 2) {
    // ক্লাস ১-২ (NCTB): শুধু বাংলা, English, গণিত।
    // সাধারণ জ্ঞান/ধর্ম শিক্ষা/পরিবেশ পরিচিতি এই ক্লাসে নেই —
    // tile-ও দেখাবে না, 'Coming'-ও নয়।
    return const <String>['বাংলা', 'English', 'গণিত'];
  }
  if (classNo <= 5) {
    return const <String>[
      'বাংলা',
      'English',
      'গণিত',
      'বাংলাদেশ ও বিশ্বপরিচয়',
      'বিজ্ঞান',
      'ইসলাম শিক্ষা',
      'হিন্দুধর্ম শিক্ষা',
      'বৌদ্ধধর্ম শিক্ষা',
      'খ্রিস্টধর্ম শিক্ষা',
    ];
  }
  if (classNo <= 8) {
    return const <String>[
      'বাংলা ১ম পত্র',
      'বাংলা ২য় পত্র',
      'English 1st Paper',
      'English 2nd Paper',
      'গণিত',
      'বিজ্ঞান',
      'বাংলাদেশ ও বিশ্বপরিচয়',
      'তথ্য ও যোগাযোগ প্রযুক্তি',
      'ইসলাম শিক্ষা',
      'হিন্দুধর্ম শিক্ষা',
      'বৌদ্ধধর্ম শিক্ষা',
      'খ্রিস্টধর্ম শিক্ষা',
      'কৃষি শিক্ষা',
      'গার্হস্থ্য বিজ্ঞান',
      'চারু ও কারুকলা',
      'শারীরিক শিক্ষা',
      'কর্ম ও জীবনমুখী শিক্ষা',
      'আরবি',
      'পালি',
      'সংস্কৃত',
      'সংগীত',
    ];
  }
  if (classNo == 9) {
    // SSC
    if (division == 'সাধারণ') {
      return const <String>[
        'বাংলা ১ম পত্র',
        'বাংলা ২য় পত্র',
        'English 1st Paper',
        'English 2nd Paper',
        'গণিত',
        'তথ্য ও যোগাযোগ প্রযুক্তি',
        'ইসলাম শিক্ষা',
        'হিন্দুধর্ম শিক্ষা',
        'বৌদ্ধধর্ম শিক্ষা',
        'খ্রিস্টধর্ম শিক্ষা',
        'আরবি',
        'পালি',
        'সংস্কৃত',
        'গার্হস্থ্য বিজ্ঞান',
        'চারু ও কারুকলা',
        'শারীরিক শিক্ষা',
        'ক্যারিয়ার শিক্ষা',
      ];
    }
    if (division == 'বিজ্ঞান') {
      return const <String>[
        // SSC বিজ্ঞান বিভাগের আবশ্যিক বিষয় BGS (সাধারণ নয়, akter de)
        'বাংলাদেশ ও বিশ্বপরিচয়',
        'পদার্থবিজ্ঞান',
        'রসায়ন',
        'জীববিজ্ঞান',
        'উচ্চতর গণিত',
        'কৃষি শিক্ষা',
        'গার্হস্থ্য বিজ্ঞান',
        'চারু ও কারুকলা',
        'শারীরিক শিক্ষা',
        'ক্যারিয়ার শিক্ষা',
      ];
    }
    if (division == 'মানবিক') {
      return const <String>[
        'বাংলাদেশের ইতিহাস ও বিশ্বসভ্যতা',
        'ভূগোল ও পরিবেশ',
        'পৌরনীতি ও নাগরিকতা',
        'অর্থনীতি',
        'বিজ্ঞান',
        'কৃষি শিক্ষা',
        'গার্হস্থ্য বিজ্ঞান',
        'চারু ও কারুকলা',
        'শারীরিক শিক্ষা',
        'ক্যারিয়ার শিক্ষা',
      ];
    }
    if (division == 'কারিগরি') {
      // SSC কারিগরি (Vocational, akter 2026-12-30): সাধারণ
      // বিষয় + ট্রেড; database-এ division='কারিগরি'।
      return karigariSubjects;
    }
    if (division != 'ব্যবসায় শিক্ষা') {
      // ee: অজানা/ফাঁকা বিভাগে ব্যবসায়ের বই নয় — সাধারণ।
      return subjectsFor(classNo, 'সাধারণ');
    }
    // ব্যবসায় শিক্ষা
    return const <String>[
      'হিসাববিজ্ঞান',
      'ফিন্যান্স ও ব্যাংকিং',
      'ব্যবসায় উদ্যোগ',
      'বিজ্ঞান',
      'কৃষি শিক্ষা',
      'গার্হস্থ্য বিজ্ঞান',
      'চারু ও কারুকলা',
      'শারীরিক শিক্ষা',
      'ক্যারিয়ার শিক্ষা',
    ];
  }
  if (classNo == 13) {
    // Admission: বিভাগ অনুযায়ী সাধারণ ভর্তি বিষয়;
    // বাকি বিষয় database থেকে dynamic আসবে।
    if (division == 'বিজ্ঞান') {
      return const <String>[
        'পদার্থবিজ্ঞান',
        'রসায়ন',
        'জীববিজ্ঞান',
        'উচ্চতর গণিত',
        'English',
        'বাংলা',
        'সাধারণ জ্ঞান',
        'তথ্য ও যোগাযোগ প্রযুক্তি',
      ];
    }
    if (division == 'মানবিক') {
      return const <String>[
        'বাংলা',
        'English',
        'সাধারণ জ্ঞান',
        'ইতিহাস',
        'ভূগোল',
        'পৌরনীতি ও সুশাসন',
        'অর্থনীতি',
        'যুক্তিবিদ্যা',
        'তথ্য ও যোগাযোগ প্রযুক্তি',
      ];
    }
    if (division == 'ব্যবসায় শিক্ষা') {
      return const <String>[
        'হিসাববিজ্ঞান',
        'ব্যবসায় সংগঠন ও ব্যবস্থাপনা',
        'ফিন্যান্স, ব্যাংকিং ও বিমা',
        'উৎপাদন ব্যবস্থাপনা ও বিপণন',
        'বাংলা',
        'English',
        'গণিত',
        'সাধারণ জ্ঞান',
        'তথ্য ও যোগাযোগ প্রযুক্তি',
      ];
    }
    if (division == 'কারিগরি') {
      // ee: Admission-এও কারিগরি access — সাধারণ ভর্তি বিষয়
      // + কারিগরি বিষয়; বাকি ট্রেড database থেকে dynamic।
      return const <String>[
        'বাংলা',
        'English',
        'গণিত',
        'সাধারণ জ্ঞান',
        'তথ্য ও যোগাযোগ প্রযুক্তি',
        'কম্পিউটার অ্যাপ্লিকেশন-২',
        'জেনারেল ইলেকট্রনিক্স',
        'জেনারেল ইলেকট্রিক্যাল ওয়ার্কস',
      ];
    }
    return const <String>[
      'বাংলা',
      'English',
      'গণিত',
      'সাধারণ জ্ঞান',
      'তথ্য ও যোগাযোগ প্রযুক্তি',
      'মানসিক দক্ষতা',
    ];
  }
  // HSC
  if (division == 'সাধারণ') {
    return const <String>[
      'বাংলা ১ম পত্র',
      'বাংলা ২য় পত্র',
      'English 1st Paper',
      'English 2nd Paper',
      'তথ্য ও যোগাযোগ প্রযুক্তি',
    ];
  }
  if (division == 'বিজ্ঞান') {
    return const <String>[
      'পদার্থবিজ্ঞান ১ম পত্র',
      'পদার্থবিজ্ঞান ২য় পত্র',
      'রসায়ন ১ম পত্র',
      'রসায়ন ২য় পত্র',
      'জীববিজ্ঞান ১ম পত্র',
      'জীববিজ্ঞান ২য় পত্র',
      'উচ্চতর গণিত ১ম পত্র',
      'উচ্চতর গণিত ২য় পত্র',
      'কৃষি শিক্ষা ১ম পত্র',
      'কৃষি শিক্ষা ২য় পত্র',
      'গার্হস্থ্য বিজ্ঞান ১ম পত্র',
      'গার্হস্থ্য বিজ্ঞান ২য় পত্র',
      'পরিসংখ্যান ১ম পত্র',
      'পরিসংখ্যান ২য় পত্র',
    ];
  }
  if (division == 'মানবিক') {
    return const <String>[
      'ইতিহাস ১ম পত্র',
      'ইতিহাস ২য় পত্র',
      'ভূগোল ১ম পত্র',
      'ভূগোল ২য় পত্র',
      'পৌরনীতি ও সুশাসন ১ম পত্র',
      'পৌরনীতি ও সুশাসন ২য় পত্র',
      'যুক্তিবিদ্যা ১ম পত্র',
      'যুক্তিবিদ্যা ২য় পত্র',
      'অর্থনীতি ১ম পত্র',
      'অর্থনীতি ২য় পত্র',
      'ইসলাম শিক্ষা ১ম পত্র',
      'ইসলাম শিক্ষা ২য় পত্র',
      'সমাজকর্ম ১ম পত্র',
      'সমাজকর্ম ২য় পত্র',
      'সমাজবিজ্ঞান ১ম পত্র',
      'সমাজবিজ্ঞান ২য় পত্র',
      'মনোবিজ্ঞান ১ম পত্র',
      'মনোবিজ্ঞান ২য় পত্র',
      'ইসলামের ইতিহাস ও সংস্কৃতি ১ম পত্র',
      'ইসলামের ইতিহাস ও সংস্কৃতি ২য় পত্র',
      'বাংলাদেশের ইতিহাস ও বিশ্বসভ্যতা ১ম পত্র',
      'বাংলাদেশের ইতিহাস ও বিশ্বসভ্যতা ২য় পত্র',
      'কৃষি শিক্ষা ১ম পত্র',
      'কৃষি শিক্ষা ২য় পত্র',
      'গার্হস্থ্য বিজ্ঞান ১ম পত্র',
      'গার্হস্থ্য বিজ্ঞান ২য় পত্র',
      'পরিসংখ্যান ১ম পত্র',
      'পরিসংখ্যান ২য় পত্র',
    ];
  }
  if (division == 'কারিগরি') {
    // HSC কারিগরি (বিএমটি, প্রবিধান ২০২২ যাচাই
    // 2026-12-30): নিজস্ব বিষয় তালিকাই — সাধারণ HSC-র
    // বাংলা ১ম/২য় পত্র, English 1st/2nd Paper, ICT,
    // হিসাববিজ্ঞান ১ম/২য় পত্র বিএমটিতে নেই, আগে ওগুলোই
    // দেখাত। database-এর বাড়তি বিষয় dynamic আসবে।
    return karigariHscSubjects;
  }
  if (division != 'ব্যবসায় শিক্ষা') {
    // ee: অজানা/ফাঁকা বিভাগে আগে ব্যবসায়ের তালিকা আসত —
    // ভুল বই দেখাত। এখন সাধারণ আবশ্যিক বিষয়ই আসবে।
    return const <String>[
      'বাংলা ১ম পত্র',
      'বাংলা ২য় পত্র',
      'English 1st Paper',
      'English 2nd Paper',
      'তথ্য ও যোগাযোগ প্রযুক্তি',
    ];
  }
  // ব্যবসায় শিক্ষা
  return const <String>[
    'হিসাববিজ্ঞান ১ম পত্র',
    'হিসাববিজ্ঞান ২য় পত্র',
    'ব্যবসায় সংগঠন ও ব্যবস্থাপনা ১ম পত্র',
    'ব্যবসায় সংগঠন ও ব্যবস্থাপনা ২য় পত্র',
    'ফিন্যান্স, ব্যাংকিং ও বিমা ১ম পত্র',
    'ফিন্যান্স, ব্যাংকিং ও বিমা ২য় পত্র',
    'উৎপাদন ব্যবস্থাপনা ও বিপণন ১ম পত্র',
    'উৎপাদন ব্যবস্থাপনা ও বিপণন ২য় পত্র',
    'পরিসংখ্যান ১ম পত্র',
    'পরিসংখ্যান ২য় পত্র',
    'কৃষি শিক্ষা ১ম পত্র',
    'কৃষি শিক্ষা ২য় পত্র',
    'গার্হস্থ্য বিজ্ঞান ১ম পত্র',
    'গার্হস্থ্য বিজ্ঞান ২য় পত্র',
  ];
}
