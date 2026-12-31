// পরিচালনা — শুধু Supabase-এ অধিকার দেওয়া মেইলের জন্য।
// আসল ক্ষমতা সার্ভারের RLS ঠিক করে; এই screen শুধু দেখায়।

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show compute, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'auth_service.dart';
import 'data.dart';
import 'firestore_service.dart';
import 'i18n.dart';
import 'management_stats.dart';
import 'pack_migration.dart';
import 'question_copy_migration.dart';
import 'math_text.dart';
import 'screens.dart' show DownloadCentreScreen;
import 'store.dart';
import 'theme.dart';
import 'translation_service.dart';
import 'visitor_count.dart';

// eo slow: RegExp compile একবারই (প্রতি build/card/PDF-এ নয়)।
final RegExp _eoRe1 = RegExp(r'[0-9]');
final RegExp _eoRe2 = RegExp(r'[0-9০-৯]');
final RegExp _eoRe3 = RegExp(r'[\s,]');
final RegExp _eoRe4 = RegExp(r'[০-৯]');
final RegExp _eoRe5 = RegExp(r'\n---\n?');
final RegExp _eoRe6 = RegExp(r'^\uFEFF?\s*');

// Admission (13) প্রশ্ন HSC (11)-তেও দেখাবে; HSC প্রশ্ন Admission-এ নয়।
// এই helper data.dart-তেও আছে; এখানে আবার রাখা হলো যাতে কোনো একটা
// ফাইল GitHub-এ না পৌঁছালেও build না ভাঙে (local definition-ই আগে
// ব্যবহৃত হয়, imported-টা ঢাকা পড়ে — Dart-এ এটা বৈধ)।
bool classVisibleIn(int storedClassNo, int wantClassNo) {
  final int stored = normalizeClassNo(storedClassNo);
  final int want = normalizeClassNo(wantClassNo);
  if (stored == want) return true;
  // একমুখী alias: Admission (13) প্রশ্ন HSC (11)-তেও দেখাবে,
  // কিন্তু HSC প্রশ্ন Admission-এ কখনোই নয়।
  return stored == 13 && want == 11;
}

List<int> visibleClassNos(int wantClassNo) {
  final int want = normalizeClassNo(wantClassNo);
  if (want == 9) return const <int>[9, 10];
  if (want == 11) return const <int>[11, 12, 13];
  if (want == 13) return const <int>[13]; // Admission: শুধু Admission
  return <int>[want];
}

/// বড় import JSON (৪-৫ MB) main thread-এ decode করলে
/// পরিচালনার পর্দা আটকে যেত (ANR audit ২০২৬-১২-২৩) —
/// isolate-এ decode (web-এ compute একই thread-এ চললেও
/// progress আগে দেখিয়ে তারপর কাজ শুরু হয়)।
Object? _decodeImportJson(String clean) => jsonDecode(clean);

/// বড় export JSON encode-ও isolate-এ (main thread নয়)।
String _encodeImportJson(Object? value) =>
    const JsonEncoder.withIndent('  ').convert(value);

/// Raw error ('$e') user-কে নয়: পরিচিত বার্তা যেমন আছে,
/// বাকি সব friendly রূপে (ভেতরের code/stack নয়)।
String _friendlyAuthorError(Object e) {
  if (e is FormatException && e.message.isNotEmpty) return e.message;
  if (e is StateError && e.message.isNotEmpty) return e.message;
  return friendlyAuthError(e);
}

/// সংখ্যার লেখা (দশমিক/percent/size-সহ) UI ভাষা অনুযায়ী:
/// বাংলা মোডে বাংলা সংখ্যা, English মোডে ইংরেজি।
String _bnDigits(String text) => isEn
    ? text
    : text.replaceAllMapped(
        _eoRe1, (Match m) => '০১২৩৪৫৬৭৮৯'[int.parse(m.group(0)!)]);

/// ধ্বংসাত্মক/বদলে-দেওয়া কাজের আগে একই confirm dialog।
Future<bool> _confirmAuthorAction(
  BuildContext context, {
  required String title,
  required String body,
  required String yesLabel,
}) async {
  final bool? yes = await showDialog<bool>(
    context: context,
    builder: (BuildContext c) => AlertDialog(
      title: Text(title),
      content: Text(body, style: const TextStyle(height: 1.45)),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(c).pop(false),
          child: Text(tr('না, এখন না', 'Not now')),
        ),
        FilledButton(
          onPressed: () => Navigator.of(c).pop(true),
          child: Text(yesLabel),
        ),
      ],
    ),
  );
  return yes == true;
}

