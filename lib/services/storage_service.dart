import 'dart:async';
import 'dart:io';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

/// Erro de envio/remoção de ficheiros, com mensagem pronta para o utilizador.
class StorageException implements Exception {
  final String message;
  const StorageException(this.message);

  @override
  String toString() => message;
}

/// Fotografias das capas no Firebase Storage.
///
/// Organização dos ficheiros (cada utilizador só acede à sua pasta):
///   users/{userId}/books/{bookId}/cover_{hora}.jpg
class StorageService {
  StorageService({FirebaseStorage? storage})
      : _storage = storage ?? FirebaseStorage.instance;

  final FirebaseStorage _storage;

  static const Duration _uploadTimeout = Duration(seconds: 60);

  Reference _bookFolder(String userId, String bookId) =>
      _storage.ref('users/$userId/books/$bookId');

  /// Envia a capa e devolve o URL de download.
  /// `onProgress` recebe valores de 0.0 a 1.0 durante o envio.
  ///
  /// O nome leva a hora para cada foto nova ter um URL novo: assim a app
  /// nunca mostra uma versão antiga guardada em cache.
  Future<String> uploadBookCover({
    required String userId,
    required String bookId,
    required File file,
    void Function(double progress)? onProgress,
  }) async {
    final ref = _bookFolder(userId, bookId)
        .child('cover_${DateTime.now().millisecondsSinceEpoch}.jpg');

    final task = ref.putFile(
      file,
      SettableMetadata(contentType: 'image/jpeg'),
    );

    // Vai avisando o ecrã do progresso do envio
    final subscription = task.snapshotEvents.listen((snapshot) {
      if (snapshot.totalBytes > 0) {
        onProgress?.call(snapshot.bytesTransferred / snapshot.totalBytes);
      }
    });

    try {
      await task.timeout(_uploadTimeout);
      return await ref.getDownloadURL();
    } on TimeoutException {
      await task.cancel();
      throw const StorageException(
        'The upload is taking too long. Check your connection and try again.',
      );
    } on FirebaseException catch (e) {
      throw StorageException(_messageFor(e));
    } finally {
      await subscription.cancel();
    }
  }

  /// O URL é de um ficheiro nosso no Storage (e não, por exemplo,
  /// de uma capa da Open Library)?
  bool isStorageUrl(String? url) =>
      url != null && url.startsWith('https://firebasestorage.googleapis.com');

  /// Apaga um ficheiro a partir do URL. Ignora URLs que não são do Storage.
  /// Se falhar, só regista o erro: uma foto que fica para trás não deve
  /// impedir o utilizador de continuar.
  Future<void> deleteByUrl(String url) async {
    if (!isStorageUrl(url)) return;
    try {
      await _storage.refFromURL(url).delete();
    } on FirebaseException catch (e) {
      if (e.code != 'object-not-found') {
        debugPrint('Could not delete $url: ${e.code}');
      }
    }
  }

  /// Apaga todos os ficheiros de um livro (usado quando o livro é apagado).
  Future<void> deleteBookFolder(String userId, String bookId) async {
    try {
      final result = await _bookFolder(userId, bookId).listAll();
      for (final item in result.items) {
        await item.delete();
      }
    } on FirebaseException catch (e) {
      debugPrint('Could not clean up files of book $bookId: ${e.code}');
    }
  }

  static String _messageFor(FirebaseException e) {
    debugPrint('Storage error [${e.code}]: ${e.message}');
    switch (e.code) {
      case 'unauthorized':
        return 'You do not have permission to upload this file.';
      case 'canceled':
        return 'The upload was canceled.';
      case 'retry-limit-exceeded':
        return 'Could not upload the photo. Check your connection and try again.';
      case 'quota-exceeded':
        return 'Storage is full right now. Please try again later.';
      default:
        return 'Could not upload the photo (${e.code}). Please try again.';
    }
  }
}