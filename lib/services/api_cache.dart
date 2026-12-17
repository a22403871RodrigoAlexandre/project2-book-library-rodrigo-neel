import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Cache local das respostas da API, guardada no telemóvel.
///
/// - Poupa pedidos: a mesma pesquisa dentro de 24 h não vai à rede.
/// - Funciona offline: sem internet, devolve a última resposta guardada,
///   mesmo que já seja antiga.
///
/// Se a cache falhar ou encravar, os erros são ignorados: a app continua
/// a funcionar, só sem cache. Nunca pode bloquear um pedido.
class ApiCache {
  ApiCache({this.maxAge = const Duration(hours: 24)});

  final Duration maxAge;

  static const String _prefix = 'api_cache:';
  static const Duration _opTimeout = Duration(seconds: 2);

  Future<SharedPreferences?> _prefs() async {
    try {
      return await SharedPreferences.getInstance().timeout(_opTimeout);
    } catch (e) {
      debugPrint('API cache unavailable: $e');
      return null;
    }
  }

  /// Devolve a resposta guardada para `key`, ou null se não houver.
  /// Com `allowStale: true` aceita respostas com mais de 24 h (modo offline).
  Future<String?> read(String key, {bool allowStale = false}) async {
    final prefs = await _prefs();
    if (prefs == null) return null;

    try {
      final raw = prefs.getString('$_prefix$key');
      if (raw == null) return null;

      final entry = jsonDecode(raw) as Map<String, dynamic>;
      final savedAt =
      DateTime.fromMillisecondsSinceEpoch(entry['savedAt'] as int);
      final isFresh = DateTime.now().difference(savedAt) <= maxAge;
      if (!isFresh && !allowStale) return null;
      return entry['body'] as String;
    } catch (_) {
      return null; // entrada estragada: trata como se não existisse
    }
  }

  /// Guarda a resposta com a hora atual.
  Future<void> write(String key, String body) async {
    final prefs = await _prefs();
    if (prefs == null) return;

    try {
      await prefs
          .setString(
        '$_prefix$key',
        jsonEncode({
          'savedAt': DateTime.now().millisecondsSinceEpoch,
          'body': body,
        }),
      )
          .timeout(_opTimeout);
    } catch (e) {
      debugPrint('Could not write API cache: $e');
    }
  }
}