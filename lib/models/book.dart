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
  final int currentPage; // última página lida (0 = ainda não começou)
  final ReadingStatus status;
  final int rating; // 0 = sem rating, 1 a 5 estrelas
  final String notes;
  final String? coverUrl; // da Open Library ou, mais tarde, do Storage
  final String? isbn; // do código de barras ou da Open Library
  final String? workKey; // id da obra na Open Library, ex.: "/works/OL82563W"
  final DateTime createdAt;
  final DateTime updatedAt;

  const Book({
    this.id,
    required this.title,
    required this.author,
    required this.genre,
    required this.pages,
    this.currentPage = 0,
    required this.status,
    this.rating = 0,
    this.notes = '',
    this.coverUrl,
    this.isbn,
    this.workKey,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Cria um Book a partir de um documento do Firestore.
  /// Todos os campos têm valor por defeito para um documento incompleto
  /// não fazer a app rebentar (ex.: livros antigos sem currentPage).
  factory Book.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};

    return Book(
      id: doc.id,
      title: data['title'] as String? ?? '',
      author: data['author'] as String? ?? '',
      genre: data['genre'] as String? ?? 'Other',
      pages: (data['pages'] as num?)?.toInt() ?? 0,
      currentPage: (data['currentPage'] as num?)?.toInt() ?? 0,
      status: ReadingStatus.fromValue(data['status'] as String?),
      rating: (data['rating'] as num?)?.toInt() ?? 0,
      notes: data['notes'] as String? ?? '',
      coverUrl: data['coverUrl'] as String?,
      isbn: data['isbn'] as String?,
      workKey: data['workKey'] as String?,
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
      // Se as páginas forem reduzidas ao editar, a página atual acompanha
      'currentPage': _safeCurrentPage,
      'status': status.value,
      'rating': rating,
      'notes': notes,
      'coverUrl': coverUrl,
      'isbn': isbn,
      'workKey': workKey,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  /// Devolve uma cópia com alguns campos alterados.
  Book copyWith({
    String? title,
    String? author,
    String? genre,
    int? pages,
    int? currentPage,
    ReadingStatus? status,
    int? rating,
    String? notes,
    String? coverUrl,
    String? isbn,
    String? workKey,
    DateTime? updatedAt,
  }) {
    return Book(
      id: id,
      title: title ?? this.title,
      author: author ?? this.author,
      genre: genre ?? this.genre,
      pages: pages ?? this.pages,
      currentPage: currentPage ?? this.currentPage,
      status: status ?? this.status,
      rating: rating ?? this.rating,
      notes: notes ?? this.notes,
      coverUrl: coverUrl ?? this.coverUrl,
      isbn: isbn ?? this.isbn,
      workKey: workKey ?? this.workKey,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// A página atual sempre entre 0 e o número de páginas.
  int get _safeCurrentPage {
    if (currentPage < 0) return 0;
    if (currentPage > pages) return pages;
    return currentPage;
  }

  /// Páginas lidas. Um livro marcado como lido conta como lido até ao fim,
  /// mesmo que nunca se tenham registado sessões.
  int get pagesRead =>
      status == ReadingStatus.completed ? pages : _safeCurrentPage;

  /// Progresso de 0.0 a 1.0, para a barra de progresso.
  double get progress => pages == 0 ? 0 : pagesRead / pages;
}