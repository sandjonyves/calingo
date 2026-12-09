import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:uuid/uuid.dart';

import '../../features/auth/domain/app_user.dart';
import '../../features/chat/domain/message.dart';
import '../../features/chat/domain/message_repository.dart';
import '../../features/conversations/domain/conversation.dart';
import '../../features/language_processing/domain/language_services.dart';
import '../../features/turn_taking/domain/session_event.dart';
import '../../features/turn_taking/domain/turn.dart';
import '../../shared/domain/language.dart';
import '../error/failures.dart';

/// Événement temps réel, éventuellement destiné à un seul participant.
class MockEnvelope {
  const MockEnvelope(this.event, {this.onlyFor});

  final SessionEvent event;
  final String? onlyFor;
}

/// Serveur simulé, en mémoire, qui reproduit le comportement attendu du
/// backend FastAPI (docs/API_CONTRACT.md) : comptes, conversations, règles de
/// gestion, tours de parole et chaîne ASR → NMT → TTS.
///
/// Un **interlocuteur simulé** rejoint chaque nouvelle conversation et répond
/// quand on l'invite à prendre la parole : on peut ainsi tester une
/// conversation complète avec un seul appareil.
///
/// Toutes les données sont perdues au redémarrage de l'application.
class MockBackend {
  MockBackend({
    required this.asr,
    required this.translation,
    required this.tts,
    Random? random,
    this.latency = 1,
    this.inviteTimeout = const Duration(seconds: 30),
    this.seedDemoData = true,
  }) : _random = random ?? Random() {
    if (seedDemoData) _seed();
  }

  final AsrService asr;
  final TranslationService translation;
  final TtsService tts;

  /// Multiplicateur des délais simulés (0 dans les tests).
  final double latency;
  final Duration inviteTimeout;
  final bool seedDemoData;

  /// Seuils de décision (§6.5), normalement fixés par le backend.
  static const asrRejectBelow = .35;
  static const asrConfirmBelow = .6;
  static const nmtUncertainBelow = .5;

  static const demoEmail = 'demo@calingo.cm';
  static const demoPassword = 'demo1234';

  final Random _random;
  final _uuid = const Uuid();

  final _users = <String, AppUser>{};
  final _passwords = <String, String>{};
  final _bots = <String>{};
  final _botRetried = <String>{};
  final _conversations = <String, Conversation>{};
  final _messages = <String, List<Message>>{};
  final _turns = <String, Turn>{};
  final _online = <String, Set<String>>{};
  final _inviteTimers = <String, Timer>{};
  final _voiceAudio = <String, Uint8List>{};
  final _voicePaths = <String, String>{};
  final _ttsAudio = <String, Uint8List>{};
  final _controllers = <String, StreamController<MockEnvelope>>{};
  bool _disposed = false;

  // ---------------------------------------------------------------------------
  // Comptes
  // ---------------------------------------------------------------------------

  AppUser signUp({
    required String name,
    required String email,
    required String password,
    required Language language,
  }) {
    final normalized = email.trim().toLowerCase();
    if (_users.values.any((u) => u.email == normalized)) {
      throw const AuthFailure(
        'Un compte existe déjà avec cette adresse.',
        code: 'EMAIL_TAKEN',
      );
    }
    if (password.length < 6) {
      throw const AuthFailure(
        'Le mot de passe doit contenir au moins 6 caractères.',
        code: 'WEAK_PASSWORD',
      );
    }
    final user = AppUser(
      id: _uuid.v4(),
      name: name.trim(),
      email: normalized,
      language: language,
    );
    _users[user.id] = user;
    _passwords[user.id] = password;
    return user;
  }

  AppUser signIn(String email, String password) {
    final normalized = email.trim().toLowerCase();
    for (final user in _users.values) {
      if (user.email == normalized && _passwords[user.id] == password) {
        return user;
      }
    }
    throw const AuthFailure(
      'Adresse ou mot de passe incorrect.',
      code: 'INVALID_CREDENTIALS',
    );
  }

