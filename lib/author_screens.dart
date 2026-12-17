// পরিচালনা — শুধু Supabase-এ অধিকার দেওয়া মেইলের জন্য।
// আসল ক্ষমতা সার্ভারের RLS ঠিক করে; এই screen শুধু দেখায়।

import 'dart:convert';

import 'package:flutter/material.dart';

import 'auth_service.dart';
import 'data.dart';
import 'i18n.dart';
import 'store.dart';
import 'theme.dart';

class AuthorDashboardScreen extends StatefulWidget {
  const AuthorDashboardScreen({super.key});
  @override
  State<AuthorDashboardScreen> createState() => _AuthorDashboardScreenState();
}

class _AuthorDashboardScreenState extends State<AuthorDashboardScreen> {
  Map<String, int>? _counts;
  String? _error;

  /// ড্যাশবোর্ড টেবিলের সারি (Supabase থেকে live)।
  List<DashboardRow>? _dash;
  bool _dashLoading = false;
  String? _dashError;

  /// বইয়ের built-in প্রশ্ন (একবারই বানানো হয়)।
  late final List<Question> _builtIns = allBuiltInQuestions();
  bool _migrating = false;
  int _migrateDone = 0;
  String? _migrateMsg;

  Future<void> _migrateBuiltIns() async {
    final int total = _builtIns.length;
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text(tr('সব বইয়ের প্রশ্ন database-এ তোলো',
            'Upload all book questions to the database')),
        content: Text(tr(
          'অ্যাপের ভিতরের বইয়ের মোট ${numStr(total)}টি প্রশ্ন Supabase database-এ '
              'উঠবে। একটু সময় লাগতে পারে, ইন্টারনেট চালু রেখো।\n\n'
              'আগে তোলা থাকলে আবার চালালেও duplicate হবে না।',
          'All ${numStr(total)} built-in book questions will be uploaded '
              'to the Supabase database. It may take a while; keep the '
              'internet on.\n\nRunning it again will not create duplicates.',
        )),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(tr('থাক', 'Cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(tr('তোলো', 'Upload')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _migrating = true;
      _migrateDone = 0;
      _migrateMsg = null;
    });
    try {
      final int n = await AuthController.instance.authorMigrateBuiltIns(
        _builtIns,
        onProgress: (int done, int t) {
          if (mounted) setState(() => _migrateDone = done);
        },
      );
      final int inDb = await AuthController.instance.authorQuestionCount();
      if (!mounted) return;
      setState(() {
        _migrating = false;
        _migrateMsg = tr(
            'হয়ে গেছে ✓ ${numStr(n)}টি প্রশ্ন database-এ উঠেছে। '
                'যাচাই করে দেখলাম, Supabase-এ এখন মোট ${numStr(inDb)}টি প্রশ্ন আছে।',
            'Done ✓ ${numStr(n)} questions uploaded to the database. '
                'Verified: Supabase now has ${numStr(inDb)} questions in total.');
      });
      _load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _migrating = false;
        _migrateMsg = e is StateError ? e.message : friendlyAuthError(e);
      });
      _load();
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _loadDashboard();
    try {
      final Map<String, int> c = await AuthController.instance.authorCounts();
      if (mounted) {
        setState(() {
          _counts = c;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyAuthError(e));
    }
  }

  Future<void> _loadDashboard() async {
    if (_dashLoading) return;
    _dashLoading = true;
    if (mounted) setState(() {});
    try {
      final List<DashboardRow> rows =
          await AuthController.instance.authorDashboardRows();
      if (mounted) {
        setState(() {
          _dash = rows;
          _dashError = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _dashError = friendlyAuthError(e));
    } finally {
      _dashLoading = false;
      if (mounted) setState(() {});
    }
  }

  Widget _numCell(int value, {bool bold = false}) {
    return SizedBox(
      width: 42,
      child: Text(
        numStr(value),
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: bold ? FontWeight.w900 : FontWeight.w600,
          color: value == 0 ? kMuted : kInk,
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
                Text(r.subject,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: kInk)),
                Text(
                  r.classNo <= 8
                      ? (notes.isEmpty
                          ? sourceLabelOf(r.source)
                          : notes.join(' · '))
                      : '${sourceLabelOf(r.source)}'
                          '${notes.isEmpty ? '' : ' · ${notes.join(' · ')}'}',
                  style: TextStyle(
                    fontSize: 11,
                    color: uploaded ? kMuted : const Color(0xFFB45309),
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
    final Map<String, DashboardRow> byKey = <String, DashboardRow>{
      for (final DashboardRow r in _dash ?? <DashboardRow>[])
        '${r.classNo}|${r.division}|${r.subject}|${r.source}': r,
    };
    final Set<String> used = <String>{};
    DashboardRow rowFor(String division, String subject, String source) {
      final String key = '$classNo|$division|$subject|$source';
      used.add(key);
      return byKey[key] ??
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

    for (final String division in divisionList) {
      final List<DashboardRow> rows = <DashboardRow>[];
      for (final String subject in subjectsFor(classNo, division)) {
        for (final String source in sourcesForSubject(classNo, subject)) {
          rows.add(rowFor(division, subject, source));
        }
      }
      // এই বিভাগে database-এর অতিরিক্ত বিষয়/উৎস।
      for (final DashboardRow r in _dash ?? <DashboardRow>[]) {
        final String key =
            '${r.classNo}|${r.division}|${r.subject}|${r.source}';
        if (r.classNo == classNo &&
            r.division == division &&
            !used.contains(key)) {
          used.add(key);
          rows.add(r);
        }
      }
      addGroup(division, rows);
    }
    // তালিকার বাইরের বিভাগ (database-এ থাকলে) শেষে।
    final Map<String, List<DashboardRow>> extraDivisions =
        <String, List<DashboardRow>>{};
    for (final DashboardRow r in _dash ?? <DashboardRow>[]) {
      final String key = '${r.classNo}|${r.division}|${r.subject}|${r.source}';
      if (r.classNo == classNo && !used.contains(key)) {
        extraDivisions.putIfAbsent(r.division, () => <DashboardRow>[]).add(r);
      }
    }
    extraDivisions.forEach(addGroup);
    return children;
  }

  Widget _dashboardCard() {
    final List<DashboardRow> dash = _dash ?? <DashboardRow>[];
    final int publishedTotal =
        dash.fold(0, (int a, DashboardRow r) => a + r.total);
    final int hiddenTotal =
        dash.fold(0, (int a, DashboardRow r) => a + r.hidden);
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
                    color: Colors.white,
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
                  style: const TextStyle(color: Color(0xFFDC2626))),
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
                  initiallyExpanded: classNo == 9 || classNo == 11,
                  title: Text(classLabel(classNo),
                      style: const TextStyle(fontWeight: FontWeight.w900)),
                  subtitle: Text(
                    () {
                      final List<DashboardRow> rows = dash
                          .where((DashboardRow r) => r.classNo == classNo)
                          .toList();
                      final int total =
                          rows.fold(0, (int a, DashboardRow r) => a + r.total);
                      final int uploadedRows =
                          rows.where((DashboardRow r) => r.total > 0).length;
                      return tr(
                          'মোট ${numStr(total)}টি প্রশ্ন · ${numStr(uploadedRows)}টি সারিতে প্রশ্ন উঠেছে',
                          '${numStr(total)} questions · ${numStr(uploadedRows)} rows uploaded');
                    }(),
                    style: TextStyle(fontSize: 11.5, color: kMuted),
                  ),
                  children: <Widget>[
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

  Widget _tile(String label, int? value, IconData icon) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: <Widget>[
            Icon(icon, color: kPrimary, size: 26),
            const SizedBox(height: 5),
            Text(value == null ? '…' : '$value',
                style:
                    const TextStyle(fontSize: 21, fontWeight: FontWeight.w900)),
            Text(label,
                style: TextStyle(color: kMuted, fontSize: 12),
                textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('পরিচালনা', 'Management')),
        actions: <Widget>[
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          if (_error != null)
            Card(
              child: ListTile(
                leading: Icon(Icons.error_outline, color: kAmber),
                title: Text(_error!),
                subtitle: Text(tr(
                    'SQL setup শেষ হয়েছে কিনা আর ইন্টারনেট আছে কিনা দেখো',
                    'Check the SQL setup and your internet connection')),
              ),
            ),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.3,
            children: <Widget>[
              _tile(tr('Supabase-এ প্রশ্ন', 'Questions in Supabase'),
                  _counts?['questions'], Icons.quiz_outlined),
              _tile(tr('Publish করা', 'Published'), _counts?['published'],
                  Icons.public),
              _tile(tr('খসড়া / লুকানো', 'Draft / hidden'), _counts?['draft'],
                  Icons.visibility_off),
              _tile(tr('মোট User', 'Total users'), _counts?['users'],
                  Icons.people_outline),
            ],
          ),
          const SizedBox(height: 8),
          _dashboardCard(),
          const SizedBox(height: 6),
          Card(
            child: ListTile(
              leading: Icon(Icons.library_books, color: kPrimary),
              title: Text(tr(
                  'অ্যাপের ভিতরে এখন ${numStr(Store.instance.questions.length)}টি প্রশ্ন',
                  'The app currently has ${numStr(Store.instance.questions.length)} questions')),
              subtitle: Text(tr(
                      'বইয়ের built-in প্রশ্নসহ। নিচের বাটনে সব একবারে ',
                      'Including built-in book questions. Use the button below to upload all ') +
                  tr('Supabase-এ তোলা যাবে।', 'to Supabase at once.')),
            ),
          ),
          const SizedBox(height: 6),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(Icons.cloud_upload_outlined, color: kPrimary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          tr('সব বইয়ের প্রশ্ন database-এ তোলো',
                              'Upload all book questions to the database'),
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    tr(
                        'অ্যাপের ভিতরের বইয়ের ${numStr(_builtIns.length)}টি প্রশ্ন '
                            'একবারে Supabase-এ উঠবে। আবার চালালেও duplicate হবে না।',
                        'All ${numStr(_builtIns.length)} built-in book questions will be '
                            'uploaded to Supabase at once. Running again will not create duplicates.'),
                    style: TextStyle(color: kMuted, height: 1.4),
                  ),
                  if (_migrating) ...<Widget>[
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                      value: _builtIns.isEmpty
                          ? null
                          : _migrateDone / _builtIns.length,
                    ),
                    const SizedBox(height: 6),
                    Text(
                        tr('উঠছে… ${numStr(_migrateDone)} / ${numStr(_builtIns.length)}টি প্রশ্ন',
                            'Uploading… ${numStr(_migrateDone)} / ${numStr(_builtIns.length)} questions'),
                        style: TextStyle(color: kMuted)),
                  ],
                  if (_migrateMsg != null) ...<Widget>[
                    const SizedBox(height: 10),
                    Text(_migrateMsg!, style: const TextStyle(height: 1.4)),
                  ],
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: _migrating ? null : _migrateBuiltIns,
                    icon: const Icon(Icons.cloud_upload_outlined),
                    label: Text(_migrating
                        ? tr('তোলা হচ্ছে…', 'Uploading…')
                        : tr('সব বইয়ের প্রশ্ন database-এ তোলো',
                            'Upload all book questions to the database')),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Card(
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.add_circle_outline),
                  title: Text(tr('নতুন প্রশ্ন যোগ করো', 'Add a new question')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    await Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => const AuthorQuestionFormScreen(),
                    ));
                    _load();
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.list_alt),
                  title: Text(tr('Supabase-এর প্রশ্ন দেখো / বদলাও',
                      'View / edit Supabase questions')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    await Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => const AuthorQuestionListScreen(),
                    ));
                    _load();
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.upload_file_outlined),
                  title: Text(tr('একসাথে অনেক প্রশ্ন import (JSON)',
                      'Import many questions at once (JSON)')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    await Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => const AuthorBulkImportScreen(),
                    ));
                    _load();
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.people_outline),
                  title: Text(tr('User তালিকা ও পরিচালক করা/সরানো',
                      'User list and manager access')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AuthorUsersScreen(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class AuthorQuestionListScreen extends StatefulWidget {
  const AuthorQuestionListScreen({super.key});
  @override
  State<AuthorQuestionListScreen> createState() =>
      _AuthorQuestionListScreenState();
}

class _AuthorQuestionListScreenState extends State<AuthorQuestionListScreen> {
  final TextEditingController _search = TextEditingController();
  List<Map<String, dynamic>> _rows = <Map<String, dynamic>>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      _rows = await AuthController.instance.authorQuestions(_search.text);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyAuthError(e))));
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar:
          AppBar(title: Text(tr('Supabase-এর প্রশ্ন', 'Supabase questions'))),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(14),
            child: TextField(
              controller: _search,
              decoration: InputDecoration(
                hintText: tr('প্রশ্ন খুঁজো…', 'Search questions…'),
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                    icon: const Icon(Icons.arrow_forward), onPressed: _load),
              ),
              onSubmitted: (_) => _load(),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _rows.isEmpty
                    ? Center(
                        child: Text(
                          tr(
                              'Supabase-এ এখনো প্রশ্ন ওঠেনি।\n'
                                  'নতুন প্রশ্ন যোগ বা bulk import দিয়ে শুরু করো।',
                              'No questions in Supabase yet.\n'
                                  'Start by adding a question or bulk importing.'),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: kMuted),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        itemCount: _rows.length,
                        itemBuilder: (BuildContext context, int i) {
                          final Map<String, dynamic> r = _rows[i];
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
                                '${classLabel((r['class_no'] as num?)?.toInt() ?? 9)} • ${r['subject']} • '
                                '${r['chapter']}'
                                '${deleted ? tr(' • মুছে ফেলা', ' • Deleted') : published ? ' • Publish' : tr(' • খসড়া', ' • Draft')}',
                              ),
                              trailing: PopupMenuButton<String>(
                                onSelected: (String v) async {
                                  final AuthController auth =
                                      AuthController.instance;
                                  try {
                                    if (v == 'edit') {
                                      await Navigator.of(context)
                                          .push(MaterialPageRoute<void>(
                                        builder: (_) =>
                                            AuthorQuestionFormScreen(
                                          existing:
                                              auth.questionFromRowPublic(r),
                                          published: published,
                                        ),
                                      ));
                                    } else if (v == 'toggle') {
                                      await auth.authorSetPublished(
                                          r['id'].toString(), !published);
                                    } else if (v == 'delete') {
                                      await auth.authorDeleteQuestion(
                                          r['id'].toString());
                                    }
                                  } catch (e) {
                                    if (mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(SnackBar(
                                              content:
                                                  Text(friendlyAuthError(e))));
                                    }
                                  }
                                  _load();
                                },
                                itemBuilder: (_) => <PopupMenuEntry<String>>[
                                  PopupMenuItem<String>(
                                      value: 'edit',
                                      child: Text(tr('বদলাও', 'Edit'))),
                                  PopupMenuItem<String>(
                                      value: 'toggle',
                                      child: Text(tr('Publish / লুকাও',
                                          'Publish / hide'))),
                                  PopupMenuItem<String>(
                                      value: 'delete',
                                      child: Text(tr('মুছে ফেলো', 'Delete'))),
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

class AuthorQuestionFormScreen extends StatefulWidget {
  const AuthorQuestionFormScreen(
      {super.key, this.existing, this.published = true});
  final Question? existing;
  final bool published;
  @override
  State<AuthorQuestionFormScreen> createState() =>
      _AuthorQuestionFormScreenState();
}

class _AuthorQuestionFormScreenState extends State<AuthorQuestionFormScreen> {
  late int _classNo = normalizeClassNo(widget.existing?.classNo ?? 9);
  late final TextEditingController _division =
      TextEditingController(text: widget.existing?.division ?? '');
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
  late final TextEditingController _options = TextEditingController(
      text: (widget.existing?.options ?? <String>[]).join('\n'));
  late final TextEditingController _answer =
      TextEditingController(text: widget.existing?.answer ?? '');
  late String _source = widget.existing?.source ?? 'textbook';
  late String _type = widget.existing?.type ?? 'mcq';
  late bool _published = widget.published;
  bool _busy = false;

  @override
  void dispose() {
    for (final TextEditingController c in <TextEditingController>[
      _division,
      _subject,
      _chapter,
      _sourceLabel,
      _board,
      _year,
      _stem,
      _options,
      _answer,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _field(TextEditingController c, String label,
      {int lines = 1, TextInputType? keyboard}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: c,
        maxLines: lines,
        keyboardType: keyboard,
        decoration: InputDecoration(labelText: label),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(widget.existing == null
              ? tr('নতুন প্রশ্ন (Supabase)', 'New question (Supabase)')
              : tr('প্রশ্ন বদলাও (Supabase)', 'Edit question (Supabase)'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Row(children: <Widget>[
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: DropdownButtonFormField<int>(
                  initialValue: classOptions.contains(_classNo) ? _classNo : 9,
                  decoration: InputDecoration(labelText: tr('ক্লাস', 'Class')),
                  items: classOptions
                      .map((int c) => DropdownMenuItem<int>(
                          value: c, child: Text(classLabel(c))))
                      .toList(),
                  onChanged: (int? v) => setState(() => _classNo = v ?? 9),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
                child: _field(
                    _division,
                    tr('বিভাগ (সাধারণ/বিজ্ঞান/…)',
                        'Division (সাধারণ/বিজ্ঞান/…)'))),
          ]),
          _field(_subject, tr('বিষয়', 'Subject')),
          _field(_chapter, tr('অধ্যায়', 'Chapter')),
          Row(children: <Widget>[
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue:
                    sourceNames.containsKey(_source) ? _source : 'textbook',
                decoration: InputDecoration(labelText: tr('উৎস', 'Source')),
                items: sourceNames.entries
                    .map((MapEntry<String, String> e) =>
                        DropdownMenuItem<String>(
                            value: e.key, child: Text(sourceLabelOf(e.key))))
                    .toList(),
                onChanged: (String? v) =>
                    setState(() => _source = v ?? 'textbook'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _type,
                decoration: InputDecoration(labelText: tr('ধরন', 'Type')),
                items: questionTypes.entries
                    .map((MapEntry<String, String> e) =>
                        DropdownMenuItem<String>(
                            value: e.key, child: Text(typeLabel(e.key))))
                    .toList(),
                onChanged: (String? v) => setState(() => _type = v ?? 'mcq'),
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
            Expanded(child: _field(_year, tr('সাল', 'Year'))),
          ]),
          _field(_stem, tr('প্রশ্ন', 'Question'), lines: 3),
          _field(_options,
              tr('MCQ অপশন (প্রতি লাইনে একটা)', 'MCQ options (one per line)'),
              lines: 4),
          _field(_answer, tr('উত্তর / পুরো সমাধান', 'Answer / full solution'),
              lines: 4),
          SwitchListTile(
            title: Text(tr('সবার জন্য Publish', 'Publish for everyone')),
            subtitle: Text(tr('বন্ধ থাকলে খসড়া হিসেবে লুকানো থাকবে',
                'If off, it stays hidden as a draft')),
            value: _published,
            onChanged: (bool v) => setState(() => _published = v),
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
                    setState(() => _busy = true);
                    try {
                      final Question q = Question(
                        id: widget.existing?.id ??
                            'author-${DateTime.now().microsecondsSinceEpoch}',
                        classNo: _classNo,
                        division: _division.text.trim(),
                        subject: _subject.text.trim(),
                        chapter: _chapter.text.trim(),
                        source: _source,
                        type: _type,
                        stem: _stem.text.trim(),
                        options: _options.text
                            .split('\n')
                            .map((String e) => e.trim())
                            .where((String e) => e.isNotEmpty)
                            .toList(),
                        board: _board.text.trim(),
                        year: _year.text.trim(),
                        answer: _answer.text.trim(),
                        sourceLabel: _sourceLabel.text.trim(),
                      );
                      await AuthController.instance
                          .authorUpsertQuestion(q, _published);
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
            child: Text(tr('Supabase-এ সেভ করো', 'Save to Supabase')),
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

  @override
  void dispose() {
    _json.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Bulk import (JSON)')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Text(
            tr(
                'প্রশ্নের JSON array paste করো। প্রতিটা প্রশ্নে থাকবে: '
                    'id, classNo, division, subject, chapter, source, type, stem, '
                    'options, board, year, answer, sourceLabel। '
                    'একই id থাকলে আগেরটা বদলে যাবে, duplicate হবে না।',
                'Paste a JSON array of questions. Each question needs: '
                    'id, classNo, division, subject, chapter, source, type, stem, '
                    'options, board, year, answer, sourceLabel. '
                    'Same id replaces the old one; no duplicates.'),
            style: TextStyle(color: kMuted, height: 1.45),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _json,
            maxLines: 12,
            decoration: const InputDecoration(
              hintText: '[{"id":"...","classNo":9,"subject":"গণিত",…}]',
            ),
          ),
          const SizedBox(height: 14),
          ElevatedButton(
            onPressed: _busy
                ? null
                : () async {
                    setState(() => _busy = true);
                    try {
                      final dynamic decoded = jsonDecode(_json.text);
                      if (decoded is! List) {
                        throw FormatException(
                            tr('array লাগবে', 'array required'));
                      }
                      final List<Question> questions = decoded
                          .map((dynamic e) => Question.fromJson(
                              Map<String, dynamic>.from(e as Map)))
                          .where((Question q) =>
                              q.id.isNotEmpty && q.stem.isNotEmpty)
                          .toList();
                      if (questions.isEmpty) {
                        throw FormatException(
                            tr('প্রশ্ন পাওয়া যায়নি', 'No questions found'));
                      }
                      final int n = await AuthController.instance
                          .authorBulkImport(questions);
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(tr(
                                '${numStr(n)}টি প্রশ্ন Supabase-এ উঠেছে ✓',
                                '${numStr(n)} questions uploaded to Supabase ✓'))));
                        Navigator.of(context).pop();
                      }
                    } catch (e) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(e is FormatException
                                ? tr('JSON ঠিকমতো লেখা হয়নি — আবার দেখো',
                                    'The JSON is not written correctly — check again')
                                : friendlyAuthError(e))));
                      }
                    } finally {
                      if (mounted) setState(() => _busy = false);
                    }
                  },
            child: Text(tr('Import করো', 'Import')),
          ),
        ],
      ),
    );
  }
}

class AuthorUsersScreen extends StatefulWidget {
  const AuthorUsersScreen({super.key});
  @override
  State<AuthorUsersScreen> createState() => _AuthorUsersScreenState();
}

class _AuthorUsersScreenState extends State<AuthorUsersScreen> {
  List<Map<String, dynamic>> _users = <Map<String, dynamic>>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      _users = await AuthController.instance.authorUsers();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyAuthError(e))));
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final String myId = AuthController.instance.profile?.id ?? '';
    return Scaffold(
      appBar: AppBar(title: Text(tr('User তালিকা', 'User list'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              padding: const EdgeInsets.all(14),
              itemCount: _users.length,
              itemBuilder: (BuildContext context, int i) {
                final Map<String, dynamic> u = _users[i];
                final bool isAuthor = u['is_author'] == true;
                final bool isMe = u['id'].toString() == myId;
                return Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: kAmberSoft,
                      child: Icon(
                          isAuthor ? Icons.verified : Icons.person_outline,
                          color: kPrimary),
                    ),
                    title: Text(
                      (u['name'] ?? '').toString().isEmpty
                          ? (u['email'] ?? '').toString()
                          : (u['name'] ?? '').toString(),
                    ),
                    subtitle: Text(
                      '${u['email']}'
                      '${(u['username'] ?? '').toString().isEmpty ? '' : ' • @${u['username']}'}'
                      '${isAuthor ? tr(' • পরিচালক', ' • Manager') : ''}${isMe ? tr(' • তুমি', ' • You') : ''}',
                    ),
                    trailing: isMe
                        ? null
                        : TextButton(
                            onPressed: () async {
                              try {
                                await AuthController.instance.authorSetAuthor(
                                    u['id'].toString(), !isAuthor);
                                _load();
                              } catch (e) {
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                          content: Text(friendlyAuthError(e))));
                                }
                              }
                            },
                            child: Text(isAuthor
                                ? tr('পরিচালক সরাও', 'Remove manager')
                                : tr('পরিচালক করো', 'Make manager')),
                          ),
                  ),
                );
              },
            ),
    );
  }
}
