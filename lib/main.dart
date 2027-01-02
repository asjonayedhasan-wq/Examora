// Examelia — question set maker & practice app.
// সবার login লাগে (Supabase); প্রথম login-এর পর cache করা প্রশ্ন offline চলবে।

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';

import 'auth_screens.dart';
import 'feature_cards.dart';
import 'guest.dart';
import 'secure_screen.dart';
import 'i18n.dart';
import 'notification_service.dart';
import 'push_service.dart';
import 'auth_service.dart';
import 'author_screens.dart';
import 'periodic_table.dart';
import 'screens.dart';
import 'speed_meter.dart';
import 'store.dart';
import 'theme.dart';
import 'web_update_stub.dart'
    if (dart.library.js_interop) 'web_update_web.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SpeedMeter.instance.start();
  // Crash screen দুই ভাষাতেই: settings load হওয়ার আগেই
  // crash হলে tr() default বাংলায় আটকে থাকত, English
  // user বুঝত না।
  ErrorWidget.builder = (FlutterErrorDetails details) {
    // ff L6: error-এর ধরন speed report-এ (লেখা/secret নয়)।
    SpeedMeter.instance.recordError('${details.exception.runtimeType}');
    return const Material(
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'একটু সমস্যা হয়েছে, app আবার খোলো।\n'
              'Something went wrong. Please reopen the app.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
  };
  // আগে login করা থাকলে প্রথম frame-এই Home: cached login flag
  // screen আঁকার আগেই পড়া হয়, তাই long loading বা login
  // interface-এর ঝলক (flash) আসবে না (akter, ২০২৬-১২-২১)।
  // এটা শুধু local prefs পড়া, network নয় — দ্রুত শেষ হয়;
  // কোনো কারণে আটকালে timeout-এ screen তবু আসবে।
  // দুটো local পড়া পাশাপাশি — পরপর অপেক্ষায় startup
  // দ্বিগুণ দেরি হতো (perf audit, ২০২৬-১২-২৪)।
  // Startup cap: local পড়া যাই আটকাক, প্রথম frame
  // ৪ সেকেন্ডের বেশি আটকে থাকবে না (ভেতরের পড়া
  // background-এ চলতে থাকে, শেষ হলে UI নিজে বদলায়)।
  await Future.wait<void>(<Future<void>>[
    () async {
      try {
        // Settings-এ ছোট timeout নয়: update-এর পর / অনেকক্ষণ
        // পরে secure storage পড়তে ১.২s-এর বেশি লাগলেই আগের
        // timeout-এ default বাংলা/White দিয়ে প্রথম frame আঁকা
        // হতো, কয়েক সেকেন্ড পরে saved English/theme-এ বদলে
        // যেত — এটাই language flash (akter, ২০২৬-১২-২৮)।
        // এখন saved settings পড়া শেষ না হলে runApp নয়
        // (ততক্ষণ native splash), তাই প্রথম frame-ই saved
        // language/theme/font। ১০s শুধু hang-এর safety।
        await Store.instance
            .loadSettingsFast()
            .timeout(const Duration(seconds: 10));
      } catch (_) {}
    }(),
    () async {
      try {
        await AuthController.instance
            .loadCachedSignedInFast()
            .timeout(const Duration(milliseconds: 1200));
      } catch (_) {}
    }(),
    // সেভ করা সেটও প্রথম frame-এর আগেই ফোনের storage থেকে:
    // Saved tab/Home count internet বা বড় cache load-এর
    // জন্য অপেক্ষা করবে না (akter, ২০২৬-১২-২৬)। শুধু ছোট
    // local পড়া, পাশাপাশি চলে বলে startup দেরি হয় না।
    () async {
      try {
        await Store.instance
            .loadSetsFast()
            .timeout(const Duration(milliseconds: 1200));
      } catch (_) {}
    }(),
    // eo web check: web-এ ৪s blank সাদা পর্দা — local পড়া
    // ১.৫s-এ না এলে loading/Home frame-ই আসবে, blank নয়।
  // ff M1: blank/splash সর্বোচ্চ ২.৫s (আগে ৪s); settings
  // তার মধ্যে এলে প্রথম frame-ই saved, না এলে পরে বদলায়।
  ]).timeout(Duration(milliseconds: kIsWeb ? 1500 : 2500),
      onTimeout: () => <void>[]);
  if (kIsWeb) {
    // Browser pinch zoom বন্ধ, app-এর centre-anchored pinch
    // zoom চালু (WebZoomCentre) — zoom হবে, pan drift নয়।
    lockBrowserPinchZoom();
    // পুরনো workflow-এর viewport-unlock observer 15s
    // ধরে meta ফিরিয়ে দিত; .github/web file upload-এ
    // বাদ পড়লেও app নিজেই বারবার lock করে (build 171:
    // zoom তবু drift করত)। Observer শেষের পরেও একবার।
    for (final int sec in <int>[1, 3, 6, 10, 14, 16, 20, 30]) {
      Timer(Duration(seconds: sec), lockBrowserPinchZoom);
    }
  }
  runApp(const ExameliaApp());
  unawaited(_boot());
  // Download queue: মাঝপথে থামা download নিজে resume
  // (akter, ২০২৬-১২-২৫) — startup আটকায় না, background-এ।
  unawaited(AuthController.instance.ensureDownloadEngine());
}

Future<void> _boot() async {
  // Cache আর session পাশাপাশি: Home/বই local data থেকে সঙ্গে
  // সঙ্গে, প্রশ্ন background-এ sync হয় — network-এর অপেক্ষা নয়।
  // পুরো cached তথ্য (role/async store) background-এ; session
  // init তার জন্য অপেক্ষা করবে না — দুটো পাশাপাশি চলবে।
  unawaited(() async {
    try {
      await AuthController.instance
          .loadCachedSignedIn()
          .timeout(const Duration(seconds: 5));
    } catch (_) {}
  }());
  unawaited(() async {
    try {
      await Store.instance.load().timeout(const Duration(seconds: 20));
    } catch (_) {}
  }());
  try {
    await AuthController.instance.init();
  } catch (_) {
    // ff: সঙ্গে সঙ্গে দ্বিতীয় init নয়, ছোট backoff।
    await Future<void>.delayed(const Duration(seconds: 2));
    try {
      await AuthController.instance.init();
    } catch (_) {
      AuthController.instance.markBootFailed();
    }
  }
}

final GlobalKey<NavigatorState> exameliaNavKey = GlobalKey<NavigatorState>();
/// gj (akter): Examelia link router — WhatsApp/Messenger-এর
/// মতো https://examelia.web.app/<path> link click-এ app
/// থাকলে সরাসরি app-এ (Android App Links), না থাকলে
/// web-এ একই screen খুলবে। ভবিষ্যতের সব in-app content
/// link এই একই পথে আসবে: নতুন content-এর জন্য শুধু
/// নিচের switch-এ একটা case আর workflow manifest-এ
/// pathPrefix যোগ করলেই হবে।
/// এখন: /live/<code> (Live Exam), ?live=<code> পুরনো আকার।
Widget? exameliaLinkRoute(Uri uri) {
  final List<String> seg =
      uri.pathSegments.where((String e) => e.isNotEmpty).toList();
  String? liveCode;
  if (seg.length >= 2 && seg[0] == 'live') liveCode = seg[1];
  liveCode ??= uri.queryParameters['live'];
  if (liveCode != null && liveCode.trim().isNotEmpty) {
    return LiveExamTakeScreen(code: liveCode.trim().toLowerCase());
  }
  return null;
}

bool _isExameliaLink(Uri uri) =>
    uri.host == 'examelia.web.app' ||
    uri.scheme == 'examelia' ||
    uri.queryParameters.containsKey('live');


