import 'dart:async';
// Examelia login/signup screens — Bengali, teal/amber, নিজস্ব design।

import 'package:flutter/material.dart';

import 'auth_service.dart';
import 'i18n.dart';
import 'legal_screens.dart';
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
        child: Icon(Icons.check, color: kPrimary, size: 36),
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

/// Boot-এর সংক্ষিপ্ত অপেক্ষা screen: শুধু local login প্রমাণ
/// পড়া শেষ না হওয়া পর্যন্ত। আগে login করা থাকলে এটা আসবেই
/// না (প্রথম frame-এই Home); login page-এ যাওয়ার বাটনও নেই —
/// ওই বাটনসহ screen-টাই akter বাদ দিতে বলেছে (২০২৬-১২-২১)।
/// সত্যিই logout থাকলে সরাসরি login page আসে।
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

/// Login + Sign up — MyChat-এর হুবহু system:
/// Sign up: শুধু email → Gmail/email-এ verification code →
/// code মিললে username + নতুন password + confirm password।
/// Login: email + password, অথবা Continue with Google এক click-এ
/// (আগে sign up করা থাকলে সরাসরি ঢুকবে; প্রথমবার হলে
/// username + password set করতে হবে)।
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> with WidgetsBindingObserver {
  bool _isSignup = false;
  bool _busy = false;
  bool _showPassword = false;
  // signup ধাপ: 0 = email, 1 = code, 2 = username+password
  int _step = 0;
  final TextEditingController _username = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _password2 = TextEditingController();
  final TextEditingController _code = TextEditingController();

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
    WidgetsBinding.instance.addObserver(this);
    AuthController.instance.addListener(_onAuthChanged);
    // Logout-এর পর থেকে যাওয়া account থাকলে login screen-এ
    // tap করে ঢোকার card দেখাবে।
    AuthController.instance.loadSavedAccount().then((_) {
      if (mounted) setState(() {});
    });
  }

  /// Saved account-এ tap: password save/Google হলে সরাসরি
  /// ঢুকবে; save না থাকলে email বসে যাবে, শুধু password
  /// লিখলেই হবে।
  Future<void> _savedAccountTap() async {
    final SavedAccount? account = AuthController.instance.savedAccount;
    if (account == null || _busy) return;
    if (!account.oneClick) {
      setState(() {
        _isSignup = false;
        _email.text = account.email;
      });
      _msg(tr('শুধু password-টা লেখো', 'Just enter your password'));
      return;
    }
    setState(() => _busy = true);
    try {
      await AuthController.instance.signInSavedAccount();
    } catch (e) {
      if (!mounted) return;
      if (e.toString().contains('no-saved-password')) {
        setState(() {
          _isSignup = false;
          _email.text = account.email;
        });
        _msg(tr('Save করা password আর চলছে না — password-টা লেখো',
            'Saved password no longer works — enter your password'));
      } else {
        _showError(context, e);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _savedAccountCard() {
    final SavedAccount? account = AuthController.instance.savedAccount;
    if (account == null || _isSignup) return const SizedBox.shrink();
    final String title = account.name.isNotEmpty
        ? account.name
        : (account.username.isNotEmpty ? account.username : account.email);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Card(
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: kAmber,
            child: Icon(account.isGoogle ? Icons.g_mobiledata : Icons.person,
                color: kPrimary),
          ),
          title:
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text(account.oneClick
              ? tr('${account.email}\nTap করলেই ঢুকবে',
                  '${account.email}\nTap to sign in')
              : tr('${account.email}\nTap করে শুধু password দাও',
                  '${account.email}\nTap and just enter your password')),
          isThreeLine: true,
          trailing: IconButton(
            tooltip: tr('Account ভুলে যাও', 'Forget account'),
            icon: const Icon(Icons.close),
            onPressed: _busy
                ? null
                : () async {
                    await AuthController.instance.forgetSavedAccount();
                    if (mounted) setState(() {});
                  },
          ),
          onTap: _busy ? null : _savedAccountTap,
        ),
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Google browser থেকে app-এ ফিরলেই session check —
    // account বেছে নেওয়ার পর login আটকে থাকবে না।
    if (state == AppLifecycleState.resumed) {
      AuthController.instance.checkSession();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AuthController.instance.removeListener(_onAuthChanged);
    _username.dispose();
    _email.dispose();
    _password.dispose();
    _password2.dispose();
    _code.dispose();
    super.dispose();
  }

  void _msg(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _submit() async {
    final AuthController auth = AuthController.instance;
    final String email = _email.text.trim();
    if (_isSignup) {
      if (email.isEmpty || !email.contains('@')) {
        _msg(tr('সঠিক email দাও', 'Enter a valid email'));
        return;
      }
    } else if (email.isEmpty || _password.text.length < 6) {
      _msg(tr('Email দাও এবং password কমপক্ষে ৬ অক্ষরের দাও',
          'Enter your email and a password of at least 6 characters'));
      return;
    }
    setState(() => _busy = true);
    try {
      if (_isSignup) {
        // আগে email-এ code যাবে, code মিললে তবেই account তৈরি হবে
        await auth.sendSignupCode(email);
        if (mounted) {
          setState(() {
            _step = 1;
            _code.clear();
          });
        }
      } else {
        // Login-এ কোনো verification নেই
        await auth.signIn(email, _password.text);
      }
    } catch (e) {
      if (!mounted) return;
      if (!_isSignup && e.toString().toLowerCase().contains('not confirmed')) {
        _msg(tr('এই email-এর sign up শেষ হয়নি। আবার sign up করো।',
            'Sign up was not completed for this email. Please sign up again.'));
      } else {
        _showError(context, e);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmCode() async {
    if (_code.text.trim().length < 6) {
      _msg(tr('Email-এ আসা code-টা দাও', 'Enter the code from your email'));
      return;
    }
    setState(() => _busy = true);
    try {
      final bool isNew = await AuthController.instance
          .verifySignupCode(_email.text, _code.text);
      if (!mounted) return;
      if (!isNew) {
        setState(() {
          _step = 0;
          _isSignup = false;
        });
        _msg(tr('এই email-এ আগেই account আছে, login করো',
            'An account already exists for this email. Please log in.'));
      } else {
        FocusManager.instance.primaryFocus?.unfocus();
        setState(() {
          _step = 2;
          _username.clear();
          _password.clear();
          _password2.clear();
        });
      }
    } catch (e) {
      if (mounted) _showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createAccount() async {
    final String name = _username.text.trim();
    if (name.length < 3) {
      _msg(tr('Username কমপক্ষে ৩ অক্ষরের দাও',
          'Username must be at least 3 characters'));
      return;
    }
    if (name.contains(RegExp(r'\s'))) {
      _msg(tr('Username-এ space থাকবে না', 'No spaces in username'));
      return;
    }
    final String? policy = passwordPolicyError(_password.text);
    if (policy != null) {
      _msg(policy);
      return;
    }
    if (_password.text != _password2.text) {
      _msg(tr('দুটো password মিলছে না', 'Passwords do not match'));
      return;
    }
    setState(() => _busy = true);
    try {
      await AuthController.instance.completeProfileSetup(
        username: name,
        password: _password.text,
      );
    } catch (e) {
      if (mounted) _showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancelSignup() async {
    await AuthController.instance.cancelSignup();
    if (mounted) {
      setState(() {
        _step = 0;
        _isSignup = true;
      });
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

  Widget _busyOr(String label) => _busy
      ? Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 10),
            Text(tr('অপেক্ষা করো…', 'Please wait…')),
          ],
        )
      : Text(label);

  Widget _verifyForm() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _logoHeader(tr('Email যাচাই করো', 'Verify your email')),
        const SizedBox(height: 20),
        Text(
          tr('৬ সংখ্যার code পাঠানো হয়েছে:\n${_email.text.trim()}',
              'We sent a code to:\n${_email.text.trim()}'),
          textAlign: TextAlign.center,
          style: TextStyle(color: kMuted, height: 1.45),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _code,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          maxLength: 8,
          style: const TextStyle(fontSize: 26, letterSpacing: 6),
          decoration: InputDecoration(labelText: tr('Code', 'Code')),
        ),
        const SizedBox(height: 8),
        ElevatedButton(
          onPressed: _busy ? null : _confirmCode,
          child: _busyOr(tr('নিশ্চিত করো', 'Confirm')),
        ),
        TextButton(
          onPressed: _busy
              ? null
              : () async {
                  try {
                    await AuthController.instance.resendSignupCode(_email.text);
                    _msg(tr(
                        'নতুন code পাঠানো হয়েছে', 'A new code has been sent'));
                  } catch (e) {
                    if (mounted) _showError(context, e);
                  }
                },
          child: Text(tr('Code আসেনি? আবার পাঠাও', 'No code? Send again')),
        ),
        TextButton(
          onPressed: _busy ? null : () => setState(() => _step = 0),
          child: Text(tr('পেছনে যাও', 'Back')),
        ),
      ],
    );
  }

  Widget _detailsForm() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _logoHeader(tr('Account তৈরি করো', 'Create your account')),
        const SizedBox(height: 8),
        Text(_email.text.trim(), style: TextStyle(color: kMuted)),
        const SizedBox(height: 16),
        TextField(
          controller: _username,
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.next,
          autocorrect: false,
          enableSuggestions: false,
          decoration: const InputDecoration(
            labelText: 'Username',
            prefixIcon: Icon(Icons.alternate_email),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _password,
          obscureText: !_showPassword,
          decoration: InputDecoration(
            labelText: tr('নতুন Password', 'New password'),
            prefixIcon: const Icon(Icons.lock_outline),
            suffixIcon: IconButton(
              icon:
                  Icon(_showPassword ? Icons.visibility_off : Icons.visibility),
              onPressed: () => setState(() => _showPassword = !_showPassword),
            ),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _password2,
          obscureText: !_showPassword,
          decoration: InputDecoration(
            labelText: tr('আবার Password', 'Confirm password'),
            prefixIcon: const Icon(Icons.lock_outline),
          ),
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: _busy ? null : _createAccount,
          child: _busyOr(tr('Account তৈরি করো', 'Create account')),
        ),
        TextButton(
          onPressed: _busy ? null : _cancelSignup,
          child: Text(tr('বাতিল', 'Cancel')),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_step == 1) return _authScaffold(context, _verifyForm());
    if (_step == 2) return _authScaffold(context, _detailsForm());
    return _authScaffold(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _logoHeader(tr('প্রশ্ন বানাও • প্র্যাকটিস করো • নিজের সেট সেভ রাখো',
              'Make questions • Practice • Save your sets')),
          const SizedBox(height: 22),
          _savedAccountCard(),
          SegmentedButton<bool>(
            segments: const <ButtonSegment<bool>>[
              ButtonSegment<bool>(value: false, label: Text('Login')),
              ButtonSegment<bool>(value: true, label: Text('Sign up')),
            ],
            selected: <bool>{_isSignup},
            onSelectionChanged: (Set<bool> v) => setState(() {
              _isSignup = v.first;
              if (!_isSignup) AuthController.instance.abandonSignupHold();
            }),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Gmail / Email',
              prefixIcon: Icon(Icons.mail_outline),
            ),
          ),
          if (!_isSignup) ...<Widget>[
            const SizedBox(height: 10),
            TextField(
              controller: _password,
              obscureText: !_showPassword,
              decoration: InputDecoration(
                labelText: 'Password',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  icon: Icon(
                      _showPassword ? Icons.visibility_off : Icons.visibility),
                  onPressed: () =>
                      setState(() => _showPassword = !_showPassword),
                ),
              ),
            ),
          ] else ...<Widget>[
            const SizedBox(height: 8),
            Text(
              tr(
                  'Gmail, Yahoo, Hotmail — যেকোনো email-এই হবে। '
                      'পরবর্তী চাপলেই ওই email-এ verification code যাবে। '
                      'Code দিলে username আর password set করে account তৈরি হবে।',
                  'Any email works — Gmail, Yahoo, Hotmail. '
                      'Tap Next and a verification code will be sent to your '
                      'email. Enter it, then set a username and password.'),
              style: TextStyle(color: kMuted, fontSize: 12.5),
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _busy ? null : _submit,
            child: _busyOr(
                _isSignup ? tr('পরবর্তী', 'Next') : tr('Login করো', 'Log in')),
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
                      final String? policy =
                          passwordPolicyError(_password.text);
                      if (policy != null) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(content: Text(policy)));
                        return;
                      }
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
            TextButton(
              onPressed: _busy
                  ? null
                  : () async {
                      setState(() => _busy = true);
                      try {
                        await AuthController.instance
                            .sendPasswordResetCode(_email.text);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content: Text(tr(
                                      'নতুন code পাঠানো হয়েছে — email দেখো',
                                      'A new code was sent — check your email'))));
                        }
                      } catch (e) {
                        if (mounted) _showError(context, e);
                      } finally {
                        if (mounted) setState(() => _busy = false);
                      }
                    },
              child: Text(tr('আবার code পাঠাও', 'Resend code')),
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

/// Google দিয়ে প্রথমবার এলে username + password setup (MyChat-এর মতো)।
class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({super.key});
  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final TextEditingController _username = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _password2 = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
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
                '$email দিয়ে প্রথমবার এসেছো। username আর একটা password '
                    'set করলেই অ্যাকাউন্ট তৈরি — পরে Google দিয়েও ঢুকতে পারবে, '
                    'email+password দিয়েও।',
                'This is your first time with $email. Set a '
                    'username and a password to create your account — later '
                    'you can sign in with Google or email+password.'),
            textAlign: TextAlign.center,
            style: TextStyle(color: kMuted, height: 1.45),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _username,
            enabled: !_busy,
            decoration: const InputDecoration(
              labelText: 'Username',
              prefixIcon: Icon(Icons.alternate_email),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _password,
            obscureText: true,
            enabled: !_busy,
            decoration: InputDecoration(
              labelText: tr('নতুন Password', 'New password'),
              prefixIcon: const Icon(Icons.lock_outline),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _password2,
            obscureText: true,
            enabled: !_busy,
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
                    if (_username.text.trim().length < 3 ||
                        _username.text.trim().contains(RegExp(r'\s'))) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(tr(
                              'Username কমপক্ষে ৩ অক্ষরের, space ছাড়া দাও',
                              'Username: at least 3 characters, no spaces'))));
                      return;
                    }
                    final String? policy =
                        passwordPolicyError(_password.text);
                    if (policy != null) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text(policy)));
                      return;
                    }
                    setState(() => _busy = true);
                    try {
                      await AuthController.instance.completeProfileSetup(
                        username: _username.text,
                        password: _password.text,
                      );
                    } catch (e) {
                      if (mounted) _showError(context, e);
                    } finally {
                      if (mounted) setState(() => _busy = false);
                    }
                  },
            // Submit চললে spinner + লেখা স্পষ্ট দেখাবে, button
            // বন্ধ থাকবে — নীরব আটকে থাকা screen নয় (akter,
            // ২০২৬-১২-২৩)।
            child: _busy
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const SizedBox(
                          width: 20,
                          height: 20,
                          child:
                              CircularProgressIndicator(strokeWidth: 2)),
                      const SizedBox(width: 10),
                      Text(tr('অ্যাকাউন্ট তৈরি হচ্ছে…',
                          'Creating your account…')),
                    ],
                  )
                : Text(
                    tr('শেষ করো, অ্যাপে ঢোকো', 'Finish and enter the app')),
          ),
          TextButton(
            onPressed:
                _busy ? null : () => AuthController.instance.signOut(),
            child: Text(tr('বাতিল / Sign out', 'Cancel / Sign out')),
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

/// Offline download: শুধু অধ্যায় ধরে (akter, ২০২৬-১২-২২)।
/// বিষয় ধরে download নেই — প্রশ্ন database থেকে পেজ ধরে
/// আসে, download চাইলে প্রশ্নের তালিকার ওপরে অধ্যায়
/// download বাটন। এখানে download করা অধ্যায়ের তালিকা।
class OfflinePacksScreen extends StatefulWidget {
  const OfflinePacksScreen({super.key});
  @override
  State<OfflinePacksScreen> createState() => _OfflinePacksScreenState();
}

class _OfflinePacksScreenState extends State<OfflinePacksScreen> {
  @override
  Widget build(BuildContext context) {
    final List<String> chapters = Store.instance.downloadedChapterKeys.toList()
      ..sort();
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
          const SizedBox(height: 10),
          Text(
            tr('প্রশ্ন সাধারণত database থেকে পেজ ধরে (একবারে ২৫টা) আসে — পুরো বিষয় download লাগে না। Offline-এর জন্য যেকোনো অধ্যায়ের প্রশ্নের তালিকার ওপরে “অধ্যায় download” চাপলেই শুধু ওই অধ্যায়টা percentসহ নেমে offline-এ থাকবে।',
                'Questions normally load from the database 25 per page — no whole-subject download. For offline, tap “Download chapter” at the top of any chapter question list.'),
            style: TextStyle(color: kMuted, fontSize: 12.5, height: 1.5),
          ),
          const SizedBox(height: 14),
          Text(
            tr('Download করা অধ্যায় (${numStr(chapters.length)}টা)',
                'Downloaded chapters (${chapters.length})'),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          if (chapters.isEmpty)
            Text(
              tr('এখনো কোনো অধ্যায় download করা হয়নি।',
                  'No chapter downloaded yet.'),
              style: TextStyle(color: kMuted),
            ),
          for (final String key in chapters)
            Card(
              child: ListTile(
                leading: Icon(Icons.download_done, color: kPrimary),
                title: Text(key.split('|').skip(1).join(' · ')),
                subtitle: Text(tr('offline চলবে ✓', 'Works offline ✓')),
              ),
            ),
        ],
      ),
    );
  }
}

