import 'dart:async';
import 'dart:math' as math;
// Examelia login/signup screens — Bengali, mint-teal neumorphic
// animated design (akter-এর confirm করা preview, ২০২৬-১২-২৩)।
// শুধু presentation বদলেছে: auth logic / state machine /
// validation / error message আগের মতোই — একবারে একটা field
// দেখায়, ধাপ এগোলে logo-র teal ring ভরে, শেষে spinner →
// checkmark pop।

import 'package:flutter/material.dart';

import 'auth_service.dart';
import 'feature_cards.dart';
import 'guest.dart';
import 'i18n.dart';
import 'screens.dart' show exameliaTab, kSavedTab;
import 'store.dart';
import 'visitor_count.dart';
import 'theme.dart';

// ---------------------------------------------------------------------------
// Preview-এর রঙ (light / dark) — app-এর White/Dark/AMOLED palette-এর
// সঙ্গে মিলিয়ে: dark হলে preview-এর dark, AMOLED-এও একই card কালো
// background-এর ওপরে।
// ---------------------------------------------------------------------------

const Color _kTeal = Color(0xFF2F9D86);
const Color _kTealDeep = Color(0xFF1F8271);
const Color _kAmberTick = Color(0xFFE8A13A);

Color get _neuScreen =>
    kDarkMode ? const Color(0xFF10201C) : const Color(0xFFF4F8F5);
Color get _neuCard =>
    kDarkMode ? const Color(0xFF12251F) : const Color(0xFFF4F8F5);
Color get _neuInk =>
    kDarkMode ? const Color(0xFFE7F2EE) : const Color(0xFF17322E);
Color get _neuMuted =>
    kDarkMode ? const Color(0xFF9DB8B0) : const Color(0xFF6E8A82);
Color get _neuFaint =>
    kDarkMode ? const Color(0xFF5F7D74) : const Color(0xFF9DB8B0);
Color get _neuShadowDark => kDarkMode
    ? const Color(0x80000000)
    : const Color(0x2417322E); // rgba(23,50,46,.14)
Color get _neuShadowSoft => kDarkMode
    ? const Color(0x61000000)
    : const Color(0x1A17322E); // rgba(23,50,46,.10)
Color get _neuShadowLight =>
    kDarkMode ? const Color(0x0EFFFFFF) : const Color(0xF2FFFFFF);
Color get _neuTrack =>
    kDarkMode ? const Color(0x382F9D86) : const Color(0x292F9D86);
Color get _neuPill =>
    kDarkMode ? const Color(0xFF21473D) : const Color(0xFFFFFFFF);
Color get _neuPillText => kDarkMode ? const Color(0xFF8FE3CD) : _kTealDeep;
Color get _neuIndigo =>
    kDarkMode ? const Color(0xFF948DF2) : const Color(0xFF4F46C8);
Color get _neuDanger =>
    kDarkMode ? const Color(0xFFE08A80) : const Color(0xFFC0564B);

List<BoxShadow> _neuRaised({double blur = 30, double offset = 14}) =>
    <BoxShadow>[
      BoxShadow(
        color: _neuShadowSoft,
        offset: Offset(offset, offset),
        blurRadius: blur,
      ),
      BoxShadow(
        color: _neuShadowLight,
        offset: Offset(-offset, -offset),
        blurRadius: blur,
      ),
    ];

/// ভেতরে ঢোকানো (inset) ভাব: Flutter-এ inset shadow নেই, তাই
/// হালকা border + নিচে সাদা আভা দিয়ে একই অনুভূতি।
BoxDecoration _neuInset({double radius = 999}) => BoxDecoration(
  color: _neuScreen,
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(
    color: kDarkMode ? const Color(0x14FFFFFF) : const Color(0x0F17322E),
  ),
  boxShadow: <BoxShadow>[
    BoxShadow(
      color: _neuShadowLight,
      offset: const Offset(0, 1.5),
      blurRadius: 1,
    ),
  ],
);

const String _kBnFont = 'HindSiliguri';

TextStyle _bn(double size, FontWeight weight, Color color, {double? height}) =>
    TextStyle(
      fontFamily: _kBnFont,
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
    );

// ---------------------------------------------------------------------------
// ছোট animated অংশগুলো
// ---------------------------------------------------------------------------

