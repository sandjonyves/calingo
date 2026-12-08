import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/presentation/auth_cubit.dart';
import '../features/auth/presentation/login_page.dart';
import '../features/auth/presentation/register_page.dart';
import '../features/profile/presentation/profile_page.dart';

/// Chemins de navigation (parcours §8.2 : authentification → accueil →
/// conversation → retour à l'accueil).
abstract final class Routes {
  static const splash = '/splash';
  static const home = '/';
  static const login = '/login';
  static const register = '/register';
  static const newConversation = '/conversations/new';
  static const profile = '/profile';

  static String conversation(String id) => '/conversations/$id';
  static String join(String code) => '/join/$code';
}

const _publicRoutes = {Routes.login, Routes.register};

GoRouter buildRouter(AuthCubit auth) {
  return GoRouter(
    initialLocation: Routes.home,
    refreshListenable: _StreamListenable(auth.stream),
    redirect: (context, state) {
      final status = auth.state.status;
      final location = state.matchedLocation;
      final isPublic = _publicRoutes.contains(location);

      if (status == AuthStatus.unknown) {
        return location == Routes.splash ? null : Routes.splash;
      }
      if (status == AuthStatus.unauthenticated) {
        if (isPublic) return null;
        // On mémorise la destination (ex. lien d'invitation) pour y revenir
        // après la connexion.
        final from = location == Routes.splash || location == Routes.home
            ? null
            : state.uri.toString();
        return Uri(
          path: Routes.login,
          queryParameters: from == null ? null : {'from': from},
        ).toString();
      }
      // Connecté.
      if (isPublic || location == Routes.splash) {
        return state.uri.queryParameters['from'] ?? Routes.home;
      }
      return null;
    },
    routes: [
      GoRoute(
        path: Routes.splash,
        builder: (context, state) =>
            const Scaffold(body: Center(child: CircularProgressIndicator())),
      ),
      GoRoute(
        path: Routes.login,
        builder: (context, state) => const LoginPage(),
      ),
      GoRoute(
        path: Routes.register,
        builder: (context, state) => const RegisterPage(),
      ),
      GoRoute(
        path: Routes.home,
        builder: (context, state) => const _HomePlaceholder(),
      ),
      GoRoute(
        path: Routes.profile,
        builder: (context, state) => const ProfilePage(),
      ),
    ],
  );
}

/// Accueil provisoire, remplacé à l'étape 5 (liste des conversations).
class _HomePlaceholder extends StatelessWidget {
  const _HomePlaceholder();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Conversations'),
        actions: [
          IconButton(
            tooltip: 'Profil',
            icon: const Icon(Icons.account_circle_outlined),
            onPressed: () => context.push(Routes.profile),
          ),
        ],
      ),
      body: const Center(child: Text('Vos conversations apparaîtront ici.')),
    );
  }
}

/// Adapte un `Stream` en `Listenable` pour rafraîchir le router.
class _StreamListenable extends ChangeNotifier {
  _StreamListenable(Stream<Object?> stream) {
    _subscription = stream.listen((_) => notifyListeners());
  }

  late final StreamSubscription<Object?> _subscription;

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    super.dispose();
  }
}
