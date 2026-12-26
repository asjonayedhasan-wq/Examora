// English Marks Distribution + Sample Question (akter,
// 2026-12-26): 1st Paper-এরটা 1st-এর জায়গায়, 2nd
// Paper-এরটা 2nd-এর জায়গায় — আলাদা screen। প্রথমে
// রঙিন শান্ত Marks Distribution table, নিচে Sample
// Question। Table code-এ (instant, কোনো load নয়);
// sample লেখা file-storage pack থেকে শুধু screen
// খুললেই আসে — subject খুললেই preload নয় (slowness)।
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'auth_service.dart' show kSupabaseAnonKey, kSupabaseUrl;
import 'data.dart' show normalizeClassNo;
import 'i18n.dart';
import 'theme.dart';

/// কোন paper: '1st' / '2nd' / 'admission'। Subject নাম
/// থেকে ঠিক হয়, যাতে 1st-এর sample 2nd-এ না যায়।
String? englishSamplePaper(int classNo, String subject) {
  final int c = normalizeClassNo(classNo);
  final String s = subject.toLowerCase();
  if (c == 13) {
    return (s.contains('english') || subject.contains('ইংরেজি'))
        ? 'admission'
        : null;
  }
  if (!const <int>[6, 7, 8, 9, 11].contains(c)) return null;
  if (s.contains('1st') || s.contains('first') || subject.contains('১ম')) {
    return '1st';
  }
  if (s.contains('2nd') || s.contains('second') || subject.contains('২য়')) {
    return '2nd';
  }
  return null;
}

String englishSamplePackPath(int classNo, String paper) =>
    'samples/${normalizeClassNo(classNo)}/english-$paper-paper.json';

typedef SampleMarkRow = ({String q, String item, String section, int marks});

const List<SampleMarkRow> _first68 = <SampleMarkRow>[
  (q: '1', item: 'Seen Passage · MCQ (1×7)', section: 'Reading', marks: 7),
  (q: '2', item: 'Seen Passage · Answering Questions (2×5)', section: 'Reading', marks: 10),
  (q: '3', item: 'Gap Filling (1×5)', section: 'Reading', marks: 5),
  (q: '4', item: 'Vocabulary · Synonym/Antonym (1×5)', section: 'Reading', marks: 5),
  (q: '5', item: 'Unseen Passage · Information Transfer (1×5)', section: 'Reading', marks: 5),
  (q: '6', item: 'Unseen Passage · True/False (1×5)', section: 'Reading', marks: 5),
  (q: '7', item: 'Unseen Passage · Summary', section: 'Reading', marks: 10),
  (q: '8', item: 'Matching (1×5)', section: 'Reading', marks: 5),
  (q: '9', item: 'Re-arranging Sentences (1×8)', section: 'Reading', marks: 8),
  (q: '10', item: 'Questions from Poems (any 5, 2×5)', section: 'Reading', marks: 10),
  (q: '11', item: 'Completing Story', section: 'Writing', marks: 10),
  (q: '12', item: 'Paragraph', section: 'Writing', marks: 10),
  (q: '13', item: 'Dialogue', section: 'Writing', marks: 10),
];

