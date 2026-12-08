import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/error/failures.dart';

enum SubmitStatus { idle, submitting, success, failure }

class SubmitState extends Equatable {
  const SubmitState({this.status = SubmitStatus.idle, this.error});

  final SubmitStatus status;

  /// Message d'erreur présentable à l'utilisateur.
  final String? error;

  bool get isSubmitting => status == SubmitStatus.submitting;

  @override
  List<Object?> get props => [status, error];
}

/// État d'un formulaire envoyé au serveur (connexion, inscription, profil…).
///
/// Convertit toute erreur en message lisible : l'interface n'affiche jamais
/// d'exception brute (§8.4).
class SubmitCubit extends Cubit<SubmitState> {
  SubmitCubit() : super(const SubmitState());

  /// Exécute [action] ; renvoie `true` en cas de succès.
  Future<bool> run(Future<void> Function() action) async {
    if (state.isSubmitting) return false;
    emit(const SubmitState(status: SubmitStatus.submitting));
    try {
      await action();
      if (!isClosed) emit(const SubmitState(status: SubmitStatus.success));
      return true;
    } on Failure catch (f) {
      if (!isClosed) {
        emit(SubmitState(status: SubmitStatus.failure, error: f.message));
      }
    } on Object {
      if (!isClosed) {
        emit(
          SubmitState(
            status: SubmitStatus.failure,
            error: const UnknownFailure().message,
          ),
        );
      }
    }
    return false;
  }
}
