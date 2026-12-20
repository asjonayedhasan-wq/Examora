// Examelia — question set maker & practice app.
// সবার login লাগে (Supabase); প্রথম login-এর পর cache করা প্রশ্ন offline চলবে।

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'auth_screens.dart';
import 'i18n.dart';
import 'auth_service.dart';
import 'author_screens.dart';
import 'screens.dart';
import 'store.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  ErrorWidget.builder = (FlutterErrorDetails details) => const Material(
        child: Center(child: Text('একটু সমস্যা হয়েছে, app আবার খোলো।')),
      );
  // আগে screen, পরে loading: Store/Auth-এর কোনোটা আটকে গেলে বা
  // error হলেও সাদা screen হবে না, loading screen দেখাবে।
  runApp(const ExameliaApp());
  unawaited(_boot());
}

Future<void> _boot() async {
  // Cache আর session পাশাপাশি: Home/বই local data থেকে সঙ্গে
  // সঙ্গে, প্রশ্ন background-এ sync হয় — network-এর অপেক্ষা নয়।
  unawaited(AuthController.instance.loadCachedSignedIn());
  unawaited(() async {
    try {
      await Store.instance.load().timeout(const Duration(seconds: 20));
    } catch (_) {}
  }());
  try {
    await AuthController.instance.init();
  } catch (_) {
    // একবার fail হলে আবার চেষ্টা; session থাকলে logout দেখাবে না।
    try {
      await AuthController.instance.init();
    } catch (_) {
      AuthController.instance.markBootFailed();
    }
  }
}

class ExameliaApp extends StatelessWidget {
  const ExameliaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Store.instance,
      builder: (BuildContext context, Widget? child) {
        final AppPalette pal = currentPalette;
        return MaterialApp(
          title: 'Examelia',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            useMaterial3: true,
            // English: Times-ধাঁচের Liberation Serif; বাংলা glyph
            // এতে নেই বলে Hind Siliguri fallback-এ সুন্দর বাংলায় আসে।
            fontFamily: 'LiberationSerif',
            fontFamilyFallback: const <String>[
              'SolaimanLipi',
              'HindSiliguri',
              'serif'
            ],
            brightness: pal.brightness,
            scaffoldBackgroundColor: pal.bg,
            colorScheme: ColorScheme.fromSeed(
              seedColor: pal.primary,
              brightness: pal.brightness,
              primary: pal.primary,
              secondary: pal.amber,
              surface: pal.surface,
            ),
            appBarTheme: AppBarTheme(
              backgroundColor: pal.appBar,
              foregroundColor: Colors.white,
              elevation: 0,
              titleTextStyle: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            cardTheme: CardThemeData(
              color: pal.surface,
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: pal.border),
              ),
            ),
            elevatedButtonTheme: ElevatedButtonThemeData(
              style: ElevatedButton.styleFrom(
                backgroundColor: pal.primary,
                foregroundColor: pal.brightness == Brightness.dark
                    ? const Color(0xFF0B2B33)
                    : Colors.white,
                minimumSize: const Size.fromHeight(50),
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            inputDecorationTheme: InputDecorationTheme(
              filled: true,
              fillColor: pal.surface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: pal.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: pal.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: pal.amber, width: 2),
              ),
            ),
          ),
          builder: (BuildContext context, Widget? child) {
            final MediaQueryData mq = MediaQuery.of(context);
            return MediaQuery(
              data: mq.copyWith(
                textScaler: TextScaler.linear(Store.instance.fontScale),
              ),
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: AnimatedBuilder(
            animation: AuthController.instance,
            builder: (BuildContext context, Widget? child) {
              switch (AuthController.instance.phase) {
                case AuthPhase.loading:
                  // আগের login cache থাকলে Home সঙ্গে সঙ্গে (offline-ও);
                  // না থাকলে loading।
                  return AuthController.instance.cachedSignedIn
                      ? const Shell()
                      : const AuthLoadingScreen();
                case AuthPhase.setupNeeded:
                  return const SetupNeededScreen();
                case AuthPhase.signedOut:
                  return const AuthScreen();
                case AuthPhase.needsProfileSetup:
                  return const ProfileSetupScreen();
                case AuthPhase.signedIn:
                  return const Shell();
              }
            },
          ),
        );
      },
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;

  // ব্যাক বাটন: আগের tab/function-এ ধাপে ধাপে ফেরা।
  // ভেতরের screen (Navigator.push) আগের মতোই এক ধাপ করে pop হয়;
  // tab বদলালে আগের tab এই history-তে থাকে, ব্যাকে সেখানে ফেরে।
  // একদম হোমে পৌঁছালে পরপর দুইবার ব্যাক চাপলে তবেই app বন্ধ হয়।
  final List<int> _tabHistory = <int>[];
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _syncingTab = false;
  DateTime? _lastHomeBackAt;

  @override
  void initState() {
    super.initState();
    exameliaTab.addListener(_onTabRequest);
  }

  @override
  void dispose() {
    exameliaTab.removeListener(_onTabRequest);
    super.dispose();
  }

  void _onTabRequest() {
    if (_syncingTab || !mounted) return;
    _selectTab(exameliaTab.value);
  }

  void _selectTab(int i, {bool record = true}) {
    if (i == _tab) return;
    if (record && (_tabHistory.isEmpty || _tabHistory.last != _tab)) {
      _tabHistory.add(_tab);
      if (_tabHistory.length > 30) _tabHistory.removeAt(0);
    }
    _lastHomeBackAt = null;
    setState(() => _tab = i);
    if (exameliaTab.value != i) {
      _syncingTab = true;
      exameliaTab.value = i;
      _syncingTab = false;
    }
  }