/// es contrast (akter: Ocean-এ লেখা পড়া যায় না, Settings-সহ):
/// আগে ColorScheme.fromSeed ছিল — subtitle/hint/disabled/nav/
/// dialog/menu/chip-এর রঙ seed থেকে আসত, palette-এর সঙ্গে
/// মেলানো নয়। এখন সব component রঙ palette token থেকে,
/// প্রতিটা জোড়া contrast মেপে বসানো (normal লেখা >=4.5:1,
/// বড় লেখা/icon >=3:1, disabled muted 0.75 alpha)।
/// White bg আগের মতোই খাঁটি সাদা; login screen-এর নিজের
/// রঙে হাত দেওয়া হয়নি।
ThemeData _exameliaTheme(AppPalette pal) {
  final bool dark = pal.brightness == Brightness.dark;
  final Color onPrimary = dark ? const Color(0xFF06231E) : Colors.white;
  final Color bad = dark ? const Color(0xFFF3B7B0) : const Color(0xFF8F3B32);
  final Color badBg = dark ? const Color(0xFF3A2428) : const Color(0xFFFBE9E7);
  final Color onBad = dark ? const Color(0xFF3A1410) : Colors.white;
  final Color disabled =
      pal.muted.withValues(alpha: dark ? 0.75 : 0.95); // ff M7
  final ColorScheme scheme = ColorScheme(
    brightness: pal.brightness,
    primary: pal.primary,
    onPrimary: onPrimary,
    primaryContainer: pal.soft,
    onPrimaryContainer: pal.ink,
    secondary: pal.amber,
    onSecondary: dark ? pal.onAmber : Colors.white,
    secondaryContainer: pal.amberSoft,
    onSecondaryContainer: pal.ink,
    tertiary: pal.primary2,
    onTertiary: onPrimary,
    tertiaryContainer: pal.soft,
    onTertiaryContainer: pal.ink,
    error: bad,
    onError: onBad,
    errorContainer: badBg,
    onErrorContainer: bad,
    surface: pal.surface,
    onSurface: pal.ink,
    onSurfaceVariant: pal.muted,
    surfaceDim: pal.bg,
    surfaceBright: pal.surface,
    surfaceContainerLowest: pal.bg,
    surfaceContainerLow: pal.soft,
    surfaceContainer: pal.surface,
    surfaceContainerHigh: pal.surface,
    surfaceContainerHighest: pal.soft,
    outline: pal.muted,
    outlineVariant: pal.border,
    inverseSurface: pal.ink,
    onInverseSurface: pal.bg,
    inversePrimary: dark ? const Color(0xFF146B5A) : pal.amberFill,
    shadow: Colors.black,
    scrim: Colors.black,
  );
  WidgetStateProperty<Color> stateColor(Color on, Color off, [Color? dis]) =>
      WidgetStateProperty.resolveWith((Set<WidgetState> states) {
        if (states.contains(WidgetState.disabled)) return dis ?? disabled;
        if (states.contains(WidgetState.selected)) return on;
        return off;
      });
  final ButtonStyle filledStyle = FilledButton.styleFrom(
    backgroundColor: pal.primary,
    foregroundColor: onPrimary,
    disabledBackgroundColor: pal.soft,
    disabledForegroundColor: disabled,
    minimumSize: const Size.fromHeight(50),
    textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
  );
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'LiberationSerif',
    fontFamilyFallback: const <String>['SolaimanLipi', 'HindSiliguri', 'serif'],
    brightness: pal.brightness,
    scaffoldBackgroundColor: pal.bg,
    colorScheme: scheme,
    textTheme: const TextTheme().apply(
      bodyColor: pal.ink,
      displayColor: pal.ink,
      decorationColor: pal.ink,
    ),
    iconTheme: IconThemeData(color: pal.ink),
    primaryIconTheme: IconThemeData(color: onPrimary),
    disabledColor: disabled,
    hintColor: pal.muted,
    dividerColor: pal.border,
    focusColor: pal.primary.withValues(alpha: 0.12),
    hoverColor: pal.primary.withValues(alpha: 0.08),
    splashColor: pal.primary.withValues(alpha: 0.12),
    highlightColor: pal.primary.withValues(alpha: 0.12),
    shadowColor: Colors.black.withValues(alpha: 0.25),
    appBarTheme: AppBarTheme(
      backgroundColor: pal.appBar,
      foregroundColor: pal.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      iconTheme: IconThemeData(color: pal.ink),
      actionsIconTheme: IconThemeData(color: pal.ink),
      titleTextStyle: TextStyle(
        color: pal.ink,
        fontSize: 18,
        fontWeight: FontWeight.w800,
      ),
    ),
    cardTheme: CardThemeData(
      color: pal.surface,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: pal.border),
      ),
    ),
    listTileTheme: ListTileThemeData(
      textColor: pal.ink,
      iconColor: pal.primary,
      selectedColor: pal.primary,
      selectedTileColor: pal.soft,
      titleTextStyle: TextStyle(color: pal.ink),
      subtitleTextStyle: TextStyle(color: pal.muted),
      leadingAndTrailingTextStyle: TextStyle(color: pal.muted),
    ),
    dividerTheme: DividerThemeData(color: pal.border, thickness: 1, space: 1),
    elevatedButtonTheme: ElevatedButtonThemeData(style: filledStyle),
    filledButtonTheme: FilledButtonThemeData(style: filledStyle),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: pal.primary,
        disabledForegroundColor: disabled,
        textStyle: const TextStyle(fontWeight: FontWeight.w800),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: pal.primary,
        disabledForegroundColor: disabled,
        side: BorderSide(color: pal.border),
        textStyle: const TextStyle(fontWeight: FontWeight.w800),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: pal.ink,
        disabledForegroundColor: pal.muted.withValues(alpha: 0.6),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: pal.primary,
      foregroundColor: onPrimary,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: stateColor(onPrimary, pal.muted),
      trackColor:
          stateColor(pal.primary, pal.soft, pal.soft.withValues(alpha: 0.6)),
      trackOutlineColor: stateColor(pal.primary, pal.muted),
      trackOutlineWidth: const WidgetStatePropertyAll<double>(1.5),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: stateColor(
          pal.primary, Colors.transparent, pal.soft.withValues(alpha: 0.6)),
      checkColor: WidgetStatePropertyAll<Color>(onPrimary),
      side: BorderSide(color: pal.muted, width: 1.8),
    ),
    radioTheme: RadioThemeData(
      fillColor: stateColor(pal.primary, pal.muted),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: pal.primary,
      inactiveTrackColor: pal.border,
      thumbColor: pal.primary,
      overlayColor: pal.primary.withValues(alpha: 0.12),
      valueIndicatorColor: pal.primary,
      valueIndicatorTextStyle: TextStyle(
          color: onPrimary, fontSize: 13, fontWeight: FontWeight.w800),
      disabledActiveTrackColor: pal.muted.withValues(alpha: 0.6),
      disabledInactiveTrackColor: pal.border.withValues(alpha: 0.5),
      disabledThumbColor: pal.muted,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: pal.surface,
      selectedColor: pal.primary,
      secondarySelectedColor: pal.primary,
      disabledColor: pal.soft,
      labelStyle: TextStyle(color: pal.ink),
      secondaryLabelStyle: TextStyle(color: onPrimary),
      checkmarkColor: onPrimary,
      deleteIconColor: pal.muted,
      iconTheme: IconThemeData(color: pal.primary),
      side: BorderSide(color: pal.border),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      pressElevation: 0,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: stateColor(
            pal.primary, pal.surface, pal.soft.withValues(alpha: 0.6)),
        foregroundColor: stateColor(onPrimary, pal.ink),
        side: WidgetStatePropertyAll<BorderSide>(BorderSide(color: pal.border)),
        textStyle: const WidgetStatePropertyAll<TextStyle>(
            TextStyle(fontWeight: FontWeight.w800)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: pal.surface,
      labelStyle: TextStyle(color: pal.muted),
      floatingLabelStyle: TextStyle(color: pal.primary),
      hintStyle: TextStyle(color: pal.muted),
      helperStyle: TextStyle(color: pal.muted),
      errorStyle: TextStyle(color: bad),
      prefixIconColor: pal.muted,
      suffixIconColor: pal.muted,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: pal.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: pal.border),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: pal.border.withValues(alpha: 0.6)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: pal.amber, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: bad),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: bad, width: 2),
      ),
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      textStyle: TextStyle(color: pal.ink),
      menuStyle: MenuStyle(
        backgroundColor: WidgetStatePropertyAll<Color>(pal.surface),
        surfaceTintColor:
            const WidgetStatePropertyAll<Color>(Colors.transparent),
      ),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll<Color>(pal.surface),
        surfaceTintColor:
            const WidgetStatePropertyAll<Color>(Colors.transparent),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: pal.surface,
      surfaceTintColor: Colors.transparent,
      textStyle: TextStyle(color: pal.ink),
      labelTextStyle:
          WidgetStatePropertyAll<TextStyle>(TextStyle(color: pal.muted)),
      iconColor: pal.ink,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: pal.surface,
      surfaceTintColor: Colors.transparent,
      titleTextStyle:
          TextStyle(color: pal.ink, fontSize: 19, fontWeight: FontWeight.w800),
      contentTextStyle: TextStyle(color: pal.ink, fontSize: 15, height: 1.45),
      iconColor: pal.amber,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: pal.surface,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: pal.surface,
      dragHandleColor: pal.muted,
    ),
    drawerTheme: DrawerThemeData(
      backgroundColor: pal.surface,
      surfaceTintColor: Colors.transparent,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: pal.ink,
      contentTextStyle: TextStyle(color: pal.bg, fontWeight: FontWeight.w700),
      actionTextColor: scheme.inversePrimary,
      disabledActionTextColor: disabled,
      closeIconColor: pal.bg,
      behavior: SnackBarBehavior.floating,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: pal.surface,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      indicatorColor: pal.primary,
      elevation: 0,
      iconTheme: WidgetStateProperty.resolveWith((Set<WidgetState> states) =>
          IconThemeData(
              color: states.contains(WidgetState.selected)
                  ? onPrimary
                  : pal.muted)),
      labelTextStyle: WidgetStateProperty.resolveWith(
          (Set<WidgetState> states) => TextStyle(
                color:
                    states.contains(WidgetState.selected) ? pal.ink : pal.muted,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              )),
    ),
    bottomAppBarTheme: BottomAppBarThemeData(
      color: pal.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: pal.primary,
      unselectedLabelColor: pal.muted,
      indicatorColor: pal.primary,
      dividerColor: pal.border,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: pal.primary,
      linearTrackColor: pal.soft,
      circularTrackColor: pal.soft,
      refreshBackgroundColor: pal.surface,
    ),
    badgeTheme: BadgeThemeData(
      backgroundColor: pal.amberFill,
      textColor: pal.onAmber,
      textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: pal.ink,
        borderRadius: BorderRadius.circular(8),
      ),
      textStyle: TextStyle(color: pal.bg, fontWeight: FontWeight.w700),
    ),
    expansionTileTheme: ExpansionTileThemeData(
      textColor: pal.ink,
      collapsedTextColor: pal.ink,
      iconColor: pal.primary,
      collapsedIconColor: pal.muted,
      backgroundColor: pal.surface,
      collapsedBackgroundColor: Colors.transparent,
    ),
    searchBarTheme: SearchBarThemeData(
      backgroundColor: WidgetStatePropertyAll<Color>(pal.surface),
      surfaceTintColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
      textStyle: WidgetStatePropertyAll<TextStyle>(TextStyle(color: pal.ink)),
      hintStyle: WidgetStatePropertyAll<TextStyle>(TextStyle(color: pal.muted)),
      side: WidgetStatePropertyAll<BorderSide>(BorderSide(color: pal.border)),
    ),
    searchViewTheme: SearchViewThemeData(
      backgroundColor: pal.bg,
      surfaceTintColor: Colors.transparent,
      dividerColor: pal.border,
      headerHintStyle: TextStyle(color: pal.muted),
      headerTextStyle: TextStyle(color: pal.ink),
    ),
    bannerTheme: MaterialBannerThemeData(
      backgroundColor: pal.amberSoft,
      contentTextStyle: TextStyle(color: pal.ink),
      surfaceTintColor: Colors.transparent,
    ),
    dataTableTheme: DataTableThemeData(
      headingTextStyle: TextStyle(color: pal.ink, fontWeight: FontWeight.w900),
      dataTextStyle: TextStyle(color: pal.ink),
      dividerThickness: 1,
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor:
          WidgetStatePropertyAll<Color>(pal.muted.withValues(alpha: 0.6)),
      trackColor:
          WidgetStatePropertyAll<Color>(pal.border.withValues(alpha: 0.4)),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: pal.surface,
      surfaceTintColor: Colors.transparent,
      headerBackgroundColor: pal.primary,
      headerForegroundColor: onPrimary,
      dayForegroundColor: stateColor(onPrimary, pal.ink),
      dayBackgroundColor:
          stateColor(pal.primary, Colors.transparent, Colors.transparent),
      todayForegroundColor: stateColor(onPrimary, pal.primary),
      todayBorder: BorderSide(color: pal.primary),
      yearForegroundColor: stateColor(onPrimary, pal.ink),
      yearBackgroundColor:
          stateColor(pal.primary, Colors.transparent, Colors.transparent),
      rangePickerBackgroundColor: pal.surface,
      rangeSelectionBackgroundColor: pal.soft,
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: pal.surface,
      dialBackgroundColor: pal.soft,
      dialHandColor: pal.primary,
      dialTextColor: pal.ink,
      hourMinuteColor: pal.soft,
      hourMinuteTextColor: pal.ink,
      dayPeriodColor: pal.soft,
      dayPeriodTextColor: pal.ink,
      entryModeIconColor: pal.muted,
      helpTextStyle: TextStyle(color: pal.muted),
    ),
  );
}

