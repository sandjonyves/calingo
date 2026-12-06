import 'package:get_it/get_it.dart';

import '../config/app_config.dart';

/// Conteneur d'injection de dépendances.
final GetIt sl = GetIt.instance;

/// Enregistre les services de l'application.
///
/// Chaque service externe (auth, conversations, messages, temps réel, ASR,
/// NMT, TTS) est déclaré par une interface et possède deux implémentations :
/// `Mock…` et `Api…`. Le choix se fait ici, une seule fois, selon
/// [AppConfig.useMocks] ; le reste de l'application n'en sait rien.
Future<void> configureDependencies(AppConfig config) async {
  sl.registerSingleton<AppConfig>(config);

  if (config.useMocks) {
    _registerMocks();
  } else {
    await _registerApi(config);
  }
}

void _registerMocks() {
  // Les services simulés sont enregistrés à l'étape 3.
}

Future<void> _registerApi(AppConfig config) async {
  // Les implémentations réelles sont enregistrées à l'étape 11.
}
