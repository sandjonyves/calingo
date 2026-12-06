import 'package:equatable/equatable.dart';

/// Erreur métier présentable à l'utilisateur.
///
/// Les couches `data` convertissent les exceptions techniques (réseau, HTTP,
/// WebSocket…) en [Failure] ; l'interface n'affiche jamais d'exception brute.
sealed class Failure extends Equatable implements Exception {
  const Failure(this.message, {this.code});

  final String message;
  final String? code;

  @override
  List<Object?> get props => [runtimeType, message, code];

  @override
  String toString() => '$runtimeType($code): $message';
}

/// Pas de connexion ou serveur injoignable.
final class NetworkFailure extends Failure {
  const NetworkFailure([super.message = 'Connexion Internet indisponible.'])
    : super(code: 'NETWORK');
}

/// Session expirée ou identifiants invalides.
final class AuthFailure extends Failure {
  const AuthFailure(super.message, {super.code});
}

/// Règle de gestion non respectée (conversation pleine, même langue…).
final class BusinessRuleFailure extends Failure {
  const BusinessRuleFailure(super.message, {required String super.code});
}

/// Échec d'un service linguistique (ASR, NMT, TTS).
final class ProcessingFailure extends Failure {
  const ProcessingFailure(
    super.message, {
    required String super.code,
    this.retryable = true,
  });

  final bool retryable;

  @override
  List<Object?> get props => [...super.props, retryable];
}

/// Erreur inattendue.
final class UnknownFailure extends Failure {
  const UnknownFailure([super.message = 'Une erreur inattendue est survenue.'])
    : super(code: 'UNKNOWN');
}