class ExameliaApp extends StatefulWidget {
  const ExameliaApp({super.key});

  @override
  State<ExameliaApp> createState() => _ExameliaAppState();
}

class _ExameliaAppState extends State<ExameliaApp> with WidgetsBindingObserver {
  bool _shellMounted = false;
  Uri? _pendingLink;
  String _lastLinkHandled = '';
  // gm: push tap-এর data — login তৈরি না থাকলে ধরে রাখা।
  Map<String, dynamic>? _pendingPush;
  DateTime _lastResumeCheck = DateTime.fromMillisecondsSinceEpoch(0);
  String _lastLanguage = Store.instance.language;

  // ভাষা বদলালে const tab/screen subtree Flutter নিজে rebuild
  // করে না (identical const widget skip হয়) — তাই Home-এর
  // Practice/প্রশ্ন বানানো/ডাউনলোড কার্ড বাংলাতেই আটকে থাকত
  // (akter, ২০২৬-১২-২৪)। ভাষা বদলের মুহূর্তে পুরো element
  // tree-কে একবার rebuild বলা হয়; state/scroll/tab সব থাকে,
  // শুধু লেখাগুলো নতুন ভাষায় আবার আঁকা হয়।
  void _onStoreChanged() {
    final String lang = Store.instance.language;
    if (lang == _lastLanguage) return;
    _lastLanguage = lang;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // ff M2: দৃশ্যমান subtree এখনই, লুকানো tab/offstage
      // পরের frame-গুলোতে chunk-এ — এক frame-এ পুরো tree
      // rebuild-এর jank নয়, আবার লুকানো tab পুরনো ভাষায়
      // আটকেও থাকে না।
      final List<Element> deferred = <Element>[];
      void walk(Element e, {bool defer = false}) {
        if (defer) {
          deferred.add(e);
          return;
        }
        final Widget w = e.widget;
        e.markNeedsBuild();
        if (w is Offstage && w.offstage) {
          e.visitChildElements((Element c) => walk(c, defer: true));
          return;
        }
        if (w is IndexedStack) {
          int idx = 0;
          e.visitChildElements((Element child) {
            walk(child, defer: idx != (w.index ?? 0));
            idx++;
          });
          return;
        }
        e.visitChildElements(walk);
      }

      void drainDeferred() {
        int n = 0;
        while (deferred.isNotEmpty && n < 300) {
          final Element e = deferred.removeAt(0);
          if (!e.mounted) continue;
          e.markNeedsBuild();
          e.visitChildElements((Element c) => deferred.add(c));
          n++;
        }
        if (deferred.isNotEmpty && mounted) {
          WidgetsBinding.instance
              .addPostFrameCallback((_) => drainDeferred());
        }
      }

      (context as Element).visitChildElements(walk);
      if (deferred.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) => drainDeferred());
      }
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Store.instance.addListener(_onStoreChanged);
    AuthController.instance.addListener(_tryOpenPendingLink);
    AuthController.instance.addListener(_onAuthForPush);
    _initDeepLinks();
    // gm: FCM push চালু (app বন্ধ থাকলেও notification)।
    // google-services.json না থাকলে নিজে বন্ধ থাকবে।
    ExameliaNotifications.onSoundChanged =
        () => unawaited(ExameliaPush.instance.registerToken());
    ExameliaPush.instance.onTap = (Map<String, dynamic> data) {
      _pendingPush = data;
      _tryOpenPendingPush();
    };
    unawaited(ExameliaPush.instance.start());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Update check startup/login-এর পথে নয়, একটু পরে।
      unawaited(Future<void>.delayed(
          const Duration(seconds: 6), () => checkExameliaUpdate()));
      // fy (akter): install/update-এর পর notification
      // Allow/Deny popup নিজে আসবে (প্রতি build-এ একবার)।
      if (!kIsWeb) {
        unawaited(Future<void>.delayed(const Duration(seconds: 3),
            () => ExameliaNotifications.instance
                .autoAskOncePerBuild(kExameliaBuild)));
      }
    });
  }

  // gj: link-এর উৎস — web-এ Uri.base, Android-এ native
  // intent (app বন্ধ থাকলে getInitialLink, খোলা থাকলে
  // onNewIntent থেকে onLink callback)।
  void _initDeepLinks() {
    if (kIsWeb) {
      final Uri base = Uri.base;
      if (_isExameliaLink(base) && exameliaLinkRoute(base) != null) {
        _pendingLink = base;
        WidgetsBinding.instance
            .addPostFrameCallback((_) => _tryOpenPendingLink());
      }
      return;
    }
    const MethodChannel channel = MethodChannel('examelia/app');
    channel.setMethodCallHandler((MethodCall call) async {
      if (call.method == 'onLink') {
        final Uri? uri = Uri.tryParse('${call.arguments ?? ''}');
        if (uri != null && _isExameliaLink(uri)) {
          _pendingLink = uri;
          _tryOpenPendingLink();
        }
      }
      return null;
    });
    unawaited(() async {
      try {
        final String? raw =
            await channel.invokeMethod<String>('getInitialLink');
        final Uri? uri = raw == null ? null : Uri.tryParse(raw);
        if (uri != null && _isExameliaLink(uri)) {
          _pendingLink = uri;
          _tryOpenPendingLink();
        }
      } catch (_) {}
    }());
  }

  // Login না থাকলে link ধরে রাখা হয় — login হলেই সরাসরি
  // ওই screen; guest-এ Live খুলবে না (login লাগে)।
  void _tryOpenPendingLink() {
    final Uri? uri = _pendingLink;
    if (uri == null) return;
    if (AuthController.instance.phase != AuthPhase.signedIn) return;
    final NavigatorState? nav = exameliaNavKey.currentState;
    if (nav == null) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _tryOpenPendingLink());
      return;
    }
    final Widget? page = exameliaLinkRoute(uri);
    _pendingLink = null;
    if (page == null) return;
    final String key = uri.toString();
    if (key == _lastLinkHandled) return;
    _lastLinkHandled = key;
    nav.push(MaterialPageRoute<void>(builder: (_) => page));
  }

  void _onAuthForPush() {
    if (AuthController.instance.phase == AuthPhase.signedIn) {
      unawaited(ExameliaPush.instance.registerToken());
      _tryOpenPendingPush();
    }
  }

  // gm: push tap — live_submitted হলে সরাসরি ওই ছাত্রের
  // উত্তরপত্র, live_started হলে ফলাফল তালিকা, বাকি সব
  // Notification তালিকা।
  void _tryOpenPendingPush() {
    final Map<String, dynamic>? data = _pendingPush;
    if (data == null) return;
    if (AuthController.instance.phase != AuthPhase.signedIn) return;
    final NavigatorState? nav = exameliaNavKey.currentState;
    if (nav == null) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _tryOpenPendingPush());
      return;
    }
    _pendingPush = null;
    final String kind = '${data['kind'] ?? ''}';
    final String code = '${data['exam_code'] ?? ''}'.trim();
    final Widget page;
    if ((kind == 'live_submitted' || kind == 'live_started') &&
        code.isNotEmpty) {
      page = LiveExamResultsScreen(
        code: code,
        focusStudentId:
            kind == 'live_submitted' ? '${data['student_id'] ?? ''}' : '',
        focusStudentName:
            kind == 'live_submitted' ? '${data['student_name'] ?? ''}' : '',
      );
    } else {
      page = const NotificationScreen();
    }
    nav.push(MaterialPageRoute<void>(builder: (_) => page));
  }

  @override
  void dispose() {
    AuthController.instance.removeListener(_tryOpenPendingLink);
    AuthController.instance.removeListener(_onAuthForPush);
    _cancelUpdateTimer();
    Store.instance.removeListener(_onStoreChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // ff: ঘন ঘন resume-এ session/update check spam নয়।
      final DateTime now = DateTime.now();
      if (now.difference(_lastResumeCheck) <
          const Duration(seconds: 20)) {
        return;
      }
      _lastResumeCheck = now;
      unawaited(checkExameliaUpdate());
      // ফিরে এলে session যাচাই/recover: weak internet-এও login
      // থাকবে, stored session থাকলে login page আসবে না।
      unawaited(AuthController.instance.checkSession());
    }
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      // Background-এ periodic update check চলবে না —
      // timer cancel; resumed-এ check আবার timer বসায়।
      _cancelUpdateTimer();
      unawaited(Store.instance.flushRemoteCache());
    }
  }

  @override
  Widget build(BuildContext context) {
    // Root শুধু theme/language/font বদলেই rebuild — Store-এর
    // background notify-তে চলমান পরীক্ষা/তালিকা আটকাবে না।
    return AnimatedBuilder(
      animation: Store.instance.appearanceVersion,
      builder: (BuildContext context, Widget? child) {
        // ef: VersionMenu (theme.dart) ভাষা এখান থেকে পায়।
        appIsEn = Store.instance.language == 'en';
        final AppPalette pal = currentPalette;
        return MaterialApp(
          // Home বাটনে বেরিয়ে ফিরলে আগের screen/state restore
          // (akter, ২০২৬-১২-২৬ regression)।
          restorationScopeId: 'examelia',
          navigatorKey: exameliaNavKey,
          navigatorObservers: <NavigatorObserver>[ExameliaNavObserver()],
          title: 'Examelia',
          debugShowCheckedModeBanner: false,
          theme: _exameliaTheme(pal),
          builder: (BuildContext context, Widget? child) {
            final MediaQueryData mq = MediaQuery.of(context);
            return MediaQuery(
              data: mq.copyWith(
                // eg audit: app fontScale system text size-কে
                // মুছে দেবে না — দুটো গুণ হয়ে চলবে, যাতে
                // accessibility বড় লেখা বাছাই থাকলেও থাকে।
                // eo: fontScale NaN/অস্বাভাবিক হলে পুরো app-এর
                // লেখা NaN মাপে crash — নিরাপদ সীমায় আটকাও।
                // ff L5: গুণফলের ওপরে 2.5× cap (আগে ৮× পর্যন্ত)।
                textScaler: TextScaler.linear(((Store.instance.fontScale
                                .isFinite
                            ? Store.instance.fontScale.clamp(0.5, 2.0)
                            : 0.95) *
                        (mq.textScaler.scale(10) / 10).clamp(0.5, 4.0))
                    .clamp(0.5, 2.5)),
              ),
              // Root: inherited/fallback হলুদ double underline
              // কোনো লেখায় আসবে না (akter 2026-12-29) —
              // Practice/Self/Live/PDF সব একই নিয়ম।
              child: DefaultTextStyle.merge(
                style: TextStyle(
                  decoration: TextDecoration.none,
                  decorationColor: pal.ink,
                  decorationStyle: TextDecorationStyle.solid,
                ),
                child: WebZoomCentre(
                  background: pal.bg,
                  child: child ?? const SizedBox.shrink(),
                ),
              ),
            );
          },
          home: AnimatedBuilder(
            animation: Listenable.merge(<Listenable>[
              AuthController.instance,
              guestMode,
            ]),
            builder: (BuildContext context, Widget? child) {
              final AuthController auth = AuthController.instance;
              // fi guest: signedOut-এ guest বাছলে Shell খোলে;
              // login flow অপরিবর্তিত, guest বন্ধ হলেই login ফেরে।
              final bool guestShell =
                  guestMode.value && auth.phase == AuthPhase.signedOut;
              final bool showShell = guestShell ||
                  auth.phase == AuthPhase.signedIn ||
                  (auth.phase == AuthPhase.loading &&
                      auth.hasLocalLoginEvidence &&
                      !auth.setupPending);
              auth.guestRead = guestShell;
              if (showShell) _shellMounted = true;
              SecureScreenGuard.setGuestLock(guestShell);
              // Shell একবার mount হলে আর unmount হয় না (akter,
              // ২০২৬-১২-২১): background থেকে ফিরে session check-এ
              // phase সাময়িক বদলালেও tab/scroll/selection যেখানে
              // ছিল সেখানেই থাকে, Home-এ ফিরে যায় না। Login দরকার
              // হলে auth screen Shell-এর ওপরে overlay হয়ে আসে।
              // Explicit logout-এ shellEpoch বদলে Shell নতুন করে
              // শুরু হয় (আগের user-এর অবস্থা থাকে না)।
              final bool overlayUp =
                  !showShell || auth.pendingCustomizeGate;
              return Stack(
                children: <Widget>[
                  if (_shellMounted)
                    // ff H1: auth/Customize overlay-র নিচে Shell
                    // semantics/focus/pointer-এ জীবিত নয় — আগের
                    // user-এর Home screen reader/keyboard-এ
                    // পৌঁছানো যাবে না। Shell mount/state আগের
                    // মতোই থাকে, login flow বদলায় না।
                    IgnorePointer(
                      ignoring: overlayUp,
                      child: ExcludeSemantics(
                        excluding: overlayUp,
                        child: FocusScope(
                          canRequestFocus: !overlayUp,
                          child:
                              Shell(key: ValueKey<int>(auth.shellEpoch)),
                        ),
                      ),
                    ),
                  if (showShell && auth.pendingCustomizeGate)
                    Positioned.fill(
                      child: CustomizeScreen(
                        gate: true,
                        onDone: auth.dismissCustomizeGate,
                      ),
                    ),
                  if (!showShell)
                    Positioned.fill(
                      child: switch (auth.phase) {
                        AuthPhase.loading => const AuthLoadingScreen(),
                        AuthPhase.setupNeeded => const SetupNeededScreen(),
                        AuthPhase.signedOut => const AuthScreen(),
                        AuthPhase.needsProfileSetup =>
                          const ProfileSetupScreen(),
                        AuthPhase.signedIn => const SizedBox.shrink(),
                      },
                    ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

/// Web zoom (akter, ২০২৬-১২-২৬, build 170-এও drift + default
/// ছোট): আসল কারণ ছিল live index.html-এ viewport meta-ই
/// ছিল না — Flutter scaffold-এ meta comment-এর ভেতরে থাকে,
/// workflow-এর regex comment-এর ভেতরেই replace করত, তাই
/// browser default 980px layout-এ page ছোট দেখাত আর browser
/// pinch zoom-এ যেকোনো দিকে টেনে সরত। এখন web/index.html-এ
/// শুরুতেই আসল viewport lock (maximum-scale=1,
/// user-scalable=no) + touch-action:none, browser zoom বন্ধ।
/// Zoom app-এর নিজের pinch-এ: content সবসময় পুরো viewport
/// ভরে (default কখনো ছোট নয়), scale 1-এর নিচে নামে না
/// (pinch out-এ হুবহু full fit, মাঝখানে), pan শুধু ধারের
/// সীমার ভেতরে — কোণায় drift/ফাঁকা জায়গা নয়। আগের
/// base-size/DPR হিসাব বাদ: ওটা ভুল মুহূর্তে মাপ ধরে
/// content ছোট করে রাখত। Mobile app-এ কোনো বদল নেই।

/// Pinch zoom-এর scale: শুরুর scale × দূরত্বের অনুপাত,
/// 1.0–3.0-এ আটকানো — full fit-এর চেয়ে ছোট কখনো নয়।
double webPinchScale({
  required double startScale,
  required double startDistance,
  required double currentDistance,
}) {
  if (startDistance <= 0 || currentDistance <= 0) return startScale;
  return (startScale * currentDistance / startDistance).clamp(1.0, 3.0);
}

/// Zoom-এ pan-এর সীমা: content-এর ধার viewport-এর ধারের
/// ভেতরে ঢুকতে পারবে না — zoom করে টানলেও কোণায় সরে
/// ফাঁকা জায়গা দেখায় না, scale 1-এ offset সবসময় 0।
Offset webPinchPanClamp({
  required Offset offset,
  required double scale,
  required Size viewport,
}) {
  if (scale <= 1) return Offset.zero;
  final double maxX = (scale - 1) * viewport.width / 2;
  final double maxY = (scale - 1) * viewport.height / 2;
  return Offset(
    offset.dx.clamp(-maxX, maxX),
    offset.dy.clamp(-maxY, maxY),
  );
}

class WebZoomCentre extends StatefulWidget {
  const WebZoomCentre({
    super.key,
    required this.background,
    required this.child,
    this.enabled = kIsWeb,
  });
  final Color background;
  final Widget child;
  final bool enabled;
  @override
  State<WebZoomCentre> createState() => WebZoomCentreState();
}

class WebZoomCentreState extends State<WebZoomCentre> {
  // Raw pointer tracking (gesture arena নয়): দুই আঙুল এলেই
  // pinch শুরু, তখন child IgnorePointer — নিচের list scroll
  // হয়ে content সরে না। এক আঙুলে scroll/tap আগের মতোই।
  // Scale/offset ValueNotifier-এ: pinch move-এ পুরো app
  // rebuild নয়, শুধু Transform বদলায়।
  final ValueNotifier<double> _pinchScale = ValueNotifier<double>(1);
  final ValueNotifier<Offset> _pinchOffset = ValueNotifier<Offset>(Offset.zero);
  final ValueNotifier<bool> _pinching = ValueNotifier<bool>(false);
  final Map<int, Offset> _pts = <int, Offset>{};
  double _startDistance = 0;
  double _startScale = 1;
  Offset _startOffset = Offset.zero;
  Offset _startMidpoint = Offset.zero;
  Size _viewport = Size.zero;
  // Double-tap reset-এর হিসাব (শুধু zoom করা অবস্থায়)।
  DateTime? _lastTapAt;
  Offset? _lastTapPos;
  Offset? _downPos;
  DateTime? _downAt;

  double get _distance {
    final List<Offset> v = _pts.values.toList();
    return v.length < 2 ? 0 : (v[0] - v[1]).distance;
  }

  Offset get _midpoint {
    final List<Offset> v = _pts.values.toList();
    return v.length < 2 ? Offset.zero : (v[0] + v[1]) / 2;
  }

  @override
  void dispose() {
    _pinchScale.dispose();
    _pinchOffset.dispose();
    _pinching.dispose();
    super.dispose();
  }

  void _down(PointerDownEvent e) {
    if (_pts.length >= 2) return;
    if (_pts.isEmpty) {
      _downPos = e.position;
      _downAt = DateTime.now();
    }
    _pts[e.pointer] = e.position;
    if (_pts.length == 2) {
      _startDistance = _distance;
      _startScale = _pinchScale.value;
      _startOffset = _pinchOffset.value;
      _startMidpoint = _midpoint;
      _pinching.value = true;
    }
  }

  void _move(PointerMoveEvent e) {
    if (!_pts.containsKey(e.pointer)) return;
    _pts[e.pointer] = e.position;
    // ff M15: zoom অবস্থায় এক আঙুল child-এরই — tap/link/
    // selection/scroll চলবে (আগে পুরো content মৃত ছিল)।
    // Pan দুই আঙুলের midpoint দিয়ে, নিচে।
    if (_pts.length == 1) return;
    if (_pts.length != 2 || _startDistance <= 0) return;
    final double next = webPinchScale(
      startScale: _startScale,
      startDistance: _startDistance,
      currentDistance: _distance,
    );
    if ((next - _pinchScale.value).abs() > 0.001) {
      _pinchScale.value = next;
    }
    final Offset nextOffset = webPinchPanClamp(
      offset: _startOffset + (_midpoint - _startMidpoint),
      scale: next,
      viewport: _viewport,
    );
    if (nextOffset != _pinchOffset.value) {
      _pinchOffset.value = nextOffset;
    }
  }

  void _up(PointerEvent e) {
    // Double-tap (zoom করা অবস্থায়): দুটো ছোট, কাছাকাছি
    // tap হলে scale/offset হুবহু reset — pinch out করে
    // 1-এ ফেরার ঝামেলা ছাড়াই full fit।
    if (_pts.length == 1 &&
        _pinchScale.value > 1.02 &&
        _downPos != null &&
        _downAt != null &&
        (e.position - _downPos!).distance < 24 &&
        DateTime.now().difference(_downAt!) <
            const Duration(milliseconds: 300)) {
      final DateTime now = DateTime.now();
      if (_lastTapAt != null &&
          _lastTapPos != null &&
          now.difference(_lastTapAt!) < const Duration(milliseconds: 400) &&
          (e.position - _lastTapPos!).distance < 48) {
        _pinchScale.value = 1;
        _pinchOffset.value = Offset.zero;
        _lastTapAt = null;
        _lastTapPos = null;
      } else {
        _lastTapAt = now;
        _lastTapPos = e.position;
      }
    }
    _pts.remove(e.pointer);
    if (_pts.length < 2) {
      _pinching.value = false;
      _startDistance = 0;
      // প্রায় 1-এ ফিরলে হুবহু 1 আর offset 0 — full fit মাঝখানে।
      if ((_pinchScale.value - 1).abs() < 0.02) {
        _pinchScale.value = 1;
        _pinchOffset.value = Offset.zero;
      }
    }
  }

  void _cancel(PointerCancelEvent e) {
    _pts.remove(e.pointer);
    _downPos = null;
    _downAt = null;
    if (_pts.length < 2) {
      _pinching.value = false;
      _startDistance = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    _viewport = MediaQuery.sizeOf(context);
    return ColoredBox(
      color: widget.background,
      child: ClipRect(
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          // ff M15: cancel double-tap reset ঘটাবে না।
          onPointerCancel: _cancel,
          child: ValueListenableBuilder<double>(
            valueListenable: _pinchScale,
            child: ValueListenableBuilder<bool>(
              valueListenable: _pinching,
              child: widget.child,
              builder: (BuildContext context, bool pinching, Widget? child) =>
                  ValueListenableBuilder<double>(
                valueListenable: _pinchScale,
                child: child,
                builder: (BuildContext context, double scale, Widget? inner) =>
                    // ff M15: শুধু pinch চলাকালীন ignore।
                    IgnorePointer(ignoring: pinching, child: inner),
              ),
            ),
            builder: (BuildContext context, double scale, Widget? child) =>
                ValueListenableBuilder<Offset>(
              valueListenable: _pinchOffset,
              child: child,
              builder: (BuildContext context, Offset offset, Widget? child) =>
                  Transform.translate(
                offset: offset,
                child: Transform.scale(
                  scale: scale,
                  alignment: Alignment.center,
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  int _tab = 0;
  final Set<int> _visitedTabs = <int>{0};
  // eo: restore শেষ হওয়ার আগেই user tab বদলালে পুরনো
  // save করা tab তার বাছাইকে overwrite করত।
  bool _userPickedTab = false;

  /// Background-এ process মরে গেলেও (recent apps থেকে ফিরলে)
  /// যেখানে ছিল সেখানেই ফেরা: tab ফোনে save থাকে,
  /// ৭ দিনের মধ্যে ফিরলে restore হয় (gp)। পুরোপুরি exit (Home-এ
  /// Back) বা logout-এ save মুছে যায় — তখন Home থেকে শুরু।
  static const String _navKey = 'examelia_shell_nav_v1';

  Timer? _navSaveTimer;

  // ff L3: প্রতি tab tap-এ prefs write নয়, debounce;
  // lifecycle-এ সঙ্গে সঙ্গে flush।
  void _saveNavDebounced() {
    _navSaveTimer?.cancel();
    _navSaveTimer =
        Timer(const Duration(milliseconds: 800), () => unawaited(_saveNav()));
  }

  Future<void> _saveNav() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _navKey,
        jsonEncode(<String, dynamic>{
          'tab': _tab,
          'visited': _visitedTabs.toList(),
          'at': DateTime.now().millisecondsSinceEpoch,
        }),
      );
    } catch (_) {}
  }

  Future<void> _restoreNav() async {
    // hh: web reload-এও যেখানে ছিল সেখানেই ফিরবে
    // (audit: reload-এ জায়গা হারাত)।
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_navKey);
      if (raw == null) return;
      final dynamic m = jsonDecode(raw);
      if (m is! Map) return;
      final Object? atRaw = m['at'];
      final int at = atRaw is num ? atRaw.toInt() : 0;
      final int ageMs = DateTime.now().millisecondsSinceEpoch - at;
      if (ageMs < 0 || ageMs > const Duration(days: 7).inMilliseconds) {
        return;
      }
      // Tab clamp + whereType: save করা data-তে ভুল type/
      // range-এর বাইরের মান থাকলেও restore crash/বাতিল
      // নয় — কাছের বৈধ tab-এ ফিরবে।
      final Object? tabRaw = m['tab'];
      int tab = (tabRaw is num ? tabRaw.toInt() : 0).clamp(0, 5);
      if (!mounted || _userPickedTab) return;
      if (tab == 1) tab = 0; // eh: Bookshelf tab নেই — Home
      List<int> navList(Object? raw) => raw is List
          ? raw
              .whereType<num>()
              .map((num e) => e.toInt().clamp(0, 5))
              .where((int i) => i != 1)
              .toList()
          : <int>[];
      // es: পুরনো save-এ 'history' থাকলেও আর পড়া হয় না —
      // back-এ tab history replay বন্ধ (akter, ২০২৬-১২-৩০)।
      setState(() {
        _tab = tab;
        _visitedTabs
          ..add(tab)
          ..addAll(navList(m['visited']));
      });
      // eo: restore করা tab-এর frame Home নামে মাপা হতো।
      SpeedMeter.instance.mark(const <String>[
        'Home',
        'Bookshelf',
        'Board',
        'Make',
        'Saved',
        'Settings'
      ][tab]);
      if (exameliaTab.value != tab) {
        _syncingTab = true;
        exameliaTab.value = tab;
        _syncingTab = false;
      }
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Home বাটন চেপে বের হলেই অবস্থা save — recent থেকে ফিরলে
    // (process বেঁচে থাকুক বা না থাকুক) যেখানে ছিল সেখানেই।
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _navSaveTimer?.cancel();
      unawaited(_saveNav());
    }
  }

  // ব্যাক বাটন (es, akter ২০২৬-১২-৩০): tab history replay নয়।
  // ভেতরের screen (Navigator.push) এক ধাপ করে pop হয়; কোনো
  // tab-এর মূলে back দিলে সরাসরি Home tab; Home-এর মূলে back
  // দিলে app থেকে বেরিয়ে যাওয়া (একবারেই, double-back নয়)।
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _syncingTab = false;
  bool _drawerOpen = false;
  bool _exiting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    exameliaTab.addListener(_onTabRequest);
    unawaited(_restoreNav());
    // Pushed screen restore (gp: সব প্রধান screen) — প্রথম frame-এর
    // পর, login shell তৈরি হলে।
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final NavigatorState? nav = exameliaNavKey.currentState;
      if (nav != null) {
        unawaited(restoreExameliaNavStack(nav));
      }
    });
  }

  @override
  void dispose() {
    _navSaveTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    exameliaTab.removeListener(_onTabRequest);
    super.dispose();
  }

  void _onTabRequest() {
    if (_syncingTab || !mounted) return;
    _selectTab(exameliaTab.value);
  }

  void _selectTab(int i) {
    _userPickedTab = true;
    i = i.clamp(0, 5);
    if (i == 1) i = 0; // eh: Bookshelf tab সরানো
    if (i == _tab) return;
    SpeedMeter.instance.mark(const <String>[
      'Home',
      'Bookshelf',
      'Board',
      'Make',
      'Saved',
      'Settings'
    ][i]);
    setState(() {
      _tab = i;
      _visitedTabs.add(i);
    });
    shellTab.value = i; // fo: Home কার্ড ঘোরা শুধু Home tab-এ
    if (exameliaTab.value != i) {
      _syncingTab = true;
      exameliaTab.value = i;
      _syncingTab = false;
    }
    _saveNavDebounced();
  }

  void _handleBack() {
    final ScaffoldState? scaffold = _scaffoldKey.currentState;
    if (scaffold != null && scaffold.isDrawerOpen) {
      scaffold.closeDrawer();
      return;
    }
    // Home ছাড়া অন্য tab-এর মূলে back = সরাসরি Home
    // (আগের tab-গুলো একে একে replay নয়)।
    if (_tab != 0) {
      _selectTab(0);
      return;
    }
    // Home-এর মূলে back = app থেকে বেরিয়ে যাওয়া।
    // Web-এ এই পথ আসে না: canPop true থাকায় browser-এর
    // back নিজেই পেজ ছেড়ে যায় (নিচে PopScope দেখো)।
    if (_exiting) return;
    _exiting = true;
    // পুরোপুরি exit: পরেরবার Home থেকেই শুরু হবে।
    // ef: clear শেষ হওয়ার পরেই pop — আগে unawaited clear-এর
    // আগেই pop হয়ে পুরনো stack restore হতো।
    unawaited(() async {
      try {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.remove(_navKey);
        await prefs.remove('examelia_nav_stack_v1');
        // eb: আসল stack file-এ থাকে — শুধু prefs key
        // মুছলে পরের খোলায় formula screen restore হতো।
        await clearExameliaNavStack();
      } catch (_) {}
      await SystemNavigator.pop();
      // ff L5: pop no-op হলে (iOS/web) back চিরকাল মৃত নয়।
      Timer(const Duration(seconds: 3), () => _exiting = false);
    }());
  }

  Widget _sideGroup(String title) => Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
        child: Text(title,
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.6,
                color: kMuted)),
      );

  Widget _sideItem(IconData icon, String label, bool on, VoidCallback tap) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Material(
          color: on ? kAmberFill : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: tap,
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(children: <Widget>[
                Icon(icon, size: 22, color: on ? kOnAmber : kPrimary),
                const SizedBox(width: 12),
                Expanded(
                    child: Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w900,
                            color: on ? kOnAmber : kInk))),
              ]),
            ),
          ),
        ),
      );

  Widget _sideTab(int i, List<String> labels, List<IconData> icons) =>
      _sideItem(icons[i], labels[i], _tab == i, () => _selectTab(i));

  Widget _sidePush(IconData icon, String label, Widget Function() page) =>
      _sideItem(icon, label, false,
          () => Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => page())));

  @override
  Widget build(BuildContext context) {
    final bool wide = MediaQuery.sizeOf(context).width >= 900;
    final List<String> labels = <String>[
      tr('হোম', 'Home'),
      tr('বইয়ের তাক', 'Bookshelf'),
      tr('বোর্ড প্রশ্ন', 'Board'),
      tr('প্রশ্ন বানানো', 'Make'),
      tr('সংরক্ষিত', 'Saved'),
      tr('সেটিংস', 'Settings'),
    ];
    const List<IconData> icons = <IconData>[
      Icons.home,
      Icons.auto_stories,
      Icons.assignment_rounded,
      Icons.edit_note_rounded,
      Icons.folder_special,
      Icons.settings,
    ];
    return PopScope<void>(
      // es: web-এ Home-এর মূলে browser back আটকানো নয় —
      // পেজ ছেড়ে বাইরে যাবে। অন্য tab-এ/drawer খোলা থাকলে
      // আটকে _handleBack (Home/drawer বন্ধ)। Mobile-এ সবসময়
      // আটকে _handleBack, Home-এ সেখান থেকে SystemNavigator.pop।
      // Pushed screen এই PopScope-এর আওতায় নয়: ওপরের route
      // নিজেই এক ধাপ pop হয় (Live Exam lock-এর মতো নিজস্ব
      // PopScope থাকলে সেটাই আগে কাজ করে)।
      canPop: kIsWeb && _tab == 0 && !_drawerOpen,
      onPopInvokedWithResult: (bool didPop, void result) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        key: _scaffoldKey,
        onDrawerChanged: (bool open) {
          if (_drawerOpen != open) setState(() => _drawerOpen = open);
        },
        // Hamburger/drawer শুধু Home-এ; Practice/Make/সূত্রের ভেতরে নয়।
        drawer: _tab != 0 || wide
            ? null
            : AnimatedBuilder(
                animation: AuthController.instance,
                builder: (BuildContext context, Widget? child) =>
                    buildAppDrawer(
                  context,
                  () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AuthorDashboardScreen(),
                    ),
                  ),
                  () => unawaited(checkExameliaUpdateManual()),
                ),
              ),
        appBar: AppBar(
          // Home ছাড়া অন্য tab-এ থাকলে বাঁয়ে back button:
          // চাপলে সরাসরি Home (system back-এর একই নিয়ম)।
          // Home-এ শুধু মেনু।
          leading: _tab != 0
              ? IconButton(
                  tooltip: tr('পেছনে', 'Back'),
                  icon: const Icon(Icons.arrow_back),
                  onPressed: _handleBack,
                )
              : wide
              ? const SizedBox.shrink()
              : Builder(
                  builder: (BuildContext context) => IconButton(
                    tooltip: tr('মেনু', 'Menu'),
                    icon: const Icon(Icons.menu),
                    onPressed: () => Scaffold.of(context).openDrawer(),
                  ),
                ),
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: kAmberFill,
                  borderRadius: BorderRadius.circular(10),
                ),
                // Amber পৃষ্ঠে সব theme-এই গাঢ় ink —
                // dark-এ kPrimary2 (হালকা teal) amber-এর
                // ওপরে প্রায় মিশে যেত।
                child: Icon(
                  Icons.check,
                  color: kOnAmber,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Text.rich(
                TextSpan(
                  children: <InlineSpan>[
                    const TextSpan(text: 'Exam'),
                    TextSpan(
                      text: 'elia',
                      style: TextStyle(color: kAmber),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: <Widget>[
            fontSizeTopButton(),
            // পরিচালনা Home-এও স্পষ্টভাবে: শুধু server-verified
            // author দেখবে (JSON import/file storage-এর জন্য),
            // সাধারণ user কখনো নয়। Drawer-এও একই tile আছে।
            managementButton(context),
            IconButton(
              tooltip: tr('প্রশ্ন খুঁজো', 'Search questions'),
              icon: const Icon(Icons.search),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const SearchScreen()),
                );
              },
            ),
          ],
        ),
        // Lazy tab: খোলা হয়নি এমন tab build হবে না (আগে চারটাই
        // একসাথে build হয়ে Home খুলতে দেরি/hang করত)।
        body: Row(
          children: <Widget>[
            // cv (akter): web/wide-এ tab ওপরে নয়, বাঁয়ের
            // খালি জায়গায় সুন্দর vertical sidebar; mobile
            // bottom tab আগের মতোই।
            if (wide)
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                width: 240,
                // de (akter): hamburger drawer (288) যেন tab sidebar
                // ঢেকে না ফেলে — tab ভেতরের দিকে, drawer-এর পাশে।
                // ef: margin শুধু drawer খোলা থাকলেই — আগে স্থায়ী
                // 300 ফাঁকায় 900px-এ content চেপে যেত।
                margin: EdgeInsets.fromLTRB(
                    _drawerOpen && _tab == 0 ? 300 : 12, 12, 0, 12),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: <Color>[
                      kPrimary.withValues(alpha: 0.14),
                      kAmber.withValues(alpha: 0.16),
                    ],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: kBorder),
                ),
                child: SingleChildScrollView(
                  child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    // hh: একটাই grouped sidebar — পড়াশোনা /
                    // আমার কাজ / Tools। Wide-এ drawer নেই।
                    _sideGroup(tr('পড়াশোনা', 'Study')),
                    _sideTab(0, labels, icons),
                    _sidePush(Icons.auto_stories, labels[1],
                        () => const BookshelfScreen()),
                    _sideTab(2, labels, icons),
                    _sidePush(Icons.live_tv_rounded,
                        tr('Live Exam', 'Live Exam'),
                        () => const LiveExamHomeScreen()),
                    _sideGroup(tr('আমার কাজ', 'My work')),
                    _sideTab(3, labels, icons),
                    _sideTab(4, labels, icons),
                    _sideGroup('Tools'),
                    _sidePush(Icons.functions_rounded,
                        tr('সূত্র', 'Formulas'),
                        () => const FormulaHomeScreen()),
                    _sidePush(Icons.grid_view_rounded,
                        tr('পর্যায় সারণী', 'Periodic table'),
                        () => const PeriodicTableScreen()),
                    _sideTab(5, labels, icons),
                  ],
                  ),
                ),
              ),
            Expanded(
              child: IndexedStack(
                index: _tab,
                children: <Widget>[
                  const HomeTab(),
                  if (_visitedTabs.contains(1))
                    const BookshelfScreen(embedded: true)
                  else
                    const SizedBox.shrink(),
                  if (_visitedTabs.contains(2))
                    const BoardQuestionTab()
                  else
                    const SizedBox.shrink(),
                  if (_visitedTabs.contains(3))
                    const SetTab()
                  else
                    const SizedBox.shrink(),
                  if (_visitedTabs.contains(4))
                    const SavedTab()
                  else
                    const SizedBox.shrink(),
                  if (_visitedTabs.contains(5))
                    const SettingsScreen(embedded: true)
                  else
                    const SizedBox.shrink(),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: wide
            ? null
            : SafeArea(
                top: false,
                child: Container(
                  height: 72,
                  decoration: BoxDecoration(
                    color: kSurface,
                    border: Border(top: BorderSide(color: kBorder)),
                  ),
                  child: Row(
                    children: <Widget>[
                      for (final int i in const <int>[0, 2, 3, 4, 5])
                        Expanded(
                          child: InkWell(
                            onTap: () => _selectTab(i),
                            child: i == 3
                                ? Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: <Widget>[
                                      Transform.translate(
                                        offset: const Offset(0, -14),
                                        child: Container(
                                          width: 56,
                                          height: 56,
                                          decoration: BoxDecoration(
                                            color: kAmberFill,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                                color: kSurface, width: 4),
                                            boxShadow: const <BoxShadow>[
                                              BoxShadow(
                                                  color: Color(0x40000000),
                                                  blurRadius: 10,
                                                  offset: Offset(0, 4)),
                                            ],
                                          ),
                                          child: Icon(Icons.edit_note_rounded,
                                              color: kOnAmber, size: 28),
                                        ),
                                      ),
                                      Transform.translate(
                                        offset: const Offset(0, -12),
                                        // বড় font-এ label কাটা/
                                        // overflow নয়: FittedBox
                                        // ছোট করে, তবু না ধরলে
                                        // ellipsis।
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 2),
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(labels[i],
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w900,
                                                    color: _tab == i
                                                        ? kPrimary
                                                        : kMuted)),
                                          ),
                                        ),
                                      ),
                                    ],
                                  )
                                : Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: <Widget>[
                                      Icon(icons[i],
                                          size: 24,
                                          color: _tab == i ? kPrimary : kMuted),
                                      const SizedBox(height: 3),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 2),
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(labels[i],
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: _tab == i
                                                      ? FontWeight.w900
                                                      : FontWeight.w600,
                                                  color: _tab == i
                                                      ? kPrimary
                                                      : kMuted)),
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
      ),
    );
  }
}

