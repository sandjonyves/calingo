import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/error/failures.dart';
import '../../conversations/domain/conversation.dart';
import '../../conversations/domain/conversation_repository.dart';
import '../../turn_taking/domain/session_channel.dart';
import '../../turn_taking/domain/session_event.dart';
import '../../turn_taking/domain/turn.dart';
import '../../turn_taking/presentation/turn_view.dart';
import '../domain/message.dart';
import '../domain/message_repository.dart';

/// Information ponctuelle à afficher (SnackBar).
class Notice extends Equatable {
  const Notice(this.id, this.message, {this.isError = false});

  final int id;
  final String message;
  final bool isError;

  @override
  List<Object?> get props => [id, message, isError];
}

class ConversationState extends Equatable {
  const ConversationState({
    required this.myId,
    this.loading = true,
    this.fatalError,
    this.conversation,
    this.messages = const [],
    this.turn = const Turn.free(),
    this.onlineUserIds = const {},
    this.connection = ConnectionStatus.connecting,
    this.requestPending = false,
    this.notice,
  });

  final String myId;
  final bool loading;

  /// Erreur empêchant d'afficher la conversation (accès refusé, réseau…).
  final String? fatalError;
  final Conversation? conversation;

  /// Messages triés du plus ancien au plus récent.
  final List<Message> messages;
  final Turn turn;
  final Set<String> onlineUserIds;
  final ConnectionStatus connection;

  /// Demande de parole envoyée, réponse du serveur attendue.
  final bool requestPending;
  final Notice? notice;

  Participant? get other => conversation?.otherThan(myId);
  Participant? get me => conversation?.participant(myId);

  bool get otherOnline =>
      other != null && onlineUserIds.contains(other!.userId);

  TurnView get turnView => TurnView.of(
    conversation: conversation,
    turn: turn,
    myId: myId,
    connection: connection,
    requestPending: requestPending,
  );

  ConversationState copyWith({
    bool? loading,
    String? fatalError,
    Conversation? conversation,
    List<Message>? messages,
    Turn? turn,
    Set<String>? onlineUserIds,
    ConnectionStatus? connection,
    bool? requestPending,
    Notice? notice,
  }) => ConversationState(
    myId: myId,
    loading: loading ?? this.loading,
    fatalError: fatalError ?? this.fatalError,
    conversation: conversation ?? this.conversation,
    messages: messages ?? this.messages,
    turn: turn ?? this.turn,
    onlineUserIds: onlineUserIds ?? this.onlineUserIds,
    connection: connection ?? this.connection,
    requestPending: requestPending ?? this.requestPending,
    notice: notice ?? this.notice,
  );

  @override
  List<Object?> get props => [
    myId,
    loading,
    fatalError,
    conversation,
    messages,
    turn,
    onlineUserIds,
    connection,
    requestPending,
    notice,
  ];
}

/// Écran de conversation : messages, tours de parole et temps réel.
///
/// Le serveur fait autorité sur l'état du tour et des messages ; ce cubit
/// envoie des commandes et applique les événements reçus (EF11).
class ConversationCubit extends Cubit<ConversationState> {
  ConversationCubit({
    required this.conversationId,
    required String myId,
    required ConversationRepository conversations,
    required MessageRepository messages,
    required SessionChannel channel,
  }) : _conversations = conversations,
       _messages = messages,
       _channel = channel,
       super(ConversationState(myId: myId));

  final String conversationId;
  final ConversationRepository _conversations;
  final MessageRepository _messages;
  final SessionChannel _channel;
  final _subscriptions = <StreamSubscription<Object?>>[];
  int _noticeId = 0;

  SessionChannel get channel => _channel;

  Future<void> start() async {
    _subscriptions
      ..add(_channel.events.listen(_onEvent))
      ..add(_channel.connectionStatus.listen(_onConnection));
    try {
      final results = await Future.wait([
        _conversations.get(conversationId),
        _messages.fetch(conversationId),
      ]);
      if (isClosed) return;
      emit(
        state.copyWith(
          loading: false,
          conversation: results[0] as Conversation,
          messages: _sorted(results[1] as List<Message>),
        ),
      );
      await _channel.connect(conversationId);
    } on Failure catch (f) {
      if (!isClosed) {
        emit(state.copyWith(loading: false, fatalError: f.message));
      }
    }
  }

  // --- Tours de parole -------------------------------------------------------

  void requestTurn() {
    emit(state.copyWith(requestPending: true));
    _channel.requestTurn();
  }

  void releaseTurn() => _channel.releaseTurn();

  void acceptTurn() {
    emit(state.copyWith(requestPending: true));
    _channel.acceptTurn();
  }

  void declineTurn() => _channel.declineTurn();

  // --- Messages --------------------------------------------------------------

  Future<bool> sendText(String text, {bool audioRequested = false}) =>
      _guard(() async {
        final message = await _messages.sendText(
          conversationId,
          text,
          audioRequested: audioRequested,
        );
        _upsert(message, onlyIfAbsent: true);
      });

  Future<bool> sendVoice(VoiceRecording recording) => _guard(() async {
    final message = await _messages.sendVoice(conversationId, recording);
    _upsert(message, onlyIfAbsent: true);
  });

