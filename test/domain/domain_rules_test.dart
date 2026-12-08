import 'package:calingo/features/chat/domain/message.dart';
import 'package:calingo/features/conversations/domain/conversation.dart';
import 'package:calingo/features/turn_taking/domain/turn.dart';
import 'package:calingo/shared/domain/language.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Language', () {
    test('le correspondant du bamoun est l’ewondo et inversement', () {
      expect(Language.bamoun.counterpart, Language.ewondo);
      expect(Language.ewondo.counterpart, Language.bamoun);
    });

    test('fromCode retrouve la langue et rejette un code inconnu', () {
      expect(Language.fromCode('ewondo'), Language.ewondo);
      expect(() => Language.fromCode('duala'), throwsArgumentError);
    });
  });

  group('Conversation', () {
    final created = DateTime.utc(2026, 12, 9);
    const a = Participant(userId: 'a', name: 'A', language: Language.bamoun);
    const b = Participant(userId: 'b', name: 'B', language: Language.ewondo);

    test('est pleine à deux participants (RG01)', () {
      final waiting = Conversation(
        id: 'c',
        createdAt: created,
        status: ConversationStatus.waiting,
        inviteCode: 'ABC123',
        participants: const [a],
      );
      expect(waiting.isFull, isFalse);
      expect(waiting.otherThan('a'), isNull);

      final full = waiting.copyWith(participants: const [a, b]);
      expect(full.isFull, isTrue);
      expect(full.otherThan('a'), b);
    });
  });

  group('Turn', () {
    test('seul le détenteur en phase speaking peut parler (RG03, RG05)', () {
      const speaking = Turn(phase: TurnPhase.speaking, holderId: 'a');
      expect(speaking.canSpeak('a'), isTrue);
      expect(speaking.canSpeak('b'), isFalse);

      const inviting = Turn(phase: TurnPhase.inviting, holderId: 'a');
      expect(inviting.canSpeak('a'), isFalse);
      expect(const Turn.free().canSpeak('a'), isFalse);
    });
  });

  group('Message', () {
    test('originalText vient du contenu ou de la transcription', () {
      final sentAt = DateTime.utc(2026, 12, 9);
      final text = Message(
        id: '1',
        conversationId: 'c',
        senderId: 'a',
        type: MessageType.text,
        sentAt: sentAt,
        status: MessageStatus.delivered,
        content: 'Bonjour',
      );
      expect(text.originalText, 'Bonjour');

      final voice = Message(
        id: '2',
        conversationId: 'c',
        senderId: 'a',
        type: MessageType.voice,
        sentAt: sentAt,
        status: MessageStatus.translating,
        transcription: const Transcription(text: 'Mbwa', confidence: .9),
      );
      expect(voice.originalText, 'Mbwa');
      expect(voice.status.isProcessing, isTrue);
    });
  });
}