// ---- Mobile in-app update (MyChat-এর মতো) ----
// Build-এর সময় workflow EXAMELIA_BUILD=<run_number> বসায়;
// update.json Firebase Hosting-এ ওঠে (examelia.web.app/update.json),
// APK ওঠে Supabase public storage-এ (Firebase Spark plan-এ
// executable/APK hosting নিষেধ)। নতুন build থাকলে
// notification + "আপডেট প্রয়োজন" popup; এক tap-এ app-এর ভেতরেই
// APK download হয়ে Android installer খোলে। Web-এ আগের Update
// বাটনই থাকে, এখানে কিছু হয় না।
const int kExameliaBuild = int.fromEnvironment('EXAMELIA_BUILD');
const String _kUpdateJsonUrl = 'https://examelia.web.app/update.json';
const String _kApkArm64Url =
    'https://dahivqabuhqnbxzjxzmp.supabase.co/storage/v1/object/public/examelia-apk/app-arm64-v8a-release.apk';
const String _kApkArm32Url =
    'https://dahivqabuhqnbxzjxzmp.supabase.co/storage/v1/object/public/examelia-apk/app-armeabi-v7a-release.apk';
const MethodChannel _updateChannel = MethodChannel('examelia/app');

/// eg audit: update.json থেকে আসা APK link যাচাই — শুধু
/// HTTPS + নিজের Supabase host + .apk হলেই চলবে, নাহলে
/// built-in default link। ভুল/অন্য host-এর APK install নয়।
String _validApkUrl(String url, String fallback) {
  final Uri? uri = Uri.tryParse(url.trim());
  // eo: শুধু নিজের Supabase host নয় — নিজের bucket path-ই,
  // userinfo/অস্বাভাবিক port/fragment-ও নয় (একই host-এর
  // অন্য bucket-এর APK install হয়ে যেত)।
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host != Uri.parse(_kApkArm64Url).host ||
      uri.userInfo.isNotEmpty ||
      (uri.hasPort && uri.port != 443) ||
      uri.fragment.isNotEmpty ||
      !uri.path.startsWith('/storage/v1/object/public/examelia-apk/') ||
      !uri.path.toLowerCase().endsWith('.apk')) {
    return fallback;
  }
  return uri.toString();
}