  AppUser? userById(String id) => _users[id];

  AppUser updateUser(String userId, {String? name, Language? language}) {
    final user = _requireUser(
      userId,
    ).copyWith(name: name?.trim(), language: language);
    _users[userId] = user;
    return user;
  }

  // ---------------------------------------------------------------------------
  // Conversations
  // ---------------------------------------------------------------------------

  List<Conversation> conversationsOf(String userId) {
    final list =
        _conversations.values
            .where((c) => c.participant(userId) != null)
            .toList()
          ..sort((a, b) => b.lastActivity.compareTo(a.lastActivity));
    return list;
  }

  Conversation createConversation(String userId) {
    final user = _requireUser(userId);
    final conversation = Conversation(
      id: _uuid.v4(),
      createdAt: DateTime.now(),
      status: ConversationStatus.waiting,
      inviteCode: _newInviteCode(),
      participants: [_participantOf(user)],
    );
    _store(conversation);

    // L'interlocuteur simulé rejoint la conversation après quelques instants.
    final bot = _botFor(user.language.counterpart);
    unawaited(
      _wait(2500).then((_) {
        if (_disposed) return;
        final current = _conversations[conversation.id];
        if (current != null && !current.isFull) {
          _addParticipant(current, _users[bot]!);
          _setOnline(conversation.id, bot, online: true);
        }
      }),
    );
    return conversation;
  }

  Conversation joinConversation(String userId, String inviteCode) {
    final user = _requireUser(userId);
    final code = inviteCode.trim().toUpperCase();
    final conversation = _conversations.values
        .where((c) => c.inviteCode == code)
        .firstOrNull;
    if (conversation == null) {
      throw const BusinessRuleFailure(
        'Aucune conversation ne correspond à ce code.',
        code: 'INVALID_CODE',
      );
    }
    if (conversation.participant(userId) != null) return conversation;
    if (conversation.status == ConversationStatus.closed) {
      throw const BusinessRuleFailure(
        'Cette conversation est fermée.',
        code: 'CONVERSATION_CLOSED',
      );
    }
    if (conversation.isFull) {
      throw const BusinessRuleFailure(
        'Cette conversation a déjà deux participants.',
        code: 'CONVERSATION_FULL',
      );
    }
    if (conversation.participants.any((p) => p.language == user.language)) {
      throw BusinessRuleFailure(
        'Votre interlocuteur parle aussi ${user.language.label.toLowerCase()} : '
        'une conversation réunit un locuteur bamoun et un locuteur ewondo.',
        code: 'SAME_LANGUAGE',
      );
    }
    return _addParticipant(conversation, user);
  }

  Conversation conversation(String userId, String conversationId) =>
      _requireMember(userId, conversationId);

  Conversation closeConversation(String userId, String conversationId) {
    final closed = _requireMember(
      userId,
      conversationId,
    ).copyWith(status: ConversationStatus.closed);
    _store(closed);
    _cancelInvite(conversationId);
    _setTurn(conversationId, const Turn.free());
    _emit(conversationId, const ConversationClosed());
    return closed;
  }

  // ---------------------------------------------------------------------------
  // Messages
  // ---------------------------------------------------------------------------

  List<Message> messages(
    String userId,
    String conversationId, {
    DateTime? before,
    int limit = 50,
  }) {
    _requireMember(userId, conversationId);
    var list = _messages[conversationId] ?? const <Message>[];
    if (before != null) {
      list = list.where((m) => m.sentAt.isBefore(before)).toList();
    }
    return list.length <= limit
        ? List.of(list)
        : list.sublist(list.length - limit);
  }

