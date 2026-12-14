import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/book.dart';

/// Erro com uma mensagem já pronta para mostrar ao utilizador.
/// `isOffline` distingue "sem internet" (aviso) de um erro a sério.
class BookServiceException implements Exception {
  final String message;
  final bool isOffline;

  const BookServiceException(this.message, {this.isOffline = false});

  @override
  String toString() => message;
}

/// Todas as operações CRUD sobre a coleção 'books'.
class FirestoreService {
  static const String _collectionName = 'books';

  // Sem internet, o Firestore guarda a escrita localmente e o `await`
  // fica à espera para sempre. O timeout evita a app ficar presa.
  static const Duration _writeTimeout = Duration(seconds: 10);

  final CollectionReference<Map<String, dynamic>> _books = FirebaseFirestore
      .instance
      .collection(_collectionName);

  // ---------------------------------------------------------------- READ

  /// Lista de livros em tempo real, do mais recente para o mais antigo.
  /// Se `status` vier preenchido, só devolve livros nesse estado.
  Stream<List<Book>> watchBooks({ReadingStatus? status}) {
    Query<Map<String, dynamic>> query = _books;

    if (status != null) {
      query = query.where('status', isEqualTo: status.value);
    }

    return query
        .orderBy('updatedAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs.map(Book.fromFirestore).toList());
  }

  /// Um único livro em tempo real (ecrã de detalhe).
  /// Emite `null` se o documento for apagado.
  Stream<Book?> watchBook(String id) {
    return _books
        .doc(id)
        .snapshots()
        .map((doc) => doc.exists ? Book.fromFirestore(doc) : null);
  }

  /// Os últimos livros alterados (usado no ecrã de estatísticas).
  Stream<List<Book>> watchRecentBooks({int limit = 5}) {
    return _books
        .orderBy('updatedAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snapshot) => snapshot.docs.map(Book.fromFirestore).toList());
  }

  // -------------------------------------------------------------- CREATE

  /// Grava um livro novo e devolve o id gerado.
  Future<String> addBook(Book book) async {
    // doc() sem argumentos gera o id já no telemóvel,
    // por isso temos o id mesmo que a gravação fique pendente (offline).
    final docRef = _books.doc();
    await _runWrite(() => docRef.set(book.toFirestore()));
    return docRef.id;
  }

  // -------------------------------------------------------------- UPDATE

  Future<void> updateBook(Book book) async {
    if (book.id == null) {
      throw const BookServiceException(
        'This book was never saved, so it cannot be updated.',
      );
    }
    await _runWrite(() => _books.doc(book.id).update(book.toFirestore()));
  }

  // -------------------------------------------------------------- DELETE

  Future<void> deleteBook(String id) async {
    await _runWrite(() => _books.doc(id).delete());
  }

  // ------------------------------------------------------------- HELPERS

  /// Corre uma escrita e converte qualquer erro numa mensagem legível.
  Future<void> _runWrite(Future<void> Function() operation) async {
    try {
      await operation().timeout(_writeTimeout);
    } on TimeoutException {
      throw const BookServiceException(
        'You appear to be offline. The change was saved on this device '
        'and will sync when the connection returns.',
        isOffline: true,
      );
    } on FirebaseException catch (e) {
      throw BookServiceException(friendlyError(e));
    } catch (e) {
      debugPrint('Unexpected Firestore error: $e');
      throw const BookServiceException(
        'An unexpected error occurred. Please try again.',
      );
    }
  }

  /// Traduz códigos de erro do Firestore em mensagens para o utilizador.
  /// Também é usado pelos ecrãs para erros vindos dos streams.
  static String friendlyError(Object error) {
    if (error is FirebaseException) {
      // A mensagem técnica fica na consola para debugging
      // (no caso do índice em falta, traz o link para o criar).
      debugPrint('Firestore error [${error.code}]: ${error.message}');

      switch (error.code) {
        case 'unavailable':
          return 'Cannot reach the server. Check your internet connection.';
        case 'permission-denied':
          return 'You do not have permission to do this.';
        case 'not-found':
          return 'This book no longer exists. It may have been deleted.';
        case 'deadline-exceeded':
          return 'The server took too long to respond. Please try again.';
        case 'failed-precondition':
          return 'The database is not ready for this filter yet. '
              'Check the debug console for the index link.';
        default:
          return 'Something went wrong (${error.code}). Please try again.';
      }
    }
    return 'An unexpected error occurred. Please try again.';
  }
}
