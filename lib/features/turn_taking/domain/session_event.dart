import 'package:equatable/equatable.dart';

import '../../chat/domain/message.dart';
import '../../conversations/domain/conversation.dart';
import 'turn.dart';

/// Événements reçus du serveur sur le canal temps réel
/// (cf. docs/API_CONTRACT.md §4).
sealed class SessionEvent extends Equatable {
  const SessionEvent();

  @override
  List<Object?> get props => [];
}

/// État complet, envoyé à la connexion et après chaque reconnexion (RG12).
final class SessionSnapshot extends SessionEvent {
  const SessionSnapshot({
    required this.conversation,
    required this.turn,
    required this.onlineUserIds,
  });

  final Conversation conversation;
  final Turn turn;
  final Set<String> onlineUserIds;

  @override
  List<Object?> get props => [conversation, turn, onlineUserIds];
}

final class ParticipantJoined extends SessionEvent {
  const ParticipantJoined(this.participant);
  final Participant participant;

  @override
  List<Object?> get props => [participant];
}

final class PresenceChanged extends SessionEvent {
  const PresenceChanged({required this.userId, required this.online});
  final String userId;
  final bool online;

  @override
  List<Object?> get props => [userId, online];
}

/// Nouvel état du tour (`turn.granted`, `turn.invite`, `turn.released`…).
final class TurnChanged extends SessionEvent {
  const TurnChanged(this.turn, {this.releaseReason});
  final Turn turn;

  /// Renseigné quand la parole redevient libre.
  final TurnReleaseReason? releaseReason;

  @override
  List<Object?> get props => [turn, releaseReason];
}

/// Demande de parole refusée : quelqu'un parle déjà (CA05).
final class TurnDenied extends SessionEvent {
  const TurnDenied(this.reason);
  final String reason;

  @override
  List<Object?> get props => [reason];
}

/// Message créé ou mis à jour (`message.created` / `message.updated`).
final class MessageUpserted extends SessionEvent {
  const MessageUpserted(this.message);
  final Message message;

  @override
  List<Object?> get props => [message];
}

final class ConversationClosed extends SessionEvent {
  const ConversationClosed();
}

final class SessionError extends SessionEvent {
  const SessionError({required this.code, required this.message});
  final String code;
  final String message;

  @override
  List<Object?> get props => [code, message];
}
