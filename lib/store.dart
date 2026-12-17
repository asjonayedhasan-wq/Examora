// Examelia local storage (offline, phone-er vitorei thake).
// shared_preferences diye JSON hisebe question ar set save hoy.

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'bangla_questions.dart';
import 'bangla_sahitya_questions.dart';
import 'book_questions.dart';
import 'higher_math_questions.dart';
import 'hm_inter1_questions.dart';
import 'hm_inter2_questions.dart';
import 'ict_questions.dart';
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
    };
  }

  factory Question.fromJson(Map<String, dynamic> j) {
    final List<dynamic> rawOptions =
        (j['options'] as List<dynamic>?) ?? <dynamic>[];
    return Question(
      id: (j['id'] ?? '').toString(),
      classNo: (j['classNo'] as num?)?.toInt() ?? 1,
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
      questionIds: rawIds.map((dynamic e) => e.toString()).toList(),
      createdAt: (j['createdAt'] as num?)?.toInt() ?? 0,
    );
  }
}

class Store extends ChangeNotifier {
  Store._();
  static final Store instance = Store._();

  static const String _questionsKey = 'examelia_questions_v1';
  static const String _setsKey = 'examelia_sets_v1';
  static const String _settingsKey = 'examelia_settings_v1';
  static const String _marksKey = 'examelia_marks_v1';

  /// Settings: theme 'white' / 'dark' / 'amoled', font ছোট-বড়।
  String themeName = 'white';
  double fontScale = 1.0;

  /// প্রতি প্রশ্নের reaction / priority / star rating (ফোনেই সেভ থাকে)।
  final Map<String, String> reactions = <String, String>{}; // got/wrong/doubt
  final Map<String, String> priorities = <String, String>{}; // high/medium/low
  final Map<String, int> ratings = <String, int>{}; // 0-5

  List<Question> questions = <Question>[];
  List<QuestionSet> sets = <QuestionSet>[];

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
      } catch (_) {}
    }
    currentPalette = paletteFor(themeName);
    final String? marksRaw = prefs.getString(_marksKey);
    if (marksRaw != null && marksRaw.isNotEmpty) {
      try {
        final Map<String, dynamic> j =
            jsonDecode(marksRaw) as Map<String, dynamic>;
        (j['reactions'] as Map<String, dynamic>? ?? <String, dynamic>{})
            .forEach((String k, dynamic v) => reactions[k] = v.toString());
        (j['priorities'] as Map<String, dynamic>? ?? <String, dynamic>{})
            .forEach((String k, dynamic v) => priorities[k] = v.toString());
        (j['ratings'] as Map<String, dynamic>? ?? <String, dynamic>{}).forEach(
            (String k, dynamic v) => ratings[k] = (v as num?)?.toInt() ?? 0);
      } catch (_) {}
    }
    final String? qRaw = prefs.getString(_questionsKey);
    if (qRaw != null && qRaw.isNotEmpty) {
      try {
        final List<dynamic> list = jsonDecode(qRaw) as List<dynamic>;
        questions = list
            .map((dynamic e) => Question.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {
        questions = <Question>[];
      }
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
    // তাই ডুপ্লিকেট হয় না। নিজের প্রশ্ন আলাদা করে সেভ থাকে।
    questions = <Question>[
      ...builtInBookQuestions(),
      ...builtInHigherMathQuestions(),
      ...builtInBanglaQuestions(),
      ...builtInBanglaSahityaQuestions(),
      ...builtInHmInter1Questions(),
      ...builtInHmInter2Questions(),
      ...builtInIctQuestions(),
      ...questions,
    ];
    notifyListeners();
  }

  Future<void> _saveQuestions() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _questionsKey,
      jsonEncode(
        questions
            .where((Question q) => !q.id.startsWith('book-'))
            .map((Question q) => q.toJson())
            .toList(),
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
    questions.add(q);
    await _saveQuestions();
    notifyListeners();
  }

  Future<void> updateQuestion(Question q) async {
    final int i = questions.indexWhere((Question e) => e.id == q.id);
    if (i >= 0) questions[i] = q;
    await _saveQuestions();
    notifyListeners();
  }

  Future<void> deleteQuestion(String id) async {
    questions.removeWhere((Question e) => e.id == id);
    selectedIds.remove(id);
    await _saveQuestions();
    notifyListeners();
  }

  Question? questionById(String id) {
    for (final Question q in questions) {
      if (q.id == id) return q;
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
      }),
    );
  }

  Future<void> setTheme(String name) async {
    themeName = name;
    currentPalette = paletteFor(name);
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

  Future<QuestionSet> duplicateSet(QuestionSet set) async {
    final QuestionSet copy = QuestionSet(
      id: newId(),
      name: '${set.name} (কপি)',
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
