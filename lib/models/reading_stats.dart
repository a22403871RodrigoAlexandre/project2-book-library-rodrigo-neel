import 'book.dart';

/// Estatísticas calculadas a partir da lista de livros.
/// Não depende do Firestore nem do Flutter, por isso é fácil de testar.
class ReadingStats {
  final int totalBooks;
  final Map<ReadingStatus, int> countByStatus;
  final int pagesRead; // soma das páginas dos livros completos
  final double? averageRating; // null se nenhum livro tiver rating
  final int ratedBooks;
  final String? favoriteGenre; // género com mais livros (null se vazio)

  const ReadingStats({
    required this.totalBooks,
    required this.countByStatus,
    required this.pagesRead,
    required this.averageRating,
    required this.ratedBooks,
    required this.favoriteGenre,
  });

  factory ReadingStats.fromBooks(List<Book> books) {
    // Começa todos os estados a 0 para aparecerem mesmo sem livros
    final countByStatus = {
      for (final status in ReadingStatus.values) status: 0,
    };
    final countByGenre = <String, int>{};
    var pagesRead = 0;
    var ratingSum = 0;
    var ratedBooks = 0;

    for (final book in books) {
      countByStatus[book.status] = countByStatus[book.status]! + 1;
      countByGenre[book.genre] = (countByGenre[book.genre] ?? 0) + 1;

      if (book.status == ReadingStatus.completed) pagesRead += book.pages;

      // rating 0 = sem rating: não entra na média
      if (book.rating > 0) {
        ratingSum += book.rating;
        ratedBooks++;
      }
    }

    String? favoriteGenre;
    var maxCount = 0;
    countByGenre.forEach((genre, count) {
      if (count > maxCount) {
        maxCount = count;
        favoriteGenre = genre;
      }
    });

    return ReadingStats(
      totalBooks: books.length,
      countByStatus: countByStatus,
      pagesRead: pagesRead,
      averageRating: ratedBooks == 0 ? null : ratingSum / ratedBooks,
      ratedBooks: ratedBooks,
      favoriteGenre: favoriteGenre,
    );
  }

  int count(ReadingStatus status) => countByStatus[status] ?? 0;

  /// Fração (0 a 1) de livros neste estado, para as barras de progresso.
  double fraction(ReadingStatus status) =>
      totalBooks == 0 ? 0 : count(status) / totalBooks;
}
