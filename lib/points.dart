// gz rollout-3: পয়েন্ট + সূত্র PDF কেনা (preview B
// টিল-অ্যাম্বার অরোরা)। হিসাব server-side (gz.sql RPC):
// client balance বাড়াতে/কাটতে পারে না, daily cap ★৫০
// server-এই। Repeat practice/পরীক্ষায় rate কমে না
// (akter correction — diminishing বাদ)। Guest/author
// পয়েন্ট পায় না। SQL না চালালে app ভাঙে না, পয়েন্ট
// শুধু চালু হবে না (state আসবে না)।
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_service.dart';
import 'guest.dart';
import 'i18n.dart';
import 'store.dart';
import 'theme.dart';

/// Category: তুলনা শুধু নিজের category-তে (rollout 4)।
const List<(String, String, String)> kPointCategories =
    <(String, String, String)>[
      ('c6', 'ক্লাস ৬', 'Class 6'),
      ('c7', 'ক্লাস ৭', 'Class 7'),
      ('c8', 'ক্লাস ৮', 'Class 8'),
      ('c9', 'ক্লাস ৯', 'Class 9'),
      ('c10', 'ক্লাস ১০', 'Class 10'),
      ('ssc', 'SSC পরীক্ষার্থী', 'SSC candidate'),
      ('inter1', 'Intermediate প্রথম বর্ষ', 'Intermediate 1st year'),
      ('hsc', 'HSC পরীক্ষার্থী', 'HSC candidate'),
      ('admission', 'Admission', 'Admission'),
    ];

String pointCategoryLabel(String key) {
  for (final (String k, String bn, String en) in kPointCategories) {
    if (k == key) return tr(bn, en);
  }
  return key;
}

/// Customize class ১–৫ হলে পয়েন্ট UI-ই নেই।
bool get pointsUiVisible {
  final Store s = Store.instance;
  if (AuthController.instance.isRealAuthor) return false;
  if (s.customizeEnabled && s.customizeClass >= 1 && s.customizeClass <= 5) {
    return false;
  }
  return true;
}

class PointsState {
  const PointsState({
    this.category = '',
    this.earned = 0,
    this.spent = 0,
    this.balance = 0,
    this.today = 0,
    this.owned = const <String>[],
    this.loaded = false,
  });
  final String category;
  final int earned;
  final int spent;
  final int balance;
  final int today;
  final List<String> owned;
  final bool loaded;
  bool owns(String bookKey) => owned.contains(bookKey);
}

class PointsService {
  PointsService._();
  static final PointsService instance = PointsService._();
  final ValueNotifier<PointsState> state = ValueNotifier<PointsState>(
    const PointsState(),
  );
  String _uid = '';
  bool _loading = false;

  bool get _eligible =>
      AuthController.instance.signedIn &&
      !isGuest &&
      !AuthController.instance.isRealAuthor;

  SupabaseClient get _db => Supabase.instance.client;

  PointsState _parse(dynamic r) {
    if (r is! Map) return const PointsState();
    int n(String k) => (r[k] as num?)?.toInt() ?? 0;
    return PointsState(
      category: '${r['category'] ?? ''}',
      earned: n('earned'),
      spent: n('spent'),
      balance: n('balance'),
      today: n('today'),
      owned: <String>[
        for (final dynamic e in (r['owned'] as List? ?? const <dynamic>[]))
          '$e',
      ],
      loaded: true,
    );
  }

  Future<PointsState> refresh({bool force = false}) async {
    final String uid = AuthController.instance.user?.id ?? '';
    if (!_eligible || uid.isEmpty) {
      if (state.value.loaded) state.value = const PointsState();
      _uid = '';
      return state.value;
    }
    if (!force && _uid == uid && state.value.loaded) return state.value;
    if (_loading) return state.value;
    _loading = true;
    try {
      final dynamic r = await _db
          .rpc<dynamic>('examelia_points_state')
          .timeout(const Duration(seconds: 10));
      if (AuthController.instance.user?.id == uid) {
        _uid = uid;
        state.value = _parse(r);
      }
    } catch (_) {
      // gz.sql না চালালে/offline: আগের cache-ই থাকবে।
    } finally {
      _loading = false;
    }
    return state.value;
  }

