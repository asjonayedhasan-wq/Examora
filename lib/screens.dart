// Examelia screens (Bengali UI, warm teal + amber, offline).

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'data.dart';
import 'math_text.dart';
import 'store.dart';
import 'theme.dart';

/// নিচের ট্যাব বদলানোর জন্য (সেট সেভ হলে সেভ করা ট্যাবে যাওয়া)।
final ValueNotifier<int> exameliaTab = ValueNotifier<int>(0);

Widget tagChip(String text, {bool amber = false}) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: amber ? kAmberSoft : kBg,
      borderRadius: BorderRadius.circular(99),
      border: Border.all(color: amber ? kAmber : kBorder),
    ),
    child: Text(text, style: TextStyle(fontSize: 11, color: kPrimary)),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w800,
          color: kPrimary,
        ),
      ),
    );
  }
}

/// বিষয় অনুযায়ী রঙিন আইকন টাইল (daricomma ধাঁচে, Examelia রঙে)।
(IconData, Color) subjectIcon(String subject) {
  if (subject.contains('গণিত'))
    return (Icons.calculate, const Color(0xFF0E7569));
  if (subject.contains('বাংলা'))
    return (Icons.menu_book, const Color(0xFFB45309));
  if (subject.contains('English'))
    return (Icons.translate, const Color(0xFF2563EB));
  if (subject.contains('পদার্থ')) return (Icons.bolt, const Color(0xFF7C3AED));
  if (subject.contains('রসায়ন'))
    return (Icons.science, const Color(0xFFDB2777));
  if (subject.contains('জীব')) return (Icons.eco, const Color(0xFF16A34A));
  if (subject.contains('বিজ্ঞান'))
    return (Icons.biotech, const Color(0xFF0891B2));
  if (subject.contains('তথ্য'))
    return (Icons.computer, const Color(0xFF4F46E5));
  if (subject.contains('ধর্ম') || subject.contains('ইসলাম')) {
    return (Icons.mosque, const Color(0xFF0F766E));
  }
  if (subject.contains('ইতিহাস'))
    return (Icons.account_balance, const Color(0xFF92400E));
  if (subject.contains('ভূগোল')) return (Icons.public, const Color(0xFF0284C7));
  if (subject.contains('পৌরনীতি'))
    return (Icons.gavel, const Color(0xFF475569));
  if (subject.contains('অর্থনীতি'))
    return (Icons.trending_up, const Color(0xFF65A30D));
  if (subject.contains('হিসাব'))
    return (Icons.receipt_long, const Color(0xFF9333EA));
  if (subject.contains('ফিন্যান্স'))
    return (Icons.payments, const Color(0xFF059669));
  if (subject.contains('ব্যবসায়') || subject.contains('উৎপাদন')) {
    return (Icons.storefront, const Color(0xFFEA580C));
  }
  if (subject.contains('কৃষি'))
    return (Icons.agriculture, const Color(0xFF65A30D));
  if (subject.contains('বাংলাদেশ'))
    return (Icons.flag, const Color(0xFF15803D));
  if (subject.contains('যুক্তিবিদ্যা'))
    return (Icons.psychology, const Color(0xFF6D28D9));
  if (subject.contains('সমাজ')) return (Icons.groups, const Color(0xFFC026D3));
  return (Icons.auto_stories, const Color(0xFF0E7569));
}

Widget subjectTile(String subject, {double size = 42}) {
  final (IconData icon, Color color) = subjectIcon(subject);
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Icon(icon, color: color, size: size * 0.55),
  );
}

IconData divisionIcon(String division) {
  if (division == 'বিজ্ঞান') return Icons.science;
  if (division == 'মানবিক') return Icons.palette;
  if (division == 'ব্যবসায় শিক্ষা') return Icons.storefront;
  return Icons.auto_stories;
}

/// ক্লাস বেছে নেওয়া + (SSC/HSC হলে) বিভাগ বেছে নেওয়া।
class ClassPicker extends StatefulWidget {
  const ClassPicker({super.key, required this.onContinue, this.buttonText});
  final void Function(int classNo, String division) onContinue;
  final String? buttonText;

  @override
  State<ClassPicker> createState() => _ClassPickerState();
}

class _ClassPickerState extends State<ClassPicker> {
  int? _classNo; // ডিফল্ট কোনো ক্লাস সিলেক্ট থাকে না
  String? _division;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 980),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            const SectionTitle('ক্লাস বেছে নাও'),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: classOptions.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: MediaQuery.of(context).size.width >= 900
                    ? 6
                    : MediaQuery.of(context).size.width >= 600
                        ? 6
                        : 4,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.35,
              ),
              itemBuilder: (BuildContext context, int i) {
                final int c = classOptions[i]; // ৩-৮, SSC, HSC
                final bool on = _classNo == c;
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => setState(() => _classNo = c),
                  child: Container(
                    decoration: BoxDecoration(
                      color: on ? kAmberSoft : kSurface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: on ? kAmber : kBorder,
                        width: on ? 2 : 1,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Text(
                          classShortName(c),
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: kPrimary,
                          ),
                        ),
                        Text(
                          c > 8 ? 'বিভাগ আছে' : 'সাধারণ',
                          style: TextStyle(fontSize: 10, color: kMuted),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            if ((_classNo ?? 0) > 8) ...<Widget>[
              const SectionTitle('বিভাগ বেছে নাও'),
              Wrap(
                spacing: 8,
                children: divisions.map((String d) {
                  final bool on = _division == d;
                  return ChoiceChip(
                    avatar: Icon(divisionIcon(d),
                        size: 17, color: on ? Colors.white : kPrimary),
                    label: Text(d),
                    selected: on,
                    selectedColor: kPrimary,
                    labelStyle: TextStyle(color: on ? Colors.white : kPrimary),
                    backgroundColor: kSurface,
                    side: BorderSide(color: kBorder),
                    onSelected: (_) => setState(() => _division = d),
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed:
                  (_classNo == null || (_classNo! > 8 && _division == null))
                      ? null
                      : () => widget.onContinue(
                            _classNo!,
                            _classNo! > 8 ? _division! : '',
                          ),
              child: Text(widget.buttonText ?? 'বিষয় দেখো →'),
            ),
            if (_classNo == null)
              Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'আগে ক্লাস বেছে নাও',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: kMuted, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

void openSubjects(BuildContext context, int classNo, String division) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SubjectScreen(classNo: classNo, division: division),
    ),
  );
}

class HomeTab extends StatelessWidget {
  const HomeTab({super.key});
  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        const QuickActions(),
        Expanded(
          child: ClassPicker(
            onContinue: (int c, String d) => openSubjects(context, c, d),
          ),
        ),
      ],
    );
  }
}

class SetTab extends StatelessWidget {
  const SetTab({super.key});
  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: kAmberSoft,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: kAmber),
          ),
          child: Text(
            'ক্লাস ও বিষয় বেছে নাও। তারপর এক স্ক্রিনেই অধ্যায়, '
            'টেক্সটবুক/বোর্ড/স্কুল/কলেজ আর প্রশ্নের ধরন filter করে '
            'প্রশ্ন সিলেক্ট করে সেট বানাও।',
            style: TextStyle(fontSize: 13, color: kPrimary),
          ),
        ),
        const QuickActions(),
        Expanded(
          child: ClassPicker(
            buttonText: 'বিষয় বেছে প্রশ্ন সিলেক্ট করো →',
            onContinue: (int c, String d) => openSubjects(context, c, d),
          ),
        ),
      ],
    );
  }
}

class SubjectScreen extends StatelessWidget {
  const SubjectScreen({
    super.key,
    required this.classNo,
    required this.division,
  });
  final int classNo;
  final String division;

