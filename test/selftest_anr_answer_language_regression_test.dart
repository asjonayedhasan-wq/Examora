import 'dart:io';

import 'package:examelia/math_text.dart';
import 'package:examelia/screens.dart';
import 'package:flutter_test/flutter_test.dart';

String _noSpace(String s) => s.replaceAll(RegExp(r'\s+'), '');

void main() {
  group('CQ answer step formatting (screenshot 2026-12-23)', () {
    // Screenshot-এর উত্তর (খ + গ অংশ), হুবহু লেখা।
    const String answer = 'খ) x=cosecA−cotA=(1−cosA)/sinA। তাহলে 1+x²='
        '(sin²A+(1−cosA)²)/sin²A=(sin²A+1−2cosA+cos²A)/sin²A='
        '(2−2cosA)/sin²A এবং 1−x²=(sin²A−(1−2cosA+cos²A))/sin²A='
        '(2cosA−2cos²A)/sin²A=(2cosA(1−cosA))/sin²A। '
        'ভাগ করলে (1+x²)/(1−x²)=1/cosA=secA। (দেখানো হলো) '
        'গ) cosec²A−cot²A=1 বলে (cosecA−cotA)(cosecA+cotA)=1, '
        'অর্থাৎ xy=1, y=1/x। তাই x/y=x²=7−4√3=(2−√3)², '
        'x=2−√3 (ধনাত্মক)। আবার x=(1−cosA)/sinA; A=30° হলে '
        'x=(1−√3/2)/(1/2)=2−√3। সুতরাং A=30°।';

    test('only line breaks added — no content invented or lost', () {
      final String out = formatAnswerSteps(answer);
      expect(_noSpace(out), _noSpace(answer));
    });

    test('parts and steps start on their own lines', () {
      final String out = formatAnswerSteps(answer);
      final List<String> lines = out.split('\n');
      expect(lines.any((String l) => l.startsWith('খ)')), isTrue);
      expect(lines.any((String l) => l.startsWith('গ)')), isTrue);
      expect(lines.any((String l) => l.startsWith('তাহলে')), isTrue);
      expect(lines.any((String l) => l.startsWith('এবং')), isTrue);
      expect(lines.any((String l) => l.startsWith('ভাগ করলে')), isTrue);
      expect(lines.any((String l) => l.startsWith('সুতরাং')), isTrue);
      // (দেখানো হলো) আগের ধাপের সঙ্গেই থাকে।
      expect(out, contains('secA।\n(দেখানো হলো)'));
    });

    test('short answer and short sentence stay on one line', () {
      expect(formatAnswerSteps('উত্তর: গ'), 'উত্তর: গ');
      expect(formatAnswerSteps('ক এবং খ দুটোই ঠিক।'), 'ক এবং খ দুটোই ঠিক।');
      expect(formatAnswerSteps('x=5'), 'x=5');
    });

    test('idempotent', () {
      final String once = formatAnswerSteps(answer);
      expect(formatAnswerSteps(once), once);
    });

    test('answer view and paper use answerSteps + taller line height', () {
      final String screens = File('lib/screens.dart').readAsStringSync();
      final String paper = File('lib/paper_pdf.dart').readAsStringSync();
      final String math = File('lib/math_text.dart').readAsStringSync();
      expect(screens, contains('answerSteps: true'));
      expect(paper, contains('paperAnswerLineHeight'));
      expect(paper, contains('formatAnswerSteps'));
      expect(math, contains('2.0'));
    });
  });

  group('Self Test: no CQ, source, time', () {
    test('only MCQ and Short allowed', () {
      expect(selfTestTypes, <String>['mcq', 'short']);
      expect(selfTestTypeAllowed('cq'), isFalse);
      expect(selfTestTypeAllowed('mcq'), isTrue);
      expect(selfTestTypeAllowed('short'), isTrue);
    });

    test('default minutes = question count (MCQ and Short)', () {
      expect(selfTestDefaultMinutes(50), 50);
      expect(selfTestDefaultMinutes(10), 10);
      expect(selfTestDefaultMinutes(1), 1);
    });

    test('source groups expand to real server sources', () {
      expect(expandSourcesForServer(<String>{''}), <String>{''});
      expect(expandSourcesForServer(<String>{'board'}), <String>{'board'});
      expect(expandSourcesForServer(<String>{'school_college'}),
          containsAll(<String>['school', 'college']));
      expect(expandSourcesForServer(<String>{'textbook'}),
          containsAll(<String>['textbook', 'book', 'akkharpatra', 'mahbub']));
      expect(expandSourcesForServer(<String>{'board', 'extra'}),
          <String>{'board', 'extra'});
      // Download করা pool-এর local match-ও একই group বোঝে।
      expect(autoSourcesMatch(<String>{'school_college'}, 'college'), isTrue);
      expect(autoSourcesMatch(<String>{'textbook'}, 'book'), isTrue);
      expect(autoSourcesMatch(<String>{'board'}, 'extra'), isFalse);
    });

    test('setup has no CQ option, has source chips, manual time kept', () {
      final String s = File('lib/screens.dart').readAsStringSync();
      final int start = s.indexOf('class _SelfTestSetupScreenState');
      final int end = s.indexOf('class SelfTestScreen');
      final String body = s.substring(start, end);
      expect(body, contains('for (final String t in selfTestTypes)'));
      expect(body, isNot(contains("'cq': 2")));
      expect(
          body, contains('autoSourceOptionsFor(_classNo, subject: _subject)'));
      expect(body, contains('expandSourcesForServer(_sources)'));
      expect(body, contains('_minutesManual'));
      expect(body, contains('selfTestDefaultMinutes(_count)'));
      // Build-এ পুরো বিষয় scan করে _pool.length নয়।
      expect(body, isNot(contains('numStr(_pool.length)')));
      expect(body, contains('_loadedCount'));
    });

    test('exam: timer isolated, Short writing + self-mark, batch save', () {
      final String s = File('lib/screens.dart').readAsStringSync();
      final int start = s.indexOf('class _SelfTestScreenState');
      final String body =
          s.substring(start, s.indexOf('// ---- Live Exam', start));
      // Timer পুরো তালিকা rebuild করে না।
      expect(body, contains('ValueNotifier<int> _secondsLeft'));
      expect(body, isNot(contains('setState(() => _secondsLeft--);')));
      // CQ পরীক্ষায় ঢোকে না।
      expect(body, contains('selfTestTypeAllowed(q.type)'));
      // Short: লেখার field + সঠিক উত্তর + নিজে mark।
      expect(body, contains('তোমার উত্তর এখানে লেখো'));
      expect(body, contains('_markShort'));
      expect(body, contains('সঠিক উত্তর'));
      // Submit batch-এ, প্রতি প্রশ্নে আলাদা save নয়।
      expect(body, contains('setReactionsBatch'));
      expect(body, isNot(contains('setReactionValue')));
    });
  });

  group('ANR fixes', () {
    test('marks save debounced, not per question', () {
      final String s = File('lib/store.dart').readAsStringSync();
      expect(s, contains('_scheduleSaveMarks'));
      expect(s, contains('Duration(milliseconds: 600)'));
    });

    test('filter panel counts cached', () {
      final String s = File('lib/screens.dart').readAsStringSync();
      expect(s, contains('_filterCountsSig'));
      expect(s, contains('_passagesCached'));
      expect(s, contains('containsFolded'));
    });

    test('containsFolded: Bengali direct, Latin case-insensitive', () {
      expect(containsFolded('ত্রিভুজের ক্ষেত্রফল', 'ত্রিভুজ'), isTrue);
      expect(containsFolded('Find the Value', 'value'), isTrue);
      expect(containsFolded('Find the Value', 'area'), isFalse);
    });
  });

  group('auth language toggle (visual only)', () {
    test('toggle in auth shell, same Store language, auth logic untouched', () {
      final String ui = File('lib/auth_screens.dart').readAsStringSync();
      expect(ui, contains('_LanguageToggle'));
      expect(ui, contains("seg('বাংলা', 'bn')"));
      expect(ui, contains("seg('English', 'en')"));
      expect(ui, contains('Store.instance.setLanguage(value)'));
    });
  });
  liveExamTests();
}

