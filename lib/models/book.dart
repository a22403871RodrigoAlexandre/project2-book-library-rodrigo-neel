import 'package:cloud_firestore/cloud_firestore.dart';

/// Estado de leitura de um livro.
/// `value` é o que fica guardado no Firestore; `label` é o que aparece na app.
enum ReadingStatus {
  wantToRead('want_to_read', 'Want to read'),
  reading('reading', 'Reading'),
  completed('completed', 'Completed');

  const ReadingStatus(this.value, this.label);

  final String value;
  final String label;

  /// Converte o texto guardado no Firestore de volta para o enum.
  /// Se vier um valor desconhecido, assume "want to read" em vez de rebentar.
  static ReadingStatus fromValue(String? value) {
    return ReadingStatus.values.firstWhere(
      (status) => status.value == value,
      orElse: () => ReadingStatus.wantToRead,
    );
  }
}

/// Géneros disponíveis no formulário (evita valores escritos à mão).
const List<String> kGenres = [
  'Fiction',
  'Non-fiction',
  'Fantasy',
  'Science Fiction',
  'Mystery',
  'Romance',
  'Biography',
  'History',
  'Self-help',
  'Technology',
  'Other',
];

class Book {
  final String? id; // null enquanto o livro ainda não foi gravado
  final String title;
  final String author;
  final String genre;
  final int pages;
  final ReadingStatus status;
  final int rating; // 0 = sem rating, 1 a 5 estrelas
  final String notes;
  final String? coverUrl; // vem da Open Library (opcional)
  final DateTime createdAt;
  final DateTime updatedAt;

  const Book({
    this.id,
    required this.title,
    required this.author,
    required this.genre,
    required this.pages,
    required this.status,
    this.rating = 0,
    this.notes = '',
    this.coverUrl,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Cria um Book a partir de um documento do Firestore.
  /// Todos os campos têm valor por defeito para um documento incompleto
  /// não fazer a app rebentar.
  factory Book.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};

    return Book(
      id: doc.id,
      title: data['title'] as String? ?? '',
      author: data['author'] as String? ?? '',
      genre: data['genre'] as String? ?? 'Other',
      pages: (data['pages'] as num?)?.toInt() ?? 0,
      status: ReadingStatus.fromValue(data['status'] as String?),
      rating: (data['rating'] as num?)?.toInt() ?? 0,
      notes: data['notes'] as String? ?? '',
      coverUrl: data['coverUrl'] as String?,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      updatedAt: (data['updatedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  /// Converte o Book para o formato que o Firestore guarda.
  /// O id não vai aqui: é o nome do documento, não um campo.
  Map<String, dynamic> toFirestore() {
    return {
      'title': title,
      'author': author,
      'genre': genre,
      'pages': pages,
      'status': status.value,
      'rating': rating,
      'notes': notes,
      'coverUrl': coverUrl,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  /// Devolve uma cópia com alguns campos alterados (usado ao editar).
  Book copyWith({
    String? title,
    String? author,
    String? genre,
    int? pages,
    ReadingStatus? status,
    int? rating,
    String? notes,
    String? coverUrl,
    DateTime? updatedAt,
  }) {
    return Book(
      id: id,
      title: title ?? this.title,
      author: author ?? this.author,
      genre: genre ?? this.genre,
      pages: pages ?? this.pages,
      status: status ?? this.status,
      rating: rating ?? this.rating,
      notes: notes ?? this.notes,
      coverUrl: coverUrl ?? this.coverUrl,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