  Message sendText(
    String userId,
    String conversationId,
    String content, {
    bool audioRequested = false,
  }) {
    final text = content.trim();
    if (text.isEmpty) {
      throw const BusinessRuleFailure(
        'Le message est vide.',
        code: 'EMPTY_MESSAGE',
      );
    }
    _requireCanSpeak(userId, conversationId);
    final message = Message(
      id: _uuid.v4(),
      conversationId: conversationId,
      senderId: userId,
      type: MessageType.text,
      sentAt: DateTime.now(),
      status: MessageStatus.translating,
      content: text,
    );
    _startProcessing(message, audioRequested: audioRequested);
    return message;
  }

  Message sendVoice(
    String userId,
    String conversationId,
    VoiceRecording recording,
    Uint8List bytes,
  ) {
    _requireCanSpeak(userId, conversationId);
    final message = Message(
      id: _uuid.v4(),
      conversationId: conversationId,
      senderId: userId,
      type: MessageType.voice,
      sentAt: DateTime.now(),
      status: MessageStatus.transcribing,
      audio: AudioInfo(duration: recording.duration, originalAvailable: true),
    );
    _voiceAudio[message.id] = bytes;
    _voicePaths[message.id] = recording.path;
    _startProcessing(message, audioRequested: true);
    return message;
  }

  Message confirm(String userId, String messageId, {String? correctedText}) {
    final message = _requireOwnMessage(userId, messageId);
    if (message.status != MessageStatus.needsConfirmation) {
      throw const BusinessRuleFailure(
        "Ce message n'attend pas de confirmation.",
        code: 'INVALID_STATE',
      );
    }
    final corrected = correctedText?.trim();
    final updated = message.copyWith(
      status: MessageStatus.translating,
      transcription: corrected == null || corrected.isEmpty
          ? message.transcription
          : Transcription(text: corrected, confidence: 1),
      clearError: true,
    );
    _upsert(updated);
    unawaited(_translateAndDeliver(updated, audioRequested: true));
    return updated;
  }

  Message cancel(String userId, String messageId) {
    final message = _requireOwnMessage(userId, messageId);
    if (message.status != MessageStatus.needsConfirmation) {
      throw const BusinessRuleFailure(
        "Ce message n'attend pas de confirmation.",
        code: 'INVALID_STATE',
      );
    }
    final cancelled = message.copyWith(
      status: MessageStatus.failed,
      error: const ProcessingError(
        code: ProcessingErrorCode.cancelled,
        message: 'Message annulé.',
        retryable: false,
      ),
    );
    _upsert(cancelled);
    _setTurn(
      message.conversationId,
      Turn(phase: TurnPhase.speaking, holderId: userId),
    );
    return cancelled;
  }

  Message retry(String userId, String messageId) {
    final message = _requireOwnMessage(userId, messageId);
    _requireCanSpeak(userId, message.conversationId);
    if (message.status != MessageStatus.failed ||
        !(message.error?.retryable ?? false)) {
      throw const BusinessRuleFailure(
        'Ce message ne peut pas être renvoyé.',
        code: 'INVALID_STATE',
      );
    }
    final restarted = message.copyWith(
      status: message.isVoice && message.transcription == null
          ? MessageStatus.transcribing
          : MessageStatus.translating,
      clearError: true,
    );
    _startProcessing(restarted, audioRequested: message.isVoice);
    return restarted;
  }

  Uri audioUrl(String userId, String messageId, AudioKind kind) {
    final message = _findMessage(messageId);
    _requireMember(userId, message.conversationId);
    if (kind == AudioKind.original) {
      final path = _voicePaths[messageId];
      if (path != null && path.isNotEmpty) {
        return path.contains(':') ? Uri.parse(path) : Uri.file(path);
      }
    } else {
      final bytes = _ttsAudio[messageId];
      if (bytes != null) {
        return Uri.dataFromBytes(bytes, mimeType: 'audio/wav');
      }
    }
    throw const BusinessRuleFailure(
      "L'audio de ce message n'est pas disponible.",
      code: 'AUDIO_UNAVAILABLE',
    );
  }

  // ---------------------------------------------------------------------------
  // Temps réel et tours de parole
  // ---------------------------------------------------------------------------

