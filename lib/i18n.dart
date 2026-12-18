// Examelia UI language — বাংলা (bn, default) / English (en).
// Settings থেকে বদলানো যায়; Store.language-এ থাকে আর persist হয়।
// প্রশ্ন/অধ্যায়/বিষয়ের নাম data, তাই সেগুলো বদলায় না — শুধু app-এর
// নিজের লেখা (বাটন, শিরোনাম, filter label ইত্যাদি) বদলায়।

import 'data.dart';
import 'store.dart';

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
  return isEn ? 'Class $c' : 'ক্লাস ${bnNum(c)}';
}

/// ছোট লেবেল (chip/tile): SSC / HSC / ৩ — English মোডে 3।
String classShortLabel(int classNo) {
  final int c = normalizeClassNo(classNo);
  if (c == 9) return 'SSC';
  if (c == 11) return 'HSC';
  if (c == 13) return 'Admission';
  return numStr(c);
}

const Map<String, String> _divisionEn = <String, String>{
  'সাধারণ': 'General',
  'বিজ্ঞান': 'Science',
  'মানবিক': 'Humanities',
  'ব্যবসায় শিক্ষা': 'Business Studies',
};

/// বিভাগের দেখানোর নাম (ভিতরের মান বাংলাতেই থাকে)।
String divisionLabel(String division) =>
    isEn ? (_divisionEn[division] ?? division) : division;

const Map<String, String> _sourceEn = <String, String>{
  'general': 'General',
  'textbook': 'Textbook Questions',
  'board': 'Board Questions',
  'school': 'School Questions',
  'college': 'College Questions',
  'akkharpatra': 'Akkharpatra',
  'mahbub': 'Mahbubur Rahman',
};

/// উৎসের দেখানোর নাম; অজানা source key হলে key-টাই দেখায়।
String sourceLabelOf(String source) => isEn
    ? (_sourceEn[source] ?? sourceNames[source] ?? source)
    : (sourceNames[source] ?? source);

const Map<String, String> _typeEn = <String, String>{
  'mcq': 'MCQ',
  'cq': 'Creative (CQ)',
  'short': 'Short',
};

/// প্রশ্নের ধরনের দেখানোর নাম।
String typeLabel(String type) => isEn
    ? (_typeEn[type] ?? questionTypes[type] ?? type)
    : (questionTypes[type] ?? type);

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
};

/// বোর্ডের দেখানোর নাম (ভিতরের মান বাংলাতেই থাকে)।
String boardLabel(String board) => isEn ? (_boardEn[board] ?? board) : board;

/// "ঢাকা বোর্ড" / "Dhaka Board"।
String boardTitle(String board) =>
    isEn ? '${boardLabel(board)} Board' : '$board বোর্ড';

/// MCQ অপশনের অক্ষর: ক খ গ ঘ ঙ / a b c d e।
List<String> optionLetters() => isEn
    ? const <String>['a', 'b', 'c', 'd', 'e']
    : const <String>['ক', 'খ', 'গ', 'ঘ', 'ঙ'];
