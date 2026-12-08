import 'session_event.dart';

/// État de la connexion temps réel, affiché dans l'interface (§8.4).
enum ConnectionStatus { connecting, connected, reconnecting, disconnected }

/// Canal temps réel d'une conversation (WebSocket en mode réel).
///
/// Le canal se reconnecte automatiquement ; à chaque (re)connexion, le
/// serveur renvoie un [SessionSnapshot] qui permet de restaurer l'état
/// (RG12, EF14, CA12).
abstract interface class SessionChannel {
  Stream<SessionEvent> get events;

  Stream<ConnectionStatus> get connectionStatus;

  ConnectionStatus get currentStatus;

  Future<void> connect(String conversationId);

  Future<void> disconnect();

  /// Demander la parole (RG04).
  void requestTurn();

  /// Rendre la parole sans envoyer de message.
  void releaseTurn();

  /// Accepter l'invitation à répondre (RG09).
  void acceptTurn();

  /// Refuser l'invitation à répondre (RG10).
  void declineTurn();
}
