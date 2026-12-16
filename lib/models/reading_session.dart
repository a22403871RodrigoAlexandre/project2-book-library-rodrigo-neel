import 'package:cloud_firestore/cloud_firestore.dart';

/// Uma sessão de leitura: de que página a que página, e quanto tempo.
/// Guardada em users/{uid}/readingSessions/{sessionId}.
class ReadingSession {
  final String? id;
  final String bookId;
  final String bookTitle; // copiado do livro para mostrar sem o ir buscar
  final int startPage;
  final int endPage;
  final int durationMinutes;
  final DateTime date;

  const ReadingSession({
    this.id,
    required this.bookId,
    required this.bookTitle,
    required this.startPage,
    required this.endPage,
    required this.durationMinutes,
    required this.date,
  });

  int get pagesRead => endPage - startPage;

  factory ReadingSession.fromFirestore(
      DocumentSnapshot<Map<String, dynamic>> doc,
      ) {
    final data = doc.data() ?? {};

    return ReadingSession(
      id: doc.id,
      bookId: data['bookId'] as String? ?? '',
      bookTitle: data['bookTitle'] as String? ?? '',
      startPage: (data['startPage'] as num?)?.toInt() ?? 0,
      endPage: (data['endPage'] as num?)?.toInt() ?? 0,
      durationMinutes: (data['duration'] as num?)?.toInt() ?? 0,
      date: (data['date'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'bookId': bookId,
      'bookTitle': bookTitle,
      'startPage': startPage,
      'endPage': endPage,
      'duration': durationMinutes, // em minutos
      'date': Timestamp.fromDate(date),
    };
  }
}