import 'dart:async';

// O firebase_auth também tem uma classe AuthProvider: escondemos a dele
import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'package:flutter/foundation.dart';

import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';

/// Estado de autenticação da app: quem está ligado e se há um pedido a decorrer.
/// Os erros (AuthException / BookServiceException) sobem até ao ecrã.
class AuthProvider extends ChangeNotifier {
  AuthProvider(this._service, this._firestore) {
    _user = _service.currentUser;
    _subscription = _service.userChanges.listen((user) {
      _user = user;
      notifyListeners();
    });
  }

  final AuthService _service;
  final FirestoreService _firestore;
  late final StreamSubscription<User?> _subscription;

  User? _user;
  bool _isLoading = false;

  User? get user => _user;
  AppUser? get appUser => _user == null ? null : AppUser.fromFirebaseUser(_user!);
  bool get isSignedIn => _user != null;
  bool get isLoading => _isLoading;
  Stream<User?> get authStateChanges => _service.authStateChanges;

  Future<void> signIn(String email, String password) => _run(() async {
    await _service.signInWithEmail(email, password);
    await _syncProfile();
  });

  Future<void> register(String name, String email, String password) =>
      _run(() async {
        await _service.signUpWithEmail(
          name: name,
          email: email,
          password: password,
        );
        await _syncProfile();
      });

  Future<void> signInWithGoogle() => _run(() async {
    final credential = await _service.signInWithGoogle();
    if (credential != null) await _syncProfile(); // null = cancelou
  });

  Future<void> sendPasswordReset(String email) =>
      _run(() => _service.sendPasswordReset(email));

  Future<void> signOut() => _service.signOut();

  // ------------------------------------------------------------ PERFIL

  /// Muda o nome na conta (Firebase Auth) e no perfil (Firestore).
  Future<void> updateDisplayName(String name) => _run(() async {
    await _service.updateDisplayName(name);
    final userId = _service.currentUser?.uid;
    if (userId != null) {
      await _firestore.updateUserProfile(
        userId,
        {'displayName': name.trim()},
      );
    }
    _refreshUser();
  });

  Future<void> resendVerificationEmail() =>
      _run(_service.sendEmailVerification);

  /// Atualiza os dados da conta (ex.: se o email já foi verificado).
  Future<void> reloadUser() async {
    await _service.reloadUser();
    _refreshUser();
  }

  void _refreshUser() {
    _user = _service.currentUser;
    notifyListeners();
  }

  /// Guarda o perfil em users/{uid}. Se falhar (ex.: sem rede),
  /// o login continua válido: o perfil é atualizado na próxima vez.
  Future<void> _syncProfile() async {
    final user = _service.currentUser;
    if (user == null) return;

    try {
      await _firestore.saveUserProfile(
        userId: user.uid,
        displayName: user.displayName,
        email: user.email,
        photoUrl: user.photoURL,
        // 'password' (email) ou 'google.com'
        provider: user.providerData.isNotEmpty
            ? user.providerData.first.providerId
            : 'password',
      );
    } catch (e) {
      debugPrint('Could not save user profile: $e');
    }
  }

  /// Liga o indicador de carregamento durante a operação, mesmo se falhar.
  Future<void> _run(Future<void> Function() action) async {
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