import 'dart:math';
import 'dart:typed_data';

import 'package:calingo/core/error/failures.dart';
import 'package:calingo/core/mock/mock_backend.dart';
import 'package:calingo/features/chat/domain/message.dart';
import 'package:calingo/features/chat/domain/message_repository.dart';
import 'package:calingo/features/conversations/domain/conversation.dart';
import 'package:calingo/features/language_processing/data/mock_language_services.dart';
import 'package:calingo/features/language_processing/domain/language_services.dart';
import 'package:calingo/features/turn_taking/domain/session_event.dart';
import 'package:calingo/features/turn_taking/domain/turn.dart';
import 'package:calingo/shared/domain/language.dart';
import 'package:flutter_test/flutter_test.dart';

/// ASR dont la confiance est fixée par le test.
class _FixedAsr implements AsrService {
  double confidence = .9;

  @override
  Future<ScoredText> transcribe(Uint8List audio, Language language) async =>
      ScoredText('texte reconnu', confidence);
}

/// Traduction qui réussit une fois puis échoue toujours.
class _FailAfterFirst implements TranslationService {
  int calls = 0;

  @override
  Future<ScoredText> translate(
    String text, {
    required Language from,
    required Language to,
  }) async {
    if (calls++ == 0) return ScoredText('ok', .9);
    throw const ProcessingFailure('panne', code: 'NMT_FAILED');
  }
}

