import 'dart:typed_data';

import 'package:equatable/equatable.dart';

import '../../../shared/domain/language.dart';

/// Interfaces des trois traitements linguistiques (§6).
///
/// **Où ces services sont-ils appelés ?** En production, la chaîne
/// ASR → NMT → TTS est orchestrée par le backend FastAPI : l'application
/// envoie un message et reçoit les résultats par le canal temps réel
/// (voir `MessageRepository`). Ces interfaces servent donc :
/// - au serveur simulé, qui reproduit cette chaîne en local (mode mocks) ;
/// - à brancher directement les modèles de l'équipe IA s'ils sont exposés
///   séparément, par exemple pour les tester depuis l'application.

/// Résultat accompagné d'une confiance entre 0 et 1 (§6.5).
class ScoredText extends Equatable {
  const ScoredText(this.text, this.confidence);

  final String text;
  final double confidence;

  @override
  List<Object?> get props => [text, confidence];
}

/// Reconnaissance vocale (processus P05).
abstract interface class AsrService {
  Future<ScoredText> transcribe(Uint8List audio, Language language);
}

/// Traduction automatique (processus P06).
abstract interface class TranslationService {
  Future<ScoredText> translate(
    String text, {
    required Language from,
    required Language to,
  });
}

/// Synthèse vocale (processus P07). Renvoie l'audio encodé.
abstract interface class TtsService {
  Future<Uint8List> synthesize(String text, Language language);
}
