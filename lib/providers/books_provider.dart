import 'package:flutter/foundation.dart';

import 'dart:io';
import '../services/storage_service.dart';
import '../models/book.dart';
import '../services/firestore_service.dart';
import '../models/reading_session.dart';

/// Opções de ordenação da lista.
enum BookSort {
  recent('Recently updated'),
  title('Title (A–Z)'),
  author('Author (A–Z)'),
  rating('Highest rated');

  const BookSort(this.label);

  final String label;
}

/// Estado partilhado entre ecrãs: utilizador atual, filtro de estado,
/// pesquisa, ordenação e operações CRUD.
class BooksProvider extends ChangeNotifier {
  BooksProvider(this._service, this._storage);

  final FirestoreService _service;
  final StorageService _storage;

  String? _userId; // null = ninguém com sessão iniciada
  bool _disposed = false;

  ReadingStatus? _statusFilter; // null = mostrar todos
  String _searchQuery = '';
  BookSort _sort = BookSort.recent;

  // O stream é guardado e só recriado quando o filtro ou o utilizador muda.
  // Se fosse criado a cada build, o StreamBuilder voltava a "carregar" sempre.
  Stream<List<Book>> _booksStream = Stream.value(const <Book>[]);

  ReadingStatus? get statusFilter => _statusFilter;
  String get searchQuery => _searchQuery;
  BookSort get sort => _sort;
  Stream<List<Book>> get booksStream => _booksStream;
  bool get hasActiveFilters => _statusFilter != null || _searchQuery.isNotEmpty;

  // ------------------------------------------------------- UTILIZADOR

  /// Chamado pelo ProxyProvider (main.dart) sempre que o AuthProvider muda.
  void updateUser(String? userId) {
    if (userId == _userId) return;
    _userId = userId;

    // Outro utilizador: não herda os filtros do anterior
    _statusFilter = null;
    _searchQuery = '';
    _sort = BookSort.recent;
    _booksStream = _streamFor(null);

    // Isto corre durante um build, onde não se pode notificar:
    // adia o aviso para logo a seguir ao build terminar.
    Future.microtask(() {
      if (!_disposed) notifyListeners();
    });
  }

  Stream<List<Book>> _streamFor(ReadingStatus? status) {
    final userId = _userId;
    if (userId == null) return Stream.value(const <Book>[]);
    return _service.watchBooks(userId, status: status);
  }

  /// O uid atual; usado nas escritas, que exigem sessão iniciada.
  String get _currentUserId {
    final userId = _userId;
    if (userId == null) {
      throw const BookServiceException('Please sign in again.');
    }
    return userId;
  }

  // ------------------------------------------------- FILTROS E PESQUISA

  /// Filtro por estado: feito no Firestore com `where`.
  void setStatusFilter(ReadingStatus? status) {
    if (status == _statusFilter) return;
    _statusFilter = status;
    _booksStream = _streamFor(status);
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

  // -------------------------------------------------------------- CRUD
  // Os ecrãs chamam estes métodos sem saber o uid: o provider trata disso.
  // Os erros (BookServiceException) sobem até ao ecrã, que os mostra.

  Stream<Book?> watchBook(String id) {
    final userId = _userId;
    if (userId == null) return Stream.value(null);
    return _service.watchBook(userId, id);
  }

  // Para as estatísticas: todos os livros, ignorando o filtro da lista
  Stream<List<Book>> watchAllBooks() => _streamFor(null);

  Stream<List<Book>> watchRecentBooks({int limit = 5}) {
    final userId = _userId;
    if (userId == null) return Stream.value(const <Book>[]);
    return _service.watchRecentBooks(userId, limit: limit);
  }

  Future<String> addBook(Book book) => _service.addBook(_currentUserId, book);

  Future<void> updateBook(Book book) =>
      _service.updateBook(_currentUserId, book);

  /// Apaga o livro (e as sessões) no Firestore e depois as fotos no Storage.
  Future<void> deleteBook(String id) async {
    final userId = _currentUserId;
    await _service.deleteBook(userId, id);
    // Limpeza das fotos: se falhar, o livro já foi apagado na mesma
    await _storage.deleteBookFolder(userId, id);
  }

  // ------------------------------------------------------------ STORAGE

  String newBookId() => _service.newBookId(_currentUserId);

  Future<String> uploadCover(
      String bookId,
      File file, {
        void Function(double progress)? onProgress,
      }) {
    return _storage.uploadBookCover(
      userId: _currentUserId,
      bookId: bookId,
      file: file,
      onProgress: onProgress,
    );
  }

  /// Apaga uma imagem do Storage (ignora capas que vêm da Open Library).
  Future<void> deleteImage(String url) => _storage.deleteByUrl(url);

  // ------------------------------------------------- SESSÕES DE LEITURA

  Stream<List<ReadingSession>> watchSessions(String bookId) {
    final userId = _userId;
    if (userId == null) return Stream.value(const <ReadingSession>[]);
    return _service.watchSessionsForBook(userId, bookId);
  }

  Future<void> logReadingSession(
      String bookId, {
        required int endPage,
        required int minutes,
      }) {
    return _service.logReadingSession(
      userId: _currentUserId,
      bookId: bookId,
      endPage: endPage,
      minutes: minutes,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}