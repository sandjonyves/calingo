import 'package:calingo/features/conversations/domain/conversation.dart';
import 'package:calingo/features/turn_taking/domain/session_channel.dart';
import 'package:calingo/features/turn_taking/domain/turn.dart';
import 'package:calingo/features/turn_taking/presentation/turn_view.dart';
import 'package:calingo/shared/domain/language.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final active = Conversation(
    id: 'c',
    createdAt: DateTime.utc(2026),
    status: ConversationStatus.active,
    inviteCode: 'ABCDEF',
    participants: const [
      Participant(userId: 'me', name: 'Moi', language: Language.bamoun),
      Participant(userId: 'other', name: 'Autre', language: Language.ewondo),
    ],
  );

  TurnViewKind kind(
    Turn turn, {
    Conversation? conversation,
    ConnectionStatus connection = ConnectionStatus.connected,
    bool pending = false,
  }) => TurnView.of(
    conversation: conversation ?? active,
    turn: turn,
    myId: 'me',
    connection: connection,
    requestPending: pending,
  ).kind;

  test('parole libre : demander, puis demande en cours', () {
    expect(kind(const Turn.free()), TurnViewKind.free);
    expect(kind(const Turn.free(), pending: true), TurnViewKind.requesting);
  });

  test('seul le détenteur peut composer', () {
    const mine = Turn(phase: TurnPhase.speaking, holderId: 'me');
    const theirs = Turn(phase: TurnPhase.speaking, holderId: 'other');
    expect(kind(mine), TurnViewKind.mySpeaking);
    expect(kind(theirs), TurnViewKind.otherSpeaking);
    expect(
      TurnView.of(
        conversation: active,
        turn: mine,
        myId: 'me',
        connection: ConnectionStatus.connected,
        requestPending: false,
      ).canCompose,
      isTrue,
    );
  });

  test('traitement et invitation selon le destinataire', () {
    expect(
      kind(const Turn(phase: TurnPhase.processing, holderId: 'me')),
      TurnViewKind.myProcessing,
    );
    expect(
      kind(const Turn(phase: TurnPhase.processing, holderId: 'other')),
      TurnViewKind.otherProcessing,
    );
    expect(
      kind(const Turn(phase: TurnPhase.inviting, holderId: 'me')),
      TurnViewKind.invitedMe,
    );
    expect(
      kind(const Turn(phase: TurnPhase.inviting, holderId: 'other')),
      TurnViewKind.waitingOtherReply,
    );
  });

  test('hors ligne, en attente ou fermée : aucune action', () {
    const free = Turn.free();
    expect(
      kind(free, connection: ConnectionStatus.reconnecting),
      TurnViewKind.offline,
    );
    expect(
      kind(
        free,
        conversation: active.copyWith(status: ConversationStatus.waiting),
      ),
      TurnViewKind.waitingParticipant,
    );
    expect(
      kind(
        free,
        conversation: active.copyWith(status: ConversationStatus.closed),
      ),
      TurnViewKind.closed,
    );
  });
}
