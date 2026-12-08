import 'package:flutter/foundation.dart';

import '../../../core/config/app_config.dart';

/// Lien d'invitation vers une conversation, ou `null` si l'application n'a
/// pas d'adresse web publique (application mobile sans `PUBLIC_WEB_URL`).
///
/// Le routeur web de Flutter utilise par défaut des adresses en `#/…`.
String? inviteLink(AppConfig config, String code) {
  final base = config.publicWebUrl.isNotEmpty
      ? config.publicWebUrl
      : (kIsWeb ? Uri.base.origin + Uri.base.path : '');
  if (base.isEmpty) return null;
  final normalized = base.endsWith('/') ? base : '$base/';
  return '$normalized#/join/$code';
}
