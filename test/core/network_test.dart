import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:async/async.dart';
import 'package:calingo/core/error/failures.dart';
import 'package:calingo/core/network/api_client.dart';
import 'package:calingo/core/network/api_json.dart';
import 'package:calingo/features/chat/domain/message.dart';
import 'package:calingo/features/conversations/data/api_conversation_repository.dart';
import 'package:calingo/features/conversations/domain/conversation.dart';
import 'package:calingo/features/turn_taking/data/websocket_session_channel.dart';
import 'package:calingo/features/turn_taking/domain/session_channel.dart';
import 'package:calingo/features/turn_taking/domain/session_event.dart';
import 'package:calingo/features/turn_taking/domain/turn.dart';
import 'package:calingo/shared/domain/language.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stream_channel/stream_channel.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

const _conversationJson = {
  'id': 'c1',
  'date_creation': '2026-12-09T10:00:00Z',
  'statut': 'active',
  'code_invitation': 'ABC123',
  'participants': [
    {'id': 'u1', 'nom': 'Ndam', 'langue': 'bamoun'},
    {'id': 'u2', 'nom': 'Ateba', 'langue': 'ewondo'},
  ],
};

const _messageJson = {
  'id': 'm1',
  'conversation_id': 'c1',
  'expediteur_id': 'u1',
  'type': 'voice',
  'contenu': null,
  'date_envoi': '2026-12-09T10:01:00Z',
  'statut': 'needs_confirmation',
  'transcription': {'texte_reconnu': 'texte', 'confiance': 0.52},
  'traduction': {
    'texte_traduit': 'traduit',
    'langue_source': 'bamoun',
    'langue_cible': 'ewondo',
    'confiance': 0.8,
    'via_pivot': true,
  },
  'audio': {
    'duree_ms': 4200,
    'original_disponible': true,
    'traduit_disponible': false,
  },
  'erreur': {'code': 'TTS_UNAVAILABLE', 'message': 'x', 'reessayable': false},
};

/// Adaptateur HTTP qui renvoie une réponse fixée.
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.status, this.body);

  final int status;
  final Object? body;
  RequestOptions? lastRequest;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastRequest = options;
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

ApiClient _client(_FakeAdapter adapter) {
  final dio = Dio()..httpClientAdapter = adapter;
  return ApiClient(
    baseUrl: 'https://api.test/api/v1',
    token: () async => 'jwt',
    dio: dio,
  );
}

/// Faux WebSocket : [server] reçoit ce que l'application envoie et peut
/// lui répondre.
class _FakeSocket with StreamChannelMixin<dynamic> implements WebSocketChannel {
  _FakeSocket() {
    final local = StreamChannelController<dynamic>();
    _local = local.local;
    server = local.foreign;
    _sink = _FakeSink(_local.sink);
  }

  late final StreamChannel<dynamic> _local;
  late final StreamChannel<dynamic> server;
  late final _FakeSink _sink;

  @override
  Future<void> get ready => Future.value();

  @override
  Stream<dynamic> get stream => _local.stream;

  @override
  WebSocketSink get sink => _sink;

  @override
  String? get protocol => null;

  @override
  int? get closeCode => null;

  @override
  String? get closeReason => null;
}

class _FakeSink extends DelegatingStreamSink<dynamic> implements WebSocketSink {
  _FakeSink(super.sink);

  @override
  Future<void> close([int? closeCode, String? closeReason]) => super.close();
}

