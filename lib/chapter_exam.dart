// gy rollout-2: অধ্যায় পরীক্ষা (preview B টিল-অ্যাম্বার
// অরোরা)। অধ্যায় খুললেই উপরে ৩ তৈরি কার্ড: MCQ ২৫/২৫,
// ঝটপট ১০/১০, CQ ১০/৩০। MCQ/ঝটপট আগের Self Test
// engine-ই (timer/ফল/ভুলের খাতা একই), CQ-র নিজের screen
// (Self Test CQ নেয় না)। পয়েন্ট rollout-3-তে — এখানে
// পয়েন্টের প্রতিশ্রুতি দেখানো হয় না।
import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'auth_service.dart';
import 'data.dart';
import 'guest.dart';
import 'i18n.dart';
import 'math_text.dart';
import 'store.dart';
import 'theme.dart';
import 'wrong_notebook.dart';

/// MCQ পরীক্ষা শুরু করার callback — screens.dart Self
/// Test engine দিয়ে push করে (copy নয়, একই engine)।
typedef ChapterMcqStarter = void Function(
  List<Question> questions,
  int minutes,
  String title,
  VoidCallback onAgain,
);

enum _Kind { mcq, quick, cq }

extension on _Kind {
  int get target => switch (this) {
    _Kind.mcq => 25,
    _Kind.quick => 10,
    _Kind.cq => 10,
  };
  int get minutes => switch (this) {
    _Kind.mcq => 25,
    _Kind.quick => 10,
    _Kind.cq => 30,
  };
  String get type => this == _Kind.cq ? 'cq' : 'mcq';
  String get nameBn => switch (this) {
    _Kind.mcq => 'MCQ পরীক্ষা',
    _Kind.quick => 'ঝটপট পরীক্ষা',
    _Kind.cq => 'সৃজনশীল (CQ) পরীক্ষা',
  };
  String get nameEn => switch (this) {
    _Kind.mcq => 'MCQ exam',
    _Kind.quick => 'Quick exam',
    _Kind.cq => 'Creative (CQ) exam',
  };
}

class ChapterExamCards extends StatefulWidget {
  const ChapterExamCards({
    super.key,
    required this.classNo,
    required this.division,
    required this.subject,
    required this.chapter,
    required this.onMcq,
    this.admissionCategoryId = '',
  });
  final int classNo;
  final String division;
  final String subject;
  final String chapter;
  final String admissionCategoryId;
  final ChapterMcqStarter onMcq;

  @override
  State<ChapterExamCards> createState() => _ChapterExamCardsState();
}