  Stream<MockEnvelope> events(String conversationId) =>
      _controller(conversationId).stream;

  SessionSnapshot snapshot(String userId, String conversationId) =>
      SessionSnapshot(
        conversation: _requireMember(userId, conversationId),
        turn: _turns[conversationId] ?? const Turn.free(),
        onlineUserIds: Set.of(_online[conversationId] ?? const <String>{}),
      );

  void setOnline(String userId, String conversationId, {required bool online}) {
    _requireMember(userId, conversationId);
    _setOnline(conversationId, userId, online: online);
  }

  /// Demande de parole : accordée au premier demandeur valide (RG04).
  void requestTurn(String userId, String conversationId) {
    final conversation = _requireMember(userId, conversationId);
    final turn = _turns[conversationId] ?? const Turn.free();
    final invitedMe = turn.phase == TurnPhase.inviting && turn.isHeldBy(userId);
    if (conversation.status != ConversationStatus.active) {
      _emit(conversationId, const TurnDenied('NOT_ACTIVE'), onlyFor: userId);
      return;
    }
    if (turn.phase == TurnPhase.speaking && turn.isHeldBy(userId)) return;
    if (turn.phase != TurnPhase.free && !invitedMe) {
      _emit(conversationId, const TurnDenied('BUSY'), onlyFor: userId);
      return;
    }
    _cancelInvite(conversationId);
    _setTurn(conversationId, Turn(phase: TurnPhase.speaking, holderId: userId));
  }

  void releaseTurn(String userId, String conversationId) {
    _requireMember(userId, conversationId);
    final turn = _turns[conversationId] ?? const Turn.free();
    if (turn.phase == TurnPhase.speaking && turn.isHeldBy(userId)) {
      _setTurn(
        conversationId,
        const Turn.free(),
        reason: TurnReleaseReason.released,
      );
    }
  }

  void acceptTurn(String userId, String conversationId) {
    final turn = _turns[conversationId] ?? const Turn.free();
    if (turn.phase == TurnPhase.inviting && turn.isHeldBy(userId)) {
      requestTurn(userId, conversationId);
    }
  }

  void declineTurn(String userId, String conversationId) {
    _requireMember(userId, conversationId);
    final turn = _turns[conversationId] ?? const Turn.free();
    if (turn.phase == TurnPhase.inviting && turn.isHeldBy(userId)) {
      _cancelInvite(conversationId);
      _setTurn(
        conversationId,
        const Turn.free(),
        reason: TurnReleaseReason.declined,
      );
    }
  }

  /// Arrête les minuteries et ferme les flux. Ne bloque pas : la fermeture
  /// des flux se termine en arrière-plan.
  Future<void> dispose() async {
    _disposed = true;
    for (final timer in _inviteTimers.values) {
      timer.cancel();
    }
    _inviteTimers.clear();
    for (final controller in _controllers.values) {
      unawaited(controller.close());
    }
  }

  // ---------------------------------------------------------------------------
  // Chaîne de traitement linguistique
  // ---------------------------------------------------------------------------

  void _startProcessing(Message message, {required bool audioRequested}) {
    _setTurn(
      message.conversationId,
      Turn(phase: TurnPhase.processing, holderId: message.senderId),
    );
    _upsert(message);
    unawaited(_process(message, audioRequested: audioRequested));
  }