  Future<bool> confirm(String messageId, {String? correctedText}) => _guard(
    () async => _upsert(
      await _messages.confirm(messageId, correctedText: correctedText),
      onlyIfAbsent: true,
    ),
  );

  Future<bool> cancel(String messageId) => _guard(
    () async => _upsert(await _messages.cancel(messageId), onlyIfAbsent: true),
  );

  Future<bool> retry(String messageId) => _guard(
    () async => _upsert(await _messages.retry(messageId), onlyIfAbsent: true),
  );

  Future<Uri> audioUrl(String messageId, AudioKind kind) =>
      _messages.audioUrl(messageId, kind);

  Future<bool> closeConversation() => _guard(() async {
    final closed = await _conversations.close(conversationId);
    if (!isClosed) emit(state.copyWith(conversation: closed));
  });

  void notify(String message, {bool isError = false}) {
    if (!isClosed) {
      emit(
        state.copyWith(notice: Notice(++_noticeId, message, isError: isError)),
      );
    }
  }

  // --- Événements temps réel -------------------------------------------------

  void _onConnection(ConnectionStatus status) {
    if (isClosed) return;
    emit(
      state.copyWith(
        connection: status,
        requestPending: status == ConnectionStatus.connected
            ? state.requestPending
            : false,
      ),
    );
  }

  void _onEvent(SessionEvent event) {
    if (isClosed) return;
    switch (event) {
      case SessionSnapshot(
        :final conversation,
        :final turn,
        :final onlineUserIds,
      ):
        emit(
          state.copyWith(
            conversation: conversation,
            turn: turn,
            onlineUserIds: onlineUserIds,
            requestPending: false,
          ),
        );
        // Après une reconnexion, on récupère les messages manqués (RG12).
        unawaited(_refreshMessages());
      case ParticipantJoined(:final participant):
        final conversation = state.conversation;
        if (conversation != null &&
            conversation.participant(participant.userId) == null) {
          emit(
            state.copyWith(
              conversation: conversation.copyWith(
                participants: [...conversation.participants, participant],
                status: ConversationStatus.active,
              ),
            ),
          );
          notify('${participant.name} a rejoint la conversation.');
        }
      case PresenceChanged(:final userId, :final online):
        final set = Set.of(state.onlineUserIds);
        online ? set.add(userId) : set.remove(userId);
        emit(state.copyWith(onlineUserIds: set));
      case TurnChanged(:final turn, :final releaseReason):
        _onTurn(turn, releaseReason);
      case TurnDenied():
        emit(state.copyWith(requestPending: false));
        notify('Votre interlocuteur a déjà la parole. Patientez un instant.');
      case MessageUpserted(:final message):
        _upsert(message);
      case ConversationClosed():
        final conversation = state.conversation;
        if (conversation != null) {
          emit(
            state.copyWith(
              conversation: conversation.copyWith(
                status: ConversationStatus.closed,
              ),
            ),
          );
        }
      case SessionError(:final message):
        emit(state.copyWith(requestPending: false));
        notify(message, isError: true);
    }
  }

  void _onTurn(Turn turn, TurnReleaseReason? reason) {
    final previous = state.turn;
    final otherName = state.other?.name ?? 'Votre interlocuteur';
    emit(state.copyWith(turn: turn, requestPending: false));

    if (turn.phase != TurnPhase.free || reason == null) return;
    final wasMe = previous.holderId == state.myId;
    switch (reason) {
      case TurnReleaseReason.timeout when wasMe:
        notify('Délai de réponse dépassé : la parole est libre.');
      case TurnReleaseReason.timeout:
        notify('$otherName n’a pas répondu : la parole est libre.');
      case TurnReleaseReason.declined when !wasMe:
        notify('$otherName ne souhaite pas répondre pour le moment.');
      case _:
        break;
    }
  }

  Future<void> _refreshMessages() async {
    try {
      final list = await _messages.fetch(conversationId);
      if (!isClosed) emit(state.copyWith(messages: _sorted(list)));
    } on Failure {
      // Les événements temps réel continueront de compléter la liste.
    }
  }

  /// Insère ou remplace un message.
  ///
  /// Les réponses REST peuvent arriver après des événements plus récents du
  /// même message : elles ne remplacent donc jamais une version existante
  /// ([onlyIfAbsent]).
  void _upsert(Message message, {bool onlyIfAbsent = false}) {
    if (isClosed) return;
    final list = List.of(state.messages);
    final index = list.indexWhere((m) => m.id == message.id);
    if (index == -1) {
      list.add(message);
    } else if (!onlyIfAbsent) {
      list[index] = message;
    } else {
      return;
    }
    emit(state.copyWith(messages: _sorted(list)));
  }

  List<Message> _sorted(List<Message> list) =>
      List.of(list)..sort((a, b) => a.sentAt.compareTo(b.sentAt));

  Future<bool> _guard(Future<void> Function() action) async {
    try {
      await action();
      return true;
    } on Failure catch (f) {
      notify(f.message, isError: true);
    } on Object {
      notify(const UnknownFailure().message, isError: true);
    }
    return false;
  }

  @override
  Future<void> close() async {
    for (final s in _subscriptions) {
      await s.cancel();
    }
    await _channel.disconnect();
    return super.close();
  }
}