void main() {
  group('ApiJson', () {
    test('lit une conversation', () {
      final c = ApiJson.conversation(_conversationJson);
      expect(c.status, ConversationStatus.active);
      expect(c.participants.last.language, Language.ewondo);
      expect(c.otherThan('u1')!.name, 'Ateba');
    });

    test('lit un message vocal complet', () {
      final m = ApiJson.message(_messageJson);
      expect(m.type, MessageType.voice);
      expect(m.status, MessageStatus.needsConfirmation);
      expect(m.transcription!.confidence, closeTo(.52, 1e-9));
      expect(m.translation!.viaPivot, isTrue);
      expect(m.audio!.duration, const Duration(milliseconds: 4200));
      expect(m.error!.code, ProcessingErrorCode.ttsUnavailable);
    });

    test('lit les événements temps réel', () {
      final snapshot =
          ApiJson.sessionEvent({
                'type': 'session.state',
                'data': {
                  'conversation': _conversationJson,
                  'tour': {
                    'etat': 'inviting',
                    'user_id': 'u2',
                    'expire_le': '2026-12-09T10:02:00Z',
                  },
                  'en_ligne': ['u1'],
                },
              })!
              as SessionSnapshot;
      expect(snapshot.turn.phase, TurnPhase.inviting);
      expect(snapshot.turn.expiresAt, isNotNull);
      expect(snapshot.onlineUserIds, {'u1'});

      final released =
          ApiJson.sessionEvent({
                'type': 'turn.changed',
                'data': {'etat': 'free', 'user_id': null, 'raison': 'timeout'},
              })!
              as TurnChanged;
      expect(released.releaseReason, TurnReleaseReason.timeout);

      expect(
        ApiJson.sessionEvent({'type': 'message.updated', 'data': _messageJson}),
        isA<MessageUpserted>(),
      );
      expect(ApiJson.sessionEvent({'type': 'pong', 'data': {}}), isNull);
    });
  });

  group('ApiClient', () {
    test('ajoute le jeton et lit la réponse', () async {
      final adapter = _FakeAdapter(200, _conversationJson);
      final repo = ApiConversationRepository(_client(adapter));
      final c = await repo.join('abc123');

      expect(c.inviteCode, 'ABC123');
      expect(adapter.lastRequest!.headers['Authorization'], 'Bearer jwt');
      expect(adapter.lastRequest!.data, {'code': 'ABC123'});
    });

    test("convertit l'erreur métier du contrat", () async {
      final adapter = _FakeAdapter(409, {
        'code': 'CONVERSATION_FULL',
        'message': 'Cette conversation a déjà deux participants.',
      });
      expect(
        () => ApiConversationRepository(_client(adapter)).join('PLEIN1'),
        throwsA(
          isA<BusinessRuleFailure>()
              .having((f) => f.code, 'code', 'CONVERSATION_FULL')
              .having(
                (f) => f.message,
                'message',
                'Cette conversation a déjà deux participants.',
              ),
        ),
      );
    });

    test('401 : session expirée', () async {
      final adapter = _FakeAdapter(401, {'detail': 'Not authenticated'});
      expect(
        () => ApiConversationRepository(_client(adapter)).list(),
        throwsA(isA<AuthFailure>()),
      );
    });

    test('erreur réseau : NetworkFailure', () {
      final failure = failureFromDio(
        DioException.connectionError(
          requestOptions: RequestOptions(),
          reason: 'offline',
        ),
      );
      expect(failure, isA<NetworkFailure>());
    });
  });

  group('WebSocketSessionChannel', () {
    late List<_FakeSocket> sockets;
    late List<Uri> uris;
    late WebSocketSessionChannel channel;

    setUp(() {
      sockets = [];
      uris = [];
      channel = WebSocketSessionChannel(
        baseUrl: 'wss://api.test/ws',
        token: () async => 'jwt',
        connector: (uri) {
          uris.add(uri);
          final socket = _FakeSocket();
          sockets.add(socket);
          return socket;
        },
      );
    });

    test(
      'se connecte, reçoit des événements et envoie des commandes',
      () async {
        final events = <SessionEvent>[];
        channel.events.listen(events.add);
        await channel.connect('c1');

        expect(channel.currentStatus, ConnectionStatus.connected);
        expect(
          uris.single.toString(),
          'wss://api.test/ws/conversations/c1?token=jwt',
        );

        sockets.single.server.sink.add(
          jsonEncode({
            'type': 'turn.denied',
            'data': {'reason': 'BUSY'},
          }),
        );
        await Future<void>.delayed(Duration.zero);
        expect(events.single, const TurnDenied('BUSY'));

        final sent = <dynamic>[];
        sockets.single.server.stream.listen(sent.add);
        channel.requestTurn();
        await Future<void>.delayed(Duration.zero);
        expect(jsonDecode(sent.single as String)['type'], 'turn.request');

        await channel.disconnect();
      },
    );

    test('se reconnecte après une coupure (CA12)', () async {
      final statuses = <ConnectionStatus>[];
      channel.connectionStatus.listen(statuses.add);
      await channel.connect('c1');

      // Le serveur ferme la connexion.
      await sockets.single.server.sink.close();
      await Future<void>.delayed(Duration.zero);
      expect(channel.currentStatus, ConnectionStatus.reconnecting);

      // Premier essai de reconnexion après 1 s.
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      expect(sockets, hasLength(2));
      expect(channel.currentStatus, ConnectionStatus.connected);
      expect(
        statuses,
        containsAllInOrder([
          ConnectionStatus.connected,
          ConnectionStatus.reconnecting,
          ConnectionStatus.connected,
        ]),
      );

      await channel.disconnect();
    });

    test('ignore un message mal formé', () async {
      final events = <SessionEvent>[];
      channel.events.listen(events.add);
      await channel.connect('c1');
      sockets.single.server.sink.add('pas du json');
      await Future<void>.delayed(Duration.zero);
      expect(events, isEmpty);
      expect(channel.currentStatus, ConnectionStatus.connected);
      await channel.disconnect();
    });
  });
}
