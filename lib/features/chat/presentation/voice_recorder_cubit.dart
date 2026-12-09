import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/error/failures.dart';
import '../domain/audio_services.dart';
import '../domain/message_repository.dart';

enum RecorderStatus { idle, starting, recording, stopping }

class RecorderState extends Equatable {
  const RecorderState({
    this.status = RecorderStatus.idle,
    this.elapsed = Duration.zero,
    this.error,
  });

  final RecorderStatus status;
  final Duration elapsed;
  final String? error;

  bool get isActive => status != RecorderStatus.idle;

  @override
  List<Object?> get props => [status, elapsed, error];
}

/// Enregistrement d'un message vocal, avec durée maximale.
class VoiceRecorderCubit extends Cubit<RecorderState> {
  VoiceRecorderCubit(
    this._recorder, {
    required this.maxDuration,
    required this.onRecorded,
  }) : super(const RecorderState());

  final AudioRecorderService _recorder;
  final Duration maxDuration;

  /// Appelé avec l'enregistrement terminé (bouton « envoyer » ou durée
  /// maximale atteinte).
  final Future<void> Function(VoiceRecording recording) onRecorded;

  Timer? _ticker;
  DateTime? _startedAt;

  Future<void> start() async {
    if (state.isActive) return;
    emit(const RecorderState(status: RecorderStatus.starting));
    try {
      await _recorder.start();
    } on Failure catch (f) {
      if (!isClosed) emit(RecorderState(error: f.message));
      return;
    } on Object {
      if (!isClosed) {
        emit(
          const RecorderState(
            error: 'Impossible de démarrer l’enregistrement.',
          ),
        );
      }
      return;
    }
    if (isClosed) return;
    _startedAt = DateTime.now();
    emit(const RecorderState(status: RecorderStatus.recording));
    _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) {
      final elapsed = DateTime.now().difference(_startedAt!);
      if (elapsed >= maxDuration) {
        unawaited(stopAndSend());
      } else if (!isClosed) {
        emit(RecorderState(status: RecorderStatus.recording, elapsed: elapsed));
      }
    });
  }

  Future<void> stopAndSend() async {
    if (state.status != RecorderStatus.recording) return;
    _ticker?.cancel();
    emit(
      RecorderState(status: RecorderStatus.stopping, elapsed: state.elapsed),
    );
    VoiceRecording? recording;
    try {
      recording = await _recorder.stop();
    } on Object {
      recording = null;
    }
    if (isClosed) return;
    if (recording == null ||
        recording.duration < const Duration(milliseconds: 500)) {
      emit(const RecorderState(error: 'Enregistrement trop court.'));
      return;
    }
    emit(const RecorderState());
    await onRecorded(recording);
  }

  Future<void> cancel() async {
    _ticker?.cancel();
    if (state.isActive) {
      try {
        await _recorder.cancel();
      } on Object {
        // Rien à récupérer : l'enregistrement est abandonné.
      }
    }
    if (!isClosed) emit(const RecorderState());
  }

  @override
  Future<void> close() async {
    await cancel();
    return super.close();
  }
}
