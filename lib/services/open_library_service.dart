import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/open_library_book.dart';
import 'api_cache.dart';

/// Erro da API com uma mensagem já pronta para mostrar ao utilizador.
/// `isNotFound` distingue "não existe" (ex.: ISBN desconhecido) de uma falha.
class OpenLibraryException implements Exception {
  final String message;
  final bool isNotFound;

  const OpenLibraryException(this.message, {this.isNotFound = false});

  @override
  String toString() => message;
}

/// Acesso à Open Library (https://openlibrary.org/developers).
/// API pública e gratuita, sem chave.
///
/// Endpoints usados:
///   /search.json          pesquisa por título, autor ou ISBN
///   /isbn/{isbn}.json     livro a partir do ISBN (código de barras)
///   /authors/{id}.json    nome de um autor
///   /works/{id}.json      descrição e assuntos de uma obra
///   /subjects/{nome}.json livros de um assunto (sugestões)
class OpenLibraryService {
  /// O `client` e a `cache` podem ser trocados nos testes.
  OpenLibraryService({http.Client? client, ApiCache? cache})
      : _client = client ?? http.Client(),
        _cache = cache ?? ApiCache();

  final http.Client _client;
  final ApiCache _cache;

  static const Duration _timeout = Duration(seconds: 10);

  // Só pedimos os campos que usamos: a resposta fica muito mais pequena.
  static const String _searchFields =
      'key,title,author_name,number_of_pages_median,cover_i,'
      'first_publish_year,isbn';

  /// Género da app → assunto da Open Library (usado nas sugestões).
  static const Map<String, String> _genreSubjects = {
    'Fiction': 'fiction',
    'Non-fiction': 'nonfiction',
    'Fantasy': 'fantasy',
    'Science Fiction': 'science_fiction',
    'Mystery': 'mystery_and_detective_stories',
    'Romance': 'romance',
    'Biography': 'biography',
    'History': 'history',
    'Self-help': 'self-help',
    'Technology': 'computers',
    'Other': 'fiction',
  };

  // ------------------------------------------------------------ PESQUISA

  /// Procura livros por título, autor ou ISBN.
  Future<List<OpenLibraryBook>> searchBooks(
      String query, {
        int limit = 15,
      }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];

    final data = await _getJson(
      Uri.https('openlibrary.org', '/search.json', {
        'q': trimmed,
        'limit': '$limit',
        'fields': _searchFields,
      }),
    );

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

  // ---------------------------------------------------------------- ISBN

  /// Procura um livro pelo ISBN (lido do código de barras).
  /// Devolve null se a Open Library não conhecer esse ISBN.
  Future<OpenLibraryBook?> findByIsbn(String isbn) async {
    final clean = isbn.replaceAll(RegExp(r'[^0-9Xx]'), '').toUpperCase();
    if (clean.length != 10 && clean.length != 13) {
      throw const OpenLibraryException('That does not look like a valid ISBN.');
    }

    final Object? edition;
    try {
      edition = await _getJson(Uri.https('openlibrary.org', '/isbn/$clean.json'));
    } on OpenLibraryException catch (e) {
      if (e.isNotFound) return null;
      rethrow;
    }

    if (edition is! Map<String, dynamic>) {
      throw const OpenLibraryException('Open Library sent an unexpected response.');
    }
    final title = edition['title'];
    if (title is! String || title.trim().isEmpty) return null;

    // A edição aponta para a obra, que tem a descrição e (às vezes) os autores
    final workKey = _firstKey(edition['works']);

    // Os autores vêm só como chaves; tentamos na edição e depois na obra
    var authorKeys = _keysFrom(edition['authors']);
    if (authorKeys.isEmpty && workKey != null) {
      authorKeys = await _authorKeysOfWork(workKey);
    }

    final authors = <String>[];
    for (final key in authorKeys.take(2)) {
      final name = await _authorName(key);
      if (name != null) authors.add(name);
    }

    // A lista de capas pode ter -1 (capa removida)
    final covers = edition['covers'];
    final coverId = covers is List
        ? covers.whereType<num>().map((c) => c.toInt()).firstWhere(
          (c) => c > 0,
      orElse: () => 0,
    )
        : 0;

    return OpenLibraryBook(
      title: title.trim(),
      authors: authors,
      pages: (edition['number_of_pages'] as num?)?.toInt(),
      coverId: coverId > 0 ? coverId : null,
      workKey: workKey,
      isbn: clean,
    );
  }

  // ------------------------------------------------------------ DETALHES

  /// Descrição e assuntos de uma obra.
  Future<OpenLibraryWorkDetails> getWorkDetails(String workKey) async {
    final data = await _getJson(Uri.https('openlibrary.org', '$workKey.json'));
    if (data is! Map<String, dynamic>) {
      throw const OpenLibraryException('Open Library sent an unexpected response.');
    }
    return OpenLibraryWorkDetails.fromJson(data);
  }

  // ----------------------------------------------------------- SUGESTÕES

