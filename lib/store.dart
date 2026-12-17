// Examelia local storage (offline, phone-er vitorei thake).
// shared_preferences diye JSON hisebe question ar set save hoy.

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'bangla_questions.dart';
import 'data.dart';
import 'bangla_sahitya_questions.dart';
import 'book_questions.dart';
import 'higher_math_questions.dart';
import 'hm_inter1_questions.dart';
import 'hm_inter2_questions.dart';
import 'ict_questions.dart';
import 'bangla_byakoron_questions.dart';
import 'physics_questions.dart';
import 'chemistry_questions.dart';
import 'theme.dart';

class Question {
  Question({
    required this.id,
    required this.classNo,
    required this.division,
    required this.subject,
    required this.chapter,
    required this.source,
    required this.type,
    required this.stem,
    required this.options,
    this.board = '',
    this.year = '',
    this.institution = '',
    this.answer = '',
    this.sourceLabel = '',
  });

  final String id;
  int classNo;
  String division; // ক্লাস ১-৮ হলে ফাঁকা
  String subject;
  String chapter;
  String source; // general / textbook / board / school / college
  String type; // mcq / cq / short
  String stem;
  List<String> options; // MCQ হলে ৪টি, নাহলে ফাঁকা
  String board; // source == board হলে বোর্ডের নাম
  String year;
  String institution; // স্কুল/কলেজের নাম
  String answer; // উত্তর (বইয়ের উত্তরমালা থেকে বা নিজে দেওয়া); না থাকলে ফাঁকা
  String sourceLabel; // লেখক/প্রকাশনীর নাম (Supabase থেকে এলে); না থাকলে ফাঁকা

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'classNo': classNo,
      'division': division,
      'subject': subject,
      'chapter': chapter,
      'source': source,
      'type': type,
      'stem': stem,
      'options': options,
      'board': board,
      'year': year,
      'institution': institution,
      'answer': answer,
      'sourceLabel': sourceLabel,
    };
  }

  factory Question.fromJson(Map<String, dynamic> j) {
    final List<dynamic> rawOptions =
        (j['options'] as List<dynamic>?) ?? <dynamic>[];
    return Question(
      id: remapQuestionId((j['id'] ?? '').toString()),
      classNo: normalizeClassNo((j['classNo'] as num?)?.toInt() ?? 1),
      division: (j['division'] ?? '').toString(),
      subject: (j['subject'] ?? '').toString(),
      chapter: (j['chapter'] ?? '').toString(),
      source: (j['source'] ?? 'general').toString(),
      type: (j['type'] ?? 'mcq').toString(),
      stem: (j['stem'] ?? '').toString(),
      options: rawOptions.map((dynamic e) => e.toString()).toList(),
      board: (j['board'] ?? '').toString(),
      year: (j['year'] ?? '').toString(),
      institution: (j['institution'] ?? '').toString(),
      answer: (j['answer'] ?? '').toString(),
      sourceLabel: (j['sourceLabel'] ?? j['source_label'] ?? '').toString(),
    );
  }
}

class QuestionSet {
  QuestionSet({
    required this.id,
    required this.name,
    required this.questionIds,
    required this.createdAt,
  });

  final String id;
  String name;
  List<String> questionIds;
  final int createdAt; // millisecondsSinceEpoch

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'questionIds': questionIds,
      'createdAt': createdAt,
    };
  }

  factory QuestionSet.fromJson(Map<String, dynamic> j) {
    final List<dynamic> rawIds =
        (j['questionIds'] as List<dynamic>?) ?? <dynamic>[];
    return QuestionSet(
      id: (j['id'] ?? '').toString(),
      name: (j['name'] ?? '').toString(),
      // পুরনো c10/c12 id SSC/HSC মূল id-তে, duplicate বাদ।
      questionIds: rawIds
          .map((dynamic e) => remapQuestionId(e.toString()))
          .toSet()
          .toList(),
      createdAt: (j['createdAt'] as num?)?.toInt() ?? 0,
    );
  }
}

