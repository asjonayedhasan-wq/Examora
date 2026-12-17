// Examelia login/signup screens — Bengali, teal/amber, নিজস্ব design।

import 'package:flutter/material.dart';

import 'auth_service.dart';
import 'data.dart';
import 'screens.dart' show SettingsScreen, exameliaTab;
import 'store.dart';
import 'theme.dart';

Widget _logoHeader(String subtitle) {
  return Column(
    children: <Widget>[
      Container(
        width: 64,
        height: 64,
        decoration: BoxDecoration(
          color: kAmber,
          borderRadius: BorderRadius.circular(18),
        ),
        child: const Icon(Icons.check, color: Color(0xFF0A5C53), size: 36),
      ),
      const SizedBox(height: 12),
      Text.rich(
        TextSpan(children: <InlineSpan>[
          TextSpan(
            text: 'Exam',
            style: TextStyle(
                fontSize: 30, fontWeight: FontWeight.w900, color: kInk),
          ),
          TextSpan(
            text: 'elia',
            style: TextStyle(
                fontSize: 30, fontWeight: FontWeight.w900, color: kAmber),
          ),
        ]),
      ),
      const SizedBox(height: 4),
      Text(subtitle, style: TextStyle(color: kMuted, fontSize: 13)),
    ],
  );
}

Widget _authScaffold(BuildContext context, Widget child) {
  final double w = MediaQuery.of(context).size.width;
  return Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: w >= 700 ? 440 : 560),
            child: child,
          ),
        ),
      ),
    ),
  );
}

void _showError(BuildContext context, Object e) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(friendlyAuthError(e))),
  );
}

