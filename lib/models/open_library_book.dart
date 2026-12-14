/// Um resultado da pesquisa da Open Library (só os campos que a app usa).
/// Não é guardado no Firestore: serve apenas para preencher o formulário.
class OpenLibraryBook {
  final String title;
  final List<String> authors;
  final int? pages; // nem todos os livros têm número de páginas
  final int? coverId;
  final int? firstPublishYear;

  const OpenLibraryBook({
    required this.title,
    required this.authors,
    this.pages,
    this.coverId,
    this.firstPublishYear,
  });

  /// Lê um item da lista `docs` da resposta.
  /// Usa casts com `as?` para um campo com formato inesperado não rebentar;
  /// devolve null se nem sequer houver título.
  static OpenLibraryBook? fromJson(Map<String, dynamic> json) {
    final title = json['title'];
    if (title is! String || title.trim().isEmpty) return null;

    final rawAuthors = json['author_name'];
    final authors = rawAuthors is List
        ? rawAuthors.whereType<String>().toList()
        : <String>[];

    return OpenLibraryBook(
      title: title.trim(),
      authors: authors,
      pages: (json['number_of_pages_median'] as num?)?.toInt(),
      coverId: (json['cover_i'] as num?)?.toInt(),
      firstPublishYear: (json['first_publish_year'] as num?)?.toInt(),
    );
  }

  /// Autores em texto: no máximo 2, para caber no campo do formulário.
  String get authorText => authors.take(2).join(', ');

  /// URL da capa. Tamanhos: S (pequena), M (média), L (grande).
  String? coverUrl({String size = 'M'}) => coverId == null
      ? null
      : 'https://covers.openlibrary.org/b/id/$coverId-$size.jpg';
}