bool _updateDialogOpen = false;
// ef: native download চলমান থাকলে retry duplicate নয়।
bool _updateDownloadRunning = false;

/// Cancel/timeout-এর পরেও native download শেষ না হওয়া পর্যন্ত
/// retry আটকে রাখে — installer হঠাৎ এসে duplicate হবে না।
Future<void> _watchUpdateDownloadEnd() async {
  // ff M16: terminal state না পেলে retry বন্ধই থাকে
  // (আগে ৩ মিনিট পর duplicate download হতে পারত)।
  // ব্যবধান ধীরে বাড়ে, battery চাপ নয়।
  int waitMs = 700;
  while (true) {
    await Future<void>.delayed(Duration(milliseconds: waitMs));
    if (waitMs < 5000) waitMs += 700;
    try {
      final Map<String, Object?>? r = await _updateChannel
          .invokeMapMethod<String, Object?>('updateProgress');
      if (r == null) break;
      final String st = '${r['state']}';
      if (st == 'done' ||
          st == 'error' ||
          st == 'installing' ||
          st == 'idle' ||
          st == 'cancelled') {
        break;
      }
    } catch (_) {
      break;
    }
  }
  _updateDownloadRunning = false;
}

bool _updateChecking = false;
DateTime _lastUpdateCheck = DateTime.fromMillisecondsSinceEpoch(0);
Timer? _updateTimer;