  Future<String> setCategory(String category) async {
    if (!_eligible) return 'login';
    try {
      final dynamic r = await _db
          .rpc<dynamic>(
            'examelia_points_set_category',
            params: <String, dynamic>{'p_category': category},
          )
          .timeout(const Duration(seconds: 10));
      if (r is Map) {
        state.value = _parse(r);
        _uid = AuthController.instance.user?.id ?? '';
        return '${r['status'] ?? 'ok'}';
      }
    } catch (_) {}
    return 'error';
  }

  /// পয়েন্ট যোগ (server হিসাব করে)। ফেরত: কত পেল।
  /// source: live/self/chapter/practice/wrong।
  Future<int> award({
    required String source,
    required int correct,
    required int total,
    required int classNo,
    required String ref,
  }) async {
    if (!_eligible || correct <= 0 || ref.isEmpty) return 0;
    try {
      final dynamic r = await _db
          .rpc<dynamic>(
            'examelia_points_award',
            params: <String, dynamic>{
              'p_source': source,
              'p_correct': correct,
              'p_total': total,
              'p_class_no': classNo,
              'p_ref': ref,
            },
          )
          .timeout(const Duration(seconds: 10));
      if (r is Map) {
        state.value = _parse(r);
        _uid = AuthController.instance.user?.id ?? '';
        return (r['awarded'] as num?)?.toInt() ?? 0;
      }
    } catch (_) {}
    return 0;
  }

  /// সূত্র বই কেনা: দাম server হিসাব করে
  /// (পৃষ্ঠা × সাধারণ ৫/গ্রুপ ৬, ১০-এর ঘরে round)।
  /// ফেরত status: ok/owned/no_balance/no_category/error।
  Future<(String, int)> buyFormula({
    required String bookKey,
    required int pages,
    required bool isGroup,
  }) async {
    if (!_eligible) return ('login', 0);
    try {
      final dynamic r = await _db
          .rpc<dynamic>(
            'examelia_points_buy_formula',
            params: <String, dynamic>{
              'p_book_key': bookKey,
              'p_pages': pages,
              'p_is_group': isGroup,
            },
          )
          .timeout(const Duration(seconds: 15));
      if (r is Map) {
        state.value = _parse(r);
        _uid = AuthController.instance.user?.id ?? '';
        return ('${r['status'] ?? 'error'}', (r['cost'] as num?)?.toInt() ?? 0);
      }
    } catch (_) {}
    return ('error', 0);
  }
}

/// সূত্র PDF-এর আনুমানিক পৃষ্ঠা: প্রতি পৃষ্ঠায় ~১২ সূত্র।
int formulaPdfPages(int formulaCount) {
  if (formulaCount <= 0) return 1;
  final int p = (formulaCount / 12).ceil();
  return p < 1 ? 1 : (p > 200 ? 200 : p);
}

int formulaBookCost(int pages, bool isGroup) {
  final int raw = pages * (isGroup ? 6 : 5);
  final int rounded = ((raw + 5) ~/ 10) * 10;
  return rounded < 10 ? 10 : rounded;
}

void openPoints(BuildContext context) {
  Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const PointsScreen()));
}