  @override
  Widget build(BuildContext context) {
    final List<String> subjects = subjectsFor(classNo, division);
    final String title = division.isEmpty
        ? className(classNo)
        : '${className(classNo)} · $division';
    void open(String subject, [String chapter = '']) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => QuestionScreen(
            classNo: classNo,
            division: division,
            subject: subject,
            chapter: chapter,
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: subjects.length,
            itemBuilder: (BuildContext context, int i) {
              final String s = subjects[i];
              final List<String> chapters = chaptersFor(s, classNo);
              return Card(
                child: ExpansionTile(
                  leading: subjectTile(s),
                  title: Text(
                    s,
                    style: TextStyle(fontWeight: FontWeight.w700, color: kInk),
                  ),
                  subtitle: Text('${bnNum(chapters.length)}টি অধ্যায়'),
                  children: <Widget>[
                    ListTile(
                      dense: true,
                      title: const Text('সব অধ্যায়ের প্রশ্ন',
                          style: TextStyle(fontWeight: FontWeight.w700)),
                      trailing: Icon(Icons.chevron_right, color: kMuted),
                      onTap: () => open(s),
                    ),
                    ...chapters.map(
                      (String ch) => ListTile(
                        dense: true,
                        title: Text(ch),
                        trailing: Icon(Icons.chevron_right, color: kMuted),
                        onTap: () => open(s, ch),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// এক স্ক্রিনে filter + প্রশ্নের তালিকা (daricomma ধাঁচে, Examelia রঙে)।
/// Desktop-এ বামে filter sidebar, মোবাইলে filter sheet।
/// সিলেক্ট করা প্রশ্ন filter বদলালেও থেকে যায়।
class QuestionScreen extends StatefulWidget {
  const QuestionScreen({
    super.key,
    required this.classNo,
    required this.division,
    required this.subject,
    this.chapter = '',
  });
  final int classNo;
  final String division;
  final String subject;
  final String chapter;

  @override
  State<QuestionScreen> createState() => _QuestionScreenState();
}

class _QuestionScreenState extends State<QuestionScreen> {
  late int _classNo;
  late String _division;
  late String _subject;
  String _chapter = '';
  final Set<String> _sources = <String>{};
  String _type = ''; // '' = সব ধরন
  final Set<String> _boardsSel = <String>{};
  String _year = '';
  String _search = '';
  String _reaction = ''; // '' / got / wrong / doubt
  String _priority = ''; // '' / high / medium / low
  int _minRating = 0;

  @override
  void initState() {
    super.initState();
    _classNo = widget.classNo;
    _division = widget.division;
    _subject = widget.subject;
    _chapter = widget.chapter;
    _sources.addAll(sourcesForSubject(_classNo, _subject));
  }

  List<Question> get _filtered {
    final String q = _search.trim().toLowerCase();
    return Store.instance.questions.where((Question e) {
      if (e.classNo != _classNo) return false;
      if (_classNo > 8 && e.division != _division) return false;
      if (e.subject != _subject) return false;
      if (_chapter.isNotEmpty && e.chapter != _chapter) return false;
      if (_classNo > 8 && !_sources.contains(e.source)) return false;
      if (_type.isNotEmpty && e.type != _type) return false;
      if (e.source == 'board' &&
          _boardsSel.isNotEmpty &&
          !_boardsSel.contains(e.board)) {
        return false;
      }
      if (_year.isNotEmpty && e.year != _year) return false;
      if (_reaction.isNotEmpty && Store.instance.reactions[e.id] != _reaction) {
        return false;
      }
      if (_priority.isNotEmpty &&
          Store.instance.priorities[e.id] != _priority) {
        return false;
      }
      if (_minRating > 0 && (Store.instance.ratings[e.id] ?? 0) < _minRating) {
        return false;
      }
      if (q.isNotEmpty && !e.stem.toLowerCase().contains(q)) return false;
      return true;
    }).toList();
  }

  List<String> get _years {
    final Set<String> ys = <String>{};
    for (final Question e in Store.instance.questions) {
      if (e.classNo == _classNo &&
          e.subject == _subject &&
          e.source == 'board' &&
          e.year.isNotEmpty) {
        ys.add(e.year);
      }
    }
    return ys.toList()..sort();
  }

  void _setClass(int c) {
    setState(() {
      _classNo = c;
      if (c <= 8) _division = '';
      if (c > 8 && _division.isEmpty) _division = divisions.first;
      final List<String> subs = subjectsFor(_classNo, _division);
      if (!subs.contains(_subject)) _subject = subs.first;
      _sources
        ..clear()
        ..addAll(sourcesForSubject(_classNo, _subject));
      _chapter = '';
      _boardsSel.clear();
      _year = '';
    });
  }

  void _setDivision(String d) {
    setState(() {
      _division = d;
      final List<String> subs = subjectsFor(_classNo, _division);
      if (!subs.contains(_subject)) _subject = subs.first;
      _chapter = '';
      _sources
        ..clear()
        ..addAll(sourcesForSubject(_classNo, _subject));
    });
  }

  Widget _filterPanel(StateSetter refresh) {
    final List<String> subs = subjectsFor(_classNo, _division);
    final List<String> chapters = chaptersFor(_subject, _classNo);
    Widget chip(String label, bool on, VoidCallback tap) {
      return ChoiceChip(
        label: Text(label),
        selected: on,
        selectedColor: kPrimary,
        labelStyle: TextStyle(color: on ? Colors.white : kPrimary),
        backgroundColor: kSurface,
        side: BorderSide(color: kBorder),
        onSelected: (_) => refresh(tap),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const SectionTitle('ক্লাস'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: classOptions
                .map((int c) =>
                    chip(classShortName(c), _classNo == c, () => _setClass(c)))
                .toList(),
          ),
          if (_classNo > 8) ...<Widget>[
            const SectionTitle('বিভাগ'),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: divisions
                  .map((String d) =>
                      chip(d, _division == d, () => _setDivision(d)))
                  .toList(),
            ),
          ],
          const SectionTitle('বিষয়'),
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: ValueKey<String>('subject-$_subject'),
            initialValue: subs.contains(_subject) ? _subject : subs.first,
            items: subs
                .map((String s) =>
                    DropdownMenuItem<String>(value: s, child: Text(s)))
                .toList(),
            onChanged: (String? v) {
              if (v == null) return;
              refresh(() => setState(() {
                    _subject = v;
                    _chapter = '';
                    _sources
                      ..clear()
                      ..addAll(sourcesForSubject(_classNo, _subject));
                  }));
            },
          ),
          const SectionTitle('অধ্যায়'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              chip('সব অধ্যায়', _chapter.isEmpty,
                  () => setState(() => _chapter = '')),
              ...chapters.map((String ch) => chip(
                  ch, _chapter == ch, () => setState(() => _chapter = ch))),
            ],
          ),
          if (_classNo > 8) ...<Widget>[
            const SectionTitle('প্রশ্নের উৎস'),
            ...sourcesForSubject(_classNo, _subject).map(
              (String s) => CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                activeColor: kPrimary,
                title: Text(sourceNames[s] ?? s),
                value: _sources.contains(s),
                onChanged: (bool? v) => refresh(() => setState(() {
                      if (v == true) {
                        _sources.add(s);
                      } else {
                        _sources.remove(s);
                      }
                    })),
              ),
            ),
          ],
          if (_sources.contains('board')) ...<Widget>[
            const SectionTitle('বোর্ড'),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: boards
                  .map((String b) => chip(
                      '$b বোর্ড',
                      _boardsSel.contains(b),
                      () => setState(() {
                            if (_boardsSel.contains(b)) {
                              _boardsSel.remove(b);
                            } else {
                              _boardsSel.add(b);
                            }
                          })))
                  .toList(),
            ),
            if (_years.isNotEmpty) ...<Widget>[
              SectionTitle('সাল'),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  chip('সব সাল', _year.isEmpty,
                      () => setState(() => _year = '')),
                  ..._years.map((String y) =>
                      chip(y, _year == y, () => setState(() => _year = y))),
                ],
              ),
            ],
          ],
          SectionTitle('আমার চিহ্ন'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              chip('সব', _reaction.isEmpty,
                  () => setState(() => _reaction = '')),
              chip('✓ পেরেছি', _reaction == 'got',
                  () => setState(() => _reaction = 'got')),
              chip('✗ ভুল', _reaction == 'wrong',
                  () => setState(() => _reaction = 'wrong')),
              chip('? সন্দেহ', _reaction == 'doubt',
                  () => setState(() => _reaction = 'doubt')),
            ],
          ),
          SectionTitle('গুরুত্ব (priority)'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              chip('সব', _priority.isEmpty,
                  () => setState(() => _priority = '')),
              chip('বেশি', _priority == 'high',
                  () => setState(() => _priority = 'high')),
              chip('মাঝারি', _priority == 'medium',
                  () => setState(() => _priority = 'medium')),
              chip('কম', _priority == 'low',
                  () => setState(() => _priority = 'low')),
            ],
          ),
          SectionTitle('Star rating'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              chip('সব', _minRating == 0, () => setState(() => _minRating = 0)),
              for (int s = 1; s <= 5; s++)
                chip('$s★+', _minRating == s,
                    () => setState(() => _minRating = s)),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _openFilter() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setSheet) {
            return SafeArea(
              child: SizedBox(
                height: MediaQuery.of(context).size.height * 0.85,
                child: Column(
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 12, 8, 0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          Text('Filter',
                              style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: kPrimary)),
                          IconButton(
                            icon: Icon(Icons.close),
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                        ],
                      ),
                    ),
                    Expanded(child: _filterPanel(setSheet)),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: ElevatedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('প্রশ্ন দেখো'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    if (mounted) setState(() {});
  }

  void _addQuestion() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => QuestionFormScreen(
          classNo: _classNo,
          division: _division,
          subject: _subject,
          chapter: _chapter.isEmpty
              ? chaptersFor(_subject, _classNo).first
              : _chapter,
          source: _sources.isEmpty
              ? sourcesForClass(_classNo).first
              : _sources.first,
          type: _type.isEmpty ? 'mcq' : _type,
          board: _boardsSel.isEmpty ? '' : _boardsSel.first,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Store.instance,
      builder: (BuildContext context, Widget? child) {
        final List<Question> list = _filtered;
        final int selectedCount = Store.instance.selectedIds.length;
        final bool wide = MediaQuery.of(context).size.width >= 900;
        final String subtitle = _classNo > 8
            ? '${className(_classNo)} · $_division'
            : className(_classNo);
        final Widget mainColumn = Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Column(
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          decoration: InputDecoration(
                            hintText: 'প্রশ্ন খুঁজো…',
                            prefixIcon: Icon(Icons.search, color: kMuted),
                            suffixIcon: wide
                                ? null
                                : IconButton(
                                    tooltip: 'Filter',
                                    icon: Icon(Icons.filter_list,
                                        color: kPrimary),
                                    onPressed: _openFilter,
                                  ),
                          ),
                          onChanged: (String v) => setState(() => _search = v),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: kAmber,
                          foregroundColor: kPrimary,
                          minimumSize: const Size(0, 50),
                        ),
                        onPressed: _addQuestion,
                        icon: Icon(Icons.add),
                        label: const Text('প্রশ্ন যোগ করো'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: <Widget>[
                        ChoiceChip(
                          label: const Text('সব ধরন'),
                          selected: _type.isEmpty,
                          selectedColor: kPrimary,
                          labelStyle: TextStyle(
                              color: _type.isEmpty ? Colors.white : kPrimary),
                          backgroundColor: kSurface,
                          side: BorderSide(color: kBorder),
                          onSelected: (_) => setState(() => _type = ''),
                        ),
                        ...questionTypes.entries.map(
                          (MapEntry<String, String> e) => ChoiceChip(
                            label: Text(e.value),
                            selected: _type == e.key,
                            selectedColor: kPrimary,
                            labelStyle: TextStyle(
                                color:
                                    _type == e.key ? Colors.white : kPrimary),
                            backgroundColor: kSurface,
                            side: BorderSide(color: kBorder),
                            onSelected: (_) => setState(() => _type = e.key),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text('মোট ${bnNum(list.length)}টি প্রশ্ন',
                              style: TextStyle(color: kMuted)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (list.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Row(
                  children: <Widget>[
                    Checkbox(
                      value: list.every((Question q) =>
                          Store.instance.selectedIds.contains(q.id)),
                      activeColor: kPrimary,
                      onChanged: (bool? v) {
                        if (v == true) {
                          Store.instance
                              .selectAll(list.map((Question q) => q.id));
                        } else {
                          Store.instance
                              .deselectAll(list.map((Question q) => q.id));
                        }
                      },
                    ),
                    const Expanded(child: Text('সব সিলেক্ট করো (এই তালিকার)')),
                    Icon(Icons.checklist, color: kMuted, size: 19),
                  ],
                ),
              ),
            Expanded(
              child: list.isEmpty
                  ? Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'এই filter-এ কোনো প্রশ্ন নেই।\n'
                          'Filter বদলে দেখো, অথবা “প্রশ্ন যোগ করো” দিয়ে নিজের প্রশ্ন যোগ করো।',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: kMuted, height: 1.5),
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                      itemCount: list.length,
                      itemBuilder: (BuildContext context, int i) {
                        return QuestionCard(
                          question: list[i],
                          number: i + 1,
                          selectable: true,
                        );
                      },
                    ),
            ),
            // Sticky সিলেক্ট বার — সবসময় visible, কিছুর নিচে ঢাকা পড়বে না।
            Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: kPrimary,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      '${bnNum(selectedCount)}টি সিলেক্ট করা',
                      style: TextStyle(
                          color: Colors.white, fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (selectedCount > 0)
                    IconButton(
                      tooltip: 'সিলেকশন মুছো',
                      icon: Icon(Icons.delete_outline, color: Colors.white),
                      onPressed: () => Store.instance.clearSelected(),
                    ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kAmber,
                      foregroundColor: kPrimary,
                      minimumSize: const Size(0, 44),
                    ),
                    onPressed: selectedCount == 0
                        ? null
                        : () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const SortScreen(),
                              ),
                            );
                          },
                    child: const Text('সেট তৈরি করুন →'),
                  ),
                ],
              ),
            ),
          ],
        );
        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(_subject, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(subtitle,
                    style: TextStyle(fontSize: 12, color: Colors.white70)),
              ],
            ),
            actions: <Widget>[
              if (!wide)
                IconButton(
                  tooltip: 'Filter',
                  icon: Icon(Icons.tune),
                  onPressed: _openFilter,
                ),
              IconButton(
                tooltip: 'প্র্যাকটিস',
                icon: Icon(Icons.play_circle_outline),
                onPressed: list.isEmpty
                    ? null
                    : () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => PracticeScreen(
                              title: '$_subject · প্র্যাকটিস',
                              questions: list,
                            ),
                          ),
                        );
                      },
              ),
            ],
          ),
          body: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SizedBox(
                      width: 300,
                      child: Card(
                        margin: const EdgeInsets.fromLTRB(16, 16, 0, 16),
                        child: _filterPanel((VoidCallback fn) {
                          fn();
                          setState(() {});
                        }),
                      ),
                    ),
                    Expanded(child: mainColumn),
                  ],
                )
              : mainColumn,
        );
      },
    );
  }
}