/// বইয়ের সব built-in প্রশ্ন একসাথে (id অনুযায়ী duplicate বাদ,
/// পরের ফাইলেরটা জেতে — _rebuildQuestions-এর মতোই)।
/// Database migration-এ এই তালিকাটাই Supabase-এ ওঠে।
List<Question> allBuiltInQuestions() {
  final Map<String, Question> byId = <String, Question>{};
  final List<String> order = <String>[];
  void put(Question q) {
    if (!byId.containsKey(q.id)) order.add(q.id);
    byId[q.id] = q;
  }

  for (final Question q in builtInBookQuestions()) {
    put(q);
  }
  for (final Question q in builtInHigherMathQuestions()) {
    put(q);
  }
  for (final Question q in builtInBanglaQuestions()) {
    put(q);
  }
  for (final Question q in builtInBanglaSahityaQuestions()) {
    put(q);
  }
  for (final Question q in builtInHmInter1Questions()) {
    put(q);
  }
  for (final Question q in builtInHmInter2Questions()) {
    put(q);
  }
  for (final Question q in builtInIctQuestions()) {
    put(q);
  }
  for (final Question q in builtInBanglaByakoronQuestions()) {
    put(q);
  }
  for (final Question q in builtInPhysicsQuestions()) {
    put(q);
  }
  for (final Question q in builtInChemistryQuestions()) {
    put(q);
  }
  return order.map((String id) => byId[id]!).toList();
}

class Store extends ChangeNotifier {
  Store._();
  static final Store instance = Store._();

  static const String _questionsKey = 'examelia_questions_v1';
  static const String _setsKey = 'examelia_sets_v1';
  static const String _settingsKey = 'examelia_settings_v1';
  static const String _marksKey = 'examelia_marks_v1';
  static const String _remoteCacheKey = 'examelia_remote_cache_v1';

  /// Settings: theme 'white' / 'dark' / 'amoled', font ছোট-বড়,
  /// ভাষা 'bn' (বাংলা) / 'en' (English)।
  String themeName = 'white';
  double fontScale = 1.0;
  String language = 'bn';

  /// প্রতি প্রশ্নের reaction / priority / star rating (ফোনেই সেভ থাকে)।
  final Map<String, String> reactions = <String, String>{}; // got/wrong/doubt
  final Map<String, String> priorities = <String, String>{}; // high/medium/low
  final Map<String, int> ratings = <String, int>{}; // 0-5

  List<Question> questions = <Question>[];
  List<QuestionSet> sets = <QuestionSet>[];

  /// নিজের যোগ করা প্রশ্ন (ফোনে সেভ থাকে) আর Supabase থেকে আসা
  /// প্রকাশিত প্রশ্ন (cache থাকে, offline-এও দেখা যায়)।
  List<Question> _localQuestions = <Question>[];
  List<Question> _remoteQuestions = <Question>[];
  Set<String> _tombstoneIds = <String>{};

  /// built-in + নিজের + Supabase মিলিয়ে চূড়ান্ত তালিকা।
  /// একই id হলে Supabase-এরটাই জেতে; tombstone থাকলে প্রশ্নটা সরে যায়।
  void _rebuildQuestions() {
    final Map<String, Question> byId = <String, Question>{};
    final List<String> order = <String>[];
    void put(Question q) {
      if (!byId.containsKey(q.id)) order.add(q.id);
      byId[q.id] = q;
    }

    for (final Question q in allBuiltInQuestions()) {
      put(q);
    }
    for (final Question q in _localQuestions) {
      put(q);
    }
    for (final Question q in _remoteQuestions) {
      put(q);
    }
    questions = order
        .where((String id) => !_tombstoneIds.contains(id))
        .map((String id) => byId[id]!)
        .toList();
  }