/// Periodic update timer বন্ধ (app background/dispose)।
/// Resumed-এ checkExameliaUpdate আবার timer বসায়।
void _cancelUpdateTimer() {
  _updateTimer?.cancel();
  _updateTimer = null;
}

Future<void> checkExameliaUpdate() async {
  await _checkUpdateOnce();
}

/// একবার update check: 1=নতুন popup, 0=up to date,
/// -1=network/parse fail, -2=check চলছে/throttle,
/// -3=build তথ্য নেই (ef: আগে সব -1 হয়ে UI internet বলত)।
Future<int> _checkUpdateOnce({bool forceDialog = false}) async {
  if (kIsWeb || kExameliaBuild <= 0) return -3;
  if (_updateChecking) return -2;
  _updateTimer ??= Timer.periodic(
    const Duration(minutes: 5),
    (_) => unawaited(checkExameliaUpdate()),
  );
  final DateTime now = DateTime.now();
  if (now.difference(_lastUpdateCheck).inSeconds < 30) return -2;
  _lastUpdateCheck = now;
  _updateChecking = true;
  try {
    // eo: native fetch ঝুললে _updateChecking চিরকাল true
    // থেকে manual check-ও আটকে থাকত — timeout।
    final String? raw = await _updateChannel.invokeMethod<String>(
      'fetchUrl',
      <String, String>{
        'url': '$_kUpdateJsonUrl?t=${now.millisecondsSinceEpoch}'
      },
    ).timeout(const Duration(seconds: 15));
    if (raw == null || raw.isEmpty) return -1;
    final dynamic j = jsonDecode(raw);
    if (j is! Map) return -1;
    final Object? rawBuild = j['build'];
    final int build = rawBuild is num
        ? rawBuild.toInt()
        : int.tryParse('$rawBuild') ??
            double.tryParse('$rawBuild')?.toInt() ??
            0;
    // fw must-update: server update.json-এর minBuild-এর নিচে
    // থাকলে Later নেই — শুধু Update নয়তো Exit। minBuild
    // workflow min_build.txt থেকে বসায়, ভবিষ্যতে বদলানো যায়।
    // minimum-এর উপরে সাধারণ update-এ Later আবার ফিরবে।
    final Object? rawMin = j['minBuild'] ?? j['minimumBuild'];
    final int minBuild = rawMin is num
        ? rawMin.toInt()
        : int.tryParse('$rawMin') ?? 0;
    final bool forced = minBuild > kExameliaBuild;
    if (build <= kExameliaBuild && !forced) return 0;
    // eo: server থেকে আসা লেখার সীমা — বিশাল notes-এ
    // dialog/notification ভেঙে যেত।
    String cap(String s, int n) => s.length <= n ? s : s.substring(0, n);
    final String version = cap('${j['version'] ?? ''}'.trim(), 40);
    final String notes = cap('${j['notes'] ?? ''}'.trim(), 600);
    // update.json-এ APK link থাকলে সেটাই; না থাকলে উপরের default।
    final String apkArm64 = '${j['apkArm64'] ?? ''}'.trim();
    final String apkArm32 = '${j['apkArm32'] ?? ''}'.trim();
    // একই build-এর notification শুধু একবার।
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      if ((prefs.getInt('upd_notified_build') ?? 0) < build) {
        await _updateChannel.invokeMethod<void>(
          'showUpdateNotification',
          <String, String>{
            'title': tr('Examelia-এর নতুন ভার্সন এসেছে!',
                'New Examelia version available!'),
            'body': notes.isEmpty
                ? tr('আপডেট করতে ট্যাপ করো।', 'Tap to update.')
                : notes,
          },
        );
        await prefs.setInt('upd_notified_build', build);
      }
    } catch (_) {}
    // Snooze: এই build-এর জন্য "পরে" চাপা থাকলে ২৪ ঘণ্টা
    // popup আর নয় (প্রতি ৫ মিনিটে ফিরে আসত)। Manual
    // check-এ সবসময় দেখাবে; নতুন build এলে snooze খাটে না।
    bool snoozed = false;
    if (!forceDialog && !forced) {
      try {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        final int snoozeBuild = prefs.getInt('upd_snooze_build') ?? 0;
        final int snoozeAt = prefs.getInt('upd_snooze_at') ?? 0;
        // eo: ঘড়ি পেছালে snoozeAt ভবিষ্যতে — তখন diff
        // ঋণাত্মক বলে চিরকাল snoozed থাকত।
        final int snoozeAge = DateTime.now().millisecondsSinceEpoch - snoozeAt;
        snoozed = snoozeBuild == build &&
            snoozeAge >= 0 &&
            snoozeAge < const Duration(hours: 24).inMilliseconds;
      } catch (_) {}
    }
    if (!snoozed) {
      _showUpdateRequiredDialog(build, version, notes, apkArm64, apkArm32, forced: forced);
    }
    return 1;
  } catch (_) {
    // Internet না থাকলে চুপচাপ; পরের check-এ আবার হবে।
    return -1;
  } finally {
    _updateChecking = false;
  }
}