Future<void> showLogoutDialog(BuildContext context) async {
  final AuthController auth = AuthController.instance;
  final bool google = auth.isGoogleUser;
  final TextEditingController password = TextEditingController();
  bool busy = false;
  String? error;
  await showDialog<void>(
    context: context,
    builder: (BuildContext c) => StatefulBuilder(
      builder: (BuildContext c, StateSetter setD) {
        Future<void> doLogout(bool save) async {
          if (busy) return;
          if (save && !google && password.text.isEmpty) {
            setD(() => error = tr('Save করতে বর্তমান password-টা লেখো',
                'Enter your current password to save it'));
            return;
          }
          setD(() {
            busy = true;
            error = null;
          });
          try {
            await auth.signOutWithChoice(
                savePassword: save, password: password.text);
            if (c.mounted) Navigator.of(c).pop();
          } catch (e) {
            setD(() {
              busy = false;
              error = e.toString().contains('wrong-current-password')
                  ? tr('Password ভুল — আবার লেখো, logout হয়নি',
                      'Wrong password — try again, not logged out')
                  : friendlyAuthError(e);
            });
          }
        }

        return AlertDialog(
          title: const Text('Logout'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                google
                    ? tr(
                        'Logout করলেও তোমার account এই ফোনে থেকে যাবে। পরের বার account-এ tap করলেই Google দিয়ে ঢুকতে পারবে।',
                        'Your account stays on this phone. Next time, tap your account to sign in with Google.')
                    : tr(
                        'Password save করে রাখলে পরের বার account-এ tap করলেই ঢুকতে পারবে। Save না করলেও account থেকে যাবে — পরের বার শুধু password দিলেই হবে, email আবার লিখতে হবে না।',
                        'Save your password and next time one tap on your account signs you in. Without saving, your account still stays — next time just enter your password, no need to type your email again.'),
                style: TextStyle(color: kMuted, height: 1.45),
              ),
              if (!google) ...<Widget>[
                const SizedBox(height: 14),
                TextField(
                  controller: password,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: tr('বর্তমান Password', 'Current password'),
                    prefixIcon: const Icon(Icons.lock_outline),
                  ),
                ),
              ],
              if (error != null) ...<Widget>[
                const SizedBox(height: 10),
                Text(error!, style: TextStyle(color: Colors.red.shade700)),
              ],
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: busy ? null : () => Navigator.of(c).pop(),
              child: Text(tr('বাতিল', 'Cancel')),
            ),
            if (!google)
              TextButton(
                onPressed: busy ? null : () => doLogout(false),
                child: Text(tr('Save না করে Logout', 'Log out without saving')),
              ),
            ElevatedButton(
              onPressed: busy ? null : () => doLogout(true),
              child: busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(google
                      ? 'Logout'
                      : tr('Save করে Logout', 'Save and log out')),
            ),
          ],
        );
      },
    ),
  );
  password.dispose();
}