/// Logo badge: teal ring ধাপ অনুযায়ী ভরে, মাঝখানে indigo E +
/// amber tick; সফল হলে E সরে গিয়ে teal checkmark pop করে।
class _LogoBadge extends StatelessWidget {
  const _LogoBadge({required this.fraction, required this.success});
  final double fraction; // 0..1
  final bool success;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 136,
      height: 136,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          TweenAnimationBuilder<double>(
            tween: Tween<double>(end: fraction.clamp(0, 1)),
            duration: const Duration(milliseconds: 700),
            curve: const Cubic(0.6, 0, 0.25, 1),
            builder: (BuildContext c, double v, Widget? _) => CustomPaint(
              size: const Size(136, 136),
              painter: _RingPainter(v),
            ),
          ),
          Container(
            width: 104,
            height: 104,
            decoration: BoxDecoration(
              color: _neuCard,
              shape: BoxShape.circle,
              boxShadow: _neuRaised(blur: 18, offset: 8),
            ),
            alignment: Alignment.center,
            child: Stack(
              alignment: Alignment.center,
              children: <Widget>[
                AnimatedOpacity(
                  opacity: success ? 0 : 1,
                  duration: const Duration(milliseconds: 250),
                  child: AnimatedScale(
                    scale: success ? 0.6 : 1,
                    duration: const Duration(milliseconds: 250),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: <Widget>[
                        Text(
                          'E',
                          style: TextStyle(
                            fontFamily: _kBnFont,
                            fontSize: 56,
                            fontWeight: FontWeight.w800,
                            height: 1,
                            color: _neuIndigo,
                          ),
                        ),
                        const Positioned(
                          right: -20,
                          bottom: 2,
                          child: Icon(
                            Icons.check,
                            size: 24,
                            color: _kAmberTick,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                AnimatedScale(
                  scale: success ? 1 : 0.4,
                  duration: const Duration(milliseconds: 550),
                  curve: const Cubic(0.3, 1.6, 0.5, 1),
                  child: AnimatedOpacity(
                    opacity: success ? 1 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: const Icon(Icons.check, size: 54, color: _kTeal),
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

class _RingPainter extends CustomPainter {
  _RingPainter(this.fraction);
  final double fraction;
  @override
  void paint(Canvas canvas, Size size) {
    const double stroke = 6;
    final Rect rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: (size.width - stroke) / 2,
    );
    final Paint track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = _neuTrack;
    canvas.drawArc(rect, 0, math.pi * 2, false, track);
    if (fraction > 0) {
      final Paint prog = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = _kTeal;
      canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * fraction, false, prog);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.fraction != fraction;
}

/// ওপরে ডানদিকে dark/light toggle (preview-এর মতোই)।
/// App-এর আসল theme setting-ই বদলায় ও save থাকে।
class _ThemeToggle extends StatelessWidget {
  const _ThemeToggle();
  @override
  Widget build(BuildContext context) {
    final bool dark = kDarkMode;
    return Semantics(
      button: true,
      label: tr('ডার্ক / লাইট বদলাও', 'Toggle dark / light'),
      child: GestureDetector(
        onTap: () => Store.instance.setTheme(dark ? 'white' : 'dark'),
        child: Container(
          width: 58,
          height: 32,
          decoration: _neuInset(),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 450),
            curve: const Cubic(0.6, -0.1, 0.3, 1.4),
            alignment: dark ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 26,
              height: 26,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                color: _neuPill,
                shape: BoxShape.circle,
                boxShadow: _neuRaised(blur: 5, offset: 2),
              ),
              child: Icon(
                dark ? Icons.nightlight_round : Icons.wb_sunny,
                size: 15,
                color: dark ? const Color(0xFFF2C879) : _kAmberTick,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Login/signup পর্দার ওপরে বাংলা / English বাছাই (akter,
/// ২০২৬-১২-২৩)। App-এর আসল language setting-ই বদলায়
/// (Store.setLanguage — persist হয়, Settings-এর ভাষার
/// সঙ্গে একই), তাই auth পর্দা আর ভেতরের app দুটোতেই
/// একই ভাষা থাকে। শুধু visual — auth logic ছোঁয়া হয়নি।
class _LanguageToggle extends StatelessWidget {
  const _LanguageToggle();
  @override
  Widget build(BuildContext context) {
    final bool en = Store.instance.language == 'en';
    Widget seg(String label, String value) {
      final bool on = en == (value == 'en');
      return Semantics(
        button: true,
        selected: on,
        label: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: on ? null : () => Store.instance.setLanguage(value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: on ? _neuPill : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
              boxShadow: on ? _neuRaised(blur: 5, offset: 2) : null,
            ),
            child: Text(
              label,
              style: _bn(12.5, FontWeight.w700, on ? _neuPillText : _neuMuted),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: _neuInset(),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[seg('বাংলা', 'bn'), seg('English', 'en')],
      ),
    );
  }
}

/// লগইন / নতুন অ্যাকাউন্ট pill toggle; পাশে ধাপ পেছানোর বাটন।
/// [selected] null হলে (forgot/setup) slider লুকানো থাকে।
class _ModeToggle extends StatelessWidget {
  const _ModeToggle({
    required this.selected,
    required this.onChanged,
    required this.showBack,
    required this.onBack,
  });
  final bool? selected; // false=লগইন, true=নতুন অ্যাকাউন্ট
  final ValueChanged<bool>? onChanged;
  final bool showBack;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    Widget tab(String label, bool value) {
      final bool active = selected == value;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onChanged == null ? null : () => onChanged!(value),
          child: Center(
            child: AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 300),
              style: _bn(
                15,
                FontWeight.w600,
                active ? _neuPillText : _neuMuted,
              ),
              child: Text(label),
            ),
          ),
        ),
      );
    }

    return Row(
      children: <Widget>[
        AnimatedContainer(
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOut,
          width: showBack ? 46 : 0,
          child: showBack
              ? Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: GestureDetector(
                    onTap: onBack,
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: _neuCard,
                        shape: BoxShape.circle,
                        boxShadow: _neuRaised(blur: 9, offset: 4),
                      ),
                      child: Icon(
                        Icons.chevron_left,
                        size: 22,
                        color: _neuPillText,
                      ),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        Expanded(
          child: Container(
            height: 46,
            decoration: _neuInset(),
            child: Stack(
              children: <Widget>[
                AnimatedAlign(
                  duration: const Duration(milliseconds: 450),
                  curve: const Cubic(0.65, 0, 0.25, 1.15),
                  alignment: selected == true
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: AnimatedOpacity(
                    opacity: selected == null ? 0 : 1,
                    duration: const Duration(milliseconds: 300),
                    child: FractionallySizedBox(
                      widthFactor: 0.5,
                      child: Container(
                        margin: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: _neuPill,
                          borderRadius: BorderRadius.circular(999),
                          boxShadow: _neuRaised(blur: 8, offset: 3),
                        ),
                      ),
                    ),
                  ),
                ),
                Row(
                  children: <Widget>[
                    tab(tr('লগইন', 'Log in'), false),
                    tab(tr('নতুন অ্যাকাউন্ট', 'New account'), true),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// একটা pill field: icon + ছোট label + লেখা, password হলে চোখ।
class _NeuField extends StatelessWidget {
  const _NeuField({
    required this.controller,
    required this.label,
    required this.hint,
    required this.icon,
    this.focusNode,
    this.obscure = false,
    this.showPassword = false,
    this.onTogglePassword,
    this.keyboardType,
    this.autofillHints,
    this.maxLength,
    this.letterSpacing,
    this.enabled = true,
    this.onSubmitted,
  });
  final TextEditingController controller;
  final String label;
  final String hint;
  final IconData icon;
  final FocusNode? focusNode;
  final bool obscure;
  final bool showPassword;
  final VoidCallback? onTogglePassword;
  final TextInputType? keyboardType;
  final List<String>? autofillHints;
  final int? maxLength;
  final double? letterSpacing;
  final bool enabled;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 62,
      padding: const EdgeInsets.fromLTRB(22, 0, 12, 0),
      decoration: _neuInset(),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 20, color: _kTeal),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  style: _bn(11, FontWeight.w600, _neuFaint, height: 1.2),
                ),
                TextField(
                  controller: controller,
                  focusNode: focusNode,
                  enabled: enabled,
                  obscureText: obscure && !showPassword,
                  keyboardType: keyboardType,
                  autofillHints: autofillHints,
                  maxLength: maxLength,
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: TextInputAction.next,
                  onSubmitted: onSubmitted,
                  style: TextStyle(
                    fontFamily: _kBnFont,
                    fontSize: letterSpacing != null ? 19 : 16.5,
                    fontWeight: FontWeight.w600,
                    color: _neuInk,
                    letterSpacing: letterSpacing,
                    height: 1.35,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    counterText: '',
                    contentPadding: EdgeInsets.zero,
                    hintText: hint,
                    hintStyle: _bn(16.5, FontWeight.w500, _neuFaint),
                  ),
                ),
              ],
            ),
          ),
          if (obscure)
            IconButton(
              tooltip: tr('Password দেখাও / লুকাও', 'Show / hide password'),
              icon: Icon(
                showPassword ? Icons.visibility_off : Icons.visibility,
                size: 19,
                color: _neuFaint,
              ),
              onPressed: onTogglePassword,
            ),
        ],
      ),
    );
  }
}

/// ভুল হলে field ঝাঁকুনি খায় (preview-এর shake)।
class _Shake extends StatefulWidget {
  const _Shake({required this.trigger, required this.child});
  final int trigger;
  final Widget child;
  @override
  State<_Shake> createState() => _ShakeState();
}

class _ShakeState extends State<_Shake> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );

  @override
  void didUpdateWidget(_Shake old) {
    super.didUpdateWidget(old);
    if (widget.trigger != old.trigger) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (BuildContext c, Widget? child) {
        final double t = _c.value;
        final double dx = t == 0 || t == 1
            ? 0
            : math.sin(t * math.pi * 4) * 8 * (1 - t);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: widget.child,
    );
  }
}

/// ধাপের dots: চলতি ধাপ লম্বা teal, পার হওয়া হালকা teal।
class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.index});
  final int count;
  final int index;
  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (int i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 400),
            curve: const Cubic(0.6, 0, 0.25, 1.3),
            width: i == index ? 26 : 8,
            height: 8,
            margin: const EdgeInsets.symmetric(horizontal: 3.5),
            decoration: BoxDecoration(
              color: i == index
                  ? _kTeal
                  : (i < index ? const Color(0x8C2F9D86) : _neuTrack),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
      ],
    );
  }
}

/// গোল তীর বাটন; busy হলে spinner।
class _ArrowButton extends StatelessWidget {
  const _ArrowButton({required this.busy, required this.onPressed});
  final bool busy;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tr('পরের ধাপে যাও', 'Next step'),
      child: GestureDetector(
        onTap: busy ? null : onPressed,
        child: Container(
          width: 66,
          height: 66,
          decoration: BoxDecoration(
            color: _neuCard,
            shape: BoxShape.circle,
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: _neuShadowDark,
                offset: const Offset(7, 7),
                blurRadius: 16,
              ),
              BoxShadow(
                color: _neuShadowLight,
                offset: const Offset(-7, -7),
                blurRadius: 16,
              ),
            ],
          ),
          child: busy
              ? const Padding(
                  padding: EdgeInsets.all(18),
                  child: CircularProgressIndicator(
                    strokeWidth: 3,
                    color: _kTeal,
                  ),
                )
              : Icon(Icons.arrow_forward, size: 27, color: _neuPillText),
        ),
      ),
    );
  }
}

Widget _textLink(String label, VoidCallback? onTap) {
  return TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      foregroundColor: _neuPillText,
      minimumSize: const Size(0, 38),
      padding: const EdgeInsets.symmetric(horizontal: 14),
    ),
    child: Text(label, style: _bn(14, FontWeight.w600, _neuPillText)),
  );
}

