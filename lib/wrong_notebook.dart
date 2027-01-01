// gx rollout-1: ভুলের খাতা + অধ্যায় অগ্রগতি (preview B
// টিল-অ্যাম্বার অরোরা)। Account-bound local storage: key-তে
// uid, guest/অন্য account কখনো দেখবে না। Firestore sync
// পরে — Rules খোলা থাকায় personal data এখন সেখানে নয়।
// Repeat practice-এ পয়েন্ট কমবে না (akter correction):
// এই round-এ পয়েন্টই নেই, rate পরের round-এ unchanged।
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_service.dart';
import 'guest.dart';
import 'i18n.dart';
import 'points.dart';
import 'store.dart';
import 'theme.dart';

class WrongEntry {
  WrongEntry(
    this.q,
    this.wrongCount,
    this.streak,
    this.lastWrongAt,
    this.source,
  );
  Question q;
  int wrongCount;
  int streak;
  int lastWrongAt;
  String source;
}

class ChapterProgress {
  ChapterProgress(
    this.key,
    this.subject,
    this.chapter,
    this.ids,
    this.total,
    this.lastAt,
  );
  final String key;
  String subject;
  String chapter;
  Set<String> ids;
  int total;
  int lastAt;
  double get percent =>
      total <= 0 ? 0 : (ids.length / total).clamp(0, 1).toDouble();
}

class WrongNotebook {
  WrongNotebook._();
  static final WrongNotebook instance = WrongNotebook._();
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  String? get _uid {
    final AuthController a = AuthController.instance;
    if (!a.signedIn || isGuest) return null;
    final String id = a.user?.id ?? '';
    return id.isEmpty ? null : id;
  }

  bool get available => _uid != null;

  Future<Map<String, dynamic>> _read(String kind) async {
    final String? uid = _uid;
    if (uid == null) return <String, dynamic>{};
    final SharedPreferences p = await SharedPreferences.getInstance();
    try {
      final dynamic v = jsonDecode(p.getString('gx_${kind}_$uid') ?? '{}');
      return v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  Future<void> _write(String kind, Map<String, dynamic> m) async {
    final String? uid = _uid;
    if (uid == null) return;
    final SharedPreferences p = await SharedPreferences.getInstance();
    await p.setString('gx_${kind}_$uid', jsonEncode(m));
    revision.value++;
  }

  /// একটা উত্তর record: ভুল হলে খাতায়, ঠিক হলে streak;
  /// ২ বার ঠিক = খাতা থেকে বাদ। Progress-ও এখানেই।
  Future<void> record(Question q, bool correct, String source) async {
    if (_uid == null || q.id.isEmpty) return;
    final Map<String, dynamic> nb = await _read('wrong');
    final Map<String, dynamic> cur = Map<String, dynamic>.from(
      (nb[q.id] as Map?) ?? <dynamic, dynamic>{},
    );
    if (correct) {
      final int streak = ((cur['streak'] as num?)?.toInt() ?? 0) + 1;
      if (cur.isNotEmpty && streak >= 2) {
        nb.remove(q.id);
      } else if (cur.isNotEmpty) {
        cur['streak'] = streak;
        nb[q.id] = cur;
      }
    } else {
      nb[q.id] = <String, dynamic>{
        'q': q.toJson(),
        'wrongCount': ((cur['wrongCount'] as num?)?.toInt() ?? 0) + 1,
        'streak': 0,
        'lastWrongAt': DateTime.now().millisecondsSinceEpoch,
        'source': source,
      };
    }
    await _write('wrong', nb);
    await _progress(q);
  }

  Future<void> recordBatch(List<(Question, bool)> items, String source) async {
    for (final (Question q, bool ok) in items) {
      await record(q, ok, source);
    }
  }

  Future<void> _progress(Question q) async {
    final Map<String, dynamic> all = await _read('progress');
    final String key = '${q.classNo}|${q.subject}|${q.chapter}';
    final Map<String, dynamic> cur = Map<String, dynamic>.from(
      (all[key] as Map?) ?? <dynamic, dynamic>{},
    );
    final Set<String> ids = <String>{
      for (final dynamic e in (cur['ids'] as List? ?? const <dynamic>[]))
        e.toString(),
      q.id,
    };
    all[key] = <String, dynamic>{
      'subject': q.subject,
      'chapter': q.chapter,
      'ids': ids.toList(),
      'total': (cur['total'] as num?)?.toInt() ?? 0,
      'lastAt': DateTime.now().millisecondsSinceEpoch,
    };
    await _write('progress', all);
  }

  /// অধ্যায়ের মোট প্রশ্ন জানা থাকলে percent ঠিক হবে।
  Future<void> setChapterTotal(
    int classNo,
    String subject,
    String chapter,
    int total,
  ) async {
    if (_uid == null || total <= 0) return;
    final Map<String, dynamic> all = await _read('progress');
    final String key = '$classNo|$subject|$chapter';
    final Map<String, dynamic> cur = Map<String, dynamic>.from(
      (all[key] as Map?) ?? <dynamic, dynamic>{},
    );
    if (((cur['total'] as num?)?.toInt() ?? 0) == total) return;
    cur['subject'] = subject;
    cur['chapter'] = chapter;
    cur['ids'] = cur['ids'] ?? <String>[];
    cur['total'] = total;
    cur['lastAt'] = cur['lastAt'] ?? 0;
    all[key] = cur;
    await _write('progress', all);
  }

  Future<List<WrongEntry>> entries() async {
    final Map<String, dynamic> nb = await _read('wrong');
    final List<WrongEntry> out = <WrongEntry>[];
    for (final MapEntry<String, dynamic> e in nb.entries) {
      if (e.value is! Map) continue;
      final Map<String, dynamic> m = Map<String, dynamic>.from(e.value as Map);
      if (m['q'] is! Map) continue;
      out.add(
        WrongEntry(
          Question.fromJson(Map<String, dynamic>.from(m['q'] as Map)),
          (m['wrongCount'] as num?)?.toInt() ?? 1,
          (m['streak'] as num?)?.toInt() ?? 0,
          (m['lastWrongAt'] as num?)?.toInt() ?? 0,
          '${m['source'] ?? ''}',
        ),
      );
    }
    // আজকের রিভিশন: বেশি ভুল + পুরনো আগে।
    out.sort((WrongEntry a, WrongEntry b) {
      final int c = b.wrongCount.compareTo(a.wrongCount);
      return c != 0 ? c : a.lastWrongAt.compareTo(b.lastWrongAt);
    });
    return out;
  }

  Future<List<ChapterProgress>> progress() async {
    final Map<String, dynamic> all = await _read('progress');
    final List<ChapterProgress> out = <ChapterProgress>[];
    for (final MapEntry<String, dynamic> e in all.entries) {
      if (e.value is! Map) continue;
      final Map<String, dynamic> m = Map<String, dynamic>.from(e.value as Map);
      out.add(
        ChapterProgress(
          e.key,
          '${m['subject'] ?? ''}',
          '${m['chapter'] ?? ''}',
          <String>{
            for (final dynamic x in (m['ids'] as List? ?? const <dynamic>[]))
              x.toString(),
          },
          (m['total'] as num?)?.toInt() ?? 0,
          (m['lastAt'] as num?)?.toInt() ?? 0,
        ),
      );
    }
    out.sort(
      (ChapterProgress a, ChapterProgress b) => b.lastAt.compareTo(a.lastAt),
    );
    return out;
  }
}

void openWrongNotebook(BuildContext context) {
  Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const WrongNotebookScreen()));
}

