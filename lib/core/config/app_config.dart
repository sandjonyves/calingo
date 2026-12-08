/// Configuration globale de l'application.
///
/// Les valeurs sont lues depuis `--dart-define` au lancement, ce qui évite de
/// committer des secrets :
///
/// ```bash
/// flutter run \
///   --dart-define=USE_MOCKS=false \
///   --dart-define=API_BASE_URL=https://api.example.cm/api/v1 \
///   --dart-define=WS_BASE_URL=wss://api.example.cm/ws \
///   --dart-define=SUPABASE_URL=https://xxx.supabase.co \
///   --dart-define=SUPABASE_ANON_KEY=...
/// ```
///
/// Sans argument, l'application démarre en mode simulé (mocks) : aucun
/// backend n'est nécessaire.
class AppConfig {
  const AppConfig({
    required this.useMocks,
    required this.apiBaseUrl,
    required this.wsBaseUrl,
    required this.supabaseUrl,
    required this.supabaseAnonKey,
    this.publicWebUrl = '',
    this.mockFailureRate = .15,
    this.mockLatency = 1,
    this.turnInviteTimeout = const Duration(seconds: 30),
    this.maxVoiceDuration = const Duration(seconds: 60),
  });

  factory AppConfig.fromEnvironment() {
    final failureRate = double.tryParse(
      const String.fromEnvironment('MOCK_FAILURE_RATE'),
    );
    return AppConfig(
      useMocks: const bool.fromEnvironment('USE_MOCKS', defaultValue: true),
      apiBaseUrl: const String.fromEnvironment(
        'API_BASE_URL',
        defaultValue: 'http://localhost:8000/api/v1',
      ),
      wsBaseUrl: const String.fromEnvironment(
        'WS_BASE_URL',
        defaultValue: 'ws://localhost:8000/ws',
      ),
      supabaseUrl: const String.fromEnvironment('SUPABASE_URL'),
      supabaseAnonKey: const String.fromEnvironment('SUPABASE_ANON_KEY'),
      publicWebUrl: const String.fromEnvironment('PUBLIC_WEB_URL'),
      mockFailureRate: failureRate ?? .15,
    );
  }

  /// `true` : tous les services externes sont simulés localement.
  final bool useMocks;

  final String apiBaseUrl;
  final String wsBaseUrl;
  final String supabaseUrl;
  final String supabaseAnonKey;

  /// Adresse publique de la version web, utilisée dans les liens
  /// d'invitation (ex. `https://calingo.web.app`). Sur le web, l'adresse
  /// courante est utilisée par défaut.
  final String publicWebUrl;

  /// Mode simulé : probabilité de résultats incertains ou d'échecs
  /// (`--dart-define=MOCK_FAILURE_RATE=0` pour une démonstration sans erreur).
  final double mockFailureRate;

  /// Mode simulé : multiplicateur des délais de traitement (0 en test).
  final double mockLatency;

  /// Délai laissé au destinataire pour accepter de prendre la parole (RG10).
  final Duration turnInviteTimeout;

  /// Durée maximale d'un message vocal.
  final Duration maxVoiceDuration;

  bool get hasSupabase => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
