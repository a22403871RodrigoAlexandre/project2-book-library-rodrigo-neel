import 'dart:async';

// O firebase_auth também tem uma classe AuthProvider: escondemos a dele
import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'package:flutter/foundation.dart';

import '../services/auth_service.dart';

/// Estado de autenticação da app: quem está ligado e se há um pedido a decorrer.
/// Os erros (AuthException) sobem até ao ecrã, que os mostra.
class AuthProvider extends ChangeNotifier {
  AuthProvider(this._service) {
    _user = _service.currentUser;
    _subscription = _service.userChanges.listen((user) {
      _user = user;
      notifyListeners();
    });
  }

  final AuthService _service;
  late final StreamSubscription<User?> _subscription;

  User? _user;
  bool _isLoading = false;

  User? get user => _user;
  bool get isSignedIn => _user != null;
  bool get isLoading => _isLoading;
  Stream<User?> get authStateChanges => _service.authStateChanges;

  Future<void> signIn(String email, String password) =>
      _run(() => _service.signInWithEmail(email, password));

  Future<void> register(String name, String email, String password) =>
      _run(() => _service.signUpWithEmail(
        name: name,
        email: email,
        password: password,
      ));

  Future<void> signInWithGoogle() => _run(_service.signInWithGoogle);

  Future<void> sendPasswordReset(String email) =>
      _run(() => _service.sendPasswordReset(email));

  Future<void> signOut() => _service.signOut();

  /// Liga o indicador de carregamento durante a operação, mesmo se falhar.
  Future<void> _run(Future<Object?> Function() action) async {
    _isLoading = true;
    notifyListeners();
    try {
      await action();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _subscription.cancel(); // liberta o listener do Firebase
    super.dispose();
  }
}