import 'package:get_it/get_it.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/data/mock_auth_repository.dart';
import '../../features/auth/data/supabase_auth_repository.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../../features/chat/data/api_message_repository.dart';
import '../../features/chat/data/device_audio_services.dart';
import '../../features/chat/data/mock_message_repository.dart';
import '../../features/chat/domain/audio_services.dart';
import '../../features/chat/domain/message_repository.dart';
import '../../features/conversations/data/api_conversation_repository.dart';
import '../../features/conversations/data/mock_conversation_repository.dart';
import '../../features/conversations/domain/conversation_repository.dart';
import '../../features/language_processing/data/mock_language_services.dart';
import '../../features/language_processing/domain/language_services.dart';
import '../../features/turn_taking/data/mock_session_channel.dart';
import '../../features/turn_taking/data/websocket_session_channel.dart';
import '../../features/turn_taking/domain/session_channel.dart';
import '../config/app_config.dart';
import '../mock/mock_backend.dart';
import '../network/api_client.dart';

/// Conteneur d'injection de dépendances.
final GetIt sl = GetIt.instance;

/// Enregistre les services de l'application.
///
/// Chaque service externe (auth, conversations, messages, temps réel) est
/// déclaré par une interface et possède deux implémentations : `Mock…` et
/// réelle (Supabase, API REST, WebSocket). Le choix se fait ici, une seule
/// fois, selon [AppConfig.useMocks] ; le reste de l'application n'en sait
/// rien.
Future<void> configureDependencies(AppConfig config) async {
  sl
    ..registerSingleton<AppConfig>(config)
    // Services de l'appareil, identiques dans les deux modes.
    ..registerFactory<AudioRecorderService>(RecordAudioRecorder.new)
    ..registerLazySingleton<AudioPlayerService>(
      JustAudioPlayer.new,
      dispose: (player) => player.dispose(),
    );

  if (config.useMocks) {
    _registerMocks(config);
  } else {
    await _registerApi(config);
  }
}

void _registerMocks(AppConfig config) {
  final latency = config.mockLatency;
  final failureRate = config.mockFailureRate;

  sl
    ..registerLazySingleton<AsrService>(
      () => MockAsrService(latency: latency, failureRate: failureRate),
    )
    ..registerLazySingleton<TranslationService>(
      () => MockTranslationService(latency: latency, failureRate: failureRate),
    )
    ..registerLazySingleton<TtsService>(
      () => MockTtsService(latency: latency, failureRate: failureRate),
    )
    ..registerLazySingleton<MockBackend>(
      () => MockBackend(
        asr: sl(),
        translation: sl(),
        tts: sl(),
        latency: latency,
        inviteTimeout: config.turnInviteTimeout,
      ),
      dispose: (backend) => backend.dispose(),
    )
    ..registerLazySingleton<AuthRepository>(() => MockAuthRepository(sl()))
    ..registerLazySingleton<ConversationRepository>(
      () => MockConversationRepository(sl(), sl()),
    )
    ..registerLazySingleton<MessageRepository>(
      () => MockMessageRepository(sl(), sl()),
    )
    // Un canal par écran de conversation ouvert.
    ..registerFactory<SessionChannel>(() => MockSessionChannel(sl(), sl()));
}

/// Mode connecté : Supabase Auth + backend FastAPI (REST et WebSocket).
///
/// La chaîne ASR → NMT → TTS est exécutée par le backend : l'application
/// n'appelle pas directement les modèles.
Future<void> _registerApi(AppConfig config) async {
  if (!config.hasSupabase) {
    throw StateError(
      'Mode connecté : SUPABASE_URL et SUPABASE_ANON_KEY sont requis '
      '(--dart-define).',
    );
  }
  await Supabase.initialize(
    url: config.supabaseUrl,
    publishableKey: config.supabaseAnonKey,
  );
  final auth = Supabase.instance.client.auth;
  Future<String?> token() async => auth.currentSession?.accessToken;

  sl
    ..registerLazySingleton<ApiClient>(
      () => ApiClient(baseUrl: config.apiBaseUrl, token: token),
    )
    ..registerLazySingleton<AuthRepository>(
      () => SupabaseAuthRepository(auth, sl()),
      dispose: (repo) => (repo as SupabaseAuthRepository).dispose(),
    )
    ..registerLazySingleton<ConversationRepository>(
      () => ApiConversationRepository(sl()),
    )
    ..registerLazySingleton<MessageRepository>(() => ApiMessageRepository(sl()))
    ..registerFactory<SessionChannel>(
      () => WebSocketSessionChannel(baseUrl: config.wsBaseUrl, token: token),
    );
}
