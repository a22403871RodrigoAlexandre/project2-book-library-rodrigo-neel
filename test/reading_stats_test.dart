import 'package:book_tracker/models/book.dart';
import 'package:book_tracker/models/reading_stats.dart';
import 'package:flutter_test/flutter_test.dart';

/// Cria um livro de teste só com os campos que interessam.
Book _book({
  ReadingStatus status = ReadingStatus.wantToRead,
  int pages = 100,
  int rating = 0,
  String genre = 'Fiction',
}) {
  final now = DateTime(2026, 1, 1);
  return Book(
    title: 'Title',
    author: 'Author',
    genre: genre,
    pages: pages,
    status: status,
    rating: rating,
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  test('empty list gives zeroed stats', () {
    final stats = ReadingStats.fromBooks([]);

    expect(stats.totalBooks, 0);
    expect(stats.pagesRead, 0);
    expect(stats.averageRating, isNull);
    expect(stats.favoriteGenre, isNull);
    expect(stats.fraction(ReadingStatus.completed), 0);
  });

  test('counts statuses, pages read, average rating and top genre', () {
    final stats = ReadingStats.fromBooks([
      _book(status: ReadingStatus.completed, pages: 300, rating: 4),
      _book(status: ReadingStatus.completed, pages: 200, rating: 5),
      _book(status: ReadingStatus.reading, pages: 999, genre: 'Fantasy'),
      _book(genre: 'Fantasy'),
      _book(genre: 'Fantasy'),
    ]);

    expect(stats.totalBooks, 5);
    expect(stats.count(ReadingStatus.completed), 2);
    expect(stats.count(ReadingStatus.reading), 1);
    expect(stats.count(ReadingStatus.wantToRead), 2);
    // Só os completos contam para as páginas lidas
    expect(stats.pagesRead, 500);
    // Livros sem rating (0) não entram na média
    expect(stats.averageRating, 4.5);
    expect(stats.ratedBooks, 2);
    expect(stats.favoriteGenre, 'Fantasy');
    expect(stats.fraction(ReadingStatus.completed), 0.4);
  });
}
