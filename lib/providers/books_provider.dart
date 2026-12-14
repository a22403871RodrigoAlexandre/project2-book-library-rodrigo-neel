import 'package:flutter/foundation.dart';

import '../models/book.dart';
import '../services/firestore_service.dart';

/// Opções de ordenação da lista.
enum BookSort {
  recent('Recently updated'),
  title('Title (A–Z)'),
  author('Author (A–Z)'),
  rating('Highest rated');

  const BookSort(this.label);

  final String label;
}

/// Estado partilhado entre ecrãs: filtro de estado, pesquisa, ordenação
/// e operações CRUD.
class BooksProvider extends ChangeNotifier {
  BooksProvider(this._service) {
    _booksStream = _service.watchBooks();
  }

  final FirestoreService _service;

  ReadingStatus? _statusFilter; // null = mostrar todos
  String _searchQuery = '';
  BookSort _sort = BookSort.recent;

  // O stream é guardado e só recriado quando o filtro muda.
  // Se fosse criado a cada build, o StreamBuilder voltava a "carregar" sempre.
  late Stream<List<Book>> _booksStream;

  ReadingStatus? get statusFilter => _statusFilter;
  String get searchQuery => _searchQuery;
  BookSort get sort => _sort;
  Stream<List<Book>> get booksStream => _booksStream;
  bool get hasActiveFilters => _statusFilter != null || _searchQuery.isNotEmpty;

  /// Filtro por estado: feito no Firestore com `where`.
  void setStatusFilter(ReadingStatus? status) {
    if (status == _statusFilter) return;
    _statusFilter = status;
    _booksStream = _service.watchBooks(status: status);
    notifyListeners();
  }

  void setSearchQuery(String query) {
    final normalized = query.trim().toLowerCase();
    if (normalized == _searchQuery) return;
    _searchQuery = normalized;
    notifyListeners();
  }

  void setSort(BookSort sort) {
    if (sort == _sort) return;
    _sort = sort;
    notifyListeners();
  }

  /// Aplica a pesquisa e a ordenação aos livros vindos do Firestore.
  ///
  /// As duas são feitas na app:
  /// - o Firestore não suporta pesquisa por "contém texto";
  /// - ordenar no Firestore distingue maiúsculas ("Zebra" antes de "apple")
  ///   e cada combinação filtro + ordenação precisaria de um índice novo.
  List<Book> applySearchAndSort(List<Book> books) {
    final result = _searchQuery.isEmpty
        ? List.of(books)
        : books
              .where(
                (book) =>
                    book.title.toLowerCase().contains(_searchQuery) ||
                    book.author.toLowerCase().contains(_searchQuery),
              )
              .toList();

    result.sort(_comparator(_sort));
    return result;
  }

  /// Regra de comparação para cada ordenação.
  /// Em caso de empate usa outro campo, para a ordem ser sempre a mesma.
  static int Function(Book, Book) _comparator(BookSort sort) {
    int byText(String a, String b) =>
        a.toLowerCase().compareTo(b.toLowerCase());

    switch (sort) {
      case BookSort.recent:
        return (a, b) => b.updatedAt.compareTo(a.updatedAt);
      case BookSort.title:
        return (a, b) {
          final result = byText(a.title, b.title);
          return result != 0 ? result : byText(a.author, b.author);
        };
      case BookSort.author:
        return (a, b) {
          final result = byText(a.author, b.author);
          return result != 0 ? result : byText(a.title, b.title);
        };
      case BookSort.rating:
        // Maior rating primeiro; livros sem rating (0) ficam no fim
        return (a, b) {
          final result = b.rating.compareTo(a.rating);
          return result != 0 ? result : byText(a.title, b.title);
        };
    }
  }

  // Operações CRUD: os erros (BookServiceException) sobem até ao ecrã,
  // que é quem os mostra ao utilizador.
  Stream<Book?> watchBook(String id) => _service.watchBook(id);

  // Para as estatísticas: todos os livros, ignorando o filtro da lista
  Stream<List<Book>> watchAllBooks() => _service.watchBooks();
  Stream<List<Book>> watchRecentBooks({int limit = 5}) =>
      _service.watchRecentBooks(limit: limit);

  Future<String> addBook(Book book) => _service.addBook(book);
  Future<void> updateBook(Book book) => _service.updateBook(book);
  Future<void> deleteBook(String id) => _service.deleteBook(id);
}