class SetupNeededScreen extends StatelessWidget {
  const SetupNeededScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return _authScaffold(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _logoHeader('প্রশ্ন বানাও • প্র্যাকটিস করো • সেট সেভ রাখো'),
          const SizedBox(height: 24),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(children: <Widget>[
                    Icon(Icons.cloud_off, color: kAmber),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text('Supabase setup বাকি আছে',
                          style: TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w800)),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  Text(
                    'এই build-এ Supabase-এর ঠিকানা দেওয়া হয়নি, তাই login '
                    'চালু করা যাচ্ছে না। SUPABASE_SETUP_BN.md ফাইলের ধাপগুলো '
                    'শেষ করে GitHub secrets-এ EXAMELIA_SUPABASE_URL আর '
                    'EXAMELIA_SUPABASE_ANON_KEY বসিয়ে আবার build দিলেই '
                    'login চালু হবে।',
                    style: TextStyle(color: kMuted, height: 1.45),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AuthLoadingScreen extends StatelessWidget {
  const AuthLoadingScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return _authScaffold(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _logoHeader('একটু অপেক্ষা করো…'),
          const SizedBox(height: 24),
          CircularProgressIndicator(color: kPrimary),
        ],
      ),
    );
  }
}

/// Login + Sign up একই জায়গায়, tab বদলে।
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _isSignup = false;
  bool _busy = false;
  bool _showPassword = false;
  final TextEditingController _name = TextEditingController();
  final TextEditingController _username = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _password2 = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _email.dispose();
    _password.dispose();
    _password2.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final AuthController auth = AuthController.instance;
    setState(() => _busy = true);
    try {
      if (_isSignup) {
        if (_name.text.trim().isEmpty || _username.text.trim().isEmpty) {
          throw Exception('name username লাগবে');
        }
        if (_password.text != _password2.text) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('দুটো password এক হয়নি — আবার লেখো')));
          return;
        }
        final bool needsCode = await auth.signUp(
          name: _name.text,
          username: _username.text,
          email: _email.text,
          password: _password.text,
        );
        if (!mounted) return;
        if (needsCode) {
          await Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => OtpScreen(email: _email.text.trim()),
          ));
        }
      } else {
        await auth.signIn(_email.text, _password.text);
      }
    } catch (e) {
      if (!mounted) return;
      if (e.toString().contains('email not confirmed')) {
        await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => OtpScreen(email: _email.text.trim()),
        ));
      } else if (e.toString().contains('name username')) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('নাম আর username দুটোই লিখতে হবে')));
      } else {
        _showError(context, e);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _google() async {
    setState(() => _busy = true);
    try {
      await AuthController.instance.signInWithGoogle();
    } catch (e) {
      if (mounted) _showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _authScaffold(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _logoHeader('প্রশ্ন বানাও • প্র্যাকটিস করো • নিজের সেট সেভ রাখো'),
          const SizedBox(height: 22),
          SegmentedButton<bool>(
            segments: const <ButtonSegment<bool>>[
              ButtonSegment<bool>(value: false, label: Text('Login')),
              ButtonSegment<bool>(value: true, label: Text('Sign up')),
            ],
            selected: <bool>{_isSignup},
            onSelectionChanged: (Set<bool> v) =>
                setState(() => _isSignup = v.first),
          ),
          const SizedBox(height: 16),
          if (_isSignup) ...<Widget>[
            TextField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'তোমার নাম',
                prefixIcon: Icon(Icons.person_outline),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _username,
              decoration: const InputDecoration(
                labelText: 'Username',
                prefixIcon: Icon(Icons.alternate_email),
              ),
            ),
            const SizedBox(height: 10),
          ],
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Gmail / Email',
              prefixIcon: Icon(Icons.mail_outline),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _password,
            obscureText: !_showPassword,
            decoration: InputDecoration(
              labelText: 'Password',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                icon: Icon(_showPassword
                    ? Icons.visibility_off
                    : Icons.visibility),
                onPressed: () =>
                    setState(() => _showPassword = !_showPassword),
              ),
            ),
          ),
          if (_isSignup) ...<Widget>[
            const SizedBox(height: 10),
            TextField(
              controller: _password2,
              obscureText: !_showPassword,
              decoration: const InputDecoration(
                labelText: 'আবার Password',
                prefixIcon: Icon(Icons.lock_outline),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Sign up-এর পর email-এ verification code যাবে। '
              'Code দিলেই অ্যাকাউন্ট তৈরি হয়ে যাবে।',
              style: TextStyle(color: kMuted, fontSize: 12.5),
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : Text(_isSignup ? 'Sign up করো' : 'Login করো'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _busy ? null : _google,
            icon: const Icon(Icons.g_mobiledata, size: 26),
            label: const Text('Continue with Google'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
            ),
          ),
          if (!_isSignup)
            TextButton(
              onPressed: () {
                Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) =>
                      ForgotPasswordScreen(email: _email.text.trim()),
                ));
              },
              child: const Text('Password ভুলে গেছো?'),
            ),
        ],
      ),
    );
  }
}

