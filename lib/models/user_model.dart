import 'package:firebase_auth/firebase_auth.dart';

/// Dados do utilizador que a app mostra, independentes do Firebase.
/// Os ecrãs usam isto em vez do `User` do Firebase diretamente.
class AppUser {
  final String uid;
  final String? displayName;
  final String? email;
  final String? photoUrl;
  final String provider; // 'password' ou 'google.com'
  final bool emailVerified;
  final DateTime? createdAt;
  final DateTime? lastSignInAt;

  const AppUser({
    required this.uid,
    required this.displayName,
    required this.email,
    required this.photoUrl,
    required this.provider,
    required this.emailVerified,
    required this.createdAt,
    required this.lastSignInAt,
  });

  factory AppUser.fromFirebaseUser(User user) {
    return AppUser(
      uid: user.uid,
      displayName: user.displayName,
      email: user.email,
      photoUrl: user.photoURL,
      provider: user.providerData.isNotEmpty
          ? user.providerData.first.providerId
          : 'password',
      emailVerified: user.emailVerified,
      createdAt: user.metadata.creationTime,
      lastSignInAt: user.metadata.lastSignInTime,
    );
  }

  bool get isGoogle => provider == 'google.com';

  String get providerLabel => isGoogle ? 'Google' : 'Email & password';

  /// Nome a mostrar: o nome, ou o início do email se não houver nome.
  String get nameOrEmail {
    final name = displayName?.trim() ?? '';
    if (name.isNotEmpty) return name;
    return email?.split('@').first ?? 'Reader';
  }

  /// Iniciais para o avatar quando não há fotografia (ex.: "RA").
  String get initials {
    final parts = nameOrEmail.split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }
}