class QuestionCard extends StatelessWidget {
  const QuestionCard({
    super.key,
    required this.question,
    required this.number,
    this.selectable = false,
  });
  final Question question;
  final int number;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    final Question q = question;
    final bool selected = Store.instance.selectedIds.contains(q.id);
    const List<String> letters = <String>['ক', 'খ', 'গ', 'ঘ', 'ঙ'];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (selectable)
                  InkWell(
                    onTap: () => Store.instance.toggleSelected(q.id),
                    child: Container(
                      width: 24,
                      height: 24,
                      margin: const EdgeInsets.only(right: 10, top: 1),
                      decoration: BoxDecoration(
                        color: selected ? kAmber : kSurface,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(
                          color: selected ? kAmber : kBorder,
                          width: 2,
                        ),
                      ),
                      child: selected
                          ? Icon(Icons.check, size: 16, color: kPrimary)
                          : null,
                    ),
                  ),
                Expanded(
                  child: MathText(
                    '${bnNum(number)}. ${q.stem}',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: kInk,
                      height: 1.45,
                    ),
                  ),
                ),
                if (selectable && !q.id.startsWith('book-'))
                  PopupMenuButton<String>(
                    icon: Icon(Icons.more_vert, color: kMuted),
                    onSelected: (String v) async {
                      if (v == 'edit') {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => QuestionFormScreen(existing: q),
                          ),
                        );
                      } else if (v == 'delete') {
                        final bool? ok = await showDialog<bool>(
                          context: context,
                          builder: (BuildContext c) => AlertDialog(
                            title: const Text('প্রশ্ন মুছবে?'),
                            content: const Text(
                              'এই প্রশ্নটা মুছে যাবে। সেভ করা সেট থেকেও বাদ যাবে।',
                            ),
                            actions: <Widget>[
                              TextButton(
                                onPressed: () => Navigator.of(c).pop(false),
                                child: const Text('না'),
                              ),
                              TextButton(
                                onPressed: () => Navigator.of(c).pop(true),
                                child: const Text('হ্যাঁ, মুছো'),
                              ),
                            ],
                          ),
                        );
                        if (ok == true) {
                          await Store.instance.deleteQuestion(q.id);
                        }
                      }
                    },
                    itemBuilder: (BuildContext context) =>
                        const <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(
                        value: 'edit',
                        child: Text('Edit করো'),
                      ),
                      PopupMenuItem<String>(
                        value: 'delete',
                        child: Text('মুছে ফেলো'),
                      ),
                    ],
                  ),
              ],
            ),
            if (q.options.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: List<Widget>.generate(q.options.length, (int i) {
                  final String letter =
                      i < letters.length ? letters[i] : bnNum(i + 1);
                  return Container(
                    width: (MediaQuery.of(context).size.width - 110) / 2,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: kSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: MathText(
                      '$letter. ${q.options[i]}',
                      style: TextStyle(fontSize: 13, color: kInk),
                    ),
                  );
                }),
              ),
            ],
            if ((q.source == 'board' && q.board.isNotEmpty) ||
                q.source == 'akkharpatra' ||
                q.source == 'mahbub') ...<Widget>[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  q.source == 'akkharpatra' || q.source == 'mahbub'
                      ? (q.institution.isEmpty
                          ? (sourceNames[q.source] ?? q.source)
                          : '${sourceNames[q.source] ?? q.source} · ${q.institution}')
                      : (q.year.isEmpty
                          ? '${q.board} বোর্ড'
                          : '${q.board} বোর্ড · ${q.year}'),
                  textAlign: TextAlign.right,
                  style: TextStyle(fontSize: 12, color: kMuted),
                ),
              ),
            ],
            if (q.answer.isNotEmpty) AnswerToggle(answer: q.answer),
            QuestionMarks(question: q),
          ],
        ),
      ),
    );
  }
}

/// প্রতি প্রশ্নে reaction / priority / star — daricomma ধাঁচে, ফোনেই সেভ থাকে।
class QuestionMarks extends StatelessWidget {
  const QuestionMarks({super.key, required this.question});
  final Question question;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Store.instance,
      builder: (BuildContext context, Widget? child) {
        final Store store = Store.instance;
        final String reaction = store.reactions[question.id] ?? '';
        final String priority = store.priorities[question.id] ?? '';
        final int rating = store.ratings[question.id] ?? 0;
        Widget react(String value, IconData icon, String tip, Color color) {
          final bool on = reaction == value;
          return IconButton(
            tooltip: tip,
            visualDensity: VisualDensity.compact,
            icon: Icon(icon, size: 20, color: on ? color : kMuted),
            onPressed: () => store.setReaction(question.id, value),
          );
        }

        return Row(
          children: <Widget>[
            react('got', Icons.check_circle, 'পেরেছি', const Color(0xFF16A34A)),
            react('wrong', Icons.cancel, 'ভুল হয়েছে', const Color(0xFFDC2626)),
            react('doubt', Icons.help, 'সন্দেহ আছে', const Color(0xFFDB2777)),
            PopupMenuButton<String>(
              tooltip: 'গুরুত্ব (priority)',
              icon: Icon(Icons.flag,
                  size: 20,
                  color: priority == 'high'
                      ? const Color(0xFFDC2626)
                      : priority == 'medium'
                          ? kAmber
                          : priority == 'low'
                              ? const Color(0xFF2563EB)
                              : kMuted),
              onSelected: (String v) => store.setPriority(question.id, v),
              itemBuilder: (BuildContext context) =>
                  const <PopupMenuEntry<String>>[
                PopupMenuItem<String>(
                    value: 'high', child: Text('🔴 বেশি গুরুত্ব')),
                PopupMenuItem<String>(
                    value: 'medium', child: Text('🟡 মাঝারি গুরুত্ব')),
                PopupMenuItem<String>(
                    value: 'low', child: Text('🔵 কম গুরুত্ব')),
                PopupMenuItem<String>(value: '', child: Text('গুরুত্ব নেই')),
              ],
            ),
            PopupMenuButton<int>(
              tooltip: 'Star rating',
              icon: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(rating > 0 ? Icons.star : Icons.star_border,
                      size: 20, color: rating > 0 ? kAmber : kMuted),
                  if (rating > 0)
                    Text('$rating',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: kAmber)),
                ],
              ),
              onSelected: (int v) => store.setRating(question.id, v),
              itemBuilder: (BuildContext context) => <PopupMenuEntry<int>>[
                for (int s = 5; s >= 1; s--)
                  PopupMenuItem<int>(value: s, child: Text('${'★' * s} $s')),
                const PopupMenuItem<int>(value: 0, child: Text('Rating নেই')),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// নিজের প্রশ্ন যোগ / edit করার ফর্ম। উত্তর যোগ করা হয় না।
class QuestionFormScreen extends StatefulWidget {
  const QuestionFormScreen({
    super.key,
    this.existing,
    this.classNo = 9,
    this.division = '',
    this.subject = '',
    this.chapter = '',
    this.source = 'general',
    this.type = 'mcq',
    this.board = '',
  });
  final Question? existing;
  final int classNo;
  final String division;
  final String subject;
  final String chapter;
  final String source;
  final String type;
  final String board;

  @override
  State<QuestionFormScreen> createState() => _QuestionFormScreenState();
}

class _QuestionFormScreenState extends State<QuestionFormScreen> {
  late int _classNo;
  late String _division;
  late String _subject;
  late String _chapter;
  late String _source;
  late String _type;
  late String _board;
  final TextEditingController _stem = TextEditingController();
  final TextEditingController _year = TextEditingController();
  final TextEditingController _institution = TextEditingController();
  final List<TextEditingController> _options =
      List<TextEditingController>.generate(4, (_) => TextEditingController());

  @override
  void initState() {
    super.initState();
    final Question? e = widget.existing;
    _classNo = e?.classNo ?? widget.classNo;
    _division = e?.division ?? widget.division;
    if (_classNo > 8 && _division.isEmpty) _division = divisions.first;
    final List<String> subs = subjectsFor(_classNo, _division);
    _subject = e?.subject ?? widget.subject;
    if (!subs.contains(_subject)) _subject = subs.first;
    final List<String> chapters = chaptersFor(_subject, _classNo);
    _chapter = e?.chapter ?? widget.chapter;
    if (!chapters.contains(_chapter)) _chapter = chapters.first;
    _source = e?.source ?? widget.source;
    if (!sourcesForClass(_classNo).contains(_source)) {
      _source = sourcesForClass(_classNo).first;
    }
    _type = e?.type ?? widget.type;
    _board = e?.board ?? widget.board;
    if (!boards.contains(_board)) _board = boards.first;
    _stem.text = e?.stem ?? '';
    _year.text = e?.year ?? '';
    _institution.text = e?.institution ?? '';
    if (e != null) {
      for (int i = 0; i < 4 && i < e.options.length; i++) {
        _options[i].text = e.options[i];
      }
    }
  }

  @override
  void dispose() {
    _stem.dispose();
    _year.dispose();
    _institution.dispose();
    for (final TextEditingController c in _options) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final String stem = _stem.text.trim();
    if (stem.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('প্রশ্নটা লেখো')));
      return;
    }
    List<String> options = <String>[];
    if (_type == 'mcq') {
      options =
          _options.map((TextEditingController c) => c.text.trim()).toList();
      if (options.any((String o) => o.isEmpty)) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('MCQ-এর ৪টি অপশনই লেখো')));
        return;
      }
    }
    final Question q = Question(
      id: widget.existing?.id ?? Store.instance.newId(),
      classNo: _classNo,
      division: _classNo > 8 ? _division : '',
      subject: _subject,
      chapter: _chapter,
      source: _source,
      type: _type,
      stem: stem,
      options: options,
      board: _source == 'board' ? _board : '',
      year: _source == 'board' ? _year.text.trim() : '',
      institution: (_source == 'school' || _source == 'college')
          ? _institution.text.trim()
          : '',
    );
    if (widget.existing == null) {
      await Store.instance.addQuestion(q);
    } else {
      await Store.instance.updateQuestion(q);
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final List<String> subs = subjectsFor(_classNo, _division);
    final List<String> chapters = chaptersFor(_subject, _classNo);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.existing == null ? 'নতুন প্রশ্ন যোগ করো' : 'প্রশ্ন edit করো',
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          const SectionTitle('ক্লাস'),
          DropdownButtonFormField<int>(
            isExpanded: true,
            key: ValueKey<int>(_classNo),
            initialValue: _classNo,
            items: classOptions
                .map((int c) => DropdownMenuItem<int>(
                      value: c,
                      child: Text(className(c)),
                    ))
                .toList(),
            onChanged: (int? v) {
              if (v == null) return;
              setState(() {
                _classNo = v;
                if (_classNo <= 8) _division = '';
                if (_classNo > 8 && _division.isEmpty) {
                  _division = divisions.first;
                }
                final List<String> s = subjectsFor(_classNo, _division);
                if (!s.contains(_subject)) _subject = s.first;
                if (!sourcesForClass(_classNo).contains(_source)) {
                  _source = sourcesForClass(_classNo).first;
                }
              });
            },
          ),
          if (_classNo > 8) ...<Widget>[
            const SectionTitle('বিভাগ'),
            Wrap(
              spacing: 6,
              children: divisions.map((String d) {
                final bool on = _division == d;
                return ChoiceChip(
                  label: Text(d),
                  selected: on,
                  selectedColor: kPrimary,
                  labelStyle: TextStyle(color: on ? Colors.white : kPrimary),
                  backgroundColor: kSurface,
                  side: BorderSide(color: kBorder),
                  onSelected: (_) => setState(() {
                    _division = d;
                    final List<String> s = subjectsFor(_classNo, _division);
                    if (!s.contains(_subject)) _subject = s.first;
                  }),
                );
              }).toList(),
            ),
          ],
          const SectionTitle('বিষয়'),
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: ValueKey<String>('subject-$_subject'),
            initialValue: subs.contains(_subject) ? _subject : subs.first,
            items: subs
                .map(
                  (String s) =>
                      DropdownMenuItem<String>(value: s, child: Text(s)),
                )
                .toList(),
            onChanged: (String? v) {
              if (v == null) return;
              setState(() => _subject = v);
            },
          ),
          const SectionTitle('অধ্যায়'),
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: ValueKey<String>('chapter-$_chapter'),
            initialValue:
                chapters.contains(_chapter) ? _chapter : chapters.first,
            items: chapters
                .map(
                  (String s) =>
                      DropdownMenuItem<String>(value: s, child: Text(s)),
                )
                .toList(),
            onChanged: (String? v) {
              if (v == null) return;
              setState(() => _chapter = v);
            },
          ),
          if (_classNo > 8) ...<Widget>[
            const SectionTitle('প্রশ্নের উৎস'),
            Wrap(
              spacing: 6,
              children: sourcesForClass(_classNo).map((String s) {
                final bool on = _source == s;
                return ChoiceChip(
                  label: Text(sourceNames[s] ?? s),
                  selected: on,
                  selectedColor: kPrimary,
                  labelStyle: TextStyle(color: on ? Colors.white : kPrimary),
                  backgroundColor: kSurface,
                  side: BorderSide(color: kBorder),
                  onSelected: (_) => setState(() => _source = s),
                );
              }).toList(),
            ),
          ],
          if (_source == 'board') ...<Widget>[
            const SectionTitle('বোর্ডের নাম'),
            DropdownButtonFormField<String>(
              isExpanded: true,
              key: ValueKey<String>('board-$_board'),
              initialValue: _board,
              items: boards
                  .map(
                    (String b) => DropdownMenuItem<String>(
                      value: b,
                      child: Text('$b বোর্ড'),
                    ),
                  )
                  .toList(),
              onChanged: (String? v) {
                if (v == null) return;
                setState(() => _board = v);
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _year,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'সাল (চাইলে)',
                hintText: 'যেমন: ২০২৪',
              ),
            ),
          ],
          if (_source == 'school' || _source == 'college') ...<Widget>[
            const SizedBox(height: 10),
            TextField(
              controller: _institution,
              decoration: InputDecoration(
                labelText: _source == 'school'
                    ? 'স্কুলের নাম (চাইলে)'
                    : 'কলেজের নাম (চাইলে)',
              ),
            ),
          ],
          const SectionTitle('প্রশ্নের ধরন'),
          Wrap(
            spacing: 6,
            children: questionTypes.entries.map((MapEntry<String, String> e) {
              final bool on = _type == e.key;
              return ChoiceChip(
                label: Text(e.value),
                selected: on,
                selectedColor: kPrimary,
                labelStyle: TextStyle(color: on ? Colors.white : kPrimary),
                backgroundColor: kSurface,
                side: BorderSide(color: kBorder),
                onSelected: (_) => setState(() => _type = e.key),
              );
            }).toList(),
          ),
          const SectionTitle('প্রশ্ন'),
          TextField(
            controller: _stem,
            minLines: 2,
            maxLines: 6,
            decoration: const InputDecoration(hintText: 'প্রশ্নটা এখানে লেখো'),
          ),
          if (_type == 'mcq') ...<Widget>[
            const SectionTitle('অপশন (উত্তর দিতে হবে না)'),
            for (int i = 0; i < 4; i++) ...<Widget>[
              TextField(
                controller: _options[i],
                decoration: InputDecoration(
                  labelText: 'অপশন ${<String>['ক', 'খ', 'গ', 'ঘ'][i]}',
                ),
              ),
              const SizedBox(height: 10),
            ],
          ],
          const SizedBox(height: 8),
          ElevatedButton(onPressed: _save, child: const Text('প্রশ্ন সেভ করো')),
        ],
      ),
    );
  }
}

