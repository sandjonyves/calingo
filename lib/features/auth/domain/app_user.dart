import 'package:equatable/equatable.dart';

import '../../../shared/domain/language.dart';

/// Utilisateur de l'application (table UTILISATEUR du MLD).
class AppUser extends Equatable {
  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.language,
  });

  final String id;
  final String name;
  final String email;

  /// Langue de communication choisie à l'inscription (BF02).
  final Language language;

  AppUser copyWith({String? name, Language? language}) => AppUser(
    id: id,
    name: name ?? this.name,
    email: email,
    language: language ?? this.language,
  );

  @override
  List<Object?> get props => [id, name, email, language];
}
