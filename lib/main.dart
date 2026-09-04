import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'splashscreen.dart';
import 'login_page.dart';
import 'register_page.dart';
import 'dashboard_page.dart' show NeighbourlyPage;
import 'services/fcm_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  // Set navigator key for FCM notifications
  FcmService.navigatorKey = MyApp.navigatorKey;
  await FcmService.instance.init();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  // Navigator key for FCM notification navigation
  static final navigatorKey = GlobalKey<NavigatorState>();

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Neighborly',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFf29a36),
          brightness: Brightness.light,
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFf29a36),
          brightness: Brightness.dark,
        ).copyWith(
          surface: const Color.fromARGB(255, 255, 255, 255),
          surfaceContainer: const Color(0xFF261A0D),
          surfaceContainerHigh: const Color(0xFF332213),
          surfaceContainerHighest: const Color(0xFF3E2A18),
        ),
        scaffoldBackgroundColor: const Color(0xFF1A1208),
        cardColor: const Color(0xFF261A0D),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF1A1208),
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: true,
          surfaceTintColor: Colors.transparent,
          titleTextStyle: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.15,
          ),
        ),
        navigationBarTheme: NavigationBarThemeData(
          iconTheme: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return const IconThemeData(color: Color(0xFFf29a36));
            }
            return const IconThemeData(color: Color(0x80FFFFFF));
          }),
          labelTextStyle: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return const TextStyle(
                color: Color(0xFFf29a36),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              );
            }
            return const TextStyle(color: Color(0x66FFFFFF), fontSize: 11);
          }),
        ),
      ),
      themeMode: ThemeMode.dark,
      navigatorKey: MyApp.navigatorKey,
      home: const SplashScreen(),
      routes: {
        '/login': (context) => const LoginPage(),
        '/register': (context) => const RegisterPage(),
        '/dashboard': (context) {
          // Check if we have arguments to set the initial tab
          final args = ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
          final initialTab = args?['initialTab'] as int? ?? 1;
          return NeighbourlyPage(initialTab: initialTab);
        },
      },
    );
  }
}