/// সিলেক্ট করা প্রশ্ন সাজানো + নাম দিয়ে সেট সেভ করা।
class SortScreen extends StatefulWidget {
  const SortScreen({super.key});
  @override
  State<SortScreen> createState() => _SortScreenState();
}

class _SortScreenState extends State<SortScreen> {
  late List<Question> _list;
  final TextEditingController _name = TextEditingController();

  @override
  void initState() {
    super.initState();
    _list = <Question>[];
    for (final String id in Store.instance.selectedIds) {
      final Question? q = Store.instance.questionById(id);
      if (q != null) _list.add(q);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _move(int index, int delta) {
    final int target = index + delta;
    if (target < 0 || target >= _list.length) return;
    setState(() {
      final Question q = _list.removeAt(index);
      _list.insert(target, q);
    });
  }

  Future<void> _save() async {
    final String name = _name.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('আগে সেটের নাম লেখো')));
      return;
    }
    if (_list.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('কোনো প্রশ্ন সিলেক্ট করা হয়নি')),
      );
      return;
    }
    await Store.instance.addSet(
      QuestionSet(
        id: Store.instance.newId(),
        name: name,
        questionIds: _list.map((Question q) => q.id).toList(),
        createdAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    Store.instance.clearSelected();
    exameliaTab.value = 3;
    if (mounted) {
      final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst);
      messenger.showSnackBar(SnackBar(content: Text('“$name” সেট সেভ হয়েছে')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('সেট সাজাও'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Shuffle (এলোমেলো সাজাও)',
            icon: Icon(Icons.shuffle),
            onPressed: _list.length < 2
                ? null
                : () => setState(() => _list.shuffle(Random())),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: TextField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'সেটের নাম *',
                hintText: 'যেমন: বাংলা মডেল টেস্ট ১',
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'মোট ${bnNum(_list.length)}টি প্রশ্ন · টেনে বা ↑ ↓ দিয়ে সাজাও',
                style: TextStyle(color: kMuted, fontSize: 12),
              ),
            ),
          ),
          Expanded(
            child: _list.isEmpty
                ? Center(
                    child: Text(
                      'কোনো প্রশ্ন সিলেক্ট করা হয়নি',
                      style: TextStyle(color: kMuted),
                    ),
                  )
                : ReorderableListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                    itemCount: _list.length,
                    onReorderItem: (int oldIndex, int newIndex) {
                      setState(() {
                        final Question q = _list.removeAt(oldIndex);
                        _list.insert(newIndex, q);
                      });
                    },
                    itemBuilder: (BuildContext context, int i) {
                      final Question q = _list[i];
                      return Card(
                        key: ValueKey<String>(q.id),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: kBg,
                            child: Text(
                              bnNum(i + 1),
                              style: TextStyle(
                                color: kPrimary,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          title: MathText(
                            q.stem,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: kInk),
                          ),
                          subtitle: q.source == 'board' && q.board.isNotEmpty
                              ? Text(
                                  '${q.board} বোর্ড${q.year.isEmpty ? '' : ' · ${q.year}'}')
                              : null,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              IconButton(
                                tooltip: 'উপরে',
                                icon: Icon(Icons.arrow_upward, size: 18),
                                onPressed: () => _move(i, -1),
                              ),
                              IconButton(
                                tooltip: 'নিচে',
                                icon: Icon(
                                  Icons.arrow_downward,
                                  size: 18,
                                ),
                                onPressed: () => _move(i, 1),
                              ),
                              IconButton(
                                tooltip: 'বাদ দাও',
                                icon: Icon(Icons.close, size: 18),
                                onPressed: () {
                                  setState(() => _list.removeAt(i));
                                  Store.instance.selectedIds.remove(q.id);
                                },
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: OutlinedButton.icon(
              onPressed: _list.isEmpty
                  ? null
                  : () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => PaperPreviewScreen(
                            title: _name.text.trim().isEmpty
                                ? 'প্রশ্নপত্র'
                                : _name.text.trim(),
                            questions: List<Question>.of(_list),
                          ),
                        ),
                      );
                    },
              icon: Icon(Icons.description_outlined),
              label: const Text('A4 প্রশ্নপত্র দেখুন'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: ElevatedButton(
              onPressed: _save,
              child: const Text('সেট সেভ করো'),
            ),
          ),
        ],
      ),
    );
  }
}

class SavedTab extends StatefulWidget {
  const SavedTab({super.key});
  @override
  State<SavedTab> createState() => _SavedTabState();
}

class _SavedTabState extends State<SavedTab> {
  String _sort = 'newest'; // newest / oldest / az / za

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Store.instance,
      builder: (BuildContext context, Widget? child) {
        final List<QuestionSet> sets =
            List<QuestionSet>.of(Store.instance.sets);
        sets.sort((QuestionSet a, QuestionSet b) {
          if (_sort == 'oldest') return a.createdAt.compareTo(b.createdAt);
          if (_sort == 'az') return a.name.compareTo(b.name);
          if (_sort == 'za') return b.name.compareTo(a.name);
          return b.createdAt.compareTo(a.createdAt);
        });
        if (sets.isEmpty) {
          return Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'এখনো কোনো সেট সেভ করা হয়নি।\n'
                '“সেট বানাও” ট্যাব থেকে প্রশ্ন সিলেক্ট করে প্রথম সেটটা বানাও।',
                textAlign: TextAlign.center,
                style: TextStyle(color: kMuted, height: 1.5),
              ),
            ),
          );
        }
        return Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Row(
                children: <Widget>[
                  Icon(Icons.folder_special, color: kPrimary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('সেভ করা সেট (${bnNum(sets.length)}টি)',
                        style: TextStyle(
                            fontWeight: FontWeight.w800, color: kPrimary)),
                  ),
                  DropdownButton<String>(
                    value: _sort,
                    underline: const SizedBox.shrink(),
                    items: const <DropdownMenuItem<String>>[
                      DropdownMenuItem<String>(
                          value: 'newest', child: Text('নতুন আগে')),
                      DropdownMenuItem<String>(
                          value: 'oldest', child: Text('পুরনো আগে')),
                      DropdownMenuItem<String>(
                          value: 'az', child: Text('নাম A–Z')),
                      DropdownMenuItem<String>(
                          value: 'za', child: Text('নাম Z–A')),
                    ],
                    onChanged: (String? v) =>
                        setState(() => _sort = v ?? 'newest'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: sets.length,
                itemBuilder: (BuildContext context, int i) {
                  final QuestionSet set = sets[i];
                  final int count = Store.instance.questionsOfSet(set).length;
                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: Color(0xFFFFF1D6),
                        child: Icon(Icons.folder_open, color: kPrimary),
                      ),
                      title: Text(
                        set.name,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: kPrimary,
                        ),
                      ),
                      subtitle:
                          Text('${bnNum(count)}টি প্রশ্ন · ফোনেই সেভ আছে'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          IconButton(
                            tooltip: 'Duplicate (কপি বানাও)',
                            icon: Icon(Icons.copy, color: kMuted, size: 20),
                            onPressed: () async {
                              await Store.instance.duplicateSet(set);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                      content: Text(
                                          '“${set.name}” এর কপি সেভ হয়েছে')),
                                );
                              }
                            },
                          ),
                          IconButton(
                            tooltip: 'প্র্যাকটিস',
                            icon: Icon(Icons.play_circle_outline,
                                color: kPrimary),
                            onPressed: count == 0
                                ? null
                                : () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => PracticeScreen(
                                          title: set.name,
                                          questions: Store.instance
                                              .questionsOfSet(set),
                                        ),
                                      ),
                                    );
                                  },
                          ),
                        ],
                      ),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => SetViewScreen(set: set),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class SetViewScreen extends StatelessWidget {
  const SetViewScreen({super.key, required this.set});
  final QuestionSet set;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Store.instance,
      builder: (BuildContext context, Widget? child) {
        final List<Question> list = Store.instance.questionsOfSet(set);
        return Scaffold(
          appBar: AppBar(
            title: Text(set.name),
            actions: <Widget>[
              IconButton(
                tooltip: 'সেট মুছো',
                icon: Icon(Icons.delete_outline),
                onPressed: () async {
                  final bool? ok = await showDialog<bool>(
                    context: context,
                    builder: (BuildContext c) => AlertDialog(
                      title: const Text('সেট মুছবে?'),
                      content: Text('“${set.name}” সেটটা মুছে যাবে।'),
                      actions: <Widget>[
                        TextButton(
                          onPressed: () => Navigator.of(c).pop(false),
                          child: const Text('না'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.of(c).pop(true),
                          child: const Text('হ্যাঁ, মুছো'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true) {
                    await Store.instance.deleteSet(set.id);
                    if (context.mounted) Navigator.of(context).pop();
                  }
                },
              ),
            ],
          ),
          body: Column(
            children: <Widget>[
              Expanded(
                child: list.isEmpty
                    ? Center(
                        child: Text(
                          'এই সেটে এখন কোনো প্রশ্ন নেই',
                          style: TextStyle(color: kMuted),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: list.length,
                        itemBuilder: (BuildContext context, int i) {
                          return QuestionCard(question: list[i], number: i + 1);
                        },
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: list.isEmpty
                            ? null
                            : () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => PaperPreviewScreen(
                                      title: set.name,
                                      questions: list,
                                    ),
                                  ),
                                );
                              },
                        icon: Icon(Icons.description_outlined),
                        label: const Text('A4 প্রশ্নপত্র'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: list.isEmpty
                            ? null
                            : () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => AnswerKeyScreen(
                                      title: set.name,
                                      questions: list,
                                    ),
                                  ),
                                );
                              },
                        icon: Icon(Icons.fact_check_outlined),
                        label: const Text('উত্তরমালা'),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: ElevatedButton(
                  onPressed: list.isEmpty
                      ? null
                      : () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => PracticeScreen(
                                title: set.name,
                                questions: list,
                              ),
                            ),
                          );
                        },
                  child: const Text('এই সেট প্র্যাকটিস করো'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class PracticeTab extends StatelessWidget {
  const PracticeTab({super.key});
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Store.instance,
      builder: (BuildContext context, Widget? child) {
        final List<QuestionSet> sets = Store.instance.sets;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            const SectionTitle('অধ্যায় থেকে প্র্যাকটিস'),
            Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: kBg,
                  child: Icon(Icons.menu_book, color: kPrimary),
                ),
                title: Text(
                  'ক্লাস ও বিষয় বেছে প্র্যাকটিস',
                  style:
                      TextStyle(fontWeight: FontWeight.w700, color: kPrimary),
                ),
                subtitle: const Text(
                  'filter করে প্রশ্নের তালিকা থেকে প্র্যাকটিস শুরু করো',
                ),
                trailing: Icon(Icons.chevron_right, color: kMuted),
                onTap: () => exameliaTab.value = 0,
              ),
            ),
            const SectionTitle('সেভ করা সেট থেকে প্র্যাকটিস'),
            if (sets.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'এখনো কোনো সেট সেভ করা হয়নি।',
                  style: TextStyle(color: kMuted),
                ),
              ),
            ...sets.map((QuestionSet set) {
              final int count = Store.instance.questionsOfSet(set).length;
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Color(0xFFFFF1D6),
                    child: Icon(Icons.play_arrow, color: kPrimary),
                  ),
                  title: Text(
                    set.name,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: kPrimary,
                    ),
                  ),
                  subtitle: Text('${bnNum(count)}টি প্রশ্ন'),
                  onTap: count == 0
                      ? null
                      : () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => PracticeScreen(
                                title: set.name,
                                questions: Store.instance.questionsOfSet(set),
                              ),
                            ),
                          );
                        },
                ),
              );
            }),
          ],
        );
      },
    );
  }
}

