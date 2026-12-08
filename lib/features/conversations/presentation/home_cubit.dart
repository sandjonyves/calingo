import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/error/failures.dart';
import '../domain/conversation.dart';
import '../domain/conversation_repository.dart';

class HomeState extends Equatable {
  const HomeState({
    this.loading = false,
    this.conversations = const [],
    this.error,
  });

  final bool loading;
  final List<Conversation> conversations;
  final String? error;

  @override
  List<Object?> get props => [loading, conversations, error];
}

/// Liste des conversations de l'utilisateur (écran d'accueil).
class HomeCubit extends Cubit<HomeState> {
  HomeCubit(this._repository) : super(const HomeState());

  final ConversationRepository _repository;

  Future<void> load() async {
    emit(HomeState(loading: true, conversations: state.conversations));
    try {
      final list = await _repository.list();
      if (!isClosed) emit(HomeState(conversations: list));
    } on Failure catch (f) {
      if (!isClosed) {
        emit(HomeState(conversations: state.conversations, error: f.message));
      }
    }
  }
}