List<SampleMarkRow> englishSampleMarks(int classNo, String paper) {
  final int c = normalizeClassNo(classNo);
  if (paper == '1st' && c >= 6 && c <= 8) return _first68;
  if (paper == '1st' && c == 9) {
    // SSC নতুন pattern (Reading 70 + Writing 30)।
    return const <SampleMarkRow>[
      (q: '1', item: 'Seen Passage · MCQ (1×7)', section: 'Reading', marks: 7),
      (q: '2', item: 'Seen Passage · Answering Questions (2×5)', section: 'Reading', marks: 10),
      (q: '3', item: 'Seen Passage · Gap Filling (1×5)', section: 'Reading', marks: 5),
      (q: '4', item: 'Unseen Passage · Information Transfer (1×5)', section: 'Reading', marks: 5),
      (q: '5', item: 'Unseen Passage · Summary', section: 'Reading', marks: 10),
      (q: '6', item: 'Matching (1×5)', section: 'Reading', marks: 5),
      (q: '7', item: 'Re-arranging Sentences (1×8)', section: 'Reading', marks: 8),
      (q: '8', item: 'Questions from Poems (any 5, 2×5)', section: 'Reading', marks: 10),
      (q: '9', item: 'Questions from Stories (any 5, 2×5)', section: 'Reading', marks: 10),
      (q: '10', item: 'Completing Story', section: 'Writing', marks: 15),
      (q: '11', item: 'Dialogue', section: 'Writing', marks: 15),
    ];
  }
  if (paper == '1st' && c == 11) {
    return const <SampleMarkRow>[
      (q: '1', item: 'Seen Passage · MCQ (1×5)', section: 'Reading', marks: 5),
      (q: '1', item: 'Seen Passage · Answering Questions (2×5)', section: 'Reading', marks: 10),
      (q: '2', item: 'Flow Chart (2×5)', section: 'Reading', marks: 10),
      (q: '3', item: 'Summary', section: 'Reading', marks: 10),
      (q: '4', item: 'Cloze with Clues (0.5×10)', section: 'Reading', marks: 5),
      (q: '5', item: 'Cloze without Clues (1×10)', section: 'Reading', marks: 10),
      (q: '6', item: 'Re-arranging Sentences (1×10)', section: 'Reading', marks: 10),
      (q: '7', item: 'Paragraph', section: 'Guided Writing', marks: 10),
      (q: '8', item: 'Completing Story', section: 'Guided Writing', marks: 7),
      (q: '9', item: 'E-mail', section: 'Guided Writing', marks: 5),
      (q: '10', item: 'Graph/Chart Description', section: 'Guided Writing', marks: 10),
      (q: '11', item: 'Theme of Poem', section: 'Guided Writing', marks: 8),
    ];
  }
  if (paper == '2nd' && c >= 6 && c <= 8) {
    return const <SampleMarkRow>[
      (q: '1', item: 'Gap Filling with Box (0.5×10)', section: 'Grammar', marks: 5),
      (q: '2', item: 'Substitution Table (1×5)', section: 'Grammar', marks: 5),
      (q: '3', item: 'Right Form of Verbs', section: 'Grammar', marks: 5),
      (q: '4', item: 'Changing / Reported Speech', section: 'Grammar', marks: 5),
      (q: '5', item: 'Changing Sentences (1×5)', section: 'Grammar', marks: 5),
      (q: '6', item: 'Punctuation', section: 'Grammar', marks: 5),
      (q: '7', item: 'Letter / Application / E-mail', section: 'Writing', marks: 8),
      (q: '8', item: 'Composition', section: 'Writing', marks: 12),
    ];
  }
  if (paper == '2nd' && c == 9) {
    return const <SampleMarkRow>[
      (q: '1', item: 'Fill in the Blanks with Box (1×10)', section: 'Grammar', marks: 10),
      (q: '2', item: 'Substitution Table (1×5)', section: 'Grammar', marks: 5),
      (q: '3', item: 'Right Form of Verbs (1×10)', section: 'Grammar', marks: 10),
      (q: '4', item: 'Changing Sentences (1×10)', section: 'Grammar', marks: 10),
      (q: '5', item: 'Tag Questions (1×5)', section: 'Grammar', marks: 5),
      (q: '6', item: 'Suffix/Prefix (1×5)', section: 'Grammar', marks: 5),
      (q: '7', item: 'Prepositions (1×5)', section: 'Grammar', marks: 5),
      (q: '8', item: 'Connectors (1×5)', section: 'Grammar', marks: 5),
      (q: '9', item: 'Punctuation', section: 'Grammar', marks: 5),
      (q: '10', item: 'Paragraph', section: 'Composition', marks: 10),
      (q: '11', item: 'Application', section: 'Composition', marks: 10),
      (q: '12', item: 'Composition', section: 'Composition', marks: 20),
    ];
  }
  if (paper == '2nd' && c == 11) {
    return const <SampleMarkRow>[
      (q: '1', item: 'Articles (0.5×10)', section: 'Grammar', marks: 5),
      (q: '2', item: 'Prepositions (0.5×10)', section: 'Grammar', marks: 5),
      (q: '3', item: 'Words/Phrases in Box (0.5×10)', section: 'Grammar', marks: 5),
      (q: '4', item: 'Completing Sentences (0.5×10)', section: 'Grammar', marks: 5),
      (q: '5', item: 'Right Form of Verbs (0.5×10)', section: 'Grammar', marks: 5),
      (q: '6', item: 'Changing Sentences (1×5)', section: 'Grammar', marks: 5),
      (q: '7', item: 'Narrative Style', section: 'Grammar', marks: 5),
      (q: '8', item: 'Pronoun Reference (1×5)', section: 'Grammar', marks: 5),
      (q: '9', item: 'Modifiers (0.5×10)', section: 'Grammar', marks: 5),
      (q: '10', item: 'Connectors (0.5×10)', section: 'Grammar', marks: 5),
      (q: '11', item: 'Synonym/Antonym (0.5×10)', section: 'Grammar', marks: 5),
      (q: '12', item: 'Punctuation (0.5×10)', section: 'Grammar', marks: 5),
      (q: '13', item: 'Application', section: 'Composition', marks: 8),
      (q: '14', item: 'Report', section: 'Composition', marks: 8),
      (q: '15', item: 'Paragraph', section: 'Composition', marks: 10),
      (q: '16', item: 'Composition', section: 'Composition', marks: 14),
    ];
  }
  // Admission: sample-এ marks লেখা নেই — বানানো নয়।
  return const <SampleMarkRow>[
    (q: '1', item: 'English MCQ · Vocabulary, Grammar, Literature', section: 'Admission', marks: 0),
  ];
}