void liveExamTests() {
  group('Live Exam + timer persist + MCQ lock', () {
    final String s = File('lib/screens.dart').readAsStringSync();
    final String sql =
        File('supabase/examelia-live-exam-run-once.sql').readAsStringSync();

    test('menu Live Exam, code only no link', () {
      expect(s, contains("Icons.live_tv, 'Live Exam'"));
      expect(s, contains('class LiveExamHomeScreen'));
      expect(s, contains('class LiveExamCreateScreen'));
      expect(s, contains('class LiveExamTakeScreen'));
      expect(s, isNot(contains('examelia.web.app/?exam=')));
    });

    test('tutor-chosen code validated + uniqueness checked', () {
      expect(liveExamCodeValid('math3-2026'), isTrue);
      expect(liveExamCodeValid('ab'), isFalse);
      expect(liveExamCodeValid('has space'), isFalse);
      expect(liveExamCodeValid('বাংলা'), isFalse);
      expect(liveExamNormalizeCode(' Math3 '), 'math3');
      expect(liveExamSuggestCode().length, 8);
      expect(s, contains('examelia_live_code_available'));
      expect(sql, contains('code text not null unique'));
      expect(sql, contains("raise exception 'code_taken'"));
    });

    test('answers hidden before submit: RLS + RPC strips answers', () {
      expect(sql, contains('enable row level security'));
      expect(sql, contains('live_exams_select_own'));
      expect(sql, contains('tutor_id = auth.uid()'));
      // start RPC running অবস্থায় questions দেয়, correct দেয় না
      final int start = sql.indexOf('examelia_live_start');
      final String startBody = sql.substring(start, start + 3200);
      final int running = startBody.indexOf("'status', 'running'");
      expect(startBody.substring(running), isNot(contains("'correct'")));
      expect(sql, contains('examelia_live_submit'));
      expect(sql, contains('examelia_live_results'));
    });

    test('timer keeps counting: server end_at + local session', () {
      expect(sql, contains('end_at timestamptz not null'));
      expect(sql, contains('now() + make_interval(mins => v_exam.minutes)'));
      expect(s, contains('liveExamSessionKey'));
      expect(s, contains('selfTestSessionKey'));
      expect(s, contains('_remainingSeconds()'));
      expect(s, contains('auto-submit'));
    });

    test('MCQ locked once chosen in Self Test and Live Exam', () {
      final int selfStart = s.indexOf('class _SelfTestScreenState');
      final String selfBody =
          s.substring(selfStart, s.indexOf('// ---- Live Exam', selfStart));
      expect(selfBody, contains('_answers.containsKey(q.id)'));
      expect(selfBody, contains('Icons.lock'));
      final int liveStart = s.indexOf('class _LiveExamScreenState');
      final String liveBody = s.substring(
          liveStart, s.indexOf('class LiveExamResultView', liveStart));
      expect(liveBody, contains('onTap: chosen != null'));
      expect(liveBody, contains('Icons.lock'));
      expect(liveBody, contains('_persistSession()'));
    });
  });
}
