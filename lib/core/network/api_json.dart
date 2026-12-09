import '../../features/auth/domain/app_user.dart';
import '../../features/chat/domain/message.dart';
import '../../features/conversations/domain/conversation.dart';
import '../../features/turn_taking/domain/session_event.dart';
import '../../features/turn_taking/domain/turn.dart';
import '../../shared/domain/language.dart';

/// Conversion entre le JSON du backend (docs/API_CONTRACT.md) et les
/// entités du domaine. Les clés suivent le contrat (en français, snake_case).
abstract final class ApiJson {
  // --- Utilisateurs et participants -----------------------------------------

  static AppUser user(Map<String, dynamic> j) => AppUser(
    id: j['id'] as String,
    name: j['nom'] as String,
    email: j['email'] as String? ?? '',
    language: Language.fromCode(j['langue'] as String),
  );

  static Participant participant(Map<String, dynamic> j) => Participant(
    userId: (j['id'] ?? j['user_id']) as String,
    name: j['nom'] as String,
    language: Language.fromCode(j['langue'] as String),
  );

  // --- Conversations --------------------------------------------------------

  static Conversation conversation(Map<String, dynamic> j) => Conversation(
    id: j['id'] as String,
    createdAt: DateTime.parse(j['date_creation'] as String),
    status: ConversationStatus.values.byName(j['statut'] as String),
    inviteCode: j['code_invitation'] as String,
    participants: [
      for (final p in (j['participants'] as List? ?? const []))
        participant(p as Map<String, dynamic>),
    ],
    lastMessage: j['dernier_message'] == null
        ? null
        : message(j['dernier_message'] as Map<String, dynamic>),
  );

  // --- Messages -------------------------------------------------------------

  static const _statuses = {
    'sending': MessageStatus.sending,
    'transcribing': MessageStatus.transcribing,
    'translating': MessageStatus.translating,
    'synthesizing': MessageStatus.synthesizing,
    'delivered': MessageStatus.delivered,
    'needs_confirmation': MessageStatus.needsConfirmation,
    'failed': MessageStatus.failed,
  };

  static Message message(Map<String, dynamic> j) {
    final transcription = j['transcription'] as Map<String, dynamic>?;
    final translation = j['traduction'] as Map<String, dynamic>?;
    final audio = j['audio'] as Map<String, dynamic>?;
    final error = j['erreur'] as Map<String, dynamic>?;
    final status = _statuses[j['statut']];
    if (status == null) {
      throw FormatException('Statut de message inconnu : ${j['statut']}');
    }
    return Message(
      id: j['id'] as String,
      conversationId: j['conversation_id'] as String,
      senderId: j['expediteur_id'] as String,
      type: MessageType.values.byName(j['type'] as String),
      sentAt: DateTime.parse(j['date_envoi'] as String),
      status: status,
      content: j['contenu'] as String?,
      transcription: transcription == null
          ? null
          : Transcription(
              text: transcription['texte_reconnu'] as String,
              confidence: _double(transcription['confiance']),
            ),
      translation: translation == null
          ? null
          : Translation(
              text: translation['texte_traduit'] as String,
              sourceLanguage: Language.fromCode(
                translation['langue_source'] as String,
              ),
              targetLanguage: Language.fromCode(
                translation['langue_cible'] as String,
              ),
              confidence: _double(translation['confiance'], fallback: 1),
              viaPivot: translation['via_pivot'] as bool? ?? false,
            ),
      audio: audio == null
          ? null
          : AudioInfo(
              duration: Duration(
                milliseconds: (audio['duree_ms'] as num? ?? 0).toInt(),
              ),
              originalAvailable: audio['original_disponible'] as bool? ?? false,
              translatedAvailable:
                  audio['traduit_disponible'] as bool? ?? false,
            ),
      error: error == null
          ? null
          : ProcessingError(
              code: error['code'] as String,
              message: error['message'] as String? ?? '',
              retryable: error['reessayable'] as bool? ?? false,
            ),
    );
  }

  // --- Temps réel -----------------------------------------------------------

  static Turn turn(Map<String, dynamic> j) => Turn(
    phase: TurnPhase.values.byName(j['etat'] as String),
    holderId: j['user_id'] as String?,
    expiresAt: j['expire_le'] == null
        ? null
        : DateTime.parse(j['expire_le'] as String),
  );

  /// Convertit un message WebSocket `{type, data}` ; `null` si le type est
  /// inconnu ou sans intérêt pour l'interface (ex. `pong`).
  static SessionEvent? sessionEvent(Map<String, dynamic> envelope) {
    final data = (envelope['data'] as Map?)?.cast<String, dynamic>() ?? {};
    switch (envelope['type']) {
      case 'session.state':
        return SessionSnapshot(
          conversation: conversation(
            data['conversation'] as Map<String, dynamic>,
          ),
          turn: turn(data['tour'] as Map<String, dynamic>),
          onlineUserIds: {
            for (final id in (data['en_ligne'] as List? ?? const []))
              id as String,
          },
        );
      case 'participant.joined':
        return ParticipantJoined(participant(data));
      case 'presence.changed':
        return PresenceChanged(
          userId: data['user_id'] as String,
          online: data['en_ligne'] as bool,
        );
      case 'turn.changed':
        final reason = data['raison'] as String?;
        return TurnChanged(
          turn(data),
          releaseReason: reason == null
              ? null
              : TurnReleaseReason.values.byName(reason),
        );
      case 'turn.denied':
        return TurnDenied(data['reason'] as String? ?? 'BUSY');
      case 'message.created' || 'message.updated':
        return MessageUpserted(message(data));
      case 'conversation.closed':
        return const ConversationClosed();
      case 'error':
        return SessionError(
          code: data['code'] as String? ?? 'UNKNOWN',
          message: data['message'] as String? ?? 'Erreur du serveur.',
        );
      default:
        return null;
    }
  }

  static double _double(Object? value, {double fallback = 0}) =>
      value is num ? value.toDouble() : fallback;
}