/// Home কার্ড — guest-এ login ডাক, login-এ খাতা খোলে।
class WrongNotebookHomeCard extends StatelessWidget {
  const WrongNotebookHomeCard({super.key});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => openWrongNotebook(context),
          child: Ink(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[
                  Color(0xFF0E6B5C),
                  Color(0xFF12836F),
                  Color(0xFFD98A1F),
                ],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white.withValues(alpha: 0.45)),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: const Color(0xFF0E6B5C).withValues(alpha: 0.35),
                  blurRadius: 12,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.20),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.35),
                      ),
                    ),
                    child: const Icon(
                      Icons.menu_book_rounded,
                      color: Colors.white,
                      size: 30,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          tr('ভুলের খাতা', 'Wrong-answer notebook'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          tr(
                            'ভুলগুলো জমে থাকবে, রিভিশন দিলেই মুছবে',
                            'Mistakes collect here — revise to clear them',
                          ),
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.9),
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.arrow_forward_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class WrongNotebookScreen extends StatefulWidget {
  const WrongNotebookScreen({super.key});
  @override
  State<WrongNotebookScreen> createState() => _WrongNotebookScreenState();
}

class _WrongNotebookScreenState extends State<WrongNotebookScreen> {
  List<WrongEntry> _entries = <WrongEntry>[];
  List<ChapterProgress> _progress = <ChapterProgress>[];
  bool _loading = true;
  final Map<String, int> _picked = <String, int>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final List<WrongEntry> e = await WrongNotebook.instance.entries();
    final List<ChapterProgress> p = await WrongNotebook.instance.progress();
    if (!mounted) return;
    setState(() {
      _entries = e;
      _progress = p;
      _loading = false;
    });
  }

  Future<void> _answer(WrongEntry e, int i) async {
    final int? c = correctOptionIndex(e.q);
    if (c == null) return;
    setState(() => _picked[e.q.id] = i);
    await WrongNotebook.instance.record(e.q, i == c, 'notebook');
    if (i == c) {
      unawaited(
        PointsService.instance.award(
          source: 'wrong',
          correct: 1,
          total: 1,
          classNo: e.q.classNo,
          ref: e.q.id,
        ),
      );
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final bool guest = !WrongNotebook.instance.available;
    return Scaffold(
      appBar: AppBar(title: Text(tr('ভুলের খাতা', 'Wrong-answer notebook'))),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[Color(0xFFE3F2EE), Color(0xFFFFF6E3)],
          ),
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: guest
                ? _empty(
                    Icons.lock_rounded,
                    tr(
                      'Login করলেই ভুলের খাতা চালু হবে',
                      'Log in to start your notebook',
                    ),
                    tr(
                      'Guest অবস্থায় ভুল জমা হয় না।',
                      'Mistakes are not saved as guest.',
                    ),
                  )
                : _loading
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: <Widget>[
                      _header(),
                      if (_progress.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 16),
                        Text(
                          tr('অধ্যায় অগ্রগতি', 'Chapter progress'),
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                            color: kInk,
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (final ChapterProgress p in _progress.take(10))
                          _progressCard(p),
                      ],
                      const SizedBox(height: 16),
                      Text(
                        tr('আজকের রিভিশন', "Today's revision"),
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: kInk,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (_entries.isEmpty)
                        _empty(
                          Icons.celebration_rounded,
                          tr('খাতা খালি — দারুণ!', 'Notebook empty — great!'),
                          tr(
                            'ভুল হলেই এখানে জমবে, ২ বার ঠিক করলে মুছে যাবে।',
                            'Mistakes land here; two correct answers clear them.',
                          ),
                        )
                      else
                        for (final WrongEntry e in _entries.take(30))
                          _entryCard(e),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: <Color>[
            Color(0xFF0E6B5C),
            Color(0xFF12836F),
            Color(0xFFD98A1F),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.menu_book_rounded, color: Colors.white, size: 36),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  tr(
                    'খাতায় ${numStr(_entries.length)}টি প্রশ্ন',
                    '${_entries.length} questions in notebook',
                  ),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  tr(
                    '২ বার ঠিক করলেই খাতা থেকে যাবে',
                    'Two correct answers remove a question',
                  ),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _progressCard(ChapterProgress p) {
    final int pct = (p.percent * 100).round();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    '${p.subject} · ${p.chapter}',
                    style: TextStyle(fontWeight: FontWeight.w800, color: kInk),
                  ),
                ),
                Text(
                  p.total > 0 ? '${numStr(pct)}%' : numStr(p.ids.length),
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    color: kPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: p.total > 0 ? p.percent : null,
                minHeight: 8,
                backgroundColor: kSoft,
                color: const Color(0xFFD98A1F),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              tr(
                '${numStr(p.ids.length)}টি প্রশ্ন প্র্যাকটিস হয়েছে',
                '${p.ids.length} questions practised',
              ),
              style: TextStyle(color: kMuted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _entryCard(WrongEntry e) {
    final Question q = e.q;
    final int? correct = correctOptionIndex(q);
    final int? picked = _picked[q.id];
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              '${q.subject} · ${q.chapter}',
              style: TextStyle(
                color: kMuted,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              q.stem,
              style: TextStyle(
                color: kInk,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            if (q.type == 'mcq' && correct != null)
              for (int i = 0; i < q.options.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _answer(e, i),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: picked == null
                            ? kSoft
                            : i == correct
                            ? const Color(0xFFDFF3EA)
                            : i == picked
                            ? const Color(0xFFFBE3E3)
                            : kSoft,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: kBorder),
                      ),
                      child: Text(q.options[i], style: TextStyle(color: kInk)),
                    ),
                  ),
                )
            else if (q.answer.isNotEmpty)
              Text(
                '${tr('উত্তর', 'Answer')}: ${q.answer}',
                style: TextStyle(color: kPrimary, fontWeight: FontWeight.w700),
              ),
            Text(
              tr(
                '${numStr(e.wrongCount)} বার ভুল · ঠিক ধারাবাহিক ${numStr(e.streak)}/২',
                'Wrong ${e.wrongCount}× · correct streak ${e.streak}/2',
              ),
              style: TextStyle(color: kMuted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _empty(IconData icon, String title, String sub) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 64, color: const Color(0xFF12836F)),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w900,
                color: kInk,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              sub,
              textAlign: TextAlign.center,
              style: TextStyle(color: kMuted),
            ),
          ],
        ),
      ),
    );
  }
}