/// প্র্যাকটিস: অপশনে ট্যাপ করে উত্তর বেছে নেওয়া যায়।
/// উত্তর/সঠিক-ভুল/নম্বর কিছুই দেখানো হয় না (আপাতত উত্তর নেই)।
class PracticeScreen extends StatefulWidget {
  const PracticeScreen({
    super.key,
    required this.title,
    required this.questions,
  });
  final String title;
  final List<Question> questions;

  @override
  State<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends State<PracticeScreen> {
  final Map<String, int> _answers = <String, int>{};
  final Set<String> _done = <String>{};

  String get _feedbackSummary {
    int right = 0;
    int wrong = 0;
    for (final Question q in widget.questions) {
      final int? c = correctOptionIndex(q);
      if (c == null || !_answers.containsKey(q.id)) continue;
      if (_answers[q.id] == c) {
        right++;
      } else {
        wrong++;
      }
    }
    if (right + wrong == 0) return '';
    return 'সঠিক ${bnNum(right)} · ভুল ${bnNum(wrong)}';
  }

  int get _answeredCount {
    int n = 0;
    for (final Question q in widget.questions) {
      if (_answers.containsKey(q.id) || _done.contains(q.id)) n++;
    }
    return n;
  }

  @override
  Widget build(BuildContext context) {
    const List<String> letters = <String>['ক', 'খ', 'গ', 'ঘ', 'ঙ'];
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: <Widget>[
          Container(
            margin: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: kPrimary,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'উত্তর দিয়েছ ${bnNum(_answeredCount)} / '
                    '${bnNum(widget.questions.length)}টি'
                    '${_feedbackSummary.isEmpty ? '' : ' · $_feedbackSummary'}',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    _answers.clear();
                    _done.clear();
                  }),
                  child: Text(
                    'আবার শুরু',
                    style: TextStyle(color: kAmber),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: widget.questions.isEmpty
                ? Center(
                    child: Text(
                      'প্র্যাকটিস করার মতো প্রশ্ন নেই',
                      style: TextStyle(color: kMuted),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: widget.questions.length,
                    itemBuilder: (BuildContext context, int i) {
                      final Question q = widget.questions[i];
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(13),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              MathText(
                                '${bnNum(i + 1)}. ${q.stem}',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: kInk,
                                  height: 1.45,
                                ),
                              ),
                              if (q.options.isNotEmpty) ...<Widget>[
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: List<Widget>.generate(
                                    q.options.length,
                                    (int j) {
                                      final bool on = _answers[q.id] == j;
                                      final int? correct =
                                          correctOptionIndex(q);
                                      final bool answered =
                                          _answers.containsKey(q.id);
                                      final bool isCorrectOpt =
                                          answered && correct == j;
                                      final bool isWrongPick =
                                          on && correct != null && correct != j;
                                      final String letter = j < letters.length
                                          ? letters[j]
                                          : bnNum(j + 1);
                                      return InkWell(
                                        borderRadius: BorderRadius.circular(10),
                                        onTap: () =>
                                            setState(() => _answers[q.id] = j),
                                        child: Container(
                                          width: (MediaQuery.of(context)
                                                      .size
                                                      .width -
                                                  84) /
                                              2,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 9,
                                          ),
                                          decoration: BoxDecoration(
                                            color: isCorrectOpt
                                                ? const Color(0xFFDCFCE7)
                                                : isWrongPick
                                                    ? const Color(0xFFFEE2E2)
                                                    : on
                                                        ? kAmberSoft
                                                        : kSoft,
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                            border: Border.all(
                                              color: isCorrectOpt
                                                  ? const Color(0xFF16A34A)
                                                  : isWrongPick
                                                      ? const Color(0xFFDC2626)
                                                      : on
                                                          ? kAmber
                                                          : kBorder,
                                              width: on || isCorrectOpt ? 2 : 1,
                                            ),
                                          ),
                                          child: Row(
                                            children: <Widget>[
                                              Expanded(
                                                child: MathText(
                                                  '$letter. ${q.options[j]}',
                                                  style: TextStyle(
                                                    fontSize: 13,
                                                    color: kInk,
                                                    fontWeight: on
                                                        ? FontWeight.w800
                                                        : FontWeight.normal,
                                                  ),
                                                ),
                                              ),
                                              if (isCorrectOpt)
                                                const Icon(Icons.check_circle,
                                                    size: 17,
                                                    color: Color(0xFF16A34A)),
                                              if (isWrongPick)
                                                const Icon(Icons.cancel,
                                                    size: 17,
                                                    color: Color(0xFFDC2626)),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ] else ...<Widget>[
                                const SizedBox(height: 8),
                                Row(
                                  children: <Widget>[
                                    Checkbox(
                                      value: _done.contains(q.id),
                                      activeColor: kAmber,
                                      checkColor: kPrimary,
                                      onChanged: (bool? v) {
                                        setState(() {
                                          if (v == true) {
                                            _done.add(q.id);
                                          } else {
                                            _done.remove(q.id);
                                          }
                                        });
                                      },
                                    ),
                                    Expanded(
                                      child: Text(
                                        'খাতায় লিখে প্র্যাকটিস শেষ',
                                        style: TextStyle(color: kPrimary),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              if (_answers.containsKey(q.id) &&
                                  correctOptionIndex(q) != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Text(
                                    _answers[q.id] == correctOptionIndex(q)
                                        ? '✓ সঠিক উত্তর!'
                                        : '✗ ভুল হয়েছে, সঠিকটা সবুজে দেখানো হয়েছে।',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: _answers[q.id] ==
                                              correctOptionIndex(q)
                                          ? const Color(0xFF16A34A)
                                          : const Color(0xFFDC2626),
                                    ),
                                  ),
                                ),
                              if (q.answer.isNotEmpty)
                                AnswerToggle(answer: q.answer),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// উত্তর দেখুন/লুকান — বইয়ের উত্তর থাকলেই আসে।
class AnswerToggle extends StatefulWidget {
  const AnswerToggle({super.key, required this.answer});
  final String answer;
  @override
  State<AnswerToggle> createState() => _AnswerToggleState();
}

class _AnswerToggleState extends State<AnswerToggle> {
  bool _show = false;
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        TextButton.icon(
          onPressed: () => setState(() => _show = !_show),
          icon: Icon(_show ? Icons.visibility_off : Icons.visibility,
              size: 17, color: kPrimary),
          label: Text(_show ? 'উত্তর লুকান' : 'উত্তর দেখুন',
              style: TextStyle(color: kPrimary, fontWeight: FontWeight.w700)),
        ),
        if (_show)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: kAmberSoft,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: kAmber),
            ),
            // পূর্ণ সমাধান লম্বা হতে পারে — বাক্সের ভেতরেই স্ক্রল হবে।
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 340),
              child: SingleChildScrollView(
                child: MathText('উত্তর: ${widget.answer}',
                    style: TextStyle(color: kInk, height: 1.45)),
              ),
            ),
          ),
      ],
    );
  }
}

/// A4 প্রশ্নপত্র preview — পৃষ্ঠা অনুযায়ী ভাগ, header editable ও সেভ থাকে।
class PaperPreviewScreen extends StatefulWidget {
  const PaperPreviewScreen({
    super.key,
    required this.title,
    required this.questions,
  });
  final String title;
  final List<Question> questions;
  @override
  State<PaperPreviewScreen> createState() => _PaperPreviewScreenState();
}

class _PaperPreviewScreenState extends State<PaperPreviewScreen> {
  // Header-এর default লেখা — user edit করলে সেভ হয়ে থাকে।
  final Map<String, String> _header = <String, String>{
    'institution': 'প্রতিষ্ঠানের নাম',
    'exam': 'মডেল টেস্ট',
    'subject': 'বিষয়: গণিত',
    'classLine': 'শ্রেণি: SSC',
    'time': 'সময়: ৩ ঘণ্টা',
    'marks': 'পূর্ণমান: ১০০',
    'date': 'তারিখ: ',
    'instructions': 'নির্দেশনা: সব প্রশ্নের উত্তর দাও।',
  };
  final Map<String, bool> _showLine = <String, bool>{
    'institution': true,
    'exam': true,
    'subject': true,
    'classLine': true,
    'time': true,
    'marks': true,
    'date': false,
    'instructions': false,
  };
  bool _showAnswers = false;

  @override
  void initState() {
    super.initState();
    _loadHeader();
  }

  Future<void> _loadHeader() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    bool changed = false;
    for (final String k in _header.keys.toList()) {
      final String? v = prefs.getString('examelia_header_$k');
      if (v != null && v.isNotEmpty) {
        _header[k] = v;
        changed = true;
      }
      final bool? s = prefs.getBool('examelia_header_show_$k');
      if (s != null) {
        _showLine[k] = s;
        changed = true;
      }
    }
    if (changed && mounted) setState(() {});
  }

  Future<void> _editHeader() async {
    final Map<String, TextEditingController> ctrls = _header.map(
        (String k, String v) => MapEntry<String, TextEditingController>(
            k, TextEditingController(text: v)));
    const Map<String, String> labels = <String, String>{
      'institution': 'প্রতিষ্ঠানের নাম',
      'exam': 'পরীক্ষার নাম',
      'subject': 'বিষয়',
      'classLine': 'শ্রেণি',
      'time': 'সময়',
      'marks': 'পূর্ণমান',
      'date': 'তারিখ',
      'instructions': 'নির্দেশনা',
    };
    final Map<String, bool> showDraft = Map<String, bool>.of(_showLine);
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext c) => AlertDialog(
        title: const Text('প্রশ্নপত্রের header'),
        content: StatefulBuilder(
          builder: (BuildContext context, StateSetter setDlg) {
            return SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: labels.entries
                    .map(
                      (MapEntry<String, String> e) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: TextField(
                                controller: ctrls[e.key],
                                decoration: InputDecoration(labelText: e.value),
                              ),
                            ),
                            Switch(
                              value: showDraft[e.key] ?? true,
                              activeThumbColor: kPrimary,
                              onChanged: (bool v) =>
                                  setDlg(() => showDraft[e.key] = v),
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
              ),
            );
          },
        ),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.of(c).pop(false),
              child: const Text('বাতিল')),
          TextButton(
              onPressed: () => Navigator.of(c).pop(true),
              child: const Text('সেভ করো')),
        ],
      ),
    );
    if (ok == true) {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      for (final String k in _header.keys) {
        _header[k] = ctrls[k]!.text.trim();
        _showLine[k] = showDraft[k] ?? true;
        await prefs.setString('examelia_header_$k', _header[k]!);
        await prefs.setBool('examelia_header_show_$k', _showLine[k]!);
      }
      if (mounted) setState(() {});
    }
    for (final TextEditingController c in ctrls.values) {
      c.dispose();
    }
  }

  /// A4 পৃষ্ঠায় যতটুকু আটে ততটুকু — লেখার দৈর্ঘ্য ধরে পৃষ্ঠা ভাগ।
  List<List<Question>> get _pages {
    final List<List<Question>> pages = <List<Question>>[];
    List<Question> cur = <Question>[];
    int used = 0;
    const int capacity = 2400; // এক A4 পৃষ্ঠার আনুমানিক ধারণক্ষমতা (অক্ষর)
    for (final Question q in widget.questions) {
      int cost = q.stem.length + 60;
      for (final String o in q.options) {
        cost += o.length + 12;
      }
      if (_showAnswers && q.answer.isNotEmpty) cost += q.answer.length + 20;
      if (cur.isNotEmpty && used + cost > capacity) {
        pages.add(cur);
        cur = <Question>[];
        used = 0;
      }
      cur.add(q);
      used += cost;
    }
    if (cur.isNotEmpty) pages.add(cur);
    return pages.isEmpty ? <List<Question>>[<Question>[]] : pages;
  }

  @override
  Widget build(BuildContext context) {
    final List<List<Question>> pages = _pages;
    const List<String> letters = <String>['ক', 'খ', 'গ', 'ঘ', 'ঙ'];
    int serial = 0;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: <Widget>[
          IconButton(
            tooltip: 'Header edit',
            icon: Icon(Icons.edit_note),
            onPressed: _editHeader,
          ),
          IconButton(
            tooltip: _showAnswers ? 'উত্তর লুকান' : 'উত্তর দেখুন',
            icon: Icon(_showAnswers ? Icons.visibility_off : Icons.visibility),
            onPressed: () => setState(() => _showAnswers = !_showAnswers),
          ),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: pages.length,
        itemBuilder: (BuildContext context, int pi) {
          final List<Question> page = pages[pi];
          final int startSerial = serial;
          serial += page.length;
          return Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 794),
              margin: const EdgeInsets.only(bottom: 20),
              padding: const EdgeInsets.fromLTRB(40, 36, 40, 30),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(4),
                boxShadow: const <BoxShadow>[
                  BoxShadow(
                      color: Color(0x22000000),
                      blurRadius: 10,
                      offset: Offset(0, 3)),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (pi == 0) ...<Widget>[
                    if (_showLine['institution']!)
                      Text(_header['institution']!,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: Colors.black)),
                    if (_showLine['exam']!) ...<Widget>[
                      const SizedBox(height: 4),
                      Text(_header['exam']!,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: Colors.black)),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Text(_showLine['subject']! ? _header['subject']! : '',
                            style: TextStyle(color: Colors.black)),
                        Text(
                            _showLine['classLine']!
                                ? _header['classLine']!
                                : '',
                            style: TextStyle(color: Colors.black)),
                      ],
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Text(_showLine['time']! ? _header['time']! : '',
                            style: TextStyle(color: Colors.black)),
                        Text(_showLine['marks']! ? _header['marks']! : '',
                            style: TextStyle(color: Colors.black)),
                      ],
                    ),
                    if (_showLine['date']!)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(_header['date']!,
                            style: TextStyle(color: Colors.black)),
                      ),
                    Divider(color: Colors.black, thickness: 1.2),
                    if (_showLine['instructions']!) ...<Widget>[
                      Text(_header['instructions']!,
                          style: TextStyle(
                              color: Colors.black,
                              fontStyle: FontStyle.italic)),
                      const SizedBox(height: 6),
                    ],
                    const SizedBox(height: 8),
                  ],
                  ...List<Widget>.generate(page.length, (int i) {
                    final Question q = page[i];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Expanded(
                                child: MathText(
                                  '${bnNum(startSerial + i + 1)}. ${q.stem}',
                                  style: TextStyle(
                                      fontSize: 14.5,
                                      color: Colors.black,
                                      height: 1.5),
                                ),
                              ),
                              if (q.source == 'board' && q.board.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(left: 8),
                                  child: Text(
                                    q.year.isEmpty
                                        ? '${q.board} বোর্ড'
                                        : '${q.board} বোর্ড · ${q.year}',
                                    style:
                                        TextStyle(fontSize: 11, color: kMuted),
                                  ),
                                ),
                            ],
                          ),
                          if (q.options.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 18,
                              runSpacing: 4,
                              children: List<Widget>.generate(
                                q.options.length,
                                (int j) => SizedBox(
                                  width: 300,
                                  child: MathText(
                                    '${j < letters.length ? letters[j] : bnNum(j + 1)}. ${q.options[j]}',
                                    style: TextStyle(
                                        fontSize: 13.5, color: Colors.black),
                                  ),
                                ),
                              ),
                            ),
                          ],
                          if (_showAnswers && q.answer.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: MathText('উত্তর: ${q.answer}',
                                  style: TextStyle(
                                      fontSize: 13.5,
                                      color: Colors.black,
                                      fontWeight: FontWeight.w600)),
                            ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 10),
                  Text('পৃষ্ঠা ${bnNum(pi + 1)} / ${bnNum(pages.length)}',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11, color: kMuted)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// উত্তরমালা — সেটের যেসব প্রশ্নের উত্তর আছে শুধু সেগুলো।