/// Web/desktop-এ পরিচালনার তালিকা পুরো পর্দা জুড়ে বিশাল না হয়ে
/// মাঝখানে মোবাইলের মতো অনুপাতে (সর্বোচ্চ 760px) থাকে।
/// মোবাইলে প্রস্থ এর চেয়ে কম, তাই কোনো বদল হয় না।
Widget _managementColumn(Widget child, {double maxWidth = 760}) {
  return Center(
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}

/// পরিচালনার ভেতরের screen-গুলোতেও দৃশ্যমান back button (web + mobile)।
Widget exameliaBackButton(BuildContext context) {
  return IconButton(
    tooltip: tr('পেছনে', 'Back'),
    icon: const Icon(Icons.arrow_back),
    onPressed: () {
      if (Navigator.of(context).canPop()) Navigator.of(context).pop();
    },
  );
}

class AuthorDashboardScreen extends StatefulWidget {
  const AuthorDashboardScreen({super.key});
  @override
  State<AuthorDashboardScreen> createState() => _AuthorDashboardScreenState();
}

class _AuthorDashboardScreenState extends State<AuthorDashboardScreen> {
  // ej: পরিচালনার ওপরে দুই tab — Firestore (default) | Supabase।
  // File storage শুধু Supabase tab-এ; Firestore tab-এ প্রশ্ন import
  // আর translation। Login/session আগের মতোই (Supabase), ছোঁয়া হয়নি।
  int _backendTab = 0; // 0 = Firestore, 1 = Supabase

  // ez: দুই database-এর হিসাব পাশাপাশি (tab যেটাই থাকুক)।
  // Cache থেকে সঙ্গে সঙ্গে, background-এ নতুন; একটার error
  // অন্যটাকে আটকায় না।
  final ManagementStatsService _statsService = ManagementStatsService();
  ManagementDbStats? _supaStats;
  ManagementDbStats? _fsStats;
  String? _supaStatsError;
  String? _fsStatsError;
  bool _supaStatsLoading = true;
  // ft: translation fill batch (class by class)।
  bool _trFillRunning = false;
  bool _trFillStop = false;
  String _trFillStatus = '';
  bool _fsStatsLoading = true;
  int _statsGen = 0;

  /// ড্যাশবোর্ড টেবিলের সারি (Supabase থেকে live)।
  List<DashboardRow>? _dash;
  // Class অনুযায়ী dashboard সারি cache: ExpansionTile বন্ধ
  // থাকলেও children argument প্রতি build-এ ১১ ক্লাসের সব
  // সারি আবার বানাত (dashboard scroll slow)।
  List<DashboardRow>? _dashChildrenFor;
  final Map<int, List<Widget>> _dashChildrenCache = <int, List<Widget>>{};
  // ef: theme/language/font বদলালে cached widget পুরনো নয়।
  String _dashChildrenSig = '';
  bool _dashLoading = false;
  String? _dashError;
  // Generation guard: পুরনো load-এর ফল নতুনটাকে
  // overwrite করবে না (refresh পরপর চাপলে)।
  int _dashGen = 0;
  int _dashAutoRetries = 0;
  final Set<int> _dashExpanded = <int>{};
  Future<void>? _statsInFlight;
  // fo: আজকের + মোট visitor (শুধু সংখ্যা)।
  ({int today, int total})? _visitors;
  bool _visitorsLoaded = false;

  @override
  void initState() {
    super.initState();
    if (!AuthController.instance.isAuthor) return;
    PackMigration.loadProgress();
    QuestionCopyMigration.loadProgress().then((_) {
      // fp: switch চালু থাকলে পরিচালনা খুললেই আজকের
      // quota পর্যন্ত copy নিজে resume হবে।
      if ((QuestionCopyMigration.progress.value?.enabled ?? false) &&
          QuestionCopyMigration.progress.value?.status != 'done' &&
          !QuestionCopyMigration.isRunning) {
        unawaited(QuestionCopyMigration(
          fetchPage: (QuestionCopyScope scope, int offset, int limit) =>
              AuthController.instance.authorQuestionsFiltered(
            classNo: scope.classNo,
            subject: scope.subject,
            offset: offset,
            limit: limit,
          ),
        ).runDailyBatch());
      }
    });
    _load();
  }

  Future<void> _load({bool forceStats = false}) async {
    _dashAutoRetries = 0;
    _loadDashboard();
    _loadStats(forceSample: forceStats);
    fetchVisitorStats().then((({int today, int total})? v) {
      if (mounted) {
        setState(() {
          _visitors = v;
          _visitorsLoaded = true;
        });
      }
    });
  }

  /// fo: পরিচালনায় ঢুকলেই সবার ওপরে বড় করে মোট User
  /// (ক্লিকে user তালিকা) + আজকের/মোট visitor সংখ্যা।
  Widget _peopleCard() {
    Widget big(String label, String value, IconData icon,
        {VoidCallback? onTap, String? hint}) {
      return Expanded(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
            decoration: BoxDecoration(
              color: kSoft,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: kBorder),
            ),
            child: Column(
              children: <Widget>[
                Icon(icon, color: kPrimary, size: 24),
                const SizedBox(height: 4),
                Text(value,
                    style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w900,
                        color: kInk)),
                Text(label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: kMuted)),
                if (hint != null)
                  Text(hint,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11, color: kPrimary)),
              ],
            ),
          ),
        ),
      );
    }

    final int? users = _supaStats?.users;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                big(
                  tr('মোট User', 'Total users'),
                  users == null ? '…' : numStr(users),
                  Icons.groups,
                  hint: tr('ক্লিক করলে তালিকা', 'Tap for the list'),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => const AuthorUsersScreen()),
                  ),
                ),
                const SizedBox(width: 10),
                big(
                  tr('আজকের visitor', "Today's visitors"),
                  _visitors == null
                      ? (_visitorsLoaded ? '—' : '…')
                      : numStr(_visitors!.today),
                  Icons.visibility_outlined,
                ),
                const SizedBox(width: 10),
                big(
                  tr('মোট visitor', 'Total visitors'),
                  _visitors == null
                      ? (_visitorsLoaded ? '—' : '…')
                      : numStr(_visitors!.total),
                  Icons.people_outline,
                ),
              ],
            ),
            if (_visitorsLoaded && _visitors == null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                tr('Visitor সংখ্যা দেখতে একবার examelia-visitor-count-run-once.sql Supabase SQL Editor-এ Run করো।',
                    'Run examelia-visitor-count-run-once.sql once in the Supabase SQL Editor to see visitor counts.'),
                style: TextStyle(fontSize: 12, color: kAmber, height: 1.4),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// দুই database-এর হিসাব: cache আগে (instant), তারপর দুটোই
  /// background-এ আলাদা আলাদা refresh — একটা ধীর/error হলেও
  /// অন্যটা দেখাবে। পুরো প্রশ্ন টানা হয় না (count/RPC)।
  Future<void> _loadStats({bool forceSample = false}) {
    // ff: refresh বারবার চাপলে সমান্তরাল aggregation নয় —
    // চলতি fetch-ই ফেরত (quota বাঁচে)।
    return _statsInFlight ??=
        _loadStatsInner(forceSample: forceSample).whenComplete(() {
      _statsInFlight = null;
    });
  }

  Future<void> _loadStatsInner({bool forceSample = false}) async {
    final int gen = ++_statsGen;
    if (_supaStats == null || _fsStats == null) {
      final List<ManagementDbStats?> cached =
          await Future.wait(<Future<ManagementDbStats?>>[
        _statsService.cachedSupabase(),
        _statsService.cachedFirestore(),
      ]);
      if (!mounted || gen != _statsGen) return;
      setState(() {
        _supaStats ??= cached[0];
        _fsStats ??= cached[1];
      });
    }
    if (mounted) {
      setState(() {
        _supaStatsLoading = true;
        _fsStatsLoading = true;
      });
    }
    final Future<void> supaJob = _statsService.fetchSupabase().then((ManagementDbStats v) {
      if (mounted && gen == _statsGen) {
        setState(() {
          _supaStats = v;
          _supaStatsError = null;
          _supaStatsLoading = false;
        });
      }
    }).catchError((Object e) {
      if (mounted && gen == _statsGen) {
        setState(() {
          _supaStatsError = _friendlyAuthorError(e);
          _supaStatsLoading = false;
        });
      }
    });
    final Future<void> fsJob = _statsService
        .fetchFirestore(forceSample: forceSample)
        .then((ManagementDbStats v) {
      if (mounted && gen == _statsGen) {
        setState(() {
          _fsStats = v;
          _fsStatsError = null;
          _fsStatsLoading = false;
        });
      }
    }).catchError((Object e) {
      if (mounted && gen == _statsGen) {
        setState(() {
          _fsStatsError = _friendlyAuthorError(e);
          _fsStatsLoading = false;
        });
      }
    });
    // দুটোই শেষ না হওয়া পর্যন্ত in-flight — guard আসল।
    await Future.wait(<Future<void>>[supaJob, fsJob]);
  }

  Future<void> _loadDashboard() async {
    if (_dashLoading) return;
    final int gen = ++_dashGen;
    _dashLoading = true;
    // আগের সেভ করা হিসাব থাকলে সঙ্গে সঙ্গে দেখাও; নতুন হিসাব
    // background-এ এসে বদলে যাবে। Server ধীর হলেও ফাঁকা
    // screen/error দেখাবে না।
    if (_dash == null) {
      final List<DashboardRow>? cached =
          await AuthController.instance.cachedDashboardRows();
      if (cached != null && cached.isNotEmpty && mounted && gen == _dashGen) {
        setState(() => _dash = cached);
      }
    }
    if (mounted) setState(() {});
    try {
      final List<DashboardRow> rows =
          await AuthController.instance.authorDashboardRows();
      if (mounted && gen == _dashGen) {
        _dashAutoRetries = 0;
        setState(() {
          _dash = rows;
          _dashError = null;
        });
      }
    } catch (e) {
      // আগের হিসাব দেখানো থাকলে লাল error নয়, শুধু ছোট note।
      if (mounted && gen == _dashGen) {
        setState(() => _dashError = _dash != null
            ? tr(
                'সার্ভার ধীর — আগের হিসাবই দেখাচ্ছে, একটু পরে নিজে থেকে আবার চেষ্টা হবে।',
                'Server is slow — showing the last counts; it will retry by itself.')
            : tr('সার্ভার এখন ধীর — একটু পরে আবার চেষ্টা করো।',
                'Server is slow right now — try again in a moment.'));
      }
      // ff: নিজে থেকে সর্বোচ্চ ৩বার, backoff-সহ — অনন্ত
      // retry-তে server-এ চাপ নয়। এরপর manual refresh।
      if (_dashAutoRetries < 3) {
        _dashAutoRetries++;
        Future<void>.delayed(
            const Duration(seconds: 20) * (1 << (_dashAutoRetries - 1)), () {
          if (mounted && !_dashLoading) _loadDashboard();
        });
      }
    } finally {
      if (gen == _dashGen) {
        _dashLoading = false;
        if (mounted) setState(() {});
      }
    }
  }

  Widget _numCell(int value, {bool bold = false}) {
    return SizedBox(
      width: 48,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
        numStr(value),
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: bold ? FontWeight.w900 : FontWeight.w600,
          color: value == 0 ? kMuted : kInk,
        ),
        ),
      ),
    );
  }

  Widget _dashRow(DashboardRow r) {
    final bool uploaded = r.total > 0;
    final bool dark = Theme.of(context).brightness == Brightness.dark;
    final List<String> notes = <String>[
      if (!uploaded) tr('এখনো আপলোড হয়নি', 'Not uploaded yet'),
      if (r.hidden > 0)
        tr('লুকানো ${numStr(r.hidden)}টি', '${numStr(r.hidden)} hidden'),
    ];
    return Container(
      decoration: BoxDecoration(
        color: uploaded
            ? Colors.green.withValues(alpha: dark ? 0.22 : 0.13)
            : (dark ? Colors.transparent : Colors.white),
        borderRadius: BorderRadius.circular(8),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      margin: const EdgeInsets.only(bottom: 3),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(subjectLabel(r.subject),
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: kInk)),
                Text(
                  '${sourceLabelOf(r.source)}'
                  '${r.bookLabel.isEmpty ? '' : ' · ${r.bookLabel}'}'
                  '${notes.isEmpty ? '' : ' · ${notes.join(' · ')}'}',
                  style: TextStyle(
                    fontSize: 11,
                    color: uploaded ? kMuted : kAmber,
                  ),
                ),
              ],
            ),
          ),
          _numCell(r.mcq),
          _numCell(r.cq),
          _numCell(r.short),
          _numCell(r.total, bold: true),
        ],
      ),
    );
  }

  /// এক ক্লাসের সব সারি: প্রত্যাশিত বিষয়/উৎস (data.dart অনুযায়ী) +
  /// database-এ থাকা অতিরিক্ত বিষয়/উৎস/বিভাগও সারি হয়ে আসে।
  List<Widget> _dashClassChildren(int classNo) {
    final String sig =
        '${Store.instance.themeName}|${Store.instance.language}|${Store.instance.fontScale}';
    if (!identical(_dashChildrenFor, _dash) || sig != _dashChildrenSig) {
      _dashChildrenFor = _dash;
      _dashChildrenSig = sig;
      _dashChildrenCache.clear();
    }
    final List<Widget>? hit = _dashChildrenCache[classNo];
    if (hit != null) return hit;
    final List<Widget> built = _buildDashClassChildren(classNo);
    _dashChildrenCache[classNo] = built;
    return built;
  }

  List<Widget> _buildDashClassChildren(int classNo) {
    // পুরনো সেভ করা dashboard-এ বিভাগ/বানান ভিন্ন থাকলেও
    // আসল সারির সঙ্গে মিলিয়ে নেওয়া (নাহলে সংখ্যা 'নেই' দেখায়)।
    final Map<String, DashboardRow> byKey = <String, DashboardRow>{};
    for (final DashboardRow r in _dash ?? <DashboardRow>[]) {
      final String div = r.classNo <= 8 ? '' : r.division;
      final String key =
          '${r.classNo}|$div|${canonicalSubject(r.subject)}|${r.source}';
      final DashboardRow? prev = byKey[key];
      if (prev == null) {
        byKey[key] = DashboardRow(
          classNo: r.classNo,
          division: div,
          subject: canonicalSubject(r.subject),
          source: r.source,
        )
          ..mcq = r.mcq
          ..cq = r.cq
          ..short = r.short
          ..other = r.other
          ..hidden = r.hidden
          ..bookLabel = r.bookLabel;
      } else {
        prev.mcq += r.mcq;
        prev.cq += r.cq;
        prev.short += r.short;
        prev.other += r.other;
        prev.hidden += r.hidden;
      }
    }
    final Set<String> used = <String>{};
    DashboardRow rowFor(String division, String subject, String source) {
      // লেখক-বই (অক্ষরপত্র/মাহবুবুর রহমান/book) এই বিষয়ের
      // textbook-ই: textbook সারিতেই ওই সংখ্যা সবুজ দেখাবে,
      // পাশে আলাদা খালি textbook সারি থাকবে না।
      if (source == 'textbook' || source == 'general') {
        final DashboardRow merged = DashboardRow(
          classNo: classNo,
          division: division,
          subject: subject,
          source: source,
        );
        const List<String> bookSources = <String>[
          'textbook',
          'general',
          'akkharpatra',
          'mahbub',
          'book',
        ];
        final List<String> divs = <String>[
          division,
          ...?sharedSubjectDivisions['$classNo|$subject'],
        ];
        int aliasUsed = -1;
        for (final int c in visibleClassNos(classNo)) {
          for (final String d in divs) {
            for (final String src in bookSources) {
              if (src == 'general' && source != 'general') continue;
              if (src == 'textbook' && source != 'textbook') continue;
              final String k = '$c|$d|$subject|$src';
              used.add(k);
              final DashboardRow? r = byKey[k];
              if (r == null) continue;
              // Alias class-এর একই সারি দুইবার যোগ নয়: মূল class
              // আগে, alias শুধু মূলটায় কিছু না থাকলে (নিচে যাচাই)।
              if (c != classNo && merged.total > 0 && aliasUsed != c) {
                continue;
              }
              if (c != classNo) aliasUsed = c;
              merged.mcq += r.mcq;
              merged.cq += r.cq;
              merged.short += r.short;
              merged.other += r.other;
              merged.hidden += r.hidden;
              if (merged.bookLabel.isEmpty && r.bookLabel.isNotEmpty) {
                merged.bookLabel = r.bookLabel;
              }
            }
          }
        }
        // ff: বইয়ের নাম অনুমান নয় — শুধু আসল row-র
        // bookLabel থাকলেই দেখাবে (ভুল attribution নয়)।
        return merged;
      }
      final String key = '$classNo|$division|$subject|$source';
      used.add(key);
      DashboardRow? row = byKey[key];
      // Shared বিষয় (যেমন SSC বিজ্ঞান): প্রশ্ন এক বিভাগের নামে
      // তোলা থাকলেও অন্য বিভাগের সারিতেও একই সংখ্যা সবুজ দেখাবে।
      // মোট হিসাবে database-এর সারি একবারই গোনা হয় (নিচের total)।
      final List<String>? shared = sharedSubjectDivisions['$classNo|$subject'];
      if (shared != null) {
        for (final String d in shared) {
          used.add('$classNo|$d|$subject|$source');
          row ??= byKey['$classNo|$d|$subject|$source'];
        }
      }
      // HSC <-> Admission alias: প্রশ্ন অন্য class-এ তোলা থাকলেও
      // এই class-এর সারিতে একই সংখ্যা দেখাবে। used-এ alias key
      // রাখায় নিচের extra-row loop একই সারি আবার যোগ করবে না;
      // সর্বমোট (publishedTotal) database-এর সারি একবারই গোনে।
      for (final int aliasClass in visibleClassNos(classNo)) {
        if (aliasClass == classNo) continue;
        final String aliasKey = '$aliasClass|$division|$subject|$source';
        used.add(aliasKey);
        row ??= byKey[aliasKey];
        if (shared != null) {
          for (final String d in shared) {
            used.add('$aliasClass|$d|$subject|$source');
            row ??= byKey['$aliasClass|$d|$subject|$source'];
          }
        }
      }
      return row ??
          DashboardRow(
            classNo: classNo,
            division: division,
            subject: subject,
            source: source,
          );
    }

    final List<String> divisionList =
        classNo <= 8 ? const <String>[''] : divisions;
    final List<Widget> children = <Widget>[];
    void addGroup(String division, List<DashboardRow> rows) {
      if (classNo > 8) {
        children.add(Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 4),
          child: Text(divisionLabel(division),
              style: TextStyle(fontWeight: FontWeight.w900, color: kPrimary)),
        ));
      }
      children.addAll(rows.map(_dashRow));
    }

    // বিষয়ভিত্তিক আসল মোট (সব উৎস মিলিয়ে) সবার ওপরে —
    // যেমন ক্লাস ১ বাংলা মোট ৩৮ (টেক্সটবুক ০ + এক্সট্রা ৩৮ হলেও
    // মোটটা স্পষ্ট সবুজে দেখা যাবে, 'নেই' মনে হবে না)।
    {
      final Map<String, int> subjectTotals = <String, int>{};
      // ef: deterministic alias — মূল class-এ থাকা বিষয়
      // alias থেকে আবার নয় (double count), মূলটায় না
      // থাকা বিষয় alias থেকে আসবেই (order-নির্ভর নয়)।
      final Set<String> mainSubjects = <String>{
        for (final DashboardRow r in byKey.values)
          if (r.classNo == classNo) r.subject,
      };
      for (final DashboardRow r in byKey.values) {
        if (!classVisibleIn(r.classNo, classNo)) continue;
        if (r.classNo != classNo && mainSubjects.contains(r.subject)) {
          continue;
        }
        subjectTotals[r.subject] = (subjectTotals[r.subject] ?? 0) + r.total;
      }
      final List<String> subs = subjectTotals.keys.toList()..sort();
      if (subs.isNotEmpty) {
        children.add(Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
          child: Text(
            tr('বিষয়ভিত্তিক মোট (সব উৎস মিলিয়ে)',
                'Subject totals (all sources)'),
            style: TextStyle(fontWeight: FontWeight.w900, color: kPrimary),
          ),
        ));
        for (final String sub in subs) {
          final int total = subjectTotals[sub] ?? 0;
          children.add(Container(
            decoration: BoxDecoration(
              color: total > 0
                  ? Colors.green.withValues(alpha: kDarkMode ? 0.22 : 0.13)
                  : (kDarkMode ? Colors.transparent : Colors.white),
              borderRadius: BorderRadius.circular(8),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            margin: const EdgeInsets.only(bottom: 3),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    '${subjectLabel(sub)} · ${tr('মোট', 'Total')}',
                    style: TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w800, color: kInk),
                  ),
                ),
                _numCell(total, bold: true),
              ],
            ),
          ));
        }
      }
    }

    for (final String division in divisionList) {
      final List<DashboardRow> rows = <DashboardRow>[];
      for (final String subject in subjectsFor(classNo, division)) {
        for (final String source in sourcesForSubject(classNo, subject)) {
          // HSC বাংলা ২য় পত্র ও English 2nd Paper-এ টেক্সটবুক প্রশ্ন
          // দেওয়া হবে না — খালি "এখনো আপলোড হয়নি" টেক্সটবুক সারি
          // দেখাবে না। database-এ আসল টেক্সটবুক প্রশ্ন থাকলে নিচের
          // অতিরিক্ত-সারি loop তা আসল সংখ্যাসহ দেখাবে; কিছুই মুছা হয় না।
          if (classNo == 11 &&
              source == 'textbook' &&
              (subject == 'বাংলা ২য় পত্র' || subject == 'English 2nd Paper')) {
            continue;
          }
          // লেখক-বইয়ের আলাদা সারি নয়: সংখ্যা textbook সারিতেই
          // মিশে গেছে (rowFor), তাই এখানে বাদ।
          if (source == 'akkharpatra' || source == 'mahbub') {
            continue;
          }
          // ক্লাস ১-৮-এ School/College সারি নয়; English 1st
          // (SSC/HSC/Admission)-এ Textbook সারি নয় — blank
          // "Not uploaded yet" সারিও নয় (akter, ২০২৬-১২-২৫)।
          if (dashboardSourceHidden(classNo, subject, source)) {
            continue;
          }
          rows.add(rowFor(division, subject, source));
        }
      }
      // এই বিভাগে database-এর অতিরিক্ত বিষয়/উৎস।
      for (final DashboardRow r in _dash ?? <DashboardRow>[]) {
        // ef: canonical key (byKey/used-এর মতোই) — duplicate
        // extra row নয়; merged row-ই আসবে।
        final String div = r.classNo <= 8 ? '' : r.division;
        final String key =
            '${r.classNo}|$div|${canonicalSubject(r.subject)}|${r.source}';
        if (classVisibleIn(r.classNo, classNo) &&
            div == division &&
            !dashboardSourceHidden(
                classNo, canonicalSubject(r.subject), r.source) &&
            !used.contains(key)) {
          used.add(key);
          rows.add(byKey[key] ?? r);
        }
      }
      addGroup(division, rows);
    }
    // তালিকার বাইরের বিভাগ (database-এ থাকলে) শেষে।
    final Map<String, List<DashboardRow>> extraDivisions =
        <String, List<DashboardRow>>{};
    for (final DashboardRow r in _dash ?? <DashboardRow>[]) {
      final String div = r.classNo <= 8 ? '' : r.division;
      final String key =
          '${r.classNo}|$div|${canonicalSubject(r.subject)}|${r.source}';
      if (classVisibleIn(r.classNo, classNo) &&
          !dashboardSourceHidden(
              classNo, canonicalSubject(r.subject), r.source) &&
          !used.contains(key)) {
        used.add(key);
        extraDivisions
            .putIfAbsent(div, () => <DashboardRow>[])
            .add(byKey[key] ?? r);
      }
    }
    extraDivisions.forEach(addGroup);
    return children;
  }

  String _fmtBytes(num? b) {
    if (b == null || !b.isFinite || b < 0) return '—';
    final double v = b.toDouble();
    if (v >= 1024 * 1024 * 1024) {
      return _bnDigits('${(v / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB');
    }
    if (v >= 1024 * 1024) {
      return _bnDigits('${(v / (1024 * 1024)).toStringAsFixed(1)} MB');
    }
    if (v >= 1024) return _bnDigits('${(v / 1024).toStringAsFixed(1)} KB');
    return _bnDigits('${v.toInt()} B');
  }

  /// ez: দুই database-এর হিসাব এক কার্ডে পাশাপাশি — tab
  /// যেটাই থাকুক ওপরেই দেখাবে। Cache থাকলে সঙ্গে সঙ্গে,
  /// না থাকলে skeleton (ফাঁকা নয়); প্রতিটির error আলাদা।
  Widget _statsCard() {
    Widget half({
      required String title,
      required IconData icon,
      required ManagementDbStats? stats,
      required bool loading,
      required String? error,
      required bool isFirestore,
    }) {
      Widget row(String label, String value, {bool bold = false}) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 2.5),
          child: Row(children: <Widget>[
            Expanded(
              child: Text(label,
                  style: TextStyle(
                      fontSize: 13,
                      color: bold ? kInk : kMuted,
                      fontWeight: bold ? FontWeight.w900 : FontWeight.w600)),
            ),
            Text(value,
                style: TextStyle(
                    fontSize: bold ? 16 : 14.5,
                    fontWeight: FontWeight.w900)),
          ]),
        );
      }

      Widget skeletonRow() => Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(children: <Widget>[
              Expanded(
                child: Container(
                  height: 12,
                  decoration: BoxDecoration(
                    color: kSoft,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
              const SizedBox(width: 40),
              Container(
                width: 56,
                height: 12,
                decoration: BoxDecoration(
                  color: kSoft,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ]),
          );

      Widget storageBar(ManagementDbStats st) {
        final num? used = st.usedBytes;
        if (used == null) {
          return Text(
            st.storageSetupMissing
                ? tr(
                    'জায়গা দেখতে একবার supabase/hidden_filter_storage_setup.sql Supabase SQL Editor-এ Run করো।',
                    'Run supabase/hidden_filter_storage_setup.sql once in the Supabase SQL Editor to see storage.')
                : tr('জায়গার হিসাব এখন পাওয়া যায়নি।',
                    'Storage size is not available right now.'),
            style: TextStyle(fontSize: 12, color: kAmber, height: 1.4),
          );
        }
        final double pctRaw = (used / st.limitBytes).toDouble();
        final double pct = pctRaw.isFinite ? pctRaw.clamp(0, 1).toDouble() : 0;
        final num free = st.limitBytes - used;
        final String approx = st.estimated ? '~' : '';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              '${tr('জায়গা', 'Storage')}: $approx${_fmtBytes(used)} / '
              '${_fmtBytes(st.limitBytes)} '
              '($approx${_bnDigits((pctRaw * 100).toStringAsFixed(1))}%)',
              style:
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: pct,
                minHeight: 9,
                color: pctRaw > 0.9
                    ? kBad
                    : pctRaw > 0.75
                        ? kAmber
                        : kPrimary,
                backgroundColor: kSoft,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              free > 0
                  ? tr('বাকি আছে $approx${_fmtBytes(free)}',
                      '$approx${_fmtBytes(free)} remaining')
                  : tr('⚠ সীমা পার হয়ে গেছে (${_fmtBytes(-free)} বেশি)',
                      '⚠ Over the limit (${_fmtBytes(-free)} over)'),
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: free > 0 ? kMuted : kBad),
            ),
          ],
        );
      }

      final ManagementDbStats? st = stats;
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          border: Border.all(color: kBorder),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(children: <Widget>[
              Icon(icon, color: kPrimary, size: 21),
              const SizedBox(width: 7),
              Expanded(
                child: Text(title,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w900)),
              ),
              if (loading)
                const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(strokeWidth: 2)),
            ]),
            const SizedBox(height: 8),
            if (st == null && loading) ...<Widget>[
              for (int i = 0; i < 5; i++) skeletonRow(),
              const SizedBox(height: 8),
              const LinearProgressIndicator(minHeight: 9),
              const SizedBox(height: 6),
              Text(tr('হিসাব আসছে…', 'Loading counts…'),
                  style: TextStyle(fontSize: 12, color: kMuted)),
            ] else if (st == null) ...<Widget>[
              Text(error ?? tr('হিসাব পাওয়া যায়নি।', 'Counts unavailable.'),
                  style: TextStyle(fontSize: 12.5, color: kBad, height: 1.4)),
              TextButton.icon(
                onPressed: () => _loadStats(forceSample: true),
                icon: const Icon(Icons.refresh, size: 17),
                label: Text(tr('আবার চেষ্টা করো', 'Retry')),
              ),
            ] else ...<Widget>[
              row(tr('মোট প্রশ্ন', 'Total questions'), numStr(st.total),
                  bold: true),
              row(tr('প্রকাশিত', 'Published'), numStr(st.published)),
              row(tr('খসড়া', 'Draft'), numStr(st.draft)),
              row(tr('লুকানো', 'Hidden'), numStr(st.hidden)),
              row(
                tr('মোট User', 'Total users'),
                st.users == null ? '—' : numStr(st.users!),
              ),
              if (isFirestore && st.translations != null)
                row(tr('অনুবাদ (translations)', 'Translations'),
                    numStr(st.translations!)),
              const SizedBox(height: 8),
              storageBar(st),
              if (!isFirestore && st.questionsBytes != null) ...<Widget>[
                const SizedBox(height: 5),
                Text(
                  tr('শুধু questions table: ${_fmtBytes(st.questionsBytes)}'
                      '${st.fileUsedBytes == null ? '' : ' · File storage: ${_fmtBytes(st.fileUsedBytes)} / ${_fmtBytes(ManagementStatsService.supabaseFileLimitBytes)}'}',
                      'Questions table only: ${_fmtBytes(st.questionsBytes)}'
                      '${st.fileUsedBytes == null ? '' : ' · File storage: ${_fmtBytes(st.fileUsedBytes)} / ${_fmtBytes(ManagementStatsService.supabaseFileLimitBytes)}'}'),
                  style: TextStyle(fontSize: 11.5, color: kMuted, height: 1.4),
                ),
              ],
              const SizedBox(height: 6),
              Text(
                isFirestore
                    ? tr(
                        'User Supabase-এই থাকে, Firestore-এ user নেই। জায়গা আনুমানিক'
                            '${st.sampleDocs > 0 ? ' (${numStr(st.sampleDocs)}টি নমুনা থেকে)' : ''}'
                            ' — আসলটা Firebase Console-এ। সীমা Spark Free 1 GiB।'
                            '${st.unmarked > 0 ? ' চিহ্ন-ছাড়া ${numStr(st.unmarked)}টি প্রকাশিত ধরা।' : ''}'
                            '${st.countsMismatch ? ' ⚠ আলাদা হিসাবের যোগফল মোটের সঙ্গে মেলেনি (হিসাব চলাকালে data বদলেছে?) — refresh করে দেখো।' : ''}',
                        'Users stay in Supabase; Firestore has no users. Storage is an estimate'
                            '${st.sampleDocs > 0 ? ' (from ${numStr(st.sampleDocs)} sampled documents)' : ''}'
                            ' — the real figure is in the Firebase Console. Limit: Spark Free 1 GiB.'
                            '${st.unmarked > 0 ? ' ${numStr(st.unmarked)} unmarked counted as published.' : ''}'
                            '${st.countsMismatch ? ' ⚠ Separate counts do not add up to the total (data changed while counting?) — refresh to check.' : ''}')
                    : tr(
                        'সীমা Supabase Free ধরে (database 500 MB)। ব্যবহৃত জায়গাটা আসল (RPC)।',
                        'Limit assumes Supabase Free (database 500 MB). Used space is real (RPC).'),
                style: TextStyle(fontSize: 11.5, color: kMuted, height: 1.4),
              ),
              if (error != null) ...<Widget>[
                const SizedBox(height: 5),
                Text(
                  tr('নতুন হিসাব আসেনি — আগেরটাই দেখাচ্ছে। $error',
                      'Refresh failed — showing the last counts. $error'),
                  style: TextStyle(fontSize: 11.5, color: kAmber, height: 1.4),
                ),
              ] else if (st.fetchedAt.millisecondsSinceEpoch > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(
                    tr(
                        'হিসাব: ${numStr(st.fetchedAt.day)}/${numStr(st.fetchedAt.month)}/${numStr(st.fetchedAt.year)} ${_bnDigits(st.fetchedAt.hour.toString().padLeft(2, '0'))}:${_bnDigits(st.fetchedAt.minute.toString().padLeft(2, '0'))}',
                        'Updated ${st.fetchedAt.day}/${st.fetchedAt.month}/${st.fetchedAt.year} ${st.fetchedAt.hour.toString().padLeft(2, '0')}:${st.fetchedAt.minute.toString().padLeft(2, '0')}'),
                    style: TextStyle(fontSize: 11.5, color: kMuted),
                  ),
                ),
            ],
          ],
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(children: <Widget>[
              Icon(Icons.bar_chart_outlined, color: kPrimary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(tr('দুই database-এর হিসাব', 'Both databases'),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w900)),
              ),
              IconButton(
                tooltip: tr('আবার লোড করো', 'Reload'),
                icon: const Icon(Icons.refresh),
                onPressed: () => _loadStats(forceSample: true),
              ),
            ]),
            const SizedBox(height: 6),
            LayoutBuilder(
              builder: (BuildContext context, BoxConstraints c) {
                final Widget fs = half(
                  title: 'Firestore',
                  icon: Icons.cloud_outlined,
                  stats: _fsStats,
                  loading: _fsStatsLoading,
                  error: _fsStatsError,
                  isFirestore: true,
                );
                final Widget sb = half(
                  title: 'Supabase',
                  icon: Icons.storage_outlined,
                  stats: _supaStats,
                  loading: _supaStatsLoading,
                  error: _supaStatsError,
                  isFirestore: false,
                );
                if (c.maxWidth >= 640) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(child: fs),
                      const SizedBox(width: 12),
                      Expanded(child: sb),
                    ],
                  );
                }
                return Column(children: <Widget>[
                  fs,
                  const SizedBox(height: 12),
                  sb,
                ]);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _dashboardCard() {
    final List<DashboardRow> dash = _dash ?? <DashboardRow>[];
    // eo slow: দুই fold + প্রতি class-এ where/fold/where নয়,
    // এক pass-এ সব হিসাব।
    int publishedTotal = 0;
    int hiddenTotal = 0;
    final Map<int, (int, int)> classTotals = <int, (int, int)>{};
    for (final DashboardRow r in dash) {
      publishedTotal += r.total;
      hiddenTotal += r.hidden;
      for (final int c in classOptions) {
        if (!classVisibleIn(r.classNo, c)) continue;
        final (int t, int u) = classTotals[c] ?? (0, 0);
        classTotals[c] = (t + r.total, u + (r.total > 0 ? 1 : 0));
      }
    }
    Widget headerCell(String text) => SizedBox(
          width: 42,
          child: Text(text,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 11, fontWeight: FontWeight.w900, color: kMuted)),
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.table_chart_outlined, color: kPrimary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tr('কোন ক্লাস/বিষয়ে কত প্রশ্ন উঠেছে',
                        'Uploaded questions by class/subject'),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  tooltip: tr('আবার লোড করো', 'Reload'),
                  icon: _dashLoading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.refresh),
                  onPressed: _dashLoading ? null : _load,
                ),
              ],
            ),
            if (_dash != null)
              Text(
                tr(
                    'সর্বমোট প্রকাশিত প্রশ্ন: ${numStr(publishedTotal)}টি'
                        '${hiddenTotal > 0 ? ' · লুকানো ${numStr(hiddenTotal)}টি' : ''}',
                    'Total published questions: ${numStr(publishedTotal)}'
                        '${hiddenTotal > 0 ? ' · ${numStr(hiddenTotal)} hidden' : ''}'),
                style: TextStyle(color: kMuted, height: 1.4),
              ),
            const SizedBox(height: 4),
            Row(
              children: <Widget>[
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(width: 6),
                Text(tr('প্রশ্ন উঠেছে', 'Uploaded'),
                    style: TextStyle(fontSize: 11.5, color: kMuted)),
                const SizedBox(width: 14),
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: kDarkMode ? Colors.transparent : Colors.white,
                    border: Border.all(color: kBorder),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(width: 6),
                Text(tr('এখনো আপলোড হয়নি', 'Not uploaded yet'),
                    style: TextStyle(fontSize: 11.5, color: kMuted)),
              ],
            ),
            if (_dashError != null) ...<Widget>[
              const SizedBox(height: 10),
              Text(_dashError!,
                  style: TextStyle(color: _dash != null ? kMuted : kBad)),
              TextButton.icon(
                onPressed: _dashLoading ? null : _loadDashboard,
                icon: const Icon(Icons.refresh),
                label: Text(tr('আবার চেষ্টা করো', 'Retry')),
              ),
            ],
            if (_dash == null && _dashLoading) ...<Widget>[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
              const SizedBox(height: 6),
              Text(
                  tr('Database থেকে সংখ্যা আসছে…',
                      'Loading counts from the database…'),
                  style: TextStyle(color: kMuted)),
            ],
            if (_dash != null)
              for (final int classNo in classOptions)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(bottom: 8),
                  initiallyExpanded: false,
                  // ff: children lazy — collapsed class-এর সব
                  // row প্রথম build-এ তৈরি নয়।
                  onExpansionChanged: (bool open) => setState(() {
                    if (open) {
                      _dashExpanded.add(classNo);
                    } else {
                      _dashExpanded.remove(classNo);
                    }
                  }),
                  title: Text(classLabel(classNo),
                      style: const TextStyle(fontWeight: FontWeight.w900)),
                  subtitle: Text(
                    () {
                      final (int total, int uploadedRows) =
                          classTotals[classNo] ?? (0, 0);
                      return tr(
                          'মোট ${numStr(total)}টি প্রশ্ন · ${numStr(uploadedRows)}টি সারিতে প্রশ্ন উঠেছে',
                          '${numStr(total)} questions · ${numStr(uploadedRows)} rows uploaded');
                    }(),
                    style: TextStyle(fontSize: 11.5, color: kMuted),
                  ),
                  children: !_dashExpanded.contains(classNo)
                      ? const <Widget>[]
                      : <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: Text(tr('বিষয় · উৎস', 'Subject · Source'),
                                style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w900,
                                    color: kMuted)),
                          ),
                        ),
                        headerCell('MCQ'),
                        headerCell(tr('সৃজনশীল', 'CQ')),
                        headerCell(tr('সংক্ষিপ্ত', 'Short')),
                        headerCell(tr('মোট', 'Total')),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ..._dashClassChildren(classNo),
                  ],
                ),
          ],
        ),
      ),
    );
  }

  /// ওপরের Firestore | Supabase tab বার।
  Widget _backendTabBar() {
    Widget tab(int index, String label, IconData icon) {
      final bool on = _backendTab == index;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            if (_backendTab != index) {
              setState(() => _backendTab = index);
            }
          },
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: on ? kPrimary : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(icon, size: 19, color: on ? kOnPrimary : kMuted),
                const SizedBox(width: 7),
                Text(label,
                    style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w900,
                        color: on ? kOnPrimary : kMuted)),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: kSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kBorder),
      ),
      child: Row(children: <Widget>[
        tab(0, 'Firestore', Icons.cloud_outlined),
        tab(1, 'Supabase', Icons.storage_outlined),
      ]),
    );
  }


  /// fe: pack migration অগ্রগতি — মোট/গেছে/বাকি/আজ, status,
  /// শেষ run, error কারণ। Live update (ValueNotifier)।
  Widget _packMigrationProgressCard() {
    return ValueListenableBuilder<PackMigrationProgress?>(
      valueListenable: PackMigration.progress,
      builder: (BuildContext context, PackMigrationProgress? v, Widget? _) {
        final bool running = PackMigration.isRunning || v?.status == 'running';
        final String status = running
            ? 'running'
            : (v?.status ?? 'never');
        final (String label, Color color, IconData icon) = switch (status) {
          'running' => (tr('চলছে…', 'Running…'), kAmber, Icons.sync),
          'done' => (tr('শেষ ✓ সব গেছে', 'Done ✓ all migrated'), kGood,
              Icons.cloud_done_outlined),
          'error' => (tr('থেমেছে — error', 'Stopped — error'), kBad,
              Icons.error_outline),
          'remaining' => (tr('বাকি আছে, আবার চলবে', 'Remaining, will resume'),
              kAmber, Icons.schedule),
          _ => (tr('এখনো শুরু হয়নি', 'Not started yet'), kMuted,
              Icons.cloud_upload_outlined),
        };
        Widget cell(String title, String value) => Expanded(
              child: Column(
                children: <Widget>[
                  Text(value,
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 2),
                  Text(title,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11, color: kMuted)),
                ],
              ),
            );
        String lastRun = tr('শেষ run: এখনো হয়নি', 'Last run: never');
        final DateTime? at = v?.lastRunAt;
        if (at != null) {
          final Duration d = DateTime.now().difference(at);
          final String rel = d.inMinutes < 1
              ? tr('এইমাত্র', 'just now')
              : d.inMinutes < 60
                  ? tr('${numStr(d.inMinutes)} মিনিট আগে',
                      '${d.inMinutes} min ago')
                  : d.inHours < 24
                      ? tr('${numStr(d.inHours)} ঘণ্টা আগে',
                          '${d.inHours} hours ago')
                      : tr('${numStr(d.inDays)} দিন আগে',
                          '${d.inDays} days ago');
          lastRun = tr(
              'শেষ run: $rel (${numStr(at.day)}/${numStr(at.month)}/${numStr(at.year)})',
              'Last run: $rel (${at.day}/${at.month}/${at.year})');
        }
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(icon, color: color, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                          tr('Pack migration — Supabase file storage → Firestore',
                              'Pack migration — Supabase file storage → Firestore'),
                          style: const TextStyle(
                              fontSize: 14.5, fontWeight: FontWeight.w900)),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(label,
                          style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                              color: color)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: (v == null || v.totalFiles == 0)
                        ? (running ? null : 0)
                        : v.fraction,
                    minHeight: 10,
                    color: color,
                    backgroundColor: kSoft,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    cell(tr('মোট pack', 'Total packs'),
                        v == null || v.totalFiles == 0
                            ? '—'
                            : numStr(v.totalFiles)),
                    cell(tr('গেছে', 'Migrated'),
                        numStr(v?.doneFiles ?? 0)),
                    cell(tr('বাকি', 'Remaining'),
                        v == null || v.totalFiles == 0
                            ? '—'
                            : numStr(v.remainingFiles)),
                    cell(tr('আজ গেছে', 'Today'),
                        numStr(v?.todayFiles ?? 0)),
                  ],
                ),
                const SizedBox(height: 10),
                Text(lastRun,
                    style: TextStyle(fontSize: 12, color: kMuted)),
                if (v != null && v.message.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6),
                  Text(v.message,
                      style: TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: status == 'error' ? kBad : kAmber)),
                ],
              ],
            ),
          ),
        );
      },
    );
  }


  /// fp: প্রশ্ন copy — Supabase ~400MB রেখে উপরের ~35MB
  /// (HSC উচ্চতর গণিত ১ম+২য়, রসায়ন ২য়) Firestore-এ copy+
  /// verify। Source মোছা হয় না। Switch চালু থাকলে এই
  /// tab-এ এলেই আজকের quota পর্যন্ত নিজে চলে (resumable)।
  Widget _questionCopyCard() {
    QuestionCopyMigration runner() => QuestionCopyMigration(
          fetchPage: (QuestionCopyScope scope, int offset, int limit) =>
              AuthController.instance.authorQuestionsFiltered(
            classNo: scope.classNo,
            subject: scope.subject,
            offset: offset,
            limit: limit,
          ),
        );
    return ValueListenableBuilder<QuestionCopyProgress?>(
      valueListenable: QuestionCopyMigration.progress,
      builder: (BuildContext context, QuestionCopyProgress? v, Widget? _) {
        final bool running =
            QuestionCopyMigration.isRunning || v?.status == 'running';
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(Icons.copy_all_outlined, color: kPrimary, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                          tr('প্রশ্ন copy — Supabase → Firestore (~35MB পরীক্ষামূলক)',
                              'Question copy — Supabase → Firestore (~35MB trial)'),
                          style: const TextStyle(
                              fontSize: 14.5, fontWeight: FontWeight.w900)),
                    ),
                    Switch(
                      value: v?.enabled ?? false,
                      onChanged: (bool on) async {
                        await QuestionCopyMigration.setEnabled(on);
                        if (on && !QuestionCopyMigration.isRunning) {
                          unawaited(runner().runDailyBatch());
                        }
                      },
                    ),
                  ],
                ),
                Text(
                  tr('HSC উচ্চতর গণিত ১ম+২য় ও রসায়ন ২য় (আনুমানিক ${numStr(kQuestionCopyEstimatedTotal)}টি)। শুধু copy+verify — Supabase source মোছা হবে না, সিদ্ধান্ত পরে। প্রতিদিন Firestore quota-র মধ্যে resumable।',
                      'HSC Higher Math 1st+2nd and Chemistry 2nd (~$kQuestionCopyEstimatedTotal). Copy+verify only — Supabase source is never deleted here. Resumable within daily Firestore quota.'),
                  style: TextStyle(fontSize: 12.5, height: 1.4, color: kMuted),
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: running && (v?.copied ?? 0) == 0
                        ? null
                        : (v?.fraction ?? 0),
                    minHeight: 10,
                    color: kPrimary,
                    backgroundColor: kSoft,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  tr('copy হয়েছে ${numStr(v?.copied ?? 0)} · verify ${numStr(v?.verified ?? 0)} · বাদ ${numStr(v?.skipped ?? 0)} · আজকের write ${numStr(v?.todayWrites ?? 0)}/$kSharedDailyWriteCap',
                      'copied ${v?.copied ?? 0} · verified ${v?.verified ?? 0} · skipped ${v?.skipped ?? 0} · today writes ${v?.todayWrites ?? 0}/$kSharedDailyWriteCap'),
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                if (v != null && v.message.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6),
                  Text(v.message,
                      style: TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: v.status == 'error' ? kBad : kAmber)),
                ],
                const SizedBox(height: 10),
                // ft root fix: theme-এর minimumSize
                // Size.fromHeight(50) মানে width infinite —
                // Row-তে বসালে button overflow করে card-এর
                // বামে অদ্ভুত আয়তাকার আকৃতি আঁকত আর switch-এর
                // tap আটকে enable হতো না। Expanded + সীমিত
                // minimumSize দিয়ে দুটোই ঠিক।
                Row(
                  children: <Widget>[
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 50)),
                        onPressed: running
                            ? null
                            : () => unawaited(runner().runDailyBatch()),
                        icon: const Icon(Icons.play_arrow, size: 18),
                        label: Text(tr('এখন চালাও', 'Run now')),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 50)),
                        onPressed: running
                            ? () => QuestionCopyMigration.requestStop()
                            : null,
                        icon: const Icon(Icons.stop_circle_outlined,
                            size: 18),
                        label: Text(tr('থামাও', 'Stop')),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }


  /// ft (akter): click করলে class by class (1→5→…→SSC→HSC→
  /// Admission) যেসব প্রশ্নের translation database-এ নেই,
  /// online translate হয়ে Firestore translations-এ store
  /// হবে। Stored থাকলে online ডাকা হয় না। বাংলা/English
  /// subject বাদ। থামানো যায়, আবার চালালে stored গুলো
  /// পেরিয়ে যেখানে ছিল সেখান থেকে এগোয়।
  Future<void> _runTranslationFill() async {
    if (_trFillRunning) return;
    setState(() {
      _trFillRunning = true;
      _trFillStop = false;
      _trFillStatus = tr('শুরু হচ্ছে…', 'Starting…');
    });
    int checked = 0, newly = 0, already = 0, failed = 0;
    try {
      for (final int classNo in <int>[1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 13]) {
        int offset = 0;
        while (!_trFillStop) {
          final List<Map<String, dynamic>> rows =
              await AuthController.instance.authorQuestionsFiltered(
                  classNo: classNo, offset: offset, limit: 100);
          if (rows.isEmpty) break;
          for (final Map<String, dynamic> row in rows) {
            if (_trFillStop) break;
            final Question q =
                AuthController.instance.questionFromRowPublic(row);
            if (!TranslationService.canTranslate(q)) continue;
            checked++;
            try {
              final bool isNew =
                  await TranslationService.instance.ensureStored(q);
              if (isNew) {
                newly++;
              } else {
                already++;
              }
            } catch (_) {
              failed++;
            }
            if (mounted && checked % 5 == 0) {
              setState(() => _trFillStatus = tr(
                  'Class $classNo চলছে — দেখা ${numStr(checked)} · নতুন store ${numStr(newly)} · আগেই ছিল ${numStr(already)} · ব্যর্থ ${numStr(failed)}',
                  'Class $classNo — checked $checked · newly stored $newly · already $already · failed $failed'));
            }
          }
          offset += rows.length;
          if (rows.length < 100) break;
        }
        if (_trFillStop) break;
      }
      if (mounted) {
        setState(() => _trFillStatus = _trFillStop
            ? tr('থামানো হয়েছে — দেখা ${numStr(checked)} · নতুন store ${numStr(newly)} · আগেই ছিল ${numStr(already)} · ব্যর্থ ${numStr(failed)}। আবার চালালে এগিয়ে যাবে।',
                'Stopped — checked $checked · newly stored $newly · already $already · failed $failed. Run again to continue.')
            : tr('শেষ ✓ — দেখা ${numStr(checked)} · নতুন store ${numStr(newly)} · আগেই ছিল ${numStr(already)} · ব্যর্থ ${numStr(failed)}',
                'Done ✓ — checked $checked · newly stored $newly · already $already · failed $failed'));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _trFillStatus = tr(
            'আটকে গেছে: ${_friendlyAuthorError(e)} — আবার চালালে এগিয়ে যাবে।',
            'Stopped: ${_friendlyAuthorError(e)} — run again to continue.'));
      }
    } finally {
      if (mounted) setState(() => _trFillRunning = false);
    }
  }

  Widget _translationFillCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.translate, color: kPrimary, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                      tr('Translation fill — class by class database-এ store',
                          'Translation fill — store class by class'),
                      style: const TextStyle(
                          fontSize: 14.5, fontWeight: FontWeight.w900)),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              tr('Click করলে Class 1 থেকে ধারাবাহিক যেসব প্রশ্নের translation database-এ নেই, online translate হয়ে store হবে। Stored থাকলে online ডাকা হবে না। বাংলা/English subject বাদ।',
                  'Tap to go class by class from Class 1: questions without a stored translation are translated online and stored. Stored ones are skipped. Bangla/English subjects excluded.'),
              style: TextStyle(fontSize: 12.5, height: 1.4, color: kMuted),
            ),
            if (_trFillStatus.isNotEmpty) ...<Widget>[
              const SizedBox(height: 8),
              Text(_trFillStatus,
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w700)),
            ],
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 50)),
                    onPressed: _trFillRunning
                        ? null
                        : () => unawaited(_runTranslationFill()),
                    icon: const Icon(Icons.play_arrow, size: 18),
                    label: Text(tr('শুরু করো', 'Start')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 50)),
                    onPressed: _trFillRunning
                        ? () => setState(() => _trFillStop = true)
                        : null,
                    icon:
                        const Icon(Icons.stop_circle_outlined, size: 18),
                    label: Text(tr('থামাও', 'Stop')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Firestore tab: প্রশ্ন import JSON + translation। File storage
  /// এখানে নেই — ওটা শুধু Supabase tab-এ।
  List<Widget> _firestoreTabChildren(
    int cols,
    bool wide,
    Widget Function(IconData, String, String, Color, Future<void> Function(),
            {bool reloadAfter})
        action,
    Future<void> Function(Widget) push,
  ) {
    final bool configured = FirestoreService.isConfigured;
    return <Widget>[
      Card(
        child: ListTile(
          leading: Icon(
              configured ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
              color: configured ? kGood : kAmber),
          title: Text(tr(
              'Firestore: $kFirestoreProjectId / $kFirestoreDatabaseId',
              'Firestore: $kFirestoreProjectId / $kFirestoreDatabaseId')),
          subtitle: Text(
            configured
                ? tr(
                    'প্রশ্ন যাবে "$kFirestoreQuestionsCollection" collection-এ, '
                        'translation "$kFirestoreTranslationsCollection"-এ।',
                    'Questions go to the "$kFirestoreQuestionsCollection" '
                        'collection, translations to '
                        '"$kFirestoreTranslationsCollection".')
                : tr(FirestoreService.missingApiKeyBn,
                    FirestoreService.missingApiKeyEn),
            style: TextStyle(height: 1.4, color: configured ? kMuted : kBad),
          ),
        ),
      ),
      const SizedBox(height: 12),
      _packMigrationProgressCard(),
      const SizedBox(height: 12),
      _questionCopyCard(),
      const SizedBox(height: 12),
      _translationFillCard(),
      const SizedBox(height: 12),
      GridView.count(
        crossAxisCount: cols,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: wide ? 1.35 : 0.98,
        children: <Widget>[
          action(
              Icons.file_upload,
              tr('প্রশ্ন import (JSON)', 'Import questions (JSON)'),
              tr('Firestore "$kFirestoreQuestionsCollection"-এ',
                  'To Firestore "$kFirestoreQuestionsCollection"'),
              kPrimary,
              () =>
                  push(const AuthorFirestoreImportScreen(translations: false))),
          action(
              Icons.translate,
              tr('অনুবাদ', 'Translation'),
              tr('Firestore "$kFirestoreTranslationsCollection" — import / দেখো',
                  'Firestore "$kFirestoreTranslationsCollection" — import / view'),
              kSky,
              () =>
                  push(const AuthorFirestoreImportScreen(translations: true))),
          action(
              Icons.swap_horiz,
              tr('ডাটাবেস সরানো', 'Database move'),
              tr('Firestore ⇄ Supabase — class/subject বেছে batch-এ',
                  'Firestore ⇄ Supabase — by class/subject, in batches'),
              modeColor(const Color(0xFF9A5B72), const Color(0xFFE8B7C8)),
              () => push(const AuthorDatabaseMoveScreen(toFirestore: false))),
          action(
              Icons.cloud_upload_outlined,
              tr('Pack migration (auto চলছে)', 'Pack migration (auto)'),
              tr('Author login-এ background-এ নিজে চলে, প্রতিদিন quota-র মধ্যে; চাইলে এখনই manual চালাও',
                  'Runs automatically in background on author login, daily within quota; tap to run now'),
              kAmber, () async {
            String msg;
            try {
              final PackMigrationResult r = await PackMigration(
                      supabaseUrl: kSupabaseUrl, anonKey: kSupabaseAnonKey)
                  .runDailyBatch();
              msg = r.remainingFiles < 0
                  ? tr('Migration ইতিমধ্যে background-এ চলছে',
                      'Migration already running in background')
                  : r.allDone
                  ? tr('সব pack Firestore-এ গেছে ✓ (${numStr(r.totalFiles)}টি file)',
                      'All packs migrated ✓ (${r.totalFiles} files)')
                  : tr('আজ ${numStr(r.migratedFiles)}টি file গেছে, বাকি ${numStr(r.remainingFiles)}/${numStr(r.totalFiles)}। ${r.stoppedReason}',
                      'Today ${r.migratedFiles} files, remaining ${r.remainingFiles}/${r.totalFiles}. ${r.stoppedReason}');
            } catch (e) {
              msg = _friendlyAuthorError(e);
            }
            if (mounted) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(msg)));
            }
          }),
          action(
              Icons.wifi_tethering,
              tr('সংযোগ পরীক্ষা', 'Test connection'),
              tr('Firestore-এ পড়া যায় কিনা দেখো',
                  'Check Firestore can be read'),
              kAmber, () async {
            String msg;
            try {
              final int n = await FirestoreService().testConnection();
              msg = tr(
                  'Firestore সংযোগ ঠিক আছে ✓ (পরীক্ষায় ${numStr(n)}টি document পাওয়া গেছে)',
                  'Firestore connection OK ✓ ($n document(s) in the test)');
            } catch (e) {
              msg = _friendlyAuthorError(e);
            }
            if (mounted) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(msg)));
            }
          }, reloadAfter: false),
        ],
      ),
      const SizedBox(height: 12),
      Card(
        child: ListTile(
          leading: const Icon(Icons.info_outline),
          title: Text(tr('File storage শুধু Supabase tab-এ',
              'File storage is only in the Supabase tab')),
          subtitle: Text(
            tr(
                'সূত্র / Passage / file storage আপলোড Supabase tab থেকে হবে। '
                    'Firestore tab-এ শুধু প্রশ্ন import আর translation।',
                'Formula / passage / file-storage upload stays in the '
                    'Supabase tab. The Firestore tab has question import and '
                    'translation only.'),
            style: TextStyle(height: 1.4, color: kMuted),
          ),
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    // fv: screen নিজেই gate — guest/user/User mode কখনো নয়।
    if (!AuthController.instance.isAuthor) {
      return Scaffold(
        appBar: AppBar(title: Text(tr('পরিচালনা', 'Management'))),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              tr('এই অংশ শুধু author login-এর জন্য।',
                  'This area is for the author login only.'),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }
    // সব কাজ সামনে: প্রথমেই action grid, scroll করে নিচে যেতে হয় না।
    // Web/বড় পর্দায় একাধিক column, মোবাইলে ২ column।
    Widget action(IconData icon, String title, String sub, Color color,
        Future<void> Function() go,
        {bool reloadAfter = true}) {
      return Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () async {
            await go();
            // ff: শুধু data বদলানো action-এর পর reload;
            // connection test-এ পুরো stats আবার নয়।
            if (mounted && reloadAfter) _load();
          },
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              // সব মাঝখানে: বড় topic icon, তার নিচে নাম ও বিবরণ।
              crossAxisAlignment: CrossAxisAlignment.center,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: color.withValues(alpha: 0.35), width: 2),
                  ),
                  child: Icon(icon, color: color, size: 40),
                ),
                const SizedBox(height: 9),
                Text(title,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 15.5, fontWeight: FontWeight.w900)),
                const SizedBox(height: 3),
                Text(sub,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: kMuted, height: 1.35),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ),
      );
    }

    Future<void> push(Widget screen) =>
        Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => screen,
        ));

    return Scaffold(
      appBar: AppBar(
        leading: exameliaBackButton(context),
        title: Text(tr('পরিচালনা', 'Management')),
        actions: <Widget>[
          fontSizeTopButton(),
          IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: () => _load(forceStats: true)),
        ],
      ),
      body: _managementColumn(
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints c) {
            final int cols = c.maxWidth > 1080 ? 3 : 2;
            final bool wide = c.maxWidth > 900;
            return ListView(
              padding: const EdgeInsets.all(16),
              children: <Widget>[
                _peopleCard(),
                const SizedBox(height: 12),
                _backendTabBar(),
                const SizedBox(height: 12),
                // ez: দুই database-এর হিসাব সবসময় (tab যেটাই হোক)।
                _statsCard(),
                const SizedBox(height: 12),
                // ej: শুধু database/file-storage অংশ tab অনুযায়ী
                // বদলায়; নিচের common management (নতুন প্রশ্ন,
                // দেখো/বদলাও, লুকানো, download, notice, user)
                // দুই tab-এই একইভাবে থাকে।
                if (_backendTab == 0)
                  ..._firestoreTabChildren(cols, wide, action, push)
                else ...<Widget>[
                  GridView.count(
                    crossAxisCount: cols,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: wide ? 1.35 : 0.98,
                    children: <Widget>[
                      action(
                          Icons.file_upload,
                          tr('প্রশ্ন import (JSON)', 'Import questions (JSON)'),
                          tr('Supabase database-এ একসাথে অনেক প্রশ্ন',
                              'Many questions into Supabase'),
                          kPrimary,
                          () => push(const AuthorBulkImportScreen())),
                      action(
                          Icons.functions,
                          tr('সূত্র / Passage / File storage',
                              'Formulas / Passage / file storage'),
                          tr('সূত্র/Passage JSON bucket-এ আপলোড',
                              'Upload formula JSON'),
                          modeColor(
                              const Color(0xFF6E6390), const Color(0xFFC4B8E8)),
                          () => push(const AuthorFileStorageUploadScreen())),
                      action(
                          Icons.swap_horiz,
                          tr('ডাটাবেস সরানো', 'Database move'),
                          tr('Supabase ⇄ Firestore — class/subject বেছে batch-এ',
                              'Supabase ⇄ Firestore — by class/subject, in batches'),
                          modeColor(
                              const Color(0xFF9A5B72), const Color(0xFFE8B7C8)),
                          () => push(const AuthorDatabaseMoveScreen(
                              toFirestore: true))),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                // Common management — দুই tab-এর নিচেই normal।
                GridView.count(
                  crossAxisCount: cols,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: wide ? 1.35 : 0.98,
                  children: <Widget>[
                    action(
                        Icons.edit_note,
                        tr('নতুন প্রশ্ন যোগ', 'Add a question'),
                        tr('একটা করে প্রশ্ন লিখে যোগ', 'Write one question'),
                        kAmber,
                        () => push(const AuthorQuestionFormScreen())),
                    action(
                        Icons.manage_search,
                        tr('প্রশ্ন দেখো / বদলাও', 'View / edit questions'),
                        tr('Full filter দিয়ে খুঁজে বদলাও',
                            'Find with full filter'),
                        kSky,
                        () => push(const AuthorQuestionListScreen())),
                    action(
                        Icons.visibility_off,
                        tr('ভুল / লুকানো প্রশ্ন', 'Wrong / hidden'),
                        tr('ঠিক করে main bank-এ publish', 'Fix and publish'),
                        modeColor(
                            const Color(0xFF9A5B72), const Color(0xFFE8B7C8)),
                        () => push(const AuthorHiddenScreen())),
                    action(
                        Icons.download_rounded,
                        tr('ডাউনলোড', 'Download'),
                        tr('পুরো class একসাথে download করে offline রাখো',
                            'Download a whole class for offline use'),
                        kPrimary,
                        () => push(const DownloadCentreScreen())),
                    action(
                        Icons.campaign_rounded,
                        tr('নোটিশ', 'Notice'),
                        tr('Home-এ সবার জন্য, সময় বেঁধে',
                            'On Home for everyone, timed'),
                        kNotice,
                        () => push(const AuthorNoticeScreen())),
                    action(
                        Icons.groups,
                        tr('User, Premium ও পরিচালক',
                            'Users, Premium & managers'),
                        tr('তালিকা, Premium toggle, পরিচালক করা/সরানো',
                            'List, Premium toggle, manager access'),
                        modeColor(
                            const Color(0xFF5A6B72), const Color(0xFFB9C8CC)),
                        () => push(const AuthorUsersScreen())),
                  ],
                ),
                // Class/subject dashboard — Supabase-এর হিসাব,
                // তাই শুধু Supabase tab-এ (মোট হিসাব ওপরে দুই
                // database-এর কার্ডেই আছে)।
                if (_backendTab == 1) ...<Widget>[
                  const SizedBox(height: 12),
                  _dashboardCard(),
                ],
              ],
            );
          },
        ),
        maxWidth: 1280,
      ),
    );
  }
}