  Future<void> _process(Message message, {required bool audioRequested}) async {
    var current = message;
    if (current.isVoice && current.transcription == null) {
      final sender = _users[current.senderId]!;
      final ScoredText recognized;
      try {
        recognized = await asr.transcribe(
          _voiceAudio[current.id] ?? Uint8List(0),
          sender.language,
        );
      } on ProcessingFailure catch (f) {
        return _fail(
          current,
          f.code ?? ProcessingErrorCode.asrFailed,
          f.message,
        );
      }
      if (_disposed) return;

      final transcription = Transcription(
        text: recognized.text,
        confidence: recognized.confidence,
      );
      if (recognized.confidence < asrRejectBelow) {
        return _fail(
          current.copyWith(transcription: transcription),
          ProcessingErrorCode.asrLowConfidence,
          "Le message n'a pas été bien compris. Merci de le répéter.",
          retryable: false,
        );
      }
      current = current.copyWith(transcription: transcription);
      if (recognized.confidence < asrConfirmBelow) {
        // RG11 : on demande à l'expéditeur de confirmer plutôt que de
        // transmettre un résultat incertain. Le tour reste en traitement.
        _upsert(current.copyWith(status: MessageStatus.needsConfirmation));
        return;
      }
      current = current.copyWith(status: MessageStatus.translating);
      _upsert(current);
    }
    await _translateAndDeliver(current, audioRequested: audioRequested);
  }

  Future<void> _translateAndDeliver(
    Message message, {
    required bool audioRequested,
  }) async {
    final conversation = _conversations[message.conversationId]!;
    final sender = conversation.participant(message.senderId)!;
    final recipient = conversation.otherThan(message.senderId)!;
    final source = message.originalText ?? '';

    final ScoredText translated;
    try {
      translated = await translation.translate(
        source,
        from: sender.language,
        to: recipient.language,
      );
    } on ProcessingFailure catch (f) {
      return _fail(message, f.code ?? ProcessingErrorCode.nmtFailed, f.message);
    }
    if (_disposed) return;

    var current = message.copyWith(
      translation: Translation(
        text: translated.text,
        sourceLanguage: sender.language,
        targetLanguage: recipient.language,
        confidence: translated.confidence,
        viaPivot: true,
      ),
      error: translated.confidence < nmtUncertainBelow
          ? const ProcessingError(
              code: ProcessingErrorCode.nmtUncertain,
              message: 'Traduction incertaine : vérifiez le texte original.',
            )
          : null,
    );

    if (audioRequested) {
      current = current.copyWith(status: MessageStatus.synthesizing);
      _upsert(current);
      try {
        final audio = await tts.synthesize(translated.text, recipient.language);
        if (_disposed) return;
        _ttsAudio[current.id] = audio;
        current = current.copyWith(
          audio: AudioInfo(
            duration:
                current.audio?.duration ?? const Duration(milliseconds: 700),
            originalAvailable: current.audio?.originalAvailable ?? false,
            translatedAvailable: true,
          ),
        );
      } on ProcessingFailure catch (f) {
        // La synthèse est facultative (RG08) : le texte traduit est remis.
        current = current.copyWith(
          error: ProcessingError(
            code: f.code ?? ProcessingErrorCode.ttsUnavailable,
            message: f.message,
            retryable: false,
          ),
        );
      }
    }

    _upsert(current.copyWith(status: MessageStatus.delivered));
    _invite(message.conversationId, recipient.userId);
  }

  void _fail(
    Message message,
    String code,
    String text, {
    bool retryable = true,
  }) {
    if (_disposed) return;
    _upsert(
      message.copyWith(
        status: MessageStatus.failed,
        error: ProcessingError(code: code, message: text, retryable: retryable),
      ),
    );
    // L'expéditeur garde la parole pour réessayer ou répéter.
    _setTurn(
      message.conversationId,
      Turn(phase: TurnPhase.speaking, holderId: message.senderId),
    );
    if (_bots.contains(message.senderId)) {
      unawaited(_botRecover(message, retryable: retryable));
    }
  }

  /// L'interlocuteur simulé réessaie une fois, puis rend la parole : il ne
  /// doit jamais bloquer la conversation.
  Future<void> _botRecover(Message message, {required bool retryable}) async {
    await _wait(1500);
    if (_disposed) return;
    final turn = _turns[message.conversationId];
    if (turn?.phase != TurnPhase.speaking ||
        !turn!.isHeldBy(message.senderId)) {
      return;
    }
    if (retryable && _botRetried.add(message.id)) {
      try {
        retry(message.senderId, message.id);
        return;
      } on Failure {
        // On rend la parole ci-dessous.
      }
    }
    releaseTurn(message.senderId, message.conversationId);
  }