class OtpScreen extends StatefulWidget {
  const OtpScreen({super.key, required this.email});
  final String email;
  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final TextEditingController _code = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _authScaffold(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _logoHeader('Email verification'),
          const SizedBox(height: 20),
          Text(
            '${widget.email} — এই email-এ verification code পাঠানো হয়েছে। '
            'Inbox (আর Spam ফোল্ডার) দেখে code-টা এখানে লেখো।',
            textAlign: TextAlign.center,
            style: TextStyle(color: kMuted, height: 1.45),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _code,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, letterSpacing: 6),
            decoration: const InputDecoration(labelText: 'Verification code'),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _busy
                ? null
                : () async {
                    setState(() => _busy = true);
                    try {
                      await AuthController.instance
                          .verifySignupCode(widget.email, _code.text);
                      if (mounted) Navigator.of(context).pop();
                    } catch (e) {
                      if (mounted) _showError(context, e);
                    } finally {
                      if (mounted) setState(() => _busy = false);
                    }
                  },
            child: const Text('নিশ্চিত করো'),
          ),
          TextButton(
            onPressed: _busy
                ? null
                : () async {
                    try {
                      await AuthController.instance
                          .resendSignupCode(widget.email);
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('নতুন code পাঠানো হয়েছে')));
                      }
                    } catch (e) {
                      if (mounted) _showError(context, e);
                    }
                  },
            child: const Text('Code আসেনি? আবার পাঠাও'),
          ),
        ],
      ),
    );
  }
}

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.email = ''});
  final String email;
  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  late final TextEditingController _email =
      TextEditingController(text: widget.email);
  final TextEditingController _code = TextEditingController();
  final TextEditingController _password = TextEditingController();
  bool _sent = false;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _authScaffold(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _logoHeader('Password ফিরে পাও'),
          const SizedBox(height: 20),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Gmail / Email',
              prefixIcon: Icon(Icons.mail_outline),
            ),
          ),
          const SizedBox(height: 12),
          if (!_sent)
            ElevatedButton(
              onPressed: _busy
                  ? null
                  : () async {
                      setState(() => _busy = true);
                      try {
                        await AuthController.instance
                            .sendPasswordResetCode(_email.text);
                        if (mounted) setState(() => _sent = true);
                      } catch (e) {
                        if (mounted) _showError(context, e);
                      } finally {
                        if (mounted) setState(() => _busy = false);
                      }
                    },
              child: const Text('Code পাঠাও'),
            )
          else ...<Widget>[
            Text(
              'Email-এ পাঠানো code আর নতুন password লেখো।',
              style: TextStyle(color: kMuted),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _code,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 20, letterSpacing: 5),
              decoration: const InputDecoration(labelText: 'Code'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'নতুন Password',
                prefixIcon: Icon(Icons.lock_outline),
              ),
            ),
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed: _busy
                  ? null
                  : () async {
                      setState(() => _busy = true);
                      try {
                        await AuthController.instance.resetPasswordWithCode(
                            _email.text, _code.text, _password.text);
                        if (mounted) Navigator.of(context).pop();
                      } catch (e) {
                        if (mounted) _showError(context, e);
                      } finally {
                        if (mounted) setState(() => _busy = false);
                      }
                    },
              child: const Text('Password বদলে ফেলো'),
            ),
          ],
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('ফিরে যাও'),
          ),
        ],
      ),
    );
  }
}

/// Google দিয়ে প্রথমবার এলে name/username + password setup।
class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({super.key});
  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  late final TextEditingController _name =
      TextEditingController(text: AuthController.instance.profile?.name ?? '');
  final TextEditingController _username = TextEditingController();
  final TextEditingController _password = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String email = AuthController.instance.profile?.email ?? '';
    return _authScaffold(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _logoHeader('আর এক ধাপ বাকি'),
          const SizedBox(height: 16),
          Text(
            '$email দিয়ে প্রথমবার এসেছো। নাম, username আর একটা password '
            'set করলেই অ্যাকাউন্ট তৈরি — পরে Google দিয়েও ঢুকতে পারবে, '
            'email+password দিয়েও।',
            textAlign: TextAlign.center,
            style: TextStyle(color: kMuted, height: 1.45),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            decoration: const InputDecoration(
              labelText: 'তোমার নাম',
              prefixIcon: Icon(Icons.person_outline),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _username,
            decoration: const InputDecoration(
              labelText: 'Username',
              prefixIcon: Icon(Icons.alternate_email),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _password,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Password set করো',
              prefixIcon: Icon(Icons.lock_outline),
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _busy
                ? null
                : () async {
                    if (_name.text.trim().isEmpty ||
                        _username.text.trim().isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content:
                                  Text('নাম আর username দুটোই লিখতে হবে')));
                      return;
                    }
                    setState(() => _busy = true);
                    try {
                      await AuthController.instance.completeProfileSetup(
                        name: _name.text,
                        username: _username.text,
                        password: _password.text,
                      );
                    } catch (e) {
                      if (mounted) _showError(context, e);
                    } finally {
                      if (mounted) setState(() => _busy = false);
                    }
                  },
            child: const Text('শেষ করো, অ্যাপে ঢোকো'),
          ),
          TextButton(
            onPressed: () => AuthController.instance.signOut(),
            child: const Text('Logout'),
          ),
        ],
      ),
    );
  }
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final TextEditingController _name =
      TextEditingController(text: AuthController.instance.profile?.name ?? '');
  late final TextEditingController _username = TextEditingController(
      text: AuthController.instance.profile?.username ?? '');
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AuthController auth = AuthController.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('আমার Profile')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: <Widget>[
          Center(
            child: CircleAvatar(
              radius: 36,
              backgroundColor: kAmberSoft,
              child: Icon(Icons.person, size: 38, color: kPrimary),
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: Text(auth.profile?.email ?? '',
                style: TextStyle(color: kMuted)),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'নাম'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _username,
            decoration: const InputDecoration(labelText: 'Username'),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _busy
                ? null
                : () async {
                    setState(() => _busy = true);
                    try {
                      await auth.updateProfile(_name.text, _username.text);
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Profile সেভ হয়েছে ✓')));
                      }
                    } catch (e) {
                      if (mounted) _showError(context, e);
                    } finally {
                      if (mounted) setState(() => _busy = false);
                    }
                  },
            child: const Text('সেভ করো'),
          ),
        ],
      ),
    );
  }
}