/// Home কার্ড: balance + আজকের অর্জন; guest-এ login ডাক।
class PointsHomeCard extends StatelessWidget {
  const PointsHomeCard({super.key});
  @override
  Widget build(BuildContext context) {
    if (!pointsUiVisible) return const SizedBox.shrink();
    unawaited(PointsService.instance.refresh());
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => openPoints(context),
          child: Ink(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[
                  Color(0xFF0B4F45),
                  Color(0xFF12836F),
                  Color(0xFFD98A1F),
                ],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white.withValues(alpha: 0.45)),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: const Color(0xFF0B4F45).withValues(alpha: 0.35),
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
                      Icons.star_rounded,
                      color: Color(0xFFFFC94D),
                      size: 32,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: ValueListenableBuilder<PointsState>(
                      valueListenable: PointsService.instance.state,
                      builder: (BuildContext c, PointsState s, Widget? _) {
                        final bool guest =
                            isGuest || !AuthController.instance.signedIn;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              tr('আমার পয়েন্ট', 'My points'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 19,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            Text(
                              guest
                                  ? tr(
                                      'পয়েন্ট চালু করতে login করো',
                                      'Log in to start earning points',
                                    )
                                  : s.category.isEmpty
                                  ? tr(
                                      'তোমার ক্লাস বাছলেই পয়েন্ট চালু হবে',
                                      'Pick your class to start earning',
                                    )
                                  : tr(
                                      'বাকি আছে ★${numStr(s.balance)} · আজ ★${numStr(s.today)}/${numStr(50)}',
                                      'Balance ★${s.balance} · today ★${s.today}/50',
                                    ),
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.92),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        );
                      },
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

class PointsScreen extends StatefulWidget {
  const PointsScreen({super.key});
  @override
  State<PointsScreen> createState() => _PointsScreenState();
}

class _PointsScreenState extends State<PointsScreen> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(PointsService.instance.refresh(force: true));
  }

  Future<void> _pick(String category) async {
    if (_busy) return;
    setState(() => _busy = true);
    final String st = await PointsService.instance.setCategory(category);
    if (!mounted) return;
    setState(() => _busy = false);
    final String msg = switch (st) {
      'ok' => tr('হয়ে গেছে — পয়েন্ট চালু', 'Done — points are on'),
      'too_soon' => tr(
        'Category মাসে একবারই বদলানো যায়',
        'Category can change once a month',
      ),
      _ => tr(
        'হয়নি — ইন্টারনেট দেখে আবার চেষ্টা করো',
        'Failed — check internet and retry',
      ),
    };
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Widget _stat(String label, int value, bool highlight) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        decoration: BoxDecoration(
          color: highlight
              ? const Color(0xFFFFC94D).withValues(alpha: 0.28)
              : Colors.white.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
        ),
        child: Column(
          children: <Widget>[
            Text(
              '★${numStr(value)}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w900,
              ),
            ),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.92),
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _rule(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 19, color: kPrimary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: kInk,
                fontSize: 13.5,
                height: 1.45,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool guest = isGuest || !AuthController.instance.signedIn;
    return Scaffold(
      appBar: AppBar(title: Text(tr('আমার পয়েন্ট', 'My points'))),
      body: ValueListenableBuilder<PointsState>(
        valueListenable: PointsService.instance.state,
        builder: (BuildContext c, PointsState s, Widget? _) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[
                      Color(0xFF0B4F45),
                      Color(0xFF12836F),
                      Color(0xFFD98A1F),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.45),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      guest
                          ? tr(
                              'পয়েন্ট চালু করতে login করো',
                              'Log in to start earning points',
                            )
                          : s.category.isEmpty
                          ? tr(
                              'তোমার ক্লাস বাছো, পয়েন্ট চালু হবে',
                              'Pick your class to start earning',
                            )
                          : '${pointCategoryLabel(s.category)} · ${tr('আজ', 'today')} ★${numStr(s.today)}/${numStr(50)}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: <Widget>[
                        _stat(
                          tr('মোট অর্জিত', 'Total earned'),
                          s.earned,
                          false,
                        ),
                        const SizedBox(width: 8),
                        _stat(tr('খরচ হয়েছে', 'Spent'), s.spent, false),
                        const SizedBox(width: 8),
                        _stat(tr('বাকি আছে', 'Balance'), s.balance, true),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: (s.today / 50).clamp(0, 1).toDouble(),
                        minHeight: 8,
                        backgroundColor: Colors.white.withValues(alpha: 0.25),
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          Color(0xFFFFC94D),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (!guest) ...<Widget>[
                const SizedBox(height: 18),
                Text(
                  tr('তোমার category', 'Your category'),
                  style: TextStyle(
                    color: kInk,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  tr(
                    'পয়েন্ট শুধু নিজের category-র পড়া থেকে। Category মাসে একবার বদলানো যায়।',
                    'Points only from your own category. Category can change once a month.',
                  ),
                  style: TextStyle(color: kMuted, fontSize: 12.5, height: 1.4),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final (String k, String bn, String en)
                        in kPointCategories)
                      ChoiceChip(
                        label: Text(tr(bn, en)),
                        selected: s.category == k,
                        onSelected: _busy ? null : (_) => _pick(k),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 20),
              Text(
                tr('কীভাবে পয়েন্ট পাবে', 'How to earn'),
                style: TextStyle(
                  color: kInk,
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 12),
              _rule(
                Icons.groups_rounded,
                tr(
                  'Live Exam-এ প্রতি সঠিক উত্তরে ★২',
                  'Live Exam: ★2 per correct answer',
                ),
              ),
              _rule(
                Icons.timer_rounded,
                tr(
                  'Self Test / অধ্যায় পরীক্ষায় প্রতি সঠিকে ★১',
                  'Self Test / chapter exam: ★1 per correct',
                ),
              ),
              _rule(
                Icons.menu_book_rounded,
                tr(
                  'Practice-এ প্রতি ৫ সঠিকে ★১ (উত্তর দেখে ফেললে নয়)',
                  'Practice: ★1 per 5 correct (not if you saw the answer)',
                ),
              ),
              _rule(
                Icons.fact_check_rounded,
                tr(
                  'ভুলের খাতার ভুল ঠিক করলে ★১',
                  'Fixing a notebook mistake: ★1',
                ),
              ),
              _rule(
                Icons.emoji_events_rounded,
                tr(
                  'পরীক্ষায় ৮০%+ পেলে বোনাস ★৫, দিনের প্রথম পরীক্ষায় ★২',
                  '80%+ bonus ★5, first exam of the day ★2',
                ),
              ),
              _rule(
                Icons.repeat_rounded,
                tr(
                  'একই অধ্যায় বারবার practice/পরীক্ষা দিলেও পয়েন্ট একই হারে — কমবে না',
                  'Repeating a chapter earns at the same rate — never less',
                ),
              ),
              _rule(
                Icons.today_rounded,
                tr(
                  'দিনে সর্বোচ্চ ★৫০। শুধু ক্লাস ৬–Admission, নিজের category-র পড়া থেকে।',
                  'Max ★50 a day. Class 6–Admission, own category only.',
                ),
              ),
              const SizedBox(height: 8),
              Text(
                tr('পয়েন্ট দিয়ে কী হবে', 'What points buy'),
                style: TextStyle(
                  color: kInk,
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 12),
              _rule(
                Icons.picture_as_pdf_rounded,
                tr(
                  'বইয়ের সব সূত্র একসঙ্গে PDF: সাধারণ বিষয় পৃষ্ঠা × ★৫, গ্রুপের বিষয় পৃষ্ঠা × ★৬। কেনা বই চিরদিন খোলা, খরচে মোট অর্জিত কমে না।',
                  'Whole-book formula PDF: common subjects pages × ★5, group subjects pages × ★6. Bought books stay open forever; spending never lowers total earned.',
                ),
              ),
              if (s.owned.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  tr('কেনা সূত্র বই', 'Bought formula books'),
                  style: TextStyle(
                    color: kInk,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 8),
                for (final String b in s.owned)
                  ListTile(
                    dense: true,
                    leading: Icon(Icons.lock_open_rounded, color: kPrimary),
                    title: Text(b.replaceAll('|', ' · ')),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}