/// Drawer-এর ভিতরের অংশ (main.dart থেকে ব্যবহার হয়)।
Widget buildAppDrawer(BuildContext context, VoidCallback openAuthor) {
  final AuthController auth = AuthController.instance;
  auth.ensureAuthorRoleRefresh();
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
                  child: Icon(Icons.person, color: kPrimary, size: 28),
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
          // পরিচালনা: শুধু server-verified author (akter) দেখবে —
          // JSON import / file storage এখান থেকে। সাধারণ user
          // কখনো এই tile দেখবে না।
          if (auth.isAuthor)
            ListTile(
              leading: const Icon(Icons.admin_panel_settings),
              title: Text(tr('পরিচালনা', 'Management'),
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(tr('JSON import · File storage · Dashboard',
                  'JSON import · File storage · Dashboard')),
              onTap: () {
                Navigator.of(context).pop();
                openAuthor();
              },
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
          // কোন build চলছে চোখে দেখা যাবে — web-এ পুরনো build
          // আটকে আছে কিনা বোঝার জন্য (akter, ২০২৬-১২-২১)।
          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('Build ${const int.fromEnvironment('EXAMELIA_BUILD')}'),
            subtitle: Text('Examelia'),
          ),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('About'),
            subtitle: const Text('Developer · asjonayedhasan@gmail.com'),
            onTap: () => go(const SettingsScreen()),
          ),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Logout'),
            onTap: () async {
              Navigator.of(context).pop();
              await showLogoutDialog(context);
            },
          ),
        ],
      ),
    ),
  );
}
