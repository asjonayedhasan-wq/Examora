// Examelia screens (Bengali UI, indigo + amber, offline).

import 'dart:math';

import 'package:flutter/material.dart';

import 'data.dart';
import 'store.dart';

const Color kIndigo = Color(0xFF23206B);
const Color kIndigo2 = Color(0xFF3B348F);
const Color kAmber = Color(0xFFFFB52E);
const Color kBg = Color(0xFFF4F3FF);
const Color kMuted = Color(0xFF7772A8);
const Color kBorder = Color(0xFFE3E0FF);

/// নিচের ট্যাব বদলানোর জন্য (সেট সেভ হলে সেভ করা ট্যাবে যাওয়া)।
final ValueNotifier<int> exameliaTab = ValueNotifier<int>(0);

Widget tagChip(String text, {bool amber = false}) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: amber ? const Color(0xFFFFF1D6) : kBg,
      borderRadius: BorderRadius.circular(99),
      border: Border.all(color: amber ? kAmber : kBorder),
    ),
    child: Text(text, style: const TextStyle(fontSize: 11, color: kIndigo)),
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
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w800,
          color: kIndigo,
        ),
      ),
    );
  }
}

/// ক্লাস বেছে নেওয়া + (৯-১২ হলে) বিভাগ বেছে নেওয়া।
class ClassPicker extends StatefulWidget {
  const ClassPicker({super.key, required this.onContinue, this.buttonText});
  final void Function(int classNo, String division) onContinue;
  final String? buttonText;

  @override
  State<ClassPicker> createState() => _ClassPickerState();
}

