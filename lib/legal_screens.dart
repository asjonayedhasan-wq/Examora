// Examelia legal screens — Privacy Policy, Terms, Delete account.
// বাংলা + English (Settings-এর ভাষা অনুযায়ী tr() দিয়ে)। একই লেখা
// web/privacy.html আর web/terms.html-এও আছে — এক জায়গায় বদলালে
// অন্য জায়গাতেও বদলাতে হবে।

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'auth_service.dart';
import 'i18n.dart';
import 'theme.dart';

final RegExp _ffLegalLinkRe = RegExp(
    r'(https?://[^\s]+|www\.[^\s]+|[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,})');

class _Section {
  const _Section(this.headingBn, this.headingEn, this.bodyBn, this.bodyEn);
  final String headingBn;
  final String headingEn;
  final String bodyBn;
  final String bodyEn;
}

/// eh: policy লেখার ভেতরের link/email tappable — tap-এ
/// copy হয় (app-এ বাইরের browser খোলার package নেই,
/// তাই copy + বার্তা, ভুয়া 'খুলবে' দাবি নয়)।
class _LegalBody extends StatefulWidget {
  const _LegalBody(this.text);
  final String text;
  @override
  State<_LegalBody> createState() => _LegalBodyState();
}

class _LegalBodyState extends State<_LegalBody> {
  final List<TapGestureRecognizer> _recognizers = <TapGestureRecognizer>[];
  List<InlineSpan> _spans = const <InlineSpan>[];

  @override
  void initState() {
    super.initState();
    _buildSpans();
  }

  @override
  void didUpdateWidget(_LegalBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    // ff M17: recognizer build-এর ভেতরে dispose/তৈরি নয় —
    // লেখা বদলালেই নতুন করে, পুরনো span tree-তে থাকা
    // অবস্থায় tap হারাবে না।
    if (oldWidget.text != widget.text) _buildSpans();
  }

  void _buildSpans() {
    for (final TapGestureRecognizer r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    final List<InlineSpan> spans = <InlineSpan>[];
    int last = 0;
    for (final RegExpMatch m in _ffLegalLinkRe.allMatches(widget.text)) {
      if (m.start > last) {
        spans.add(TextSpan(text: widget.text.substring(last, m.start)));
      }
      String link = m.group(0)!;
      while (link.isNotEmpty &&
          '.,;:!?)\]}>\u201d\u2019\u0964\u201c\u2018"\''
              .contains(link[link.length - 1])) {
        link = link.substring(0, link.length - 1);
      }
      if (link.isEmpty) {
        spans.add(TextSpan(text: m.group(0)));
        last = m.end;
        continue;
      }
      final String copyText = link;
      final TapGestureRecognizer recognizer = TapGestureRecognizer()
        ..onTap = () async {
          bool ok = true;
          try {
            await Clipboard.setData(ClipboardData(text: copyText));
          } catch (_) {
            ok = false;
          }
          if (mounted) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(
                  content: Text(ok
                      ? tr('Copy হয়েছে: $copyText', 'Copied: $copyText')
                      : tr('Copy হয়নি — লেখাটা select করে copy করো',
                          'Copy failed — select the text to copy it'))));
          }
        };
      _recognizers.add(recognizer);
      spans.add(TextSpan(
        text: link,
        recognizer: recognizer,
        style: TextStyle(
          color: kPrimary,
          decoration: TextDecoration.underline,
          decorationColor: kPrimary,
        ),
      ));
      last = m.start + link.length;
    }
    if (last < widget.text.length) {
      spans.add(TextSpan(text: widget.text.substring(last)));
    }
    _spans = spans;
  }

  @override
  void dispose() {
    for (final TapGestureRecognizer r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final TextStyle style = TextStyle(fontSize: 14, height: 1.55, color: kInk);
    return SelectionArea(
      child: RichText(text: TextSpan(style: style, children: _spans)),
    );
  }
}

class _LegalScreen extends StatelessWidget {
  const _LegalScreen({
    required this.title,
    required this.sections,
    required this.updatedBn,
    required this.updatedEn,
  });
  final String title;
  final List<_Section> sections;