class _ChapterExamCardsState extends State<ChapterExamCards> {
  // অধ্যায়ে মোট MCQ/CQ (server total, পেছনে আসে) — কার্ডে
  // আসল সংখ্যা, ৫-এর কম হলে disabled + শীঘ্রই আসছে।
  int? _mcqTotal;
  int? _cqTotal;
  _Kind? _busy;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadTotals());
  }

  Future<int?> _total(String type) async {
    try {
      final QuestionPageResult r = await AuthController.instance
          .fetchQuestionPage(
            classNo: widget.classNo,
            division: widget.division,
            subject: widget.subject,
            chapter: widget.chapter,
            sources: sourcesForSubject(widget.classNo, widget.subject).toSet(),
            type: type,
            boards: const <String>{},
            year: '',
            search: '',
            page: 1,
            limit: 1,
          );
      return r.total;
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadTotals() async {
    final List<int?> totals = await Future.wait<int?>(<Future<int?>>[
      _total('mcq'),
      _total('cq'),
    ]);
    if (!mounted) return;
    setState(() {
      _mcqTotal = totals[0];
      _cqTotal = totals[1];
    });
  }

  bool _usable(Question q, _Kind kind) {
    if (q.type != kind.type) return false;
    if (q.answer.trim().isEmpty) return false;
    if (questionHasDefectiveFigure(q)) return false;
    if (!chapterMatches(q.chapter, widget.chapter)) return false;
    if (!admissionQuestionMatchesCategory(
      widget.admissionCategoryId,
      board: q.board,
      institution: q.institution,
      sourceLabel: q.sourceLabel,
      chapter: q.chapter,
    )) {
      return false;
    }
    if (kind != _Kind.cq &&
        (q.options.length < 2 || correctOptionIndex(q) == null)) {
      return false;
    }
    return true;
  }

  /// উত্তরসহ প্রশ্নের pool: server পেজ ধরে সীমিত (সর্বোচ্চ
  /// ২০০), কম পড়লে local cache। Random বাছাই, উদ্দীপক
  /// দল কখনো ভাঙবে না (দল পুরোটাই একসঙ্গে)।
  Future<List<Question>> _pool(_Kind kind) async {
    final List<Question> found = <Question>[];
    final Set<String> have = <String>{};
    final Set<String> stems = <String>{};
    void take(Question q) {
      if (!_usable(q, kind)) return;
      if (q.id.isNotEmpty && !have.add(q.id)) return;
      if (!stems.add(q.stem.trim().toLowerCase())) return;
      found.add(q);
    }

    int offset = 0;
    while (found.length < 100 && offset < 300) {
      // hh: server fail মানেই পরীক্ষা বন্ধ নয় — local cache
      // দিয়ে চলবে; আগে exception-এ 'internet দেখো' আসত
      // অথচ প্রশ্ন load হয়েছিল।
      QuestionPageResult r;
      try {
        r = await AuthController.instance
          .fetchQuestionPage(
            classNo: widget.classNo,
            division: widget.division,
            subject: widget.subject,
            chapter: widget.chapter,
            sources: sourcesForSubject(widget.classNo, widget.subject).toSet(),
            type: kind.type,
            boards: const <String>{},
            year: '',
            search: '',
            page: 1,
            limit: 100,
            offsetOverride: offset,
            needTotal: false,
          );
      } catch (_) {
        break;
      }
      if (r.questions.isEmpty) break;
      for (final Question q in r.questions) {
        take(q);
      }
      offset += r.questions.length;
      if (r.questions.length < 100) break;
    }
    if (found.length < kind.target) {
      int scanned = 0;
      for (final Question q in Store.instance.questionsForSubject(
        widget.classNo,
        widget.subject,
      )) {
        if (found.length >= 100 || scanned >= 8000) break;
        scanned++;
        take(q);
      }
    }
    // দল ধরে shuffle: উদ্দীপক group এক unit।
    final List<List<Question>> units = <List<Question>>[
      for (final Object item in groupStimulusItems(found))
        if (item is StimulusMcqGroup)
          item.questions
        else
          <Question>[item as Question],
    ]..shuffle(Random());
    final List<Question> out = <Question>[];
    for (final List<Question> unit in units) {
      if (out.length >= kind.target) break;
      out.addAll(unit);
    }
    return out;
  }

  Future<void> _tap(_Kind kind) async {
    if (_busy != null) return;
    // Guest: Self Test-এর একই নিয়ম — প্রতি class-এ fixed
    // এক বিষয়ে free, বাকিতে login ডাক।
    if (isGuest && !guestSelfTestAllowed(widget.classNo, widget.subject)) {
      await showGuestLoginPrompt(
        context,
        showLater: false,
        reasonBn:
            'Guest হিসেবে এই class-এ শুধু ${guestSelfTestSubjectKey(widget.classNo)} বিষয়ে অধ্যায় পরীক্ষা free পাবে। ${widget.subject} বিষয়ে পরীক্ষা পেতে login/signup করো।',
        reasonEn:
            'As a guest, chapter exams are free only for ${guestSelfTestSubjectKey(widget.classNo)} in this class. Log in/sign up for ${widget.subject}.',
      );
      return;
    }
    final bool? go = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext c) => _startSheet(c, kind),
    );
    if (go == true && mounted) await _start(kind);
  }

  Widget _startSheet(BuildContext c, _Kind kind) {
    Widget row(String k, String v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(k, style: TextStyle(color: kMuted, fontSize: 14)),
          ),
          Text(
            v,
            style: TextStyle(
              color: kInk,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              tr(kind.nameBn, kind.nameEn),
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w900,
                color: kInk,
              ),
            ),
            Text(
              '${widget.subject} · ${widget.chapter}',
              style: TextStyle(color: kMuted, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            row(
              tr('প্রশ্ন', 'Questions'),
              tr(
                '${numStr(kind.target)}টা (কম থাকলে যত আছে ততই)',
                '${kind.target} (or as many as exist)',
              ),
            ),
            row(
              tr('সময়', 'Time'),
              tr('${numStr(kind.minutes)} মিনিট', '${kind.minutes} minutes'),
            ),
            if (kind == _Kind.cq)
              row(
                tr('উত্তর', 'Answer'),
                tr('খাতায় লিখে নিজে মিলিয়ে নাও', 'Write, then self-check'),
              ),
            if (kind != _Kind.cq)
              row(
                tr('পয়েন্ট', 'Points'),
                tr(
                  'প্রতি সঠিকে ★১ · বারবার দিলেও একই হার',
                  '★1 per correct · same rate on repeats',
                ),
              ),
            row(
              tr('ভুল হলে', 'If wrong'),
              tr('ভুলের খাতায় জমা হবে', 'Saved to your notebook'),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () => Navigator.of(c).pop(true),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(tr('পরীক্ষা শুরু করো', 'Start exam')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _start(_Kind kind) async {
    setState(() => _busy = kind);
    try {
      final List<Question> qs = await _pool(kind);
      if (!mounted) return;
      if (qs.length < 5) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'এই অধ্যায়ে উত্তরসহ প্রশ্ন এখনো কম — শীঘ্রই আসছে',
                'Not enough answered questions in this chapter yet — coming soon',
              ),
            ),
          ),
        );
        return;
      }
      final int minutes = qs.length > kind.target
          ? (kind.minutes * qs.length / kind.target).ceil()
          : kind.minutes;
      final String title =
          '${widget.subject} · ${widget.chapter} · ${tr(kind.nameBn, kind.nameEn)}';
      if (kind == _Kind.cq) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ChapterCqExamScreen(
              title: title,
              questions: qs,
              minutes: minutes,
              onAgain: () {
                Navigator.of(context).pop();
                unawaited(_start(kind));
              },
            ),
          ),
        );
      } else {
        widget.onMcq(qs, minutes, title, () {
          Navigator.of(context).pop();
          unawaited(_start(kind));
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 8),
            content: Text(
              tr(
                'পরীক্ষা শুরু হয়নি — প্রশ্ন সাজাতে সমস্যা হয়েছে। তোমার বাছাই ঠিক আছে, আবার চেষ্টা করো।',
                'Exam did not start — preparing questions failed. Your choices are kept, please retry.',
              ),
            ),
            action: SnackBarAction(
              label: tr('আবার চেষ্টা', 'Retry'),
              onPressed: () => unawaited(_start(kind)),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Widget _card(_Kind kind, IconData icon, List<Color> colors) {
    final int? total = kind == _Kind.cq ? _cqTotal : _mcqTotal;
    final bool soon = total != null && total < 5;
    final int shown = total == null ? kind.target : min(kind.target, total);
    final String meta = soon
        ? tr('শীঘ্রই আসছে', 'Coming soon')
        : kind == _Kind.quick
        ? tr(
            '${numStr(shown)}টা প্রশ্ন · ${numStr(kind.minutes)} মিনিট · প্রতিদিনের প্র্যাকটিস',
            '$shown questions · ${kind.minutes} min · daily practice',
          )
        : kind == _Kind.cq
        ? tr(
            '${numStr(shown)}টা প্রশ্ন · ${numStr(kind.minutes)} মিনিট · খাতায় লিখে মিলিয়ে নাও',
            '$shown questions · ${kind.minutes} min · write and self-check',
          )
        : tr(
            '${numStr(shown)}টা প্রশ্ন · ${numStr(kind.minutes)} মিনিট · এই অধ্যায় থেকেই',
            '$shown questions · ${kind.minutes} min · from this chapter',
          );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: soon || _busy != null ? null : () => _tap(kind),
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: soon
                    ? colors
                          .map((Color c) => c.withValues(alpha: 0.45))
                          .toList()
                    : colors,
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white.withValues(alpha: 0.45)),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: colors.first.withValues(alpha: 0.32),
                  blurRadius: 12,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.20),
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.35),
                      ),
                    ),
                    child: _busy == kind
                        ? const Padding(
                            padding: EdgeInsets.all(13),
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : Icon(icon, color: Colors.white, size: 26),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          tr(kind.nameBn, kind.nameEn),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          meta,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.92),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.arrow_forward_rounded,
                    color: Colors.white,
                    size: 21,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              tr(
                'তৈরি পরীক্ষা — এক ট্যাপেই শুরু',
                'Ready exams — one tap to start',
              ),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w900,
                color: kInk,
              ),
            ),
          ),
          _card(_Kind.mcq, Icons.fact_check_rounded, const <Color>[
            Color(0xFF0E6B5C),
            Color(0xFF12836F),
            Color(0xFF1B9A7E),
          ]),
          _card(_Kind.quick, Icons.bolt_rounded, const <Color>[
            Color(0xFF12836F),
            Color(0xFFB7791F),
            Color(0xFFD98A1F),
          ]),
          _card(_Kind.cq, Icons.edit_note_rounded, const <Color>[
            Color(0xFF8A5A12),
            Color(0xFFD98A1F),
            Color(0xFF0E6B5C),
          ]),
        ],
      ),
    );
  }
}

