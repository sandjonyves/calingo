import '../../../core/error/failures.dart';
import '../../../shared/domain/language.dart';
import 'app_user.dart';

/// Gestion des comptes et de la session (Supabase Auth en mode réel).
///
/// Toutes les méthodes lèvent une `Failure` en cas d'erreur.
abstract interface class AuthRepository {
  /// Émet l'utilisateur connecté, ou `null` après une déconnexion.
  Stream<AppUser?> get authStateChanges;

  /// Utilisateur actuellement connecté, sans attendre le flux.
  AppUser? get currentUser;

  /// Restaure une session persistée au démarrage de l'application.
  Future<AppUser?> restoreSession();

  Future<AppUser> signIn({required String email, required String password});

  Future<AppUser> signUp({
    required String name,
    required String email,
    required String password,
    required Language language,
  });

  Future<void> signOut();

  /// Met à jour le profil (écran Profil / Paramètres).
  Future<AppUser> updateProfile({String? name, Language? language});

  /// Jeton à transmettre au backend (`Authorization: Bearer …`).
  Future<String?> accessToken();
}

/// Identifiant de l'utilisateur connecté, ou une [AuthFailure].
extension RequireUser on AuthRepository {
  String requireUserId() {
    final user = currentUser;
    if (user == null) {
      throw const AuthFailure('Session expirée.', code: 'UNAUTHENTICATED');
    }
    return user.id;
  }
}