  /// প্রতি screen-এর নিজের হালনাগাদের তারিখ — একটা
  /// বদলালে অন্যটার তারিখ ভুল করে বদলে যাবে না।
  final String updatedBn;
  final String updatedEn;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar:
          AppBar(title: Text(title), actions: <Widget>[fontSizeTopButton()]),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              Text(
                tr('শেষ হালনাগাদ: $updatedBn', 'Last updated: $updatedEn'),
                style: TextStyle(color: kMuted, fontSize: 12.5),
              ),
              const SizedBox(height: 8),
              for (final _Section s in sections) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.only(top: 14, bottom: 6),
                  child: Text(
                    tr(s.headingBn, s.headingEn),
                    style: TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800, color: kInk),
                  ),
                ),
                _LegalBody(tr(s.bodyBn, s.bodyEn)),
              ],
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

const List<_Section> _privacySections = <_Section>[
  _Section(
    'Examelia কী',
    'What Examelia is',
    'Examelia শিক্ষক ও শিক্ষার্থীদের জন্য প্রশ্ন বেছে প্রশ্নসেট বানানো, '
        'প্র্যাকটিস আর প্রশ্নপত্র PDF বানানোর অ্যাপ। এই Privacy Policy-তে '
        'বলা আছে অ্যাপ কোন তথ্য নেয়, কেন নেয়, আর তুমি কীভাবে তা মুছে '
        'ফেলতে পারো।',
    'Examelia is an app for teachers and students to pick questions, '
        'build question sets, practise, and make question-paper PDFs. '
        'This Privacy Policy explains what data the app collects, why, '
        'and how you can delete it.',
  ),
  _Section(
    'অ্যাকাউন্টের তথ্য',
    'Account information',
    'Sign up-এর সময় আমরা তোমার নাম, username আর email address নিই। '
        'Password Supabase Auth-এ নিরাপদভাবে (hash করে) থাকে — আমরা বা '
        'অ্যাপ কেউই তোমার আসল password দেখতে পাই না। Google দিয়ে '
        'sign in করলে Google থেকে তোমার নাম আর email address আসে; '
        'Google-এর password আমরা পাই না। Email verification আর '
        'password reset-এর code পাঠাতে তোমার email address ব্যবহার হয়।',
    'When you sign up we collect your name, username and email address. '
        'Your password is stored securely (hashed) by Supabase Auth — '
        'neither we nor the app can see your actual password. If you '
        'sign in with Google, we receive your name and email address '
        'from Google; we never receive your Google password. Your email '
        'address is used to send verification and password-reset codes.',
  ),
  _Section(
    'তোমার সেভ করা সেট আর marks',
    'Your saved sets and marks',
    'তুমি যে প্রশ্নসেট বানাও (সেটের নাম আর বেছে নেওয়া প্রশ্নগুলো) এবং '
        'প্রশ্নে দেওয়া marks (reaction, priority, star rating) তোমার '
        'অ্যাকাউন্টে sync হয়, যাতে অন্য ফোন বা web-এ login করলেও '
        'সেগুলো পাও। এই তথ্য শুধু তোমার অ্যাকাউন্টেই থাকে, অন্য '
        'ব্যবহারকারী দেখতে পায় না। Offline ব্যবহারের জন্য প্রশ্ন আর '
        'তোমার সেট/marks ফোনেও cache থাকে।',
    'The question sets you create (set name and the questions you '
        'picked) and the marks you give questions (reactions, '
        'priorities, star ratings) sync to your account so they are '
        'available when you log in on another phone or the web. This '
        'data belongs only to your account and is not visible to other '
        'users. Questions and your sets/marks are also cached on your '
        'device for offline use.',
  ),
  _Section(
    'প্রশ্নের তথ্য',
    'Question data',
    'অ্যাপের প্রশ্নগুলো (পাঠ্যবই, বোর্ড ও স্কুল/কলেজ প্রশ্ন) আমাদের '
        'database থেকে download হয়ে ফোনে cache হয়। তুমি কোন প্রশ্ন '
        'দেখলে বা বেছে নিলে, সেই আচরণ tracking করা হয় না। প্রশ্নপত্র '
        'PDF তোমার ফোনেই তৈরি হয়।',
    'The questions in the app (textbook, board and school/college '
        'questions) are downloaded from our database and cached on your '
        'device. We do not track which questions you view or pick. '
        'Question-paper PDFs are generated on your device.',
  ),
  _Section(
    'বিজ্ঞাপন ও tracking নেই',
    'No ads, no tracking',
    'Examelia-তে কোনো বিজ্ঞাপন নেই। কোনো analytics বা tracking '
        'SDK ব্যবহার হয় না। আমরা তোমার তথ্য বিক্রি করি না, বিজ্ঞাপনের '
        'জন্য কারো সঙ্গে ভাগও করি না। অ্যাপ তোমার location, contacts, '
        'camera বা microphone নেয় না। তুমি নিজে কোনো ফাইল বেছে দিলে '
        '(যেমন প্রশ্ন import-এর ফাইল) শুধু সেই ফাইলটাই পড়া হয়।',
    'Examelia contains no ads. We use no analytics or tracking SDKs. '
        'We do not sell your data or share it for advertising. The app '
        'does not access your location, contacts, camera or microphone. '
        'If you pick a file yourself (for example a question-import '
        'file), only that file is read.',
  ),
  _Section(
    'কারা তথ্য প্রসেস করে',
    'Who processes the data',
    'অ্যাকাউন্ট আর database রাখার জন্য Supabase ব্যবহার হয়; '
        'কিছু প্রশ্ন ও অনুবাদ Google Firebase (Firestore)-এও থাকে। Google '
        'sign-in বেছে নিলে Google সেই sign-in প্রসেস করে। Web সংস্করণ '
        'Firebase Hosting-এ থাকে; hosting সেবা নিরাপত্তার জন্য সাধারণ '
        'server log (যেমন IP address ও সময়) রাখতে পারে। এই সেবাগুলো '
        'শুধু অ্যাপ চালানোর জন্যই তথ্য প্রসেস করে। সব তথ্য ইন্টারনেটে '
        'encrypted (HTTPS) পথে যায়।',
    'Supabase is used for accounts and the database; some questions '
        'and translations are also stored in Google Firebase '
        '(Firestore). If you choose '
        'Google sign-in, Google processes that sign-in. The web version '
        'is hosted on Firebase Hosting; hosting services may keep '
        'standard server logs (such as IP address and time) for '
        'security. These services process data only to run the app. '
        'All data travels over encrypted connections (HTTPS).',
  ),
  _Section(
    'তথ্য কতদিন থাকে',
    'How long data is kept',
    'তোমার অ্যাকাউন্ট থাকা পর্যন্ত অ্যাকাউন্টের তথ্য, সেভ করা সেট আর '
        'marks থাকে। অ্যাকাউন্ট মুছে ফেললে সেগুলো আমাদের database থেকে '
        'মুছে যায়। সেবাদাতাদের backup বা server log-এ কিছু তথ্য সীমিত '
        'সময় থাকতে পারে, তারপর সেগুলোও মুছে যায়।',
    'Your account information, saved sets and marks are kept while '
        'your account exists. When you delete your account, they are '
        'deleted from our database. Some data may remain in service '
        'providers\' backups or server logs for a limited time, after '
        'which it is also deleted.',
  ),
  _Section(
    'অ্যাকাউন্ট ও তথ্য মুছে ফেলা',
    'Deleting your account and data',
    'অ্যাপের ভিতরে Drawer থেকে অথবা Settings → Privacy থেকে '
        '"Delete account" বেছে নিলেই তোমার profile, সেভ করা সেট, '
        'marks আর login অ্যাকাউন্ট স্থায়ীভাবে মুছে যাবে — এটা ফেরত '
        'আনা যাবে না। Web থেকেও একইভাবে login করে অ্যাকাউন্ট মোছা '
        'যায়: https://examelia.web.app/privacy.html#delete-account\n'
        'কোনো সমস্যা হলে যোগাযোগ করো: rajonayed@gmail.com',
    'Inside the app, choose "Delete account" from the drawer or from '
        'Settings → Privacy. Your profile, saved sets, marks and login '
        'account will be permanently deleted — this cannot be undone. '
        'You can also log in on the web and delete your account the '
        'same way: https://examelia.web.app/privacy.html#delete-account\n'
        'If you have any problem, contact: rajonayed@gmail.com',
  ),
  _Section(
    'Live Exam, Customize আর notification',
    'Live Exam, Customize and notifications',
    'Live Exam-এ শিক্ষক code দিয়ে পরীক্ষা চালালে তোমার নাম/username '
        'আর জমা দেওয়া উত্তর ওই শিক্ষক দেখতে পাবেন, আর ফলাফল তোমার '
        'অ্যাকাউন্টে থাকতে পারে। Customize-এ তুমি নিজের ক্লাস/বিভাগ '
        'বেছে নিলে সেই বাছাই অ্যাপে সেভ থাকে, যাতে শুধু তোমার '
        'বিষয়গুলো দেখায়; Settings থেকে যেকোনো সময় বদলানো বা বন্ধ '
        'করা যায়। Notification অ্যাপের ভেতরেই আসে (যেমন Live Exam '
        'বা নতুন প্রশ্নের খবর) — বিজ্ঞাপনের notification পাঠানো হয় না।',
    'In a Live Exam, when a teacher runs an exam with a code, that '
        'teacher can see your name/username and the answers you '
        'submit, and your result may stay on your account. If you '
        'use Customize to pick your class/group, that choice is '
        'saved in the app so only your subjects are shown; you can '
        'change or turn it off any time in Settings. Notifications '
        'appear inside the app (for example Live Exam or new '
        'question news) — we do not send advertising notifications.',
  ),
  _Section(
    'শিশুদের ব্যবহার',
    'Use by children',
    'Examelia মূলত শিক্ষক ও বড় শিক্ষার্থীদের জন্য। কম বয়সী '
        'শিক্ষার্থী ব্যবহার করলে অভিভাবক বা শিক্ষকের তত্ত্বাবধানে '
        'ব্যবহার করা উচিত। আমরা জেনেশুনে শিশুদের কাছ থেকে আলাদা করে '
        'কোনো তথ্য সংগ্রহ করি না।',
    'Examelia is mainly for teachers and older students. Younger '
        'students should use it under the supervision of a parent, '
        'guardian or teacher. We do not knowingly collect any extra '
        'data from children.',
  ),
  _Section(
    'পরিবর্তন ও যোগাযোগ',
    'Changes and contact',
    'এই Policy বদলালে এই পেজেই নতুন তারিখসহ জানানো হবে। প্রশ্ন '
        'থাকলে যোগাযোগ করো: rajonayed@gmail.com',
    'If this policy changes, the new version will be posted here with '
        'a new date. For questions, contact: rajonayed@gmail.com',
  ),
];

