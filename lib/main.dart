import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:firebase_core/firebase_core.dart' show Firebase;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart' show FirebaseFunctions;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, UncontrolledProviderScope;
import 'package:intl/date_symbol_data_local.dart';
import 'firebase_options.dart';
import 'app.dart';

late final ProviderContainer appContainer;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('tr');
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Connect to Firebase emulators in development
  if (_shouldUseEmulators()) {
    await _connectToEmulators();
  }

  appContainer = ProviderContainer();
  runApp(
    UncontrolledProviderScope(
      container: appContainer,
      child: const BillFlowApp(),
    ),
  );
}

bool _shouldUseEmulators() {
  // Use emulators in debug mode or when explicitly enabled via dart-define
  const bool fromDartDefine = bool.fromEnvironment('BILLFLOW_USE_EMULATOR');
  return fromDartDefine || kDebugMode;
}

Future<void> _connectToEmulators() async {
  // Auth emulator
  await FirebaseAuth.instance.useAuthEmulator('127.0.0.1', 9099);

  // Firestore emulator
  FirebaseFirestore.instance.useFirestoreEmulator('127.0.0.1', 8080);

  // Functions emulator
  FirebaseFunctions.instance.useFunctionsEmulator('127.0.0.1', 5001);

  debugPrint('🔧 Connected to Firebase emulators');
}
