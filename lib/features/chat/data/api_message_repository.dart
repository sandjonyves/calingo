import 'package:cross_file/cross_file.dart';
import 'package:dio/dio.dart';

import '../../../core/error/failures.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_json.dart';
import '../domain/message.dart';
import '../domain/message_repository.dart';

/// Messages via l'API REST du backend (docs/API_CONTRACT.md §3).
class ApiMessageRepository implements MessageRepository {
  ApiMessageRepository(this._api);

  final ApiClient _api;

  @override
  Future<List<Message>> fetch(
    String conversationId, {
    DateTime? before,
    int limit = 50,
  }) async {
    final data = await _api.getList(
      '/conversations/$conversationId/messages',
      query: {
        'limit': limit,
        if (before != null) 'before': before.toUtc().toIso8601String(),
      },
    );
    return [for (final m in data) ApiJson.message(m as Map<String, dynamic>)];
  }

  @override
  Future<Message> sendText(
    String conversationId,
    String content, {
    bool audioRequested = false,
  }) async => ApiJson.message(
    await _api.post(
      '/conversations/$conversationId/messages/text',
      body: {'contenu': content, 'audio_demande': audioRequested},
    ),
  );

  @override
  Future<Message> sendVoice(
    String conversationId,
    VoiceRecording recording,
  ) async {
    // XFile lit aussi bien un fichier (mobile) qu'une URL blob (web).
    final List<int> bytes;
    try {
      bytes = await XFile(recording.path).readAsBytes();
    } on Object {
      throw const ProcessingFailure(
        'Impossible de lire l’enregistrement.',
        code: 'RECORDING_UNREADABLE',
        retryable: false,
      );
    }
    final extension = switch (recording.mimeType) {
      'audio/webm' => 'webm',
      'audio/wav' => 'wav',
      _ => 'm4a',
    };
    final form = FormData.fromMap({
      'audio': MultipartFile.fromBytes(
        bytes,
        filename: 'message.$extension',
        contentType: DioMediaType.parse(recording.mimeType),
      ),
      'duree_ms': recording.duration.inMilliseconds,
    });
    return ApiJson.message(
      await _api.post(
        '/conversations/$conversationId/messages/voice',
        body: form,
      ),
    );
  }

  @override
  Future<Message> confirm(String messageId, {String? correctedText}) async =>
      ApiJson.message(
        await _api.post(
          '/messages/$messageId/confirm',
          body: {'texte_corrige': ?correctedText},
        ),
      );

  @override
  Future<Message> cancel(String messageId) async =>
      ApiJson.message(await _api.post('/messages/$messageId/cancel'));

  @override
  Future<Message> retry(String messageId) async =>
      ApiJson.message(await _api.post('/messages/$messageId/retry'));

  @override
  Future<Uri> audioUrl(String messageId, AudioKind kind) async {
    final data = await _api.get(
      '/messages/$messageId/audio-url',
      query: {'kind': kind == AudioKind.original ? 'original' : 'traduit'},
    );
    return Uri.parse(data['url'] as String);
  }
}
