// fo (akter, 2026-12-31): Home notice জায়গা + প্রথম screen-এ
// cartoon feature কার্ড। ছবি স্থির, এক সময়ে শুধু সামনের
// কার্ডটাই build হয়; Home tab ছাড়লে / app background-এ গেলে
// ঘোরা বন্ধ — Home slow হবে না।
import 'dart:async';

import 'package:flutter/material.dart';

import 'i18n.dart';

/// Shell-এর বর্তমান tab (main.dart বসায়)। Home = 0।
final ValueNotifier<int> shellTab = ValueNotifier<int>(0);

class FeatureCard {
  const FeatureCard({
    required this.keyName,
    required this.image,
    required this.tagBn,
    required this.tagEn,
    required this.titleBn,
    required this.titleEn,
    required this.subBn,
    required this.subEn,
    required this.ctaBn,
    required this.ctaEn,
    required this.colors,
  });
  final String keyName;
  final String image;
  final String tagBn, tagEn, titleBn, titleEn, subBn, subEn, ctaBn, ctaEn;
  final List<Color> colors;
}

const FeatureCard kCardTranslate = FeatureCard(
  keyName: 'translate',
  image: 'assets/cartoon/translate.webp',
  tagBn: 'নতুন',
  tagEn: 'NEW',
  titleBn: 'English Version via Translate',
  titleEn: 'English Version via Translate',
  subBn: 'Settings থেকে চালু করলেই বাংলা প্রশ্ন এক চাপে English',
  subEn: 'Turn it on in Settings — Bangla questions in English, one tap',
  ctaBn: 'Settings-এ যাও',
  ctaEn: 'Go to Settings',
  colors: <Color>[Color(0xFF6D28D9), Color(0xFF9333EA)],
);
const FeatureCard kCardAuto = FeatureCard(
  keyName: 'auto',
  image: 'assets/cartoon/auto.webp',
  tagBn: 'সবচেয়ে কাজের',
  tagEn: 'MOST USEFUL',
  titleBn: 'কয়েক সেকেন্ডেই অটো প্রশ্ন তৈরি করুন যেকোনো ক্লাসের জন্য',
  titleEn: 'Make auto questions in seconds, for any class',
  subBn: 'Class 1–8 · SSC · HSC · Admission',
  subEn: 'Class 1–8 · SSC · HSC · Admission',
  ctaBn: 'প্রশ্ন বানাও',
  ctaEn: 'Make questions',
  colors: <Color>[Color(0xFF9A3412), Color(0xFFF59E0B)],
);
const FeatureCard kCardBoard = FeatureCard(
  keyName: 'board',
  image: 'assets/cartoon/board.webp',
  tagBn: 'বোর্ড প্রশ্ন',
  tagEn: 'BOARD',
  titleBn: 'সব বোর্ডের আসল প্রশ্ন, সাল ধরে সাজানো',
  titleEn: 'Real board questions, arranged by year',
  subBn: 'SSC · HSC সব বোর্ড',
  subEn: 'SSC · HSC, every board',
  ctaBn: 'বোর্ড প্রশ্ন দেখো',
  ctaEn: 'See board questions',
  colors: <Color>[Color(0xFF7C2D12), Color(0xFFD97706)],
);
const FeatureCard kCardFormula = FeatureCard(
  keyName: 'formula',
  image: 'assets/cartoon/formula.webp',
  tagBn: 'সূত্র',
  tagEn: 'FORMULAS',
  titleBn: 'অধ্যায় ধরে সব সূত্র এক জায়গায়',
  titleEn: 'Every formula, chapter by chapter',
  subBn: 'গণিত · পদার্থ · রসায়ন আরও',
  subEn: 'Math · Physics · Chemistry and more',
  ctaBn: 'সূত্র দেখো',
  ctaEn: 'See formulas',
  colors: <Color>[Color(0xFF134E4A), Color(0xFF14B8A6)],
);
const FeatureCard kCardLive = FeatureCard(
  keyName: 'live',
  image: 'assets/cartoon/live.webp',
  tagBn: 'LIVE',
  tagEn: 'LIVE',
  titleBn: 'বন্ধুদের সঙ্গে Live Exam',
  titleEn: 'Live Exam with friends',
  subBn: 'Code দিলেই সবাই একসঙ্গে পরীক্ষা',
  subEn: 'One code, everyone sits together',
  ctaBn: 'Live Exam',
  ctaEn: 'Live Exam',
  colors: <Color>[Color(0xFF7F1D1D), Color(0xFFDC2626)],
);
const FeatureCard kCardOmr = FeatureCard(
  keyName: 'omr',
  image: 'assets/cartoon/omr.webp',
  tagBn: 'OMR',
  tagEn: 'OMR',
  titleBn: 'OMR শিট বানাও এক চাপে',
  titleEn: 'OMR sheet in one tap',
  subBn: 'ছাপিয়ে সরাসরি পরীক্ষা নাও',
  subEn: 'Print it and take the exam',
  ctaBn: 'OMR বানাও',
  ctaEn: 'Make OMR',
  colors: <Color>[Color(0xFF1E3A8A), Color(0xFF3B82F6)],
);

