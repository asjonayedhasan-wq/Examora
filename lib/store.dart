// Examelia local storage (offline, phone-er vitorei thake).
// shared_preferences diye JSON hisebe question ar set save hoy.

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'book_questions.dart';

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

  List<Question> questions = <Question>[];
  List<QuestionSet> sets = <QuestionSet>[];

  /// সিলেক্ট করা প্রশ্নের id — filter বদলালেও থেকে যায়,
  /// তাই আলাদা অধ্যায়/source/type মিলিয়ে এক সেট বানানো যায়।
  final Set<String> selectedIds = <String>{};

  Future<void> load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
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
    questions = <Question>[...builtInBookQuestions(), ...questions];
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
}
