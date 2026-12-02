import 'package:flutter/material.dart';
import 'data/api.dart';
import 'data/owner_controller.dart';
import 'ui/owner_app.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  const defaultOrigin = String.fromEnvironment('CLINCH_API_URL',
      defaultValue: 'http://127.0.0.1:8787');
  final origin = args
          .where((arg) => arg.startsWith('--api-origin='))
          .map((arg) => arg.substring('--api-origin='.length))
          .firstOrNull ??
      defaultOrigin;
  const firebaseApiKey = String.fromEnvironment('CLINCH_FIREBASE_API_KEY');
  const firebaseFunctionUrl =
      String.fromEnvironment('CLINCH_FIREBASE_FUNCTION_URL');
  const firebaseReceiptFunctionUrl =
      String.fromEnvironment('CLINCH_RECEIPT_FUNCTION_URL');
  const firebaseAuthEmulatorUrl =
      String.fromEnvironment('CLINCH_FIREBASE_AUTH_EMULATOR_URL');
  const firebasePrimaryAuth =
      bool.fromEnvironment('CLINCH_PRIMARY_AUTH_FIREBASE', defaultValue: false);
  runApp(ClinchApp(
      controller: OwnerController(
    Api(origin),
    firebaseApiKey: firebaseApiKey,
    firebaseFunctionUrl: firebaseFunctionUrl,
    firebaseReceiptFunctionUrl: firebaseReceiptFunctionUrl,
    firebaseAuthEmulatorUrl:
        firebaseAuthEmulatorUrl.isEmpty ? null : firebaseAuthEmulatorUrl,
    firebasePrimaryAuth: firebasePrimaryAuth,
  )));
}
