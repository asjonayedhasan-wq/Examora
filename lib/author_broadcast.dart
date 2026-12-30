// es: পরিচালনা (author) থেকে user-দের notification পাঠানো
// (akter, 2026-12-30)। এই screen শুধু author-ই খুলতে পারে
// (Notification screen-এ বাটনটাই শুধু author দেখে), আর আসল
// অধিকার server-এ: RPC examelia_author_broadcast ভেতরে
// is_author() যাচাই করে — সাধারণ user ডাকলেও পাঠাতে পারবে না।
// SQL: examelia-author-notification-sound-run-once.sql

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_service.dart';
import 'i18n.dart';
import 'theme.dart';

class AuthorBroadcastScreen extends StatefulWidget {
  const AuthorBroadcastScreen({super.key});

  @override
  State<AuthorBroadcastScreen> createState() => _AuthorBroadcastScreenState();
}

class _AuthorBroadcastScreenState extends State<AuthorBroadcastScreen> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _body = TextEditingController();
  int _targetClass = 0; // 0 = সবাই, 9 = SSC, 11 = HSC, 13 = Admission
  bool _sending = false;
  String? _error;
  String? _done;

  List<(int, String)> get _audiences => <(int, String)>[
        (0, tr('সব user', 'All users')),
        for (int c = 1; c <= 8; c++)
          (c, tr('শুধু Class ${numStr(c)}', 'Only Class $c')),
        (9, tr('শুধু SSC (Class ৯–১০)', 'Only SSC (Class 9–10)')),
        (11, tr('শুধু HSC (Class ১১–১২)', 'Only HSC (Class 11–12)')),
        (13, tr('শুধু Admission', 'Only Admission')),
      ];

  String get _audienceLabel => _audiences
      .firstWhere(((int, String) a) => a.$1 == _targetClass,
          orElse: () => _audiences.first)
      .$2;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final String title = _title.text.trim();
    final String body = _body.text.trim();
    if (_sending) return;
    if (title.isEmpty || body.isEmpty) {
      setState(() => _error = tr(
          'শিরোনাম আর লেখা — দুটোই দাও।', 'Write both a title and a message.'));
      return;
    }
    // ভুল করে সবার কাছে চলে যাওয়া রোধে confirm।
    final bool? yes = await showDialog<bool>(
      context: context,
      builder: (BuildContext c) => AlertDialog(
        title: Text(tr('Notification পাঠাবে?', 'Send this notification?')),
        content: Text(tr(
            'কারা পাবে: $_audienceLabel\n\n$title\n$body\n\nপাঠানোর পর ফেরত নেওয়া যাবে না। তুমি নিজেও পাবে (ঠিকমতো গেছে কিনা দেখার জন্য)।',
            'Who gets it: $_audienceLabel\n\n$title\n$body\n\nThis cannot be undone. You will receive it too (to confirm it arrived).')),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(tr('না, থাক', 'Cancel'))),
          FilledButton.icon(
            icon: const Icon(Icons.send, size: 17),
            onPressed: () => Navigator.pop(c, true),
            label: Text(tr('পাঠাও', 'Send')),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() {
      _sending = true;
      _error = null;
      _done = null;
    });
    try {
      if (!supabaseConfigured || AuthController.instance.user == null) {
        throw StateError('not_signed_in');
      }
      final dynamic r = await Supabase.instance.client
          .rpc<dynamic>('examelia_author_broadcast', params: <String, dynamic>{
        'p_title': title,
        'p_body': body,
        'p_target_class': _targetClass,
      }).timeout(const Duration(seconds: 30));
      final Object? rawSent = r is Map ? r['sent'] : null;
      final int sent =
          rawSent is num ? rawSent.toInt() : int.tryParse('$rawSent') ?? 0;
      if (!mounted) return;
      setState(() {
        // ff: sent = তৈরি হওয়া notification-এর সংখ্যা,
        // পৌঁছানোর প্রমাণ নয় — ভাষা সৎ।
        _done = tr(
            'পাঠানো হয়েছে ✓ ${numStr(sent)} জন user-এর জন্য notification তৈরি হয়েছে। যাদের app খোলা আছে তারা শব্দসহ এখনই পাবে; বাকিরা app খুললেই দেখবে।',
            'Sent ✓ Notifications created for ${sent} users. Those with the app open get it now with sound; others will see it when they open the app.');
        _title.clear();
        _body.clear();
      });
    } catch (e) {
      if (!mounted) return;
      final String msg = e.toString();
      setState(() => _error = e is TimeoutException
          ? tr(
              'উত্তর আসতে দেরি হয়েছে — পাঠানো হয়ে থাকতে পারে। আবার পাঠানোর আগে নিজের Notification দেখে নিশ্চিত হও (নইলে duplicate যাবে)।',
              'The reply timed out — it may already have been sent. Check your own Notifications before sending again (otherwise duplicates).')
          : msg.contains('too_fast')
          ? tr(
              'একটু আগে একটা পাঠানো হয়েছে — ১ মিনিট পরে আবার পাঠাও (ভুল করে দুবার যাওয়া রোধে)।',
              'One was just sent — wait a minute before sending again (prevents accidental duplicates).')
          : msg.contains('not_author')
              ? tr('শুধু পরিচালনা (author) notification পাঠাতে পারে।',
                  'Only the management (author) can send notifications.')
              : (msg.contains('PGRST202') ||
                      msg.contains('42883') ||
                      msg.contains('does not exist') ||
                      msg.contains('Could not find'))
                  ? tr(
                      'Notification পাঠানোর SQL এখনো Run হয়নি। Supabase-এ examelia-author-notification-sound-run-once.sql Run করে আবার আসো।',
                      'The notification SQL has not been run yet. Run examelia-author-notification-sound-run-once.sql in Supabase and come back.')
                  : tr('পাঠানো যায়নি — ইন্টারনেট দেখে আবার চেষ্টা করো।',
                      'Could not send — check internet and try again.'));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // দ্বিতীয় দরজা: কোনোভাবে সাধারণ user এখানে এলেও
    // compose দেখবে না (server RPC-তেও যাচাই আছে)।
    if (!AuthController.instance.isAuthor) {
      return Scaffold(
        backgroundColor: kBg,
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          title: Text(tr('Notification পাঠাও', 'Send notification')),
        ),
        body: Center(
          child: Text(
            tr('এটা শুধু পরিচালনার জন্য।', 'This is for the management only.'),
            style: TextStyle(color: kMuted, fontWeight: FontWeight.w700),
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(tr('Notification পাঠাও', 'Send notification')),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              Text(
                tr('এখান থেকে লিখলে user-দের Notification menu-তে যাবে, app খোলা থাকলে সুন্দর শব্দও হবে। Class বেছে দিলে Customize-এ সেই class বেছে রাখা user-রাই দেখবে; Customize বন্ধ রাখা user সব দেখবে।',
                    'What you write here goes to users\' Notification menu, with a pleasant sound if their app is open. If you pick a class, users who chose that class in Customize will see it; users with Customize off see everything.'),
                style: TextStyle(color: kMuted, fontSize: 13, height: 1.45),
              ),
              const SizedBox(height: 14),
              if (_error != null) ...<Widget>[
                Card(
                  child: ListTile(
                    leading: Icon(Icons.error_outline, color: kAmber),
                    title: Text(_error!),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (_done != null) ...<Widget>[
                Card(
                  child: ListTile(
                    leading: Icon(Icons.check_circle, color: kGood),
                    title: Text(_done!),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(tr('কারা পাবে?', 'Who gets it?'),
                          style: TextStyle(
                              fontWeight: FontWeight.w900, color: kInk)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          for (final (int, String) a in _audiences)
                            ChoiceChip(
                              label: Text(a.$2),
                              selected: _targetClass == a.$1,
                              onSelected: _sending
                                  ? null
                                  : (_) => setState(() => _targetClass = a.$1),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _title,
                        maxLength: 80,
                        decoration: InputDecoration(
                          labelText: tr('শিরোনাম', 'Title'),
                          hintText: tr('যেমন: নতুন প্রশ্ন যোগ হয়েছে',
                              'e.g. New questions added'),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _body,
                        maxLength: 500,
                        minLines: 3,
                        maxLines: 8,
                        decoration: InputDecoration(
                          labelText: tr('লেখা', 'Message'),
                          hintText: tr('বিস্তারিত লেখো…', 'Write the details…'),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          icon: _sending
                              ? const SizedBox(
                                  width: 17,
                                  height: 17,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.send, size: 18),
                          label: Text(_sending
                              ? tr('পাঠানো হচ্ছে…', 'Sending…')
                              : tr('$_audienceLabel — পাঠাও',
                                  'Send to $_audienceLabel')),
                          onPressed: _sending ? null : _send,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
