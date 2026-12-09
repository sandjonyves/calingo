import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../../core/error/failures.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_json.dart';
import '../../../shared/domain/language.dart';
import '../domain/app_user.dart';
import '../domain/auth_repository.dart';

/// Authentification avec Supabase Auth (§5.3, §9.1).
///
/// Le nom et la langue sont stockés dans les `user_metadata` (clés `nom` et
/// `langue`), puis synchronisés avec le backend par `PATCH /me`.
class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._auth, this._api) {
    _subscription = _auth.onAuthStateChange.listen((state) {
      final previous = _current;
      _current = _toUser(state.session?.user);
      if (previous != _current) _changes.add(_current);
    });
  }

  final sb.GoTrueClient _auth;
  final ApiClient _api;
  final _changes = StreamController<AppUser?>.broadcast();
  late final StreamSubscription<sb.AuthState> _subscription;
  AppUser? _current;

  @override
  AppUser? get currentUser => _current;

  @override
  Stream<AppUser?> get authStateChanges async* {
    yield _current;
    yield* _changes.stream;
  }

  @override
  Future<AppUser?> restoreSession() async {
    // supabase_flutter restaure la session persistée à l'initialisation.
    _current = _toUser(_auth.currentSession?.user);
    if (_current == null && _auth.currentUser != null) {
      // Métadonnées absentes (compte créé ailleurs) : on interroge le backend.
      _current = await _fetchProfile();
    }
    return _current;
  }

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    final response = await _guard(
      () => _auth.signInWithPassword(email: email.trim(), password: password),
    );
    return _setCurrent(_toUser(response.user) ?? await _fetchProfile());
  }

  @override
  Future<AppUser> signUp({
    required String name,
    required String email,
    required String password,
    required Language language,
  }) async {
    final response = await _guard(
      () => _auth.signUp(
        email: email.trim(),
        password: password,
        data: {'nom': name.trim(), 'langue': language.code},
      ),
    );
    if (response.session == null) {
      throw const AuthFailure(
        'Compte créé. Confirmez votre adresse depuis l’e-mail reçu, '
        'puis connectez-vous.',
        code: 'EMAIL_CONFIRMATION_REQUIRED',
      );
    }
    final user = _setCurrent(_toUser(response.user)!);
    await _syncProfile(name: user.name, language: user.language);
    return user;
  }

  @override
  Future<void> signOut() async {
    await _auth.signOut();
    _current = null;
    _changes.add(null);
  }

  @override
  Future<AppUser> updateProfile({String? name, Language? language}) async {
    final data = <String, dynamic>{
      'nom': ?name?.trim(),
      'langue': ?language?.code,
    };
    final response = await _guard(
      () => _auth.updateUser(sb.UserAttributes(data: data)),
    );
    final user = _setCurrent(_toUser(response.user)!);
    await _syncProfile(name: name, language: language);
    return user;
  }

  @override
  Future<String?> accessToken() async => _auth.currentSession?.accessToken;

  Future<void> dispose() async {
    await _subscription.cancel();
    await _changes.close();
  }

  // ---------------------------------------------------------------------------

  AppUser? _toUser(sb.User? user) {
    if (user == null) return null;
    final meta = user.userMetadata ?? const {};
    final code = meta['langue'];
    if (code is! String) return null;
    return AppUser(
      id: user.id,
      name: meta['nom'] as String? ?? user.email ?? '',
      email: user.email ?? '',
      language: Language.fromCode(code),
    );
  }

  Future<AppUser> _fetchProfile() async => ApiJson.user(await _api.get('/me'));

  /// Met à jour la ligne UTILISATEUR du backend. Non bloquant : les
  /// métadonnées Supabase restent la référence côté application.
  Future<void> _syncProfile({String? name, Language? language}) async {
    try {
      await _api.patch('/me', body: {'nom': ?name, 'langue': ?language?.code});
    } on Failure {
      // Le backend se synchronisera à partir du JWT au prochain appel.
    }
  }

  AppUser _setCurrent(AppUser user) {
    _current = user;
    _changes.add(user);
    return user;
  }

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on sb.AuthException catch (e) {
      throw AuthFailure(_message(e), code: e.code ?? e.statusCode);
    } on Failure {
      rethrow;
    } on Object {
      throw const NetworkFailure();
    }
  }

  String _message(sb.AuthException e) => switch (e.code) {
    'invalid_credentials' => 'Adresse ou mot de passe incorrect.',
    'user_already_exists' ||
    'email_exists' => 'Un compte existe déjà avec cette adresse.',
    'weak_password' => 'Mot de passe trop faible.',
    'email_not_confirmed' =>
      'Confirmez votre adresse depuis l’e-mail reçu avant de vous connecter.',
    _ => e.message,
  };
}
