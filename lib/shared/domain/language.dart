/// Langues de communication prises en charge (RG02).
///
/// Pour ajouter une langue (exigence d'évolutivité), il suffit d'ajouter une
/// valeur ici : le reste de l'application s'appuie sur [code] et [label].
enum Language {
  bamoun(code: 'bamoun', label: 'Bamoun', nativeLabel: 'Shüpamom'),
  ewondo(code: 'ewondo', label: 'Ewondo', nativeLabel: 'Ewondo');

  const Language({
    required this.code,
    required this.label,
    required this.nativeLabel,
  });

  /// Identifiant échangé avec l'API (cf. docs/API_CONTRACT.md).
  final String code;

  /// Nom affiché en français.
  final String label;

  /// Nom de la langue dans la langue elle-même.
  final String nativeLabel;

  static Language fromCode(String code) => Language.values.firstWhere(
    (l) => l.code == code,
    orElse: () => throw ArgumentError('Langue inconnue : $code'),
  );

  /// La langue du correspondant dans une conversation bamoun ↔ ewondo.
  Language get counterpart => this == bamoun ? ewondo : bamoun;
}