/// ভুল/লুকানো প্রশ্ন: Home-এর মতো full filter —
/// class → division → subject → chapter → source → board →
/// year → type। Edit করে confirm করলে main bank-এ publish।
class AuthorHiddenScreen extends StatefulWidget {
  const AuthorHiddenScreen({super.key});
  @override
  State<AuthorHiddenScreen> createState() => _AuthorHiddenScreenState();
}

class _AuthorHiddenScreenState extends State<AuthorHiddenScreen> {
  List<Map<String, dynamic>> _facets = <Map<String, dynamic>>[];
  final List<Map<String, dynamic>> _rows = <Map<String, dynamic>>[];
  int? _classNo;
  String _division = '';
  String _subject = '';
  // বাংলা/English Version menu: default বাংলা (akter, ২০২৬-১২-২২)।
  bool _englishVersion = false;
  String _chapter = '';
  String _source = '';
  String _board = '';
  String _year = '';
  String _type = '';
  bool _loading = true;
  bool _rowsLoading = false;
  bool _more = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadFacets();
  }

  Future<void> _loadFacets() async {
    // ea: edit screen থেকে ফিরে আসার আগেই এই screen বন্ধ
    // হয়ে গেলে unmounted setState crash হতো।
    // Pagination: edit/publish-এর পর refetch-এ যত page
    // লোড ছিল ততটাই ফিরবে — শুধু প্রথম ১০০-তে ফিরে
    // scroll-এর জায়গা হারাবে না।
    final int keepRows = _rows.length;
    if (mounted) setState(() => _loading = true);
    try {
      _facets = await AuthController.instance.authorHiddenFacets();
      _error = null;
    } catch (e) {
      _error = friendlyAuthError(e);
    }
    if (!mounted) return;
    setState(() => _loading = false);
    if (!await _loadRows(reset: true)) return;
    while (mounted && _rows.length < keepRows && _more) {
      // ff: ব্যর্থ page-এ loop থামবে — অসীম retry নয়।
      if (!await _loadRows()) break;
    }
  }

  bool _matches(Map<String, dynamic> f, {String except = ''}) {
    String v(String k) => (f[k] ?? '').toString();
    if (except != 'class' &&
        _classNo != null &&
        normalizeClassNo((f['class_no'] as num?)?.toInt() ?? -1) != _classNo) {
      return false;
    }
    if (except != 'division' &&
        _division.isNotEmpty &&
        v('division') != _division) {
      return false;
    }
    if (except != 'subject' &&
        _subject.isNotEmpty &&
        v('subject') != _subject) {
      return false;
    }
    if (except != 'chapter' &&
        _chapter.isNotEmpty &&
        v('chapter') != _chapter) {
      return false;
    }
    if (except != 'source' && _source.isNotEmpty && v('source') != _source) {
      return false;
    }
    if (except != 'board' && _board.isNotEmpty && v('board') != _board) {
      return false;
    }
    if (except != 'year' && _year.isNotEmpty && v('year') != _year) {
      return false;
    }
    if (except != 'type' && _type.isNotEmpty && v('type') != _type) {
      return false;
    }
    return true;
  }

  // eo slow: facets scan প্রতি build/filter-option-এ নয় —
  // filter signature ধরে total+options memo।
  String? _facetMemoSig;
  int _totalMemo = 0;
  final Map<String, List<(String, int)>> _optionsMemo =
      <String, List<(String, int)>>{};
  String get _facetSig =>
      '${identityHashCode(_facets)}|${_facets.length}|$_classNo|'
      '$_division|$_subject|$_englishVersion|$_chapter|$_source|'
      '$_board|$_year|$_type';
  void _facetMemoCheck() {
    final String sig = _facetSig;
    if (_facetMemoSig != sig) {
      _facetMemoSig = sig;
      _optionsMemo.clear();
      int t = 0;
      for (final Map<String, dynamic> f in _facets) {
        if (_matches(f)) t += (f['n'] as num?)?.toInt() ?? 0;
      }
      _totalMemo = t;
    }
  }

  int get _total {
    _facetMemoCheck();
    return _totalMemo;
  }

  /// এক filter-এর option + সংখ্যা (অন্য filter মেনে)।
  /// বিষয় শুধু বাছা version-এর (বাংলা/English মিশবে না)।
  List<(String, int)> _options(String field, String except) {
    if (field == 'subject') {
      return _optionsRaw(field, except)
          .where(((String, int) e) =>
              subjectInVersion(e.$1, englishVersion: _englishVersion))
          .toList();
    }
    return _optionsRaw(field, except);
  }

  List<(String, int)> _optionsRaw(String field, String except) {
    _facetMemoCheck();
    final String key = '$field|$except';
    final List<(String, int)>? hit = _optionsMemo[key];
    if (hit != null) return hit;
    final List<(String, int)> result = _optionsRawUncached(field, except);
    _optionsMemo[key] = result;
    return result;
  }

  List<(String, int)> _optionsRawUncached(String field, String except) {
    final Map<String, int> m = <String, int>{};
    for (final Map<String, dynamic> f in _facets) {
      if (!_matches(f, except: except)) continue;
      final String v = field == 'class_no'
          ? '${normalizeClassNo((f['class_no'] as num?)?.toInt() ?? 1)}'
          : (f[field] ?? '').toString();
      if (v.isEmpty) continue;
      m[v] = (m[v] ?? 0) + ((f['n'] as num?)?.toInt() ?? 0);
    }
    final List<(String, int)> out =
        m.entries.map((MapEntry<String, int> e) => (e.key, e.value)).toList();
    out.sort(((String, int) a, (String, int) b) {
      // eg audit: class সংখ্যা হিসেবে সাজাও — লেখা হিসেবে
      // 11/13 আগে, 2 পরে আসত।
      if (field == 'class_no') {
        return (int.tryParse(a.$1) ?? 0).compareTo(int.tryParse(b.$1) ?? 0);
      }
      return field == 'year' ? a.$1.compareTo(b.$1) : b.$2.compareTo(a.$2);
    });
    return out;
  }

  int _rowsGen = 0;

  Future<bool> _loadRows({bool reset = false}) async {
    // eb: generation token — filter দ্রুত বদলালে পুরনো
    // request-এর ফল নতুন তালিকায় মিশে যেত।
    final int gen = ++_rowsGen;
    if (reset) {
      _rows.clear();
      _more = true;
    }
    if (mounted) setState(() => _rowsLoading = true);
    try {
      final List<Map<String, dynamic>> page =
          await AuthController.instance.authorHiddenFiltered(
        classNo: _classNo,
        division: _division,
        subject: _subject,
        chapter: _chapter,
        source: _source,
        board: _board,
        year: _year,
        type: _type,
        offset: _rows.length,
        limit: 100,
      );
      if (gen != _rowsGen) return false;
      _rows.addAll(page);
      _more = page.length >= 100;
    } catch (e) {
      // ff: ব্যর্থ হলে _more বন্ধ — caller loop অসীম নয়।
      if (gen == _rowsGen) _more = false;
      if (gen == _rowsGen && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyAuthError(e))));
      }
      if (gen == _rowsGen && mounted) {
        setState(() => _rowsLoading = false);
      }
      return false;
    }
    if (gen == _rowsGen && mounted) {
      setState(() => _rowsLoading = false);
    }
    return gen == _rowsGen;
  }

  final ValueNotifier<int> _filterTick = ValueNotifier<int>(0);

  @override
  void dispose() {
    _filterTick.dispose();
    super.dispose();
  }

  void _changed(void Function() apply) {
    setState(apply);
    _filterTick.value++;
    _loadRows(reset: true);
  }

  Future<void> _download() async {
    if (_busy) return;
    // Confirm: filter-এ কতটি যাবে আগে জানিয়ে — ভুল
    // filter-এ বিশাল download শুরু হয়ে যেত।
    final bool ok = await _confirmAuthorAction(
      context,
      title: tr('লুকানো প্রশ্ন download করবে?', 'Download hidden questions?'),
      body: tr(
          'এই filter-এর ${numStr(_total)}টি লুকানো প্রশ্ন JSON '
              'হিসেবে download হবে।${_subject.isEmpty ? ' বিষয় না বাছায় বাংলা+English দুই version-ই যাবে।' : ''}'
              '${_total > 2000 ? ' অনেক বড় ফাইল হতে পারে — পুরনো ফোনে সময় লাগতে পারে।' : ''}',
          '${numStr(_total)} hidden questions in this filter '
              'will be downloaded as JSON.${_subject.isEmpty ? ' No subject picked, so both Bangla+English versions are included.' : ''}'
              '${_total > 2000 ? ' This may be a large file and take time on an old phone.' : ''}'),
      yesLabel: tr('হ্যাঁ, download করো', 'Yes, download'),
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      final List<Map<String, dynamic>> all =
          await AuthController.instance.authorHiddenFiltered(
        classNo: _classNo,
        division: _division,
        subject: _subject,
        chapter: _chapter,
        source: _source,
        board: _board,
        year: _year,
        type: _type,
        all: true,
      );
      final List<Map<String, dynamic>> json = all.map((Map<String, dynamic> r) {
        final Map<String, dynamic> j =
            AuthController.instance.questionFromRowPublic(r).toJson();
        // Export আবার import করলে যেন main bank-এ publish
        // না হয়ে লুকানো/অনিশ্চিত হিসেবেই ফেরে।
        j['is_published'] = false;
        j['_uncertain'] = r['_uncertain'] is Map
            ? Map<String, dynamic>.from(r['_uncertain'] as Map)
            : <String, dynamic>{'status': 'uncertain', 'reason': ''};
        return j;
      }).toList();
      // Encode isolate-এ: হাজার হাজার প্রশ্নের JSON main
      // thread-এ বানালে screen আটকে যেত।
      final String encoded = await compute(_encodeImportJson, json);
      final Uri? savedPath = await FilePicker.saveFile(
        fileName: 'examelia-hidden-filtered.json',
        bytes: Uint8List.fromList(utf8.encode(encoded)),
        mimeType: 'application/json',
      );
      if (mounted) {
        // ef: save cancel হলে success নয়।
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(savedPath == null
                ? tr('Save করা হয়নি — বাতিল হয়েছে', 'Not saved — cancelled')
                : tr('${numStr(json.length)}টি প্রশ্ন download হয়েছে ✓',
                    '${numStr(json.length)} questions downloaded ✓'))));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyAuthError(e))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _dropdown({
    required String label,
    required String value,
    required List<(String, int)> options,
    required String Function(String) labelOf,
    required void Function(String) onChanged,
  }) {
    final List<String> values = options.map(((String, int) e) => e.$1).toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: DropdownButtonFormField<String>(
        key: ValueKey<String>('$label|$value'),
        initialValue: values.contains(value) ? value : '',
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: <DropdownMenuItem<String>>[
          DropdownMenuItem<String>(value: '', child: Text(tr('সব', 'All'))),
          for (final (String, int) e in options)
            DropdownMenuItem<String>(
              value: e.$1,
              child: Text('${labelOf(e.$1)} (${numStr(e.$2)})',
                  overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (String? v) => onChanged(v ?? ''),
      ),
    );
  }

  Widget _hiddenFilterPanel() {
    return Card(
      color: kSurface,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: <Widget>[
            _dropdown(
              label: tr('ক্লাস', 'Class'),
              value: _classNo?.toString() ?? '',
              options: _options('class_no', 'class'),
              labelOf: (String v) => classLabel(int.tryParse(v) ?? 1),
              onChanged: (String v) => _changed(() {
                _classNo = int.tryParse(v);
                _division = '';
                _subject = '';
                _chapter = '';
                _source = '';
                _board = '';
                _year = '';
                _type = '';
              }),
            ),
            _dropdown(
              label: tr('বিভাগ / গ্রুপ', 'Division / group'),
              value: _division,
              options: _options('division', 'division'),
              labelOf: divisionLabel,
              onChanged: (String v) => _changed(() {
                _division = v;
                _subject = '';
                _chapter = '';
              }),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: VersionMenu(
                englishVersion: _englishVersion,
                onChanged: (bool v) => _changed(() {
                  _englishVersion = v;
                  _subject = '';
                  _chapter = '';
                }),
              ),
            ),
            _dropdown(
              label: tr('বিষয়', 'Subject'),
              value: _subject,
              options: _options('subject', 'subject'),
              labelOf: subjectLabel,
              onChanged: (String v) => _changed(() {
                _subject = v;
                _chapter = '';
              }),
            ),
            _dropdown(
              label: tr('অধ্যায়', 'Chapter'),
              value: _chapter,
              options: _options('chapter', 'chapter'),
              labelOf: (String v) => v,
              onChanged: (String v) => _changed(() => _chapter = v),
            ),
            _dropdown(
              label: tr('উৎস', 'Source'),
              value: _source,
              options: _options('source', 'source'),
              labelOf: sourceLabelOf,
              onChanged: (String v) => _changed(() => _source = v),
            ),
            _dropdown(
              label: tr('বোর্ড', 'Board'),
              value: _board,
              options: _options('board', 'board'),
              labelOf: boardTitle,
              onChanged: (String v) => _changed(() => _board = v),
            ),
            _dropdown(
              label: tr('সাল', 'Year'),
              value: _year,
              options: _options('year', 'year'),
              labelOf: (String v) => v,
              onChanged: (String v) => _changed(() => _year = v),
            ),
            _dropdown(
              label: tr('ধরন', 'Type'),
              value: _type,
              options: _options('type', 'type'),
              labelOf: typeLabel,
              onChanged: (String v) => _changed(() => _type = v),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                tr('Filter-এ মোট লুকানো: ${numStr(_total)}টি${_subject.isEmpty ? ' (বিষয় না বাছলে বাংলা+English দুই version মিলিয়ে)' : ''}',
                    'Hidden in this filter: ${numStr(_total)}${_subject.isEmpty ? ' (both Bangla+English versions until a subject is picked)' : ''}'),
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openHiddenFilter() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext c) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(c).height * 0.88,
          child: Column(
            children: <Widget>[
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(14),
                  child: ValueListenableBuilder<int>(
                    valueListenable: _filterTick,
                    builder: (BuildContext context, int _, Widget? child) =>
                        _hiddenFilterPanel(),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(c).pop(),
                    child: Text(tr('প্রশ্ন দেখো', 'See questions')),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: exameliaBackButton(context),
        title: Text(tr('ভুল / লুকানো প্রশ্ন', 'Wrong / hidden questions')),
        actions: <Widget>[
          fontSizeTopButton(),
          IconButton(
            tooltip: tr('ফিল্টার', 'Filter'),
            icon: const Icon(Icons.filter_list),
            onPressed: _openHiddenFilter,
          ),
          IconButton(
            tooltip: tr('Filter করা প্রশ্ন JSON download',
                'Download filtered questions as JSON'),
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.download_outlined),
            onPressed: _busy ? null : _download,
          ),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadFacets),
        ],
      ),
      body: _managementColumn(_loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  // Lazy: ১০০টা করে row এলেও সব card একসঙ্গে নয়।
                  itemCount: _rows.length + 2,
                  itemBuilder: (BuildContext context, int i) {
                    if (i == 0) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 20),
                        child: Text(
                          tr('Home-এর মতো filter করে বেছে নাও। অনিশ্চিত প্রশ্ন file storage-এ থাকে — তালিকা দেখতে ক্লাস+বিষয় বাছো। প্রশ্নে tap করে edit করো: Draft save = file-এই থাকবে, Publish confirm = main bank-এ যাবে।',
                              'Filter like Home. Uncertain questions live in file storage — pick class+subject to list them. Tap to edit: Draft save keeps it in the file, Publish confirm moves it to the main bank.'),
                          style: TextStyle(color: kMuted, height: 1.4),
                        ),
                      );
                    }
                    if (i == _rows.length + 1) {
                      if (_rowsLoading && _rows.isEmpty) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      if (_rows.isEmpty) {
                        return Center(
                            child: Text(tr('এই filter-এ লুকানো প্রশ্ন নেই ✓',
                                'No hidden questions in this filter ✓')));
                      }
                      if (_more) {
                        return Padding(
                          padding: const EdgeInsets.all(8),
                          child: OutlinedButton(
                            onPressed: _rowsLoading ? null : () => _loadRows(),
                            child: Text(tr('আরো দেখাও', 'Show more')),
                          ),
                        );
                      }
                      return const SizedBox.shrink();
                    }
                    final Map<String, dynamic> r = _rows[i - 1];
                    return Card(
                      child: ListTile(
                        leading: const Icon(Icons.edit_outlined),
                        title: Text(
                            plainQuestionText((r['stem'] ?? '').toString()),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                decoration: TextDecoration.none)),
                        subtitle: Text(
                            '${classLabel(normalizeClassNo((r['class_no'] as num?)?.toInt() ?? 1))}'
                            '${(r['division'] ?? '').toString().isEmpty ? '' : ' • ${divisionLabel(r['division'].toString())}'}'
                            ' • ${subjectLabel('${r['subject'] ?? ''}')} • ${r['chapter']}'
                            ' • ${sourceLabelOf((r['source'] ?? '').toString())}'
                            ' • ${typeLabel((r['type'] ?? '').toString())}'
                            '${(r['board'] ?? '').toString().isEmpty ? '' : ' • ${boardYearLabel(r['board'].toString(), '${r['year'] ?? ''}')}'}'
                            '${r['_file'] == true ? tr(' • File storage', ' • File storage') : ''}'),
                        onTap: () async {
                          await Navigator.of(context)
                              .push(MaterialPageRoute<void>(
                            builder: (_) => AuthorQuestionFormScreen(
                              existing: AuthController.instance
                                  .questionFromRowPublic(r),
                              published: true,
                              confirmPublish: true,
                              uncertainRow: r['_file'] == true ? r : null,
                            ),
                          ));
                          if (mounted) _loadFacets();
                        },
                      ),
                    );
                  },
                )),
    );
  }
}

