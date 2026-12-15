import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'firebase_options.dart';
import 'providers/auth_provider.dart';
import 'providers/books_provider.dart';
import 'screens/auth/auth_gate.dart';
import 'services/auth_service.dart';
import 'services/firestore_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Uma única instância partilhada pelos dois providers
  final firestoreService = FirestoreService();

  runApp(
    // Os providers ficam acima da app inteira para todos os ecrãs lhes acederem
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => AuthProvider(AuthService(), firestoreService),
        ),
        // ProxyProvider: sempre que o AuthProvider muda (entra/sai alguém),
        // passa o novo uid ao BooksProvider.
        ChangeNotifierProxyProvider<AuthProvider, BooksProvider>(
          create: (_) => BooksProvider(firestoreService),
          update: (_, auth, books) => books!..updateUser(auth.user?.uid),
        ),
      ],
      child: const BookTrackerApp(),
    ),
  );
}

class BookTrackerApp extends StatelessWidget {
  const BookTrackerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Book Tracker',
      debugShowCheckedModeBanner: false,
      theme: _buildTheme(Brightness.light),
      darkTheme: _buildTheme(Brightness.dark),
      themeMode: ThemeMode.system, // segue o modo claro/escuro do telemóvel
      home: const AuthGate(),
    );
  }

  /// Tema único para a app inteira (cores, campos de texto, cartões).
  static ThemeData _buildTheme(Brightness brightness) {
    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: Colors.indigo,
        brightness: brightness,
      ),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
      ),
      cardTheme: const CardThemeData(margin: EdgeInsets.symmetric(vertical: 4)),
    );
  }
}