import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/book.dart';
import '../models/reading_session.dart';

/// Erro com uma mensagem já pronta para mostrar ao utilizador.
/// `isOffline` distingue "sem internet" (aviso) de um erro a sério.
class BookServiceException implements Exception {
  final String message;
  final bool isOffline;

  const BookServiceException(this.message, {this.isOffline = false});

  @override
  String toString() => message;
}

/// Todas as operações sobre o Firestore.
///
/// Estrutura dos dados (cada utilizador só acede aos seus):
///   users/{userId}                              perfil
///   users/{userId}/books/{bookId}               livros
///   users/{userId}/readingSessions/{sessionId}  sessões de leitura
///   users/{userId}/settings/preferences         preferências
class FirestoreService {
  FirestoreService({FirebaseFirestore? db})
      : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  // Sem internet, o Firestore guarda a escrita localmente e o `await`
  // fica à espera para sempre. O timeout evita a app ficar presa.
  static const Duration _writeTimeout = Duration(seconds: 10);

  DocumentReference<Map<String, dynamic>> _userDoc(String userId) =>
      _db.collection('users').doc(userId);

  CollectionReference<Map<String, dynamic>> _booksOf(String userId) =>
      _userDoc(userId).collection('books');

  CollectionReference<Map<String, dynamic>> _sessionsOf(String userId) =>
      _userDoc(userId).collection('readingSessions');

  DocumentReference<Map<String, dynamic>> _settingsDoc(String userId) =>
      _userDoc(userId).collection('settings').doc('preferences');

  // ------------------------------------------------------------- PERFIL