/// View/Edit: Home/Practice-এর মতো full filter —
/// class → division → subject → chapter → source → board →
/// year → type, সঙ্গে search। সব প্রশ্ন (publish/খসড়া/লুকানো)।
class AuthorQuestionListScreen extends StatefulWidget {
  const AuthorQuestionListScreen({super.key});
  @override
  State<AuthorQuestionListScreen> createState() =>
      _AuthorQuestionListScreenState();
}

class _AuthorQuestionListScreenState extends State<AuthorQuestionListScreen> {
  final TextEditingController _search = TextEditingController();
  List<Map<String, dynamic>> _facets = <Map<String, dynamic>>[];
  final List<Map<String, dynamic>> _rows = <Map<String, dynamic>>[];
  int? _classNo;
  String _division = '';
  String _subject = '';
  // বাংলা/English Version menu: default বাংলা (akter, ২০২৬-১২-২২)।
  bool _englishVersion = false;
  String _chapter = '';
  String _source = '';
  String _board = '';
  String _year = '';
  String _type = '';
  bool _loading = true;
  bool _rowsLoading = false;
  bool _more = true;

  @override
  void initState() {
    super.initState();
    _loadFacets();
  }

  @override
  void dispose() {
    _search.dispose();
    _filterTick.dispose();
    super.dispose();
  }

  Future<void> _loadFacets() async {
    // ea: edit screen থেকে ফিরে আসার আগেই এই screen বন্ধ
    // হয়ে গেলে unmounted setState crash হতো।
    // Pagination: mutation-এর পর refetch-এ লোড করা
    // page-গুলো ফিরবে, শুধু প্রথম ১০০ নয়।
    final int keepRows = _rows.length;
    if (mounted) setState(() => _loading = true);
    // Facets না এলেও (SQL চালানো হয়নি) filter চলবে —
    // তখন জানা তালিকা থেকে option, সংখ্যা ছাড়া।
    try {
      _facets = await AuthController.instance.authorAllFacets();
    } catch (_) {
      // ff: facets ব্যর্থ হলেও static options-এ filter চলবে,
      // চিরকাল spinner নয়।
      _facets = <Map<String, dynamic>>[];
    }
    if (!mounted) return;
    setState(() => _loading = false);
    if (!await _loadRows(reset: true)) return;
    while (mounted && _rows.length < keepRows && _more) {
      // ff: ব্যর্থ page-এ loop থামবে — অসীম retry নয়।
      if (!await _loadRows()) break;
    }
  }

  bool _matches(Map<String, dynamic> f, {String except = ''}) {
    String v(String k) => (f[k] ?? '').toString();
    if (except != 'class' &&
        _classNo != null &&
        normalizeClassNo((f['class_no'] as num?)?.toInt() ?? -1) != _classNo) {
      return false;
    }
    if (except != 'division' &&
        _division.isNotEmpty &&
        v('division') != _division) {
      return false;
    }
    if (except != 'subject' &&
        _subject.isNotEmpty &&
        v('subject') != _subject) {
      return false;
    }
    if (except != 'chapter' &&
        _chapter.isNotEmpty &&
        v('chapter') != _chapter) {
      return false;
    }
    if (except != 'source' && _source.isNotEmpty && v('source') != _source) {
      return false;
    }
    if (except != 'board' && _board.isNotEmpty && v('board') != _board) {
      return false;
    }
    if (except != 'year' && _year.isNotEmpty && v('year') != _year) {
      return false;
    }
    if (except != 'type' && _type.isNotEmpty && v('type') != _type) {
      return false;
    }
    return true;
  }

  // eo slow: facets scan প্রতি build/filter-option-এ নয় —
  // filter signature ধরে total+options memo।
  String? _facetMemoSig;
  int _totalMemo = 0;
  final Map<String, List<(String, int)>> _optionsMemo =
      <String, List<(String, int)>>{};
  String get _facetSig =>
      '${identityHashCode(_facets)}|${_facets.length}|$_classNo|'
      '$_division|$_subject|$_englishVersion|$_chapter|$_source|'
      '$_board|$_year|$_type';
  void _facetMemoCheck() {
    final String sig = _facetSig;
    if (_facetMemoSig != sig) {
      _facetMemoSig = sig;
      _optionsMemo.clear();
      int t = 0;
      for (final Map<String, dynamic> f in _facets) {
        if (_matches(f)) t += (f['n'] as num?)?.toInt() ?? 0;
      }
      _totalMemo = t;
    }
  }

  int get _total {
    _facetMemoCheck();
    return _totalMemo;
  }

  /// Facets থেকে এক filter-এর option + সংখ্যা (অন্য filter মেনে)।
  List<(String, int)> _facetOptions(String field, String except) {
    _facetMemoCheck();
    final String key = '$field|$except';
    final List<(String, int)>? hit = _optionsMemo[key];
    if (hit != null) return hit;
    final List<(String, int)> result = _facetOptionsUncached(field, except);
    _optionsMemo[key] = result;
    return result;
  }

  List<(String, int)> _facetOptionsUncached(String field, String except) {
    final Map<String, int> m = <String, int>{};
    for (final Map<String, dynamic> f in _facets) {
      if (!_matches(f, except: except)) continue;
      final String v = field == 'class_no'
          ? '${normalizeClassNo((f['class_no'] as num?)?.toInt() ?? 1)}'
          : (f[field] ?? '').toString();
      if (v.isEmpty) continue;
      m[v] = (m[v] ?? 0) + ((f['n'] as num?)?.toInt() ?? 0);
    }
    final List<(String, int)> out =
        m.entries.map((MapEntry<String, int> e) => (e.key, e.value)).toList();
    out.sort(((String, int) a, (String, int) b) {
      // eg audit: class সংখ্যা হিসেবে সাজাও — লেখা হিসেবে
      // 11/13 আগে, 2 পরে আসত।
      if (field == 'class_no') {
        return (int.tryParse(a.$1) ?? 0).compareTo(int.tryParse(b.$1) ?? 0);
      }
      return field == 'year' ? a.$1.compareTo(b.$1) : b.$2.compareTo(a.$2);
    });
    return out;
  }

  /// SQL/facets না থাকলে জানা তালিকা থেকে option (সংখ্যা ০ =
  /// পাশে সংখ্যা দেখাবে না)। Class/division অনুযায়ী বিষয়,
  /// বিষয় অনুযায়ী অধ্যায় — Home/Practice-এর cascade-এর মতোই।
  List<(String, int)> _staticOptions(String field) {
    List<String> values;
    switch (field) {
      case 'class_no':
        values = classOptions.map((int c) => '$c').toList();
      case 'division':
        values =
            (_classNo == null || _classNo! > 8) ? divisions : const <String>[];
      case 'subject':
        if (_classNo == null) {
          values = const <String>[];
        } else if (_division.isNotEmpty) {
          values = subjectsFor(_classNo!, _division);
        } else {
          final Set<String> all = <String>{};
          for (final String d in divisions) {
            all.addAll(subjectsFor(_classNo!, d));
          }
          values = all.toList();
        }
        // English Version বিষয়ও filter-এ থাকবে।
        final List<String> withEv = <String>[];
        for (final String v in values) {
          withEv.add(v);
          final String? ev = englishVersionName(v);
          if (ev != null && !values.contains(ev)) withEv.add(ev);
        }
        values = withEv;
      case 'chapter':
        values = _subject.isEmpty
            ? const <String>[]
            : chaptersFor(_subject, _classNo ?? 0);
      case 'source':
        values = _classNo == null
            ? sourceNames.keys.toList()
            : <String>{
                ...sourcesForSubject(_classNo!, _subject),
                if (_classNo == 11) 'admission',
                'english_version',
              }.toList();
      case 'board':
        values = boards;
      case 'year':
        values =
            List<String>.generate(12, (int i) => '${DateTime.now().year - i}');
      case 'type':
        values = questionTypes.keys.toList();
      default:
        values = const <String>[];
    }
    return values.map((String v) => (v, 0)).toList();
  }

  List<(String, int)> _options(String field, String except) {
    final List<(String, int)> all = _facets.isNotEmpty
        ? _facetOptions(field, except)
        : _staticOptions(field);
    // অধ্যায় স্বাভাবিক ক্রমে (অধ্যায় ১, ২, …, ১০) — server
    // facet যে ক্রমেই দিক।
    if (field == 'chapter') {
      final Map<String, int> counts = <String, int>{
        for (final (String, int) e in all) e.$1: e.$2,
      };
      return <(String, int)>[
        for (final String name in sortChapterNames(counts.keys))
          (name, counts[name] ?? 0),
      ];
    }
    // বিষয় শুধু বাছা version-এর (বাংলা/English মিশবে না)।
    if (field != 'subject') return all;
    return all
        .where(((String, int) e) =>
            subjectInVersion(e.$1, englishVersion: _englishVersion))
        .toList();
  }

  int _rowsGen = 0;

  Future<bool> _loadRows({bool reset = false}) async {
    // eb: generation token (hidden screen-এর একই নিয়ম)।
    final int gen = ++_rowsGen;
    if (reset) {
      _rows.clear();
      _more = true;
    }
    if (mounted) setState(() => _rowsLoading = true);
    try {
      final List<Map<String, dynamic>> page =
          await AuthController.instance.authorQuestionsFiltered(
        search: _search.text,
        classNo: _classNo,
        division: _division,
        subject: _subject,
        chapter: _chapter,
        source: _source,
        board: _board,
        year: _year,
        type: _type,
        offset: _rows.length,
        limit: 100,
      );
      if (gen != _rowsGen) return false;
      _rows.addAll(page);
      _more = page.length >= 100;
    } catch (e) {
      // ff: ব্যর্থ হলে _more বন্ধ — caller loop অসীম নয়।
      if (gen == _rowsGen) _more = false;
      if (gen == _rowsGen && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyAuthError(e))));
      }
      if (gen == _rowsGen && mounted) {
        setState(() => _rowsLoading = false);
      }
      return false;
    }
    if (gen == _rowsGen && mounted) {
      setState(() => _rowsLoading = false);
    }
    return gen == _rowsGen;
  }

  final ValueNotifier<int> _filterTick = ValueNotifier<int>(0);

  void _changed(void Function() apply) {
    setState(apply);
    _filterTick.value++;
    _loadRows(reset: true);
  }

  /// Filter ওপরের icon থেকে sheet-এ আসে; প্রশ্নের page ঢাকে না।
  void _openFilter() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext c) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(c).height * 0.88,
          child: Column(
            children: <Widget>[
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(14),
                  child: ValueListenableBuilder<int>(
                    valueListenable: _filterTick,
                    builder: (BuildContext context, int _, Widget? child) =>
                        _filterPanel(),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(c).pop(),
                    child: Text(tr('প্রশ্ন দেখো', 'See questions')),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dropdown({
    required String label,
    required String value,
    required List<(String, int)> options,
    required String Function(String) labelOf,
    required void Function(String) onChanged,
  }) {
    final List<String> values = options.map(((String, int) e) => e.$1).toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: DropdownButtonFormField<String>(
        key: ValueKey<String>('$label|$value'),
        initialValue: values.contains(value) ? value : '',
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: <DropdownMenuItem<String>>[
          DropdownMenuItem<String>(value: '', child: Text(tr('সব', 'All'))),
          for (final (String, int) e in options)
            DropdownMenuItem<String>(
              value: e.$1,
              child: Text(
                  e.$2 > 0
                      ? '${labelOf(e.$1)} (${numStr(e.$2)})'
                      : labelOf(e.$1),
                  overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (String? v) => onChanged(v ?? ''),
      ),
    );
  }

  Widget _filterPanel() {
    return Card(
      color: kSurface,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.filter_alt_outlined, color: kPrimary, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tr('ফিল্টার করে প্রশ্ন বেছে নাও',
                        'Filter and pick questions'),
                    style: TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w900, color: kInk),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _dropdown(
              label: tr('ক্লাস', 'Class'),
              value: _classNo?.toString() ?? '',
              options: _options('class_no', 'class'),
              labelOf: (String v) => classLabel(int.tryParse(v) ?? 1),
              onChanged: (String v) => _changed(() {
                _classNo = int.tryParse(v);
                _division = '';
                _subject = '';
                _chapter = '';
                _source = '';
                _board = '';
                _year = '';
                _type = '';
              }),
            ),
            _dropdown(
              label: tr('বিভাগ / গ্রুপ', 'Division / group'),
              value: _division,
              options: _options('division', 'division'),
              labelOf: divisionLabel,
              onChanged: (String v) => _changed(() {
                _division = v;
                _subject = '';
                _chapter = '';
              }),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: VersionMenu(
                englishVersion: _englishVersion,
                onChanged: (bool v) => _changed(() {
                  _englishVersion = v;
                  _subject = '';
                  _chapter = '';
                }),
              ),
            ),
            _dropdown(
              label: tr('বিষয়', 'Subject'),
              value: _subject,
              options: _options('subject', 'subject'),
              labelOf: subjectLabel,
              onChanged: (String v) => _changed(() {
                _subject = v;
                _chapter = '';
              }),
            ),
            _dropdown(
              label: tr('অধ্যায়', 'Chapter'),
              value: _chapter,
              options: _options('chapter', 'chapter'),
              labelOf: (String v) => v,
              onChanged: (String v) => _changed(() => _chapter = v),
            ),
            _dropdown(
              label: tr('উৎস', 'Source'),
              value: _source,
              options: _options('source', 'source'),
              labelOf: sourceLabelOf,
              onChanged: (String v) => _changed(() => _source = v),
            ),
            _dropdown(
              label: tr('বোর্ড', 'Board'),
              value: _board,
              options: _options('board', 'board'),
              labelOf: boardTitle,
              onChanged: (String v) => _changed(() => _board = v),
            ),
            _dropdown(
              label: tr('সাল', 'Year'),
              value: _year,
              options: _options('year', 'year'),
              labelOf: (String v) => v,
              onChanged: (String v) => _changed(() => _year = v),
            ),
            _dropdown(
              label: tr('ধরন', 'Type'),
              value: _type,
              options: _options('type', 'type'),
              labelOf: typeLabel,
              onChanged: (String v) => _changed(() => _type = v),
            ),
            if (_facets.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  tr('Filter-এ মোট প্রশ্ন: ${numStr(_total)}টি${_subject.isEmpty ? ' (বিষয় না বাছলে বাংলা+English দুই version মিলিয়ে)' : ''}',
                      'Questions in this filter: ${numStr(_total)}${_subject.isEmpty ? ' (both Bangla+English versions until a subject is picked)' : ''}'),
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: exameliaBackButton(context),
        title: Text(tr('Supabase-এর প্রশ্ন', 'Supabase questions')),
        actions: <Widget>[
          fontSizeTopButton(),
          IconButton(
            tooltip: tr('ফিল্টার', 'Filter'),
            icon: const Icon(Icons.filter_list),
            onPressed: _openFilter,
          ),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadFacets),
        ],
      ),
      body: _managementColumn(_loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              padding: const EdgeInsets.all(14),
              // Lazy: ১০০টা করে row এলেও সব card একসঙ্গে নয়।
              itemCount: _rows.length + 2,
              itemBuilder: (BuildContext context, int i) {
                if (i == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: TextField(
                      controller: _search,
                      decoration: InputDecoration(
                        hintText: tr('প্রশ্ন খুঁজো…', 'Search questions…'),
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: IconButton(
                            icon: const Icon(Icons.arrow_forward),
                            onPressed: () => _loadRows(reset: true)),
                      ),
                      onSubmitted: (_) => _loadRows(reset: true),
                    ),
                  );
                }
                if (i == _rows.length + 1) {
                  if (_rowsLoading && _rows.isEmpty) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (_rows.isEmpty) {
                    return Center(
                      child: Text(
                        tr('এই filter-এ প্রশ্ন নেই।',
                            'No questions in this filter.'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: kMuted),
                      ),
                    );
                  }
                  if (_more) {
                    return Padding(
                      padding: const EdgeInsets.all(8),
                      child: OutlinedButton(
                        onPressed: _rowsLoading ? null : () => _loadRows(),
                        child: Text(tr('আরো দেখাও', 'Show more')),
                      ),
                    );
                  }
                  return const SizedBox.shrink();
                }
                final Map<String, dynamic> r = _rows[i - 1];
                return Builder(builder: (BuildContext context) {
                  final bool published = r['is_published'] == true;
                  final bool deleted = r['is_deleted'] == true;
                  return Card(
                    child: ListTile(
                      title: Text(
                        (r['stem'] ?? '').toString(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${classLabel(normalizeClassNo((r['class_no'] as num?)?.toInt() ?? 9))}'
                        '${(r['division'] ?? '').toString().isEmpty ? '' : ' • ${divisionLabel(r['division'].toString())}'}'
                        ' • ${subjectLabel('${r['subject'] ?? ''}')} • ${r['chapter']}'
                        ' • ${sourceLabelOf((r['source'] ?? '').toString())}'
                        ' • ${typeLabel((r['type'] ?? '').toString())}'
                        '${(r['board'] ?? '').toString().isEmpty ? '' : ' • ${boardYearLabel(r['board'].toString(), '${r['year'] ?? ''}')}'}'
                        '${deleted ? tr(' • মুছে ফেলা', ' • Deleted') : published ? tr(' • প্রকাশিত', ' • Published') : tr(' • খসড়া', ' • Draft')}',
                      ),
                      trailing: PopupMenuButton<String>(
                        onSelected: (String v) async {
                          final AuthController auth = AuthController.instance;
                          try {
                            if (v == 'edit') {
                              await Navigator.of(context)
                                  .push(MaterialPageRoute<void>(
                                builder: (_) => AuthorQuestionFormScreen(
                                  existing: auth.questionFromRowPublic(r),
                                  published: published,
                                ),
                              ));
                            } else if (v == 'toggle') {
                              await auth.authorSetPublished(
                                  r['id'].toString(), !published);
                            } else if (v == 'delete') {
                              // ea: এক tap-এ server থেকে মুছে যেত,
                              // confirmation ছিল না — ভুল tap-এ
                              // প্রশ্ন হারাত। আগে নিশ্চিত করো।
                              final bool? yes = await showDialog<bool>(
                                context: context,
                                builder: (BuildContext c) => AlertDialog(
                                  title: Text(tr('প্রশ্নটা delete করবে?',
                                      'Delete this question?')),
                                  content: Text(tr(
                                      'Server থেকেই মুছে যাবে — সব user-এর তালিকা থেকে সরবে। ফেরত আনা যাবে না।',
                                      'It will be removed on the server for everyone. This cannot be undone.')),
                                  actions: <Widget>[
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.of(c).pop(false),
                                      child: Text(tr('না', 'No')),
                                    ),
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.of(c).pop(true),
                                      child: Text(tr(
                                          'হ্যাঁ, delete করো', 'Yes, delete')),
                                    ),
                                  ],
                                ),
                              );
                              if (yes != true) return;
                              await auth
                                  .authorDeleteQuestion(r['id'].toString());
                            }
                          } catch (e) {
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                      content: Text(friendlyAuthError(e))));
                            }
                          }
                          if (mounted) _loadFacets();
                        },
                        itemBuilder: (_) => <PopupMenuEntry<String>>[
                          PopupMenuItem<String>(
                              value: 'edit', child: Text(tr('বদলাও', 'Edit'))),
                          PopupMenuItem<String>(
                              value: 'toggle',
                              child: Text(
                                  tr('Publish / লুকাও', 'Publish / hide'))),
                          PopupMenuItem<String>(
                              value: 'delete',
                              child: Text(tr('মুছে ফেলো', 'Delete'))),
                        ],
                      ),
                    ),
                  );
                });
              },
            )),
    );
  }
}

class AuthorQuestionFormScreen extends StatefulWidget {
  const AuthorQuestionFormScreen(
      {super.key,
      this.existing,
      this.published = true,
      this.confirmPublish = false,
      this.uncertainRow});
  final Question? existing;
  final bool published;

  /// File storage-এর অনিশ্চিত প্রশ্ন হলে মূল row (reason সহ)।
  final Map<String, dynamic>? uncertainRow;

  /// ভুল/লুকানো থেকে এলে save-এর আগে confirm: main bank-এ publish হবে।
  final bool confirmPublish;
  @override
  State<AuthorQuestionFormScreen> createState() =>
      _AuthorQuestionFormScreenState();
}

class _AuthorQuestionFormScreenState extends State<AuthorQuestionFormScreen> {
  late int _classNo = normalizeClassNo(widget.existing?.classNo ?? 9);
  // Division free text নয়, dropdown — ভুল বানানে প্রশ্ন
  // filter থেকে হারিয়ে যেত।
  late String _division = widget.existing?.division ?? '';
  late final TextEditingController _subject =
      TextEditingController(text: widget.existing?.subject ?? '');
  late final TextEditingController _chapter =
      TextEditingController(text: widget.existing?.chapter ?? '');
  late final TextEditingController _sourceLabel =
      TextEditingController(text: widget.existing?.sourceLabel ?? '');
  late final TextEditingController _board =
      TextEditingController(text: widget.existing?.board ?? '');
  late final TextEditingController _year =
      TextEditingController(text: widget.existing?.year ?? '');
  late final TextEditingController _stem =
      TextEditingController(text: widget.existing?.stem ?? '');
  // Option-এর ভেতরে newline থাকতে পারে — separator
  // '\n---\n' দিয়ে আলাদা, নাহলে edit-save-এ এক option
  // ভেঙে দুটো হয়ে যেত।
  late final TextEditingController _options = TextEditingController(
      text: (widget.existing?.options ?? <String>[]).join('\n---\n'));
  // নতুন প্রশ্নের id একবারই mint: save fail করে আবার
  // চাপলে একই id-তে upsert, duplicate নয়।
  late final String _questionId =
      widget.existing?.id ?? 'author-${DateTime.now().microsecondsSinceEpoch}';
  late final TextEditingController _answer =
      TextEditingController(text: widget.existing?.answer ?? '');
  late final TextEditingController _explanation =
      TextEditingController(text: widget.existing?.explanation ?? '');
  late final TextEditingController _institution =
      TextEditingController(text: widget.existing?.institution ?? '');
  late String _source = widget.existing?.source ?? 'textbook';
  late String _type = widget.existing?.type ?? 'mcq';
  late bool _published = widget.published;
  bool _busy = false;

