import 'package:equatable/equatable.dart';

/// Phase du tour de parole, partagée par les deux participants (P03).
enum TurnPhase {
  /// Personne n'a la parole : le premier qui la demande l'obtient (RG04).
  free,

  /// [Turn.holderId] enregistre son message.
  speaking,

  /// Le message de [Turn.holderId] est en cours de traitement.
  processing,

  /// [Turn.holderId] est invité à répondre avant [Turn.expiresAt] (RG09).
  inviting,
}

/// État courant du tour de parole, tel que diffusé par le serveur.
class Turn extends Equatable {
  const Turn({required this.phase, this.holderId, this.expiresAt});

  const Turn.free() : this(phase: TurnPhase.free);

  final TurnPhase phase;

  /// Participant concerné par la phase (orateur ou invité).
  final String? holderId;

  /// Fin du délai d'invitation (phase [TurnPhase.inviting]).
  final DateTime? expiresAt;

  bool isHeldBy(String userId) => holderId == userId;

  /// L'utilisateur peut-il enregistrer ou écrire maintenant ? (RG03, RG05)
  bool canSpeak(String userId) =>
      phase == TurnPhase.speaking && holderId == userId;

  @override
  List<Object?> get props => [phase, holderId, expiresAt];
}

/// Raison pour laquelle la parole est redevenue libre.
enum TurnReleaseReason { sent, released, declined, timeout }
