import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Erro de autenticação com uma mensagem já pronta para o utilizador.
class AuthException implements Exception {
  final String message;
  const AuthException(this.message);

  @override
  String toString() => message;
}

/// Todas as operações de autenticação (email/password e Google).
class AuthService {
  AuthService({FirebaseAuth? auth, GoogleSignIn? googleSignIn})
      : _auth = auth ?? FirebaseAuth.instance,
        _googleSignIn = googleSignIn ?? GoogleSignIn();

  final FirebaseAuth _auth;
  final GoogleSignIn _googleSignIn;

  /// Emite quando alguém entra ou sai. Usado pelo AuthGate.
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  /// Como o anterior, mas também emite quando o perfil muda (ex.: nome).
  Stream<User?> get userChanges => _auth.userChanges();

  User? get currentUser => _auth.currentUser;

  Future<UserCredential> signUpWithEmail({
    required String name,
    required String email,
    required String password,
  }) {
    return _guard(() async {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = credential.user!;
      await user.updateDisplayName(name.trim());
      await user.reload(); // para o nome já vir certo no perfil do Firestore

      // Se o email de verificação falhar, a conta fica criada na mesma
      try {
        await user.sendEmailVerification();
      } catch (e) {
        debugPrint('Could not send verification email: $e');
      }
      return credential;
    });
  }

  Future<UserCredential> signInWithEmail(String email, String password) {
    return _guard(() => _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    ));
  }

  /// Devolve null se o utilizador fechar a janela do Google sem escolher conta.
  Future<UserCredential?> signInWithGoogle() {
    return _guard(() async {
      final googleUser = await _googleSignIn.signIn();
      if (googleUser == null) return null;

      // Troca a conta Google por uma credencial que o Firebase aceita
      final googleAuth = await googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      return _auth.signInWithCredential(credential);
    });
  }

  Future<void> sendPasswordReset(String email) {
    return _guard(() => _auth.sendPasswordResetEmail(email: email.trim()));
  }

  Future<void> signOut() async {
    // Sai também do Google, senão da próxima vez entra sem perguntar a conta
    try {
      await _googleSignIn.signOut();
    } catch (_) {
      // Não tinha sessão Google: não é um erro
    }
    await _auth.signOut();
  }
  /// Muda o nome mostrado na conta.
  Future<void> updateDisplayName(String name) {
    return _guard(() async {
      final user = _auth.currentUser;
      if (user == null) return;
      await user.updateDisplayName(name.trim());
      await user.reload();
    });
  }

  /// Volta a enviar o email de verificação.
  Future<void> sendEmailVerification() {
    return _guard(() async {
      await _auth.currentUser?.sendEmailVerification();
    });
  }

  /// Vai buscar ao servidor os dados mais recentes da conta
  /// (ex.: se o email já foi verificado entretanto).
  Future<void> reloadUser() {
    return _guard(() async {
      await _auth.currentUser?.reload();
    });
  }



  /// Corre uma operação e converte qualquer erro numa AuthException legível.
  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on FirebaseAuthException catch (e) {
      debugPrint('FirebaseAuth error [${e.code}]: ${e.message}');
      throw AuthException(_messageFor(e.code));
    } on PlatformException catch (e) {
      // Erros do plugin do Google (ex.: ApiException: 10 = SHA-1 em falta)
      debugPrint('Google Sign-In error [${e.code}]: ${e.message}');
      if (e.code == 'network_error') {
        throw const AuthException('No internet connection. Please try again.');
      }
      throw const AuthException('Google sign-in failed. Please try again.');
    } catch (e) {
      debugPrint('Unexpected auth error: $e');
      throw const AuthException('An unexpected error occurred. Please try again.');
    }
  }

  /// Traduz os códigos do Firebase em mensagens para o utilizador.
  static String _messageFor(String code) {
    switch (code) {
      case 'invalid-email':
        return 'That email address is not valid.';
      case 'user-disabled':
        return 'This account has been disabled.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
      // Mensagem igual nos 3 casos para não revelar se o email existe
        return 'Incorrect email or password.';
      case 'email-already-in-use':
        return 'An account already exists for that email.';
      case 'weak-password':
        return 'That password is too weak. Use at least 6 characters.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a moment and try again.';
      case 'network-request-failed':
        return 'No internet connection. Please try again.';
      case 'account-exists-with-different-credential':
        return 'This email is already registered with a different sign-in method.';
      case 'operation-not-allowed':
        return 'This sign-in method is not enabled.';
      default:
        return 'Authentication failed ($code). Please try again.';
    }
  }
}