const List<_Section> _termsSections = <_Section>[
  _Section(
    'ব্যবহারের শর্ত',
    'Terms of use',
    'Examelia ব্যবহার করলে তুমি এই শর্তগুলো মেনে নিচ্ছ। না মানলে '
        'অ্যাপ ব্যবহার কোরো না।',
    'By using Examelia you agree to these terms. If you do not agree, '
        'please do not use the app.',
  ),
  _Section(
    'অ্যাকাউন্ট',
    'Your account',
    'সঠিক তথ্য দিয়ে অ্যাকাউন্ট খুলবে এবং password গোপন রাখবে। '
        'তোমার অ্যাকাউন্টে যা হবে তার দায়িত্ব তোমার। কম বয়সী '
        'শিক্ষার্থী অভিভাবক বা শিক্ষকের তত্ত্বাবধানে ব্যবহার করবে।',
    'Create your account with correct information and keep your '
        'password secret. You are responsible for activity on your '
        'account. Younger students should use the app under the '
        'supervision of a parent, guardian or teacher.',
  ),
  _Section(
    'প্রশ্ন ও উত্তর',
    'Questions and answers',
    'অ্যাপের প্রশ্ন পাঠ্যবই, বোর্ড প্রশ্ন ও অন্যান্য শিক্ষামূলক উৎস '
        'থেকে পড়াশোনার কাজে দেওয়া। আমরা যত্ন করে যোগ করলেও সব প্রশ্ন '
        'বা উত্তর নির্ভুল হবেই — এমন নিশ্চয়তা দেওয়া যায় না। পরীক্ষার '
        'আগে গুরুত্বপূর্ণ উত্তর মূল বইয়ের সঙ্গে মিলিয়ে নাও।',
    'Questions in the app come from textbooks, board questions and '
        'other educational sources, provided for study. We add them '
        'carefully, but we cannot guarantee every question or answer '
        'is error-free. Check important answers against the original '
        'book before an exam.',
  ),
  _Section(
    'তোমার বানানো সেট',
    'Sets you create',
    'তুমি যে প্রশ্নসেট ও প্রশ্নপত্র বানাও, সেগুলো তোমার নিজের '
        'পড়াশোনা ও শিক্ষকতার কাজে ব্যবহার করতে পারো। অ্যাপের প্রশ্ন '
        'বাণিজ্যিকভাবে বিক্রি করা বা পুরো প্রশ্নভাণ্ডার কপি করে অন্য '
        'অ্যাপ/ওয়েবসাইটে তোলা যাবে না।',
    'You may use the sets and question papers you create for your own '
        'study and teaching. You may not sell the app\'s questions '
        'commercially or copy the whole question bank into another app '
        'or website.',
  ),
  _Section(
    'Live Exam ও Customize',
    'Live Exam and Customize',
    'Live Exam-এ নিজের উত্তর নিজেই দেবে — অন্যের উত্তর copy করা বা '
        'code অন্যের সঙ্গে ভাগ করে পরীক্ষায় গোলমাল করা যাবে না; '
        'শিক্ষক চাইলে তোমার জমা দেওয়া উত্তর দেখতে পারবেন। '
        'Customize শুধু তোমার দেখার বিষয় বাছাই করে, প্রশ্নের '
        'বিষয়বস্তু বদলায় না।',
    'In a Live Exam, submit your own answers — do not copy '
        'someone else\'s answers or share the code to disrupt an '
        'exam; the teacher can see the answers you submit. '
        'Customize only chooses which subjects you see; it does '
        'not change the questions themselves.',
  ),
  _Section(
    'নিষিদ্ধ ব্যবহার',
    'Prohibited use',
    'অ্যাপ বা সার্ভারে আক্রমণ, অন্যের অ্যাকাউন্টে ঢোকার চেষ্টা, '
        'অস্বাভাবিকভাবে বেশি request পাঠানো, বা আইন ভাঙে এমন কাজে '
        'Examelia ব্যবহার করা যাবে না। এমন হলে অ্যাকাউন্ট বন্ধ করা '
        'হতে পারে।',
    'You may not attack the app or its servers, try to access another '
        'person\'s account, send abusive volumes of requests, or use '
        'Examelia for anything unlawful. Accounts that do so may be '
        'closed.',
  ),
  _Section(
    'সেবা যেমন আছে',
    'Service as-is',
    'Examelia বিনামূল্যে "যেমন আছে" ভিত্তিতে দেওয়া হয়। ইন্টারনেট বা '
        'সার্ভারের সমস্যায় মাঝে মাঝে sync বা download বন্ধ থাকতে '
        'পারে; ফোনে cache করা প্রশ্ন তখনও চলবে। সেবা বদলানো বা বন্ধ '
        'করার অধিকার আমাদের থাকে, তবে বড় বদল আগে জানানোর চেষ্টা '
        'করা হবে।',
    'Examelia is provided free of charge "as is". Sync or downloads '
        'may occasionally be unavailable due to internet or server '
        'problems; cached questions on your device will still work. We '
        'may change or discontinue the service, and will try to give '
        'notice of major changes.',
  ),
  _Section(
    'অ্যাকাউন্ট মোছা',
    'Deleting your account',
    'তুমি যেকোনো সময় অ্যাপের ভিতর থেকে নিজের অ্যাকাউন্ট ও তথ্য '
        'মুছে ফেলতে পারো (Drawer অথবা Settings → Privacy → '
        'Delete account)। মোছা স্থায়ী, ফেরত আনা যায় না।',
    'You can delete your account and data at any time from inside the '
        'app (drawer, or Settings → Privacy → Delete account). '
        'Deletion is permanent and cannot be undone.',
  ),
  _Section(
    'যোগাযোগ',
    'Contact',
    'শর্ত নিয়ে প্রশ্ন থাকলে যোগাযোগ করো: rajonayed@gmail.com',
    'For questions about these terms, contact: '
        'rajonayed@gmail.com',
  ),
];

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});
  @override
  Widget build(BuildContext context) => _LegalScreen(
        title: tr('Privacy Policy (গোপনীয়তা নীতি)', 'Privacy Policy'),
        sections: _privacySections,
        updatedBn: '৩০ ডিসেম্বর ২০২৬',
        updatedEn: '30 December 2026',
      );
}

