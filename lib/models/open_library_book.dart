/// Um livro vindo da Open Library (pesquisa, ISBN ou sugestões).
/// Não é guardado no Firestore tal como está: serve para preencher o formulário.
class OpenLibraryBook {
  final String title;
  final List<String> authors;
  final int? pages; // nem todos os livros têm número de páginas
  final int? coverId;
  final int? firstPublishYear;

  /// Identificador da obra, ex.: "/works/OL82563W".
  /// Permite ir buscar a descrição e outros detalhes mais tarde.
  final String? workKey;

  /// Só preenchido quando o livro veio de uma procura por ISBN.
  final String? isbn;

  const OpenLibraryBook({
    required this.title,
    required this.authors,
    this.pages,
    this.coverId,
    this.firstPublishYear,
    this.workKey,
    this.isbn,
  });

  /// Lê um item da lista `docs` da pesquisa (/search.json).
  /// Usa verificações de tipo para um campo com formato inesperado não
  /// rebentar; devolve null se nem sequer houver título.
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
      workKey: json['key'] is String ? json['key'] as String : null,
      isbn: _pickIsbn(json['isbn']),
    );
  }

  /// A pesquisa devolve todos os ISBN de todas as edições:
  /// escolhemos o primeiro ISBN-13 (ou, se não houver, o primeiro de todos).
  static String? _pickIsbn(Object? list) {
    if (list is! List) return null;
    final isbns = list.whereType<String>().toList();
    if (isbns.isEmpty) return null;
    return isbns.firstWhere((isbn) => isbn.length == 13, orElse: () => isbns.first);
  }

  /// Lê um item da lista `works` de um assunto

  /// Lê um item da lista `works` de um assunto (/subjects/{nome}.json).
  /// O formato é diferente do da pesquisa: os autores são objetos.
  static OpenLibraryBook? fromSubjectJson(Map<String, dynamic> json) {
    final title = json['title'];
    if (title is! String || title.trim().isEmpty) return null;

    final rawAuthors = json['authors'];
    final authors = rawAuthors is List
        ? rawAuthors
        .whereType<Map<String, dynamic>>()
        .map((author) => author['name'])
        .whereType<String>()
        .toList()
        : <String>[];

    return OpenLibraryBook(
      title: title.trim(),
      authors: authors,
      coverId: (json['cover_id'] as num?)?.toInt(),
      firstPublishYear: (json['first_publish_year'] as num?)?.toInt(),
      workKey: json['key'] is String ? json['key'] as String : null,
    );
  }

  /// Autores em texto: no máximo 2, para caber no campo do formulário.
  String get authorText => authors.take(2).join(', ');

  /// URL da capa. Tamanhos: S (pequena), M (média), L (grande).
  String? coverUrl({String size = 'M'}) {
    if (coverId != null && coverId! > 0) {
      return 'https://covers.openlibrary.org/b/id/$coverId-$size.jpg';
    }
    if (isbn != null) {
      // default=false: devolve erro em vez de uma imagem em branco,
      // para a app mostrar o ícone de "sem capa"
      return 'https://covers.openlibrary.org/b/isbn/$isbn-$size.jpg'
          '?default=false';
    }
    return null;
  }
}

/// Detalhes de uma obra (/works/{id}.json): descrição e assuntos.
class OpenLibraryWorkDetails {
  final String? description;
  final List<String> subjects;

  const OpenLibraryWorkDetails({this.description, this.subjects = const []});

  factory OpenLibraryWorkDetails.fromJson(Map<String, dynamic> json) {
    final rawSubjects = json['subjects'];

    return OpenLibraryWorkDetails(
      description: _parseDescription(json['description']),
      subjects: rawSubjects is List
          ? rawSubjects.whereType<String>().take(8).toList()
          : const [],
    );
  }

  /// A descrição pode vir como texto ou como {"type": ..., "value": "..."}.
  static String? _parseDescription(Object? raw) {
    String? text;
    if (raw is String) {
      text = raw;
    } else if (raw is Map && raw['value'] is String) {
      text = raw['value'] as String;
    }
    if (text == null) return null;

    // Muitas descrições trazem links e notas no fim, depois de traços
    final cleaned = text.split(RegExp(r'\n\s*-{3,}')).first.trim();
    return cleaned.isEmpty ? null : cleaned;
  }
}