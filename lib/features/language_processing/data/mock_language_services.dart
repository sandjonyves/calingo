import 'dart:math';
import 'dart:typed_data';

import '../../../core/error/failures.dart';
import '../../../shared/domain/language.dart';
import '../../chat/domain/message.dart';
import '../domain/language_services.dart';

/// Services linguistiques simulés, en attendant les modèles de l'équipe IA.
///
/// Ils **ne traduisent rien** : les textes produits sont marqués « simulé ».
/// Leur rôle est de reproduire le comportement des vrais services (délais,
/// niveaux de confiance variables, pannes) pour que l'interface gère tous les
/// cas du tableau 12.
///
/// Mots-clés utiles pour les démonstrations (messages textuels) :
/// - `#doute` : traduction peu fiable ;
/// - `#erreur` : échec de la traduction.

const _simulatedTag = '[simulé]';

Future<void> _delay(int milliseconds, double latency) => Future<void>.delayed(
  Duration(milliseconds: (milliseconds * latency).round()),
);

String _stripTag(String text) {
  final match = RegExp(r'^\[[^\]]*simulé\]\s*').firstMatch(text);
  return match == null ? text : text.substring(match.end);
}

class MockAsrService implements AsrService {
  MockAsrService({Random? random, this.latency = 1, this.failureRate = .15})
    : _random = random ?? Random();

  final Random _random;
  final double latency;
  final double failureRate;

  /// Phrases tirées au hasard comme « texte reconnu ».
  static const samplePhrases = [
    'Bonjour, comment vas-tu ?',
    'Je suis arrivé au marché.',
    'Combien coûte ce régime de plantain ?',
    'Où se trouve le centre de santé ?',
    'Merci beaucoup, à demain.',
  ];

  @override
  Future<ScoredText> transcribe(Uint8List audio, Language language) async {
    await _delay(1200, latency);
    final roll = _random.nextDouble();
    if (roll < failureRate / 3) {
      throw const ProcessingFailure(
        'Le service de reconnaissance vocale ne répond pas.',
        code: ProcessingErrorCode.serviceUnavailable,
      );
    }
    final phrase = samplePhrases[_random.nextInt(samplePhrases.length)];
    final double confidence;
    if (roll < failureRate) {
      confidence = .15 + _random.nextDouble() * .15; // à répéter
    } else if (roll < failureRate * 2) {
      confidence = .4 + _random.nextDouble() * .15; // à confirmer
    } else {
      confidence = .7 + _random.nextDouble() * .28;
    }
    return ScoredText('$_simulatedTag $phrase', confidence);
  }
}

class MockTranslationService implements TranslationService {
  MockTranslationService({
    Random? random,
    this.latency = 1,
    this.failureRate = .15,
  }) : _random = random ?? Random();

  final Random _random;
  final double latency;
  final double failureRate;

  @override
  Future<ScoredText> translate(
    String text, {
    required Language from,
    required Language to,
  }) async {
    await _delay(900, latency);
    if (text.contains('#erreur')) {
      throw const ProcessingFailure(
        'La traduction a échoué.',
        code: ProcessingErrorCode.nmtFailed,
      );
    }
    final roll = _random.nextDouble();
    final double confidence;
    if (text.contains('#doute')) {
      confidence = .35;
    } else if (roll < failureRate / 3) {
      throw const ProcessingFailure(
        'Le service de traduction est momentanément indisponible.',
        code: ProcessingErrorCode.serviceUnavailable,
      );
    } else if (roll < failureRate) {
      confidence = .3 + _random.nextDouble() * .15;
    } else {
      confidence = .7 + _random.nextDouble() * .27;
    }
    return ScoredText('[${to.label} · simulé] ${_stripTag(text)}', confidence);
  }
}

class MockTtsService implements TtsService {
  MockTtsService({Random? random, this.latency = 1, this.failureRate = .15})
    : _random = random ?? Random();

  final Random _random;
  final double latency;
  final double failureRate;

  /// Renvoie un court signal sonore (WAV) à la place d'une vraie voix.
  @override
  Future<Uint8List> synthesize(String text, Language language) async {
    await _delay(800, latency);
    if (_random.nextDouble() < failureRate / 2) {
      throw const ProcessingFailure(
        'La synthèse vocale est indisponible.',
        code: ProcessingErrorCode.ttsUnavailable,
        retryable: false,
      );
    }
    return toneWav(frequency: language == Language.bamoun ? 523 : 392);
  }
}

/// Génère un fichier WAV mono 16 bits contenant un bip.
Uint8List toneWav({
  double frequency = 440,
  Duration duration = const Duration(milliseconds: 700),
  int sampleRate = 16000,
}) {
  final samples = sampleRate * duration.inMilliseconds ~/ 1000;
  final dataSize = samples * 2;
  final bytes = ByteData(44 + dataSize);

  void ascii(int offset, String s) {
    for (var i = 0; i < s.length; i++) {
      bytes.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  ascii(0, 'RIFF');
  bytes.setUint32(4, 36 + dataSize, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  bytes
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little) // PCM
    ..setUint16(22, 1, Endian.little) // mono
    ..setUint32(24, sampleRate, Endian.little)
    ..setUint32(28, sampleRate * 2, Endian.little)
    ..setUint16(32, 2, Endian.little)
    ..setUint16(34, 16, Endian.little);
  ascii(36, 'data');
  bytes.setUint32(40, dataSize, Endian.little);

  final fade = sampleRate ~/ 50;
  for (var i = 0; i < samples; i++) {
    final envelope = min(1, min(i, samples - i) / fade);
    final value = sin(2 * pi * frequency * i / sampleRate) * envelope * 0.4;
    bytes.setInt16(44 + i * 2, (value * 32767).round(), Endian.little);
  }
  return bytes.buffer.asUint8List();
}
