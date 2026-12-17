// পরিচালনা — শুধু Supabase-এ অধিকার দেওয়া মেইলের জন্য।
// আসল ক্ষমতা সার্ভারের RLS ঠিক করে; এই screen শুধু দেখায়।

import 'dart:convert';

import 'package:flutter/material.dart';

import 'auth_service.dart';
import 'data.dart';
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
        title: const Text('সব বইয়ের প্রশ্ন database-এ তোলো'),
        content: Text(
          'অ্যাপের ভিতরের বইয়ের মোট $totalটি প্রশ্ন Supabase database-এ '
          'উঠবে। একটু সময় লাগতে পারে, ইন্টারনেট চালু রেখো।\n\n'
          'আগে তোলা থাকলে আবার চালালেও duplicate হবে না।',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('থাক'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('তোলো'),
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
        _migrateMsg = 'হয়ে গেছে ✓ $nটি প্রশ্ন database-এ উঠেছে। '
            'যাচাই করে দেখলাম, Supabase-এ এখন মোট $inDbটি প্রশ্ন আছে।';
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
    try {
      final Map<String, int> c =
          await AuthController.instance.authorCounts();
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
        title: const Text('পরিচালনা'),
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
                subtitle: const Text(
                    'SQL setup শেষ হয়েছে কিনা আর ইন্টারনেট আছে কিনা দেখো'),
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
              _tile('Supabase-এ প্রশ্ন', _counts?['questions'],
                  Icons.quiz_outlined),
              _tile('Publish করা', _counts?['published'], Icons.public),
              _tile('খসড়া / লুকানো', _counts?['draft'], Icons.visibility_off),
              _tile('মোট User', _counts?['users'], Icons.people_outline),
            ],
          ),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: Icon(Icons.library_books, color: kPrimary),
              title: Text(
                  'অ্যাপের ভিতরে এখন ${Store.instance.questions.length}টি প্রশ্ন'),
              subtitle: const Text(
                  'বইয়ের built-in প্রশ্নসহ। নিচের বাটনে সব একবারে '
                  'Supabase-এ তোলা যাবে।'),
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
                      const Expanded(
                        child: Text(
                          'সব বইয়ের প্রশ্ন database-এ তোলো',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'অ্যাপের ভিতরের বইয়ের ${_builtIns.length}টি প্রশ্ন '
                    'একবারে Supabase-এ উঠবে। আবার চালালেও duplicate হবে না।',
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
                    Text('উঠছে… $_migrateDone / ${_builtIns.length}টি প্রশ্ন',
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
                        ? 'তোলা হচ্ছে…'
                        : 'সব বইয়ের প্রশ্ন database-এ তোলো'),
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
                  title: const Text('নতুন প্রশ্ন যোগ করো'),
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
                  title: const Text('Supabase-এর প্রশ্ন দেখো / বদলাও'),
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
                  title: const Text('একসাথে অনেক প্রশ্ন import (JSON)'),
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
                  title: const Text('User তালিকা ও পরিচালক করা/সরানো'),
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
      appBar: AppBar(title: const Text('Supabase-এর প্রশ্ন')),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(14),
            child: TextField(
              controller: _search,
              decoration: InputDecoration(
                hintText: 'প্রশ্ন খুঁজো…',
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
                          'Supabase-এ এখনো প্রশ্ন ওঠেনি।\n'
                          'নতুন প্রশ্ন যোগ বা bulk import দিয়ে শুরু করো।',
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
                                '${className((r['class_no'] as num?)?.toInt() ?? 9)} • ${r['subject']} • '
                                '${r['chapter']}'
                                '${deleted ? ' • মুছে ফেলা' : published ? ' • Publish' : ' • খসড়া'}',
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
                                              content: Text(
                                                  friendlyAuthError(e))));
                                    }
                                  }
                                  _load();
                                },
                                itemBuilder: (_) =>
                                    const <PopupMenuEntry<String>>[
                                  PopupMenuItem<String>(
                                      value: 'edit', child: Text('বদলাও')),
                                  PopupMenuItem<String>(
                                      value: 'toggle',
                                      child: Text('Publish / লুকাও')),
                                  PopupMenuItem<String>(
                                      value: 'delete',
                                      child: Text('মুছে ফেলো')),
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
  const AuthorQuestionFormScreen({super.key, this.existing, this.published = true});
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
      _division, _subject, _chapter, _sourceLabel, _board, _year,
      _stem, _options, _answer,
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
              ? 'নতুন প্রশ্ন (Supabase)'
              : 'প্রশ্ন বদলাও (Supabase)')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Row(children: <Widget>[
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: DropdownButtonFormField<int>(
                  initialValue: classOptions.contains(_classNo)
                      ? _classNo
                      : 9,
                  decoration: const InputDecoration(labelText: 'ক্লাস'),
                  items: classOptions
                      .map((int c) => DropdownMenuItem<int>(
                          value: c, child: Text(className(c))))
                      .toList(),
                  onChanged: (int? v) =>
                      setState(() => _classNo = v ?? 9),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: _field(_division, 'বিভাগ (সাধারণ/বিজ্ঞান/…)')),
          ]),
          _field(_subject, 'বিষয়'),
          _field(_chapter, 'অধ্যায়'),
          Row(children: <Widget>[
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: sourceNames.containsKey(_source)
                    ? _source
                    : 'textbook',
                decoration: const InputDecoration(labelText: 'উৎস'),
                items: sourceNames.entries
                    .map((MapEntry<String, String> e) =>
                        DropdownMenuItem<String>(
                            value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (String? v) =>
                    setState(() => _source = v ?? 'textbook'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _type,
                decoration: const InputDecoration(labelText: 'ধরন'),
                items: questionTypes.entries
                    .map((MapEntry<String, String> e) =>
                        DropdownMenuItem<String>(
                            value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (String? v) =>
                    setState(() => _type = v ?? 'mcq'),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          _field(_sourceLabel, 'লেখক/প্রকাশনীর নাম (বইয়ের প্রশ্ন হলে)'),
          Row(children: <Widget>[
            Expanded(child: _field(_board, 'বোর্ডের নাম (বোর্ড প্রশ্ন হলে)')),
            const SizedBox(width: 10),
            Expanded(child: _field(_year, 'সাল')),
          ]),
          _field(_stem, 'প্রশ্ন', lines: 3),
          _field(_options, 'MCQ অপশন (প্রতি লাইনে একটা)', lines: 4),
          _field(_answer, 'উত্তর / পুরো সমাধান', lines: 4),
          SwitchListTile(
            title: const Text('সবার জন্য Publish'),
            subtitle: const Text('বন্ধ থাকলে খসড়া হিসেবে লুকানো থাকবে'),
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
                      ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content:
                                  Text('বিষয় আর প্রশ্ন লিখতেই হবে')));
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
            child: const Text('Supabase-এ সেভ করো'),
          ),
        ],
      ),
    );
  }
}

