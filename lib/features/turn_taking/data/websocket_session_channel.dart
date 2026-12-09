import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../../core/network/api_json.dart';
import '../domain/session_channel.dart';
import '../domain/session_event.dart';

/// Ouvre une connexion WebSocket ; remplaçable dans les tests.
typedef SocketConnector = WebSocketChannel Function(Uri uri);

/// Canal temps réel WebSocket (docs/API_CONTRACT.md §4).
///
/// - reconnexion automatique avec délai croissant (1 s, 2 s, 4 s… 15 s max) ;
/// - `ping` toutes les 20 s pour maintenir la connexion ;
/// - à chaque (re)connexion, le serveur renvoie `session.state`, ce qui
///   restaure l'état de la conversation (RG12, CA12).
class WebSocketSessionChannel implements SessionChannel {
  WebSocketSessionChannel({
    required this.baseUrl,
    required this.token,
    SocketConnector? connector,
    this.pingInterval = const Duration(seconds: 20),
  }) : _connector = connector ?? WebSocketChannel.connect;

  /// Ex. `wss://api.example.cm/ws`.
  final String baseUrl;
  final Future<String?> Function() token;
  final Duration pingInterval;
  final SocketConnector _connector;

  final _events = StreamController<SessionEvent>.broadcast();
  final _status = StreamController<ConnectionStatus>.broadcast();
  ConnectionStatus _currentStatus = ConnectionStatus.disconnected;

  WebSocketChannel? _socket;
  StreamSubscription<Object?>? _subscription;
  Timer? _pingTimer;
  Timer? _retryTimer;
  String? _conversationId;
  int _attempt = 0;
  bool _closedByUser = false;

  @override
  Stream<SessionEvent> get events => _events.stream;

  @override
  Stream<ConnectionStatus> get connectionStatus => _status.stream;

  @override
  ConnectionStatus get currentStatus => _currentStatus;

  @override
  Future<void> connect(String conversationId) async {
    _conversationId = conversationId;
    _closedByUser = false;
    _attempt = 0;
    await _open();
  }

  @override
  Future<void> disconnect() async {
    _closedByUser = true;
    _conversationId = null;
    _teardown();
    _setStatus(ConnectionStatus.disconnected);
    await _events.close();
    await _status.close();
  }

  @override
  void requestTurn() => _sendCommand('turn.request');

  @override
  void releaseTurn() => _sendCommand('turn.release');

  @override
  void acceptTurn() => _sendCommand('turn.accept');

  @override
  void declineTurn() => _sendCommand('turn.decline');

  // ---------------------------------------------------------------------------

  Future<void> _open() async {
    final conversationId = _conversationId;
    if (conversationId == null || _closedByUser) return;
    _setStatus(
      _attempt == 0
          ? ConnectionStatus.connecting
          : ConnectionStatus.reconnecting,
    );

    final jwt = await token();
    final base = baseUrl.endsWith('/') ? baseUrl : '$baseUrl/';
    final uri = Uri.parse(
      '${base}conversations/$conversationId',
    ).replace(queryParameters: {'token': ?jwt});

    try {
      final socket = _connector(uri);
      _socket = socket;
      await socket.ready;
      if (_closedByUser) {
        unawaited(socket.sink.close());
        return;
      }
      _subscription = socket.stream.listen(
        _onData,
        onError: (_) => _scheduleReconnect(),
        onDone: _scheduleReconnect,
        cancelOnError: true,
      );
      _attempt = 0;
      _setStatus(ConnectionStatus.connected);
      _pingTimer = Timer.periodic(pingInterval, (_) => _sendCommand('ping'));
    } on Object {
      _scheduleReconnect();
    }
  }

  void _onData(Object? raw) {
    try {
      final decoded = jsonDecode(
        raw is String ? raw : utf8.decode(raw! as List<int>),
      );
      final event = ApiJson.sessionEvent(
        (decoded as Map).cast<String, dynamic>(),
      );
      if (event != null && !_events.isClosed) _events.add(event);
    } on Object catch (e) {
      // Un message mal formé ne doit pas couper la conversation.
      debugPrint('Message temps réel ignoré : $e');
    }
  }

  void _scheduleReconnect() {
    _teardown();
    if (_closedByUser || _conversationId == null) return;
    _setStatus(ConnectionStatus.reconnecting);
    final delay = Duration(seconds: min(15, pow(2, _attempt).toInt()));
    _attempt++;
    _retryTimer = Timer(delay, () => unawaited(_open()));
  }

  void _teardown() {
    _pingTimer?.cancel();
    _retryTimer?.cancel();
    unawaited(_subscription?.cancel());
    _subscription = null;
    final socket = _socket;
    _socket = null;
    if (socket != null) unawaited(socket.sink.close());
  }

  void _sendCommand(String type) {
    final socket = _socket;
    if (_currentStatus != ConnectionStatus.connected || socket == null) {
      if (type != 'ping' && !_events.isClosed) {
        _events.add(
          const SessionError(
            code: 'OFFLINE',
            message: 'Connexion perdue : action impossible pour le moment.',
          ),
        );
      }
      return;
    }
    socket.sink.add(
      jsonEncode({
        'type': type,
        'data': <String, dynamic>{},
        'ts': DateTime.now().toUtc().toIso8601String(),
      }),
    );
  }

  void _setStatus(ConnectionStatus status) {
    _currentStatus = status;
    if (!_status.isClosed) _status.add(status);
  }
}
