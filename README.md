# Calingo

Application mobile et web de **médiation linguistique bamoun ↔ ewondo**.
Deux participants échangent des messages textuels et vocaux, traduits automatiquement
dans la langue de chacun (ASR → NMT → TTS), avec une gestion explicite des tours de parole.

Projet INFO 5132 — Site web dynamique, ENS, Université de Yaoundé I (2026–2027).

## Lancer l'application

Prérequis : Flutter ≥ 3.41.

```bash
flutter pub get
flutter run -d chrome          # web
flutter run                    # appareil Android / émulateur
```

Par défaut, l'application démarre en **mode simulé** : l'authentification, les
conversations, le temps réel et les services linguistiques sont simulés localement.
Aucun backend n'est nécessaire.

### Mode simulé

Le serveur simulé (`lib/core/mock/mock_backend.dart`) applique les mêmes règles que le
backend attendu : deux participants au maximum, langues différentes, un seul orateur à
la fois, invitation à répondre avec délai, confirmation des transcriptions incertaines.
Un **interlocuteur simulé** rejoint chaque nouvelle conversation et répond, ce qui permet
de tester une conversation complète avec un seul appareil.

Les traductions affichées sont marquées « simulé » : **aucune vraie traduction n'est
produite** tant que les modèles de l'équipe IA ne sont pas branchés.

| Élément | Valeur |
|---|---|
| Compte de démonstration | `demo@calingo.cm` / `demo1234` (bamoun) |
| Code `DEMOBA` | un locuteur bamoun attend un locuteur ewondo |
| Code `DEMOEW` | un locuteur ewondo attend un locuteur bamoun |
| Code `PLEIN1` | conversation déjà complète (refus attendu) |
| Mot-clé `#doute` dans un message | traduction peu fiable |
| Mot-clé `#erreur` dans un message | échec de traduction |
| `--dart-define=MOCK_FAILURE_RATE=0` | démonstration sans erreur aléatoire |

### Mode connecté

```bash
flutter run \
  --dart-define=USE_MOCKS=false \
  --dart-define=API_BASE_URL=https://<api>/api/v1 \
  --dart-define=WS_BASE_URL=wss://<api>/ws \
  --dart-define=SUPABASE_URL=https://<projet>.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=<clé anon> \
  --dart-define=PUBLIC_WEB_URL=https://<adresse de la version web>
```

Le contrat entre l'application et le backend est décrit dans
[docs/API_CONTRACT.md](docs/API_CONTRACT.md).

## Architecture

Architecture propre, découpée par fonctionnalité :

```
lib/
├── app/                  # widget racine, router, thème
├── core/                 # config, injection, erreurs, réseau
├── shared/               # éléments communs (Language, widgets)
└── features/
    ├── auth/             # connexion, inscription, choix de la langue
    ├── conversations/    # accueil, création, invitation par code
    ├── chat/             # messages texte et vocaux
    ├── turn_taking/      # machine à états des tours de parole
    ├── language_processing/  # interfaces ASR / NMT / TTS
    └── profile/
```

Chaque fonctionnalité suit `domain/` (entités, interfaces), `data/` (implémentations
`Mock…` et `Api…`) et `presentation/` (écrans, Blocs). Le passage des mocks aux
services réels se fait uniquement dans `lib/core/di/injection.dart`.

## Construire

```bash
flutter build web --release      # site statique dans build/web
flutter build apk --release      # build/app/outputs/flutter-apk/app-release.apk
```

## Qualité

```bash
flutter analyze
flutter test
```

## Documentation

- [Guide utilisateur](docs/GUIDE_UTILISATEUR.md) : utilisation de l'application, captures d'écran.
- [Documentation technique](docs/ARCHITECTURE.md) : organisation du code, branchement du
  backend, traçabilité des critères d'acceptation, limites connues.
- [Contrat d'API](docs/API_CONTRACT.md) : routes REST et événements WebSocket attendus du backend.