class TermsScreen extends StatelessWidget {
  const TermsScreen({super.key});
  @override
  Widget build(BuildContext context) => _LegalScreen(
        title: tr('Terms (ব্যবহারের শর্ত)', 'Terms of Use'),
        sections: _termsSections,
        updatedBn: '৩০ ডিসেম্বর ২০২৬',
        updatedEn: '30 December 2026',
      );
}

/// অ্যাকাউন্ট মোছা — Settings → Privacy / Drawer থেকে আসা যায়।
/// সবার জন্যই Examelia app password লাগবে (Google অ্যাকাউন্টেও
/// setup-এ set করা password, Google-এর password নয়)। যেই
/// অ্যাকাউন্টে সত্যিই password set নেই, সেখানে DELETE লিখতে হবে।
class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({super.key});
  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  bool? _lastHasPassword;

  // ef: identity বদলালে (password যোগ/বাদ) label/helper
  // পুরনো থেকে যেত — auth change-এ rebuild। Delete logic
  // আগের মতোই, শুধু UI হালনাগাদ।
  void _onAuthChanged() {
    if (!mounted) return;
    final bool has = AuthController.instance.hasPasswordIdentity;
    if (_lastHasPassword != null && _lastHasPassword != has) {
      _password.clear();
    }
    _lastHasPassword = has;
    setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _lastHasPassword = AuthController.instance.hasPasswordIdentity;
    AuthController.instance.addListener(_onAuthChanged);
  }

  final TextEditingController _password = TextEditingController();
  bool _busy = false;
  // eg audit: dialog খোলার আগেই guard — _busy বসত dialog-এর
  // পরে, তাই double-tap-এ দুটো confirm dialog খুলত।
  bool _confirming = false;

  @override
  void dispose() {
    AuthController.instance.removeListener(_onAuthChanged);
    _password.dispose();
    super.dispose();
  }

  void _msg(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _confirmAndDelete() async {
    if (_busy || _confirming) return;
    setState(() => _confirming = true);
    try {
      await _confirmAndDeleteInner();
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  Future<void> _confirmAndDeleteInner() async {
    final AuthController auth = AuthController.instance;
    final bool hasPassword = auth.hasPasswordIdentity;
    if (hasPassword && _password.text.isEmpty) {
      _msg(tr('নিশ্চিত করতে তোমার Examelia password দাও',
          'Enter your Examelia password to confirm'));
      return;
    }
    if (!hasPassword && _password.text.trim() != 'DELETE') {
      _msg(tr('নিশ্চিত করতে DELETE লেখো', 'Type DELETE to confirm'));
      return;
    }
    final bool? yes = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text(tr('অ্যাকাউন্ট মুছে ফেলবে?', 'Delete your account?')),
        content: Text(tr(
          'তোমার profile, সেভ করা সব সেট, marks আর login অ্যাকাউন্ট '
              'স্থায়ীভাবে মুছে যাবে। এটা ফেরত আনা যাবে না।',
          'Your profile, all saved sets, marks and login account will '
              'be permanently deleted. This cannot be undone.',
        )),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(tr('না, থাক', 'Cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: kBad, foregroundColor: kOnBad),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(tr('হ্যাঁ, মুছে ফেলো', 'Yes, delete')),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    // ff M17: dialog খোলা অবস্থায় identity বদলালে password
    // মুছে যেতে পারে — delete শুরুর মুহূর্তে আবার যাচাই,
    // খালি password-এ 'Password ভুল' চেষ্টা নয়।
    final bool hasPasswordNow = auth.hasPasswordIdentity;
    if (hasPasswordNow != hasPassword ||
        (hasPasswordNow && _password.text.isEmpty) ||
        (!hasPasswordNow && _password.text.trim() != 'DELETE')) {
      _msg(tr('আবার নিশ্চিত করে চেষ্টা করো',
          'Please confirm again and retry'));
      return;
    }
    setState(() => _busy = true);
    try {
      await auth.deleteAccount(
          password: hasPassword ? _password.text : '',
          deleteConfirm: hasPassword ? '' : _password.text);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (BuildContext ctx) => AlertDialog(
          title: Text(tr('অ্যাকাউন্ট মুছে গেছে', 'Account deleted')),
          content: Text(tr(
            'তোমার অ্যাকাউন্ট আর তথ্য মুছে ফেলা হয়েছে। আবার ব্যবহার '
                'করতে চাইলে নতুন করে sign up করতে হবে।',
            'Your account and data have been deleted. To use Examelia '
                'again you will need to sign up as a new user.',
          )),
          actions: <Widget>[
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(tr('ঠিক আছে', 'OK')),
            ),
          ],
        ),
      );
      if (mounted) {
        // ff M17: এই screen-ই প্রথম route হলে popUntil কিছু
        // করে না — তখন root-এর auth overlay-ই সামনে আসবে
        // (delete-এর পর phase signedOut), আটকে থাকা নয়।
        final NavigatorState nav = Navigator.of(context);
        if (nav.canPop()) {
          nav.popUntil((Route<dynamic> r) => r.isFirst);
        }
      }
    } catch (e) {
      if (!mounted) return;
      if (e.toString().contains('delete-account-incomplete')) {
        _msg(tr(
          'তোমার তথ্য মুছে গেছে, কিন্তু login অ্যাকাউন্ট মোছা শেষ হয়নি — '
              'একটু পরে আবার চেষ্টা করো, না হলে যোগাযোগ করো: '
              'rajonayed@gmail.com',
          'Your data was deleted but removing the login account did not '
              'finish — please try again in a bit, or contact: '
              'rajonayed@gmail.com',
        ));
      } else if (e.toString().contains('wrong-current-password')) {
        _msg(tr('Password ভুল হয়েছে — কিছুই মোছা হয়নি। আবার চেষ্টা করো।',
            'Wrong password — nothing was deleted. Please try again.'));
      } else {
        _msg(friendlyAuthError(e));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AuthController auth = AuthController.instance;
    final bool hasPassword = auth.hasPasswordIdentity;
    return Scaffold(
      appBar: AppBar(
          title: Text(tr('Delete account', 'Delete account')),
          actions: <Widget>[fontSizeTopButton()]),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              Card(
                color: kBadBg,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Icon(Icons.warning_amber_rounded, color: kBad),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          tr(
                            'অ্যাকাউন্ট মুছলে তোমার profile (নাম, username, '
                                'email), সেভ করা সব প্রশ্নসেট, marks আর '
                                'login অ্যাকাউন্ট স্থায়ীভাবে মুছে যাবে। '
                                'এটা ফেরত আনা যাবে না।',
                            'Deleting your account permanently removes your '
                                'profile (name, username, email), all saved '
                                'question sets, marks and your login '
                                'account. This cannot be undone.',
                          ),
                          style: TextStyle(color: kBad, height: 1.45),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _password,
                // ff M17: busy/confirm চলাকালে field বন্ধ।
                enabled: !_busy && !_confirming,
                obscureText: hasPassword,
                decoration: InputDecoration(
                  labelText: hasPassword
                      ? tr('তোমার Examelia Password', 'Your Examelia password')
                      : tr(
                          'নিশ্চিত করতে DELETE লেখো', 'Type DELETE to confirm'),
                  prefixIcon: const Icon(Icons.lock_outline),
                  helperText: hasPassword
                      ? tr(
                          'Google দিয়ে sign in করলেও Examelia-তে set করা '
                              'password-টাই দাও (Google-এর password নয়)। '
                              'ভুল password হলে কিছুই মুছবে না।',
                          'Even if you signed in with Google, enter the '
                              'password you set in Examelia (not your '
                              'Google password). A wrong password '
                              'deletes nothing.')
                      : tr(
                          'এই অ্যাকাউন্টে password set নেই, তাই DELETE '
                              'লিখে নিশ্চিত করো।',
                          'This account has no password set, so type '
                              'DELETE to confirm.'),
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                    backgroundColor: kBad, foregroundColor: kOnBad),
                onPressed: _busy ? null : _confirmAndDelete,
                icon: _busy
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: kOnBad))
                    : const Icon(Icons.delete_forever_outlined),
                label: Text(tr('অ্যাকাউন্ট স্থায়ীভাবে মুছে ফেলো',
                    'Permanently delete my account')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