/// Subject screen-এর ওপরে ছোট entry card। Tap ছাড়া
/// কিছুই load হয় না।
class EnglishSampleEntryCard extends StatelessWidget {
  const EnglishSampleEntryCard({
    super.key,
    required this.classNo,
    required this.subject,
  });
  final int classNo;
  final String subject;

  @override
  Widget build(BuildContext context) {
    final String? paper = englishSamplePaper(classNo, subject);
    if (paper == null) return const SizedBox.shrink();
    final String paperLabel = paper == 'admission'
        ? 'Admission English'
        : 'English ${paper == '1st' ? '1st' : '2nd'} Paper';
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        dense: true,
        leading: Icon(Icons.assignment_outlined, color: kPrimary),
        title: Text(
          tr('Marks Distribution + Sample Question',
              'Marks Distribution + Sample Question'),
          style: TextStyle(
              fontWeight: FontWeight.w900, color: kInk, fontSize: 15),
        ),
        subtitle: Text(paperLabel,
            style: TextStyle(color: kMuted, fontSize: 12.5)),
        trailing: Icon(Icons.chevron_right, color: kMuted, size: 20),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => EnglishSampleScreen(
                classNo: classNo, subject: subject, paper: paper),
          ),
        ),
      ),
    );
  }
}

class EnglishSampleScreen extends StatefulWidget {
  const EnglishSampleScreen({
    super.key,
    required this.classNo,
    required this.subject,
    required this.paper,
  });
  final int classNo;
  final String subject;
  final String paper;
  @override
  State<EnglishSampleScreen> createState() => _EnglishSampleScreenState();
}