Future<void> _settle() async {
  for (var i = 0; i < 30; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Matcher _failureCode(String code) =>
    isA<Failure>().having((f) => f.code, 'code', code);

void main() {
  late _FixedAsr asr;
  late MockBackend backend;
  late String userId;

  MockBackend build({Duration inviteTimeout = const Duration(seconds: 30)}) =>
      MockBackend(
        asr: asr,
        translation: MockTranslationService(
          random: Random(1),
          latency: 0,
          failureRate: 0,
        ),
        tts: MockTtsService(random: Random(1), latency: 0, failureRate: 0),
        random: Random(1),
        latency: 0,
        inviteTimeout: inviteTimeout,
      );

  setUp(() {
    asr = _FixedAsr();
    backend = build();
    userId = backend
        .signIn(MockBackend.demoEmail, MockBackend.demoPassword)
        .id; // locuteur bamoun
  });

  tearDown(() => backend.dispose());

  /// Crée une conversation, attend l'interlocuteur simulé et prend la parole.
  Future<Conversation> activeConversation() async {
    final created = backend.createConversation(userId);
    await _settle();
    final conversation = backend.conversation(userId, created.id);
    expect(conversation.status, ConversationStatus.active);
    return conversation;
  }

  group('Conversations', () {
    test(
      "CA01 : l'interlocuteur simulé rejoint une nouvelle conversation",
      () async {
        final conversation = await activeConversation();
        expect(conversation.participants, hasLength(2));
        expect(conversation.otherThan(userId)!.language, Language.ewondo);
      },
    );

    test('CA02 : impossible de rejoindre une conversation complète', () {
      expect(
        () => backend.joinConversation(userId, 'PLEIN1'),
        throwsA(_failureCode('CONVERSATION_FULL')),
      );
    });

    test('RG02 : impossible de rejoindre un locuteur de la même langue', () {
      expect(
        () => backend.joinConversation(userId, 'DEMOBA'),
        throwsA(_failureCode('SAME_LANGUAGE')),
      );
      final joined = backend.joinConversation(userId, 'demoew');
      expect(joined.status, ConversationStatus.active);
    });

    test("§9.1 : un non-participant n'accède pas à la conversation", () async {
      final conversation = await activeConversation();
      final intruder = backend
          .signUp(
            name: 'Intrus',
            email: 'intrus@test.cm',
            password: 'secret1',
            language: Language.ewondo,
          )
          .id;
      expect(
        () => backend.conversation(intruder, conversation.id),
        throwsA(_failureCode('NOT_FOUND')),
      );
    });
  });

  group('Tours de parole', () {
    test("RG05 : pas d'envoi sans avoir la parole", () async {
      final conversation = await activeConversation();
      expect(
        () => backend.sendText(userId, conversation.id, 'Bonjour'),
        throwsA(_failureCode('NOT_YOUR_TURN')),
      );
    });

    test('CA05 : une seconde demande simultanée est refusée', () async {
      final conversation = await activeConversation();
      final botId = conversation.otherThan(userId)!.userId;
      final events = <MockEnvelope>[];
      backend.events(conversation.id).listen(events.add);

      backend
        ..requestTurn(userId, conversation.id)
        ..requestTurn(botId, conversation.id);
      await _settle();

      final turn = backend.snapshot(userId, conversation.id).turn;
      expect(turn.phase, TurnPhase.speaking);
      expect(turn.holderId, userId);
      final denied = events.where((e) => e.event is TurnDenied).single;
      expect(denied.onlyFor, botId);
    });

    test(
      'RG09 : après la remise, le destinataire est invité puis répond',
      () async {
        final conversation = await activeConversation();
        backend
          ..requestTurn(userId, conversation.id)
          ..sendText(userId, conversation.id, 'Bonjour');
        await _settle();

        final messages = backend.messages(userId, conversation.id);
        expect(messages, hasLength(2), reason: "l'interlocuteur a répondu");
        expect(messages.first.status, MessageStatus.delivered);
        expect(messages.first.translation!.targetLanguage, Language.ewondo);

        // La réponse de l'interlocuteur invite à son tour l'utilisateur.
        final turn = backend.snapshot(userId, conversation.id).turn;
        expect(turn.phase, TurnPhase.inviting);
        expect(turn.holderId, userId);
      },
    );

    test('RG10 : sans réponse dans le délai, la parole est libérée', () async {
      backend = build(inviteTimeout: const Duration(milliseconds: 50));
      userId = backend
          .signIn(MockBackend.demoEmail, MockBackend.demoPassword)
          .id;
      final conversation = await activeConversation();
      backend
        ..requestTurn(userId, conversation.id)
        ..sendText(userId, conversation.id, 'Bonjour');
      await _settle();
      expect(
        backend.snapshot(userId, conversation.id).turn.phase,
        TurnPhase.inviting,
      );

      final events = <SessionEvent>[];
      backend.events(conversation.id).listen((e) => events.add(e.event));
      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(
        backend.snapshot(userId, conversation.id).turn.phase,
        TurnPhase.free,
      );
      expect(
        events.whereType<TurnChanged>().last.releaseReason,
        TurnReleaseReason.timeout,
      );
    });
  });

  group('Incertitudes (tableau 12)', () {
    const recording = VoiceRecording(
      path: 'blob:test',
      duration: Duration(seconds: 3),
      mimeType: 'audio/webm',
    );

    Future<Message> sendVoice(Conversation conversation) async {
      backend
        ..requestTurn(userId, conversation.id)
        ..sendVoice(userId, conversation.id, recording, Uint8List(0));
      await _settle();
      return backend.messages(userId, conversation.id).first;
    }

    test('confiance ASR très faible : demander de répéter', () async {
      asr.confidence = .2;
      final conversation = await activeConversation();
      final message = await sendVoice(conversation);

      expect(message.status, MessageStatus.failed);
      expect(message.error!.code, ProcessingErrorCode.asrLowConfidence);
      // L'expéditeur garde la parole pour répéter.
      expect(
        backend.snapshot(userId, conversation.id).turn.canSpeak(userId),
        isTrue,
      );
    });

    test('transcription incertaine : confirmer puis remettre', () async {
      asr.confidence = .5;
      final conversation = await activeConversation();
      final message = await sendVoice(conversation);
      expect(message.status, MessageStatus.needsConfirmation);
      expect(
        backend.snapshot(userId, conversation.id).turn.phase,
        TurnPhase.processing,
      );

      backend.confirm(userId, message.id, correctedText: 'Texte corrigé');
      await _settle();

      final delivered = backend.messages(userId, conversation.id).first;
      expect(delivered.status, MessageStatus.delivered);
      expect(delivered.transcription!.text, 'Texte corrigé');
      expect(delivered.audio!.translatedAvailable, isTrue);
    });

    test('transcription incertaine : annuler pour répéter', () async {
      asr.confidence = .5;
      final conversation = await activeConversation();
      final message = await sendVoice(conversation);

      backend.cancel(userId, message.id);
      await _settle();

      expect(
        backend.messages(userId, conversation.id).first.error!.code,
        ProcessingErrorCode.cancelled,
      );
      expect(
        backend.snapshot(userId, conversation.id).turn.canSpeak(userId),
        isTrue,
      );
    });

    test('échec de traduction : réessayer', () async {
      final conversation = await activeConversation();
      backend
        ..requestTurn(userId, conversation.id)
        ..sendText(userId, conversation.id, 'Bonjour #erreur');
      await _settle();

      final failed = backend.messages(userId, conversation.id).first;
      expect(failed.status, MessageStatus.failed);
      expect(failed.error!.code, ProcessingErrorCode.nmtFailed);
      expect(failed.error!.retryable, isTrue);
    });

    test('traduction peu fiable : remise avec avertissement', () async {
      final conversation = await activeConversation();
      backend
        ..requestTurn(userId, conversation.id)
        ..sendText(userId, conversation.id, 'Bonjour #doute');
      await _settle();

      final message = backend.messages(userId, conversation.id).first;
      expect(message.status, MessageStatus.delivered);
      expect(message.error!.code, ProcessingErrorCode.nmtUncertain);
    });
  });

  test("l'interlocuteur simulé ne bloque jamais la parole", () async {
    await backend.dispose();
    backend = MockBackend(
      asr: asr,
      translation: _FailAfterFirst(),
      tts: MockTtsService(random: Random(1), latency: 0, failureRate: 0),
      random: Random(1),
      latency: 0,
    );
    userId = backend.signIn(MockBackend.demoEmail, MockBackend.demoPassword).id;
    final conversation = await activeConversation();
    backend
      ..requestTurn(userId, conversation.id)
      ..sendText(userId, conversation.id, 'Bonjour');
    await _settle();
    await _settle();

    final messages = backend.messages(userId, conversation.id);
    expect(messages.last.status, MessageStatus.failed);
    expect(
      backend.snapshot(userId, conversation.id).turn.phase,
      TurnPhase.free,
    );
  });

  test('toneWav produit un fichier WAV valide', () {
    final wav = toneWav(duration: const Duration(milliseconds: 100));
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
    expect(wav.length, 44 + 1600 * 2);
  });
}
