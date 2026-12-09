import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../../core/error/failures.dart';
import '../domain/audio_services.dart';
import '../domain/message_repository.dart';

/// Enregistrement avec le paquet `record` (Android, iOS, web).
class RecordAudioRecorder implements AudioRecorderService {
  final AudioRecorder _recorder = AudioRecorder();
  DateTime? _startedAt;
  String _mimeType = 'audio/mp4';

  @override
  Future<bool> requestPermission() => _recorder.hasPermission();

  @override
  Future<void> start() async {
    if (!await _recorder.hasPermission()) {
      throw const BusinessRuleFailure(
        'Autorisez l’accès au micro pour enregistrer un message vocal.',
        code: 'MIC_PERMISSION',
      );
    }
    final (encoder, mimeType, extension) = await _pickEncoder();
    _mimeType = mimeType;
    final path = kIsWeb
        ? ''
        : '${(await getTemporaryDirectory()).path}/'
              'voice_${DateTime.now().millisecondsSinceEpoch}.$extension';
    await _recorder.start(
      RecordConfig(encoder: encoder, numChannels: 1, sampleRate: 16000),
      path: path,
    );
    _startedAt = DateTime.now();
  }

  /// AAC (m4a) sur mobile ; Opus (webm) sur le web, où AAC n'est
  /// généralement pas disponible ; WAV en dernier recours.
  Future<(AudioEncoder, String, String)> _pickEncoder() async {
    const candidates = [
      (AudioEncoder.aacLc, 'audio/mp4', 'm4a'),
      (AudioEncoder.opus, 'audio/webm', 'webm'),
      (AudioEncoder.wav, 'audio/wav', 'wav'),
    ];
    for (final candidate in candidates) {
      if (await _recorder.isEncoderSupported(candidate.$1)) return candidate;
    }
    return candidates.last;
  }

  @override
  Future<VoiceRecording?> stop() async {
    final path = await _recorder.stop();
    final startedAt = _startedAt;
    _startedAt = null;
    if (path == null || path.isEmpty || startedAt == null) return null;
    return VoiceRecording(
      path: path,
      duration: DateTime.now().difference(startedAt),
      mimeType: _mimeType,
    );
  }

  @override
  Future<void> cancel() async {
    _startedAt = null;
    await _recorder.cancel();
  }

  @override
  Future<void> dispose() => _recorder.dispose();
}

/// Lecture avec le paquet `just_audio`.
class JustAudioPlayer implements AudioPlayerService {
  JustAudioPlayer() {
    _playerSub = _player.playerStateStream.listen((s) {
      if (_current.key == null) return;
      if (s.processingState == ProcessingState.completed) {
        unawaited(_player.stop());
        _emit(PlaybackState.idle);
        return;
      }
      _emit(
        PlaybackState(
          key: _current.key,
          loading:
              s.processingState == ProcessingState.loading ||
              s.processingState == ProcessingState.buffering,
          playing: s.playing,
        ),
      );
    });
  }

  final AudioPlayer _player = AudioPlayer();
  final _states = StreamController<PlaybackState>.broadcast();
  late final StreamSubscription<PlayerState> _playerSub;
  PlaybackState _current = PlaybackState.idle;

  @override
  Stream<PlaybackState> get states => _states.stream;

  @override
  PlaybackState get current => _current;

  @override
  Future<void> toggle(String key, Future<Uri> Function() resolve) async {
    if (_current.key == key) {
      await stop();
      return;
    }
    await _player.stop();
    _emit(PlaybackState(key: key, loading: true));
    try {
      final uri = await resolve();
      await _player.setAudioSource(AudioSource.uri(uri));
      unawaited(_player.play());
    } on Failure {
      _emit(PlaybackState.idle);
      rethrow;
    } on Object {
      _emit(PlaybackState.idle);
      throw const ProcessingFailure(
        'Lecture de l’audio impossible.',
        code: 'PLAYBACK_FAILED',
        retryable: false,
      );
    }
  }

  @override
  Future<void> stop() async {
    _emit(PlaybackState.idle);
    await _player.stop();
  }

  void _emit(PlaybackState state) {
    _current = state;
    if (!_states.isClosed) _states.add(state);
  }

  @override
  Future<void> dispose() async {
    await _playerSub.cancel();
    await _states.close();
    await _player.dispose();
  }
}
