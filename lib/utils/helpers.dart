// Funções pequenas reutilizadas em vários ecrãs.

const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// Data curta, ex.: "15 Dec 2026". Devolve "—" se não houver data.
String formatDate(DateTime? date) {
  if (date == null) return '—';
  final local = date.toLocal();
  return '${local.day} ${_months[local.month - 1]} ${local.year}';
}

/// Lê um ISBN a partir do que o leitor apanhou e valida-o.
///
/// Aceita:
/// - o código de barras de um livro (EAN-13, ex.: 9780747532699)
/// - um ISBN escrito, com ou sem hífenes (ex.: 0-7475-3269-9)
/// - um link da Open Library (ex.: https://openlibrary.org/isbn/978...),
///   que é o que os QR codes de partilha da app contêm
///
/// Devolve o ISBN limpo, ou null se não for um ISBN válido.
String? parseIsbn(String raw) {
  var text = raw.trim();

  // QR code de partilha: tira o ISBN de dentro do link
  final link = RegExp(r'/isbn/([0-9Xx-]+)').firstMatch(text);
  if (link != null) text = link.group(1)!;

  final clean = text.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();

  if (RegExp(r'^\d{13}$').hasMatch(clean)) {
    // Códigos de barras de livros começam sempre por 978 ou 979
    if (!clean.startsWith('978') && !clean.startsWith('979')) return null;
    return _isValidIsbn13(clean) ? clean : null;
  }
  if (RegExp(r'^\d{9}[\dX]$').hasMatch(clean)) {
    return _isValidIsbn10(clean) ? clean : null;
  }
  return null;
}

/// ISBN-13: os dígitos multiplicados alternadamente por 1 e 3
/// têm de somar um múltiplo de 10 (o último dígito é o de controlo).
bool _isValidIsbn13(String isbn) {
  var sum = 0;
  for (var i = 0; i < 13; i++) {
    sum += int.parse(isbn[i]) * (i.isEven ? 1 : 3);
  }
  return sum % 10 == 0;
}

/// ISBN-10: os dígitos multiplicados por 10, 9, 8, ..., 1 têm de somar
/// um múltiplo de 11. O último pode ser "X", que vale 10.
bool _isValidIsbn10(String isbn) {
  var sum = 0;
  for (var i = 0; i < 10; i++) {
    final digit = isbn[i] == 'X' ? 10 : int.parse(isbn[i]);
    sum += digit * (10 - i);
  }
  return sum % 11 == 0;
}