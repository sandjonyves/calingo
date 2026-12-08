import 'conversation.dart';

/// Gestion des conversations (processus P01).
///
/// Erreurs attendues (cf. docs/API_CONTRACT.md) :
/// - `BusinessRuleFailure(code: 'CONVERSATION_FULL')` : déjà deux participants
///   (RG01, CA02) ;
/// - `BusinessRuleFailure(code: 'SAME_LANGUAGE')` : même langue que l'autre
///   participant (RG02) ;
/// - `BusinessRuleFailure(code: 'INVALID_CODE')` : code d'invitation inconnu.
abstract interface class ConversationRepository {
  /// Conversations de l'utilisateur connecté, la plus récente d'abord.
  Future<List<Conversation>> list();

  /// Crée une conversation dont l'utilisateur est le premier participant.
  Future<Conversation> create();

  /// Rejoint une conversation à partir de son code d'invitation.
  Future<Conversation> join(String inviteCode);

  Future<Conversation> get(String id);

  /// Ferme la conversation (BF15).
  Future<Conversation> close(String id);
}