  /// Après la remise d'un message, le destinataire est invité à répondre
  /// (RG09) ; sans réponse dans le délai, la parole redevient libre (RG10).
  void _invite(String conversationId, String userId) {
    _cancelInvite(conversationId);
    _setTurn(
      conversationId,
      Turn(
        phase: TurnPhase.inviting,
        holderId: userId,
        expiresAt: DateTime.now().add(inviteTimeout),
      ),
    );
    _inviteTimers[conversationId] = Timer(inviteTimeout, () {
      final turn = _turns[conversationId];
      if (turn?.phase == TurnPhase.inviting && turn!.isHeldBy(userId)) {
        _setTurn(
          conversationId,
          const Turn.free(),
          reason: TurnReleaseReason.timeout,
        );
      }
    });
    if (_bots.contains(userId)) unawaited(_botReply(conversationId, userId));
  }

  // ---------------------------------------------------------------------------
  // Interlocuteur simulé
  // ---------------------------------------------------------------------------

  static const _botReplies = [
    "D'accord, je t'écoute.",
    'Oui, je comprends.',
    'Peux-tu répéter plus lentement ?',
    'Très bien, à tout à l’heure.',
    'Le prix me convient.',
  ];

  Future<void> _botReply(String conversationId, String botId) async {
    await _wait(1500);
    if (_disposed) return;
    final turn = _turns[conversationId];
    if (turn?.phase != TurnPhase.inviting || !turn!.isHeldBy(botId)) return;
    acceptTurn(botId, conversationId);
    await _wait(2000);
    if (_disposed) return;
    final reply = _botReplies[_random.nextInt(_botReplies.length)];
    try {
      sendText(botId, conversationId, reply, audioRequested: true);
    } on Failure {
      // Le tour a changé entre-temps : l'interlocuteur n'insiste pas.
    }
  }

  String _botFor(Language language) =>
      _bots.firstWhere((id) => _users[id]!.language == language);

  // ---------------------------------------------------------------------------
  // Outils internes
  // ---------------------------------------------------------------------------

  void _seed() {
    signUp(
      name: 'Utilisateur démo',
      email: demoEmail,
      password: demoPassword,
      language: Language.bamoun,
    );
    final njoya = _createBot('Njoya (simulé)', Language.bamoun);
    final ateba = _createBot('Ateba (simulé)', Language.ewondo);
    final now = DateTime.now();

    // Codes à saisir pour tester l'écran « Rejoindre ».
    _store(
      Conversation(
        id: _uuid.v4(),
        createdAt: now,
        status: ConversationStatus.waiting,
        inviteCode: 'DEMOBA',
        participants: [_participantOf(njoya)],
      ),
    );
    _store(
      Conversation(
        id: _uuid.v4(),
        createdAt: now,
        status: ConversationStatus.waiting,
        inviteCode: 'DEMOEW',
        participants: [_participantOf(ateba)],
      ),
    );
    _store(
      Conversation(
        id: _uuid.v4(),
        createdAt: now,
        status: ConversationStatus.active,
        inviteCode: 'PLEIN1',
        participants: [_participantOf(njoya), _participantOf(ateba)],
      ),
    );
  }

  AppUser _createBot(String name, Language language) {
    final bot = AppUser(
      id: _uuid.v4(),
      name: name,
      email: '${language.code}.bot@calingo.local',
      language: language,
    );
    _users[bot.id] = bot;
    _bots.add(bot.id);
    return bot;
  }

  Conversation _addParticipant(Conversation conversation, AppUser user) {
    final participant = _participantOf(user);
    final updated = conversation.copyWith(
      participants: [...conversation.participants, participant],
      status: ConversationStatus.active,
    );
    _store(updated);
    _emit(conversation.id, ParticipantJoined(participant));
    for (final p in conversation.participants) {
      if (_bots.contains(p.userId)) {
        _setOnline(conversation.id, p.userId, online: true);
      }
    }
    return updated;
  }