class _EnglishSampleScreenState extends State<EnglishSampleScreen> {
  bool _loading = true;
  String _sampleText = '';
  String _sampleTitle = '';
  String _error = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // শুধু এই screen খুললেই একটা ছোট pack download।
    try {
      final String path =
          englishSamplePackPath(widget.classNo, widget.paper);
      final http.Response r = await http.get(
        Uri.parse(
            '$kSupabaseUrl/storage/v1/object/public/examelia-formulas/$path'),
        headers: <String, String>{'apikey': kSupabaseAnonKey},
      ).timeout(const Duration(seconds: 20));
      if (r.statusCode != 200) {
        throw StateError('HTTP ${r.statusCode}');
      }
      final dynamic decoded = jsonDecode(utf8.decode(r.bodyBytes));
      if (decoded is Map) {
        _sampleTitle = '${decoded['title'] ?? ''}'.trim();
        _sampleText = '${decoded['sampleText'] ?? ''}'.trim();
      }
      if (_sampleText.isEmpty) throw StateError('EMPTY');
    } catch (_) {
      _error = tr(
          'Sample question এখনো আপলোড হয়নি — শীঘ্রই আসবে।',
          'Sample question is not uploaded yet — coming soon.');
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final List<SampleMarkRow> rows =
        englishSampleMarks(widget.classNo, widget.paper);
    final int total = rows.fold<int>(0, (int a, SampleMarkRow r) => a + r.marks);
    final String paperLabel = widget.paper == 'admission'
        ? 'Admission English'
        : 'English ${widget.paper == '1st' ? '1st' : '2nd'} Paper';
    // শান্ত রঙিন section রঙ — section বদলালেই রঙ বদলায়।
    final List<Color> sectionColors = <Color>[
      kSoft,
      kAmberSoft,
      kGoodBg,
      kSoft,
    ];
    final Map<String, Color> colorOf = <String, Color>{};
    for (final SampleMarkRow r in rows) {
      colorOf.putIfAbsent(
          r.section, () => sectionColors[colorOf.length % sectionColors.length]);
    }
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        title: Text('$paperLabel · Sample', maxLines: 1),
       actions: <Widget>[fontSizeTopButton()]),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
            children: <Widget>[
              Text(
                tr('Marks Distribution', 'Marks Distribution'),
                style: TextStyle(
                    color: kPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Table(
                  columnWidths: const <int, TableColumnWidth>{
                    0: FixedColumnWidth(92),
                    1: FlexColumnWidth(1),
                    2: FixedColumnWidth(64),
                  },
                  border: TableBorder.all(color: kBorder, width: 0.7),
                  children: <TableRow>[
                    TableRow(
                      decoration: BoxDecoration(color: kPrimary),
                      children: <Widget>[
                        _cell('Question No', header: true),
                        _cell('Item', header: true),
                        _cell(tr('Marks', 'Marks'), header: true),
                      ],
                    ),
                    for (final SampleMarkRow r in rows)
                      TableRow(
                        decoration:
                            BoxDecoration(color: colorOf[r.section]),
                        children: <Widget>[
                          _cell(r.q, bold: true, center: true),
                          _cell('${r.section} · ${r.item}'),
                          _cell(r.marks == 0 ? '—' : '${r.marks}',
                              bold: true, center: true),
                        ],
                      ),
                    if (total > 0)
                      TableRow(
                        decoration: BoxDecoration(color: kAmberSoft),
                        children: <Widget>[
                          _cell('', bold: true),
                          _cell(tr('মোট', 'Total'), bold: true),
                          _cell('$total', bold: true, center: true),
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Text(
                (widget.classNo == 9 || widget.classNo == 11) ? 'Board Question 2026' : 'Sample Question',
                style: TextStyle(
                    color: kPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w900),
              ),
              if (_sampleTitle.isNotEmpty) ...<Widget>[
                const SizedBox(height: 4),
                Text(_sampleTitle,
                    style: TextStyle(color: kMuted, fontSize: 13)),
              ],
              const SizedBox(height: 8),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: _loading
                      ? const Center(child: CircularProgressIndicator())
                      : _sampleText.isEmpty
                          ? Text(_error,
                              style: TextStyle(color: kMuted, height: 1.5))
                          : SelectableText(
                              _sampleText,
                              // English sample Word-এর মতো justified।
                              textAlign: TextAlign.justify,
                              style: TextStyle(
                                  color: kInk, fontSize: 16, height: 1.55),
                            ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cell(String text,
      {bool header = false, bool bold = false, bool center = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
      child: Text(
        text,
        textAlign: center || header ? TextAlign.center : TextAlign.left,
        style: TextStyle(
          color: header ? kOnPrimary : kInk,
          fontSize: 14.5,
          fontWeight: header || bold ? FontWeight.w900 : FontWeight.w600,
          height: 1.35,
        ),
      ),
    );
  }
}