  void _handleBack() {
    final ScaffoldState? scaffold = _scaffoldKey.currentState;
    if (scaffold != null && scaffold.isDrawerOpen) {
      scaffold.closeDrawer();
      return;
    }
    if (_tabHistory.isNotEmpty) {
      final int prev = _tabHistory.removeLast();
      _selectTab(prev, record: false);
      return;
    }
    if (_tab != 0) {
      _selectTab(0, record: false);
      return;
    }
    final DateTime now = DateTime.now();
    if (_lastHomeBackAt != null &&
        now.difference(_lastHomeBackAt!) < const Duration(seconds: 2)) {
      SystemNavigator.pop();
      return;
    }
    _lastHomeBackAt = now;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            tr('আবার ব্যাক চাপলে app বন্ধ হবে', 'Press back again to exit'),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final bool wide = MediaQuery.of(context).size.width >= 900;
    final List<String> labels = <String>[
      tr('হোম', 'Home'),
      tr('সেট বানাও', 'Make set'),
      tr('প্র্যাকটিস', 'Practice'),
      tr('সেভ করা', 'Saved'),
    ];
    const List<IconData> icons = <IconData>[
      Icons.home,
      Icons.playlist_add_check,
      Icons.school,
      Icons.folder_special,
    ];
    return PopScope<void>(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, void result) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        key: _scaffoldKey,
        drawer: AnimatedBuilder(
          animation: AuthController.instance,
          builder: (BuildContext context, Widget? child) => buildAppDrawer(
            context,
            () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const AuthorDashboardScreen(),
              ),
            ),
          ),
        ),
        appBar: AppBar(
          // Home ছাড়া অন্য tab/function-এ থাকলে বাঁয়ে back button:
          // এক ধাপ করে আগের tab/function, শেষে Home। Home-এ শুধু মেনু।
          leading: _tab != 0
              ? IconButton(
                  tooltip: tr('পেছনে', 'Back'),
                  icon: const Icon(Icons.arrow_back),
                  onPressed: _handleBack,
                )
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
                  color: kAmber,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.check,
                  color: Color(0xFF154E5A),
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
            // পরিচালনা: শুধু server-verified author login-এ,
            // Make/Practiceসহ সব tab-এর ওপরে। সাধারণ user দেখবে না।
            AnimatedBuilder(
              animation: AuthController.instance,
              builder: (BuildContext context, Widget? child) =>
                  AuthController.instance.isAuthor
                      ? TextButton.icon(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const AuthorDashboardScreen(),
                            ),
                          ),
                          icon: const Icon(Icons.admin_panel_settings,
                              size: 18, color: Colors.white),
                          label: Text(tr('পরিচালনা', 'Management'),
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800)),
                        )
                      : const SizedBox.shrink(),
            ),
            if (_tab != 0)
              Builder(
                builder: (BuildContext context) => IconButton(
                  tooltip: tr('মেনু', 'Menu'),
                  icon: const Icon(Icons.menu),
                  onPressed: () => Scaffold.of(context).openDrawer(),
                ),
              ),
            if (wide)
              ...List<Widget>.generate(
                labels.length,
                (int i) => TextButton.icon(
                  onPressed: () => _selectTab(i),
                  icon: Icon(
                    icons[i],
                    size: 18,
                    color: _tab == i ? kAmber : Colors.white,
                  ),
                  label: Text(
                    labels[i],
                    style: TextStyle(
                      color: _tab == i ? kAmber : Colors.white,
                      fontWeight: _tab == i ? FontWeight.w800 : FontWeight.w500,
                      fontSize: 15,
                    ),
                  ),
                ),
              ),
            IconButton(
              tooltip: tr('প্রশ্ন খুঁজো', 'Search questions'),
              icon: const Icon(Icons.search),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const SearchScreen()),
                );
              },
            ),
            IconButton(
              tooltip: 'Settings',
              icon: const Icon(Icons.settings),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SettingsScreen(),
                  ),
                );
              },
            ),
          ],
        ),
        body: IndexedStack(
          index: _tab,
          children: const <Widget>[
            HomeTab(),
            SetTab(),
            PracticeTab(),
            SavedTab(),
          ],
        ),
        bottomNavigationBar: wide
            ? null
            : NavigationBar(
                selectedIndex: _tab,
                backgroundColor: kSurface,
                indicatorColor: kAmberSoft,
                onDestinationSelected: _selectTab,
                destinations: <NavigationDestination>[
                  NavigationDestination(
                    icon: const Icon(Icons.home_outlined),
                    selectedIcon: Icon(Icons.home, color: kPrimary),
                    label: tr('হোম', 'Home'),
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.playlist_add_outlined),
                    selectedIcon: Icon(
                      Icons.playlist_add_check,
                      color: kPrimary,
                    ),
                    label: tr('সেট বানাও', 'Make set'),
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.school_outlined),
                    selectedIcon: Icon(Icons.school, color: kPrimary),
                    label: tr('প্র্যাকটিস', 'Practice'),
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.folder_outlined),
                    selectedIcon: Icon(Icons.folder_special, color: kPrimary),
                    label: tr('সেভ করা', 'Saved'),
                  ),
                ],
              ),
      ),
    );
  }
}
