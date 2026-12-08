import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../domain/app_user.dart';
import '../domain/auth_repository.dart';

enum AuthStatus { unknown, authenticated, unauthenticated }

class AuthState extends Equatable {
  const AuthState._(this.status, this.user);

  const AuthState.unknown() : this._(AuthStatus.unknown, null);
  const AuthState.authenticated(AppUser user)
    : this._(AuthStatus.authenticated, user);
  const AuthState.unauthenticated() : this._(AuthStatus.unauthenticated, null);

  final AuthStatus status;
  final AppUser? user;

  @override
  List<Object?> get props => [status, user];
}

/// État de la session, partagé par toute l'application (router compris).
class AuthCubit extends Cubit<AuthState> {
  AuthCubit(this._repository) : super(const AuthState.unknown()) {
    _subscription = _repository.authStateChanges.listen(_onUser);
    unawaited(_restore());
  }

  final AuthRepository _repository;
  late final StreamSubscription<AppUser?> _subscription;

  Future<void> _restore() async {
    try {
      _onUser(await _repository.restoreSession());
    } on Object {
      _onUser(null);
    }
  }

  void _onUser(AppUser? user) {
    if (isClosed) return;
    emit(
      user == null
          ? const AuthState.unauthenticated()
          : AuthState.authenticated(user),
    );
  }

  Future<void> signOut() => _repository.signOut();

  @override
  Future<void> close() async {
    await _subscription.cancel();
    return super.close();
  }
}