/// Hamburger "Check for update" (akter, 2026-12-25): automatic
/// popup কোনো কারণে না এলে এখান থেকে জোর করে নতুন check —
/// throttle নেই, update.json no-cache fetch। নতুন থাকলে একই
/// popup/download, না থাকলে "up to date" বার্তা।
Future<void> checkExameliaUpdateManual() async {
  final BuildContext? ctx = exameliaNavKey.currentContext;
  void say(String bn, String en) {
    final BuildContext? c = exameliaNavKey.currentContext;
    if (c == null || !c.mounted) return;
    ScaffoldMessenger.of(c).showSnackBar(
      SnackBar(content: Text(tr(bn, en)), duration: const Duration(seconds: 3)),
    );
  }

  if (ctx != null && ctx.mounted) {
    say('আপডেট check হচ্ছে…', 'Checking for update…');
  }
  if (kIsWeb) {
    // eo: নিজের build জানা না থাকলে (0) 'সর্বশেষ version'
    // বা ভুয়া update dialog নয় — স্পষ্ট বার্তা।
    if (kExameliaBuild <= 0) {
      say('এই build-এর তথ্য পাওয়া যায়নি — আপডেট check করা যাচ্ছে না।',
          'Build information is unavailable — cannot check for updates.');
      return;
    }
    final int latest = await checkWebUpdateNow(kExameliaBuild);
    if (latest < 0) {
      say('আপডেট check করা গেল না — internet দেখে আবার চেষ্টা করো।',
          'Could not check for update — check internet and retry.');
      return;
    }
    if (latest <= kExameliaBuild) {
      say('তুমি সর্বশেষ version-এই আছো (build $kExameliaBuild)।',
          'You are on the latest version (build $kExameliaBuild).');
      return;
    }
    final BuildContext? c = exameliaNavKey.currentContext;
    if (c == null || !c.mounted) return;
    await showDialog<void>(
      context: c,
      builder: (BuildContext d) => AlertDialog(
        icon: Icon(Icons.system_update_rounded, size: 36, color: kAmber),
        title: Text(tr('নতুন version এসেছে', 'New version available')),
        content: Text(tr(
          'নতুন build $latest এসেছে। এখনই update করলে page reload হয়ে নতুন version চলবে।',
          'Build $latest is available. Update now to reload with the new version.',
        )),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(d).pop(),
            child: Text(tr('পরে', 'Later')),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(d).pop();
              unawaited(forceWebUpdate());
            },
            child: Text(tr('এখনই আপডেট করো', 'Update now')),
          ),
        ],
      ),
    );
    return;
  }
  _lastUpdateCheck = DateTime.fromMillisecondsSinceEpoch(0);
  final int st = await _checkUpdateOnce(forceDialog: true);
  if (st == 0) {
    say('তুমি সর্বশেষ version-এই আছো (build $kExameliaBuild)।',
        'You are on the latest version (build $kExameliaBuild).');
  } else if (st == -2) {
    say('আপডেট check ইতিমধ্যে চলছে — একটু পরে আবার চেষ্টা করো।',
        'Update check is already running — try again shortly.');
  } else if (st == -3) {
    say('এই build-এর তথ্য পাওয়া যায়নি — আপডেট check করা যাচ্ছে না।',
        'Build information is unavailable — cannot check for updates.');
  } else if (st < 0) {
    say('আপডেট check করা গেল না — internet দেখে আবার চেষ্টা করো।',
        'Could not check for update — check internet and retry.');
  }
}

