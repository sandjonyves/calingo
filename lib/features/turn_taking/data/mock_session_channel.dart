import 'dart:async';

import '../../../core/error/failures.dart';
import '../../../core/mock/mock_backend.dart';
import '../../auth/domain/auth_repository.dart';
import '../domain/session_channel.dart';
import '../domain/session_event.dart';

/// Canal temps réel simulé, branché directement sur [MockBackend].
///
/// [simulateConnectionLoss] permet de tester la reprise de session (CA12)
/// sans couper réellement le réseau.
class MockSessionChannel implements SessionChannel {
  MockSessionChannel(this._backend, this._auth);

  final MockBackend _backend;
  final AuthRepository _auth;

  final _events = StreamController<SessionEvent>.broadcast();
  final _status = StreamController<ConnectionStatus>.broadcast();
  StreamSubscription<MockEnvelope>? _subscription;
  ConnectionStatus _currentStatus = ConnectionStatus.disconnected;
  String? _conversationId;
  String? _userId;

  @override
  Stream<SessionEvent> get events => _events.stream;

  @override
  Stream<ConnectionStatus> get connectionStatus => _status.stream;

  @override
  ConnectionStatus get currentStatus => _currentStatus;

  @override
  Future<void> connect(String conversationId) async {
    _conversationId = conversationId;
    _userId = _auth.requireUserId();
    await _open(ConnectionStatus.connecting);
  }

  @override
  Future<void> disconnect() async {
    _close();
    _conversationId = null;
    _setStatus(ConnectionStatus.disconnected);
    await _events.close();
    await _status.close();
  }

  /// Coupe la connexion puis la rétablit après [downtime].
  Future<void> simulateConnectionLoss({
    Duration downtime = const Duration(seconds: 3),
  }) async {
    if (_conversationId == null) return;
    _setStatus(ConnectionStatus.reconnecting);
    _close();
    await Future<void>.delayed(downtime);
    if (_conversationId != null && !_events.isClosed) {
      await _open(ConnectionStatus.reconnecting);
    }
  }

  @override
  void requestTurn() => _send(_backend.requestTurn);

  @override
  void releaseTurn() => _send(_backend.releaseTurn);

  @override
  void acceptTurn() => _send(_backend.acceptTurn);

  @override
  void declineTurn() => _send(_backend.declineTurn);

  Future<void> _open(ConnectionStatus pending) async {
    final conversationId = _conversationId!;
    final userId = _userId!;
    _setStatus(pending);
    await Future<void>.delayed(
      Duration(milliseconds: (300 * _backend.latency).round()),
    );
    if (_events.isClosed) return;

    try {
      _subscription = _backend
          .events(conversationId)
          .where((e) => e.onlyFor == null || e.onlyFor == userId)
          .listen((e) => _events.add(e.event));
      _backend.setOnline(userId, conversationId, online: true);
      _setStatus(ConnectionStatus.connected);
      // Restauration de l'état complet à chaque (re)connexion (RG12).
      _events.add(_backend.snapshot(userId, conversationId));
    } on Failure catch (f) {
      _events.add(SessionError(code: f.code ?? 'UNKNOWN', message: f.message));
      _setStatus(ConnectionStatus.disconnected);
    }
  }

  void _close() {
    // Annulation sans attente : l'abonnement au serveur simulé est
    // synchrone, rien ne doit être récupéré après la coupure.
    unawaited(_subscription?.cancel());
    _subscription = null;
    final conversationId = _conversationId;
    final userId = _userId;
    if (conversationId != null && userId != null) {
      try {
        _backend.setOnline(userId, conversationId, online: false);
      } on Failure {
        // Conversation devenue inaccessible : rien à signaler.
      }
    }
  }

  void _send(void Function(String userId, String conversationId) action) {
    final conversationId = _conversationId;
    final userId = _userId;
    if (_currentStatus != ConnectionStatus.connected ||
        conversationId == null ||
        userId == null) {
      _events.add(
        const SessionError(
          code: 'OFFLINE',
          message: 'Connexion perdue : action impossible pour le moment.',
        ),
      );
      return;
    }
    try {
      action(userId, conversationId);
    } on Failure catch (f) {
      _events.add(SessionError(code: f.code ?? 'UNKNOWN', message: f.message));
    }
  }

  void _setStatus(ConnectionStatus status) {
    _currentStatus = status;
    if (!_status.isClosed) _status.add(status);
  }
}