  /// Cria ou atualiza o perfil do utilizador depois de entrar.
  ///
  /// Na primeira vez cria o perfil E as preferências num só batch:
  /// ou ficam as duas gravadas, ou nenhuma (nunca fica um perfil sem
  /// preferências). Nas vezes seguintes só atualiza o perfil.
  Future<void> saveUserProfile({
    required String userId,
    required String? displayName,
    required String? email,
    required String? photoUrl,
    required String provider,
  }) async {
    final userRef = _userDoc(userId);

    await _runWrite(() async {
      final existing = await userRef.get();
      final batch = _db.batch();

      final profile = {
        'displayName': displayName,
        'email': email,
        'photoUrl': photoUrl,
        'provider': provider,
        'lastLoginAt': FieldValue.serverTimestamp(),
      };

      if (existing.exists) {
        batch.set(userRef, profile, SetOptions(merge: true));
      } else {
        batch.set(userRef, {
          ...profile,
          'createdAt': FieldValue.serverTimestamp(),
        });
        batch.set(_settingsDoc(userId), {
          'themeMode': 'system',
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

      await batch.commit();
    });
  }

  /// Atualiza só os campos indicados do perfil (ex.: o nome).
  Future<void> updateUserProfile(String userId, Map<String, dynamic> changes) {
    return _runWrite(
          () => _userDoc(userId).set(changes, SetOptions(merge: true)),
    );
  }

  /// Preferências do utilizador em tempo real.
  Stream<Map<String, dynamic>> watchSettings(String userId) {
    return _settingsDoc(userId)
        .snapshots()
        .map((doc) => doc.data() ?? const <String, dynamic>{});
  }

  /// Grava só as preferências indicadas, mantendo as outras.
  Future<void> updateSettings(String userId, Map<String, dynamic> changes) {
    return _runWrite(
          () => _settingsDoc(userId).set({
        ...changes,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)),
    );
  }

  // ---------------------------------------------------------------- READ

  /// Livros do utilizador em tempo real, do mais recente para o mais antigo.
  /// Se `status` vier preenchido, só devolve livros nesse estado.
  Stream<List<Book>> watchBooks(String userId, {ReadingStatus? status}) {
    Query<Map<String, dynamic>> query = _booksOf(userId);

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
  Stream<Book?> watchBook(String userId, String bookId) {
    return _booksOf(userId)
        .doc(bookId)
        .snapshots()
        .map((doc) => doc.exists ? Book.fromFirestore(doc) : null);
  }

  /// Os últimos livros alterados (usado no ecrã de estatísticas).
  Stream<List<Book>> watchRecentBooks(String userId, {int limit = 5}) {
    return _booksOf(userId)
        .orderBy('updatedAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snapshot) => snapshot.docs.map(Book.fromFirestore).toList());
  }

  // -------------------------------------------------------------- CREATE

  /// Gera um id novo para um livro, antes de o gravar.
  /// Serve para enviar a capa para a pasta do livro antes de ele existir.
  String newBookId(String userId) => _booksOf(userId).doc().id;

  /// Grava um livro novo e devolve o id. Usa o id do livro se já tiver um
  /// (gerado com newBookId), senão gera um.
  Future<String> addBook(String userId, Book book) async {
    // doc() sem argumentos gera o id já no telemóvel,
    // por isso temos o id mesmo que a gravação fique pendente (offline).
    final docRef = book.id != null
        ? _booksOf(userId).doc(book.id)
        : _booksOf(userId).doc();
    await _runWrite(() => docRef.set(book.toFirestore()));
    return docRef.id;
  }

  // -------------------------------------------------------------- UPDATE

  Future<void> updateBook(String userId, Book book) async {
    if (book.id == null) {
      throw const BookServiceException(
        'This book was never saved, so it cannot be updated.',
      );
    }
    await _runWrite(
          () => _booksOf(userId).doc(book.id).update(book.toFirestore()),
    );
  }

  // -------------------------------------------------------------- DELETE

  /// Apaga o livro e todas as sessões de leitura dele num só batch,
  /// para não ficarem sessões "órfãs" de um livro que já não existe.
  Future<void> deleteBook(String userId, String bookId) async {
    await _runWrite(() async {
      final sessions = await _sessionsOf(userId)
          .where('bookId', isEqualTo: bookId)
          .get();

      final batch = _db.batch();
      for (final session in sessions.docs) {
        batch.delete(session.reference);
      }
      batch.delete(_booksOf(userId).doc(bookId));
      await batch.commit();
    });
  }

  // ------------------------------------------------- SESSÕES DE LEITURA

  /// Sessões de um livro, da mais recente para a mais antiga.
  /// Ordenadas na app para não ser preciso um índice composto novo.
  Stream<List<ReadingSession>> watchSessionsForBook(
      String userId,
      String bookId, {
        int limit = 20,
      }) {
    return _sessionsOf(userId)
        .where('bookId', isEqualTo: bookId)
        .snapshots()
        .map((snapshot) {
      final sessions = snapshot.docs.map(ReadingSession.fromFirestore).toList()
        ..sort((a, b) => b.date.compareTo(a.date));
      return sessions.take(limit).toList();
    });
  }

  /// Regista uma sessão de leitura e avança a página do livro.
  ///
  /// Usa uma TRANSACTION porque lê o livro e escreve com base no que leu:
  /// se o livro mudar noutro dispositivo a meio, o Firestore repete tudo
  /// com os dados novos. Assim a página nunca anda para trás nem passa
  /// do fim, e a sessão e o livro ficam sempre de acordo.
  Future<void> logReadingSession({
    required String userId,
    required String bookId,
    required int endPage,
    required int minutes,
  }) {
    final bookRef = _booksOf(userId).doc(bookId);
    final sessionRef = _sessionsOf(userId).doc();

    return _runTransaction((transaction) async {
      // 1. Ler o livro dentro da transaction (dados do servidor)
      final snapshot = await transaction.get(bookRef);
      if (!snapshot.exists) {
        throw const BookServiceException('This book no longer exists.');
      }
      final book = Book.fromFirestore(snapshot);

      // 2. Validar com esses dados
      final startPage = book.currentPage;
      if (endPage <= startPage) {
        throw BookServiceException(
          'You are already on page $startPage. Enter a later page.',
        );
      }
      if (endPage > book.pages) {
        throw BookServiceException(
          'This book only has ${book.pages} pages.',
        );
      }

      // 3. Calcular o novo estado
      final ReadingStatus newStatus;
      if (endPage == book.pages) {
        newStatus = ReadingStatus.completed; // chegou ao fim
      } else if (book.status == ReadingStatus.wantToRead) {
        newStatus = ReadingStatus.reading; // começou a ler
      } else {
        newStatus = book.status;
      }

      // 4. Gravar a sessão e o livro juntos
      transaction.set(
        sessionRef,
        ReadingSession(
          bookId: bookId,
          bookTitle: book.title,
          startPage: startPage,
          endPage: endPage,
          durationMinutes: minutes,
          date: DateTime.now(),
        ).toFirestore(),
      );
      transaction.update(bookRef, {
        'currentPage': endPage,
        'status': newStatus.value,
        'updatedAt': Timestamp.now(),
      });
    });
  }

  // ------------------------------------------------------------- HELPERS

  /// Corre uma escrita e converte qualquer erro numa mensagem legível.
  Future<void> _runWrite(Future<void> Function() operation) async {
    try {
      await operation().timeout(_writeTimeout);
    } on BookServiceException {
      rethrow; // já tem uma mensagem pronta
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

  /// Como o _runWrite, mas para transactions. Ao contrário das escritas
  /// normais, as transactions precisam do servidor e não ficam pendentes
  /// offline: por isso a mensagem de "sem rede" é diferente.
  Future<void> _runTransaction(
      Future<void> Function(Transaction transaction) handler,
      ) async {
    try {
      await _db.runTransaction(handler).timeout(_writeTimeout);
    } on BookServiceException {
      rethrow; // erro de validação lançado dentro da transaction
    } on TimeoutException {
      throw const BookServiceException(
        'No internet connection. Reading sessions can only be saved online.',
      );
    } on FirebaseException catch (e) {
      throw BookServiceException(friendlyError(e));
    } catch (e) {
      debugPrint('Unexpected transaction error: $e');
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