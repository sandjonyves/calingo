import 'dart:async';

import 'package:calingo/core/config/app_config.dart';
import 'package:calingo/core/di/injection.dart';
import 'package:calingo/features/chat/domain/audio_services.dart';
import 'package:calingo/features/chat/domain/message_repository.dart';
import 'package:intl/date_symbol_data_local.dart';

/// Configuration de test : mode simulé, sans délai ni erreur aléatoire.
const testConfig = AppConfig(
  useMocks: true,
  apiBaseUrl: '',
  wsBaseUrl: '',
  supabaseUrl: '',
  supabaseAnonKey: '',
  mockFailureRate: 0,
  mockLatency: 0,
);

Future<void> setUpTestDependencies() async {
  await initializeDateFormatting('fr');
  await sl.reset();
  await configureDependencies(testConfig);
  // Pas de micro ni de haut-parleur dans les tests.
  sl
    ..unregister<AudioRecorderService>()
    ..registerFactory<AudioRecorderService>(FakeRecorder.new)
    ..unregister<AudioPlayerService>()
    ..registerLazySingleton<AudioPlayerService>(FakePlayer.new);
}

class FakeRecorder implements AudioRecorderService {
  bool started = false;

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> start() async => started = true;

  @override
  Future<VoiceRecording?> stop() async {
    started = false;
    return const VoiceRecording(
      path: 'blob:fake',
      duration: Duration(seconds: 2),
      mimeType: 'audio/webm',
    );
  }

  @override
  Future<void> cancel() async => started = false;

  @override
  Future<void> dispose() async {}
}

class FakePlayer implements AudioPlayerService {
  final _states = StreamController<PlaybackState>.broadcast();
  PlaybackState _current = PlaybackState.idle;
  final played = <Uri>[];

  @override
  Stream<PlaybackState> get states => _states.stream;

  @override
  PlaybackState get current => _current;

  @override
  Future<void> toggle(String key, Future<Uri> Function() resolve) async {
    played.add(await resolve());
    _current = PlaybackState(key: key, playing: true);
    _states.add(_current);
  }

  @override
  Future<void> stop() async {
    _current = PlaybackState.idle;
    _states.add(_current);
  }

  @override
  Future<void> dispose() => _states.close();
}