class AuthorBulkImportScreen extends StatefulWidget {
  const AuthorBulkImportScreen({super.key});
  @override
  State<AuthorBulkImportScreen> createState() =>
      _AuthorBulkImportScreenState();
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
            'প্রশ্নের JSON array paste করো। প্রতিটা প্রশ্নে থাকবে: '
            'id, classNo, division, subject, chapter, source, type, stem, '
            'options, board, year, answer, sourceLabel। '
            'একই id থাকলে আগেরটা বদলে যাবে, duplicate হবে না।',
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
                        throw const FormatException('array লাগবে');
                      }
                      final List<Question> questions = decoded
                          .map((dynamic e) => Question.fromJson(
                              Map<String, dynamic>.from(e as Map)))
                          .where((Question q) =>
                              q.id.isNotEmpty && q.stem.isNotEmpty)
                          .toList();
                      if (questions.isEmpty) {
                        throw const FormatException('প্রশ্ন পাওয়া যায়নি');
                      }
                      final int n = await AuthController.instance
                          .authorBulkImport(questions);
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text('$nটি প্রশ্ন Supabase-এ উঠেছে ✓')));
                        Navigator.of(context).pop();
                      }
                    } catch (e) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(e is FormatException
                                ? 'JSON ঠিকমতো লেখা হয়নি — আবার দেখো'
                                : friendlyAuthError(e))));
                      }
                    } finally {
                      if (mounted) setState(() => _busy = false);
                    }
                  },
            child: const Text('Import করো'),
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
      appBar: AppBar(title: const Text('User তালিকা')),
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
                      '${isAuthor ? ' • পরিচালক' : ''}${isMe ? ' • তুমি' : ''}',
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
                                          content:
                                              Text(friendlyAuthError(e))));
                                }
                              }
                            },
                            child: Text(isAuthor
                                ? 'পরিচালক সরাও'
                                : 'পরিচালক করো'),
                          ),
                  ),
                );
              },
            ),
    );
  }
}