  /// Supabase sync-এর পর নতুন তালিকা বসায় আর cache করে রাখে।
  Future<void> applyRemoteQuestions(
    List<Question> remote,
    Set<String> tombstones,
  ) async {
    _remoteQuestions = remote;
    _tombstoneIds = tombstones.map(remapQuestionId).toSet();
    _rebuildQuestions();
    notifyListeners();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _remoteCacheKey,
      jsonEncode(<String, dynamic>{
        'questions': remote.map((Question q) => q.toJson()).toList(),
        'tombstones': tombstones.toList(),
      }),
    );
  }

  List<Question> get remoteQuestions =>
      List<Question>.unmodifiable(_remoteQuestions);
  Set<String> get tombstoneIds => Set<String>.unmodifiable(_tombstoneIds);
  int get remoteCount => _remoteQuestions.length;

  /// একটা class+subject pack download হলে আগের cache-এর সঙ্গে মিশিয়ে রাখে।
  Future<void> mergeRemotePack(
      List<Question> pack, Set<String> tombstones) async {
    final Map<String, Question> byId = <String, Question>{
      for (final Question q in _remoteQuestions) q.id: q,
    };
    for (final Question q in pack) {
      byId[q.id] = q;
    }
    await applyRemoteQuestions(
        byId.values.toList(), <String>{..._tombstoneIds, ...tombstones});
  }

  /// Account sync থেকে আসা set/marks বসায় (local-এও সেভ থাকে, offline চলবে)।
  Future<void> applySyncedSets(List<QuestionSet> synced) async {
    sets = synced;
    await _saveSets();
    notifyListeners();
  }

  Future<void> applySyncedMarks(Map<String, String> r, Map<String, String> pr,
      Map<String, int> ra) async {
    reactions
      ..clear()
      ..addAll(r.map((String k, String v) =>
          MapEntry<String, String>(remapQuestionId(k), v)));
    priorities
      ..clear()
      ..addAll(pr.map((String k, String v) =>
          MapEntry<String, String>(remapQuestionId(k), v)));
    ratings
      ..clear()
      ..addAll(ra.map(
          (String k, int v) => MapEntry<String, int>(remapQuestionId(k), v)));
    await _saveMarks();
    notifyListeners();
  }

  /// সিলেক্ট করা প্রশ্নের id — filter বদলালেও থেকে যায়,
  /// তাই আলাদা অধ্যায়/source/type মিলিয়ে এক সেট বানানো যায়।
  final Set<String> selectedIds = <String>{};

  Future<void> load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? setRaw = prefs.getString(_settingsKey);
    if (setRaw != null && setRaw.isNotEmpty) {
      try {
        final Map<String, dynamic> j =
            jsonDecode(setRaw) as Map<String, dynamic>;
        themeName = (j['theme'] ?? 'white').toString();
        fontScale =
            ((j['fontScale'] as num?)?.toDouble() ?? 1.0).clamp(0.85, 1.35);
        language = (j['language'] ?? 'bn').toString() == 'en' ? 'en' : 'bn';
      } catch (_) {}
    }
    currentPalette = paletteFor(themeName);
    final String? marksRaw = prefs.getString(_marksKey);
    if (marksRaw != null && marksRaw.isNotEmpty) {
      try {
        final Map<String, dynamic> j =
            jsonDecode(marksRaw) as Map<String, dynamic>;
        (j['reactions'] as Map<String, dynamic>? ?? <String, dynamic>{})
            .forEach((String k, dynamic v) =>
                reactions[remapQuestionId(k)] = v.toString());
        (j['priorities'] as Map<String, dynamic>? ?? <String, dynamic>{})
            .forEach((String k, dynamic v) =>
                priorities[remapQuestionId(k)] = v.toString());
        (j['ratings'] as Map<String, dynamic>? ?? <String, dynamic>{}).forEach(
            (String k, dynamic v) =>
                ratings[remapQuestionId(k)] = (v as num?)?.toInt() ?? 0);
      } catch (_) {}
    }
    final String? qRaw = prefs.getString(_questionsKey);
    if (qRaw != null && qRaw.isNotEmpty) {
      try {
        final List<dynamic> list = jsonDecode(qRaw) as List<dynamic>;
        _localQuestions = list
            .map((dynamic e) => Question.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {
        _localQuestions = <Question>[];
      }
    }
    final String? remoteRaw = prefs.getString(_remoteCacheKey);
    if (remoteRaw != null && remoteRaw.isNotEmpty) {
      try {
        final Map<String, dynamic> j =
            jsonDecode(remoteRaw) as Map<String, dynamic>;
        _remoteQuestions = ((j['questions'] as List<dynamic>?) ?? <dynamic>[])
            .map((dynamic e) => Question.fromJson(e as Map<String, dynamic>))
            .toList();
        _tombstoneIds = ((j['tombstones'] as List<dynamic>?) ?? <dynamic>[])
            .map((dynamic e) => remapQuestionId(e.toString()))
            .toSet();
      } catch (_) {}
    }
    final String? sRaw = prefs.getString(_setsKey);
    if (sRaw != null && sRaw.isNotEmpty) {
      try {
        final List<dynamic> list = jsonDecode(sRaw) as List<dynamic>;
        sets = list
            .map((dynamic e) => QuestionSet.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {
        sets = <QuestionSet>[];
      }
    }
    // বইয়ের built-in প্রশ্ন প্রতিবার যোগ হয়, সেভ করা হয় না,
    // তাই ডুপ্লিকেট হয় না। নিজের প্রশ্ন আর Supabase cache আলাদা থাকে।
    _rebuildQuestions();
    notifyListeners();
  }

  Future<void> _saveQuestions() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _questionsKey,
      jsonEncode(
        _localQuestions.map((Question q) => q.toJson()).toList(),
      ),
    );
  }

  Future<void> _saveSets() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _setsKey,
      jsonEncode(sets.map((QuestionSet s) => s.toJson()).toList()),
    );
  }

  String newId() => DateTime.now().microsecondsSinceEpoch.toString();

  Future<void> addQuestion(Question q) async {
    _localQuestions.add(q);
    _rebuildQuestions();
    await _saveQuestions();
    notifyListeners();
  }

  Future<void> updateQuestion(Question q) async {
    final int i = _localQuestions.indexWhere((Question e) => e.id == q.id);
    if (i >= 0) {
      _localQuestions[i] = q;
    } else {
      _localQuestions.add(q);
    }
    _rebuildQuestions();
    await _saveQuestions();
    notifyListeners();
  }

  Future<void> deleteQuestion(String id) async {
    _localQuestions.removeWhere((Question e) => e.id == id);
    selectedIds.remove(id);
    _rebuildQuestions();
    await _saveQuestions();
    notifyListeners();
  }

  Question? questionById(String id) {
    final String want = remapQuestionId(id);
    for (final Question q in questions) {
      if (q.id == want) return q;
    }
    return null;
  }

  List<Question> questionsOfSet(QuestionSet set) {
    final List<Question> result = <Question>[];
    for (final String id in set.questionIds) {
      final Question? q = questionById(id);
      if (q != null) result.add(q);
    }
    return result;
  }

  Future<void> addSet(QuestionSet set) async {
    sets.insert(0, set);
    await _saveSets();
    notifyListeners();
  }

  Future<void> deleteSet(String id) async {
    sets.removeWhere((QuestionSet e) => e.id == id);
    await _saveSets();
    notifyListeners();
  }

  void toggleSelected(String id) {
    if (selectedIds.contains(id)) {
      selectedIds.remove(id);
    } else {
      selectedIds.add(id);
    }
    notifyListeners();
  }

  void clearSelected() {
    selectedIds.clear();
    notifyListeners();
  }

  void selectAll(Iterable<String> ids) {
    selectedIds.addAll(ids);
    notifyListeners();
  }

  void deselectAll(Iterable<String> ids) {
    selectedIds.removeAll(ids);
    notifyListeners();
  }

  Future<void> _saveSettings() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _settingsKey,
      jsonEncode(<String, dynamic>{
        'theme': themeName,
        'fontScale': fontScale,
        'language': language,
      }),
    );
  }

  Future<void> setTheme(String name) async {
    themeName = name;
    currentPalette = paletteFor(name);
    notifyListeners();
    await _saveSettings();
  }

  Future<void> setLanguage(String lang) async {
    language = lang == 'en' ? 'en' : 'bn';
    notifyListeners();
    await _saveSettings();
  }

  Future<void> setFontScale(double scale) async {
    fontScale = scale.clamp(0.85, 1.35);
    notifyListeners();
    await _saveSettings();
  }

  Future<void> _saveMarks() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _marksKey,
      jsonEncode(<String, dynamic>{
        'reactions': reactions,
        'priorities': priorities,
        'ratings': ratings,
      }),
    );
  }

  Future<void> setReaction(String id, String value) async {
    if (value.isEmpty || reactions[id] == value) {
      reactions.remove(id);
    } else {
      reactions[id] = value;
    }
    notifyListeners();
    await _saveMarks();
  }

  Future<void> setPriority(String id, String value) async {
    if (value.isEmpty) {
      priorities.remove(id);
    } else {
      priorities[id] = value;
    }
    notifyListeners();
    await _saveMarks();
  }

  Future<void> setRating(String id, int value) async {
    if (value <= 0) {
      ratings.remove(id);
    } else {
      ratings[id] = value.clamp(1, 5);
    }
    notifyListeners();
    await _saveMarks();
  }

  /// বিষয়ের তালিকা: data.dart-এর তালিকা + প্রশ্ন থেকে পাওয়া নতুন বিষয়।
  /// Database-এ নতুন বই/বিষয় উঠলে build ছাড়াই এখানে দেখা যাবে।
  /// SSC/HSC-তে বিভাগ মিলতে হবে; বিভাগ ফাঁকা থাকা প্রশ্নের বিষয়
  /// 'সাধারণ' বিভাগে দেখায় (যাতে হারিয়ে না যায়)।
  List<String> subjectsWithRemote(int classNo, String division) {
    classNo = normalizeClassNo(classNo);
    final List<String> result = List<String>.of(subjectsFor(classNo, division));
    for (final Question q in questions) {
      if (normalizeClassNo(q.classNo) != classNo) continue;
      if (classNo > 8) {
        final String d = q.division.isEmpty ? 'সাধারণ' : q.division;
        if (d != division) continue;
      }
      if (q.subject.isNotEmpty && !result.contains(q.subject)) {
        result.add(q.subject);
      }
    }
    return result;
  }

  /// অধ্যায়ের তালিকা: বইয়ের জানা অধ্যায় + প্রশ্ন থেকে পাওয়া নতুন অধ্যায়।
  /// জানা তালিকা না থাকলে প্রশ্নের অধ্যায়গুলোই দেখায় (সাধারণ
  /// 'অধ্যায় ১-১২' নাম দিয়ে ভরে না); প্রশ্নও না থাকলে সাধারণ নাম।
  List<String> chaptersWithRemote(String subject, int classNo) {
    classNo = normalizeClassNo(classNo);
    final List<String> fromQuestions = <String>[];
    for (final Question q in questions) {
      if (normalizeClassNo(q.classNo) != classNo) continue;
      if (q.subject != subject) continue;
      if (q.chapter.isNotEmpty && !fromQuestions.contains(q.chapter)) {
        fromQuestions.add(q.chapter);
      }
    }
    final List<String>? known = subjectChapters['$subject|$classNo'];
    if (known != null) {
      return <String>[
        ...known,
        ...fromQuestions.where((String c) => !known.contains(c)),
      ];
    }
    if (fromQuestions.isNotEmpty) return fromQuestions;
    return chaptersFor(subject, classNo);
  }

  Future<QuestionSet> duplicateSet(QuestionSet set) async {
    final QuestionSet copy = QuestionSet(
      id: newId(),
      name: language == 'en' ? '${set.name} (copy)' : '${set.name} (কপি)',
      questionIds: List<String>.of(set.questionIds),
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    await addSet(copy);
    return copy;
  }
}