void _showUpdateRequiredDialog(
    int build, String version, String notes, String apkArm64, String apkArm32,
    {bool forced = false}) {
  final BuildContext? ctx = exameliaNavKey.currentContext;
  if (ctx == null || !ctx.mounted || _updateDialogOpen) return;
  _updateDialogOpen = true;
  showDialog<void>(
    context: ctx,
    barrierDismissible: false,
    builder: (BuildContext c) => PopScope(
      canPop: false,
      child: AlertDialog(
        icon: Icon(
          Icons.system_update_rounded,
          size: 36,
          color: kAmber,
        ),
        title: Text(forced
            ? tr('আপডেট করতেই হবে', 'Update required')
            : tr('আপডেট প্রয়োজন', 'Update required')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                tr(
                  'Examelia-এর নতুন ভার্সন এসেছে। নিচের বাটনে একবার চাপলেই নতুন ভার্সন app-এর ভেতরে download হবে, তারপর install করে নাও।',
                  'A new version of Examelia is available. Tap the button below once to download it inside the app, then install.',
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '${tr('বর্তমান build', 'Current build')}: $kExameliaBuild\n'
                '${tr('নতুন', 'New')}: ${version.isEmpty ? '' : '$version '}(build $build)',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              if (notes.isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                Text(
                  tr('নতুন কী আছে', "What's new"),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(notes),
              ],
            ],
          ),
        ),
        actions: <Widget>[
          if (forced)
            TextButton(
              onPressed: () => SystemNavigator.pop(),
              child: Text(tr('বের হয়ে যাও', 'Exit')),
            )
          else
            TextButton(
            onPressed: () async {
              // এই build-এর জন্য ২৪ ঘণ্টা snooze persist।
              try {
                final SharedPreferences prefs =
                    await SharedPreferences.getInstance();
                await prefs.setInt('upd_snooze_build', build);
                await prefs.setInt(
                    'upd_snooze_at', DateTime.now().millisecondsSinceEpoch);
              } catch (_) {}
              if (c.mounted) Navigator.of(c).pop();
            },
            child: Text(tr('পরে', 'Later')),
          ),
          FilledButton(
            onPressed: () =>
                unawaited(_downloadUpdate(c, apkArm64, apkArm32, build)),
            child: Text(tr('এখনই আপডেট করো', 'Update now')),
          ),
        ],
      ),
    ),
  ).whenComplete(() => _updateDialogOpen = false);
}

Future<void> _downloadUpdate(
    BuildContext ctx, String apkArm64, String apkArm32, int build) async {
  if (_updateDownloadRunning) {
    if (ctx.mounted) {
      ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
          content: Text(tr(
              'আগের আপডেট download এখনো চলছে — শেষ হলে আবার চেষ্টা করো।',
              'The previous update download is still running — retry when it finishes.'))));
    }
    return;
  }
  _updateDownloadRunning = true;
  String url = _validApkUrl(apkArm64, _kApkArm64Url);
  // Fixed APK নামের পুরনো cache যাতে নতুন build-এর বদলে পুরনো
  // APK না দেয়: build নম্বর query-তে (workflow এখন versioned
  // নামেও APK তোলে, এটা তার ওপর বাড়তি সুরক্ষা)।
  if (!url.contains('?')) url = '$url?v=$build';
  try {
    final Map<String, Object?>? m =
        await _updateChannel.invokeMapMethod<String, Object?>('deviceSupport');
    final List<Object?> abis =
        (m?['abis'] as List<Object?>?) ?? const <Object?>[];
    if (abis.isNotEmpty &&
        !abis.contains('arm64-v8a') &&
        abis.contains('armeabi-v7a')) {
      url = _validApkUrl(apkArm32, _kApkArm32Url);
      if (!url.contains('?')) url = '$url?v=$build';
    } else if (abis.isNotEmpty &&
        !abis.contains('arm64-v8a') &&
        !abis.contains('armeabi-v7a')) {
      // ef: x86 ইত্যাদি অসমর্থিত ABI-তে arm APK দিয়ে install
      // fail নয় — স্পষ্ট বার্তা।
      _updateDownloadRunning = false;
      if (ctx.mounted) {
        ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
            content: Text(tr(
                'এই ফোনের processor (${abis.join(', ')})-এর জন্য Examelia APK নেই — আপডেট করা যাবে না।',
                'No Examelia APK is available for this phone processor (${abis.join(', ')}).'))));
      }
      return;
    }
  } catch (_) {}
  if (!ctx.mounted) {
    _updateDownloadRunning = false;
    return;
  }
  int pct = -1;
  String failed = '';
  // eb: cancel পথ + ৩ মিনিট timeout — আগে progress loop
  // চিরকাল চলত, dialog বন্ধের কোনো পথ ছিল না (native
  // download আটকে গেলে app-ই আটকে থাকত)।
  bool cancelled = false;
  final DateTime deadline = DateTime.now().add(const Duration(minutes: 3));
  // ff M16: progress ValueNotifier-এ — dialog অন্য পথে
  // বন্ধ হলে defunct StateSetter-এ throw নয়।
  final ValueNotifier<(int, String)> progress =
      ValueNotifier<(int, String)>((pct, failed));
  void pushProgress() {
    try {
      progress.value = (pct, failed);
    } catch (_) {}
  }

  unawaited(showDialog<void>(
    context: ctx,
    barrierDismissible: false,
    builder: (BuildContext c) => ValueListenableBuilder<(int, String)>(
      valueListenable: progress,
      builder: (BuildContext c, (int, String) v, Widget? _) {
        final int pct = v.$1;
        final String failed = v.$2;
        return PopScope(
          canPop: failed.isNotEmpty || cancelled,
          child: AlertDialog(
            title: Text(tr('আপডেট download হচ্ছে', 'Downloading update')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                LinearProgressIndicator(
                    value: pct < 0 ? null : (pct / 100).clamp(0.0, 1.0)),
                const SizedBox(height: 12),
                Text(
                  failed.isNotEmpty
                      ? failed
                      : pct < 0
                          ? tr('শুরু হচ্ছে…', 'Starting…')
                          : '$pct%',
                ),
              ],
            ),
            actions: <Widget>[
              if (failed.isNotEmpty)
                TextButton(
                  onPressed: () => Navigator.pop(c),
                  child: Text(tr('বন্ধ করো', 'Close')),
                )
              else
                TextButton(
                  onPressed: () {
                    cancelled = true;
                    // ef: native cancel চেষ্টা (channel-এ method
                    // না থাকলে ব্যর্থ হবে, তখন watcher retry
                    // আটকে রাখবে যতক্ষণ native শেষ না হয়)।
                    unawaited(() async {
                      try {
                        await _updateChannel
                            .invokeMethod<void>('cancelUpdateDownload');
                      } catch (_) {}
                    }());
                    unawaited(_watchUpdateDownloadEnd());
                    Navigator.pop(c);
                  },
                  child: Text(tr('বাতিল করো', 'Cancel')),
                ),
            ],
          ),
        );
      },
    ),
  ).whenComplete(progress.dispose));
  try {
    await _updateChannel.invokeMethod<void>(
      'downloadAndInstallApk',
      <String, String>{'url': url},
    );
  } catch (_) {
    if (cancelled) return;
    _updateDownloadRunning = false;
    failed = tr('Download শুরু হয়নি (UDL0)', 'Download did not start (UDL0)');
    pushProgress();
    return;
  }
  while (true) {
    if (cancelled) return;
    if (DateTime.now().isAfter(deadline)) {
      failed = tr(
        'Download-এ অনেক সময় লাগছে (৩ মিনিট)। ইন্টারনেট দেখে আবার "এখনই আপডেট করো" চাপো।',
        'Download is taking too long (3 minutes). Check internet and tap "Update now" again.',
      );
      pushProgress();
      // ef: native এখনো চলতে পারে — শেষ না হলে retry নয়।
      unawaited(_watchUpdateDownloadEnd());
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (cancelled) return;
    try {
      final Map<String, Object?>? r = await _updateChannel
          .invokeMapMethod<String, Object?>('updateProgress');
      if (r == null) break;
      final int? rawPct = (r['pct'] as num?)?.toInt();
      if (rawPct != null) pct = rawPct.clamp(0, 100);
      final String st = '${r['state']}';
      if (st == 'installing' || st == 'done') break;
      if (cancelled) return;
      if (st == 'error') {
        _updateDownloadRunning = false;
        failed = tr(
          'Download/install হয়নি (${r['code']})। আবার "এখনই আপডেট করো" চাপো।',
          'Download/install failed (${r['code']}). Tap "Update now" again.',
        );
        pushProgress();
        return;
      }
      pushProgress();
    } catch (_) {
      if (cancelled) return;
      _updateDownloadRunning = false;
      failed = tr('Download হয়নি (UDL1)', 'Download failed (UDL1)');
      pushProgress();
      return;
    }
  }
  _updateDownloadRunning = false;
  // Installer খুলেছে; progress dialog বন্ধ, required popup থাকে
  // (install শেষে নতুন app খুললে build মিলে popup আর আসবে না)।
  if (!cancelled && ctx.mounted) {
    Navigator.of(ctx, rootNavigator: true).pop();
  }
}