  @override
  void dispose() {
    for (final TextEditingController c in <TextEditingController>[
      _subject,
      _chapter,
      _sourceLabel,
      _board,
      _year,
      _stem,
      _options,
      _answer,
      _explanation,
      _institution,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _field(TextEditingController c, String label,
      {int lines = 1,
      TextInputType? keyboard,
      List<TextInputFormatter>? formatters}) {
    // প্রশ্ন/অপশন/উত্তর edit-এ Enter = নতুন লাইন (akter,
    // ২০২৬-১২-২৮); বিষয়/অধ্যায়/সাল জাতীয় এক-মানের ঘর
    // আগের মতোই single-line।
    final bool multi = lines > 1;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: c,
        // ff: save চলাকালে edit নয় — snapshot-এর পরের
        // edit নীরবে হারাবে না।
        enabled: !_busy,
        minLines: multi ? lines : 1,
        maxLines: multi ? null : 1,
        keyboardType: keyboard ?? (multi ? TextInputType.multiline : null),
        inputFormatters: formatters,
        textInputAction: multi ? TextInputAction.newline : null,
        decoration: InputDecoration(labelText: label),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          leading: exameliaBackButton(context),
          title: Text(widget.existing == null
              ? tr('নতুন প্রশ্ন (Supabase)', 'New question (Supabase)')
              : tr('প্রশ্ন বদলাও (Supabase)', 'Edit question (Supabase)')),
          actions: <Widget>[fontSizeTopButton()]),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Row(children: <Widget>[
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: DropdownButtonFormField<int>(
                  // ef: অজানা existing class সৎভাবে দেখা যাবে।
                  initialValue: _classNo,
                  decoration: InputDecoration(labelText: tr('ক্লাস', 'Class')),
                  items: <int>{...classOptions, _classNo}
                      .map((int c) => DropdownMenuItem<int>(
                          value: c, child: Text(classLabel(c))))
                      .toList(),
                  onChanged: (int? v) =>
                      setState(() => _classNo = v ?? _classNo),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: DropdownButtonFormField<String>(
                  initialValue: _division,
                  isExpanded: true,
                  decoration:
                      InputDecoration(labelText: tr('বিভাগ', 'Division')),
                  items: <DropdownMenuItem<String>>[
                    DropdownMenuItem<String>(
                        value: '', child: Text(tr('— নেই —', '— None —'))),
                    for (final String d in divisions)
                      DropdownMenuItem<String>(
                          value: d,
                          child: Text(divisionLabel(d),
                              overflow: TextOverflow.ellipsis)),
                    if (_division.isNotEmpty && !divisions.contains(_division))
                      DropdownMenuItem<String>(
                          value: _division, child: Text(_division)),
                  ],
                  onChanged: (String? v) => setState(() => _division = v ?? ''),
                ),
              ),
            ),
          ]),
          _field(_subject, tr('বিষয়', 'Subject')),
          _field(_chapter, tr('অধ্যায়', 'Chapter')),
          Row(children: <Widget>[
            Expanded(
              child: DropdownButtonFormField<String>(
                // ef: অজানা existing source সৎভাবে দেখা যাবে।
                initialValue: _source,
                decoration: InputDecoration(labelText: tr('উৎস', 'Source')),
                items: <DropdownMenuItem<String>>[
                  ...sourceNames.entries.map((MapEntry<String, String> e) =>
                      DropdownMenuItem<String>(
                          value: e.key, child: Text(sourceLabelOf(e.key)))),
                  if (!sourceNames.containsKey(_source))
                    DropdownMenuItem<String>(
                        value: _source, child: Text(_source)),
                ],
                onChanged: (String? v) =>
                    setState(() => _source = v ?? _source),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DropdownButtonFormField<String>(
                // ef: অজানা existing type-এ Dropdown crash নয়,
                // সৎভাবে দেখা যাবে।
                initialValue: _type,
                decoration: InputDecoration(labelText: tr('ধরন', 'Type')),
                items: <DropdownMenuItem<String>>[
                  ...questionTypes.entries.map((MapEntry<String, String> e) =>
                      DropdownMenuItem<String>(
                          value: e.key, child: Text(typeLabel(e.key)))),
                  if (!questionTypes.containsKey(_type))
                    DropdownMenuItem<String>(value: _type, child: Text(_type)),
                ],
                onChanged: (String? v) => setState(() => _type = v ?? _type),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          _field(
              _sourceLabel,
              tr('লেখক/প্রকাশনীর নাম (বইয়ের প্রশ্ন হলে)',
                  'Writer/publisher name (for book questions)')),
          Row(children: <Widget>[
            Expanded(
                child: _field(
                    _board,
                    tr('বোর্ডের নাম (বোর্ড প্রশ্ন হলে)',
                        'Board name (for board questions)'))),
            const SizedBox(width: 10),
            Expanded(
                child: _field(_year, tr('সাল', 'Year'),
                    keyboard: TextInputType.number,
                    formatters: <TextInputFormatter>[
                  // বাংলা/ইংরেজি সংখ্যা দুটোই চলবে, সর্বোচ্চ ৪ ঘর।
                  FilteringTextInputFormatter.allow(_eoRe2),
                  LengthLimitingTextInputFormatter(4),
                ])),
          ]),
          // Bold/Italic/Underline: লেখা select করে বাটন চাপলে
          // সেই অংশটাই প্রশ্নপত্রে বদলায়।
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: <Widget>[
              OutlinedButton(
                  onPressed: () =>
                      wrapSelectionWithMarkup(_stem, '**', tr('লেখা', 'text')),
                  child: const Text('B',
                      style: TextStyle(fontWeight: FontWeight.w800))),
              const SizedBox(width: 8),
              OutlinedButton(
                  onPressed: () =>
                      wrapSelectionWithMarkup(_stem, '*', tr('লেখা', 'text')),
                  child: const Text('I',
                      style: TextStyle(fontStyle: FontStyle.italic))),
              const SizedBox(width: 8),
              OutlinedButton(
                  onPressed: () =>
                      wrapSelectionWithMarkup(_stem, '__', tr('লেখা', 'text')),
                  child: const Text('U',
                      style: TextStyle(decoration: TextDecoration.underline))),
              const SizedBox(width: 10),
              Expanded(
                  child: Text(
                      tr('লেখা select করে B/I/U চাপো',
                          'Select text, then tap B/I/U'),
                      style: TextStyle(fontSize: 12, color: kMuted))),
            ]),
          ),
          _field(_stem, tr('প্রশ্ন', 'Question'), lines: 3),
          _field(
              _options,
              tr('MCQ অপশন (--- লাইন দিয়ে আলাদা করো)',
                  'MCQ options (separate with a --- line)'),
              lines: 4),
          _field(_answer, tr('উত্তর / পুরো সমাধান', 'Answer / full solution'),
              lines: 4),
          _field(_explanation, tr('ব্যাখ্যা', 'Explanation'), lines: 3),
          _field(
              _institution,
              tr('প্রতিষ্ঠানের নাম (স্কুল/কলেজ প্রশ্ন হলে)',
                  'Institution name (for school/college questions)')),
          if (widget.uncertainRow != null)
            Card(
              color: kSoft,
              child: ListTile(
                leading: const Icon(Icons.folder_outlined),
                title: Text(tr('অনিশ্চিত প্রশ্ন — file storage-এ আছে',
                    'Uncertain question — in file storage')),
                subtitle: Text(
                    '${(widget.uncertainRow!['_uncertain'] is Map ? ((widget.uncertainRow!['_uncertain'] as Map)['reason'] ?? '') : '').toString()}'
                    '${tr('\nPublish বন্ধ রেখে সেভ = Draft (file-এই থাকবে)। Publish চালু করে সেভ = main bank-এ যাবে, file থেকে সরবে।', '\nSave with Publish off = Draft (stays in file). Save with Publish on = moves to main bank, removed from file.')}'),
              ),
            ),
          SwitchListTile(
            title: Text(tr('সবার জন্য Publish', 'Publish for everyone')),
            subtitle: Text(tr('বন্ধ থাকলে খসড়া হিসেবে লুকানো থাকবে',
                'If off, it stays hidden as a draft')),
            value: _published,
            onChanged:
                _busy ? null : (bool v) => setState(() => _published = v),
          ),
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: _busy
                ? null
                : () async {
                    if (_subject.text.trim().isEmpty ||
                        _stem.text.trim().isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(tr('বিষয় আর প্রশ্ন লিখতেই হবে',
                              'Subject and question are required'))));
                      return;
                    }
                    // ff: chapter ফাঁকা হলে প্রশ্ন chapter
                    // filter-এ কখনো আসবে না।
                    if (_chapter.text.trim().isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(tr('অধ্যায়ের নাম লিখতেই হবে',
                              'Chapter is required'))));
                      return;
                    }
                    // ff: board আছে year নেই (বা উল্টো) নয়।
                    if ((_board.text.trim().isEmpty) !=
                        (_year.text.trim().isEmpty)) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(tr(
                              'বোর্ড আর সাল — দুটোই দাও, নয়তো দুটোই খালি রাখো',
                              'Give both board and year, or leave both empty'))));
                      return;
                    }
                    // Type/source যাচাই: অজানা মান (পুরনো
                    // data) নিয়ে save হলে প্রশ্ন filter/
                    // Practice থেকে হারাত — ঠিকটা বাছতে হবে।
                    if (!questionTypes.containsKey(_type) ||
                        !sourceNames.containsKey(_source)) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(tr(
                              'প্রশ্নের ধরন আর উৎস তালিকা থেকে ঠিক করে বাছো',
                              'Pick a valid question type and source'))));
                      return;
                    }
                    // সাল যাচাই: বাংলা সংখ্যা ইংরেজিতে বদলে,
                    // খালি অথবা 19xx/20xx পূর্ণ সাল।
                    final String yearNorm = _year.text.trim().replaceAllMapped(
                        _eoRe4,
                        (Match m) => '${m.group(0)!.codeUnitAt(0) - 0x09E6}');
                    final int? yearVal = int.tryParse(yearNorm);
                    if (yearNorm.isNotEmpty &&
                        (yearVal == null ||
                            yearNorm.length != 4 ||
                            yearVal < 1900 ||
                            yearVal > DateTime.now().year + 1)) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(tr(
                              'সাল ঠিক করে লেখো (যেমন ২০২৬) অথবা খালি রাখো',
                              'Enter a valid year (e.g. 2026) or leave it empty'))));
                      return;
                    }
                    final List<String> parsedOptions =
                        (_options.text.contains('\n---')
                                ? _options.text
                                    .replaceAll('\r\n', '\n')
                                    .split(_eoRe5)
                                : _options.text.split('\n'))
                            .map((String e) => e.trim())
                            .where((String e) => e.isNotEmpty)
                            .toList();
                    if (_type == 'mcq' && parsedOptions.length < 2) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(tr('MCQ-তে কমপক্ষে ২টা অপশন লাগবে',
                              'An MCQ needs at least 2 options'))));
                      return;
                    }
                    // ff: MCQ উত্তর কোনো option-এর সঙ্গে না
                    // মিললে সতর্ক (উত্তর letter/index হলে বাদ)।
                    if (_type == 'mcq' &&
                        _answer.text.trim().isNotEmpty &&
                        !parsedOptions.contains(_answer.text.trim()) &&
                        !RegExp(r'^[A-Da-dক-ঘ১-৪1-4][.)]?$')
                            .hasMatch(_answer.text.trim())) {
                      final bool proceedAns = await _confirmAuthorAction(
                        context,
                        title: tr('উত্তর মিলছে না', 'Answer does not match'),
                        body: tr(
                            'লেখা উত্তরটা কোনো option-এর সঙ্গে হুবহু মিলছে না। এভাবেই save করবে?',
                            'The written answer does not exactly match any option. Save anyway?'),
                        yesLabel: tr('হ্যাঁ, save করো', 'Yes, save'),
                      );
                      if (!proceedAns || !mounted) return;
                    }
                    // Options warn: ৪টা না হলে বা duplicate
                    // থাকলে সতর্ক করে, তবু চাইলে save হবে।
                    if (_type == 'mcq' &&
                        (parsedOptions.length != 4 ||
                            parsedOptions.toSet().length !=
                                parsedOptions.length)) {
                      final bool proceed = await _confirmAuthorAction(
                        context,
                        title: tr('অপশন ঠিক আছে তো?', 'Check the options'),
                        body: tr(
                            'এই MCQ-তে ${numStr(parsedOptions.length)}টা অপশন আছে'
                                '${parsedOptions.toSet().length != parsedOptions.length ? ' আর duplicate অপশনও আছে' : ''}। '
                                'সাধারণত ৪টা অপশন থাকে। এভাবেই save করবে?',
                            'This MCQ has ${numStr(parsedOptions.length)} options'
                                '${parsedOptions.toSet().length != parsedOptions.length ? ' and duplicate options' : ''}. '
                                'Usually there are 4. Save anyway?'),
                        yesLabel: tr('হ্যাঁ, save করো', 'Yes, save'),
                      );
                      if (!proceed || !mounted) return;
                    }
                    if (widget.confirmPublish && _published) {
                      final bool? ok = await showDialog<bool>(
                        context: context,
                        builder: (BuildContext c) => AlertDialog(
                          title: Text(tr('Main bank-এ publish করবে?',
                              'Publish to the main bank?')),
                          content: Text(tr(
                              'ঠিক করা প্রশ্নটা confirm করলেই সবার main question bank-এ চলে যাবে।',
                              'Confirming will put this fixed question into everyone\'s main question bank.')),
                          actions: <Widget>[
                            TextButton(
                              onPressed: () => Navigator.of(c).pop(false),
                              child: Text(tr('না, এখন না', 'Not now')),
                            ),
                            ElevatedButton(
                              onPressed: () => Navigator.of(c).pop(true),
                              child: Text(
                                  tr('হ্যাঁ, publish করো', 'Yes, publish')),
                            ),
                          ],
                        ),
                      );
                      if (ok != true) return;
                    }
                    setState(() => _busy = true);
                    try {
                      final Question q = Question(
                        id: _questionId,
                        classNo: _classNo,
                        division: _division.trim(),
                        subject: _subject.text.trim(),
                        chapter: _chapter.text.trim(),
                        source: _source,
                        type: _type,
                        stem: _stem.text.trim(),
                        // '---' separator থাকলে সেটা দিয়েই ভাগ
                        // (option-এর ভেতরের newline থাকে);
                        // না থাকলে পুরনো নিয়ম: প্রতি লাইনে
                        // একটা (backward compatible)।
                        options: parsedOptions,
                        board: _board.text.trim(),
                        year: yearNorm,
                        answer: _answer.text.trim(),
                        explanation: _explanation.text.trim(),
                        institution: _institution.text.trim(),
                        sourceLabel: _sourceLabel.text.trim(),
                        // Edit-এ উপ-অধ্যায় tag হারাবে না।
                        subChapter: widget.existing?.subChapter ?? '',
                        // ef: passage link preserve।
                        passageId: widget.existing?.passageId ?? '',
                      );
                      if (widget.uncertainRow != null && _published) {
                        await AuthController.instance.authorPublishUncertain(q,
                            original: widget.uncertainRow);
                      } else if (widget.uncertainRow != null) {
                        await AuthController.instance.authorSaveUncertainDraft(
                            q,
                            original: widget.uncertainRow);
                      } else {
                        await AuthController.instance
                            .authorUpsertQuestion(q, _published);
                      }
                      if (mounted) Navigator.of(context).pop();
                    } catch (e) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(friendlyAuthError(e))));
                      }
                    } finally {
                      if (mounted) setState(() => _busy = false);
                    }
                  },
            child: Text(widget.uncertainRow == null
                ? tr('Supabase-এ সেভ করো', 'Save to Supabase')
                : (_published
                    ? tr('Publish করো (main bank)', 'Publish (main bank)')
                    : tr('Draft save (file storage)',
                        'Draft save (file storage)'))),
          ),
        ],
      ),
    );
  }
}

class AuthorBulkImportScreen extends StatefulWidget {
  const AuthorBulkImportScreen({super.key});
  @override
  State<AuthorBulkImportScreen> createState() => _AuthorBulkImportScreenState();
}

class _AuthorBulkImportScreenState extends State<AuthorBulkImportScreen> {
  final TextEditingController _json = TextEditingController();
  bool _busy = false;

  /// আসল upload progress: কতটি প্রশ্ন উঠেছে / মোট কতটি।
  int _progressDone = 0;
  int _progressTotal = 0;
  String _progressLabel = '';

  /// প্রতি ফাইল/paste-এর ফলাফল (কতটি উঠল বা error)।
  final List<String> _results = <String>[];

  /// progress-এর নিচের বাড়তি লাইন (ফাইলের size / কোন ধাপ চলছে)।
  String _progressDetail = '';

  /// true হলে progress byte-এ (গোনার ধাপ), নাহলে প্রশ্নের সংখ্যায়।
  bool _progressIsBytes = false;

  /// শেষ import-এ বাদ যাওয়া প্রশ্ন — "আবার চেষ্টা" বাটনে শুধু
  /// এগুলোই আবার উঠবে, পুরো ফাইল আবার দিতে হবে না।
  List<Question> _failedQuestions = <Question>[];
  int _failedTotal = 0;
  // ef: 5000 cap-এর বাইরে store না হওয়া failed — retry-তে
  // যাবে না, complete দাবিও হবে না।
  int _failedUnstored = 0;

  @override
  void dispose() {
    _json.dispose();
    super.dispose();
  }

  List<Question> _parse(String text) {
    // BOM/আশপাশের ফাঁকা জায়গা বাদ; array অথবা {"questions":[...]} দুটোই চলবে।
    final String clean = text.replaceFirst('\uFEFF', '').trim();
    final dynamic decoded = jsonDecode(clean);
    final dynamic list = decoded is List
        ? decoded
        : (decoded is Map ? decoded['questions'] : null);
    if (list is! List) {
      throw FormatException(tr(
          'JSON array পাওয়া যায়নি (ফাইলটা প্রশ্নের JSON তো?)',
          'No JSON array found (is this a questions JSON file?)'));
    }
    final List<Question> questions = <Question>[];
    int skipped = 0;
    for (final dynamic e in list) {
      if (e is! Map) {
        skipped++;
        continue;
      }
      final Question q = Question.fromJson(Map<String, dynamic>.from(e));
      if (q.id.isEmpty || q.stem.isEmpty) {
        skipped++;
      } else {
        questions.add(q);
      }
    }
    if (questions.isEmpty) {
      throw FormatException(tr(
          'কোনো প্রশ্ন পাওয়া যায়নি ($skippedটি বাদ গেছে — id/stem নেই)',
          'No questions found ($skipped skipped — missing id/stem)'));
    }
    return questions;
  }

  String _errorText(Object e) {
    if (e is FormatException) {
      return e.message.isEmpty
          ? tr('JSON ঠিকমতো লেখা হয়নি — আবার দেখো',
              'The JSON is not written correctly — check again')
          : e.message;
    }
    if (e is StateError) return e.message;
    return importErrorDetail(e);
  }

  /// একটা JSON লেখা import করে ফলাফলের লাইন ফেরত দেয়।
  /// [offset]/[grandTotal] দিলে একাধিক ফাইলের মোট percent দেখায়।
  Future<String> _importText(
    String label,
    String text, {
    int offset = 0,
    int grandTotal = 0,
  }) async {
    try {
      // Auto split: নিশ্চিত → database, অনিশ্চিত/ভুল → file storage।
      final String clean = text.replaceFirst('\uFEFF', '').trim();
      final dynamic decoded = await compute(_decodeImportJson, clean);
      final dynamic list = decoded is List
          ? decoded
          : (decoded is Map ? decoded['questions'] : null);
      if (list is! List) {
        throw FormatException(tr(
            'JSON array পাওয়া যায়নি (ফাইলটা প্রশ্নের JSON তো?)',
            'No JSON array found (is this a questions JSON file?)'));
      }
      final bool allUncertain = label.toLowerCase().contains('uncertain');
      final List<Question> questions = <Question>[];
      final List<Map<String, dynamic>> uncertain = <Map<String, dynamic>>[];
      int converted = 0;
      int skipped = 0;
      for (final dynamic e in list) {
        if (e is! Map) {
          skipped++;
          continue;
        }
        final Map<String, dynamic> raw = Map<String, dynamic>.from(e);
        if (allUncertain || AuthController.isUncertainRaw(raw)) {
          uncertain.add(raw);
        } else {
          final Question q = Question.fromJson(raw);
          if (q.id.isNotEmpty && q.stem.isNotEmpty) {
            questions.add(q);
          } else {
            skipped++;
          }
        }
        // হাজার হাজার প্রশ্ন একটানা convert নয় — মাঝে UI-কে
        // নিঃশ্বাস নিতে দাও (progress/spinner চলবে)।
        if (++converted % 500 == 0) {
          await Future<void>.delayed(Duration.zero);
        }
      }
      if (questions.isEmpty && uncertain.isEmpty) {
        throw FormatException(
            tr('কোনো প্রশ্ন পাওয়া যায়নি', 'No questions found'));
      }
      final int total =
          grandTotal > 0 ? grandTotal : questions.length + uncertain.length;
      if (mounted) {
        setState(() {
          _progressLabel = label;
          _progressDone = offset;
          _progressTotal = total;
        });
      }
      // Duplicate id count: একই id দুইবার থাকলে শেষটা
      // থাকে (replace) — সংখ্যাটা সৎভাবে জানানো হয়।
      final int uniqueDb = questions.map((Question q) => q.id).toSet().length;
      final int duplicateCount = questions.length - uniqueDb;
      int n = 0;
      Object? dbError;
      List<Question> failedHere = <Question>[];
      if (questions.isNotEmpty) {
        // Batch API: authorBulkImport throw করলে failed
        // তালিকা হারাত (retry বাটনও আসত না) আর uncertain
        // অংশটা উঠতই না। এখন failed store হয়, uncertain
        // সবসময় চেষ্টা হয়।
        try {
          final (int up, List<Question> fail, Object? err) =
              await AuthController.instance.authorBulkImportBatch(
            questions,
            onProgress: (int done) {
              if (mounted) {
                setState(() {
                  _progressDone = offset + done;
                  _progressTotal = total;
                });
              }
            },
          );
          n = up;
          failedHere = fail;
          dbError = err;
        } catch (e) {
          dbError = e;
          failedHere = questions;
        }
      }
      if (failedHere.isNotEmpty) {
        _failedTotal += failedHere.length;
        final int room = 5000 - _failedQuestions.length;
        if (room > 0) {
          _failedQuestions.addAll(failedHere.take(room));
        }
        if (failedHere.length > room) {
          _failedUnstored += failedHere.length - (room > 0 ? room : 0);
        }
      }
      int u = 0;
      Object? uncertainError;
      if (uncertain.isNotEmpty) {
        try {
          u = await AuthController.instance
              .authorImportUncertainRaw(uncertain, origin: label);
        } catch (e) {
          uncertainError = e;
        }
      }
      // সৎ result — skipped/কম ওঠা লুকানো নয়, ✓ শুধু
      // সব উঠলেই।
      final int dbFailed = failedHere.length;
      final int uncertainFailed = uncertain.length - u;
      final StringBuffer line = StringBuffer(tr(
          '$label: ${numStr(n)}টি database-এ, ${numStr(u)}টি অনিশ্চিত file storage-এ উঠেছে',
          '$label: ${numStr(n)} to database, ${numStr(u)} uncertain to file storage'));
      if (duplicateCount > 0) {
        line.write(tr('; ${numStr(duplicateCount)}টি duplicate id (শেষটা থাকে)',
            '; ${numStr(duplicateCount)} duplicate id(s) (last one kept)'));
      }
      if (dbFailed > 0) {
        line.write(tr(
            '; ${numStr(dbFailed)}টি database-এ ওঠেনি — কারণ: '
                '${importErrorDetail(dbError ?? '')} '
                '(নিচের "আবার চেষ্টা" বাটনে শুধু এগুলো আবার উঠবে)',
            '; ${numStr(dbFailed)} did not reach the database — reason: '
                '${importErrorDetail(dbError ?? '')} '
                '(the retry button below re-uploads only these)'));
      }
      if (uncertainFailed > 0) {
        line.write(tr(
            '; ${numStr(uncertainFailed)}টি অনিশ্চিত ওঠেনি'
                '${uncertainError == null ? '' : ' — কারণ: ${importErrorDetail(uncertainError)}'}',
            '; ${numStr(uncertainFailed)} uncertain did not upload'
                '${uncertainError == null ? '' : ' — reason: ${importErrorDetail(uncertainError)}'}'));
      }
      if (skipped > 0) {
        line.write(tr('; ${numStr(skipped)}টি বাদ (id/stem নেই)',
            '; ${numStr(skipped)} skipped (missing id/stem)'));
      }
      if (dbFailed <= 0 && uncertainFailed <= 0 && skipped == 0) {
        line.write(' ✓');
      }
      return line.toString();
    } catch (e) {
      return '$label: ✗ ${_errorText(e)}';
    }
  }

  String _fmtSize(int bytes) {
    if (bytes < 1024) return _bnDigits('$bytes B');
    if (bytes < 1024 * 1024) {
      return _bnDigits('${(bytes / 1024).toStringAsFixed(1)} KB');
    }
    return _bnDigits('${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB');
  }

  void _setProgress({
    required String label,
    required int done,
    required int total,
    String detail = '',
    bool isBytes = false,
  }) {
    if (!mounted) return;
    setState(() {
      _progressLabel = label;
      _progressDone = done;
      _progressTotal = total;
      _progressDetail = detail;
      _progressIsBytes = isBytes;
    });
  }

  /// Web-এ file_picker-এর byte stream প্রতিবার blob URL fetch করে
  /// পড়ে — laptop browser-এ ওই পথ ভেঙে যাচ্ছিল (mobile-এ ঠিক
  /// ছিল)। তাই web-এ ফাইলের bytes একবারই পড়ে memory থেকে
  /// chunk করে দেওয়া হয়। Mobile-এ stream (বড় ফাইল memory-তে
  /// ওঠে না)।
  Stream<List<int>> _fileChunks(PlatformFile file, Uint8List? bytes) async* {
    if (bytes == null) {
      yield* file.readAsByteStream();
      return;
    }
    const int chunk = 64 * 1024;
    for (int start = 0; start < bytes.length; start += chunk) {
      final int end =
          start + chunk > bytes.length ? bytes.length : start + chunk;
      yield Uint8List.sublistView(bytes, start, end);
      // UI যেন জমে না যায়।
      await Future<void>.delayed(Duration.zero);
    }
  }

  /// এক ফাইল একবারই stream করে batch ধরে upload। আগে count
  /// করার জন্য পুরো ফাইল আরেকবার পড়া হতো — বড় ফাইলে percent
  /// অনেকক্ষণ 0%-এর কাছে আটকে থাকত। এখন percent আসল byte
  /// progress (পড়া byte / মোট byte); batch inline upload হয়
  /// বলে byte এগোনো মানেই আগের batch উঠে গেছে। ফেরত ফলাফল।
  Future<String> _importFileStream(
    PlatformFile file,
    int size, {
    required int offsetBytes,
    required int totalBytes,
    Uint8List? bytes,
  }) async {
    final _JsonQuestionScanner scanner = _JsonQuestionScanner();
    int uploaded = 0;
    int skipped = 0;
    int bytesRead = 0;
    final List<Question> batch = <Question>[];
    final List<Map<String, dynamic>> uncertainBatch = <Map<String, dynamic>>[];
    int uncertainUploaded = 0;
    final bool allUncertain = file.name.toLowerCase().contains('uncertain');
    final List<Question> failedHere = <Question>[];
    Object? lastError;
    // ef: uncertain flush fail আলাদা হিসাব — batch হারাবে না।
    int uncertainFailed = 0;
    Object? uncertainError;
    // Duplicate id (শেষটা replace করে) — count জানানো হয়।
    final Set<String> seenIds = <String>{};
    int duplicateCount = 0;
    DateTime lastShow = DateTime.fromMillisecondsSinceEpoch(0);

    void showProgress({bool force = false}) {
      final DateTime now = DateTime.now();
      if (!force && now.difference(lastShow).inMilliseconds < 100) return;
      lastShow = now;
      _setProgress(
        label: file.name,
        done: offsetBytes + bytesRead,
        total: totalBytes,
        detail: tr(
            'ফাইল ${_fmtSize(size)} · এখন পর্যন্ত ${numStr(uploaded)}টি প্রশ্ন উঠেছে',
            'File ${_fmtSize(size)} · ${numStr(uploaded)} questions uploaded so far'),
        isBytes: true,
      );
    }

    Future<void> flushUncertain() async {
      if (uncertainBatch.isEmpty) return;
      final List<Map<String, dynamic>> part =
          List<Map<String, dynamic>>.of(uncertainBatch);
      uncertainBatch.clear();
      try {
        uncertainUploaded += await AuthController.instance
            .authorImportUncertainRaw(part, origin: file.name);
      } catch (e) {
        // ef: throw করে ১টা skipped নয় — পুরো batch-এর
        // হিসাব থাকবে, বাকি ফাইল চলবে।
        uncertainFailed += part.length;
        uncertainError = e;
      }
    }

    Future<void> flush() async {
      if (batch.isEmpty) return;
      final List<Question> part = List<Question>.of(batch);
      batch.clear();
      try {
        final (int up, List<Question> fail, Object? err) =
            await AuthController.instance.authorBulkImportBatch(
          part,
          mergeLocal: false,
          onProgress: (int _) => showProgress(),
        );
        uploaded += up;
        failedHere.addAll(fail);
        if (err != null) lastError = err;
      } catch (e) {
        failedHere.addAll(part);
        lastError = e;
      }
      showProgress(force: true);
      await Future<void>.delayed(Duration.zero);
    }

    showProgress(force: true);
    final Stream<List<int>> counted = _fileChunks(file, bytes).map(
      (List<int> c) {
        bytesRead += c.length;
        return c;
      },
    );
    Object? streamError;
    try {
      // Strict UTF-8: ভাঙা byte চুপচাপ � হয়ে প্রশ্ন নষ্ট
      // করবে না — error জানিয়ে থামবে, হয়ে যাওয়া অংশ থাকবে।
      await for (final String text in const Utf8Decoder().bind(counted)) {
        scanner.feed(text);
        for (final String obj in scanner.takeReady()) {
          try {
            final dynamic decoded = jsonDecode(obj);
            if (decoded is! Map) {
              skipped++;
              continue;
            }
            final Map<String, dynamic> raw = Map<String, dynamic>.from(decoded);
            final String rawId = (raw['id'] ?? '').toString().trim();
            if (rawId.isNotEmpty && !seenIds.add(rawId)) duplicateCount++;
            if (allUncertain || AuthController.isUncertainRaw(raw)) {
              // অনিশ্চিত: database নয়, file storage (auto)।
              uncertainBatch.add(raw);
              if (uncertainBatch.length >= 200) await flushUncertain();
            } else {
              final Question q = Question.fromJson(raw);
              if (q.id.isEmpty || q.stem.isEmpty) {
                skipped++;
              } else {
                batch.add(q);
                if (batch.length >= 50) await flush();
              }
            }
          } catch (_) {
            skipped++;
          }
        }
        showProgress();
        // প্রতি chunk-এর পর UI-কে ছাড়, যাতে percent নড়ে।
        await Future<void>.delayed(Duration.zero);
      }
      scanner.finish();
    } catch (e) {
      streamError = e;
    } finally {
      // Stream/scanner মাঝপথে ভাঙলেও হাতে থাকা batch
      // flush হবে — parse হয়ে যাওয়া প্রশ্ন হারাবে না,
      // failed হলে retry-র জন্য store-ও হবে।
      skipped += scanner.skippedCount;
      await flush();
      await flushUncertain();
    }
    bytesRead = size;
    showProgress(force: true);

    final int count = uploaded +
        uncertainUploaded +
        failedHere.length +
        uncertainFailed +
        skipped;
    int unstoredHere = 0;
    if (failedHere.isNotEmpty) {
      _failedTotal += failedHere.length;
      final int room = 5000 - _failedQuestions.length;
      if (room > 0) {
        _failedQuestions.addAll(failedHere.take(room));
      }
      // ef: cap-এর বাইরেরগুলো unstored হিসেবে থাকবে।
      // ff: এই ফাইলেরটাই আলাদা গোনা (cumulative repeat নয়)।
      if (failedHere.length > room) {
        unstoredHere = failedHere.length - (room > 0 ? room : 0);
        _failedUnstored += unstoredHere;
      }
    }
    final String sizeText = _fmtSize(size);
    if (uploaded == 0 &&
        uncertainUploaded == 0 &&
        failedHere.isEmpty &&
        uncertainFailed == 0) {
      return tr(
          '${file.name} ($sizeText): ✗ কোনো প্রশ্ন পাওয়া যায়নি '
              '(${numStr(skipped)}টি বাদ গেছে — id/stem নেই)'
              '${streamError == null ? '' : ' — ${_errorText(streamError)}'}',
          '${file.name} ($sizeText): ✗ No questions found '
              '(${numStr(skipped)} skipped — missing id/stem)'
              '${streamError == null ? '' : ' — ${_errorText(streamError)}'}');
    }
    final StringBuffer line = StringBuffer(tr(
        '${file.name} ($sizeText): ${numStr(uploaded)}টি database-এ, '
            '${numStr(uncertainUploaded)}টি অনিশ্চিত file storage-এ '
            '(মোট ${numStr(count)})',
        '${file.name} ($sizeText): ${numStr(uploaded)} to database, '
            '${numStr(uncertainUploaded)} uncertain to file storage '
            '(total ${numStr(count)})'));
    if (failedHere.isNotEmpty) {
      line.write(tr(
          '; ${numStr(failedHere.length)}টি ওঠেনি — কারণ: '
              '${importErrorDetail(lastError ?? '')} '
              '(নিচের "আবার চেষ্টা" বাটনে শুধু এগুলো আবার উঠবে)',
          '; ${numStr(failedHere.length)} failed — reason: '
              '${importErrorDetail(lastError ?? '')} '
              '(the retry button below re-uploads only these)'));
    }
    if (uncertainFailed > 0) {
      line.write(tr(
          '; ${numStr(uncertainFailed)}টি অনিশ্চিত ওঠেনি — কারণ: '
              '${importErrorDetail(uncertainError ?? '')}',
          '; ${numStr(uncertainFailed)} uncertain failed — reason: '
              '${importErrorDetail(uncertainError ?? '')}'));
    }
    if (unstoredHere > 0) {
      line.write(tr(
          '; ${numStr(unstoredHere)}টি failed store করা যায়নি (5000 সীমা) — মূল ফাইল আবার import করতে হবে',
          '; ${numStr(unstoredHere)} failed could not be stored (5000 limit) — re-import the original file for those'));
    }
    if (duplicateCount > 0) {
      line.write(tr('; ${numStr(duplicateCount)}টি duplicate id (শেষটা থাকে)',
          '; ${numStr(duplicateCount)} duplicate id(s) (last one kept)'));
    }
    if (skipped > 0) {
      line.write(tr('; ${numStr(skipped)}টি বাদ (id/stem নেই)',
          '; ${numStr(skipped)} skipped (missing id/stem)'));
    }
    if (streamError != null) {
      line.write(tr(
          '; ফাইল পড়া মাঝপথে থেমেছে — ${_errorText(streamError)} '
              '(হয়ে যাওয়া অংশ ওপরে হিসাবমতো উঠেছে)',
          '; reading stopped midway — ${_errorText(streamError)} '
              '(the part already read is counted above)'));
    }
    if (failedHere.isEmpty &&
        uncertainFailed == 0 &&
        skipped == 0 &&
        streamError == null) {
      line.write(' ✓');
    }
    return line.toString();
  }