/// পুরো auth পর্দার কাঠামো: brand + theme toggle + neumorphic card।
class _AuthShell extends StatelessWidget {
  const _AuthShell({
    required this.heading,
    required this.subtitle,
    required this.ringFraction,
    required this.success,
    required this.child,
    this.toggle,
    this.footer,
  });
  final String heading;
  final String subtitle;
  final double ringFraction;
  final bool success;
  final Widget? toggle;
  final Widget child;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final double w = MediaQuery.of(context).size.width;
    return Scaffold(
      backgroundColor: Store.instance.themeName == 'amoled'
          ? Colors.black
          : _neuScreen,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: w >= 700 ? 440 : 560),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text.rich(
                              TextSpan(
                                children: <InlineSpan>[
                                  TextSpan(
                                    text: 'Examelia',
                                    style: _bn(
                                      29,
                                      FontWeight.w800,
                                      _neuInk,
                                      height: 1.05,
                                    ),
                                  ),
                                  TextSpan(
                                    text: '.',
                                    style: _bn(
                                      29,
                                      FontWeight.w800,
                                      _kTeal,
                                      height: 1.05,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              tr(
                                'প্রশ্ন বানাও • প্র্যাকটিস করো • সেট সেভ রাখো',
                                'Make questions • Practice • Save sets',
                              ),
                              style: _bn(12.5, FontWeight.w500, _neuMuted),
                            ),
                          ],
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: _LanguageToggle(),
                      ),
                      const SizedBox(width: 8),
                      const Padding(
                        padding: EdgeInsets.only(top: 4),
                        child: _ThemeToggle(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
                    decoration: BoxDecoration(
                      color: _neuCard,
                      borderRadius: BorderRadius.circular(34),
                      boxShadow: _neuRaised(),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (toggle != null) toggle!,
                        const SizedBox(height: 26),
                        _LogoBadge(fraction: ringFraction, success: success),
                        const SizedBox(height: 20),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 450),
                          transitionBuilder: (Widget c, Animation<double> a) =>
                              FadeTransition(
                                opacity: a,
                                child: SlideTransition(
                                  position: Tween<Offset>(
                                    begin: const Offset(0, 0.18),
                                    end: Offset.zero,
                                  ).animate(a),
                                  child: c,
                                ),
                              ),
                          child: Column(
                            key: ValueKey<String>('$heading|$subtitle'),
                            children: <Widget>[
                              Text(
                                heading,
                                textAlign: TextAlign.center,
                                style: _bn(
                                  25,
                                  FontWeight.w700,
                                  _neuInk,
                                  height: 1.25,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                subtitle,
                                textAlign: TextAlign.center,
                                style: _bn(14, FontWeight.w500, _neuMuted),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        child,
                        if (footer != null) ...<Widget>[
                          const SizedBox(height: 26),
                          footer!,
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// ধাপের field বদলালে পাশ থেকে slide করে আসে।
Widget _stepSlide(String key, bool forward, Widget child) {
  return AnimatedSwitcher(
    duration: const Duration(milliseconds: 450),
    switchInCurve: const Cubic(0.5, 0.9, 0.3, 1),
    transitionBuilder: (Widget c, Animation<double> a) {
      final bool incoming = c.key == ValueKey<String>(key);
      final Offset begin = Offset((incoming == forward) ? 0.14 : -0.14, 0);
      return FadeTransition(
        opacity: a,
        child: SlideTransition(
          position: Tween<Offset>(begin: begin, end: Offset.zero).animate(a),
          child: c,
        ),
      );
    },
    child: KeyedSubtree(key: ValueKey<String>(key), child: child),
  );
}

Widget _hintText(String? hint) {
  return SizedBox(
    height: 28,
    child: Center(
      child: AnimatedOpacity(
        opacity: hint == null ? 0 : 1,
        duration: const Duration(milliseconds: 250),
        child: Text(
          hint ?? '',
          textAlign: TextAlign.center,
          style: _bn(13, FontWeight.w600, _neuDanger),
        ),
      ),
    ),
  );
}

void _showError(BuildContext context, Object e) {
  ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(friendlyAuthError(e))));
}

class SetupNeededScreen extends StatelessWidget {
  const SetupNeededScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return _AuthShell(
      heading: tr('Supabase setup বাকি আছে', 'Supabase setup pending'),
      subtitle: tr(
        'প্রশ্ন বানাও • প্র্যাকটিস করো • সেট সেভ রাখো',
        'Make questions • Practice • Save sets',
      ),
      ringFraction: 0,
      success: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(Icons.cloud_off, color: _kAmberTick),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  tr('Supabase setup বাকি আছে', 'Supabase setup pending'),
                  style: _bn(17, FontWeight.w800, _neuInk),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            tr(
                  'এই build-এ Supabase-এর ঠিকানা দেওয়া হয়নি, তাই login ',
                  'This build has no Supabase address, so login ',
                ) +
                tr(
                  'চালু করা যাচ্ছে না। SUPABASE_SETUP_BN.md ফাইলের ধাপগুলো ',
                  'cannot start. Finish the steps in SUPABASE_SETUP_BN.md, ',
                ) +
                tr(
                  'শেষ করে GitHub secrets-এ EXAMELIA_SUPABASE_URL আর ',
                  'put EXAMELIA_SUPABASE_URL and ',
                ) +
                tr(
                  'EXAMELIA_SUPABASE_ANON_KEY বসিয়ে আবার build দিলেই ',
                  'EXAMELIA_SUPABASE_ANON_KEY in GitHub secrets and build again ',
                ) +
                tr('login চালু হবে।', 'to enable login.'),
            style: _bn(14, FontWeight.w500, _neuMuted, height: 1.45),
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
    return _AuthShell(
      heading: tr('একটু অপেক্ষা করো…', 'Please wait…'),
      subtitle: tr(
        'প্রশ্ন বানাও • প্র্যাকটিস করো • সেট সেভ রাখো',
        'Make questions • Practice • Save sets',
      ),
      ringFraction: 0,
      success: false,
      child: const CircularProgressIndicator(color: _kTeal),
    );
  }
}

/// Login + Sign up — MyChat-এর হুবহু system:
/// Sign up: শুধু email → Gmail/email-এ verification code →
/// code মিললে username + নতুন password + confirm password।
/// Login: email + password, অথবা Continue with Google এক click-এ
/// (আগে sign up করা থাকলে সরাসরি ঢুকবে; প্রথমবার হলে
/// username + password set করতে হবে)।
/// Design: একবারে একটা field (preview) — ভেতরের ধাপ/logic আগেরই।
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> with WidgetsBindingObserver {
  bool _isSignup = false;
  // fo: প্রথম screen আগে, login/signup চাপলেই আগের form।
  bool _showForm = false;
  bool _busy = false;
  bool _showPassword = false;
  bool _success = false;
  // signup ধাপ: 0 = email, 1 = code, 2 = username+password
  int _step = 0;
  // শুধু দেখানোর ধাপ: login-এ 0=email, 1=password;
  // signup details-এ 0=username, 1=নতুন password, 2=আবার password।
  int _uiStep = 0;
  bool _forward = true;
  String? _hint;
  int _shake = 0;
  final TextEditingController _username = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _password2 = TextEditingController();
  final TextEditingController _code = TextEditingController();
  final FocusNode _emailFocus = FocusNode();
  final FocusNode _passwordFocus = FocusNode();
  final FocusNode _codeFocus = FocusNode();
  final FocusNode _usernameFocus = FocusNode();
  final FocusNode _password2Focus = FocusNode();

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
    // fo: visitor শুধু সংখ্যা, দিনে একবার।
    recordAppVisitOnce(isGuest: true);
  }

  /// Saved account-এ tap: password save/Google হলে সরাসরি
  /// ঢুকবে; save না থাকলে email বসে যাবে, শুধু password
  /// লিখলেই হবে।
  Future<void> _savedAccountTap() async {
    final SavedAccount? account = AuthController.instance.savedAccount;
    if (account == null || _busy) return;
    if (!account.oneClick) {
      setState(() {
        _showForm = true;
        _isSignup = false;
        _step = 0;
        _uiStep = 1;
        _forward = true;
        _email.text = account.email;
      });
      _msg(tr('শুধু password-টা লেখো', 'Just enter your password'));
      _passwordFocus.requestFocus();
      return;
    }
    setState(() => _busy = true);
    try {
      await AuthController.instance
          .signInSavedAccount()
          .timeout(const Duration(seconds: 45));
      if (mounted) setState(() => _success = true);
    } catch (e) {
      if (!mounted) return;
      if (e.toString().contains('no-saved-password')) {
        setState(() {
          _isSignup = false;
          _step = 0;
          _uiStep = 1;
          _forward = true;
          _email.text = account.email;
        });
        _msg(
          tr(
            'Save করা password আর চলছে না — password-টা লেখো',
            'Saved password no longer works — enter your password',
          ),
        );
        _passwordFocus.requestFocus();
      } else {
        _showError(context, e);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _savedAccountCard() {
    final SavedAccount? account = AuthController.instance.savedAccount;
    if (account == null || _isSignup || _step != 0 || _uiStep != 0) {
      return const SizedBox.shrink();
    }
    final String title = account.name.isNotEmpty
        ? account.name
        : (account.username.isNotEmpty ? account.username : account.email);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Container(
        decoration: BoxDecoration(
          color: _neuCard,
          borderRadius: BorderRadius.circular(24),
          boxShadow: _neuRaised(blur: 14, offset: 6),
        ),
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: _kAmberTick,
            child: Icon(
              account.isGoogle ? Icons.g_mobiledata : Icons.person,
              color: _kTealDeep,
            ),
          ),
          title: Text(title, style: _bn(15, FontWeight.w800, _neuInk)),
          subtitle: Text(
            account.oneClick
                ? tr(
                    '${account.email}\nTap করলেই ঢুকবে',
                    '${account.email}\nTap to sign in',
                  )
                : tr(
                    '${account.email}\nTap করে শুধু password দাও',
                    '${account.email}\nTap and just enter your password',
                  ),
            style: _bn(12.5, FontWeight.w500, _neuMuted),
          ),
          isThreeLine: true,
          trailing: IconButton(
            tooltip: tr('Account ভুলে যাও', 'Forget account'),
            icon: Icon(Icons.close, color: _neuMuted),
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
    _emailFocus.dispose();
    _passwordFocus.dispose();
    _codeFocus.dispose();
    _usernameFocus.dispose();
    _password2Focus.dispose();
    super.dispose();
  }

  void _msg(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// ধাপের ভুল: field-এর নিচে লাল hint + shake + আগের SnackBar-ও।
  void _fail(String text) {
    setState(() {
      _hint = text;
      _shake++;
    });
    _msg(text);
  }

  Future<void> _submit() async {
    final AuthController auth = AuthController.instance;
    final String email = _email.text.trim();
    if (_isSignup) {
      if (email.isEmpty || !email.contains('@')) {
        _fail(tr('সঠিক email দাও', 'Enter a valid email'));
        return;
      }
    } else if (email.isEmpty || _password.text.length < 6) {
      _fail(
        tr(
          'Email দাও এবং password কমপক্ষে ৬ অক্ষরের দাও',
          'Enter your email and a password of at least 6 characters',
        ),
      );
      return;
    }
    setState(() {
      _busy = true;
      _hint = null;
    });
    try {
      if (_isSignup) {
        // আগে email-এ code যাবে, code মিললে তবেই account তৈরি হবে
        await auth.sendSignupCode(email);
        if (mounted) {
          setState(() {
            _step = 1;
            _uiStep = 0;
            _forward = true;
            _code.clear();
          });
          _codeFocus.requestFocus();
        }
      } else {
        // Login-এ কোনো verification নেই
        await auth
            .signIn(email, _password.text)
            .timeout(const Duration(seconds: 45));
        if (mounted) setState(() => _success = true);
      }
    } catch (e) {
      if (!mounted) return;
      if (!_isSignup && e.toString().toLowerCase().contains('not confirmed')) {
        _fail(
          tr(
            'এই email-এর sign up শেষ হয়নি। আবার sign up করো।',
            'Sign up was not completed for this email. Please sign up again.',
          ),
        );
      } else {
        _showError(context, e);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmCode() async {
    if (_code.text.trim().length < 6) {
      _fail(tr('Email-এ আসা code-টা দাও', 'Enter the code from your email'));
      return;
    }
    setState(() {
      _busy = true;
      _hint = null;
    });
    try {
      final bool isNew = await AuthController.instance.verifySignupCode(
        _email.text,
        _code.text,
      );
      if (!mounted) return;
      if (!isNew) {
        setState(() {
          _step = 0;
          _uiStep = 0;
          _isSignup = false;
          _forward = false;
        });
        _msg(
          tr(
            'এই email-এ আগেই account আছে, login করো',
            'An account already exists for this email. Please log in.',
          ),
        );
      } else {
        FocusManager.instance.primaryFocus?.unfocus();
        setState(() {
          _step = 2;
          _uiStep = 0;
          _forward = true;
          _username.clear();
          _password.clear();
          _password2.clear();
        });
        _usernameFocus.requestFocus();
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
      _fail(
        tr(
          'Username কমপক্ষে ৩ অক্ষরের দাও',
          'Username must be at least 3 characters',
        ),
      );
      return;
    }
    if (name.contains(RegExp(r'\s'))) {
      _fail(tr('Username-এ space থাকবে না', 'No spaces in username'));
      return;
    }
    final String? policy = passwordPolicyError(_password.text);
    if (policy != null) {
      _fail(policy);
      return;
    }
    if (_password.text != _password2.text) {
      _fail(tr('দুটো password মিলছে না', 'Passwords do not match'));
      return;
    }
    setState(() {
      _busy = true;
      _hint = null;
    });
    try {
      await AuthController.instance.completeProfileSetup(
        username: name,
        password: _password.text,
      );
      if (mounted) setState(() => _success = true);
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
        _uiStep = 0;
        _isSignup = true;
        _forward = false;
        _hint = null;
      });
    }
  }

  Future<void> _google() async {
    setState(() {
      _busy = true;
      _hint = null;
    });
    try {
      await AuthController.instance.signInWithGoogle();
      if (mounted) setState(() => _success = true);
    } catch (e) {
      if (mounted) _showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// তীর বাটন: ধাপ এগোনো শুধু দেখানোর ব্যাপার; আসল কাজ আগের
  /// _submit / _confirmCode / _createAccount-ই করে, একই validation-এ।
  void _advance() {
    if (_busy || _success) return;
    if (_step == 1) {
      _confirmCode();
      return;
    }
    if (_step == 2) {
      if (_uiStep == 0) {
        final String name = _username.text.trim();
        if (name.length < 3) {
          _fail(
            tr(
              'Username কমপক্ষে ৩ অক্ষরের দাও',
              'Username must be at least 3 characters',
            ),
          );
          return;
        }
        if (name.contains(RegExp(r'\s'))) {
          _fail(tr('Username-এ space থাকবে না', 'No spaces in username'));
          return;
        }
        setState(() {
          _uiStep = 1;
          _forward = true;
          _hint = null;
        });
        _passwordFocus.requestFocus();
      } else if (_uiStep == 1) {
        final String? policy = passwordPolicyError(_password.text);
        if (policy != null) {
          _fail(policy);
          return;
        }
        setState(() {
          _uiStep = 2;
          _forward = true;
          _hint = null;
        });
        _password2Focus.requestFocus();
      } else {
        _createAccount();
      }
      return;
    }
    if (_isSignup) {
      _submit();
      return;
    }
    if (_uiStep == 0) {
      final String email = _email.text.trim();
      if (email.isEmpty || !email.contains('@')) {
        _fail(tr('সঠিক email দাও', 'Enter a valid email'));
        return;
      }
      setState(() {
        _uiStep = 1;
        _forward = true;
        _hint = null;
      });
      _passwordFocus.requestFocus();
    } else {
      _submit();
    }
  }

  void _back() {
    if (_busy || _success) return;
    setState(() {
      _forward = false;
      _hint = null;
      if (_step == 1) {
        _step = 0;
        _uiStep = 0;
      } else if (_uiStep > 0) {
        _uiStep--;
      } else {
        _showForm = false; // fo: প্রথম screen-এ ফেরা
      }
    });
  }

  bool get _showBack => !_busy && !_success && _showForm;

  /// ধাপের হিসাব: login ২টা, signup ৫টা (email, code, username,
  /// নতুন password, আবার password)।
  int get _stepCount => _isSignup ? 5 : 2;
  int get _stepIndex {
    if (!_isSignup) return _uiStep;
    if (_step == 0) return 0;
    if (_step == 1) return 1;
    return 2 + _uiStep;
  }

  Widget _currentField() {
    if (_step == 1) {
      return _NeuField(
        controller: _code,
        focusNode: _codeFocus,
        label: tr('Code', 'Code'),
        hint: tr('৮ সংখ্যার code', '8-digit code'),
        icon: Icons.key_outlined,
        keyboardType: TextInputType.number,
        autofillHints: const <String>[AutofillHints.oneTimeCode],
        maxLength: 8,
        letterSpacing: 6,
        enabled: !_busy,
        onSubmitted: (_) => _advance(),
      );
    }
    if (_step == 2) {
      if (_uiStep == 0) {
        return _NeuField(
          controller: _username,
          focusNode: _usernameFocus,
          label: 'Username',
          hint: tr('একটা username বেছে নাও', 'Choose a username'),
          icon: Icons.person_outline,
          autofillHints: const <String>[AutofillHints.username],
          enabled: !_busy,
          onSubmitted: (_) => _advance(),
        );
      }
      if (_uiStep == 1) {
        return _NeuField(
          controller: _password,
          focusNode: _passwordFocus,
          label: tr('নতুন Password', 'New password'),
          hint: tr('নতুন Password দাও', 'Set a new password'),
          icon: Icons.lock_outline,
          obscure: true,
          showPassword: _showPassword,
          onTogglePassword: () =>
              setState(() => _showPassword = !_showPassword),
          autofillHints: const <String>[AutofillHints.newPassword],
          enabled: !_busy,
          onSubmitted: (_) => _advance(),
        );
      }
      return _NeuField(
        controller: _password2,
        focusNode: _password2Focus,
        label: tr('আবার Password', 'Confirm password'),
        hint: tr('আবার Password দাও', 'Repeat the password'),
        icon: Icons.lock_outline,
        obscure: true,
        showPassword: _showPassword,
        onTogglePassword: () => setState(() => _showPassword = !_showPassword),
        autofillHints: const <String>[AutofillHints.newPassword],
        enabled: !_busy,
        onSubmitted: (_) => _advance(),
      );
    }
    if (!_isSignup && _uiStep == 1) {
      return _NeuField(
        controller: _password,
        focusNode: _passwordFocus,
        label: 'Password',
        hint: tr('Password লেখো', 'Enter your password'),
        icon: Icons.lock_outline,
        obscure: true,
        showPassword: _showPassword,
        onTogglePassword: () => setState(() => _showPassword = !_showPassword),
        autofillHints: const <String>[AutofillHints.password],
        enabled: !_busy,
        onSubmitted: (_) => _advance(),
      );
    }
    return _NeuField(
      controller: _email,
      focusNode: _emailFocus,
      label: tr('ইমেইল', 'Email'),
      hint: tr('তোমার ইমেইল লেখো', 'Enter your email'),
      icon: Icons.mail_outline,
      keyboardType: TextInputType.emailAddress,
      autofillHints: const <String>[AutofillHints.email],
      enabled: !_busy,
      onSubmitted: (_) => _advance(),
    );
  }

  Widget _googleButton() {
    return GestureDetector(
      onTap: _busy ? null : _google,
      child: Opacity(
        opacity: _busy ? 0.55 : 1,
        child: Container(
          height: 52,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(999),
            boxShadow: _neuRaised(blur: 14, offset: 6),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                ShaderMask(
                  shaderCallback: (Rect r) => const LinearGradient(
                    colors: <Color>[
                      Color(0xFF4285F4),
                      Color(0xFFEA4335),
                      Color(0xFFFBBC05),
                      Color(0xFF34A853),
                    ],
                  ).createShader(r),
                  child: const Text(
                    'G',
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 11),
                Text(
                  tr('Google দিয়ে লগইন করো', 'Continue with Google'),
                  style: _bn(15.5, FontWeight.w700, const Color(0xFF2B3A36)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// fo প্রথম screen (preview v6): ওপরে বাংলা/English,
  /// cartoon feature কার্ড, "অ্যাপ ঘুরে দেখুন" guest, নিচে
  /// শুধু এক লাইন + login/signup এক লাইনে পাশাপাশি।
  /// চাপলেই আগের login/signup form — auth logic অপরিবর্তিত।
  Widget _firstScreen(BuildContext context) {
    Widget langBtn(String value, String label) {
      final bool on = Store.instance.language == value;
      return GestureDetector(
        onTap: () async {
          await Store.instance.setLanguage(value);
          if (mounted) setState(() {});
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: on ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            style: _bn(13, FontWeight.w800, on ? _kTealDeep : _neuMuted),
          ),
        ),
      );
    }

    Widget authBtn(String label, bool signup, bool filled) {
      return Expanded(
        child: SizedBox(
          height: 52,
          child: filled
              ? FilledButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                          _isSignup = signup;
                          _step = 0;
                          _uiStep = 0;
                          _hint = null;
                          _showForm = true;
                        }),
                  style: FilledButton.styleFrom(
                    backgroundColor: _kTealDeep,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  child: Text(
                    label,
                    style: _bn(15.5, FontWeight.w900, Colors.white),
                  ),
                )
              : OutlinedButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                          _isSignup = signup;
                          _step = 0;
                          _uiStep = 0;
                          _hint = null;
                          _showForm = true;
                        }),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _kTealDeep,
                    side: const BorderSide(color: _kTealDeep, width: 1.6),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  child: Text(
                    label,
                    style: _bn(15.5, FontWeight.w900, _kTealDeep),
                  ),
                ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: _neuScreen,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: <Color>[
                              Color(0xFFB45309),
                              Color(0xFFF59E0B),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.school_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          'Examelia',
                          overflow: TextOverflow.ellipsis,
                          style: _bn(20, FontWeight.w900, _neuInk),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: _neuCard,
                          borderRadius: BorderRadius.circular(999),
                          boxShadow: _neuRaised(blur: 10, offset: 4),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            langBtn('bn', 'বাংলা'),
                            langBtn('en', 'English'),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Expanded(
                    child: FeatureCardCarousel(
                      cards: kFirstScreenCards,
                      fill: true,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _savedAccountCard(),
                  SizedBox(
                    height: 50,
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : () => guestMode.value = true,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _kTealDeep,
                        side: const BorderSide(color: _kTeal, width: 1.4),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      icon: const Icon(Icons.visibility_outlined),
                      label: Text(
                        tr('অ্যাপ ঘুরে দেখুন', 'Browse the app'),
                        style: _bn(15.5, FontWeight.w900, _kTealDeep),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    tr(
                      'সব সুবিধা পেতে লগইন বা সাইন আপ করুন',
                      'Login or Sign up to get everything',
                    ),
                    textAlign: TextAlign.center,
                    style: _bn(14.5, FontWeight.w800, _neuInk),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      authBtn(tr('লগইন করুন', 'Log in'), false, true),
                      const SizedBox(width: 10),
                      authBtn(tr('সাইন আপ করুন', 'Sign up'), true, false),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_showForm && !_success) return _firstScreen(context);
    final String heading = _success
        ? tr('হয়ে গেছে!', 'Done!')
        : (_isSignup
              ? tr('অ্যাকাউন্ট তৈরি করো', 'Create your account')
              : tr('আবার স্বাগতম', 'Welcome back'));
    final String subtitle = _success
        ? tr('স্বাগতম Examelia-তে', 'Welcome to Examelia')
        : (_step == 1
              ? tr(
                  '৮ সংখ্যার code পাঠানো হয়েছে:\n${_email.text.trim()}',
                  'We sent a code to:\n${_email.text.trim()}',
                )
              : (_step == 2
                    ? _email.text.trim()
                    : (_isSignup
                          ? tr('এক মিনিটেই হয়ে যাবে', 'It takes a minute')
                          : tr(
                              'তোমার Examelia-তে লগইন করো',
                              'Log in to your Examelia',
                            ))));
    return _AuthShell(
      heading: heading,
      subtitle: subtitle,
      ringFraction: (_busy || _success)
          ? 1
          : (_stepIndex + 1) / (_stepCount + 1),
      success: _success,
      toggle: _ModeToggle(
        selected: _success ? null : _isSignup,
        onChanged: _busy
            ? null
            : (bool v) => setState(() {
                _isSignup = v;
                _step = 0;
                _uiStep = 0;
                _forward = v;
                _hint = null;
                if (!v) AuthController.instance.abandonSignupHold();
              }),
        showBack: _showBack,
        onBack: _back,
      ),
      footer: _step == 0 && !_success
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _googleButton(),
                _textLink(
                  tr('লগইন ছাড়া দেখো (Guest)', 'Browse without login (Guest)'),
                  _busy ? null : () => guestMode.value = true,
                ),
                if (!_isSignup)
                  _textLink(
                    tr('Password ভুলে গেছো?', 'Forgot password?'),
                    _busy
                        ? null
                        : () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => ForgotPasswordScreen(
                                  email: _email.text.trim(),
                                ),
                              ),
                            );
                          },
                  ),
              ],
            )
          : null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _savedAccountCard(),
          _Shake(
            trigger: _shake,
            child: _stepSlide(
              '${_isSignup ? 's' : 'l'}-$_step-$_uiStep',
              _forward,
              _currentField(),
            ),
          ),
          _hintText(_hint),
          _Dots(count: _stepCount, index: _stepIndex),
          const SizedBox(height: 20),
          _ArrowButton(busy: _busy, onPressed: _advance),
          if (_busy) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              _step == 2
                  ? tr('অ্যাকাউন্ট তৈরি হচ্ছে…', 'Creating your account…')
                  : tr('অপেক্ষা করো…', 'Please wait…'),
              style: _bn(13, FontWeight.w600, _neuMuted),
            ),
          ],
          if (_isSignup && _step == 0) ...<Widget>[
            const SizedBox(height: 12),
            Text(
              tr(
                'Gmail, Yahoo, Hotmail — যেকোনো email-এই হবে। '
                    'তীর বাটনে চাপলেই ওই email-এ verification code যাবে। '
                    'Code দিলে username আর password set করে account তৈরি হবে।',
                'Any email works — Gmail, Yahoo, Hotmail. '
                    'Tap the arrow and a verification code will be sent to your '
                    'email. Enter it, then set a username and password.',
              ),
              style: _bn(12.5, FontWeight.w500, _neuMuted, height: 1.45),
              textAlign: TextAlign.center,
            ),
          ],
          if (_step == 1)
            _textLink(
              tr('Code আসেনি? আবার পাঠাও', 'No code? Send again'),
              _busy
                  ? null
                  : () async {
                      try {
                        await AuthController.instance.resendSignupCode(
                          _email.text,
                        );
                        _msg(
                          tr(
                            'নতুন code পাঠানো হয়েছে',
                            'A new code has been sent',
                          ),
                        );
                      } catch (e) {
                        if (mounted) _showError(context, e);
                      }
                    },
            ),
          if (_step == 2)
            _textLink(tr('বাতিল', 'Cancel'), _busy ? null : _cancelSignup),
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
  late final TextEditingController _email = TextEditingController(
    text: widget.email,
  );
  final TextEditingController _code = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _password2 = TextEditingController();
  final FocusNode _codeFocus = FocusNode();
  final FocusNode _passwordFocus = FocusNode();
  final FocusNode _password2Focus = FocusNode();
  bool _sent = false;
  String _sentEmail = '';
  bool _busy = false;
  bool _success = false;
  bool _showPassword = false;
  // দেখানোর ধাপ: 0=email, 1=code, 2=নতুন password, 3=আবার password
  int _uiStep = 0;
  bool _forward = true;
  String? _hint;
  int _shake = 0;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    _password2.dispose();
    _codeFocus.dispose();
    _passwordFocus.dispose();
    _password2Focus.dispose();
    super.dispose();
  }

  void _fail(String text) {
    setState(() {
      _hint = text;
      _shake++;
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _sendCode() async {
    setState(() {
      _busy = true;
      _hint = null;
    });
    try {
      await AuthController.instance.sendPasswordResetCode(_email.text);
      if (mounted) {
        setState(() {
          _sent = true;
          _sentEmail = _email.text.trim();
          _uiStep = 1;
          _forward = true;
        });
        _codeFocus.requestFocus();
      }
    } catch (e) {
      if (mounted) _showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resendCode() async {
    setState(() => _busy = true);
    try {
      await AuthController.instance.sendPasswordResetCode(_email.text);
      if (mounted) {
        setState(() => _sentEmail = _email.text.trim());
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'নতুন code পাঠানো হয়েছে — email দেখো',
                'A new code was sent — check your email',
              ),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) _showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reset() async {
    final String? policy = passwordPolicyError(_password.text);
    if (policy != null) {
      _fail(policy);
      return;
    }
    if (_password.text != _password2.text) {
      _fail(
        tr(
          'দুটো password এক হয়নি — আবার লেখো',
          'The two passwords do not match — try again',
        ),
      );
      return;
    }
    setState(() {
      _busy = true;
      _hint = null;
    });
    try {
      await AuthController.instance.resetPasswordWithCode(
        _email.text,
        _code.text,
        _password.text,
      );
      if (!mounted) return;
      // spinner → checkmark pop দেখিয়ে login-এ ফেরে।
      setState(() => _success = true);
      await Future<void>.delayed(const Duration(milliseconds: 650));
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) _showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _advance() {
    if (_busy || _success) return;
    switch (_uiStep) {
      case 0:
        final String email = _email.text.trim();
        if (email.isEmpty || !email.contains('@')) {
          _fail(tr('সঠিক email দাও', 'Enter a valid email'));
          return;
        }
        if (_sent && email == _sentEmail) {
          // একই email-এ code আগেই গেছে — আবার না পাঠিয়ে এগোয়।
          setState(() {
            _uiStep = 1;
            _forward = true;
            _hint = null;
          });
          _codeFocus.requestFocus();
        } else {
          _sendCode();
        }
      case 1:
        if (_code.text.trim().length < 6) {
          _fail(
            tr('Email-এ আসা code-টা দাও', 'Enter the code from your email'),
          );
          return;
        }
        setState(() {
          _uiStep = 2;
          _forward = true;
          _hint = null;
        });
        _passwordFocus.requestFocus();
      case 2:
        final String? policy = passwordPolicyError(_password.text);
        if (policy != null) {
          _fail(policy);
          return;
        }
        setState(() {
          _uiStep = 3;
          _forward = true;
          _hint = null;
        });
        _password2Focus.requestFocus();
      default:
        _reset();
    }
  }

  Widget _currentField() {
    switch (_uiStep) {
      case 1:
        return _NeuField(
          controller: _code,
          focusNode: _codeFocus,
          label: tr('Code', 'Code'),
          hint: tr('৮ সংখ্যার code', '8-digit code'),
          icon: Icons.key_outlined,
          keyboardType: TextInputType.number,
          autofillHints: const <String>[AutofillHints.oneTimeCode],
          maxLength: 8,
          letterSpacing: 6,
          enabled: !_busy,
          onSubmitted: (_) => _advance(),
        );
      case 2:
        return _NeuField(
          controller: _password,
          focusNode: _passwordFocus,
          label: tr('নতুন Password', 'New password'),
          hint: tr('নতুন Password দাও', 'Set a new password'),
          icon: Icons.lock_outline,
          obscure: true,
          showPassword: _showPassword,
          onTogglePassword: () =>
              setState(() => _showPassword = !_showPassword),
          autofillHints: const <String>[AutofillHints.newPassword],
          enabled: !_busy,
          onSubmitted: (_) => _advance(),
        );
      case 3:
        return _NeuField(
          controller: _password2,
          focusNode: _password2Focus,
          label: tr('আবার নতুন Password', 'Confirm new password'),
          hint: tr('আবার Password দাও', 'Repeat the password'),
          icon: Icons.lock_outline,
          obscure: true,
          showPassword: _showPassword,
          onTogglePassword: () =>
              setState(() => _showPassword = !_showPassword),
          autofillHints: const <String>[AutofillHints.newPassword],
          enabled: !_busy,
          onSubmitted: (_) => _advance(),
        );
      default:
        return _NeuField(
          controller: _email,
          label: tr('ইমেইল', 'Email'),
          hint: tr('তোমার ইমেইল লেখো', 'Enter your email'),
          icon: Icons.mail_outline,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const <String>[AutofillHints.email],
          enabled: !_busy,
          onSubmitted: (_) => _advance(),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AuthShell(
      heading: _success
          ? tr('হয়ে গেছে!', 'Done!')
          : tr('Password ফিরে পাও', 'Recover password'),
      subtitle: _success
          ? tr('নতুন password দিয়ে লগইন করো', 'Log in with your new password')
          : (_uiStep == 0
                ? tr(
                    'ইমেইলে code পাঠানো হবে',
                    'A code will be sent to your email',
                  )
                : tr(
                    'Email-এ পাঠানো code আর নতুন password লেখো।',
                    'Enter the code sent to your email and a new password.',
                  )),
      ringFraction: (_busy || _success) ? 1 : (_uiStep + 1) / 5,
      success: _success,
      toggle: _ModeToggle(
        selected: null,
        onChanged: _busy || _success
            ? null
            : (bool v) => Navigator.of(context).pop(),
        showBack: !_busy && !_success,
        onBack: () {
          if (_uiStep > 0) {
            setState(() {
              _uiStep--;
              _forward = false;
              _hint = null;
            });
          } else {
            Navigator.of(context).pop();
          }
        },
      ),
      footer: _success
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (_sent && _uiStep == 1)
                  _textLink(
                    tr('আবার code পাঠাও', 'Resend code'),
                    _busy ? null : _resendCode,
                  ),
                _textLink(
                  tr('লগইনে ফিরে যাও', 'Back to log in'),
                  _busy ? null : () => Navigator.of(context).pop(),
                ),
              ],
            ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _Shake(
            trigger: _shake,
            child: _stepSlide('f-$_uiStep', _forward, _currentField()),
          ),
          _hintText(_hint),
          _Dots(count: 4, index: _uiStep),
          const SizedBox(height: 20),
          _ArrowButton(busy: _busy, onPressed: _advance),
          if (_busy) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              tr('অপেক্ষা করো…', 'Please wait…'),
              style: _bn(13, FontWeight.w600, _neuMuted),
            ),
          ],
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
  final FocusNode _passwordFocus = FocusNode();
  final FocusNode _password2Focus = FocusNode();
  bool _busy = false;
  bool _success = false;
  bool _showPassword = false;
  // দেখানোর ধাপ: 0=username, 1=নতুন password, 2=আবার password
  int _uiStep = 0;
  bool _forward = true;
  String? _hint;
  int _shake = 0;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _password2.dispose();
    _passwordFocus.dispose();
    _password2Focus.dispose();
    super.dispose();
  }

  void _fail(String text) {
    setState(() {
      _hint = text;
      _shake++;
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _finish() async {
    if (_password.text != _password2.text) {
      _fail(
        tr(
          'দুটো password এক হয়নি — আবার লেখো',
          'The two passwords do not match — try again',
        ),
      );
      return;
    }
    if (_username.text.trim().length < 3 ||
        _username.text.trim().contains(RegExp(r'\s'))) {
      _fail(
        tr(
          'Username কমপক্ষে ৩ অক্ষরের, space ছাড়া দাও',
          'Username: at least 3 characters, no spaces',
        ),
      );
      return;
    }
    final String? policy = passwordPolicyError(_password.text);
    if (policy != null) {
      _fail(policy);
      return;
    }
    setState(() {
      _busy = true;
      _hint = null;
    });
    try {
      await AuthController.instance.completeProfileSetup(
        username: _username.text,
        password: _password.text,
      );
      if (mounted) setState(() => _success = true);
    } catch (e) {
      if (mounted) _showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _advance() {
    if (_busy || _success) return;
    if (_uiStep == 0) {
      if (_username.text.trim().length < 3 ||
          _username.text.trim().contains(RegExp(r'\s'))) {
        _fail(
          tr(
            'Username কমপক্ষে ৩ অক্ষরের, space ছাড়া দাও',
            'Username: at least 3 characters, no spaces',
          ),
        );
        return;
      }
      setState(() {
        _uiStep = 1;
        _forward = true;
        _hint = null;
      });
      _passwordFocus.requestFocus();
    } else if (_uiStep == 1) {
      final String? policy = passwordPolicyError(_password.text);
      if (policy != null) {
        _fail(policy);
        return;
      }
      setState(() {
        _uiStep = 2;
        _forward = true;
        _hint = null;
      });
      _password2Focus.requestFocus();
    } else {
      _finish();
    }
  }

  Widget _currentField() {
    if (_uiStep == 0) {
      return _NeuField(
        controller: _username,
        label: 'Username',
        hint: tr('একটা username বেছে নাও', 'Choose a username'),
        icon: Icons.person_outline,
        autofillHints: const <String>[AutofillHints.username],
        enabled: !_busy,
        onSubmitted: (_) => _advance(),
      );
    }
    if (_uiStep == 1) {
      return _NeuField(
        controller: _password,
        focusNode: _passwordFocus,
        label: tr('নতুন Password', 'New password'),
        hint: tr('নতুন Password দাও', 'Set a new password'),
        icon: Icons.lock_outline,
        obscure: true,
        showPassword: _showPassword,
        onTogglePassword: () => setState(() => _showPassword = !_showPassword),
        autofillHints: const <String>[AutofillHints.newPassword],
        enabled: !_busy,
        onSubmitted: (_) => _advance(),
      );
    }
    return _NeuField(
      controller: _password2,
      focusNode: _password2Focus,
      label: tr('আবার নতুন Password', 'Confirm new password'),
      hint: tr('আবার Password দাও', 'Repeat the password'),
      icon: Icons.lock_outline,
      obscure: true,
      showPassword: _showPassword,
      onTogglePassword: () => setState(() => _showPassword = !_showPassword),
      autofillHints: const <String>[AutofillHints.newPassword],
      enabled: !_busy,
      onSubmitted: (_) => _advance(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String email = AuthController.instance.profile?.email ?? '';
    return _AuthShell(
      heading: _success
          ? tr('হয়ে গেছে!', 'Done!')
          : tr('আর এক ধাপ বাকি', 'One more step'),
      subtitle: _success
          ? tr('স্বাগতম Examelia-তে', 'Welcome to Examelia')
          : tr(
              '$email দিয়ে প্রথমবার এসেছো। username আর একটা password '
                  'set করলেই অ্যাকাউন্ট তৈরি — পরে Google দিয়েও ঢুকতে পারবে, '
                  'email+password দিয়েও।',
              'This is your first time with $email. Set a '
                  'username and a password to create your account — later '
                  'you can sign in with Google or email+password.',
            ),
      ringFraction: (_busy || _success) ? 1 : (_uiStep + 1) / 4,
      success: _success,
      toggle: _ModeToggle(
        selected: null,
        onChanged: null,
        showBack: !_busy && !_success && _uiStep > 0,
        onBack: () => setState(() {
          _uiStep--;
          _forward = false;
          _hint = null;
        }),
      ),
      footer: _success
          ? null
          : _textLink(
              tr('বাতিল / Sign out', 'Cancel / Sign out'),
              _busy ? null : () => AuthController.instance.signOut(),
            ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _Shake(
            trigger: _shake,
            child: _stepSlide('p-$_uiStep', _forward, _currentField()),
          ),
          _hintText(_hint),
          _Dots(count: 3, index: _uiStep),
          const SizedBox(height: 20),
          // Submit চললে spinner + লেখা স্পষ্ট দেখাবে, button
          // বন্ধ থাকবে — নীরব আটকে থাকা screen নয় (akter,
          // ২০২৬-১২-২৩)।
          _ArrowButton(busy: _busy, onPressed: _advance),
          if (_busy) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              tr('অ্যাকাউন্ট তৈরি হচ্ছে…', 'Creating your account…'),
              style: _bn(13, FontWeight.w600, _neuMuted),
            ),
          ],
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
  late final TextEditingController _name = TextEditingController(
    text: AuthController.instance.profile?.name ?? '',
  );
  late final TextEditingController _username = TextEditingController(
    text: AuthController.instance.profile?.username ?? '',
  );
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
      appBar: AppBar(
        title: Text(tr('আমার Profile', 'My Profile')),
        actions: <Widget>[fontSizeTopButton()],
      ),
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
            child: Text(
              auth.profile?.email ?? '',
              style: TextStyle(color: kMuted),
            ),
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
                helperText: tr(
                  'Username বদলাতে বর্তমান password দিতে হবে',
                  'Enter your current password to change your username',
                ),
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
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            tr(
                              'Username বদলাতে বর্তমান password দাও',
                              'Enter your current password to change your username',
                            ),
                          ),
                        ),
                      );
                      return;
                    }
                    setState(() => _busy = true);
                    try {
                      await auth.updateProfile(
                        _name.text,
                        _username.text,
                        currentPassword: _currentPassword.text,
                      );
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              tr('Profile সেভ হয়েছে ✓', 'Profile saved ✓'),
                            ),
                          ),
                        );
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
    final int wrong = s.reactions.values
        .where((String v) => v == 'wrong')
        .length;
    final int doubt = s.reactions.values
        .where((String v) => v == 'doubt')
        .length;
    Widget tile(String label, int value, IconData icon) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: <Widget>[
              Icon(icon, color: kPrimary, size: 28),
              const SizedBox(height: 6),
              Text(
                '$value',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(label, style: TextStyle(color: kMuted, fontSize: 12.5)),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('প্র্যাকটিসের অগ্রগতি', 'Practice progress')),
        actions: <Widget>[fontSizeTopButton()],
      ),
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
              tile(
                tr('সেভ করা সেট', 'Saved sets'),
                s.sets.length,
                Icons.folder_special,
              ),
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
              subtitle: Text(
                AuthController.instance.lastSyncMessage ??
                    tr(
                      'সেট আর অগ্রগতি তোমার অ্যাকাউন্টে সেভ থাকে',
                      'Sets and progress stay saved in your account',
                    ),
              ),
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
      appBar: AppBar(
        title: const Text('Offline download'),
        actions: <Widget>[fontSizeTopButton()],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Card(
            child: ListTile(
              leading: Icon(Icons.cloud_download, color: kPrimary),
              title: Text(
                tr('সব নতুন প্রশ্ন sync করো', 'Sync all new questions'),
              ),
              subtitle: Text(
                tr(
                  'Supabase থেকে আসা প্রশ্ন এখন ${numStr(Store.instance.remoteCount)}টি cache-এ আছে',
                  '${numStr(Store.instance.remoteCount)} Supabase questions are cached now',
                ),
              ),
              trailing: AuthController.instance.syncing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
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
            tr(
              'প্রশ্ন সাধারণত database থেকে পেজ ধরে (একবারে ২৫টা) আসে — পুরো বিষয় download লাগে না। Offline-এর জন্য যেকোনো অধ্যায়ের প্রশ্নের তালিকার ওপরে “অধ্যায় download” চাপলেই শুধু ওই অধ্যায়টা percentসহ নেমে offline-এ থাকবে।',
              'Questions normally load from the database 25 per page — no whole-subject download. For offline, tap “Download chapter” at the top of any chapter question list.',
            ),
            style: TextStyle(color: kMuted, fontSize: 12.5, height: 1.5),
          ),
          const SizedBox(height: 14),
          Text(
            tr(
              'Download করা অধ্যায় (${numStr(chapters.length)}টা)',
              'Downloaded chapters (${chapters.length})',
            ),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          if (chapters.isEmpty)
            Text(
              tr(
                'এখনো কোনো অধ্যায় download করা হয়নি।',
                'No chapter downloaded yet.',
              ),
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
            setD(
              () => error = tr(
                'Save করতে বর্তমান password-টা লেখো',
                'Enter your current password to save it',
              ),
            );
            return;
          }
          setD(() {
            busy = true;
            error = null;
          });
          try {
            await auth.signOutWithChoice(
              savePassword: save,
              password: password.text,
            );
            if (c.mounted) Navigator.of(c).pop();
          } catch (e) {
            setD(() {
              busy = false;
              error = e.toString().contains('wrong-current-password')
                  ? tr(
                      'Password ভুল — আবার লেখো, logout হয়নি',
                      'Wrong password — try again, not logged out',
                    )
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
                        'Your account stays on this phone. Next time, tap your account to sign in with Google.',
                      )
                    : tr(
                        'Password save করে রাখলে পরের বার account-এ tap করলেই ঢুকতে পারবে। Save না করলেও account থেকে যাবে — পরের বার শুধু password দিলেই হবে, email আবার লিখতে হবে না।',
                        'Save your password and next time one tap on your account signs you in. Without saving, your account still stays — next time just enter your password, no need to type your email again.',
                      ),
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
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      google
                          ? 'Logout'
                          : tr('Save করে Logout', 'Save and log out'),
                    ),
            ),
          ],
        );
      },
    ),
  );
  password.dispose();
}

/// About পরিচিতি (akter, 2026-12-25): hamburger About tap-এ
/// Settings-এ না গিয়ে ছোট রঙিন popup card — app পরিচিতি,
/// developer mail, version/marker।
Future<void> showAboutIntroDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (BuildContext c) => Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            color: kPrimary,
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(Icons.school_rounded, color: kOnPrimary, size: 34),
                const SizedBox(height: 8),
                Text(
                  'Examelia',
                  style: TextStyle(
                    color: kOnPrimary,
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  tr(
                    'প্রশ্ন বানানোর সহজ সঙ্গী',
                    'Your question-making companion',
                  ),
                  style: TextStyle(
                    color: kOnPrimary.withValues(alpha: 0.88),
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  tr(
                    'Examelia শিক্ষকদের জন্য প্রশ্ন বানানোর app — Class 1 থেকে Admission পর্যন্ত MCQ, সৃজনশীল ও সংক্ষিপ্ত প্রশ্ন, সূত্র, OMR sheet আর পরীক্ষা এক জায়গায়।',
                    'Examelia is a question-making app for tutors — MCQ, creative and short questions, formulas, OMR sheets and exams from Class 1 to Admission, all in one place.',
                  ),
                  style: const TextStyle(fontSize: 14, height: 1.45),
                ),
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    Icon(Icons.mail_outline, size: 18, color: kPrimary),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'rajonayed@gmail.com',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: <Widget>[
                    Icon(Icons.info_outline, size: 18, color: kPrimary),
                    const SizedBox(width: 8),
                    const Text(kBuildMarker),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            child: Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton(
                onPressed: () => Navigator.of(c).pop(),
                child: Text(tr('বন্ধ করো', 'Close')),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Drawer-এর ভিতরের অংশ (main.dart থেকে ব্যবহার হয়)।
Widget buildAppDrawer(
  BuildContext context,
  VoidCallback openAuthor, [
  VoidCallback? checkUpdate,
]) {
  final AuthController auth = AuthController.instance;
  auth.ensureAuthorRoleRefresh();
  // gd: guest/logout-এ drawer-এ আগের user identity/menu নয়।
  final bool guestDrawer = !auth.signedIn;
  final UserProfile? p = guestDrawer ? null : auth.profile;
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
                  backgroundColor: kAmberFill,
                  child: Icon(Icons.person, color: kOnAmber, size: 28),
                ),
                const SizedBox(height: 10),
                Text(
                  guestDrawer
                      ? tr('অতিথি (Guest)', 'Guest')
                      : (p?.name.isNotEmpty ?? false)
                      ? p!.name
                      : 'Examelia User',
                  style: TextStyle(
                    color: kOnPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  p?.email ?? '',
                  style: TextStyle(
                    color: kOnPrimary.withValues(alpha: 0.85),
                    fontSize: 12.5,
                  ),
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
              title: Text(
                tr('পরিচালনা', 'Management'),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Text(
                tr(
                  'JSON import · File storage · Dashboard',
                  'JSON import · File storage · Dashboard',
                ),
              ),
              onTap: () {
                Navigator.of(context).pop();
                openAuthor();
              },
            ),
          if (!guestDrawer)
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: Text(tr('আমার Profile', 'My Profile')),
              onTap: () => go(const ProfileScreen()),
            ),
          if (!guestDrawer)
            ListTile(
              leading: const Icon(Icons.folder_special_outlined),
              title: Text(tr('আমার সেভ করা সেট', 'My saved sets')),
              onTap: () {
                Navigator.of(context).pop();
                exameliaTab.value = kSavedTab;
              },
            ),
          if (!guestDrawer)
            ListTile(
              leading: const Icon(Icons.trending_up),
              title: Text(tr('প্র্যাকটিসের অগ্রগতি', 'Practice progress')),
              onTap: () => go(const ProgressScreen()),
            ),
          const Divider(),
          // gu (akter): Offline/Privacy/Terms/Delete hamburger-এ
          // নয় — Settings-এ category অনুযায়ী।
          if (!guestDrawer)
            ListTile(
              leading: const Icon(Icons.sync),
              title: Text(
                auth.syncing
                    ? tr('Sync হচ্ছে…', 'Syncing…')
                    : tr('এখনই Sync করো', 'Sync now'),
              ),
              subtitle: auth.lastSyncMessage == null
                  ? null
                  : Text(
                      auth.lastSyncMessage!,
                      style: const TextStyle(fontSize: 11.5),
                    ),
              onTap: () => auth.syncAll(),
            ),
          // কোন build চলছে চোখে দেখা যাবে — web-এ পুরনো build
          // আটকে আছে কিনা বোঝার জন্য (akter, ২০২৬-১২-২১)।
          // Check for update (akter, 2026-12-25): automatic
          // popup না এলে hamburger থেকে জোর করে check।
          ListTile(
            leading: const Icon(Icons.system_update_rounded),
            title: Text(tr('আপডেট check করো', 'Check for update')),
            subtitle: Text(
              tr(
                'নতুন version আছে কিনা দেখো',
                'See if a new version is available',
              ),
            ),
            onTap: () {
              Navigator.of(context).pop();
              checkUpdate?.call();
            },
          ),
          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text(
              'Build ${const int.fromEnvironment('EXAMELIA_BUILD')} · $kBuildMarker',
            ),
            subtitle: Text('Examelia'),
          ),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('About'),
            subtitle: const Text('Developer · rajonayed@gmail.com'),
            onTap: () {
              Navigator.of(context).pop();
              showAboutIntroDialog(context);
            },
          ),
          if (guestDrawer)
            ListTile(
              leading: const Icon(Icons.login),
              title: Text(tr('লগইন / signup', 'Log in / sign up')),
              onTap: () {
                Navigator.of(context).pop();
                guestMode.value = false;
              },
            ),
          if (!guestDrawer)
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