class AnswerKeyScreen extends StatelessWidget {
  const AnswerKeyScreen({
    super.key,
    required this.title,
    required this.questions,
  });
  final String title;
  final List<Question> questions;

  @override
  Widget build(BuildContext context) {
    final List<Question> withAnswers =
        questions.where((Question q) => q.answer.isNotEmpty).toList();
    return Scaffold(
      appBar: AppBar(title: Text('$title · উত্তরমালা')),
      body: withAnswers.isEmpty
          ? Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'এই সেটের কোনো প্রশ্নের উত্তর বইয়ে দেওয়া নেই।',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: kMuted, height: 1.5),
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: withAnswers.length,
              itemBuilder: (BuildContext context, int i) {
                final Question q = withAnswers[i];
                final int n = questions.indexOf(q) + 1;
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(13),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        MathText('${bnNum(n)}. ${q.stem}',
                            style: TextStyle(color: kInk, height: 1.45)),
                        const SizedBox(height: 6),
                        MathText('উত্তর: ${q.answer}',
                            style: TextStyle(
                                color: kInk,
                                fontWeight: FontWeight.w700,
                                height: 1.45)),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

// ---------------------------------------------------------------------------
// v4: Settings, Search, Auto-question, Self-test (daricomma ধাঁচে, offline)
// ---------------------------------------------------------------------------

/// হোম/সেট ট্যাবের উপরে দ্রুত যাওয়ার আইকন কার্ড।
class QuickActions extends StatelessWidget {
  const QuickActions({super.key});

  @override
  Widget build(BuildContext context) {
    Widget item(IconData icon, String label, Color color, Widget screen) {
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => screen),
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
            decoration: BoxDecoration(
              color: kSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: kBorder),
            ),
            child: Column(
              children: <Widget>[
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: color, size: 21),
                ),
                const SizedBox(height: 6),
                Text(label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: kInk)),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
      child: Row(
        children: <Widget>[
          item(Icons.search, 'প্রশ্ন খুঁজো', const Color(0xFF2563EB),
              const SearchScreen()),
          const SizedBox(width: 8),
          item(Icons.auto_awesome, 'Auto প্রশ্ন', const Color(0xFFDB2777),
              const AutoQuestionScreen()),
          const SizedBox(width: 8),
          item(Icons.timer, 'Self Test', const Color(0xFFEA580C),
              const SelfTestSetupScreen()),
          const SizedBox(width: 8),
          item(Icons.settings, 'Settings', kPrimary, const SettingsScreen()),
        ],
      ),
    );
  }
}

