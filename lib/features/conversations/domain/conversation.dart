import 'package:equatable/equatable.dart';

import '../../../shared/domain/language.dart';
import '../../chat/domain/message.dart';

enum ConversationStatus {
  /// Créée, en attente du second participant.
  waiting,

  /// Deux participants présents.
  active,

  /// Fermée (BF15).
  closed,
}

/// Participant d'une conversation (association PARTICIPATION du MLD).
class Participant extends Equatable {
  const Participant({
    required this.userId,
    required this.name,
    required this.language,
  });

  final String userId;
  final String name;
  final Language language;

  @override
  List<Object?> get props => [userId, name, language];
}

/// Conversation entre deux participants de langues différentes.
class Conversation extends Equatable {
  const Conversation({
    required this.id,
    required this.createdAt,
    required this.status,
    required this.inviteCode,
    required this.participants,
    this.lastMessage,
  });

  /// Nombre maximal de participants (RG01).
  static const maxParticipants = 2;

  final String id;
  final DateTime createdAt;
  final ConversationStatus status;

  /// Code à partager pour inviter le second participant.
  final String inviteCode;

  final List<Participant> participants;

  /// Dernier message, pour l'écran d'accueil.
  final Message? lastMessage;

  bool get isFull => participants.length >= maxParticipants;

  /// Le correspondant de [userId], ou `null` s'il n'a pas encore rejoint.
  Participant? otherThan(String userId) {
    for (final p in participants) {
      if (p.userId != userId) return p;
    }
    return null;
  }

  Participant? participant(String userId) {
    for (final p in participants) {
      if (p.userId == userId) return p;
    }
    return null;
  }

  /// Date de la dernière activité, pour trier l'écran d'accueil.
  DateTime get lastActivity => lastMessage?.sentAt ?? createdAt;

  Conversation copyWith({
    ConversationStatus? status,
    List<Participant>? participants,
    Message? lastMessage,
  }) => Conversation(
    id: id,
    createdAt: createdAt,
    status: status ?? this.status,
    inviteCode: inviteCode,
    participants: participants ?? this.participants,
    lastMessage: lastMessage ?? this.lastMessage,
  );

  @override
  List<Object?> get props => [
    id,
    createdAt,
    status,
    inviteCode,
    participants,
    lastMessage,
  ];
}