class _ClassPickerState extends State<ClassPicker> {
  int _classNo = 9;
  String _division = divisions.first;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        const SectionTitle('ক্লাস বেছে নাও'),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: 12,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 0.95,
          ),
          itemBuilder: (BuildContext context, int i) {
            final int c = i + 1;
            final bool on = _classNo == c;
            return InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => setState(() => _classNo = c),
              child: Container(
                decoration: BoxDecoration(
                  color: on ? const Color(0xFFFFF6E3) : Colors.white,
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
                      bnNum(c),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: kIndigo,
                      ),
                    ),
                    Text(
                      c > 8 ? 'বিভাগ আছে' : 'সাধারণ',
                      style: const TextStyle(fontSize: 10, color: kMuted),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        if (_classNo > 8) ...<Widget>[
          const SectionTitle('বিভাগ বেছে নাও'),
          Wrap(
            spacing: 8,
            children: divisions.map((String d) {
              final bool on = _division == d;
              return ChoiceChip(
                label: Text(d),
                selected: on,
                selectedColor: kIndigo,
                labelStyle: TextStyle(color: on ? Colors.white : kIndigo),
                backgroundColor: Colors.white,
                side: const BorderSide(color: kBorder),
                onSelected: (_) => setState(() => _division = d),
              );
            }).toList(),
          ),
        ],
        const SizedBox(height: 20),
        ElevatedButton(
          onPressed: () =>
              widget.onContinue(_classNo, _classNo > 8 ? _division : ''),
          child: Text(widget.buttonText ?? 'বিষয় দেখো →'),
        ),
      ],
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
    return ClassPicker(
      onContinue: (int c, String d) => openSubjects(context, c, d),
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
            color: const Color(0xFFFFF6E3),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: kAmber),
          ),
          child: const Text(
            'ক্লাস ও বিষয় বেছে নাও। তারপর এক স্ক্রিনেই অধ্যায়, '
            'টেক্সটবুক/বোর্ড/স্কুল/কলেজ আর প্রশ্নের ধরন filter করে '
            'প্রশ্ন সিলেক্ট করে সেট বানাও।',
            style: TextStyle(fontSize: 13, color: kIndigo),
          ),
        ),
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
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: subjects.length,
        itemBuilder: (BuildContext context, int i) {
          final String s = subjects[i];
          return Card(
            child: ListTile(
              title: Text(
                s,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: kIndigo,
                ),
              ),
              subtitle: const Text('অধ্যায় অনুযায়ী প্রশ্ন'),
              trailing: const Icon(Icons.chevron_right, color: kMuted),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => QuestionScreen(
                      classNo: classNo,
                      division: division,
                      subject: s,
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

/// এক স্ক্রিনে filter + প্রশ্নের তালিকা।
/// অধ্যায় / source / type / বোর্ড / search — সব একই স্ক্রিনে বদলানো যায়,
/// সিলেক্ট করা প্রশ্ন filter বদলালেও থেকে যায়।
class QuestionScreen extends StatefulWidget {
  const QuestionScreen({
    super.key,
    required this.classNo,
    required this.division,
    required this.subject,
  });
  final int classNo;
  final String division;
  final String subject;

  @override
  State<QuestionScreen> createState() => _QuestionScreenState();
}

class _QuestionScreenState extends State<QuestionScreen> {
  late int _classNo;
  late String _division;
  late String _subject;
  String _chapter = ''; // '' মানে সব অধ্যায়
  late String _source;
  String _type = 'mcq';
  String _board = ''; // '' মানে সব বোর্ড
  String _search = '';

  @override
  void initState() {
    super.initState();
    _classNo = widget.classNo;
    _division = widget.division;
    _subject = widget.subject;
    _source = sourcesForClass(_classNo).first;
  }

  List<Question> get _filtered {
    final String q = _search.trim().toLowerCase();
    return Store.instance.questions.where((Question e) {
      if (e.classNo != _classNo) return false;
      if (_classNo > 8 && e.division != _division) return false;
      if (e.subject != _subject) return false;
      if (_chapter.isNotEmpty && e.chapter != _chapter) return false;
      if (e.source != _source) return false;
      if (e.type != _type) return false;
      if (_source == 'board' && _board.isNotEmpty && e.board != _board) {
        return false;
      }
      if (q.isNotEmpty && !e.stem.toLowerCase().contains(q)) return false;
      return true;
    }).toList();
  }

  void _setClass(int c) {
    setState(() {
      _classNo = c;
      if (c <= 8) _division = '';
      if (c > 8 && _division.isEmpty) _division = divisions.first;
      final List<String> subs = subjectsFor(_classNo, _division);
      if (!subs.contains(_subject)) _subject = subs.first;
      final List<String> srcs = sourcesForClass(_classNo);
      if (!srcs.contains(_source)) _source = srcs.first;
      _chapter = '';
      _board = '';
    });
  }

  void _setDivision(String d) {
    setState(() {
      _division = d;
      final List<String> subs = subjectsFor(_classNo, _division);
      if (!subs.contains(_subject)) _subject = subs.first;
    });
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
            void update(VoidCallback fn) {
              setSheet(fn);
            }

            final List<String> subs = subjectsFor(_classNo, _division);
            final List<String> chapters = chaptersFor(_subject, _classNo);
            return SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        const Text(
                          'Filter',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: kIndigo,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                    const SectionTitle('ক্লাস'),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: List<Widget>.generate(12, (int i) {
                        final int c = i + 1;
                        final bool on = _classNo == c;
                        return ChoiceChip(
                          label: Text(bnNum(c)),
                          selected: on,
                          selectedColor: kIndigo,
                          labelStyle: TextStyle(
                            color: on ? Colors.white : kIndigo,
                          ),
                          backgroundColor: Colors.white,
                          side: const BorderSide(color: kBorder),
                          onSelected: (_) => update(() => _setClass(c)),
                        );
                      }),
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
                            selectedColor: kIndigo,
                            labelStyle: TextStyle(
                              color: on ? Colors.white : kIndigo,
                            ),
                            backgroundColor: Colors.white,
                            side: const BorderSide(color: kBorder),
                            onSelected: (_) => update(() => _setDivision(d)),
                          );
                        }).toList(),
                      ),
                    ],
                    const SectionTitle('বিষয়'),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      key: ValueKey<String>('subject-$_subject'),
                      initialValue:
                          subs.contains(_subject) ? _subject : subs.first,
                      items: subs
                          .map(
                            (String s) => DropdownMenuItem<String>(
                              value: s,
                              child: Text(s),
                            ),
                          )
                          .toList(),
                      onChanged: (String? v) {
                        if (v == null) return;
                        update(
                          () => setState(() {
                            _subject = v;
                            _chapter = '';
                          }),
                        );
                      },
                    ),
                    const SectionTitle('অধ্যায়'),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: <Widget>[
                        ChoiceChip(
                          label: const Text('সব অধ্যায়'),
                          selected: _chapter.isEmpty,
                          selectedColor: kIndigo,
                          labelStyle: TextStyle(
                            color: _chapter.isEmpty ? Colors.white : kIndigo,
                          ),
                          backgroundColor: Colors.white,
                          side: const BorderSide(color: kBorder),
                          onSelected: (_) =>
                              update(() => setState(() => _chapter = '')),
                        ),
                        ...chapters.map((String ch) {
                          final bool on = _chapter == ch;
                          return ChoiceChip(
                            label: Text(ch),
                            selected: on,
                            selectedColor: kIndigo,
                            labelStyle: TextStyle(
                              color: on ? Colors.white : kIndigo,
                            ),
                            backgroundColor: Colors.white,
                            side: const BorderSide(color: kBorder),
                            onSelected: (_) =>
                                update(() => setState(() => _chapter = ch)),
                          );
                        }),
                      ],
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
                            selectedColor: kIndigo,
                            labelStyle: TextStyle(
                              color: on ? Colors.white : kIndigo,
                            ),
                            backgroundColor: Colors.white,
                            side: const BorderSide(color: kBorder),
                            onSelected: (_) => update(
                              () => setState(() {
                                _source = s;
                                _board = '';
                              }),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                    if (_source == 'board') ...<Widget>[
                      const SectionTitle('বোর্ড'),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: <Widget>[
                          ChoiceChip(
                            label: const Text('সব বোর্ড'),
                            selected: _board.isEmpty,
                            selectedColor: kIndigo,
                            labelStyle: TextStyle(
                              color: _board.isEmpty ? Colors.white : kIndigo,
                            ),
                            backgroundColor: Colors.white,
                            side: const BorderSide(color: kBorder),
                            onSelected: (_) =>
                                update(() => setState(() => _board = '')),
                          ),
                          ...boards.map((String b) {
                            final bool on = _board == b;
                            return ChoiceChip(
                              label: Text('$b বোর্ড'),
                              selected: on,
                              selectedColor: kIndigo,
                              labelStyle: TextStyle(
                                color: on ? Colors.white : kIndigo,
                              ),
                              backgroundColor: Colors.white,
                              side: const BorderSide(color: kBorder),
                              onSelected: (_) =>
                                  update(() => setState(() => _board = b)),
                            );
                          }),
                        ],
                      ),
                    ],
                    const SizedBox(height: 18),
                    ElevatedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('প্রশ্ন দেখো'),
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
          source: _source,
          type: _type,
          board: _board,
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
        final String subtitle = _classNo > 8
            ? '${className(_classNo)} · $_division'
            : className(_classNo);
        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(_subject, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(
                  subtitle,
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
              ],
            ),
            actions: <Widget>[
              IconButton(
                tooltip: 'Filter',
                icon: const Icon(Icons.tune),
                onPressed: _openFilter,
              ),
              IconButton(
                tooltip: 'প্র্যাকটিস',
                icon: const Icon(Icons.play_circle_outline),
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
          floatingActionButton: FloatingActionButton.extended(
            onPressed: _addQuestion,
            backgroundColor: kAmber,
            foregroundColor: kIndigo,
            icon: const Icon(Icons.add),
            label: const Text(
              'প্রশ্ন যোগ করো',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          body: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Column(
                  children: <Widget>[
                    TextField(
                      decoration: InputDecoration(
                        hintText: 'প্রশ্ন খুঁজো…',
                        prefixIcon: const Icon(Icons.search, color: kMuted),
                        suffixIcon: IconButton(
                          tooltip: 'Filter',
                          icon: const Icon(Icons.filter_list, color: kIndigo),
                          onPressed: _openFilter,
                        ),
                      ),
                      onChanged: (String v) => setState(() => _search = v),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: questionTypes.entries.map((
                        MapEntry<String, String> e,
                      ) {
                        final bool on = _type == e.key;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(e.value),
                            selected: on,
                            selectedColor: kIndigo,
                            labelStyle: TextStyle(
                              color: on ? Colors.white : kIndigo,
                            ),
                            backgroundColor: Colors.white,
                            side: const BorderSide(color: kBorder),
                            onSelected: (_) => setState(() => _type = e.key),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: <Widget>[
                          tagChip(_chapter.isEmpty ? 'সব অধ্যায়' : _chapter),
                          if (_classNo > 8)
                            tagChip(sourceNames[_source] ?? _source),
                          if (_source == 'board')
                            tagChip(
                              _board.isEmpty ? 'সব বোর্ড' : '$_board বোর্ড',
                              amber: true,
                            ),
                          tagChip('মোট ${bnNum(list.length)}টি প্রশ্ন'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: list.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'এখনো প্রশ্ন যোগ হয়নি।\n'
                            'নিচের “প্রশ্ন যোগ করো” বাটনে নিজের প্রশ্ন যোগ করো, '
                            'অথবা Filter বদলে অন্য অধ্যায়/উৎস দেখো।',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: kMuted, height: 1.5),
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 90),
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
              Container(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: kIndigo,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        '${bnNum(selectedCount)}টি সিলেক্ট করা',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (selectedCount > 0)
                      IconButton(
                        tooltip: 'সিলেকশন মুছো',
                        icon: const Icon(
                          Icons.delete_outline,
                          color: Colors.white,
                        ),
                        onPressed: () => Store.instance.clearSelected(),
                      ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: kAmber,
                        foregroundColor: kIndigo,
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
                      child: const Text('সেট বানাও →'),
                    ),
                  ],
                ),
              ),
            ],
          ),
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
    const List<String> letters = <String>['ক', 'খ', 'গ', 'ঘ'];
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
                        color: selected ? kAmber : Colors.white,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(
                          color: selected ? kAmber : const Color(0xFFB9B3EA),
                          width: 2,
                        ),
                      ),
                      child: selected
                          ? const Icon(Icons.check, size: 16, color: kIndigo)
                          : null,
                    ),
                  ),
                Expanded(
                  child: Text(
                    '${bnNum(number)}. ${q.stem}',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: kIndigo,
                      height: 1.45,
                    ),
                  ),
                ),
                if (selectable && !q.id.startsWith('book-'))
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert, color: kMuted),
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
                      color: kBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$letter. ${q.options[i]}',
                      style: const TextStyle(fontSize: 13, color: kIndigo),
                    ),
                  );
                }),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                tagChip(q.chapter),
                tagChip(questionTypes[q.type] ?? q.type),
                if (q.classNo > 8) tagChip(sourceNames[q.source] ?? q.source),
                if (q.source == 'board' && q.board.isNotEmpty)
                  tagChip(
                    q.year.isEmpty
                        ? '${q.board} বোর্ড'
                        : '${q.board} বোর্ড · ${q.year}',
                    amber: true,
                  ),
                if ((q.source == 'school' || q.source == 'college') &&
                    q.institution.isNotEmpty)
                  tagChip(q.institution, amber: true),
              ],
            ),
          ],
        ),
      ),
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
            items: List<DropdownMenuItem<int>>.generate(
              12,
              (int i) => DropdownMenuItem<int>(
                value: i + 1,
                child: Text(className(i + 1)),
              ),
            ),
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
                  selectedColor: kIndigo,
                  labelStyle: TextStyle(color: on ? Colors.white : kIndigo),
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: kBorder),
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
                  selectedColor: kIndigo,
                  labelStyle: TextStyle(color: on ? Colors.white : kIndigo),
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: kBorder),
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
                selectedColor: kIndigo,
                labelStyle: TextStyle(color: on ? Colors.white : kIndigo),
                backgroundColor: Colors.white,
                side: const BorderSide(color: kBorder),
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
            icon: const Icon(Icons.shuffle),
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
                style: const TextStyle(color: kMuted, fontSize: 12),
              ),
            ),
          ),
          Expanded(
            child: _list.isEmpty
                ? const Center(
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
                              style: const TextStyle(
                                color: kIndigo,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          title: Text(
                            q.stem,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: kIndigo),
                          ),
                          subtitle: Text(
                            '${q.subject} · ${q.chapter} · '
                            '${questionTypes[q.type] ?? q.type}'
                            '${q.source == 'board' && q.board.isNotEmpty ? ' · ${q.board} বোর্ড' : ''}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              IconButton(
                                tooltip: 'উপরে',
                                icon: const Icon(Icons.arrow_upward, size: 18),
                                onPressed: () => _move(i, -1),
                              ),
                              IconButton(
                                tooltip: 'নিচে',
                                icon: const Icon(
                                  Icons.arrow_downward,
                                  size: 18,
                                ),
                                onPressed: () => _move(i, 1),
                              ),
                              IconButton(
                                tooltip: 'বাদ দাও',
                                icon: const Icon(Icons.close, size: 18),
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

class SavedTab extends StatelessWidget {
  const SavedTab({super.key});
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Store.instance,
      builder: (BuildContext context, Widget? child) {
        final List<QuestionSet> sets = Store.instance.sets;
        if (sets.isEmpty) {
          return const Center(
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
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: sets.length,
          itemBuilder: (BuildContext context, int i) {
            final QuestionSet set = sets[i];
            final int count = Store.instance.questionsOfSet(set).length;
            return Card(
              child: ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFFFF1D6),
                  child: Icon(Icons.folder_open, color: kIndigo),
                ),
                title: Text(
                  set.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: kIndigo,
                  ),
                ),
                subtitle: Text('${bnNum(count)}টি প্রশ্ন · ফোনেই সেভ আছে'),
                trailing: IconButton(
                  tooltip: 'প্র্যাকটিস',
                  icon: const Icon(Icons.play_circle_outline, color: kIndigo),
                  onPressed: count == 0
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
                icon: const Icon(Icons.delete_outline),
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
                    ? const Center(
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
                leading: const CircleAvatar(
                  backgroundColor: kBg,
                  child: Icon(Icons.menu_book, color: kIndigo),
                ),
                title: const Text(
                  'ক্লাস ও বিষয় বেছে প্র্যাকটিস',
                  style: TextStyle(fontWeight: FontWeight.w700, color: kIndigo),
                ),
                subtitle: const Text(
                  'filter করে প্রশ্নের তালিকা থেকে প্র্যাকটিস শুরু করো',
                ),
                trailing: const Icon(Icons.chevron_right, color: kMuted),
                onTap: () => exameliaTab.value = 0,
              ),
            ),
            const SectionTitle('সেভ করা সেট থেকে প্র্যাকটিস'),
            if (sets.isEmpty)
              const Padding(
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
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFFFFF1D6),
                    child: Icon(Icons.play_arrow, color: kIndigo),
                  ),
                  title: Text(
                    set.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: kIndigo,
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

  int get _answeredCount {
    int n = 0;
    for (final Question q in widget.questions) {
      if (_answers.containsKey(q.id) || _done.contains(q.id)) n++;
    }
    return n;
  }

  @override
  Widget build(BuildContext context) {
    const List<String> letters = <String>['ক', 'খ', 'গ', 'ঘ'];
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: <Widget>[
          Container(
            margin: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: kIndigo,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'উত্তর দিয়েছ ${bnNum(_answeredCount)} / '
                    '${bnNum(widget.questions.length)}টি',
                    style: const TextStyle(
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
                  child: const Text(
                    'আবার শুরু',
                    style: TextStyle(color: kAmber),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: widget.questions.isEmpty
                ? const Center(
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
                              Text(
                                '${bnNum(i + 1)}. ${q.stem}',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: kIndigo,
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
                                            color: on
                                                ? const Color(0xFFFFF6E3)
                                                : kBg,
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                            border: Border.all(
                                              color: on ? kAmber : kBorder,
                                              width: on ? 2 : 1,
                                            ),
                                          ),
                                          child: Text(
                                            '$letter. ${q.options[j]}',
                                            style: TextStyle(
                                              fontSize: 13,
                                              color: kIndigo,
                                              fontWeight: on
                                                  ? FontWeight.w800
                                                  : FontWeight.normal,
                                            ),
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
                                      checkColor: kIndigo,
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
                                    const Expanded(
                                      child: Text(
                                        'খাতায় লিখে প্র্যাকটিস শেষ',
                                        style: TextStyle(color: kIndigo),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: <Widget>[
                                  tagChip(q.chapter),
                                  tagChip(questionTypes[q.type] ?? q.type),
                                  if (q.source == 'board' && q.board.isNotEmpty)
                                    tagChip('${q.board} বোর্ড', amber: true),
                                ],
                              ),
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
