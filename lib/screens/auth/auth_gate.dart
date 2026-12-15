// O firebase_auth também tem uma classe AuthProvider: escondemos a dele
import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../home/book_list_screen.dart';
import 'login_screen.dart';

/// Mostra o login ou a biblioteca conforme haja sessão iniciada.
/// Como o Firebase guarda a sessão, ao reabrir a app entra logo na biblioteca.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  // Guardado uma vez: se fosse criado em cada build, o StreamBuilder recomeçava
  late final Stream<User?> _authStream =
      context.read<AuthProvider>().authStateChanges;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: _authStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        return snapshot.hasData ? const BookListScreen() : const LoginScreen();
      },
    );
  }
}