  /// Livros do mesmo género, para descobrir novas leituras.
  /// `excludeTitle` tira da lista o próprio livro.
  Future<List<OpenLibraryBook>> getSimilarBooks(
      String genre, {
        String? excludeTitle,
        int limit = 10,
      }) async {
    final subject = _genreSubjects[genre] ?? 'fiction';
    final data = await _getJson(
      Uri.https('openlibrary.org', '/subjects/$subject.json', {
        'limit': '${limit + 1}', // +1 para compensar o livro excluído
      }),
    );

    if (data is! Map<String, dynamic> || data['works'] is! List) {
      return []; // assunto sem livros: não é um erro
    }

    final exclude = excludeTitle?.toLowerCase();
    return (data['works'] as List)
        .whereType<Map<String, dynamic>>()
        .map(OpenLibraryBook.fromSubjectJson)
        .whereType<OpenLibraryBook>()
        .where((book) => book.title.toLowerCase() != exclude)
        .take(limit)
        .toList();
  }

  // ------------------------------------------------------------- AUTORES

  Future<String?> _authorName(String authorKey) async {
    try {
      final data = await _getJson(Uri.https('openlibrary.org', '$authorKey.json'));
      if (data is Map<String, dynamic> && data['name'] is String) {
        return data['name'] as String;
      }
    } on OpenLibraryException catch (e) {
      // Sem o nome de um autor, o resto do livro ainda é útil
      debugPrint('Could not load author $authorKey: ${e.message}');
    }
    return null;
  }

  Future<List<String>> _authorKeysOfWork(String workKey) async {
    try {
      final work = await _getJson(Uri.https('openlibrary.org', '$workKey.json'));
      if (work is Map<String, dynamic> && work['authors'] is List) {
        // Na obra, cada autor vem como {"author": {"key": "/authors/..."}}
        return (work['authors'] as List)
            .whereType<Map<String, dynamic>>()
            .map((entry) => entry['author'])
            .whereType<Map<String, dynamic>>()
            .map((author) => author['key'])
            .whereType<String>()
            .toList();
      }
    } on OpenLibraryException catch (e) {
      debugPrint('Could not load work $workKey: ${e.message}');
    }
    return [];
  }

  /// Lê uma lista do tipo [{"key": "..."}] e devolve as chaves.
  static List<String> _keysFrom(Object? list) {
    if (list is! List) return [];
    return list
        .whereType<Map<String, dynamic>>()
        .map((item) => item['key'])
        .whereType<String>()
        .toList();
  }

  static String? _firstKey(Object? list) {
    final keys = _keysFrom(list);
    return keys.isEmpty ? null : keys.first;
  }

  // ---------------------------------------------------- REDE E CACHE

  /// Faz um GET e devolve o JSON já descodificado, passando pela cache:
  /// 1. Se houver uma resposta recente guardada, usa-a (não vai à rede).
  /// 2. Senão, pede à API e guarda a resposta.
  /// 3. Se a rede falhar, usa a resposta guardada mesmo que seja antiga.
  Future<Object?> _getJson(Uri uri) async {
    final cacheKey = uri.toString();

    final fresh = await _cache.read(cacheKey);
    if (fresh != null) return _decode(fresh);

    try {
      final body = await _fetch(uri);
      await _cache.write(cacheKey, body);
      return _decode(body);
    } on OpenLibraryException catch (e) {
      if (!e.isNotFound) {
        final stale = await _cache.read(cacheKey, allowStale: true);
        if (stale != null) {
          debugPrint('Offline: using cached response for $uri');
          return _decode(stale);
        }
      }
      rethrow;
    }
  }

  /// O pedido HTTP em si, com todos os erros traduzidos.
  Future<String> _fetch(Uri uri) async {
    final http.Response response;
    try {
      response = await _client
          .get(
        uri,
        // A Open Library pede que as apps se identifiquem.
        // No browser não é possível mudar o User-Agent.
        headers: kIsWeb ? null : {'User-Agent': 'BookTracker/2.0'},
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

    switch (response.statusCode) {
      case 200:
        return response.body;
      case 404:
        throw const OpenLibraryException(
          'Not found on Open Library.',
          isNotFound: true,
        );
      case 429:
      // Limite de pedidos da API: o utilizador só tem de esperar um pouco
        throw const OpenLibraryException(
          'Open Library is receiving too many requests. '
              'Please wait a few seconds and try again.',
        );
      default:
        debugPrint('Open Library HTTP ${response.statusCode}: ${response.body}');
        throw OpenLibraryException(
          'Open Library is unavailable right now '
              '(error ${response.statusCode}). Please try again later.',
        );
    }
  }

  Object? _decode(String body) {
    try {
      return jsonDecode(body);
    } on FormatException {
      throw const OpenLibraryException('Open Library sent an invalid response.');
    }
  }

  /// Fecha a ligação HTTP. Chamado no dispose do ecrã que criou o serviço.
  void dispose() => _client.close();
}