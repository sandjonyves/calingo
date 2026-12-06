import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/config/app_config.dart';
import '../core/di/injection.dart';

/// Chemins de navigation (parcours §8.2 : authentification → accueil →
/// conversation → retour à l'accueil).
abstract final class Routes {
  static const home = '/';
  static const login = '/login';
  static const register = '/register';
  static const newConversation = '/conversations/new';
  static const profile = '/profile';

  static String conversation(String id) => '/conversations/$id';
  static String join(String code) => '/join/$code';
}

GoRouter buildRouter() {
  return GoRouter(
    initialLocation: Routes.home,
    routes: [
      GoRoute(
        path: Routes.home,
        builder: (context, state) => const _PlaceholderPage(title: 'Calingo'),
      ),
    ],
  );
}

/// Page temporaire, remplacée par les vrais écrans au fil des étapes.
class _PlaceholderPage extends StatelessWidget {
  const _PlaceholderPage({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final config = sl<AppConfig>();
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.translate, size: 64),
            const SizedBox(height: 16),
            Text(
              'Médiation linguistique bamoun ↔ ewondo',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(config.useMocks ? 'Mode simulé (mocks)' : 'Mode connecté'),
          ],
        ),
      ),
    );
  }
}
