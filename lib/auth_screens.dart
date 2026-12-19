// Examelia login/signup screens — Bengali, teal/amber, নিজস্ব design।

import 'package:flutter/material.dart';

import 'auth_service.dart';
import 'i18n.dart';
import 'legal_screens.dart';
import 'screens.dart' show exameliaTab;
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
          _logoHeader(tr('প্রশ্ন বানাও • প্র্যাকটিস করো • সেট সেভ রাখো',
              'Make questions • Practice • Save sets')),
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
                    Expanded(
                      child: Text(
                          tr('Supabase setup বাকি আছে',
                              'Supabase setup pending'),
                          style: TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w800)),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  Text(
                    tr('এই build-এ Supabase-এর ঠিকানা দেওয়া হয়নি, তাই login ',
                            'This build has no Supabase address, so login ') +
                        tr(
                            'চালু করা যাচ্ছে না। SUPABASE_SETUP_BN.md ফাইলের ধাপগুলো ',
                            'cannot start. Finish the steps in SUPABASE_SETUP_BN.md, ') +
                        tr(
                            'শেষ করে GitHub secrets-এ EXAMELIA_SUPABASE_URL আর ',
                            'put EXAMELIA_SUPABASE_URL and ') +
                        tr('EXAMELIA_SUPABASE_ANON_KEY বসিয়ে আবার build দিলেই ',
                            'EXAMELIA_SUPABASE_ANON_KEY in GitHub secrets and build again ') +
                        tr('login চালু হবে।', 'to enable login.'),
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
          _logoHeader(tr('একটু অপেক্ষা করো…', 'Please wait…')),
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

  Object? _shownAuthError;

  void _onAuthChanged() {
    final Object? e = AuthController.instance.lastAuthError;
    if (e != null && !identical(e, _shownAuthError) && mounted) {
      _shownAuthError = e;
      _showError(context, e);
    }
  }

  @override
  void initState() {
    super.initState();
    AuthController.instance.addListener(_onAuthChanged);
  }

  @override
  void dispose() {
    AuthController.instance.removeListener(_onAuthChanged);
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
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(tr('দুটো password এক হয়নি — আবার লেখো',
                  'The two passwords do not match — try again'))));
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
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(tr('নাম আর username দুটোই লিখতে হবে',
                'Both name and username are required'))));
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
          _logoHeader(tr('প্রশ্ন বানাও • প্র্যাকটিস করো • নিজের সেট সেভ রাখো',
              'Make questions • Practice • Save your sets')),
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
              decoration: InputDecoration(
                labelText: tr('তোমার নাম', 'Your name'),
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
              labelText:
                  _isSignup ? tr('নতুন Password', 'New password') : 'Password',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                icon: Icon(
                    _showPassword ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _showPassword = !_showPassword),
              ),
            ),
          ),
          if (_isSignup) ...<Widget>[
            const SizedBox(height: 10),
            TextField(
              controller: _password2,
              obscureText: !_showPassword,
              decoration: InputDecoration(
                labelText: tr('আবার Password', 'Confirm password'),
                prefixIcon: Icon(Icons.lock_outline),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              tr('Sign up-এর পর email-এ verification code যাবে। ',
                      'After sign up, a verification code will be sent to your email. ') +
                  tr('Code দিলেই অ্যাকাউন্ট তৈরি হয়ে যাবে।',
                      'Enter the code to create your account.'),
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
                : Text(_isSignup
                    ? tr('Sign up করো', 'Sign up')
                    : tr('Login করো', 'Log in')),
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
              child: Text(tr('Password ভুলে গেছো?', 'Forgot password?')),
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
            tr('${widget.email} — এই email-এ verification code পাঠানো হয়েছে। ',
                    'A verification code has been sent to ${widget.email}. ') +
                tr('Inbox (আর Spam ফোল্ডার) দেখে code-টা এখানে লেখো।',
                    'Check your inbox (and Spam folder) and enter the code here.'),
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
            child: Text(tr('নিশ্চিত করো', 'Confirm')),
          ),
          TextButton(
            onPressed: _busy
                ? null
                : () async {
                    try {
                      await AuthController.instance
                          .resendSignupCode(widget.email);
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(tr('নতুন code পাঠানো হয়েছে',
                                'A new code has been sent'))));
                      }
                    } catch (e) {
                      if (mounted) _showError(context, e);
                    }
                  },
            child: Text(tr('Code আসেনি? আবার পাঠাও', 'No code? Send again')),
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
  final TextEditingController _password2 = TextEditingController();
  bool _sent = false;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    _password2.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _authScaffold(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _logoHeader(tr('Password ফিরে পাও', 'Recover password')),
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
              child: Text(tr('Code পাঠাও', 'Send code')),
            )
          else ...<Widget>[
            Text(
              tr('Email-এ পাঠানো code আর নতুন password লেখো।',
                  'Enter the code sent to your email and a new password.'),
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
              decoration: InputDecoration(
                labelText: tr('নতুন Password', 'New password'),
                prefixIcon: const Icon(Icons.lock_outline),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _password2,
              obscureText: true,
              decoration: InputDecoration(
                labelText: tr('আবার নতুন Password', 'Confirm new password'),
                prefixIcon: const Icon(Icons.lock_outline),
              ),
            ),
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed: _busy
                  ? null
                  : () async {
                      if (_password.text != _password2.text) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(tr(
                                'দুটো password এক হয়নি — আবার লেখো',
                                'The two passwords do not match — try again'))));
                        return;
                      }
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
              child: Text(tr('Password বদলে ফেলো', 'Change password')),
            ),
          ],
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(tr('ফিরে যাও', 'Go back')),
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
  final TextEditingController _password2 = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _password.dispose();
    _password2.dispose();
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
          _logoHeader(tr('আর এক ধাপ বাকি', 'One more step')),
          const SizedBox(height: 16),
          Text(
            tr(
                '$email দিয়ে প্রথমবার এসেছো। নাম, username আর একটা password '
                    'set করলেই অ্যাকাউন্ট তৈরি — পরে Google দিয়েও ঢুকতে পারবে, '
                    'email+password দিয়েও।',
                'This is your first time with $email. Set your name, '
                    'username and a password to create your account — later '
                    'you can sign in with Google or email+password.'),
            textAlign: TextAlign.center,
            style: TextStyle(color: kMuted, height: 1.45),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            decoration: InputDecoration(
              labelText: tr('তোমার নাম', 'Your name'),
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
            decoration: InputDecoration(
              labelText: tr('নতুন Password', 'New password'),
              prefixIcon: const Icon(Icons.lock_outline),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _password2,
            obscureText: true,
            decoration: InputDecoration(
              labelText: tr('আবার নতুন Password', 'Confirm new password'),
              prefixIcon: const Icon(Icons.lock_outline),
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _busy
                ? null
                : () async {
                    if (_password.text != _password2.text) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(tr('দুটো password এক হয়নি — আবার লেখো',
                              'The two passwords do not match — try again'))));
                      return;
                    }
                    if (_name.text.trim().isEmpty ||
                        _username.text.trim().isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(tr('নাম আর username দুটোই লিখতে হবে',
                              'Both name and username are required'))));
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
            child: Text(tr('শেষ করো, অ্যাপে ঢোকো', 'Finish and enter the app')),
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
  final TextEditingController _currentPassword = TextEditingController();
  bool _busy = false;

  bool get _usernameChanged =>
      _username.text.trim() !=
      (AuthController.instance.profile?.username ?? '');

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _currentPassword.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AuthController auth = AuthController.instance;
    return Scaffold(
      appBar: AppBar(title: Text(tr('আমার Profile', 'My Profile'))),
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
            decoration: InputDecoration(labelText: tr('নাম', 'Name')),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _username,
            decoration: const InputDecoration(labelText: 'Username'),
            onChanged: (_) => setState(() {}),
          ),
          if (_usernameChanged) ...<Widget>[
            const SizedBox(height: 10),
            TextField(
              controller: _currentPassword,
              obscureText: true,
              decoration: InputDecoration(
                labelText: tr('বর্তমান Password', 'Current password'),
                helperText: tr('Username বদলাতে বর্তমান password দিতে হবে',
                    'Enter your current password to change your username'),
                prefixIcon: const Icon(Icons.lock_outline),
              ),
            ),
          ],
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _busy
                ? null
                : () async {
                    if (_usernameChanged && _currentPassword.text.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(tr(
                              'Username বদলাতে বর্তমান password দাও',
                              'Enter your current password to change your username'))));
                      return;
                    }
                    setState(() => _busy = true);
                    try {
                      await auth.updateProfile(_name.text, _username.text,
                          currentPassword: _currentPassword.text);
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(tr(
                                'Profile সেভ হয়েছে ✓', 'Profile saved ✓'))));
                      }
                    } catch (e) {
                      if (mounted) _showError(context, e);
                    } finally {
                      if (mounted) setState(() => _busy = false);
                    }
                  },
            child: Text(tr('সেভ করো', 'Save')),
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
    final int got = s.reactions.values.where((String v) => v == 'got').length;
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
      appBar:
          AppBar(title: Text(tr('প্র্যাকটিসের অগ্রগতি', 'Practice progress'))),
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
              tile(tr('সেভ করা সেট', 'Saved sets'), s.sets.length,
                  Icons.folder_special),
              tile(tr('পারি ✓', 'Got it ✓'), got, Icons.check_circle),
              tile(tr('ভুল হয়েছে', 'Wrong'), wrong, Icons.cancel),
              tile(tr('সন্দেহ আছে', 'Doubt'), doubt, Icons.help),
            ],
          ),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: Icon(Icons.cloud_done, color: kPrimary),
              title: Text(tr('Account-এ sync', 'Account sync')),
              subtitle: Text(AuthController.instance.lastSyncMessage ??
                  tr('সেট আর অগ্রগতি তোমার অ্যাকাউন্টে সেভ থাকে',
                      'Sets and progress stay saved in your account')),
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
      final (int, String, int) old = packs[key] ?? (q.classNo, q.subject, 0);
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
              title:
                  Text(tr('সব নতুন প্রশ্ন sync করো', 'Sync all new questions')),
              subtitle: Text(tr(
                  'Supabase থেকে আসা প্রশ্ন এখন ${numStr(Store.instance.remoteCount)}টি cache-এ আছে',
                  '${numStr(Store.instance.remoteCount)} Supabase questions are cached now')),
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
            tr('বইয়ের প্রশ্ন অ্যাপের ভিতরেই আছে, offline চলবে। নিচের pack ',
                    'Book questions are inside the app and work offline. Download a pack below ') +
                tr('download করলে Supabase-এর নতুন প্রশ্নও ফোনে সেভ হয়ে যাবে।',
                    'to save new Supabase questions on this phone too.'),
            style: TextStyle(color: kMuted, fontSize: 12.5),
          ),
          const SizedBox(height: 10),
          for (final (int classNo, String subject, int count) in list)
            Card(
              child: ListTile(
                leading: Icon(Icons.menu_book, color: kPrimary),
                title: Text('${classLabel(classNo)} • $subject'),
                subtitle: Text(tr(
                    '${numStr(count)}টি প্রশ্ন', '${numStr(count)} questions')),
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
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                  content: Text(tr(
                                      '${numStr(n)}টি প্রশ্ন download হয়েছে ✓',
                                      '${numStr(n)} questions downloaded ✓'))));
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
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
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
            title: Text(tr('আমার Profile', 'My Profile')),
            onTap: () => go(const ProfileScreen()),
          ),
          ListTile(
            leading: const Icon(Icons.folder_special_outlined),
            title: Text(tr('আমার সেভ করা সেট', 'My saved sets')),
            onTap: () {
              Navigator.of(context).pop();
              exameliaTab.value = 3;
            },
          ),
          ListTile(
            leading: const Icon(Icons.trending_up),
            title: Text(tr('প্র্যাকটিসের অগ্রগতি', 'Practice progress')),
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
              title: Text(tr('পরিচালনা', 'Management'),
                  style: TextStyle(fontWeight: FontWeight.w800)),
              onTap: () {
                Navigator.of(context).pop();
                openAuthor();
              },
            ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: const Text('Privacy Policy'),
            onTap: () => go(const PrivacyPolicyScreen()),
          ),
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: Text(tr('Terms (ব্যবহারের শর্ত)', 'Terms of Use')),
            onTap: () => go(const TermsScreen()),
          ),
          ListTile(
            leading:
                Icon(Icons.delete_forever_outlined, color: Colors.red.shade700),
            title: Text(tr('Delete account', 'Delete account'),
                style: TextStyle(color: Colors.red.shade700)),
            onTap: () => go(const DeleteAccountScreen()),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.sync),
            title: Text(auth.syncing
                ? tr('Sync হচ্ছে…', 'Syncing…')
                : tr('এখনই Sync করো', 'Sync now')),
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