/// Settings — ফন্ট ছোট-বড়, White / Dark / AMOLED mode।
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Store.instance,
      builder: (BuildContext context, Widget? child) {
        final Store store = Store.instance;
        Widget themeTile(
            String value, String title, String sub, IconData icon) {
          final bool on = store.themeName == value;
          return Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: on ? kAmberSoft : kSoft,
                child: Icon(icon, color: on ? kAmber : kPrimary),
              ),
              title: Text(title,
                  style: TextStyle(fontWeight: FontWeight.w700, color: kInk)),
              subtitle: Text(sub),
              trailing: on
                  ? Icon(Icons.check_circle, color: kPrimary)
                  : Icon(Icons.circle_outlined, color: kMuted),
              onTap: () => store.setTheme(value),
            ),
          );
        }

        return Scaffold(
          appBar: AppBar(title: const Text('Settings')),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: <Widget>[
                  SectionTitle('Theme (রঙের mode)'),
                  themeTile(
                      'white',
                      'White mode',
                      'নরম cream পটভূমি, দিনের বেলা পড়ার জন্য',
                      Icons.light_mode),
                  themeTile('dark', 'Dark mode', 'গাঢ় সবুজ-কালো, চোখে আরাম',
                      Icons.dark_mode),
                  themeTile('amoled', 'AMOLED mode',
                      'একদম কালো, ব্যাটারি সাশ্রয়ী', Icons.brightness_1),
                  SectionTitle('ফন্টের আকার'),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              IconButton(
                                tooltip: 'ফন্ট ছোট করো',
                                icon: const Icon(Icons.text_decrease),
                                onPressed: () =>
                                    store.setFontScale(store.fontScale - 0.05),
                              ),
                              Expanded(
                                child: Slider(
                                  value: store.fontScale,
                                  min: 0.85,
                                  max: 1.35,
                                  divisions: 10,
                                  activeColor: kPrimary,
                                  label: '${(store.fontScale * 100).round()}%',
                                  onChanged: (double v) =>
                                      store.setFontScale(v),
                                ),
                              ),
                              IconButton(
                                tooltip: 'ফন্ট বড় করো',
                                icon: const Icon(Icons.text_increase),
                                onPressed: () =>
                                    store.setFontScale(store.fontScale + 0.05),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          MathText(
                            'নমুনা: x² + 1/x² = 7 হলে, x³ + 1/x³ এর মান কত? '
                            '√(16/9) আর 5/√3',
                            style: TextStyle(fontSize: 15, color: kInk),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SectionTitle('প্রশ্নপত্র'),
                  Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: kSoft,
                        child: Icon(Icons.edit_note, color: kPrimary),
                      ),
                      title: Text('Header edit করো',
                          style: TextStyle(
                              fontWeight: FontWeight.w700, color: kInk)),
                      subtitle: const Text(
                          'প্রতিষ্ঠান, পরীক্ষা, বিষয়, সময়, পূর্ণমান, তারিখ, নির্দেশনা — কোন লাইন দেখাবে বেছে নাও'),
                      trailing: Icon(Icons.chevron_right, color: kMuted),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                            builder: (_) => const HeaderEditorScreen()),
                      ),
                    ),
                  ),
                  SectionTitle('Examelia সম্পর্কে'),
                  Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: kAmberSoft,
                        child: Icon(Icons.school, color: kAmber),
                      ),
                      title: Text('Examelia',
                          style: TextStyle(
                              fontWeight: FontWeight.w700, color: kInk)),
                      subtitle: const Text(
                          'Offline প্রশ্ন সেট বানানো ও প্র্যাকটিস অ্যাপ। '
                          'Login লাগে না, সব তথ্য এই ফোনেই থাকে।'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Header editor — লাইন toggle + live preview।
class HeaderEditorScreen extends StatefulWidget {
  const HeaderEditorScreen({super.key});
  @override
  State<HeaderEditorScreen> createState() => _HeaderEditorScreenState();
}

class _HeaderEditorScreenState extends State<HeaderEditorScreen> {
  static const Map<String, String> _labels = <String, String>{
    'institution': 'প্রতিষ্ঠানের নাম',
    'exam': 'পরীক্ষার নাম',
    'subject': 'বিষয়',
    'classLine': 'শ্রেণি',
    'time': 'সময়',
    'marks': 'পূর্ণমান',
    'date': 'তারিখ',
    'instructions': 'নির্দেশনা',
  };
  static const Map<String, String> _defaults = <String, String>{
    'institution': 'প্রতিষ্ঠানের নাম',
    'exam': 'মডেল টেস্ট',
    'subject': 'বিষয়: গণিত',
    'classLine': 'শ্রেণি: SSC',
    'time': 'সময়: ৩ ঘণ্টা',
    'marks': 'পূর্ণমান: ১০০',
    'date': 'তারিখ: ',
    'instructions': 'নির্দেশনা: সব প্রশ্নের উত্তর দাও।',
  };
  final Map<String, TextEditingController> _ctrls =
      <String, TextEditingController>{};
  final Map<String, bool> _show = <String, bool>{
    'institution': true,
    'exam': true,
    'subject': true,
    'classLine': true,
    'time': true,
    'marks': true,
    'date': false,
    'instructions': false,
  };

  @override
  void initState() {
    super.initState();
    for (final String k in _labels.keys) {
      _ctrls[k] = TextEditingController(text: _defaults[k]);
    }
    _load();
  }

  Future<void> _load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    for (final String k in _labels.keys) {
      final String? v = prefs.getString('examelia_header_$k');
      if (v != null && v.isNotEmpty) _ctrls[k]!.text = v;
      final bool? s = prefs.getBool('examelia_header_show_$k');
      if (s != null) _show[k] = s;
    }
    if (mounted) setState(() {});
  }

  Future<void> _save() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    for (final String k in _labels.keys) {
      await prefs.setString('examelia_header_$k', _ctrls[k]!.text.trim());
      await prefs.setBool('examelia_header_show_$k', _show[k]!);
    }
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Header সেভ হয়েছে')));
    }
  }

  @override
  void dispose() {
    for (final TextEditingController c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    String val(String k) => _show[k]! ? _ctrls[k]!.text : '';
    return Scaffold(
      appBar: AppBar(title: const Text('Header edit')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              SectionTitle('Live preview'),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: kBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (_show['institution']!)
                      Text(val('institution'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: Colors.black)),
                    if (_show['exam']!)
                      Text(val('exam'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: Colors.black)),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Text(val('subject'),
                            style: const TextStyle(color: Colors.black)),
                        Text(val('classLine'),
                            style: const TextStyle(color: Colors.black)),
                      ],
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Text(val('time'),
                            style: const TextStyle(color: Colors.black)),
                        Text(val('marks'),
                            style: const TextStyle(color: Colors.black)),
                      ],
                    ),
                    if (_show['date']!)
                      Text(val('date'),
                          style: const TextStyle(color: Colors.black)),
                    const Divider(color: Colors.black, thickness: 1.2),
                    if (_show['instructions']!)
                      Text(val('instructions'),
                          style: const TextStyle(
                              color: Colors.black,
                              fontStyle: FontStyle.italic)),
                  ],
                ),
              ),
              SectionTitle('লাইনগুলো'),
              ..._labels.entries.map(
                (MapEntry<String, String> e) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: _ctrls[e.key],
                          decoration: InputDecoration(labelText: e.value),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      Switch(
                        value: _show[e.key]!,
                        activeThumbColor: kPrimary,
                        onChanged: (bool v) => setState(() => _show[e.key] = v),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              ElevatedButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.save),
                label: const Text('Header সেভ করো'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// প্রশ্ন খুঁজো — ক্লাস/বিভাগ/বিষয়/ধরন filter সহ সব প্রশ্নে search।
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  String _query = '';
  int? _classNo;
  String _division = '';
  String _subject = '';
  String _type = '';

  List<Question> get _results {
    final String q = _query.trim().toLowerCase();
    return Store.instance.questions.where((Question e) {
      if (_classNo != null && e.classNo != _classNo) return false;
      if (_division.isNotEmpty && e.division != _division) return false;
      if (_subject.isNotEmpty && e.subject != _subject) return false;
      if (_type.isNotEmpty && e.type != _type) return false;
      if (q.isNotEmpty &&
          !e.stem.toLowerCase().contains(q) &&
          !e.options.any((String o) => o.toLowerCase().contains(q))) {
        return false;
      }
      return true;
    }).toList();
  }

  List<String> get _subjectOptions {
    final Set<String> s = <String>{};
    for (final Question e in Store.instance.questions) {
      if (_classNo == null || e.classNo == _classNo) s.add(e.subject);
    }
    return s.toList()..sort();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Store.instance,
      builder: (BuildContext context, Widget? child) {
        final List<Question> list = _results;
        final int selectedCount = Store.instance.selectedIds.length;
        Widget chip(String label, bool on, VoidCallback tap) {
          return ChoiceChip(
            label: Text(label),
            selected: on,
            selectedColor: kPrimary,
            labelStyle: TextStyle(color: on ? Colors.white : kPrimary),
            backgroundColor: kSurface,
            side: BorderSide(color: kBorder),
            onSelected: (_) => setState(tap),
          );
        }

        return Scaffold(
          appBar: AppBar(title: const Text('প্রশ্ন খুঁজো')),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 980),
              child: Column(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                    child: TextField(
                      autofocus: true,
                      decoration: InputDecoration(
                        hintText: 'প্রশ্নের লেখা দিয়ে খুঁজো…',
                        prefixIcon: Icon(Icons.search, color: kMuted),
                      ),
                      onChanged: (String v) => setState(() => _query = v),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: <Widget>[
                          chip('সব ক্লাস', _classNo == null,
                              () => _classNo = null),
                          for (final int c in classOptions)
                            chip(classShortName(c), _classNo == c, () {
                              _classNo = c;
                              _subject = '';
                            }),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: <Widget>[
                          chip('সব বিভাগ', _division.isEmpty,
                              () => _division = ''),
                          ...divisions.map((String d) =>
                              chip(d, _division == d, () => _division = d)),
                          chip('সব ধরন', _type.isEmpty, () => _type = ''),
                          ...questionTypes.entries.map(
                              (MapEntry<String, String> e) => chip(e.value,
                                  _type == e.key, () => _type = e.key)),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      key: ValueKey<String>('search-subject-$_subject'),
                      initialValue: _subject,
                      decoration: const InputDecoration(labelText: 'বিষয়'),
                      items: <DropdownMenuItem<String>>[
                        const DropdownMenuItem<String>(
                            value: '', child: Text('সব বিষয়')),
                        ..._subjectOptions.map((String s) =>
                            DropdownMenuItem<String>(value: s, child: Text(s))),
                      ],
                      onChanged: (String? v) =>
                          setState(() => _subject = v ?? ''),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                          'মোট ${bnNum(list.length)}টি প্রশ্ন পাওয়া গেছে',
                          style: TextStyle(color: kMuted)),
                    ),
                  ),
                  Expanded(
                    child: list.isEmpty
                        ? Center(
                            child: Text('কোনো প্রশ্ন পাওয়া যায়নি',
                                style: TextStyle(color: kMuted)))
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                            itemCount: list.length,
                            itemBuilder: (BuildContext context, int i) =>
                                QuestionCard(
                                    question: list[i],
                                    number: i + 1,
                                    selectable: true),
                          ),
                  ),
                  if (selectedCount > 0)
                    Container(
                      margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: kPrimary,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              '${bnNum(selectedCount)}টি সিলেক্ট করা',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700),
                            ),
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: kAmber,
                              foregroundColor: const Color(0xFF3A2A00),
                              minimumSize: const Size(0, 44),
                            ),
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                    builder: (_) => const SortScreen()),
                              );
                            },
                            child: const Text('সেট তৈরি করুন →'),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Auto প্রশ্ন — ধরন অনুযায়ী সংখ্যা দিলে এলোমেলো প্রশ্নে সেট বানায়।
class AutoQuestionScreen extends StatefulWidget {
  const AutoQuestionScreen({super.key});
  @override
  State<AutoQuestionScreen> createState() => _AutoQuestionScreenState();
}

class _AutoQuestionScreenState extends State<AutoQuestionScreen> {
  int _classNo = 9;
  String _division = divisions.first;
  String _subject = 'গণিত';
  String _chapter = '';
  final Map<String, int> _counts = <String, int>{
    'mcq': 10,
    'cq': 2,
    'short': 5,
  };
  List<Question> _generated = <Question>[];
  final TextEditingController _name = TextEditingController();

  List<Question> get _pool {
    return Store.instance.questions.where((Question e) {
      if (e.classNo != _classNo) return false;
      if (_classNo > 8 && e.division != _division) return false;
      if (e.subject != _subject) return false;
      if (_chapter.isNotEmpty && e.chapter != _chapter) return false;
      return true;
    }).toList();
  }

