import 'dart:typed_data';

import '../../../core/mock/mock_backend.dart';
import '../../auth/domain/auth_repository.dart';
import '../domain/message.dart';
import '../domain/message_repository.dart';

/// Messages simulés : le traitement ASR → NMT → TTS est reproduit par
/// [MockBackend] et les mises à jour arrivent par le canal temps réel.
class MockMessageRepository implements MessageRepository {
  MockMessageRepository(this._backend, this._auth);

  final MockBackend _backend;
  final AuthRepository _auth;

  @override
  Future<List<Message>> fetch(
    String conversationId, {
    DateTime? before,
    int limit = 50,
  }) async {
    await _latency();
    return _backend.messages(
      _auth.requireUserId(),
      conversationId,
      before: before,
      limit: limit,
    );
  }

  @override
  Future<Message> sendText(
    String conversationId,
    String content, {
    bool audioRequested = false,
  }) async {
    await _latency();
    return _backend.sendText(
      _auth.requireUserId(),
      conversationId,
      content,
      audioRequested: audioRequested,
    );
  }

  @override
  Future<Message> sendVoice(
    String conversationId,
    VoiceRecording recording,
  ) async {
    await _latency();
    // Le serveur simulé n'analyse pas l'audio : inutile de lire le fichier.
    return _backend.sendVoice(
      _auth.requireUserId(),
      conversationId,
      recording,
      Uint8List(0),
    );
  }

  @override
  Future<Message> confirm(String messageId, {String? correctedText}) async {
    await _latency();
    return _backend.confirm(
      _auth.requireUserId(),
      messageId,
      correctedText: correctedText,
    );
  }

  @override
  Future<Message> cancel(String messageId) async {
    await _latency();
    return _backend.cancel(_auth.requireUserId(), messageId);
  }

  @override
  Future<Message> retry(String messageId) async {
    await _latency();
    return _backend.retry(_auth.requireUserId(), messageId);
  }

  @override
  Future<Uri> audioUrl(String messageId, AudioKind kind) async =>
      _backend.audioUrl(_auth.requireUserId(), messageId, kind);

  Future<void> _latency() => Future<void>.delayed(
    Duration(milliseconds: (250 * _backend.latency).round()),
  );
}