/// CQ অধ্যায় পরীক্ষা: সময় ধরে খাতায়/এখানে লেখো, submit-এর
/// পর মডেল উত্তর দেখে নিজে mark — ভুল ভুলের খাতায় জমবে।
class ChapterCqExamScreen extends StatefulWidget {
  const ChapterCqExamScreen({
    super.key,
    required this.title,
    required this.questions,
    required this.minutes,
    this.onAgain,
  });
  final String title;
  final List<Question> questions;
  final int minutes;
  final VoidCallback? onAgain;

  @override
  State<ChapterCqExamScreen> createState() => _ChapterCqExamScreenState();
}

class _ChapterCqExamScreenState extends State<ChapterCqExamScreen> {
  final Map<String, TextEditingController> _written =
      <String, TextEditingController>{};
  final Map<String, bool> _mark = <String, bool>{};
  late final int _endAtMs =
      DateTime.now().millisecondsSinceEpoch + widget.minutes * 60000;
  late final ValueNotifier<int> _secondsLeft = ValueNotifier<int>(_remaining());
  Timer? _timer;
  bool _submitted = false;

  int _remaining() {
    final int ms = _endAtMs - DateTime.now().millisecondsSinceEpoch;
    return ms <= 0 ? 0 : (ms / 1000).ceil();
  }

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      _secondsLeft.value = _remaining();
      if (_secondsLeft.value <= 0 && !_submitted) _submit();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final TextEditingController c in _written.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() {
    if (_submitted) return;
    _timer?.cancel();
    FocusScope.of(context).unfocus();
    setState(() => _submitted = true);
  }

