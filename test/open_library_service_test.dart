import 'dart:convert';

import 'package:book_tracker/services/open_library_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Serviço com um cliente falso que devolve sempre a mesma resposta.
OpenLibraryService _serviceReturning(String body, {int status = 200}) {
  return OpenLibraryService(
    client: MockClient((request) async => http.Response(body, status)),
  );
}

void main() {
  test('parses results and skips entries without a title', () async {
    final service = _serviceReturning(
      jsonEncode({
        'docs': [
          {
            'title': 'The Hobbit',
            'author_name': ['J.R.R. Tolkien'],
            'number_of_pages_median': 310,
            'cover_i': 123,
            'first_publish_year': 1937,
          },
          {
            'author_name': ['No Title'],
          }, // sem título: ignorado
          {'title': 'Untitled Draft'}, // sem autor nem páginas
        ],
      }),
    );

    final results = await service.searchBooks('hobbit');

    expect(results, hasLength(2));
    expect(results[0].title, 'The Hobbit');
    expect(results[0].authorText, 'J.R.R. Tolkien');
    expect(results[0].pages, 310);
    expect(
      results[0].coverUrl(),
      'https://covers.openlibrary.org/b/id/123-M.jpg',
    );
    expect(results[1].authorText, '');
    expect(results[1].pages, isNull);
    expect(results[1].coverUrl(), isNull);
  });

  test('empty query returns no results without calling the API', () async {
    var called = false;
    final service = OpenLibraryService(
      client: MockClient((_) async {
        called = true;
        return http.Response('{}', 200);
      }),
    );

    expect(await service.searchBooks('   '), isEmpty);
    expect(called, isFalse);
  });

  test('HTTP error becomes a friendly OpenLibraryException', () {
    final service = _serviceReturning('Server error', status: 503);
    expect(service.searchBooks('hobbit'), throwsA(isA<OpenLibraryException>()));
  });

  test('invalid JSON becomes a friendly OpenLibraryException', () {
    final service = _serviceReturning('<html>not json</html>');
    expect(service.searchBooks('hobbit'), throwsA(isA<OpenLibraryException>()));
  });

  test('network failure becomes a friendly OpenLibraryException', () {
    final service = OpenLibraryService(
      client: MockClient((_) => throw http.ClientException('No internet')),
    );
    expect(service.searchBooks('hobbit'), throwsA(isA<OpenLibraryException>()));
  });
}
