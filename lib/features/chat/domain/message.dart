import 'package:equatable/equatable.dart';

import '../../../shared/domain/language.dart';

enum MessageType { text, voice }

/// État du traitement d'un message dans la chaîne ASR → NMT → TTS.
enum MessageStatus {
  /// En cours d'envoi au serveur.
  sending,

  /// Reconnaissance vocale en cours (ASR).
  transcribing,

  /// Traduction en cours (NMT).
  translating,

  /// Synthèse vocale en cours (TTS).
  synthesizing,

  /// Remis au destinataire.
  delivered,

  /// Résultat incertain : l'expéditeur doit confirmer ou répéter (RG11).
  needsConfirmation,

  /// Échec du traitement (voir [Message.error]).
  failed;

  bool get isProcessing =>
      this == sending ||
      this == transcribing ||
      this == translating ||
      this == synthesizing;
}

/// Résultat de la reconnaissance vocale (table TRANSCRIPTION).
class Transcription extends Equatable {
  const Transcription({required this.text, required this.confidence});

  final String text;

  /// Confiance entre 0 et 1 (§6.5).
  final double confidence;

  @override
  List<Object?> get props => [text, confidence];
}

/// Résultat de la traduction (table TRADUCTION).
class Translation extends Equatable {
  const Translation({
    required this.text,
    required this.sourceLanguage,
    required this.targetLanguage,
    required this.confidence,
    this.viaPivot = false,
  });

  final String text;
  final Language sourceLanguage;
  final Language targetLanguage;
  final double confidence;

  /// `true` si la traduction passe par le français comme langue pivot (§6.2).
  final bool viaPivot;

  @override
  List<Object?> get props => [
    text,
    sourceLanguage,
    targetLanguage,
    confidence,
    viaPivot,
  ];
}

/// Informations audio d'un message (table AUDIO).
///
/// Les fichiers ne sont jamais exposés directement : on demande une URL
/// signée temporaire au moment de la lecture (§9.3).
class AudioInfo extends Equatable {
  const AudioInfo({
    required this.duration,
    this.originalAvailable = false,
    this.translatedAvailable = false,
  });

  final Duration duration;
  final bool originalAvailable;

  /// Audio généré par la synthèse vocale dans la langue du destinataire.
  final bool translatedAvailable;

  @override
  List<Object?> get props => [duration, originalAvailable, translatedAvailable];
}

/// Codes d'erreur de traitement (tableau 12 du cahier des charges).
abstract final class ProcessingErrorCode {
  static const asrLowConfidence = 'ASR_LOW_CONFIDENCE';
  static const asrFailed = 'ASR_FAILED';
  static const nmtUncertain = 'NMT_UNCERTAIN';
  static const nmtFailed = 'NMT_FAILED';
  static const ttsUnavailable = 'TTS_UNAVAILABLE';
  static const languageUnidentified = 'LANGUAGE_UNIDENTIFIED';
  static const serviceUnavailable = 'SERVICE_UNAVAILABLE';

  /// Message abandonné par son expéditeur, qui va le répéter.
  static const cancelled = 'CANCELLED';
}

class ProcessingError extends Equatable {
  const ProcessingError({
    required this.code,
    required this.message,
    this.retryable = true,
  });

  /// Voir [ProcessingErrorCode].
  final String code;
  final String message;
  final bool retryable;

  @override
  List<Object?> get props => [code, message, retryable];
}

/// Message échangé dans une conversation (table MESSAGE).
class Message extends Equatable {
  const Message({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.type,
    required this.sentAt,
    required this.status,
    this.content,
    this.transcription,
    this.translation,
    this.audio,
    this.error,
  });

  final String id;
  final String conversationId;
  final String senderId;
  final MessageType type;
  final DateTime sentAt;
  final MessageStatus status;

  /// Texte saisi (message textuel uniquement).
  final String? content;

  /// Texte reconnu (message vocal uniquement).
  final Transcription? transcription;

  final Translation? translation;
  final AudioInfo? audio;
  final ProcessingError? error;

  /// Texte dans la langue de l'expéditeur, quel que soit le type.
  String? get originalText => content ?? transcription?.text;

  bool get isVoice => type == MessageType.voice;

  Message copyWith({
    MessageStatus? status,
    String? content,
    Transcription? transcription,
    Translation? translation,
    AudioInfo? audio,
    ProcessingError? error,
    bool clearError = false,
  }) => Message(
    id: id,
    conversationId: conversationId,
    senderId: senderId,
    type: type,
    sentAt: sentAt,
    status: status ?? this.status,
    content: content ?? this.content,
    transcription: transcription ?? this.transcription,
    translation: translation ?? this.translation,
    audio: audio ?? this.audio,
    error: clearError ? null : (error ?? this.error),
  );

  @override
  List<Object?> get props => [
    id,
    conversationId,
    senderId,
    type,
    sentAt,
    status,
    content,
    transcription,
    translation,
    audio,
    error,
  ];
}