class ProgressScreen extends StatelessWidget {
  const ProgressScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final Store s = Store.instance;
    final int got =
        s.reactions.values.where((String v) => v == 'got').length;
    final int wrong =
        s.reactions.values.where((String v) => v == 'wrong').length;
    final int doubt =
        s.reactions.values.where((String v) => v == 'doubt').length;
    Widget tile(String label, int value, IconData icon) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: <Widget>[
              Icon(icon, color: kPrimary, size: 28),
              const SizedBox(height: 6),
              Text('$value',
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w900)),
              Text(label, style: TextStyle(color: kMuted, fontSize: 12.5)),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('প্র্যাকটিসের অগ্রগতি')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.25,
            children: <Widget>[
              tile('সেভ করা সেট', s.sets.length, Icons.folder_special),
              tile('পারি ✓', got, Icons.check_circle),
              tile('ভুল হয়েছে', wrong, Icons.cancel),
              tile('সন্দেহ আছে', doubt, Icons.help),
            ],
          ),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: Icon(Icons.cloud_done, color: kPrimary),
              title: const Text('Account-এ sync'),
              subtitle: Text(AuthController.instance.lastSyncMessage ??
                  'সেট আর অগ্রগতি তোমার অ্যাকাউন্টে সেভ থাকে'),
              trailing: IconButton(
                icon: const Icon(Icons.sync),
                onPressed: () => AuthController.instance.syncAll(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Offline pack: class+subject ধরে Supabase থেকে download, cache-এ থাকে।
class OfflinePacksScreen extends StatefulWidget {
  const OfflinePacksScreen({super.key});
  @override
  State<OfflinePacksScreen> createState() => _OfflinePacksScreenState();
}

class _OfflinePacksScreenState extends State<OfflinePacksScreen> {
  String? _busyKey;

  @override
  Widget build(BuildContext context) {
    final Map<String, (int, String, int)> packs =
        <String, (int, String, int)>{};
    for (final Question q in Store.instance.questions) {
      final String key = '${q.classNo}|${q.subject}';
      final (int, String, int) old =
          packs[key] ?? (q.classNo, q.subject, 0);
      packs[key] = (old.$1, old.$2, old.$3 + 1);
    }
    final List<(int, String, int)> list = packs.values.toList()
      ..sort((a, b) {
        final int c = a.$1.compareTo(b.$1);
        return c != 0 ? c : a.$2.compareTo(b.$2);
      });
    return Scaffold(
      appBar: AppBar(title: const Text('Offline download')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Card(
            child: ListTile(
              leading: Icon(Icons.cloud_download, color: kPrimary),
              title: const Text('সব নতুন প্রশ্ন sync করো'),
              subtitle: Text(
                  'Supabase থেকে আসা প্রশ্ন এখন ${Store.instance.remoteCount}টি cache-এ আছে'),
              trailing: AuthController.instance.syncing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : IconButton(
                      icon: const Icon(Icons.sync),
                      onPressed: () async {
                        await AuthController.instance.syncAll();
                        if (mounted) setState(() {});
                      },
                    ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'বইয়ের প্রশ্ন অ্যাপের ভিতরেই আছে, offline চলবে। নিচের pack '
            'download করলে Supabase-এর নতুন প্রশ্নও ফোনে সেভ হয়ে যাবে।',
            style: TextStyle(color: kMuted, fontSize: 12.5),
          ),
          const SizedBox(height: 10),
          for (final (int classNo, String subject, int count) in list)
            Card(
              child: ListTile(
                leading: Icon(Icons.menu_book, color: kPrimary),
                title: Text('${className(classNo)} • $subject'),
                subtitle: Text('$countটি প্রশ্ন'),
                trailing: _busyKey == '$classNo|$subject'
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : IconButton(
                        icon: const Icon(Icons.download),
                        tooltip: 'Download',
                        onPressed: () async {
                          setState(() => _busyKey = '$classNo|$subject');
                          try {
                            final int n = await AuthController.instance
                                .downloadPack(classNo, subject);
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                      content: Text(
                                          '$nটি প্রশ্ন download হয়েছে ✓')));
                            }
                          } catch (e) {
                            if (mounted) _showError(context, e);
                          } finally {
                            if (mounted) setState(() => _busyKey = null);
                          }
                        },
                      ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Drawer-এর ভিতরের অংশ (main.dart থেকে ব্যবহার হয়)।
Widget buildAppDrawer(BuildContext context, VoidCallback openAuthor) {
  final AuthController auth = AuthController.instance;
  final UserProfile? p = auth.profile;
  void go(Widget screen) {
    Navigator.of(context).pop();
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  return Drawer(
    child: SafeArea(
      child: ListView(
        padding: EdgeInsets.zero,
        children: <Widget>[
          Container(
            color: kPrimary,
            padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                CircleAvatar(
                  radius: 26,
                  backgroundColor: kAmber,
                  child: const Icon(Icons.person,
                      color: Color(0xFF0A5C53), size: 28),
                ),
                const SizedBox(height: 10),
                Text(
                  (p?.name.isNotEmpty ?? false) ? p!.name : 'Examelia User',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w800),
                ),
                Text(
                  p?.email ?? '',
                  style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                ),
              ],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.person_outline),
            title: const Text('আমার Profile'),
            onTap: () => go(const ProfileScreen()),
          ),
          ListTile(
            leading: const Icon(Icons.folder_special_outlined),
            title: const Text('আমার সেভ করা সেট'),
            onTap: () {
              Navigator.of(context).pop();
              exameliaTab.value = 3;
            },
          ),
          ListTile(
            leading: const Icon(Icons.trending_up),
            title: const Text('প্র্যাকটিসের অগ্রগতি'),
            onTap: () => go(const ProgressScreen()),
          ),
          ListTile(
            leading: const Icon(Icons.download_for_offline_outlined),
            title: const Text('Offline download'),
            onTap: () => go(const OfflinePacksScreen()),
          ),
          if (auth.isAuthor)
            ListTile(
              leading: Icon(Icons.admin_panel_settings, color: kPrimary),
              title: const Text('পরিচালনা',
                  style: TextStyle(fontWeight: FontWeight.w800)),
              onTap: () {
                Navigator.of(context).pop();
                openAuthor();
              },
            ),
          ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: const Text('Settings'),
            onTap: () => go(const SettingsScreen()),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.sync),
            title: Text(auth.syncing ? 'Sync হচ্ছে…' : 'এখনই Sync করো'),
            subtitle: auth.lastSyncMessage == null
                ? null
                : Text(auth.lastSyncMessage!,
                    style: const TextStyle(fontSize: 11.5)),
            onTap: () => auth.syncAll(),
          ),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Logout'),
            onTap: () async {
              Navigator.of(context).pop();
              await auth.signOut();
            },
          ),
        ],
      ),
    ),
  );
}
