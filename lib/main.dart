// Examelia — offline question set maker & practice app.
// Login/signup নেই, internet লাগবে না। বইয়ের উত্তর যেখানে আছে সেখানে দেখা যায়।

import 'package:flutter/material.dart';

import 'screens.dart';
import 'store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Store.instance.load();
  runApp(const ExameliaApp());
}

class ExameliaApp extends StatelessWidget {
  const ExameliaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Examelia',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: kBg,
        colorScheme: ColorScheme.fromSeed(
          seedColor: kIndigo,
          primary: kIndigo,
          secondary: kAmber,
          surface: Colors.white,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: kIndigo,
          foregroundColor: Colors.white,
          elevation: 0,
          titleTextStyle: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: kBorder),
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: kIndigo,
            foregroundColor: Colors.white,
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
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: kBorder),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: kBorder),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: kAmber, width: 2),
          ),
        ),
      ),
      home: const Shell(),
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
    if (mounted) setState(() => _tab = exameliaTab.value);
  }

  @override
  Widget build(BuildContext context) {
    final bool wide = MediaQuery.of(context).size.width >= 900;
    const List<String> labels = <String>[
      'হোম',
      'সেট বানাও',
      'প্র্যাকটিস',
      'সেভ করা',
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text.rich(
          TextSpan(
            children: <InlineSpan>[
              TextSpan(text: 'Exam'),
              TextSpan(
                text: 'elia',
                style: TextStyle(color: kAmber),
              ),
            ],
          ),
        ),
        actions: wide
            ? List<Widget>.generate(
                labels.length,
                (int i) => TextButton(
                  onPressed: () {
                    exameliaTab.value = i;
                    setState(() => _tab = i);
                  },
                  child: Text(
                    labels[i],
                    style: TextStyle(
                      color: _tab == i ? kAmber : Colors.white,
                      fontWeight: _tab == i ? FontWeight.w800 : FontWeight.w500,
                      fontSize: 15,
                    ),
                  ),
                ),
              )
            : null,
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
              backgroundColor: Colors.white,
              indicatorColor: const Color(0xFFFFF1D6),
              onDestinationSelected: (int i) {
                exameliaTab.value = i;
                setState(() => _tab = i);
              },
              destinations: const <NavigationDestination>[
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home, color: kIndigo),
                  label: 'হোম',
                ),
                NavigationDestination(
                  icon: Icon(Icons.playlist_add_outlined),
                  selectedIcon: Icon(Icons.playlist_add, color: kIndigo),
                  label: 'সেট বানাও',
                ),
                NavigationDestination(
                  icon: Icon(Icons.school_outlined),
                  selectedIcon: Icon(Icons.school, color: kIndigo),
                  label: 'প্র্যাকটিস',
                ),
                NavigationDestination(
                  icon: Icon(Icons.folder_outlined),
                  selectedIcon: Icon(Icons.folder, color: kIndigo),
                  label: 'সেভ করা',
                ),
              ],
            ),
    );
  }
}