  Participant _participantOf(AppUser user) =>
      Participant(userId: user.id, name: user.name, language: user.language);

  void _store(Conversation conversation) =>
      _conversations[conversation.id] = conversation;

  void _upsert(Message message) {
    final list = _messages.putIfAbsent(message.conversationId, () => []);
    final index = list.indexWhere((m) => m.id == message.id);
    if (index == -1) {
      list.add(message);
    } else {
      list[index] = message;
    }
    final conversation = _conversations[message.conversationId];
    if (conversation != null) {
      _store(conversation.copyWith(lastMessage: message));
    }
    _emit(message.conversationId, MessageUpserted(message));
  }

  void _setTurn(String conversationId, Turn turn, {TurnReleaseReason? reason}) {
    _turns[conversationId] = turn;
    _emit(conversationId, TurnChanged(turn, releaseReason: reason));
  }

  void _cancelInvite(String conversationId) =>
      _inviteTimers.remove(conversationId)?.cancel();

  void _setOnline(
    String conversationId,
    String userId, {
    required bool online,
  }) {
    final set = _online.putIfAbsent(conversationId, () => <String>{});
    final changed = online ? set.add(userId) : set.remove(userId);
    if (changed) {
      _emit(conversationId, PresenceChanged(userId: userId, online: online));
    }
  }

  StreamController<MockEnvelope> _controller(String conversationId) =>
      _controllers.putIfAbsent(
        conversationId,
        StreamController<MockEnvelope>.broadcast,
      );

  void _emit(String conversationId, SessionEvent event, {String? onlyFor}) {
    if (_disposed) return;
    _controller(conversationId).add(MockEnvelope(event, onlyFor: onlyFor));
  }

  AppUser _requireUser(String userId) {
    final user = _users[userId];
    if (user == null) {
      throw const AuthFailure('Session expirée.', code: 'UNAUTHENTICATED');
    }
    return user;
  }

  /// Contrôle d'accès : seuls les participants voient une conversation (§9.1).
  Conversation _requireMember(String userId, String conversationId) {
    final conversation = _conversations[conversationId];
    if (conversation == null || conversation.participant(userId) == null) {
      throw const BusinessRuleFailure(
        'Conversation introuvable.',
        code: 'NOT_FOUND',
      );
    }
    return conversation;
  }

  void _requireCanSpeak(String userId, String conversationId) {
    final conversation = _requireMember(userId, conversationId);
    if (conversation.status != ConversationStatus.active) {
      throw const BusinessRuleFailure(
        "Votre interlocuteur n'a pas encore rejoint la conversation.",
        code: 'CONVERSATION_NOT_ACTIVE',
      );
    }
    final turn = _turns[conversationId] ?? const Turn.free();
    if (!turn.canSpeak(userId)) {
      throw const BusinessRuleFailure(
        "Ce n'est pas votre tour de parole.",
        code: 'NOT_YOUR_TURN',
      );
    }
  }

  Message _findMessage(String messageId) {
    for (final list in _messages.values) {
      for (final m in list) {
        if (m.id == messageId) return m;
      }
    }
    throw const BusinessRuleFailure('Message introuvable.', code: 'NOT_FOUND');
  }

  Message _requireOwnMessage(String userId, String messageId) {
    final message = _findMessage(messageId);
    if (message.senderId != userId) {
      throw const BusinessRuleFailure(
        'Message introuvable.',
        code: 'NOT_FOUND',
      );
    }
    return message;
  }

  String _newInviteCode() {
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    String code;
    do {
      code = List.generate(
        6,
        (_) => alphabet[_random.nextInt(alphabet.length)],
      ).join();
    } while (_conversations.values.any((c) => c.inviteCode == code));
    return code;
  }

  Future<void> _wait(int milliseconds) => Future<void>.delayed(
    Duration(milliseconds: (milliseconds * latency).round()),
  );
}
