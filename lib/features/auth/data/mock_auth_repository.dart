import 'dart:async';

import '../../../core/error/failures.dart';
import '../../../core/mock/mock_backend.dart';
import '../../../shared/domain/language.dart';
import '../domain/app_user.dart';
import '../domain/auth_repository.dart';

/// Authentification simulée.
///
/// Compte de démonstration : `demo@calingo.cm` / `demo1234` (bamoun).
class MockAuthRepository implements AuthRepository {
  MockAuthRepository(this._backend);

  final MockBackend _backend;
  final _changes = StreamController<AppUser?>.broadcast();
  AppUser? _current;

  @override
  AppUser? get currentUser => _current;

  @override
  Stream<AppUser?> get authStateChanges async* {
    yield _current;
    yield* _changes.stream;
  }

  @override
  Future<AppUser?> restoreSession() async => _current;

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    await _latency();
    return _setCurrent(_backend.signIn(email, password));
  }

  @override
  Future<AppUser> signUp({
    required String name,
    required String email,
    required String password,
    required Language language,
  }) async {
    await _latency();
    return _setCurrent(
      _backend.signUp(
        name: name,
        email: email,
        password: password,
        language: language,
      ),
    );
  }

  @override
  Future<void> signOut() async {
    _current = null;
    _changes.add(null);
  }

  @override
  Future<AppUser> updateProfile({String? name, Language? language}) async {
    await _latency();
    final user = _current;
    if (user == null) {
      throw const AuthFailure('Session expirée.', code: 'UNAUTHENTICATED');
    }
    return _setCurrent(
      _backend.updateUser(user.id, name: name, language: language),
    );
  }

  @override
  Future<String?> accessToken() async =>
      _current == null ? null : 'mock-token-${_current!.id}';

  AppUser _setCurrent(AppUser user) {
    _current = user;
    _changes.add(user);
    return user;
  }

  Future<void> _latency() => Future<void>.delayed(
    Duration(milliseconds: (400 * _backend.latency).round()),
  );
}
