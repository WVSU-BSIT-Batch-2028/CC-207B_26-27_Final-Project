import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:websupark/config/firebase_config.dart';
import 'package:websupark/models/app_user.dart';
import 'package:websupark/repositories/auth_repository.dart';
import 'package:websupark/routes/app_router.dart';
import 'package:websupark/routes/app_routes.dart';
import 'package:websupark/screens/auth/login_screen.dart';
import 'package:websupark/services/app_services.dart';
import 'package:websupark/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (FirebaseConfig.isConfigured) {
    await Firebase.initializeApp(
      options: FirebaseConfig.options,
    );
  }

  runApp(const WebsuParkApp());
}

class WebsuParkApp extends StatefulWidget {
  const WebsuParkApp({super.key});

  @override
  State<WebsuParkApp> createState() => _WebsuParkAppState();
}

class _WebsuParkAppState extends State<WebsuParkApp> {
  late Future<AppUser?> _sessionFuture;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  void _restoreSession() {
    _sessionFuture = AppServices.auth.restoreSession();
  }

  void _retryRestoration() {
    setState(_restoreSession);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'WEBSUPARK',
      theme: AppTheme.light,
      routes: AppRouter.routes,
      home: FutureBuilder<AppUser?>(
        future: _sessionFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const _SessionLoadingScreen();
          }

          if (snapshot.hasError) {
            final error = snapshot.error;

            return _SessionErrorScreen(
              message: error is AuthException
                  ? error.message
                  : 'Unable to restore your session. Please try again.',
              onRetry: _retryRestoration,
            );
          }

          final user = snapshot.data;

          if (user == null) {
            return const LoginScreen();
          }

          final homeRoute = AppRoutes.homeForRole(user.role);
          final routeBuilder = AppRouter.routes[homeRoute];

          if (routeBuilder == null) {
            return const LoginScreen();
          }

          return Builder(
            builder: (context) => routeBuilder(context),
          );
        },
      ),
    );
  }
}

class _SessionLoadingScreen extends StatelessWidget {
  const _SessionLoadingScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Restoring your session...'),
          ],
        ),
      ),
    );
  }
}

class _SessionErrorScreen extends StatelessWidget {
  const _SessionErrorScreen({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.cloud_off_outlined,
                  size: 48,
                ),
                const SizedBox(height: 16),
                const Text(
                  'Session restoration failed',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  message,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: onRetry,
                  child: const Text('Try again'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}