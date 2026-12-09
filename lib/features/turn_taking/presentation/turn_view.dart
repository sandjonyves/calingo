import 'package:equatable/equatable.dart';

import '../../conversations/domain/conversation.dart';
import '../domain/session_channel.dart';
import '../domain/turn.dart';

/// Ce que l'interface doit proposer à l'utilisateur, déduit de l'état du
/// tour diffusé par le serveur (processus P03, figure 1).
enum TurnViewKind {
  /// Connexion temps réel absente : aucune action possible.
  offline,

  /// L'interlocuteur n'a pas encore rejoint la conversation.
  waitingParticipant,

  /// Conversation fermée.
  closed,

  /// Personne ne parle : l'utilisateur peut demander la parole.
  free,

  /// Demande envoyée, en attente de la réponse du serveur.
  requesting,

  /// L'utilisateur a la parole : il peut écrire ou enregistrer.
  mySpeaking,

  /// Le message de l'utilisateur est en cours de traitement.
  myProcessing,

  /// L'utilisateur est invité à répondre (avec délai).
  invitedMe,

  /// L'interlocuteur a la parole.
  otherSpeaking,

  /// Le message de l'interlocuteur est en cours de traitement.
  otherProcessing,

  /// L'interlocuteur est invité à répondre.
  waitingOtherReply,
}

class TurnView extends Equatable {
  const TurnView(this.kind, {this.expiresAt});

  /// Calcule la vue pour l'utilisateur [myId].
  factory TurnView.of({
    required Conversation? conversation,
    required Turn turn,
    required String myId,
    required ConnectionStatus connection,
    required bool requestPending,
  }) {
    if (conversation?.status == ConversationStatus.closed) {
      return const TurnView(TurnViewKind.closed);
    }
    if (connection != ConnectionStatus.connected) {
      return const TurnView(TurnViewKind.offline);
    }
    if (conversation == null ||
        conversation.status == ConversationStatus.waiting) {
      return const TurnView(TurnViewKind.waitingParticipant);
    }
    final mine = turn.holderId == myId;
    return switch (turn.phase) {
      TurnPhase.free => TurnView(
        requestPending ? TurnViewKind.requesting : TurnViewKind.free,
      ),
      TurnPhase.speaking => TurnView(
        mine ? TurnViewKind.mySpeaking : TurnViewKind.otherSpeaking,
      ),
      TurnPhase.processing => TurnView(
        mine ? TurnViewKind.myProcessing : TurnViewKind.otherProcessing,
      ),
      TurnPhase.inviting => TurnView(
        mine
            ? (requestPending
                  ? TurnViewKind.requesting
                  : TurnViewKind.invitedMe)
            : TurnViewKind.waitingOtherReply,
        expiresAt: turn.expiresAt,
      ),
    };
  }

  final TurnViewKind kind;

  /// Fin du délai de réponse, pour le compte à rebours.
  final DateTime? expiresAt;

  bool get canCompose => kind == TurnViewKind.mySpeaking;

  @override
  List<Object?> get props => [kind, expiresAt];
}
