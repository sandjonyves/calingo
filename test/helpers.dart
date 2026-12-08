import 'package:calingo/core/config/app_config.dart';
import 'package:calingo/core/di/injection.dart';
import 'package:intl/date_symbol_data_local.dart';

/// Configuration de test : mode simulé, sans délai ni erreur aléatoire.
const testConfig = AppConfig(
  useMocks: true,
  apiBaseUrl: '',
  wsBaseUrl: '',
  supabaseUrl: '',
  supabaseAnonKey: '',
  mockFailureRate: 0,
  mockLatency: 0,
);

Future<void> setUpTestDependencies() async {
  await initializeDateFormatting('fr');
  await sl.reset();
  await configureDependencies(testConfig);
}
