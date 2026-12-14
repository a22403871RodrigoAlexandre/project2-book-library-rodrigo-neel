import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/open_library_book.dart';

/// Erro da API com uma mensagem já pronta para mostrar ao utilizador.
class OpenLibraryException implements Exception {
  final String message;

  const OpenLibraryException(this.message);

  @override
  String toString() => message;
}

/// Pesquisa de livros na Open Library (https://openlibrary.org/developers).
/// API pública e gratuita, sem chave.
class OpenLibraryService {
  /// O `client` pode ser trocado nos testes por um MockClient.
  OpenLibraryService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const Duration _timeout = Duration(seconds: 10);

  // Só pedimos os campos que usamos: a resposta fica muito mais pequena.
  static const String _fields =
      'title,author_name,number_of_pages_median,cover_i,first_publish_year';

  /// Procura livros por título, autor ou ISBN.
  Future<List<OpenLibraryBook>> searchBooks(
    String query, {
    int limit = 15,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];

    final uri = Uri.https('openlibrary.org', '/search.json', {
      'q': trimmed,
      'limit': '$limit',
      'fields': _fields,
    });

    final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            // A Open Library pede que as apps se identifiquem.
            // No browser não é possível mudar o User-Agent.
            headers: kIsWeb ? null : {'User-Agent': 'BookTracker/1.0'},
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw const OpenLibraryException(
        'Open Library took too long to respond. Please try again.',
      );
    } on http.ClientException catch (e) {
      // Sem internet, DNS falhou, ligação recusada...
      debugPrint('Open Library network error: $e');
      throw const OpenLibraryException(
        'Could not reach Open Library. Check your internet connection.',
      );
    }

    if (response.statusCode != 200) {
      debugPrint('Open Library HTTP ${response.statusCode}: ${response.body}');
      throw OpenLibraryException(
        'Open Library is unavailable right now '
        '(error ${response.statusCode}). Please try again later.',
      );
    }

    return _parseResults(response.body);
  }

  List<OpenLibraryBook> _parseResults(String body) {
    final Object? data;
    try {
      data = jsonDecode(body);
    } on FormatException {
      throw const OpenLibraryException(
        'Open Library sent an invalid response.',
      );
    }

    if (data is! Map<String, dynamic> || data['docs'] is! List) {
      throw const OpenLibraryException(
        'Open Library sent an unexpected response.',
      );
    }

    return (data['docs'] as List)
        .whereType<Map<String, dynamic>>()
        .map(OpenLibraryBook.fromJson)
        .whereType<OpenLibraryBook>() // descarta os que vieram sem título
        .toList();
  }

  /// Fecha a ligação HTTP. Chamado no dispose do ecrã que criou o serviço.
  void dispose() => _client.close();
}
