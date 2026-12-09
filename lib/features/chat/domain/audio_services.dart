import 'package:equatable/equatable.dart';

import 'message_repository.dart';

/// Enregistrement de la voix (micro du téléphone ou du navigateur).
abstract interface class AudioRecorderService {
  /// Demande l'autorisation du micro si nécessaire.
  Future<bool> requestPermission();

  Future<void> start();

  /// Arrête et renvoie l'enregistrement, ou `null` s'il est vide.
  Future<VoiceRecording?> stop();

  /// Arrête et jette l'enregistrement.
  Future<void> cancel();

  Future<void> dispose();
}

/// Ce qui est en cours de lecture.
class PlaybackState extends Equatable {
  const PlaybackState({this.key, this.loading = false, this.playing = false});

  static const idle = PlaybackState();

  /// Identifiant de l'audio lu (ex. `<messageId>:translated`).
  final String? key;
  final bool loading;
  final bool playing;

  bool isActive(String k) => key == k && (loading || playing);

  @override
  List<Object?> get props => [key, loading, playing];
}

/// Lecture des messages vocaux, un seul à la fois.
abstract interface class AudioPlayerService {
  Stream<PlaybackState> get states;

  PlaybackState get current;

  /// Lit [uri] ; si [key] est déjà en lecture, l'arrête.
  Future<void> toggle(String key, Future<Uri> Function() resolve);

  Future<void> stop();

  Future<void> dispose();
}