  void _generate() {
    final Random rnd = Random();
    final List<Question> pool = _pool;
    final List<Question> out = <Question>[];
    for (final MapEntry<String, int> e in _counts.entries) {
      final List<Question> ofType =
          pool.where((Question q) => q.type == e.key).toList()..shuffle(rnd);
      out.addAll(ofType.take(e.value));
    }
    setState(() => _generated = out);
    if (out.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('এই ক্লাস/বিষয়ে এখনো প্রশ্ন নেই')));
    }
  }

  Future<void> _saveSet() async {
    final String name = _name.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('আগে সেটের নাম লেখো')));
      return;
    }
    await Store.instance.addSet(QuestionSet(
      id: Store.instance.newId(),
      name: name,
      questionIds: _generated.map((Question q) => q.id).toList(),
      createdAt: DateTime.now().millisecondsSinceEpoch,
    ));
    exameliaTab.value = 3;
    if (mounted) {
      Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('“$name” সেট সেভ হয়েছে')));
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final List<String> subs = subjectsFor(_classNo, _division);
    if (!subs.contains(_subject)) _subject = subs.first;
    final List<String> chapters = chaptersFor(_subject, _classNo);
    Widget stepper(String type, String label, IconData icon) {
      return Card(
        child: ListTile(
          leading: CircleAvatar(
              backgroundColor: kSoft, child: Icon(icon, color: kPrimary)),
          title: Text(label,
              style: TextStyle(fontWeight: FontWeight.w700, color: kInk)),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              IconButton(
                icon: const Icon(Icons.remove_circle_outline),
                onPressed: () => setState(() {
                  _counts[type] = max(0, (_counts[type] ?? 0) - 1);
                }),
              ),
              Text(bnNum(_counts[type] ?? 0),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800)),
              IconButton(
                icon: const Icon(Icons.add_circle_outline),
                onPressed: () => setState(() {
                  _counts[type] = min(100, (_counts[type] ?? 0) + 1);
                }),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Auto প্রশ্ন বানাও')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              SectionTitle('ক্লাস ও বিভাগ'),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (final int c in classOptions)
                    ChoiceChip(
                      label: Text(classShortName(c)),
                      selected: _classNo == c,
                      selectedColor: kPrimary,
                      labelStyle: TextStyle(
                          color: _classNo == c ? Colors.white : kPrimary),
                      backgroundColor: kSurface,
                      side: BorderSide(color: kBorder),
                      onSelected: (_) => setState(() {
                        _classNo = c;
                        _chapter = '';
                        _generated = <Question>[];
                      }),
                    ),
                ],
              ),
              if (_classNo > 8) ...<Widget>[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: divisions.map((String d) {
                    final bool on = _division == d;
                    return ChoiceChip(
                      avatar: Icon(divisionIcon(d),
                          size: 17, color: on ? Colors.white : kPrimary),
                      label: Text(d),
                      selected: on,
                      selectedColor: kPrimary,
                      labelStyle:
                          TextStyle(color: on ? Colors.white : kPrimary),
                      backgroundColor: kSurface,
                      side: BorderSide(color: kBorder),
                      onSelected: (_) => setState(() {
                        _division = d;
                        _chapter = '';
                        _generated = <Question>[];
                      }),
                    );
                  }).toList(),
                ),
              ],
              SectionTitle('বিষয় ও অধ্যায়'),
              DropdownButtonFormField<String>(
                isExpanded: true,
                key: ValueKey<String>('auto-subject-$_subject'),
                initialValue: _subject,
                decoration: const InputDecoration(labelText: 'বিষয়'),
                items: subs
                    .map((String s) =>
                        DropdownMenuItem<String>(value: s, child: Text(s)))
                    .toList(),
                onChanged: (String? v) => setState(() {
                  _subject = v ?? _subject;
                  _chapter = '';
                  _generated = <Question>[];
                }),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                isExpanded: true,
                key: ValueKey<String>('auto-chapter-$_chapter'),
                initialValue: _chapter,
                decoration: const InputDecoration(labelText: 'অধ্যায়'),
                items: <DropdownMenuItem<String>>[
                  const DropdownMenuItem<String>(
                      value: '', child: Text('সব অধ্যায়')),
                  ...chapters.map((String ch) =>
                      DropdownMenuItem<String>(value: ch, child: Text(ch))),
                ],
                onChanged: (String? v) => setState(() => _chapter = v ?? ''),
              ),
              SectionTitle('কোন ধরনের কয়টা প্রশ্ন'),
              stepper('mcq', 'MCQ', Icons.checklist),
              stepper('cq', 'সৃজনশীল', Icons.edit_note),
              stepper('short', 'সংক্ষিপ্ত', Icons.short_text),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                onPressed: _generate,
                icon: const Icon(Icons.auto_awesome),
                label: const Text('প্রশ্ন বানাও'),
              ),
              if (_generated.isNotEmpty) ...<Widget>[
                SectionTitle('বানানো প্রশ্ন (${bnNum(_generated.length)}টি)'),
                ...List<Widget>.generate(
                  _generated.length,
                  (int i) =>
                      QuestionCard(question: _generated[i], number: i + 1),
                ),
                TextField(
                  controller: _name,
                  decoration: const InputDecoration(
                    labelText: 'সেটের নাম *',
                    hintText: 'যেমন: Auto মডেল টেস্ট ১',
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => PaperPreviewScreen(
                                title: _name.text.trim().isEmpty
                                    ? 'প্রশ্নপত্র'
                                    : _name.text.trim(),
                                questions: List<Question>.of(_generated),
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.description_outlined),
                        label: const Text('A4 প্রশ্নপত্র'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => PracticeScreen(
                                title: 'Auto প্র্যাকটিস',
                                questions: List<Question>.of(_generated),
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('প্র্যাকটিস'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ElevatedButton.icon(
                  onPressed: _saveSet,
                  icon: const Icon(Icons.save),
                  label: const Text('সেট সেভ করো'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Self Test setup — প্রশ্ন সংখ্যা, সময়, তারপর টাইমারসহ পরীক্ষা।
class SelfTestSetupScreen extends StatefulWidget {
  const SelfTestSetupScreen({super.key});
  @override
  State<SelfTestSetupScreen> createState() => _SelfTestSetupScreenState();
}

class _SelfTestSetupScreenState extends State<SelfTestSetupScreen> {
  int _classNo = 9;
  String _division = divisions.first;
  String _subject = 'গণিত';
  String _type = '';
  int _count = 10;
  int _minutes = 15;

  List<Question> get _pool {
    return Store.instance.questions.where((Question e) {
      if (e.classNo != _classNo) return false;
      if (_classNo > 8 && e.division != _division) return false;
      if (e.subject != _subject) return false;
      if (_type.isNotEmpty && e.type != _type) return false;
      return true;
    }).toList();
  }

  void _start() {
    final List<Question> pool = _pool..shuffle(Random());
    if (pool.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('এই ক্লাস/বিষয়ে এখনো প্রশ্ন নেই')));
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SelfTestScreen(
          title: '$_subject · Self Test',
          questions: pool.take(_count).toList(),
          minutes: _minutes,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<String> subs = subjectsFor(_classNo, _division);
    if (!subs.contains(_subject)) _subject = subs.first;
    Widget stepper(String label, IconData icon, int value, String unit,
        void Function(int) set) {
      return Card(
        child: ListTile(
          leading: CircleAvatar(
              backgroundColor: kSoft, child: Icon(icon, color: kPrimary)),
          title: Text(label,
              style: TextStyle(fontWeight: FontWeight.w700, color: kInk)),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              IconButton(
                icon: const Icon(Icons.remove_circle_outline),
                onPressed: () => setState(() => set(value - 1)),
              ),
              Text('${bnNum(value)} $unit',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800)),
              IconButton(
                icon: const Icon(Icons.add_circle_outline),
                onPressed: () => setState(() => set(value + 1)),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Self Test')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              SectionTitle('ক্লাস ও বিভাগ'),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (final int c in classOptions)
                    ChoiceChip(
                      label: Text(classShortName(c)),
                      selected: _classNo == c,
                      selectedColor: kPrimary,
                      labelStyle: TextStyle(
                          color: _classNo == c ? Colors.white : kPrimary),
                      backgroundColor: kSurface,
                      side: BorderSide(color: kBorder),
                      onSelected: (_) => setState(() => _classNo = c),
                    ),
                ],
              ),
              if (_classNo > 8) ...<Widget>[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: divisions.map((String d) {
                    final bool on = _division == d;
                    return ChoiceChip(
                      avatar: Icon(divisionIcon(d),
                          size: 17, color: on ? Colors.white : kPrimary),
                      label: Text(d),
                      selected: on,
                      selectedColor: kPrimary,
                      labelStyle:
                          TextStyle(color: on ? Colors.white : kPrimary),
                      backgroundColor: kSurface,
                      side: BorderSide(color: kBorder),
                      onSelected: (_) => setState(() => _division = d),
                    );
                  }).toList(),
                ),
              ],
              SectionTitle('বিষয় ও ধরন'),
              DropdownButtonFormField<String>(
                isExpanded: true,
                key: ValueKey<String>('self-subject-$_subject'),
                initialValue: _subject,
                decoration: const InputDecoration(labelText: 'বিষয়'),
                items: subs
                    .map((String s) =>
                        DropdownMenuItem<String>(value: s, child: Text(s)))
                    .toList(),
                onChanged: (String? v) =>
                    setState(() => _subject = v ?? _subject),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  ChoiceChip(
                    label: const Text('সব ধরন'),
                    selected: _type.isEmpty,
                    selectedColor: kPrimary,
                    labelStyle: TextStyle(
                        color: _type.isEmpty ? Colors.white : kPrimary),
                    backgroundColor: kSurface,
                    side: BorderSide(color: kBorder),
                    onSelected: (_) => setState(() => _type = ''),
                  ),
                  ...questionTypes.entries.map(
                    (MapEntry<String, String> e) => ChoiceChip(
                      label: Text(e.value),
                      selected: _type == e.key,
                      selectedColor: kPrimary,
                      labelStyle: TextStyle(
                          color: _type == e.key ? Colors.white : kPrimary),
                      backgroundColor: kSurface,
                      side: BorderSide(color: kBorder),
                      onSelected: (_) => setState(() => _type = e.key),
                    ),
                  ),
                ],
              ),
              SectionTitle('পরীক্ষার সেটিং'),
              stepper('প্রশ্নের সংখ্যা', Icons.quiz, _count, 'টি',
                  (int v) => _count = v.clamp(1, 100)),
              stepper('সময়', Icons.timer, _minutes, 'মিনিট',
                  (int v) => _minutes = v.clamp(1, 300)),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text('এই বিষয়ে মোট ${bnNum(_pool.length)}টি প্রশ্ন আছে',
                    style: TextStyle(color: kMuted)),
              ),
              ElevatedButton.icon(
                onPressed: _start,
                icon: const Icon(Icons.play_arrow),
                label: const Text('পরীক্ষা শুরু করো'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Self Test পরীক্ষা — টাইমার, submit, উত্তর জানা থাকলে score।
class SelfTestScreen extends StatefulWidget {
  const SelfTestScreen({
    super.key,
    required this.title,
    required this.questions,
    required this.minutes,
  });
  final String title;
  final List<Question> questions;
  final int minutes;
  @override
  State<SelfTestScreen> createState() => _SelfTestScreenState();
}

class _SelfTestScreenState extends State<SelfTestScreen> {
  final Map<String, int> _answers = <String, int>{};
  final Set<String> _done = <String>{};
  late int _secondsLeft;
  Timer? _timer;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    _secondsLeft = widget.minutes * 60;
    _timer = Timer.periodic(const Duration(seconds: 1), (Timer t) {
      if (!mounted || _submitted) return;
      setState(() => _secondsLeft--);
      if (_secondsLeft <= 0) _submit();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _submit() {
    _timer?.cancel();
    setState(() => _submitted = true);
  }

  int get _answered {
    int n = 0;
    for (final Question q in widget.questions) {
      if (_answers.containsKey(q.id) || _done.contains(q.id)) n++;
    }
    return n;
  }

  (int, int, int) get _score {
    int right = 0;
    int wrong = 0;
    int known = 0;
    for (final Question q in widget.questions) {
      final int? c = correctOptionIndex(q);
      if (c == null) continue;
      known++;
      if (_answers[q.id] == c) {
        right++;
      } else if (_answers.containsKey(q.id)) {
        wrong++;
      }
    }
    return (right, wrong, known);
  }

  String get _clock {
    final int m = max(0, _secondsLeft) ~/ 60;
    final int s = max(0, _secondsLeft) % 60;
    return '${bnNum(m)}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    const List<String> letters = <String>['ক', 'খ', 'গ', 'ঘ', 'ঙ'];
    final (int right, int wrong, int known) = _score;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: Column(
            children: <Widget>[
              Container(
                margin: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: _submitted
                      ? kPrimary
                      : _secondsLeft < 60
                          ? const Color(0xFFDC2626)
                          : kPrimary,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: <Widget>[
                    Icon(_submitted ? Icons.fact_check : Icons.timer,
                        color: Colors.white),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _submitted
                            ? 'উত্তর দিয়েছ ${bnNum(_answered)} / '
                                '${bnNum(widget.questions.length)}টি'
                                '${known > 0 ? ' · সঠিক ${bnNum(right)} · ভুল ${bnNum(wrong)} · score ${bnNum(right)}/${bnNum(known)}' : ''}'
                            : 'বাকি সময় $_clock · উত্তর দিয়েছ '
                                '${bnNum(_answered)} / ${bnNum(widget.questions.length)}টি',
                        style: const TextStyle(
                            color: Colors.white, fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (!_submitted)
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: kAmber,
                          foregroundColor: const Color(0xFF3A2A00),
                          minimumSize: const Size(0, 40),
                        ),
                        onPressed: _submit,
                        child: const Text('Submit'),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: widget.questions.length,
                  itemBuilder: (BuildContext context, int i) {
                    final Question q = widget.questions[i];
                    final int? correct = correctOptionIndex(q);
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(13),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            MathText(
                              '${bnNum(i + 1)}. ${q.stem}',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: kInk,
                                height: 1.45,
                              ),
                            ),
                            if (q.options.isNotEmpty) ...<Widget>[
                              const SizedBox(height: 10),
                              ...List<Widget>.generate(q.options.length,
                                  (int j) {
                                final bool on = _answers[q.id] == j;
                                final bool showCorrect =
                                    _submitted && correct == j;
                                final bool showWrong = _submitted &&
                                    on &&
                                    correct != null &&
                                    correct != j;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: _submitted
                                        ? null
                                        : () =>
                                            setState(() => _answers[q.id] = j),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 9),
                                      decoration: BoxDecoration(
                                        color: showCorrect
                                            ? const Color(0xFFDCFCE7)
                                            : showWrong
                                                ? const Color(0xFFFEE2E2)
                                                : on
                                                    ? kAmberSoft
                                                    : kSoft,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: showCorrect
                                              ? const Color(0xFF16A34A)
                                              : showWrong
                                                  ? const Color(0xFFDC2626)
                                                  : on
                                                      ? kAmber
                                                      : kBorder,
                                          width: on || showCorrect ? 2 : 1,
                                        ),
                                      ),
                                      child: Row(
                                        children: <Widget>[
                                          Expanded(
                                            child: MathText(
                                              '${j < letters.length ? letters[j] : bnNum(j + 1)}. ${q.options[j]}',
                                              style: TextStyle(
                                                  fontSize: 13.5, color: kInk),
                                            ),
                                          ),
                                          if (showCorrect)
                                            const Icon(Icons.check_circle,
                                                size: 17,
                                                color: Color(0xFF16A34A)),
                                          if (showWrong)
                                            const Icon(Icons.cancel,
                                                size: 17,
                                                color: Color(0xFFDC2626)),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ] else ...<Widget>[
                              Row(
                                children: <Widget>[
                                  Checkbox(
                                    value: _done.contains(q.id),
                                    activeColor: kAmber,
                                    onChanged: _submitted
                                        ? null
                                        : (bool? v) {
                                            setState(() {
                                              if (v == true) {
                                                _done.add(q.id);
                                              } else {
                                                _done.remove(q.id);
                                              }
                                            });
                                          },
                                  ),
                                  const Expanded(
                                      child: Text('খাতায় লিখে শেষ')),
                                ],
                              ),
                            ],
                            if (_submitted && q.answer.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: MathText('উত্তর: ${q.answer}',
                                    style: TextStyle(
                                        color: kInk,
                                        fontWeight: FontWeight.w700,
                                        height: 1.45)),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (_submitted)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: ElevatedButton.icon(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.check),
                    label: const Text('শেষ, ফিরে যাও'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
