import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'firebase_options.dart';
import 'providers/auth_provider.dart';
import 'providers/books_provider.dart';
import 'providers/settings_provider.dart';
import 'screens/auth/auth_gate.dart';
import 'services/auth_service.dart';
import 'services/firestore_service.dart';
import 'services/storage_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Uma única instância partilhada pelos providers
  final firestoreService = FirestoreService();

  runApp(
    // Os providers ficam acima da app inteira para todos os ecrãs lhes acederem
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => AuthProvider(AuthService(), firestoreService),
        ),
        // ProxyProviders: sempre que o AuthProvider muda (entra/sai alguém),
        // passam o novo uid aos providers que dependem do utilizador.
        ChangeNotifierProxyProvider<AuthProvider, BooksProvider>(
          create: (_) => BooksProvider(firestoreService, StorageService()),          update: (_, auth, books) => books!..updateUser(auth.user?.uid),
        ),
        ChangeNotifierProxyProvider<AuthProvider, SettingsProvider>(
          create: (_) => SettingsProvider(firestoreService),
          update: (_, auth, settings) => settings!..updateUser(auth.user?.uid),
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
    // O tema escolhido nas definições (sistema, claro ou escuro)
    final themeMode = context.watch<SettingsProvider>().themeMode;

    return MaterialApp(
      title: 'Book Tracker',
      debugShowCheckedModeBanner: false,
      // Sem o efeito de "esticar" quando se chega ao fim de uma lista
      scrollBehavior: const MaterialScrollBehavior().copyWith(overscroll: false),
      theme: _buildTheme(Brightness.light),
      darkTheme: _buildTheme(Brightness.dark),
      themeMode: themeMode,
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