/// Home-এর কার্ড (ছোট আকারে মানানসই — লেখা কম, বড়)।
const List<FeatureCard> kHomeFeatureCards = <FeatureCard>[
  kCardTranslate,
  kCardAuto,
  kCardLive,
  kCardFormula,
  kCardOmr,
];

/// প্রথম screen-এর কার্ড — প্রশ্ন বানানো সবার আগে।
const List<FeatureCard> kFirstScreenCards = <FeatureCard>[
  kCardAuto,
  kCardBoard,
  kCardFormula,
  kCardLive,
];

class FeatureCardCarousel extends StatefulWidget {
  const FeatureCardCarousel({
    super.key,
    required this.cards,
    this.compact = false,
    this.fill = false,
    this.onTapCard,
    this.homeTabOnly = false,
  });
  final List<FeatureCard> cards;

  /// Home-এর ছোট আকার।
  final bool compact;

  /// fq: প্রথম screen — বাকি পুরো জায়গা জুড়ে বড় কার্ড।
  final bool fill;
  final void Function(FeatureCard card)? onTapCard;

  /// Home tab-এ থাকলেই ঘুরবে।
  final bool homeTabOnly;

  @override
  State<FeatureCardCarousel> createState() => _FeatureCardCarouselState();
}

class _FeatureCardCarouselState extends State<FeatureCardCarousel>
    with WidgetsBindingObserver {
  int _index = 0;
  Timer? _timer;
  bool _appResumed = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted || !_appResumed) return;
      if (widget.homeTabOnly && shellTab.value != 0) return;
      final ModalRoute<dynamic>? route = ModalRoute.of(context);
      if (route != null && !route.isCurrent) return;
      setState(() => _index = (_index + 1) % widget.cards.length);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appResumed = state == AppLifecycleState.resumed;
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _go(int delta) {
    setState(() {
      _index = (_index + delta) % widget.cards.length;
      if (_index < 0) _index += widget.cards.length;
    });
  }

  Widget _card(FeatureCard c) {
    final bool compact = widget.compact;
    final Widget image = Image.asset(
      c.image,
      fit: BoxFit.cover,
      // ছোট মাপে decode — বড় ছবি memory-তে নয়।
      cacheWidth: compact ? 320 : 640,
      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
    );
    final Widget text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.25),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(tr(c.tagBn, c.tagEn),
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w900)),
        ),
        SizedBox(height: compact ? 5 : 8),
        Text(tr(c.titleBn, c.titleEn),
            maxLines: compact ? 2 : 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                color: Colors.white,
                fontSize: compact ? 16.5 : (widget.fill ? 26 : 22),
                height: 1.25,
                fontWeight: FontWeight.w900)),
        SizedBox(height: compact ? 3 : 5),
        Text(tr(c.subBn, c.subEn),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                color: Colors.white.withValues(alpha: 0.95),
                fontSize: compact ? 12.5 : 13.5,
                height: 1.35,
                fontWeight: FontWeight.w600)),
        if (widget.onTapCard != null) ...<Widget>[
          SizedBox(height: compact ? 6 : 10),
          Container(
            padding: EdgeInsets.symmetric(
                horizontal: compact ? 12 : 16, vertical: compact ? 5 : 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(tr(c.ctaBn, c.ctaEn),
                style: TextStyle(
                    color: c.colors.first,
                    fontSize: compact ? 12.5 : 13.5,
                    fontWeight: FontWeight.w900)),
          ),
        ],
      ],
    );
    return Container(
      key: ValueKey<String>(c.keyName),
      height: compact ? 132 : (widget.fill ? double.infinity : 318),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: c.colors,
        ),
        borderRadius: BorderRadius.circular(compact ? 20 : 26),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: c.colors.last.withValues(alpha: 0.35),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: compact
          ? Row(
              children: <Widget>[
                SizedBox(
                  width: 118,
                  height: double.infinity,
                  child: image,
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    child: text,
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(child: image),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                  child: text,
                ),
              ],
            ),
    );
  }

  Widget _gesture(FeatureCard c) {
    return GestureDetector(
      onTap: widget.onTapCard == null ? null : () => widget.onTapCard!(c),
      onHorizontalDragEnd: (DragEndDetails d) {
        final double v = d.primaryVelocity ?? 0;
        if (v < -60) _go(1);
        if (v > 60) _go(-1);
      },
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 450),
        switchInCurve: Curves.easeOut,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (Widget child, Animation<double> anim) =>
            FadeTransition(opacity: anim, child: child),
        child: _card(c),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final FeatureCard c = widget.cards[_index];
    return Column(
      mainAxisSize: widget.fill ? MainAxisSize.max : MainAxisSize.min,
      children: <Widget>[
        if (widget.fill) Expanded(child: _gesture(c)) else _gesture(c),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            for (int i = 0; i < widget.cards.length; i++)
              GestureDetector(
                onTap: () => setState(() => _index = i),
                child: Container(
                  width: i == _index ? 22 : 7,
                  height: 7,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: i == _index
                        ? c.colors.last
                        : Colors.grey.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