  /// সরাসরি .json ফাইল বেছে আপলোড (একসাথে কয়েকটা ফাইলও হয়)।
  /// বড় ফাইল একবারই stream করে ওঠে — পুরো ফাইল memory-তে
  /// ওঠে না, percent byte অনুযায়ী আসল। মাঝপথে থামলে একই
  /// ফাইল আবার দিলেই বাকিটা উঠবে (একই id বদলে যায়)।
  Future<void> _pickFiles() async {
    setState(() => _busy = true);
    try {
      final List<PlatformFile> files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: <String>['json'],
      );
      if (files.isEmpty) return;
      // ff: আগের failed/retry তালিকা আগেই মোছা নয় —
      // ভুল ফাইল বাছলেও retry সুযোগ থাকবে; নতুন failed
      // ওটার সঙ্গে যোগ হবে (paste পথের একই নিয়ম)।
      final List<int> sizes = <int>[];
      int totalBytes = 0;
      for (final PlatformFile file in files) {
        final int size = file.lengthSync() ?? await file.length() ?? 0;
        sizes.add(size);
        totalBytes += size;
      }
      int offsetBytes = 0;
      final List<String> fileLines = <String>[];
      for (int i = 0; i < files.length; i++) {
        final PlatformFile file = files[i];
        final int size = sizes[i];
        try {
          final Uint8List? bytes = kIsWeb ? await file.readAsBytes() : null;
          final String line = await _importFileStream(
            file,
            size,
            offsetBytes: offsetBytes,
            totalBytes: totalBytes,
            bytes: bytes,
          );
          fileLines.add(line);
          if (mounted) setState(() => _results.insert(0, line));
        } catch (e) {
          final String line =
              '${file.name} (${_fmtSize(size)}): ✗ ${_errorText(e)}';
          fileLines.add(line);
          if (mounted) {
            setState(() => _results.insert(0, line));
          }
        }
        offsetBytes += size;
      }
      if (mounted) {
        // ef: সৎ শেষ label — সব fail হলে 'হয়ে গেছে ✓' নয়।
        final bool anyOk = fileLines.any((String l) => !l.contains('✗'));
        final bool anyBad = fileLines.any((String l) =>
            l.contains('✗') ||
            l.contains('ওঠেনি') ||
            l.contains('বাদ') ||
            l.contains('failed') ||
            l.contains('skipped'));
        _setProgress(
          label: !anyOk
              ? tr('হয়নি ✗', 'Failed ✗')
              : (anyBad || _failedTotal > 0 || _failedUnstored > 0)
                  ? tr('শেষ হয়েছে — কিছু ওঠেনি',
                      'Finished — some did not upload')
                  : tr('হয়ে গেছে ✓', 'Done ✓'),
          done: totalBytes,
          total: totalBytes,
          detail: !anyOk
              ? tr('কোনো ফাইলই ওঠেনি — নিচে ফলাফল দেখো।',
                  'No file uploaded — see results below.')
              : tr('প্রশ্ন উঠে গেছে; app পেছনে sync করছে।',
                  'Questions uploaded; syncing in the background.'),
          isBytes: true,
        );
      }
      unawaited(AuthController.instance.refreshQuestions(force: true));
    } catch (e) {
      if (mounted) {
        setState(() => _results.insert(0, '✗ ${_errorText(e)}'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// বাদ যাওয়া প্রশ্নগুলোই আবার upload (পুরো ফাইল নয়)।
  Future<void> _retryFailed() async {
    if (_failedQuestions.isEmpty) return;
    setState(() => _busy = true);
    try {
      final List<Question> retry = List<Question>.of(_failedQuestions);
      _failedQuestions = <Question>[];
      _failedTotal = 0;
      // ef: unstored retry-তে যাবে না — হিসাব থেকে যাবে।
      final int unstored = _failedUnstored;
      int processed = 0;
      int uploaded = 0;
      Object? lastError;
      for (int start = 0; start < retry.length; start += 50) {
        final int end = start + 50 > retry.length ? retry.length : start + 50;
        final int base = processed;
        try {
          final (int up, List<Question> fail, Object? err) =
              await AuthController.instance.authorBulkImportBatch(
            retry.sublist(start, end),
            mergeLocal: false,
            onProgress: (int inBatch) {
              _setProgress(
                label: tr('বাদ যাওয়াগুলো আবার উঠছে…', 'Retrying failed…'),
                done: base + inBatch,
                total: retry.length,
              );
            },
          );
          uploaded += up;
          _failedQuestions.addAll(fail);
          _failedTotal += fail.length;
          if (err != null) lastError = err;
        } catch (e) {
          // ff: throw হলে চলতি + বাকি সব batch failed
          // তালিকায় ফেরত — প্রশ্ন হারাবে না।
          lastError = e;
          final List<Question> rest = retry.sublist(start);
          _failedQuestions.addAll(rest);
          _failedTotal += rest.length;
          processed = retry.length;
          break;
        }
        processed = base + (end - start);
        _setProgress(
          label: tr('বাদ যাওয়াগুলো আবার উঠছে…', 'Retrying failed…'),
          done: processed,
          total: retry.length,
        );
      }
      unawaited(AuthController.instance.refreshQuestions(force: true));
      if (mounted) {
        setState(() => _results.insert(
            0,
            _failedQuestions.isEmpty && unstored == 0
                ? tr('আবার চেষ্টা: ${numStr(uploaded)}টি উঠেছে ✓',
                    'Retry: ${numStr(uploaded)} uploaded ✓')
                : _failedQuestions.isEmpty
                    ? tr(
                        'আবার চেষ্টা: ${numStr(uploaded)}টি উঠেছে; '
                            '${numStr(unstored)}টি store করা ছিল না বলে retry হয়নি — মূল ফাইল আবার import করো',
                        'Retry: ${numStr(uploaded)} uploaded; '
                            '${numStr(unstored)} were not stored so not retried — re-import the original file')
                    : tr(
                        'আবার চেষ্টা: ${numStr(uploaded)}টি উঠেছে, '
                            '${numStr(_failedTotal)}টি এখনো ওঠেনি — কারণ: '
                            '${importErrorDetail(lastError ?? '')}',
                        'Retry: ${numStr(uploaded)} uploaded, '
                            '${numStr(_failedTotal)} still failed — reason: '
                            '${importErrorDetail(lastError ?? '')}')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importPaste() async {
    // আগের failed retry তালিকা মোছা নয় — paste-এর failed
    // সেটার সঙ্গে যোগ হবে।
    setState(() => _busy = true);
    final String line =
        await _importText(tr('Paste করা JSON', 'Pasted JSON'), _json.text);
    if (mounted) {
      setState(() {
        _results.insert(0, line);
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          leading: exameliaBackButton(context),
          title: Text(tr('একসাথে প্রশ্ন import (JSON)', 'Bulk import (JSON)')),
          actions: <Widget>[fontSizeTopButton()]),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Text(
            tr(
                'সরাসরি .json ফাইল বেছে আপলোড করো (একসাথে কয়েকটা ফাইলও '
                    'বাছা যাবে; বড় ফাইল — কয়েক দশ MB / কয়েক দশ হাজার '
                    'প্রশ্নও চলবে, app আটকাবে না), অথবা নিচে JSON array '
                    'paste করো। প্রতিটা '
                    'প্রশ্নে থাকবে: id, classNo, division, subject, chapter, '
                    'source, type, stem, options, board, year, answer, '
                    'sourceLabel। একই id থাকলে আগেরটা বদলে যাবে, '
                    'duplicate হবে না।',
                'Pick .json file(s) to upload directly (several at once '
                    'is fine), or paste a JSON array below. Each question '
                    'needs: id, classNo, division, subject, chapter, source, '
                    'type, stem, options, board, year, answer, sourceLabel. '
                    'Same id replaces the old one; no duplicates.'),
            style: TextStyle(color: kMuted, height: 1.45),
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: _busy ? null : _pickFiles,
            icon: const Icon(Icons.file_upload),
            label: Text(_busy
                ? tr('আপলোড হচ্ছে…', 'Uploading…')
                : tr('ফাইল বেছে আপলোড', 'Pick file(s) to upload')),
          ),
          if (_busy && _progressTotal > 0) ...<Widget>[
            const SizedBox(height: 16),
            Builder(builder: (BuildContext context) {
              final double frac =
                  (_progressDone / _progressTotal).clamp(0.0, 1.0);
              final String percent = _bnDigits((frac * 100).toStringAsFixed(1));
              return Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: kSoft,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: kBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            _progressLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontWeight: FontWeight.w700, color: kInk),
                          ),
                        ),
                        Text(
                          '$percent%',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: kPrimary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: frac,
                        minHeight: 12,
                        backgroundColor: kBorder,
                        valueColor: AlwaysStoppedAnimation<Color>(kPrimary),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _progressIsBytes
                          ? tr(
                              '${_fmtSize(_progressDone)} / '
                                  '${_fmtSize(_progressTotal)} হয়েছে',
                              '${_fmtSize(_progressDone)} / '
                                  '${_fmtSize(_progressTotal)} done')
                          : tr(
                              '${numStr(_progressDone)} / ${numStr(_progressTotal)}টি প্রশ্ন উঠেছে',
                              '${numStr(_progressDone)} / ${numStr(_progressTotal)} questions uploaded'),
                      style: TextStyle(color: kMuted, fontSize: 12.5),
                    ),
                    if (_progressDetail.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        _progressDetail,
                        style: TextStyle(color: kMuted, fontSize: 12.5),
                      ),
                    ],
                  ],
                ),
              );
            }),
          ],
          const SizedBox(height: 18),
          TextField(
            controller: _json,
            minLines: 5,
            maxLines: null,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.newline,
            decoration: const InputDecoration(
              hintText: '[{"id":"...","classNo":9,"subject":"গণিত",…}]',
            ),
          ),
          const SizedBox(height: 14),
          OutlinedButton(
            onPressed: _busy ? null : _importPaste,
            child: Text(tr('Paste করা JSON Import করো', 'Import pasted JSON')),
          ),
          if (!_busy && _failedQuestions.isNotEmpty) ...<Widget>[
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: _retryFailed,
              icon: const Icon(Icons.refresh),
              label: Text(_failedUnstored > 0
                  ? tr(
                      'বাদ যাওয়া ${numStr(_failedQuestions.length)}টি আবার চেষ্টা করো (আরো ${numStr(_failedUnstored)}টি store হয়নি — ফাইল আবার import)',
                      'Retry the ${numStr(_failedQuestions.length)} failed (${numStr(_failedUnstored)} more not stored — re-import the file)')
                  : tr(
                      'বাদ যাওয়া ${numStr(_failedQuestions.length)}টি আবার চেষ্টা করো',
                      'Retry the ${numStr(_failedQuestions.length)} failed')),
            ),
          ],
          if (_results.isNotEmpty) ...<Widget>[
            const SizedBox(height: 18),
            Text(tr('ফলাফল', 'Result'),
                style: TextStyle(fontWeight: FontWeight.w800, color: kPrimary)),
            const SizedBox(height: 6),
            ..._results.map(
              (String r) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(r, style: const TextStyle(height: 1.4)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// বড় JSON ফাইলের stream scanner: পুরো ফাইল memory-তে না তুলে,
/// টুকরো টুকরো লেখা থেকে প্রশ্নের object একটা একটা বের করে।
/// ফরম্যাট: [...] অথবা {"questions":[...]}। object নয় এমন
/// element skippedCount-এ যায়। ফাইল অসম্পূর্ণ হলে finish()
/// পরিষ্কার error দেয়।
class _JsonQuestionScanner {
  String _pending = '';
  int _state = 0; // 0 = array খুঁজছি, 1 = array-র ভিতরে, 2 = শেষ
  bool _wrapped = false; // {"questions":[...]} রূপ কিনা
  int objectCount = 0;
  int skippedCount = 0;
  final List<String> _ready = <String>[];
  // ff: incremental scan state — অসম্পূর্ণ element প্রতি
  // chunk-এ শুরু থেকে আবার scan নয় (O(n²) নয়)।
  int _scanPos = 0;
  int _depth = 0;
  bool _inString = false;
  bool _escape = false;
  bool _inElement = false;
  // একটা element-এর ঊর্ধ্বসীমা: এর বড় হলে স্পষ্ট error,
  // সীমাহীন memory নয়।
  static const int _maxElementChars = 16 * 1024 * 1024;

  List<String> takeReady() {
    if (_ready.isEmpty) return const <String>[];
    final List<String> out = List<String>.of(_ready);
    _ready.clear();
    return out;
  }

  void feed(String chunk) {
    if (chunk.isEmpty) return;
    if (_state == 2) {
      _checkTrailing(chunk);
      return;
    }
    _pending += chunk;
    _scan();
    if (_state == 1 && _pending.length > _maxElementChars) {
      throw FormatException(tr(
          'একটা প্রশ্নের আকার অস্বাভাবিক বড় (16 MB-এর বেশি) — ফাইলটা ভাঙা মনে হচ্ছে',
          'One question is unusually large (over 16 MB) — the file looks broken'));
    }
  }

  void _checkTrailing(String chunk) {
    // ff: array শেষের পরের garbage যাচাই। Bare array-র পর
    // শুধু ফাঁকা জায়গা; wrapper-এ closing } (আর তার আগে
    // অন্য field) চলতে পারে বলে সেখানে শুধু দ্বিতীয়
    // top-level array আটকানো হয় না — wrapper-এর বাকি
    // অংশ JSON হিসেবে বৈধ হতে পারে।
    if (_wrapped) return;
    if (chunk.trim().isNotEmpty) {
      throw FormatException(tr(
          'JSON array শেষের পর বাড়তি লেখা আছে — ফাইলটা ঠিক প্রশ্নের JSON তো?',
          'Extra text after the JSON array ends — is this the right questions JSON?'));
    }
  }

  void finish() {
    if (_state == 0) {
      throw FormatException(tr(
          'JSON array পাওয়া যায়নি (ফাইলটা প্রশ্নের JSON তো?)',
          'No JSON array found (is this a questions JSON file?)'));
    }
    if (_state == 1) {
      final String rest = _pending.replaceAll(_eoRe3, '');
      if (rest.isNotEmpty) {
        throw FormatException(tr(
            'ফাইলটা অসম্পূর্ণ/ভাঙা মনে হচ্ছে (শেষের দিকে কাটা?) — '
                'আবার download করে চেষ্টা করো',
            'The file looks incomplete/broken (cut off at the end?) — '
                'download it again and retry'));
      }
      throw FormatException(tr(
          'ফাইলটা অসম্পূর্ণ (JSON array শেষ হয়নি) — আবার download '
              'করে চেষ্টা করো',
          'The file is incomplete (JSON array never ends) — download '
              'it again and retry'));
    }
  }

  void _scan() {
    if (_state == 0) {
      String s = _pending;
      s = s.replaceFirst(_eoRe6, '');
      if (s.isEmpty) {
        _pending = '';
        return;
      }
      if (s.startsWith('[')) {
        _pending = s.substring(1);
        _state = 1;
      } else if (s.startsWith('{')) {
        // ff: metadata 1MB-এর বেশি হলেও বৈধ ফাইল চলবে —
        // "questions" key খুঁজে তার পরের ':'+'[' যাচাই;
        // পাওয়া অংশ ফেলে দিয়ে memory সীমিত রাখা হয়।
        int searchFrom = 0;
        while (true) {
          final int key = s.indexOf('"questions"', searchFrom);
          if (key < 0) {
            // আংশিক key chunk-এর সীমানায় থাকতে পারে —
            // শেষ 32 অক্ষর রেখে বাকি ফেলো।
            _pending = s.length > 32 ? s.substring(s.length - 32) : s;
            // ফেলে দেওয়া অংশে '{' হারালে পরের chunk '{'
            // দিয়ে শুরু নাও হতে পারে — state 0-তেই থাকি,
            // তবে শুরু যাচাই আবার নয়: pending-এর আগে
            // marker রেখে বোঝানো হয় wrapper চলছে।
            if (!_pending.startsWith('{')) _pending = '{$_pending';
            return;
          }
          int i = key + '"questions"'.length;
          while (i < s.length && ' \t\r\n'.contains(s[i])) {
            i++;
          }
          if (i >= s.length) {
            _pending = '{${s.substring(key)}';
            return;
          }
          if (s[i] != ':') {
            searchFrom = key + 1;
            continue;
          }
          i++;
          while (i < s.length && ' \t\r\n'.contains(s[i])) {
            i++;
          }
          if (i >= s.length) {
            _pending = '{${s.substring(key)}';
            return;
          }
          if (s[i] != '[') {
            searchFrom = key + 1;
            continue;
          }
          _pending = s.substring(i + 1);
          _wrapped = true;
          _state = 1;
          break;
        }
      } else {
        throw FormatException(tr(
            'JSON array পাওয়া যায়নি (ফাইলটা প্রশ্নের JSON তো?)',
            'No JSON array found (is this a questions JSON file?)'));
      }
    }
    if (_state != 1) return;
    while (true) {
      if (!_inElement) {
        int i = 0;
        while (i < _pending.length) {
          final int c = _pending.codeUnitAt(i);
          if (c == 0x20 || c == 0x0A || c == 0x0D || c == 0x09 || c == 0x2C) {
            i++;
            continue;
          }
          break;
        }
        if (i >= _pending.length) {
          _pending = '';
          return;
        }
        if (_pending.codeUnitAt(i) == 0x5D) {
          // ']' — array শেষ; বাকি trailing যাচাই।
          final String rest = _pending.substring(i + 1);
          _state = 2;
          _pending = '';
          _checkTrailing(rest);
          return;
        }
        _pending = _pending.substring(i);
        _inElement = true;
        _scanPos = 0;
        _depth = 0;
        _inString = false;
        _escape = false;
      }
      final int end = _scanElement();
      if (end < 0) return; // অসম্পূর্ণ — state মনে আছে
      if (_pending.codeUnitAt(0) == 0x7B) {
        objectCount++;
        _ready.add(_pending.substring(0, end + 1));
      } else {
        skippedCount++;
      }
      _pending = _pending.substring(end + 1);
      _inElement = false;
    }
  }

  /// _pending[0] থেকে element scan, আগের _scanPos/state
  /// থেকে এগিয়ে। শেষ index, অসম্পূর্ণ হলে -1।
  int _scanElement() {
    final String s = _pending;
    for (int i = _scanPos; i < s.length; i++) {
      final int c = s.codeUnitAt(i);
      if (_inString) {
        if (_escape) {
          _escape = false;
        } else if (c == 0x5C) {
          _escape = true;
        } else if (c == 0x22) {
          _inString = false;
          // শুধু string element হলে এখানেই শেষ।
          if (_depth == 0 && s.codeUnitAt(0) == 0x22) {
            _scanPos = i + 1;
            return i;
          }
        }
        continue;
      }
      if (c == 0x22) {
        _inString = true;
      } else if (c == 0x7B || c == 0x5B) {
        _depth++;
      } else if (c == 0x7D || c == 0x5D) {
        if (_depth == 0) {
          _scanPos = i;
          return i - 1;
        }
        _depth--;
        if (_depth == 0) {
          _scanPos = i + 1;
          return i;
        }
      } else if (c == 0x2C && _depth == 0) {
        _scanPos = i;
        return i - 1;
      }
      _scanPos = i + 1;
    }
    _scanPos = s.length;
    return -1;
  }
}

/// পরিচালনা থেকে সরাসরি file storage আপলোড — supabase.com-এ
/// যাওয়া লাগবে না। সূত্রের JSON দিলে class+subject অনুযায়ী
/// ভাগ হয়ে examelia-formulas bucket-এ pack উঠবে; অনিশ্চিত
/// প্রশ্নের JSON দিলে examelia-uncertain bucket-এ যাবে।
class AuthorFileStorageUploadScreen extends StatefulWidget {
  const AuthorFileStorageUploadScreen({super.key});

  @override
  State<AuthorFileStorageUploadScreen> createState() =>
      _AuthorFileStorageUploadScreenState();
}

class _AuthorFileStorageUploadScreenState
    extends State<AuthorFileStorageUploadScreen> {
  final TextEditingController _json = TextEditingController();
  final List<String> _results = <String>[];
  bool _busy = false;
  bool _merge = false;
  String _progress = '';

  @override
  void dispose() {
    _json.dispose();
    super.dispose();
  }

  Future<void> _uploadText(String name, String text) async {
    try {
      if (text.length > 32 * 1024 * 1024) {
        throw StateError(tr('লেখা 32 MB-এর বড় — ভাগ করে দাও',
            'Text is over 32 MB — split it first'));
      }
      final dynamic decoded = await compute(
          _decodeImportJson, text.replaceFirst('\uFEFF', '').trim());
      final List<String> lines =
          await AuthController.instance.authorUploadFileStorageJson(
        decoded,
        origin: name,
        merge: _merge,
        onProgress: (int done, int total, String label) {
          if (mounted) {
            setState(() =>
                _progress = '${numStr(done)}/${numStr(total)} pack · $label');
          }
        },
      );
      if (mounted) {
        setState(() => _results.insertAll(0, <String>[
              '$name:',
              ...lines.map((String l) => '  $l'),
            ]));
      }
    } catch (e) {
      final String msg = e.toString();
      final String hint = (msg.contains('row-level security') ||
              msg.contains('42501') ||
              msg.contains('Unauthorized') ||
              msg.contains('403'))
          ? '\n  → Supabase SQL Editor-এ formulas_storage_setup.sql '
              'আবার Run করো (author আপলোডের অনুমতি ওখানেই আছে)।'
          : '';
      if (mounted) {
        // আসল কারণটা দেখাও (StateError-এর বাংলা বার্তা) —
        // শুধু 'আপলোড হয়নি' বললে বোঝা যায় না কেন।
        final String reason = e is StateError
            ? e.message.toString()
            : tr('আপলোড হয়নি। আবার চেষ্টা করো।',
                'Upload failed. Please try again.');
        setState(() => _results.insert(0, '$name: ✗ $reason$hint'));
      }
    }
  }

  /// Merge OFF = আগের pack পুরোপুরি বদলে যাবে — upload-এর
  /// আগে confirm, ভুল করে বন্ধ থাকলে data হারাবে না।
  Future<bool> _confirmMergeOff() async {
    if (_merge) return true;
    return _confirmAuthorAction(
      context,
      title: tr('Merge বন্ধ আছে — pack বদলে যাবে?',
          'Merge is OFF — replace the pack?'),
      body: tr(
          'Merge বন্ধ থাকায় ওই subject-এর আগের pack পুরোপুরি '
              'বদলে যাবে, আগের data থাকবে না। এভাবেই upload করবে?',
          'With merge off, the existing pack for that subject '
              'will be completely replaced. Upload anyway?'),
      yesLabel: tr('হ্যাঁ, বদলে দাও', 'Yes, replace'),
    );
  }

  Future<void> _pickFiles() async {
    if (!await _confirmMergeOff() || !mounted) return;
    setState(() {
      _busy = true;
      _progress = '';
    });
    try {
      // Web/Android-এ custom .json filter-এ ফাইল ধূসর
      // (select করা যায় না) হতে পারে — তাই any, নাম যাচাই
      // এখানে। Bytes একবারই পড়া (web blob সমস্যা এড়াতে)।
      final List<PlatformFile> files =
          await FilePicker.pickFiles(type: FileType.any);
      for (final PlatformFile file in files) {
        try {
          if (!file.name.toLowerCase().endsWith('.json')) {
            if (mounted) {
              setState(() => _results.insert(
                  0,
                  tr('${file.name}: ✗ শুধু .json ফাইল দাও',
                      '${file.name}: ✗ Only .json files are allowed')));
            }
            continue;
          }
          // ff: আকারের সীমা — পুরো ফাইল memory-তে ওঠে বলে
          // অস্বাভাবিক বড় ফাইলে app মরবে না, স্পষ্ট বার্তা।
          final int fileSize = file.lengthSync() ?? await file.length() ?? 0;
          if (fileSize > 32 * 1024 * 1024) {
            if (mounted) {
              setState(() => _results.insert(
                  0,
                  tr('${file.name}: ✗ ফাইল 32 MB-এর বড় — ভাগ করে দাও',
                      '${file.name}: ✗ File is over 32 MB — split it first')));
            }
            continue;
          }
          final Uint8List bytes = await file.readAsBytes();
          if (bytes.isEmpty) {
            if (mounted) {
              setState(() => _results.insert(
                  0,
                  tr('${file.name}: ✗ ফাইল খালি',
                      '${file.name}: ✗ The file is empty')));
            }
            continue;
          }
          await _uploadText(file.name, utf8.decode(bytes));
        } catch (e) {
          if (mounted) {
            setState(() => _results.insert(
                0,
                tr('${file.name}: ✗ ফাইল পড়া যায়নি। আবার চেষ্টা করো।',
                    '${file.name}: ✗ Could not read the file. Please try again.')));
          }
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _results.insert(
            0,
            tr('✗ ফাইল বাছা যায়নি। আবার চেষ্টা করো।',
                '✗ Could not pick a file. Please try again.')));
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = '';
        });
      }
    }
  }

  Future<void> _uploadPaste() async {
    if (!await _confirmMergeOff() || !mounted) return;
    setState(() => _busy = true);
    await _uploadText(tr('Paste করা JSON', 'Pasted JSON'), _json.text);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          leading: exameliaBackButton(context),
          title: Text(tr('সূত্র / Passage / File storage আপলোড',
              'Formulas / Passage / file storage upload')),
          actions: <Widget>[fontSizeTopButton()]),
      body: _managementColumn(ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Text(
            tr(
                'এখান থেকে সরাসরি আপলোড হবে — supabase.com-এ '
                    'যাওয়া লাগবে না।\n\n'
                    '• সূত্রের JSON (একসাথে সব class-এর এক ফাইল হলেও '
                    'চলবে): নিজে নিজে class+subject অনুযায়ী ভাগ '
                    'হয়ে সূত্রের bucket-এ pack হিসেবে উঠবে।\n'
                    '• Passage JSON (type: passages, Class 6–HSC English 1st): '
                    'chapter/lesson/passage/অর্থ/word meaning/প্রশ্নসহ '
                    'file storage-এ pack উঠবে; merge OFF দিলে আগের pack '
                    'পুরোপুরি বদলে যাবে।\n'
                    '• CQ উত্তর pack (type: cq_answers): সৃজনশীলের '
                    'পূর্ণ উত্তর file storage-এ উঠবে, উত্তর দেখার '
                    'সময় সেখান থেকে load হবে। merge OFF = ওই '
                    'subject-এর আগের CQ উত্তর pack বদলে যাবে, '
                    'merge ON = আগের উত্তরের সাথে মিলিয়ে যোগ হবে। '
                    'এক ফাইলে অনেক বিষয়ও চলবে '
                    '(type: cq_answers_multi, packs: [...]) — '
                    'প্রতি বিষয়ে আলাদা pack উঠবে।\n'
                    '• অনিশ্চিত/ভুল প্রশ্নের JSON: অনিশ্চিত bucket-এ '
                    'যাবে, ভুল/লুকানো তালিকায় দেখাবে।\n'
                    '• নিশ্চিত প্রশ্ন এখানে নয় — সেগুলো প্রশ্ন '
                    'import দিয়ে দাও।',
                'Upload directly from here — no need to open '
                    'supabase.com. Formula JSON is split by '
                    'class+subject into packs; CQ answers: '
                    'cq_answers / cq_answers_multi combined JSON; '
                    'uncertain-question JSON goes to the uncertain bucket.'),
            style: TextStyle(color: kMuted, height: 1.45),
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('আগের pack-এর সাথে মিলিয়ে যোগ করো',
                'Merge with existing pack')),
            subtitle: Text(tr(
                'বন্ধ থাকলে ওই subject-এর pack পুরোপুরি বদলে যাবে',
                'Off = replace that subject pack completely')),
            value: _merge,
            onChanged: _busy ? null : (bool v) => setState(() => _merge = v),
          ),
          const SizedBox(height: 8),
          ElevatedButton.icon(
            onPressed: _busy ? null : _pickFiles,
            icon: const Icon(Icons.functions),
            label: Text(_busy
                ? tr('আপলোড হচ্ছে…', 'Uploading…')
                : tr('JSON ফাইল বেছে আপলোড', 'Pick JSON file(s) to upload')),
          ),
          if (_progress.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            Text(_progress, style: TextStyle(color: kMuted, fontSize: 13)),
          ],
          const SizedBox(height: 18),
          TextField(
            controller: _json,
            minLines: 5,
            maxLines: null,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.newline,
            decoration: const InputDecoration(
              hintText:
                  '{"type":"formulas"} / {"type":"cq_answers_multi","packs":[…]}',
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: _busy ? null : _uploadPaste,
            child: Text(tr('Paste করা JSON আপলোড করো', 'Upload pasted JSON')),
          ),
          if (_results.isNotEmpty) ...<Widget>[
            const SizedBox(height: 18),
            for (final String line in _results)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(line, style: const TextStyle(height: 1.4)),
              ),
          ],
        ],
      )),
    );
  }
}

/// User তালিকা (পরিচালনা): search + user-wise Premium toggle
/// (er) + পরিচালক করা/সরানো। Premium দিলে ওই user পুরো-বিষয়
/// সূত্র (free ২) ও সব-অধ্যায় Grammar Note (free ৩) সীমা ছাড়াই
/// download করতে পারবে; সরালে আগের free হিসাবই চলবে। আসল
/// যাচাই server-এ (is_author RPC) — এই screen শুধু পরিচালনাই
/// দেখতে পায়, সাধারণ user-এর কাছে আসেই না।
class AuthorUsersScreen extends StatefulWidget {
  const AuthorUsersScreen({super.key});
  @override
  State<AuthorUsersScreen> createState() => _AuthorUsersScreenState();
}

class _AuthorUsersScreenState extends State<AuthorUsersScreen> {
  List<Map<String, dynamic>> _users = <Map<String, dynamic>>[];
  bool _loading = true;
  String _query = '';
  bool _premiumOnly = false;
  // Toggle চলমান user-রা: double-tap-এ দুটো বিপরীত
  // toggle একসঙ্গে চলবে না।
  final Set<String> _toggling = <String>{};
  final Set<String> _premiumToggling = <String>{};
  int _loadGen = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final int gen = ++_loadGen;
    if (mounted) setState(() => _loading = true);
    try {
      final List<Map<String, dynamic>> rows =
          await AuthController.instance.authorUsers();
      if (gen != _loadGen) return;
      _users = rows;
    } catch (e) {
      if (gen == _loadGen && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyAuthError(e))));
      }
    }
    if (gen == _loadGen && mounted) setState(() => _loading = false);
  }

  bool get _premiumReady =>
      _users.isNotEmpty &&
      _users.every((Map<String, dynamic> u) => u['premium_ready'] != false);

  List<Map<String, dynamic>> get _visible {
    final String q = _query.trim().toLowerCase();
    return _users.where((Map<String, dynamic> u) {
      if (_premiumOnly && u['is_premium'] != true) return false;
      if (q.isEmpty) return true;
      final String hay =
          '${u['name'] ?? ''} ${u['email'] ?? ''} ${u['username'] ?? ''}'
              .toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  /// Premium toggle সঙ্গে সঙ্গে (optimistic): switch তখনই
  /// বদলায়, server fail হলে আগের অবস্থায় ফিরে যায়। User-এর
  /// app পরের download check-এই নতুন অবস্থা পাবে।
  // feature-wise: 'formula' = পুরো-বিষয় সূত্র, 'grammar' =
  // সব-অধ্যায় Grammar Note — একটা দিলে অন্যটা নিজে থেকে নয়।
  Future<void> _togglePremium(
      Map<String, dynamic> u, String feature, bool premium) async {
    final String uid = u['id'].toString();
    final String key = 'premium_$feature';
    if (!_premiumToggling.add('$uid|$feature')) return;
    final bool old = u[key] == true;
    setState(() {
      u[key] = premium;
      u['is_premium'] =
          u['premium_formula'] == true || u['premium_grammar'] == true;
    });
    try {
      await AuthController.instance.authorSetPremium(uid, feature, premium);
      for (final Map<String, dynamic> cur in _users) {
        if (cur['id'].toString() == uid) {
          cur[key] = premium;
          cur['is_premium'] =
              cur['premium_formula'] == true || cur['premium_grammar'] == true;
        }
      }
      if (mounted) {
        final String who = (u['name'] ?? '').toString().isEmpty
            ? '${u['email']}'
            : '${u['name']}';
        final String featureLabel = feature == 'grammar'
            ? tr('Grammar Note (সব অধ্যায়)', 'Grammar Note (all chapters)')
            : feature == 'screenshot'
                ? tr('Screenshot access', 'Screenshot access')
                : tr('সূত্র (পুরো বিষয়)', 'Formulas (whole subject)');
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(feature == 'screenshot'
                ? (premium
                    ? tr('$who এখন screenshot নিতে পারবে',
                        '$who can now take screenshots')
                    : tr('$who-এর screenshot access সরানো হয়েছে',
                        'Screenshot access removed for $who'))
                : premium
                    ? tr('$who-এর $featureLabel Premium চালু — download সীমা ছাড়া',
                        '$featureLabel Premium on for $who — unlimited downloads')
                    : tr(
                        '$who-এর $featureLabel Premium সরানো হয়েছে — আগের free সীমা চলবে',
                        '$featureLabel Premium removed for $who — free limits apply again'))));
      }
    } catch (e) {
      for (final Map<String, dynamic> cur in _users) {
        if (cur['id'].toString() == uid) {
          cur[key] = old;
          cur['is_premium'] =
              cur['premium_formula'] == true || cur['premium_grammar'] == true;
        }
      }
      if (mounted) {
        setState(() {
          u[key] = old;
          u['is_premium'] =
              u['premium_formula'] == true || u['premium_grammar'] == true;
        });
        final String msg = e.toString();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(msg.contains('examelia_author_set_premium') ||
                    msg.contains('PGRST202') ||
                    msg.contains('does not exist')
                ? tr(
                    'Premium চালু হয়নি — Supabase-এ examelia-premium-users-run-once.sql একবার Run করো',
                    'Premium is not set up — run examelia-premium-users-run-once.sql once in Supabase')
                : friendlyAuthError(e))));
      }
    } finally {
      _premiumToggling.remove('$uid|$feature');
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final String myId = AuthController.instance.profile?.id ?? '';
    final List<Map<String, dynamic>> visible = _visible;
    final int premiumCount = _users
        .where((Map<String, dynamic> u) => u['is_premium'] == true)
        .length;
    return Scaffold(
      appBar: AppBar(
          leading: exameliaBackButton(context),
          title:
              Text(tr('User, Premium ও পরিচালক', 'Users, Premium & managers')),
          actions: <Widget>[
            fontSizeTopButton(),
            IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
          ]),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _managementColumn(
              Column(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
                    child: TextField(
                      onChanged: (String v) => setState(() => _query = v),
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search),
                        hintText: tr('নাম, email বা username দিয়ে খোঁজো',
                            'Search by name, email or username'),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 2, 14, 6),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            tr('মোট ${_bnDigits('${_users.length}')} user · Premium ${_bnDigits('$premiumCount')} জন',
                                '${_users.length} users · $premiumCount Premium'),
                            style: TextStyle(color: kMuted, fontSize: 13),
                          ),
                        ),
                        FilterChip(
                          label: Text(tr('শুধু Premium', 'Premium only')),
                          selected: _premiumOnly,
                          onSelected: (bool v) =>
                              setState(() => _premiumOnly = v),
                        ),
                      ],
                    ),
                  ),
                  if (_users.isNotEmpty && !_premiumReady)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                      child: Card(
                        child: ListTile(
                          leading: Icon(Icons.info_outline, color: kAmber),
                          title: Text(tr('Premium এখনো চালু হয়নি',
                              'Premium is not set up yet')),
                          subtitle: Text(tr(
                              'Supabase-এ examelia-premium-users-run-once.sql একবার Run করলেই toggle কাজ করবে।',
                              'Run examelia-premium-users-run-once.sql once in Supabase to enable the toggle.')),
                        ),
                      ),
                    ),
                  Expanded(
                    child: visible.isEmpty
                        ? Center(
                            child: Text(
                              _users.isEmpty
                                  ? tr('কোনো user পাওয়া যায়নি',
                                      'No users found')
                                  : tr('খোঁজে মিলে এমন user নেই',
                                      'No user matches the search'),
                              style: TextStyle(color: kMuted),
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                            itemCount: visible.length,
                            itemBuilder: (BuildContext context, int i) {
                              final Map<String, dynamic> u = visible[i];
                              final bool isAuthor = u['is_author'] == true;
                              final bool isPremium = u['is_premium'] == true;
                              final bool isMe = u['id'].toString() == myId;
                              final String who =
                                  (u['name'] ?? '').toString().isEmpty
                                      ? '${u['email']}'
                                      : '${u['name']}';
                              return Card(
                                child: Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(12, 8, 8, 4),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Row(
                                        children: <Widget>[
                                          CircleAvatar(
                                            backgroundColor: kAmberSoft,
                                            child: Icon(
                                                isAuthor
                                                    ? Icons.verified
                                                    : isPremium
                                                        ? Icons
                                                            .workspace_premium
                                                        : Icons.person_outline,
                                                color: kPrimary),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: <Widget>[
                                                Text(who,
                                                    style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.w800)),
                                                Text(
                                                  '${u['email']}'
                                                  '${(u['username'] ?? '').toString().isEmpty ? '' : ' • @${u['username']}'}'
                                                  '${isAuthor ? tr(' • পরিচালক', ' • Manager') : ''}'
                                                  '${isPremium ? tr(' • Premium', ' • Premium') : ''}'
                                                  '${isMe ? tr(' • তুমি', ' • You') : ''}',
                                                  style: TextStyle(
                                                      color: kMuted,
                                                      fontSize: 12.5),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                      for (final (
                                            String feature,
                                            String labelBn,
                                            String labelEn
                                          ) in <(String, String, String)>[
                                        (
                                          'formula',
                                          'Premium: সূত্র পুরো বিষয় download সীমা ছাড়া',
                                          'Premium: unlimited whole-subject formula downloads'
                                        ),
                                        (
                                          'screenshot',
                                          'Screenshot নেওয়ার access',
                                          'Screenshot access'
                                        ),
                                        (
                                          'grammar',
                                          'Premium: Grammar Note সব অধ্যায় download সীমা ছাড়া',
                                          'Premium: unlimited all-chapter Grammar Note downloads'
                                        ),
                                      ])
                                        Row(
                                          children: <Widget>[
                                            Icon(
                                                Icons
                                                    .workspace_premium_outlined,
                                                size: 20,
                                                color: u['premium_$feature'] ==
                                                        true
                                                    ? kAmber
                                                    : kMuted),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                tr(labelBn, labelEn),
                                                style: const TextStyle(
                                                    fontSize: 13),
                                              ),
                                            ),
                                            Switch(
                                              value:
                                                  u['premium_$feature'] == true,
                                              onChanged: !_premiumReady ||
                                                      _premiumToggling.contains(
                                                          '${u['id']}|$feature')
                                                  ? null
                                                  : (bool v) => _togglePremium(
                                                      u, feature, v),
                                            ),
                                          ],
                                        ),
                                      if (!isMe)
                                        Align(
                                          alignment: Alignment.centerRight,
                                          child: TextButton(
                                            onPressed: _toggling.contains(
                                                    u['id'].toString())
                                                ? null
                                                : () async {
                                                    final String uid =
                                                        u['id'].toString();
                                                    // Confirm: পরিচালক করা/সরানো
                                                    // এক tap-এ হবে না।
                                                    final bool ok =
                                                        await _confirmAuthorAction(
                                                      context,
                                                      title: isAuthor
                                                          ? tr('পরিচালক সরাবে?',
                                                              'Remove manager?')
                                                          : tr('পরিচালক করবে?',
                                                              'Make manager?'),
                                                      body: isAuthor
                                                          ? tr(
                                                              '$who আর পরিচালনা screen '
                                                                  'ব্যবহার করতে পারবে না।',
                                                              '$who will no longer be able '
                                                                  'to use the management screen.')
                                                          : tr(
                                                              '$who পরিচালনা screen-এর '
                                                                  'সব ক্ষমতা পাবে (import, '
                                                                  'edit, delete)।',
                                                              '$who will get full management '
                                                                  'access (import, edit, delete).'),
                                                      yesLabel: isAuthor
                                                          ? tr('হ্যাঁ, সরাও',
                                                              'Yes, remove')
                                                          : tr(
                                                              'হ্যাঁ, পরিচালক করো',
                                                              'Yes, make manager'),
                                                    );
                                                    if (!ok || !mounted) {
                                                      return;
                                                    }
                                                    if (!_toggling.add(uid)) {
                                                      return;
                                                    }
                                                    if (mounted) {
                                                      setState(() {});
                                                    }
                                                    try {
                                                      await AuthController
                                                          .instance
                                                          .authorSetAuthor(
                                                              uid, !isAuthor);
                                                      await _load();
                                                    } catch (e) {
                                                      if (mounted) {
                                                        ScaffoldMessenger.of(
                                                                context)
                                                            .showSnackBar(SnackBar(
                                                                content: Text(
                                                                    friendlyAuthError(
                                                                        e))));
                                                      }
                                                    } finally {
                                                      _toggling.remove(uid);
                                                      if (mounted) {
                                                        setState(() {});
                                                      }
                                                    }
                                                  },
                                            child: Text(isAuthor
                                                ? tr('পরিচালক সরাও',
                                                    'Remove manager')
                                                : tr('পরিচালক করো',
                                                    'Make manager')),
                                          ),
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
            ),
    );
  }
}

/// নোটিশ (akter 2026-12-29): লেখা + শুরু/শেষ তারিখ-সময়
/// (বা কত দিন), সময়ের মধ্যে Home-এ সবার বড় highlighted।
/// Edit/delete এখানেই; অধিকার server RLS (is_author)।
class AuthorNoticeScreen extends StatefulWidget {
  const AuthorNoticeScreen({super.key});
  @override
  State<AuthorNoticeScreen> createState() => _AuthorNoticeScreenState();
}

class _AuthorNoticeScreenState extends State<AuthorNoticeScreen> {
  final TextEditingController _body = TextEditingController();
  DateTime _start = DateTime.now();
  DateTime _end = DateTime.now().add(const Duration(days: 3));
  String? _editId;
  List<Map<String, dynamic>> _rows = <Map<String, dynamic>>[];
  bool _loading = true;
  bool _saving = false;
  String? _deletingId;
  String? _error;

  bool get _busy => _saving || _deletingId != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _load({bool afterSave = false}) async {
    try {
      final List<Map<String, dynamic>> rows =
          await AuthController.instance.authorNotices();
      if (mounted) {
        setState(() {
          _rows = rows;
          _loading = false;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = afterSave
              ? tr(
                  'নোটিশ সেভ হয়েছে, কিন্তু তালিকা refresh হয়নি — আবার দিও না (duplicate হবে), refresh চাপো।',
                  'Notice saved, but the list did not refresh — do not add it again (duplicate); tap refresh.')
              : tr(
                  'নোটিশের SQL এখনো Run হয়নি বা ইন্টারনেট নেই। SQL Run করে আবার আসো।',
                  'Notice SQL not run yet, or no internet. Run the SQL and come back.');
        });
      }
    }
  }

  String _fmt(DateTime d) => _bnDigits(
      '${d.day}/${d.month}/${d.year}  ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}');

  Future<DateTime?> _pick(DateTime initial) async {
    // eb: initialDate range-এর বাইরে হলে (পুরনো নোটিশ
    // edit) showDatePicker assert/crash করত — clamp।
    final DateTime first = DateTime.now().subtract(const Duration(days: 365));
    final DateTime last = DateTime.now().add(const Duration(days: 3650));
    final DateTime clamped = initial.isBefore(first)
        ? first
        : initial.isAfter(last)
            ? last
            : initial;
    final DateTime? date = await showDatePicker(
      context: context,
      initialDate: clamped,
      firstDate: first,
      lastDate: last,
    );
    if (date == null || !mounted) return null;
    final TimeOfDay? time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  Future<void> _save() async {
    if (_busy) return;
    if (_body.text.trim().isEmpty) {
      setState(() => _error =
          tr('নোটিশের লেখা দাও।', 'Write the notice text first.'));
      return;
    }
    if (!_end.isAfter(_start)) {
      setState(() => _error = tr('শেষের সময় শুরুর পরে হতে হবে।',
          'End time must be after start time.'));
      return;
    }
    // ef: snapshot — save চলাকালে edit করলে নতুন লেখা
    // success-এ clear হবে না।
    final String snapBody = _body.text.trim();
    final String? snapEditId = _editId;
    final DateTime snapStart = _start;
    final DateTime snapEnd = _end;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await AuthController.instance.authorSaveNotice(
          id: snapEditId, body: snapBody, startsAt: snapStart, endsAt: snapEnd);
      if (_body.text == snapBody) _body.clear();
      if (_editId == snapEditId) _editId = null;
      // তারিখও reset: পুরনো edit-এর তারিখ থেকে গেলে পরের
      // নতুন নোটিশ ভুল সময়ে যেত। Save চলাকালে তারিখ
      // বদলে থাকলে সেটা ছোঁয়া নয়।
      if (_start == snapStart && _end == snapEnd) {
        _start = DateTime.now();
        _end = _start.add(const Duration(days: 3));
      }
      await _load(afterSave: true);
    } catch (e) {
      if (mounted) {
        setState(() => _error = tr('সেভ হয়নি — SQL Run হয়েছে কিনা দেখো।',
            'Could not save — check the SQL was run.'));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: exameliaBackButton(context),
        title: Text(tr('নোটিশ', 'Notice')),
        actions: <Widget>[
          IconButton(
              icon: const Icon(Icons.refresh), onPressed: _busy ? null : _load),
        ],
      ),
      body: _managementColumn(
        ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            if (_error != null)
              Card(
                child: ListTile(
                  leading: Icon(Icons.error_outline, color: kAmber),
                  title: Text(_error!),
                ),
              ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                        _editId == null
                            ? tr('নতুন নোটিশ', 'New notice')
                            : tr('নোটিশ বদলাও', 'Edit notice'),
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: kInk)),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _body,
                      minLines: 2,
                      maxLines: 6,
                      decoration: InputDecoration(
                        hintText: tr('নোটিশের লেখা…', 'Notice text…'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        OutlinedButton.icon(
                          icon: const Icon(Icons.play_arrow_rounded),
                          label:
                              Text('${tr('শুরু', 'Start')}: ${_fmt(_start)}'),
                          onPressed: _busy
                              ? null
                              : () async {
                                  final DateTime? v = await _pick(_start);
                                  if (v != null && mounted) {
                                    setState(() => _start = v);
                                  }
                                },
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.stop_rounded),
                          label: Text('${tr('শেষ', 'End')}: ${_fmt(_end)}'),
                          onPressed: _busy
                              ? null
                              : () async {
                                  final DateTime? v = await _pick(_end);
                                  if (v != null && mounted) {
                                    setState(() => _end = v);
                                  }
                                },
                        ),
                        for (final int d in <int>[1, 3, 7, 15, 30])
                          ChoiceChip(
                            label: Text(tr('${numStr(d)} দিন', '$d days')),
                            selected: false,
                            onSelected: _busy
                                ? null
                                : (_) => setState(
                                    () => _end = _start.add(Duration(days: d))),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: FilledButton.icon(
                            icon: const Icon(Icons.campaign_rounded),
                            label: Text(_saving
                                ? tr('সেভ হচ্ছে…', 'Saving…')
                                : tr('নোটিশ দাও', 'Publish notice')),
                            onPressed: _saving ? null : _save,
                          ),
                        ),
                        if (_editId != null) ...<Widget>[
                          const SizedBox(width: 8),
                          OutlinedButton(
                            onPressed: _busy
                                ? null
                                : () => setState(() {
                                      _editId = null;
                                      _body.clear();
                                      _start = DateTime.now();
                                      _end =
                                          _start.add(const Duration(days: 3));
                                    }),
                            child: Text(tr('বাতিল', 'Cancel')),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Center(child: CircularProgressIndicator())
            else if (_rows.isEmpty)
              Text(tr('কোনো নোটিশ নেই।', 'No notices.'),
                  style: TextStyle(color: kMuted))
            else
              for (final Map<String, dynamic> r in _rows)
                Card(
                  child: ListTile(
                    leading: Icon(Icons.campaign_rounded, color: kNotice),
                    title: Text('${r['body'] ?? ''}',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(() {
                      final DateTime? st =
                          DateTime.tryParse('${r['starts_at']}')?.toLocal();
                      final DateTime? en =
                          DateTime.tryParse('${r['ends_at']}')?.toLocal();
                      if (st == null || en == null) {
                        return tr('তারিখ পড়া যায়নি — edit করা যাবে না',
                            'Date could not be read — cannot edit');
                      }
                      return '${_fmt(st)} → ${_fmt(en)}';
                    }()),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        IconButton(
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: _busy
                              ? null
                              : () {
                                  final DateTime? st = DateTime.tryParse(
                                          '${r['starts_at']}')
                                      ?.toLocal();
                                  final DateTime? en =
                                      DateTime.tryParse('${r['ends_at']}')
                                          ?.toLocal();
                                  if (st == null || en == null) {
                                    setState(() => _error = tr(
                                        'এই নোটিশের তারিখ পড়া যায়নি — edit আটকানো হলো, আসল তারিখ বদলাবে না।',
                                        'This notice date could not be read — editing blocked so the real date is not overwritten.'));
                                    return;
                                  }
                                  setState(() {
                                    _editId = '${r['id']}';
                                    _body.text = '${r['body'] ?? ''}';
                                    _start = st;
                                    _end = en;
                                  });
                                },
                        ),
                        IconButton(
                          icon: _deletingId == '${r['id']}'
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2))
                              : Icon(Icons.delete_outline, color: kBad),
                          onPressed: _busy
                              ? null
                              : () async {
                                  final bool? yes = await showDialog<bool>(
                                    context: context,
                                    builder: (BuildContext c) => AlertDialog(
                                      title: Text(tr('নোটিশ মুছবে?',
                                          'Delete this notice?')),
                                      actions: <Widget>[
                                        TextButton(
                                            onPressed: () =>
                                                Navigator.pop(c, false),
                                            child: Text(tr('না', 'No'))),
                                        FilledButton(
                                            onPressed: () =>
                                                Navigator.pop(c, true),
                                            child: Text(tr('মুছো', 'Delete'))),
                                      ],
                                    ),
                                  );
                                  if (yes == true && mounted) {
                                    // eb: delete fail হলে crash নয়,
                                    // বার্তা দেখাবে। Busy guard:
                                    // delete চলাকালে edit/save/
                                    // আরেক delete বন্ধ।
                                    setState(() => _deletingId = '${r['id']}');
                                    try {
                                      await AuthController.instance
                                          .authorDeleteNotice('${r['id']}');
                                      await _load();
                                    } catch (_) {
                                      if (mounted) {
                                        setState(() => _error = tr(
                                            'নোটিশ মোছা হয়নি — ইন্টারনেট দেখে আবার চেষ্টা করো।',
                                            'Could not delete the notice — check internet and try again.'));
                                      }
                                    } finally {
                                      if (mounted) {
                                        setState(() => _deletingId = null);
                                      }
                                    }
                                  }
                                },
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

/// ej: Firestore-এ প্রশ্ন / translation import (JSON ফাইল বা paste),
/// আর translation fetch করে দেখা। REST batch commit
/// (firestore_service.dart); API key না থাকলে স্পষ্ট বার্তা, কিছু
/// upload হবে না। File storage এখানে নেই (শুধু Supabase tab)।
class AuthorFirestoreImportScreen extends StatefulWidget {
  const AuthorFirestoreImportScreen({super.key, required this.translations});

  /// true = translations collection, false = questions_new।
  final bool translations;

  @override
  State<AuthorFirestoreImportScreen> createState() =>
      _AuthorFirestoreImportScreenState();
}

class _AuthorFirestoreImportScreenState
    extends State<AuthorFirestoreImportScreen> {
  final TextEditingController _json = TextEditingController();
  final FirestoreService _firestore = FirestoreService();
  bool _busy = false;
  int _progressDone = 0;
  int _progressTotal = 0;
  String _progressLabel = '';
  final List<String> _results = <String>[];

  /// Fetch করা translation (শুধু translation mode-এ)।
  List<Map<String, dynamic>>? _fetched;

  String get _collection => widget.translations
      ? kFirestoreTranslationsCollection
      : kFirestoreQuestionsCollection;

  @override
  void dispose() {
    _json.dispose();
    super.dispose();
  }

  Future<String> _importText(String label, String text) async {
    try {
      if (text.length > 32 * 1024 * 1024) {
        throw FormatException(tr('লেখা 32 MB-এর বড় — ভাগ করে দাও',
            'Text is over 32 MB — split it first'));
      }
      final String clean = text.replaceFirst('\uFEFF', '').trim();
      // বড় JSON main thread আটকাবে না — আগের import-এর মতোই।
      final dynamic decoded = await compute(_decodeImportJson, clean);
      dynamic list = decoded;
      if (decoded is Map) {
        list = decoded['questions'] ??
            decoded['translations'] ??
            decoded['items'] ??
            decoded['data'];
      }
      if (list is! List) {
        throw FormatException(tr(
            'JSON array পাওয়া যায়নি (ফাইলটা ঠিক JSON তো?)',
            'No JSON array found (is this the right JSON file?)'));
      }
      final List<Map<String, dynamic>> items = <Map<String, dynamic>>[];
      int nonMap = 0;
      for (final dynamic e in list) {
        if (e is Map) {
          items.add(Map<String, dynamic>.from(e));
        } else {
          nonMap++;
        }
      }
      if (items.isEmpty) {
        throw FormatException(tr('কোনো item পাওয়া যায়নি', 'No items found'));
      }
      if (mounted) {
        setState(() {
          _progressLabel = label;
          _progressDone = 0;
          _progressTotal = items.length;
        });
      }
      final FirestoreImportResult r = widget.translations
          ? await _firestore.importTranslations(items,
              onProgress: (int done, int total) {
              if (mounted) {
                setState(() {
                  _progressDone = done;
                  _progressTotal = total;
                });
              }
            })
          : await _firestore.importQuestions(items,
              onProgress: (int done, int total) {
              if (mounted) {
                setState(() {
                  _progressDone = done;
                  _progressTotal = total;
                });
              }
            });
      final StringBuffer line = StringBuffer(tr(
          '$label: ${numStr(r.written)}টি Firestore "$_collection"-এ উঠেছে',
          '$label: ${numStr(r.written)} uploaded to Firestore "$_collection"'));
      if (r.duplicateIds > 0) {
        line.write(tr('; ${numStr(r.duplicateIds)}টি duplicate id (শেষটা থাকে)',
            '; ${numStr(r.duplicateIds)} duplicate id(s) (last one kept)'));
      }
      final int skipped = r.skipped + nonMap;
      if (skipped > 0) {
        line.write(tr('; ${numStr(skipped)}টি বাদ (id নেই / ঠিক item নয়)',
            '; ${numStr(skipped)} skipped (missing id / not an item)'));
      }
      if (skipped == 0) line.write(' ✓');
      return line.toString();
    } catch (e) {
      return '$label: ✗ ${_friendlyAuthorError(e)}';
    }
  }

  Future<void> _pickFiles() async {
    setState(() => _busy = true);
    try {
      // FileType.any: custom .json filter-এ web/Android-এ
      // ফাইল ধূসর (select হয় না) হতে পারে — নাম যাচাই এখানে।
      final List<PlatformFile> files =
          await FilePicker.pickFiles(type: FileType.any);
      for (final PlatformFile file in files) {
        // Per-file try: একটা ফাইল ভাঙা হলে বাকিগুলো থামবে না।
        try {
          if (!file.name.toLowerCase().endsWith('.json')) {
            if (mounted) {
              setState(() => _results.insert(
                  0,
                  tr('${file.name}: ✗ শুধু .json ফাইল দাও',
                      '${file.name}: ✗ Only .json files are allowed')));
            }
            continue;
          }
          // ff: আকারের সীমা (পুরো ফাইল memory-তে ওঠে)।
          final int fileSize = file.lengthSync() ?? await file.length() ?? 0;
          if (fileSize > 32 * 1024 * 1024) {
            if (mounted) {
              setState(() => _results.insert(
                  0,
                  tr('${file.name}: ✗ ফাইল 32 MB-এর বড় — ভাগ করে দাও',
                      '${file.name}: ✗ File is over 32 MB — split it first')));
            }
            continue;
          }
          String text;
          final Uint8List? bytes = await file.readAsBytes();
          if (bytes != null) {
            text = utf8.decode(bytes);
          } else {
            final BytesBuilder bb = BytesBuilder();
            await for (final List<int> chunk in file.readAsByteStream()) {
              bb.add(chunk);
            }
            text = utf8.decode(bb.takeBytes());
          }
          final String line = await _importText(file.name, text);
          if (mounted) setState(() => _results.insert(0, line));
        } catch (e) {
          if (mounted) {
            setState(() => _results.insert(
                0, '${file.name}: ✗ ${_friendlyAuthorError(e)}'));
          }
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _results.insert(0, '✗ ${_friendlyAuthorError(e)}'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importPaste() async {
    setState(() => _busy = true);
    final String line =
        await _importText(tr('Paste করা JSON', 'Pasted JSON'), _json.text);
    if (mounted) {
      setState(() {
        _results.insert(0, line);
        _busy = false;
      });
    }
  }

  Future<void> _fetchTranslations() async {
    setState(() => _busy = true);
    try {
      final List<Map<String, dynamic>> rows =
          await _firestore.fetchTranslations(limit: 1000);
      if (mounted) {
        setState(() {
          _fetched = rows;
          _results.insert(
              0,
              tr(
                  'Firestore "$_collection" থেকে ${numStr(rows.length)}টি '
                      'translation এসেছে${rows.length >= 1000 ? ' (প্রথম ১০০০টি)' : ''} ✓',
                  'Fetched ${numStr(rows.length)} translation(s) from '
                      'Firestore "$_collection"'
                      '${rows.length >= 1000 ? ' (first 1000)' : ''} ✓'));
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _results.insert(0, '✗ ${_friendlyAuthorError(e)}'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _translationTitle(Map<String, dynamic> t) {
    final String a =
        '${t['source'] ?? t['en'] ?? t['english'] ?? t['key'] ?? t['id'] ?? t['_docId'] ?? ''}'
            .trim();
    return a.isEmpty ? '(?)' : a;
  }

  String _translationSub(Map<String, dynamic> t) {
    final String b =
        '${t['bn'] ?? t['bangla'] ?? t['translation'] ?? t['meaning'] ?? ''}'
            .trim();
    final String id = '${t['_docId'] ?? t['id'] ?? ''}'.trim();
    return <String>[if (b.isNotEmpty) b, if (id.isNotEmpty) 'id: $id']
        .join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final bool configured = FirestoreService.isConfigured;
    return Scaffold(
      appBar: AppBar(
        leading: exameliaBackButton(context),
        title: Text(widget.translations
            ? tr('Translation (Firestore)', 'Translation (Firestore)')
            : tr('প্রশ্ন import — Firestore', 'Import questions — Firestore')),
        actions: <Widget>[fontSizeTopButton()],
      ),
      body: _managementColumn(
        ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            if (!configured)
              Card(
                child: ListTile(
                  leading: Icon(Icons.cloud_off_outlined, color: kAmber),
                  title: Text(tr('Firestore API key বসানো হয়নি',
                      'Firestore API key is not set')),
                  subtitle: Text(
                    tr(FirestoreService.missingApiKeyBn,
                        FirestoreService.missingApiKeyEn),
                    style: TextStyle(height: 1.4, color: kBad),
                  ),
                ),
              ),
            const SizedBox(height: 10),
            Text(
              widget.translations
                  ? tr(
                      'Translation JSON ফাইল বেছে আপলোড করো, অথবা নিচে paste '
                          'করো — Firestore "$_collection" collection-এ যাবে। '
                          'প্রতিটা item-এ id/key থাকলে সেটাই document id; '
                          'না থাকলে source/en লেখা থেকে স্থির id হবে, একই '
                          'লেখা আবার দিলে duplicate নয়, বদলে যাবে। নিচের '
                          'বাটনে Firestore থেকে translation এনে দেখাও যাবে।',
                      'Pick a translation JSON file or paste below — it goes '
                          'to the Firestore "$_collection" collection. An '
                          'id/key field becomes the document id; otherwise a '
                          'stable id is made from the source/en text, so '
                          're-uploading replaces instead of duplicating. '
                          'The button below fetches translations to view.')
                  : tr(
                      'প্রশ্নের JSON ফাইল বেছে আপলোড করো (একসাথে কয়েকটা '
                          'ফাইলও বাছা যাবে), অথবা নিচে JSON array paste করো — '
                          'Firestore "$_collection" collection-এ যাবে। '
                          'প্রতিটা প্রশ্নের id-ই document id; একই id আবার '
                          'দিলে আগেরটা বদলে যাবে, duplicate হবে না। '
                          'id ছাড়া প্রশ্ন বাদ যাবে (হিসাব দেখাবে)।',
                      'Pick question JSON file(s) or paste a JSON array '
                          'below — it goes to the Firestore "$_collection" '
                          'collection. Each question id is the document id; '
                          'the same id replaces, no duplicates. Questions '
                          'without an id are skipped (and counted).'),
              style: TextStyle(color: kMuted, height: 1.45),
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: (_busy || !configured) ? null : _pickFiles,
              icon: const Icon(Icons.file_upload),
              label: Text(_busy
                  ? tr('আপলোড হচ্ছে…', 'Uploading…')
                  : tr('ফাইল বেছে আপলোড', 'Pick file(s) to upload')),
            ),
            if (widget.translations) ...<Widget>[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: (_busy || !configured) ? null : _fetchTranslations,
                icon: const Icon(Icons.cloud_download_outlined),
                label: Text(tr('Firestore থেকে translation আনো',
                    'Fetch translations from Firestore')),
              ),
            ],
            if (_busy && _progressTotal > 0) ...<Widget>[
              const SizedBox(height: 16),
              Builder(builder: (BuildContext context) {
                final double frac =
                    (_progressDone / _progressTotal).clamp(0.0, 1.0);
                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: kSoft,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: kBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(_progressLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontWeight: FontWeight.w700, color: kInk)),
                          ),
                          Text('${_bnDigits((frac * 100).toStringAsFixed(1))}%',
                              style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                  color: kPrimary)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: frac,
                          minHeight: 12,
                          backgroundColor: kBorder,
                          valueColor: AlwaysStoppedAnimation<Color>(kPrimary),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        tr('${numStr(_progressDone)} / ${numStr(_progressTotal)}টি উঠেছে',
                            '${numStr(_progressDone)} / ${numStr(_progressTotal)} uploaded'),
                        style: TextStyle(color: kMuted, fontSize: 12.5),
                      ),
                    ],
                  ),
                );
              }),
            ],
            const SizedBox(height: 18),
            TextField(
              controller: _json,
              minLines: 5,
              maxLines: 12,
              decoration: InputDecoration(
                labelText: tr('JSON paste করো', 'Paste JSON'),
                hintText: '[{"id": "...", ...}]',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            ElevatedButton.icon(
              onPressed: (_busy || !configured) ? null : _importPaste,
              icon: const Icon(Icons.content_paste_go),
              label: Text(tr('Paste করা JSON আপলোড', 'Upload pasted JSON')),
            ),
            if (_results.isNotEmpty) ...<Widget>[
              const SizedBox(height: 18),
              Text(tr('ফলাফল', 'Results'),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              for (final String r in _results)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(r, style: const TextStyle(height: 1.4)),
                  ),
                ),
            ],
            if (_fetched != null) ...<Widget>[
              const SizedBox(height: 18),
              Text(
                  tr('Firestore translation (${numStr(_fetched!.length)}টি)',
                      'Firestore translations (${numStr(_fetched!.length)})'),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              if (_fetched!.isEmpty)
                Text(tr('কোনো translation পাওয়া যায়নি।',
                    'No translations found.')),
              for (final Map<String, dynamic> t in _fetched!.take(100))
                Card(
                  child: ListTile(
                    dense: true,
                    title: Text(_translationTitle(t)),
                    subtitle: _translationSub(t).isEmpty
                        ? null
                        : Text(_translationSub(t)),
                  ),
                ),
              if (_fetched!.length > 100)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    tr('প্রথম ১০০টি দেখানো হচ্ছে।', 'Showing the first 100.'),
                    style: TextStyle(color: kMuted),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// ej: Database move — Supabase ⇄ Firestore, class/subject বেছে
/// batch-এ (২০০ করে page)। পুরো database একবারে নয়; মূল থেকে
/// delete হয় না, আগে শুধু copy। একই id থাকলে upsert (বদলে
/// যাবে), duplicate হবে না। Login/signup Supabase-এই থাকে —
/// auth এখানে ছোঁয়া হয়নি, শুধু প্রশ্ন copy হয়।
class AuthorDatabaseMoveScreen extends StatefulWidget {
  const AuthorDatabaseMoveScreen({super.key, required this.toFirestore});

  /// true = Supabase → Firestore, false = Firestore → Supabase।
  final bool toFirestore;

  @override
  State<AuthorDatabaseMoveScreen> createState() =>
      _AuthorDatabaseMoveScreenState();
}

class _AuthorDatabaseMoveScreenState extends State<AuthorDatabaseMoveScreen> {
  late bool _toFirestore = widget.toFirestore;
  int? _classNo;
  String _subject = '';
  final TextEditingController _customSubject = TextEditingController();
  bool _busy = false;
  bool _cancel = false;
  int _done = 0;
  int _skipped = 0;
  int _failed = 0;
  int _duplicates = 0;
  int _stateAtRisk = 0;
  String _status = '';
  final List<String> _results = <String>[];
  final FirestoreService _firestore = FirestoreService();

  static const int _pageSize = 200;

  @override
  void dispose() {
    // fj audit: screen ছাড়লে move থামবে, background-এ নয়।
    _cancel = true;
    _customSubject.dispose();
    super.dispose();
  }

  String get _effectiveSubject {
    final String custom = _customSubject.text.trim();
    return custom.isNotEmpty ? custom : _subject.trim();
  }

  String get _directionLabel =>
      _toFirestore ? 'Supabase → Firestore' : 'Firestore → Supabase';

  Future<bool> _confirm() async {
    final bool? yes = await showDialog<bool>(
      context: context,
      builder: (BuildContext c) => AlertDialog(
        title: Text(tr('Move শুরু করবে?', 'Start the move?')),
        content: Text(
          tr(
              '$_directionLabel\n'
                  '${classLabel(_classNo!)} · ${subjectLabel(_effectiveSubject)}\n\n'
                  'শুধু এই class/subject-এর প্রশ্ন batch-এ (২০০ করে) '
                  'copy হবে। মূল database থেকে কিছু delete হবে না। '
                  'একই id আগে থাকলে সেটা বদলে যাবে (upsert), '
                  'duplicate হবে না। মাঝপথে থামানোও যাবে — হয়ে '
                  'যাওয়া অংশ copy হয়েই থাকবে, আবার চালালে বাকিটা '
                  'হবে (একই id বদলে যায়)।'
                  '${_toFirestore ? '' : '\n\n⚠ Firestore-এ খসড়া/লুকানো থাকা প্রশ্নের অবস্থা Supabase-এ হুবহু নাও থাকতে পারে — move-এর পর লুকানো/খসড়া তালিকা দেখে নিও।'}',
              '$_directionLabel\n'
                  '${classLabel(_classNo!)} · ${subjectLabel(_effectiveSubject)}\n\n'
                  'Only this class/subject is copied, in batches of 200. '
                  'Nothing is deleted from the source. Existing ids are '
                  'replaced (upsert), no duplicates. You can stop midway '
                  'and run again later.'
                  '${_toFirestore ? '' : '\n\n⚠ Draft/hidden state in Firestore may not be preserved exactly in Supabase — check the hidden/draft list after the move.'}'),
          style: const TextStyle(height: 1.45),
        ),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.of(c).pop(false),
              child: Text(tr('না', 'No'))),
          FilledButton(
              onPressed: () => Navigator.of(c).pop(true),
              child: Text(tr('Move শুরু করো', 'Start move'))),
        ],
      ),
    );
    return yes == true;
  }

  Future<void> _start() async {
    if (_busy) return;
    if (!FirestoreService.isConfigured) {
      setState(() => _results.insert(0,
          '✗ ${tr(FirestoreService.missingApiKeyBn, FirestoreService.missingApiKeyEn)}'));
      return;
    }
    if (_classNo == null || _effectiveSubject.isEmpty) {
      setState(() => _results.insert(
          0,
          tr(
              '✗ আগে class আর subject বাছো — পুরো database একবারে '
                  'move হবে না।',
              '✗ Pick a class and subject first — the whole database '
                  'is never moved at once.')));
      return;
    }
    if (!await _confirm() || !mounted) return;
    setState(() {
      _busy = true;
      _cancel = false;
      _done = 0;
      _skipped = 0;
      _failed = 0;
      _duplicates = 0;
      _stateAtRisk = 0;
      _status = tr('শুরু হচ্ছে…', 'Starting…');
    });
    String? error;
    try {
      if (_toFirestore) {
        await _moveSupabaseToFirestore();
      } else {
        await _moveFirestoreToSupabase();
      }
    } catch (e) {
      error = _friendlyAuthorError(e);
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      final String head = _cancel
          ? tr('থামানো হয়েছে', 'Stopped')
          : (error == null
              ? tr('Move শেষ', 'Move finished')
              : tr('Move মাঝপথে থেমেছে', 'Move stopped midway'));
      _status = '';
      // Zero warn: ০টি copy হলে ✓ নয় — class/subject-এর
      // নাম মেলেনি বলেই সাধারণত এমন হয়, সেটা জানাও।
      final bool zeroWarn = error == null && !_cancel && _done == 0;
      _results.insert(
          0,
          '$_directionLabel · ${classLabel(_classNo!)} · '
          '${subjectLabel(_effectiveSubject)}: $head — '
          '${tr('${numStr(_done)}টি copy হয়েছে', '${numStr(_done)} copied')}'
          '${zeroWarn ? tr(' ⚠ একটাও পাওয়া যায়নি — class/subject-এর নাম হুবহু মিলেছে কিনা দেখো', ' ⚠ Nothing found — check the class/subject name matches exactly') : ''}'
          '${_skipped > 0 ? tr('; ${numStr(_skipped)}টি বাদ (id/stem নেই)', '; ${numStr(_skipped)} skipped (missing id/stem)') : ''}'
          '${_failed > 0 ? tr('; ${numStr(_failed)}টি ওঠেনি', '; ${numStr(_failed)} failed') : ''}'
          '${_duplicates > 0 ? tr('; ${numStr(_duplicates)}টি duplicate id (শেষটা থাকে/আবার copy নয়)', '; ${numStr(_duplicates)} duplicate id(s) (last kept / not copied twice)') : ''}'
          '${_stateAtRisk > 0 ? tr('; ⚠ ${numStr(_stateAtRisk)}টি খসড়া/লুকানো ছিল — Supabase-এ অবস্থা দেখে নিও', '; ⚠ ${_stateAtRisk} were draft/hidden — check their state in Supabase') : ''}'
          '${error == null ? '' : ' — $error'}'
          '${error == null && !_cancel && _failed == 0 && _done > 0 ? ' ✓' : ''}');
    });
    if (!_toFirestore && _done > 0) {
      unawaited(AuthController.instance.refreshQuestions(force: true));
    }
  }

  void _showProgress(String label) {
    if (!mounted) return;
    setState(() => _status = label);
  }

  Future<void> _moveSupabaseToFirestore() async {
    int offset = 0;
    final Set<String> seenIds = <String>{};
    while (!_cancel) {
      final List<Map<String, dynamic>> rows =
          await AuthController.instance.authorQuestionsFiltered(
        classNo: _classNo,
        subject: _effectiveSubject,
        offset: offset,
        limit: _pageSize,
      );
      if (rows.isEmpty) break;
      final List<Map<String, dynamic>> docs = <Map<String, dynamic>>[];
      for (final Map<String, dynamic> row in rows) {
        final Question q = Question.fromJson(row);
        if (q.id.isEmpty || q.stem.isEmpty) {
          _skipped++;
          continue;
        }
        // ff: offset সরে একই row আবার এলে দুবার copy নয়।
        if (!seenIds.add(q.id)) {
          _duplicates++;
          continue;
        }
        docs.add(<String, dynamic>{
          ...q.toJson(),
          // Publish/লুকানো অবস্থাটাও সঙ্গে যাবে, যাতে Firestore-এ
          // দেখে বোঝা যায় কোনটা প্রকাশিত ছিল।
          'is_published': row['is_published'] == true,
          'is_deleted': row['is_deleted'] == true,
        });
      }
      if (docs.isNotEmpty) {
        final FirestoreImportResult r = await _firestore.importQuestions(docs);
        _done += r.written;
        _skipped += r.skipped;
        _duplicates += r.duplicateIds;
      }
      offset += rows.length;
      _showProgress(tr(
          'Supabase থেকে পড়ে Firestore-এ লিখছি… এখন পর্যন্ত '
              '${numStr(_done)}টি copy হয়েছে',
          'Copying Supabase → Firestore… ${numStr(_done)} copied so far'));
      if (rows.length < _pageSize) break;
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<void> _moveFirestoreToSupabase() async {
    int offset = 0;
    // Import করা pack-এ class field classNo থাকে; পুরনো/raw
    // import-এ class_no থাকতে পারে — প্রথম page ফাঁকা হলে
    // দ্বিতীয় রূপটা একবার দেখা হয়।
    String classField = 'classNo';
    bool triedAltField = false;
    final Set<String> seenIds = <String>{};
    while (!_cancel) {
      List<Map<String, dynamic>> docs = await _firestore.queryQuestionsPage(
        classNo: _classNo!,
        subject: _effectiveSubject,
        offset: offset,
        limit: _pageSize,
        classField: classField,
      );
      if (docs.isEmpty && offset == 0 && !triedAltField) {
        triedAltField = true;
        classField = 'class_no';
        docs = await _firestore.queryQuestionsPage(
          classNo: _classNo!,
          subject: _effectiveSubject,
          offset: 0,
          limit: _pageSize,
          classField: classField,
        );
      }
      if (docs.isEmpty) break;
      final List<Question> questions = <Question>[];
      for (final Map<String, dynamic> doc in docs) {
        final Map<String, dynamic> raw = Map<String, dynamic>.from(doc)
          ..remove('_docId');
        if ('${raw['id'] ?? ''}'.trim().isEmpty) {
          raw['id'] = '${doc['_docId'] ?? ''}';
        }
        final Question q = Question.fromJson(raw);
        if (q.id.isEmpty || q.stem.isEmpty) {
          _skipped++;
        } else if (!seenIds.add(q.id)) {
          _duplicates++;
        } else {
          if (raw['is_deleted'] == true || raw['is_published'] == false) {
            _stateAtRisk++;
          }
          questions.add(q);
        }
      }
      if (questions.isNotEmpty) {
        final (int up, List<Question> fail, Object? err) =
            await AuthController.instance.authorBulkImportBatch(
          questions,
          mergeLocal: false,
        );
        _done += up;
        _failed += fail.length;
        if (err != null && fail.isNotEmpty) {
          _showProgress(tr(
              'কিছু প্রশ্ন Supabase-এ ওঠেনি (${importErrorDetail(err)}) — '
                  'বাকি batch চলছে…',
              'Some questions failed (${importErrorDetail(err)}) — '
                  'continuing with the rest…'));
        }
      }
      offset += docs.length;
      _showProgress(tr(
          'Firestore থেকে পড়ে Supabase-এ লিখছি… এখন পর্যন্ত '
              '${numStr(_done)}টি copy হয়েছে',
          'Copying Firestore → Supabase… ${numStr(_done)} copied so far'));
      if (docs.length < _pageSize) break;
      await Future<void>.delayed(Duration.zero);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool configured = FirestoreService.isConfigured;
    final List<String> subjects =
        _classNo == null ? const <String>[] : allSubjectsFor(_classNo!);
    return Scaffold(
      appBar: AppBar(
        leading: exameliaBackButton(context),
        title: Text(tr('ডাটাবেস সরানো', 'Database move')),
        actions: <Widget>[fontSizeTopButton()],
      ),
      body: _managementColumn(
        ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            if (!configured)
              Card(
                child: ListTile(
                  leading: Icon(Icons.cloud_off_outlined, color: kAmber),
                  title: Text(tr('Firestore API key বসানো হয়নি',
                      'Firestore API key is not set')),
                  subtitle: Text(
                    tr(FirestoreService.missingApiKeyBn,
                        FirestoreService.missingApiKeyEn),
                    style: TextStyle(height: 1.4, color: kBad),
                  ),
                ),
              ),
            const SizedBox(height: 10),
            Text(
              tr(
                  'Supabase ⇄ Firestore প্রশ্ন copy — class আর subject '
                      'বেছে, batch-এ (২০০ করে)। পুরো database একবারে '
                      'নয়। মূল থেকে delete হয় না; একই id থাকলে বদলে '
                      'যাবে (upsert), duplicate হবে না। Login/signup '
                      'Supabase-এই থাকবে, ওটা move হয় না।',
                  'Copy questions Supabase ⇄ Firestore — pick a class and '
                      'subject, in batches of 200. Never the whole database '
                      'at once. Nothing is deleted from the source; '
                      'existing ids are replaced (upsert). Login/signup '
                      'stays in Supabase and is not moved.'),
              style: TextStyle(color: kMuted, height: 1.45),
            ),
            const SizedBox(height: 16),
            SegmentedButton<bool>(
              segments: <ButtonSegment<bool>>[
                ButtonSegment<bool>(
                  value: true,
                  icon: const Icon(Icons.cloud_upload_outlined),
                  label: const Text('Supabase → Firestore'),
                ),
                ButtonSegment<bool>(
                  value: false,
                  icon: const Icon(Icons.cloud_download_outlined),
                  label: const Text('Firestore → Supabase'),
                ),
              ],
              selected: <bool>{_toFirestore},
              onSelectionChanged: _busy
                  ? null
                  : (Set<bool> v) => setState(() => _toFirestore = v.first),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<int>(
              initialValue: _classNo,
              decoration: InputDecoration(
                labelText: tr('ক্লাস বাছো', 'Pick a class'),
                border: const OutlineInputBorder(),
              ),
              items: <DropdownMenuItem<int>>[
                for (final int c in classOptions)
                  DropdownMenuItem<int>(value: c, child: Text(classLabel(c))),
              ],
              onChanged: _busy
                  ? null
                  : (int? v) => setState(() {
                        _classNo = v;
                        _subject = '';
                      }),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: subjects.contains(_subject) ? _subject : null,
              decoration: InputDecoration(
                labelText: tr('বিষয় বাছো', 'Pick a subject'),
                border: const OutlineInputBorder(),
              ),
              items: <DropdownMenuItem<String>>[
                for (final String sub in subjects)
                  DropdownMenuItem<String>(
                      value: sub, child: Text(subjectLabel(sub))),
              ],
              onChanged: (_busy || _classNo == null)
                  ? null
                  : (String? v) => setState(() => _subject = v ?? ''),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _customSubject,
              enabled: !_busy,
              decoration: InputDecoration(
                labelText: tr(
                    'তালিকায় না থাকলে subject-এর নাম হুবহু লেখো (ঐচ্ছিক)',
                    'Subject name exactly as stored, if not listed (optional)'),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            if (_busy) ...<Widget>[
              const LinearProgressIndicator(),
              const SizedBox(height: 10),
              Text(_status, style: TextStyle(color: kMuted, height: 1.4)),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => setState(() {
                  _cancel = true;
                  _status = tr('থামানো হচ্ছে — চলতি batch শেষ হলেই থামবে…',
                      'Stopping after the current batch…');
                }),
                icon: const Icon(Icons.stop_circle_outlined),
                label: Text(tr('থামাও', 'Stop')),
              ),
            ] else
              ElevatedButton.icon(
                onPressed: configured ? _start : null,
                icon: const Icon(Icons.swap_horiz),
                label: Text(tr('$_directionLabel move শুরু করো',
                    'Start $_directionLabel move')),
              ),
            if (_results.isNotEmpty) ...<Widget>[
              const SizedBox(height: 18),
              Text(tr('ফলাফল', 'Results'),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              for (final String r in _results)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(r, style: const TextStyle(height: 1.4)),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