/// MCQ-এর সঠিক অপশনের index, উত্তর জানা থাকলে। না জানলে null।
/// বইয়ের উত্তর অপশনের লেখার সঙ্গে মিললে বা ক/খ/গ/ঘ দিয়ে শুরু হলে ধরা হয়।
int? correctOptionIndex(Question q) {
  if (q.options.isEmpty || q.answer.trim().isEmpty) return null;
  final String ans = q.answer.trim();
  const List<String> letters = <String>['ক', 'খ', 'গ', 'ঘ', 'ঙ'];
  // উত্তরের শুরুতে অপশনের অক্ষর: 'গ', 'গ.', 'গ)', 'গ;' (পূর্ণ সমাধানেও এমনই থাকে)।
  for (int i = 0; i < letters.length && i < q.options.length; i++) {
    if (ans == letters[i] ||
        ans.startsWith('${letters[i]})') ||
        ans.startsWith('${letters[i]}.') ||
        ans.startsWith('${letters[i]};') ||
        ans.startsWith('${letters[i]}:')) {
      return i;
    }
  }
  String norm(String s) => s.replaceAll(RegExp(r'\s+'), '').toLowerCase();
  final String na = norm(ans);
  for (int i = 0; i < q.options.length; i++) {
    if (norm(q.options[i]) == na) return i;
  }
  return null;
}
