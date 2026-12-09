import 'package:get_it/get_it.dart';

import '../../features/auth/data/mock_auth_repository.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../../features/chat/data/device_audio_services.dart';
import '../../features/chat/data/mock_message_repository.dart';
import '../../features/chat/domain/audio_services.dart';
import '../../features/chat/domain/message_repository.dart';
import '../../features/conversations/data/mock_conversation_repository.dart';
import '../../features/conversations/domain/conversation_repository.dart';
import '../../features/language_processing/data/mock_language_services.dart';
import '../../features/language_processing/domain/language_services.dart';
import '../../features/turn_taking/data/mock_session_channel.dart';
import '../../features/turn_taking/domain/session_channel.dart';
import '../config/app_config.dart';
import '../mock/mock_backend.dart';

/// Conteneur d'injection de dépendances.
final GetIt sl = GetIt.instance;

/// Enregistre les services de l'application.
///
/// Chaque service externe (auth, conversations, messages, temps réel, ASR,
/// NMT, TTS) est déclaré par une interface et possède deux implémentations :
/// `Mock…` et `Api…`. Le choix se fait ici, une seule fois, selon
/// [AppConfig.useMocks] ; le reste de l'application n'en sait rien.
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

Future<void> _registerApi(AppConfig config) async {
  // Les implémentations réelles (Supabase, dio, WebSocket) sont ajoutées à
  // l'étape 11, quand le backend est disponible.
  throw UnimplementedError(
    'Le mode connecté arrive avec le backend : lancez sans USE_MOCKS=false.',
  );
}
