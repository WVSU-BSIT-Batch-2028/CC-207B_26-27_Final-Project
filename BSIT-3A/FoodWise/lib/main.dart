import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'foodwise_theme.dart';
import 'screens/auth/splash_screen.dart';
import 'screens/auth/reset_password_screen.dart';

const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabasePublishableKey = String.fromEnvironment(
  'SUPABASE_PUBLISHABLE_KEY',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (supabaseUrl.isEmpty || supabasePublishableKey.isEmpty) {
    throw Exception(
      'Missing Supabase configuration. Provide SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY.',
    );
  }

  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: supabasePublishableKey,
  );

  runApp(const FoodWiseApp());
}

class FoodWiseApp extends StatefulWidget {
  const FoodWiseApp({super.key});

  @override
  State<FoodWiseApp> createState() => _FoodWiseAppState();
}

class _FoodWiseAppState extends State<FoodWiseApp> {
  final _navigator = GlobalKey<NavigatorState>();
  StreamSubscription<AuthState>? _auth;
  bool _recoveryOpen = false;

  @override
  void initState() {
    super.initState();
    _auth = Supabase.instance.client.auth.onAuthStateChange.listen((state) {
      if (state.event == AuthChangeEvent.signedOut) _recoveryOpen = false;
      if (state.event != AuthChangeEvent.passwordRecovery || _recoveryOpen) {
        return;
      }
      _recoveryOpen = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _navigator.currentState?.pushAndRemoveUntil(
          MaterialPageRoute<void>(builder: (_) => const ResetPasswordScreen()),
          (_) => false,
        );
      });
      WidgetsBinding.instance.scheduleFrame();
    });
  }

  @override
  void dispose() {
    _auth?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigator,
      debugShowCheckedModeBanner: false,
      title: 'FoodWise',
      theme: FoodWiseTheme.light,
      home: const SplashScreen(),
    );
  }
}
