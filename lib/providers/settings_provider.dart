import 'dart:async';

import 'package:flutter/material.dart';

import '../services/firestore_service.dart';

/// Preferências do utilizador (por agora, o tema), guardadas em
/// users/{uid}/settings/preferences para o acompanharem em qualquer telemóvel.
class SettingsProvider extends ChangeNotifier {
  SettingsProvider(this._service);

  final FirestoreService _service;

  String? _userId;
  StreamSubscription<Map<String, dynamic>>? _subscription;
  bool _disposed = false;

  ThemeMode _themeMode = ThemeMode.system;
  ThemeMode get themeMode => _themeMode;

  /// Chamado pelo ProxyProvider (main.dart) sempre que o AuthProvider muda.
  void updateUser(String? userId) {
    if (userId == _userId) return;
    _userId = userId;

    // Deixa de ouvir as preferências do utilizador anterior
    _subscription?.cancel();
    _subscription = null;
    _themeMode = ThemeMode.system;

    if (userId != null) {
      _subscription = _service.watchSettings(userId).listen(
            (data) {
          _themeMode = _parseThemeMode(data['themeMode']);
          notifyListeners();
        },
        onError: (Object e) => debugPrint('Could not load settings: $e'),
      );
    }

    // Isto corre durante um build: adia o aviso para logo a seguir
    Future.microtask(() {
      if (!_disposed) notifyListeners();
    });
  }

  /// Muda o tema logo (sem esperar pelo servidor) e grava no Firestore.
  /// Se a gravação falhar, volta ao tema anterior.
  Future<void> setThemeMode(ThemeMode mode) async {
    if (mode == _themeMode) return;
    final previous = _themeMode;
    _themeMode = mode;
    notifyListeners();

    final userId = _userId;
    if (userId == null) return;

    try {
      await _service.updateSettings(userId, {'themeMode': mode.name});
    } on BookServiceException catch (e) {
      if (e.isOffline) return; // fica guardado e sincroniza depois
      _themeMode = previous;
      notifyListeners();
      rethrow;
    }
  }

  static ThemeMode _parseThemeMode(Object? value) {
    return ThemeMode.values.firstWhere(
          (mode) => mode.name == value,
      orElse: () => ThemeMode.system,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _subscription?.cancel();
    super.dispose();
  }
}