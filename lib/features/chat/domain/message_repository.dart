import 'package:equatable/equatable.dart';

import 'message.dart';

/// Enregistrement vocal prêt à être envoyé.
///
/// [path] est un chemin de fichier sur mobile et une URL `blob:` sur le web ;
/// le dépôt choisit la bonne manière de le lire.
class VoiceRecording extends Equatable {
  const VoiceRecording({
    required this.path,
    required this.duration,
    required this.mimeType,
  });

  final String path;
  final Duration duration;
  final String mimeType;

  @override
  List<Object?> get props => [path, duration, mimeType];
}

enum AudioKind { original, translated }

/// Envoi et consultation des messages (processus P04 et P08).
///
/// Le traitement linguistique se fait côté serveur : ces méthodes renvoient
/// le message dans son premier état (`sending`, `transcribing`…), puis les
/// mises à jour arrivent par le canal temps réel (`message.updated`).
abstract interface class MessageRepository {
  /// Historique, du plus ancien au plus récent.
  Future<List<Message>> fetch(
    String conversationId, {
    DateTime? before,
    int limit = 50,
  });

  Future<Message> sendText(
    String conversationId,
    String content, {
    bool audioRequested = false,
  });

  Future<Message> sendVoice(String conversationId, VoiceRecording recording);

  /// Confirme un texte reconnu incertain, éventuellement corrigé (RG11).
  Future<Message> confirm(String messageId, {String? correctedText});

  /// Abandonne un message en attente de confirmation pour le répéter :
  /// l'expéditeur récupère la parole.
  Future<Message> cancel(String messageId);

  /// Relance le traitement après un échec (EF12).
  Future<Message> retry(String messageId);

  /// URL temporaire pour lire l'audio d'un message (§9.3).
  Future<Uri> audioUrl(String messageId, AudioKind kind);
}