  Future<void> _confirmSubmit() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext c) => AlertDialog(
        title: Text(tr('Submit করবে?', 'Submit now?')),
        content: Text(
          tr(
            'Submit করলে মডেল উত্তর দেখাবে, নিজে মিলিয়ে mark দেবে।',
            'Submitting shows model answers for self-marking.',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(c).pop(false),
            child: Text(tr('আরো লিখি', 'Keep writing')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(c).pop(true),
            child: Text(tr('Submit করো', 'Submit')),
          ),
        ],
      ),
    );
    if (ok == true && mounted) _submit();
  }

  void _setMark(Question q, bool ok) {
    setState(() => _mark[q.id] = ok);
    unawaited(WrongNotebook.instance.record(q, ok, 'chapter'));
  }

  String _clock(int seconds) {
    final int m = max(0, seconds) ~/ 60;
    final int s = max(0, seconds) % 60;
    return isEn
        ? '$m:${s.toString().padLeft(2, '0')}'
        : '${numStr(m)}:${bnNum(s).padLeft(2, '০')}';
  }

  @override
  Widget build(BuildContext context) {
    final int right = _mark.values.where((bool v) => v).length;
    final int wrong = _mark.values.where((bool v) => !v).length;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Column(
            children: <Widget>[
              ValueListenableBuilder<int>(
                valueListenable: _secondsLeft,
                builder: (BuildContext context, int seconds, Widget? _) => Container(
                  margin: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: <Color>[
                        Color(0xFF0E6B5C),
                        Color(0xFF12836F),
                        Color(0xFFD98A1F),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        _submitted
                            ? Icons.fact_check_rounded
                            : Icons.timer_rounded,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _submitted
                              ? tr(
                                  'নিজের mark: সঠিক ${numStr(right)} · ভুল ${numStr(wrong)} · বাকি ${numStr(widget.questions.length - _mark.length)}',
                                  'Self-marked: right $right · wrong $wrong · left ${widget.questions.length - _mark.length}',
                                )
                              : tr(
                                  'বাকি সময় ${_clock(seconds)} · ${numStr(widget.questions.length)}টা CQ',
                                  'Time left ${_clock(seconds)} · ${widget.questions.length} CQ',
                                ),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      if (!_submitted)
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: const Color(0xFF0E6B5C),
                            minimumSize: const Size(0, 40),
                          ),
                          onPressed: _confirmSubmit,
                          child: Text(tr('Submit করো', 'Submit')),
                        ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.all(16),
                  cacheExtent: 300,
                  itemCount: widget.questions.length,
                  itemBuilder: (BuildContext context, int i) {
                    final Question q = widget.questions[i];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            MathText(
                              '${numStr(i + 1)}. ${q.stem}',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: kInk,
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _written.putIfAbsent(
                                q.id,
                                () => TextEditingController(),
                              ),
                              enabled: !_submitted,
                              minLines: 3,
                              maxLines: 10,
                              keyboardType: TextInputType.multiline,
                              decoration: InputDecoration(
                                hintText: tr(
                                  'তোমার উত্তর এখানে লেখো, অথবা খাতায় লিখে রাখো…',
                                  'Write your answer here, or on paper…',
                                ),
                                border: const OutlineInputBorder(),
                                filled: true,
                                fillColor: kSoft,
                              ),
                            ),
                            if (_submitted) ...<Widget>[
                              const SizedBox(height: 12),
                              Text(
                                tr('মডেল উত্তর', 'Model answer'),
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: kPrimary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              MathText(
                                q.answer,
                                answerSteps: true,
                                style: TextStyle(color: kInk, height: 1.45),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: <Widget>[
                                  Expanded(
                                    child: Text(
                                      tr(
                                        'তোমার উত্তর মিলেছে?',
                                        'Did your answer match?',
                                      ),
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: kInk,
                                      ),
                                    ),
                                  ),
                                  ChoiceChip(
                                    label: Text(tr('✓ ঠিক', '✓ Right')),
                                    selected: _mark[q.id] == true,
                                    onSelected: (_) => _setMark(q, true),
                                  ),
                                  const SizedBox(width: 6),
                                  ChoiceChip(
                                    label: Text(tr('✗ ভুল', '✗ Wrong')),
                                    selected: _mark[q.id] == false,
                                    onSelected: (_) => _setMark(q, false),
                                  ),
                                ],
                              ),
                            ],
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
                  child: Row(
                    children: <Widget>[
                      if (widget.onAgain != null) ...<Widget>[
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: widget.onAgain,
                            icon: const Icon(Icons.replay_rounded),
                            label: Text(tr('আবার দাও', 'Try again')),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.check_rounded),
                          label: Text(tr('শেষ, ফিরে যাও', 'Done, go back')),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
