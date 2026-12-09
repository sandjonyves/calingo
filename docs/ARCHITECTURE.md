# Calingo — Documentation technique de l'application

Ce document décrit l'application mobile et web : son organisation, la manière de la
brancher au backend FastAPI, et la correspondance entre le cahier des charges et le code.
Le contrat d'échange avec le backend est dans [API_CONTRACT.md](API_CONTRACT.md).

## 1. Choix techniques

| Besoin | Choix | Raison |
|---|---|---|
| Mobile + web, un seul code | Flutter 3.41 / Dart 3.11 | Choix du cahier des charges (§5.3) ; Flutter Web officiel |
| État de l'interface | `flutter_bloc` (Cubits) | États explicites, testables (tours de parole) |
| Navigation | `go_router` | Routes protégées, liens d'invitation `/join/:code` |
| Injection | `get_it` | Bascule unique simulé ↔ réel |
| Authentification | `supabase_flutter` | Choix du cahier (Supabase Auth) |
| REST | `dio` | Intercepteur de jeton, envoi multipart |
| Temps réel | `web_socket_channel` | WebSocket du backend (WSS) |
| Audio | `record`, `just_audio`, `cross_file` | Android, iOS et navigateur |

## 2. Organisation du code

Architecture propre découpée par fonctionnalité. Chaque fonctionnalité contient :
`domain/` (entités et interfaces, sans dépendance technique), `data/` (implémentations
`Mock…` et réelles) et `presentation/` (écrans et Cubits).

```
lib/
├── main.dart                 démarrage : formats de date, injection, application
├── app/                      widget racine, router (redirections selon la session), thème
├── core/
│   ├── config/               AppConfig (lu depuis --dart-define)
│   ├── di/injection.dart     ← SEUL endroit où l'on choisit simulé ou réel
│   ├── error/failures.dart   erreurs métier présentables (jamais d'exception brute à l'écran)
│   ├── mock/mock_backend.dart serveur simulé complet (règles de gestion, tours, chaîne IA)
│   └── network/              ApiClient (dio), conversion JSON ⇄ entités
├── shared/                   Language, formulaires, sélecteur de langue, formats
└── features/
    ├── auth/                 compte, session (Supabase ou simulé)
    ├── conversations/        accueil, création, invitation, rejoindre
    ├── chat/                 écran de conversation, bulles, audio
    ├── turn_taking/          tours de parole : état serveur → vue (TurnView), canal temps réel
    ├── language_processing/  interfaces ASR / NMT / TTS et versions simulées
    └── profile/
```

Correspondance avec le modèle de données du cahier (§7.3) :

| Table (MLD) | Entité Dart |
|---|---|
| UTILISATEUR | `AppUser` |
| CONVERSATION / PARTICIPATION | `Conversation`, `Participant` |
| MESSAGE | `Message` (+ `MessageStatus`) |
| TRANSCRIPTION | `Transcription` (texte + confiance) |
| TRADUCTION | `Translation` (langues, confiance, langue pivot) |
| AUDIO | `AudioInfo` (durée, disponibilité original / traduit) |

## 3. Principe de fonctionnement

1. L'application envoie un message par l'API REST ; elle reçoit le message dans son premier
   état (`translating` pour un texte, `transcribing` pour un message vocal).
2. Le **backend** exécute la chaîne ASR → NMT → TTS et publie chaque étape sur le WebSocket
   (`message.updated`). L'application ne parle jamais directement aux modèles.
3. Le serveur fait **autorité sur le tour de parole** : il diffuse l'état complet
   (`turn.changed`). L'application traduit cet état en actions possibles grâce à
   `TurnView` (`lib/features/turn_taking/presentation/turn_view.dart`).
4. À chaque (re)connexion, `session.state` restaure l'état complet ; l'application
   recharge aussi l'historique pour récupérer les messages manqués.

## 4. Lancer l'application

```bash
flutter pub get
flutter run -d chrome                     # mode simulé (par défaut)
flutter test                              # tests automatiques
flutter build web                         # version web (build/web)
flutter build apk --release               # application Android
```

Mode connecté, quand le backend est prêt :

```bash
flutter run \
  --dart-define=USE_MOCKS=false \
  --dart-define=API_BASE_URL=https://<api>/api/v1 \
  --dart-define=WS_BASE_URL=wss://<api>/ws \
  --dart-define=SUPABASE_URL=https://<projet>.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=<clé publique> \
  --dart-define=PUBLIC_WEB_URL=https://<adresse de la version web>
```

Aucune clé n'est écrite dans le code. La clé Supabase utilisée est la clé **publique**
(anon / publishable) ; la sécurité des données repose sur les règles RLS côté Supabase et
sur les contrôles du backend (§9).

## 5. Brancher le backend : liste de contrôle

- [ ] Valider [API_CONTRACT.md](API_CONTRACT.md) avec l'équipe backend (routes, événements,
      codes d'erreur). Toute différence se corrige dans `lib/core/network/api_json.dart`
      et les classes `Api…`, sans toucher aux écrans.
- [ ] Le backend vérifie le JWT Supabase (`Authorization: Bearer`, et `?token=` sur le
      WebSocket) et lit `nom` / `langue` dans les `user_metadata`.
- [ ] Le backend renvoie les erreurs au format `{ "code", "message" }`, avec un message en
      français : il est affiché tel quel.
- [ ] Les URL audio renvoyées par `/messages/{id}/audio-url` sont signées et temporaires
      (Supabase Storage).
- [ ] CORS autorisé pour l'adresse de la version web.
- [ ] Tester avec deux comptes (un bamoun, un ewondo) sur deux appareils.

## 6. Le mode simulé

`MockBackend` applique les mêmes règles que le backend attendu. Il sert à développer et à
démontrer l'application sans serveur, et de référence de comportement pour l'équipe
backend. Ses services ASR / NMT / TTS **ne traduisent rien** : ils produisent des textes
marqués « simulé », avec des délais et des niveaux de confiance réalistes, et des pannes
aléatoires (`MOCK_FAILURE_RATE`, 0,15 par défaut).

Outils de démonstration : compte `demo@calingo.cm` / `demo1234`, codes `DEMOBA`, `DEMOEW`,
`PLEIN1`, mots-clés `#doute` et `#erreur`, menu **« Simuler une coupure réseau »** dans
une conversation.

## 7. Traçabilité : critères d'acceptation

| Critère (§4.5) | Implémentation | Test automatique |
|---|---|---|
| CA01 Deux participants rejoignent une session | `MockBackend.createConversation/joinConversation`, `NewConversationPage` | `mock_backend_test` |
| CA02 Pas de troisième participant | code `CONVERSATION_FULL` | `mock_backend_test`, `conversations_test` |
| CA03 Choix de la langue | `RegisterPage`, `LanguageSelector` | `widget_test` |
| CA04 Enregistrer et envoyer un message vocal | `VoiceRecorderCubit`, `RecordAudioRecorder` | `conversation_flow_test` |
| CA05 Pas de parole simultanée | serveur : `turn.denied` ; client : saisie bloquée hors tour | `mock_backend_test`, `turn_view_test` |
| CA06 ASR | backend ; affichage du texte reconnu et de la confiance | `conversation_flow_test` (simulé) |
| CA07 Traduction | backend ; bulle original / traduction | `conversation_flow_test` (simulé) |
| CA08 Restitution audio | lecture de l'audio traduit (`JustAudioPlayer`) | `conversation_flow_test` (lecteur factice) |
| CA09 États synchronisés | état du tour diffusé par le serveur, `TurnView` | `turn_view_test`, `network_test` |
| CA10 Refus et absence de réponse | « Plus tard », délai de 30 s | `mock_backend_test` (RG10) |
| CA11 Erreurs de traitement signalées | bulles d'erreur, « Réessayer », tableau 12 | `mock_backend_test`, `conversation_flow_test` |
| CA12 Reprise après coupure | reconnexion WebSocket + `session.state` | `network_test`, `conversation_flow_test` |

CA06 à CA08 dépendent de la qualité des modèles : ils devront être revalidés avec le
backend réel et des locuteurs bamoun et ewondo (§10.4).

## 8. Limites connues

- Pas de notifications push : l'application doit être ouverte pour recevoir les messages.
- Pas de pagination dans l'interface au-delà des 50 derniers messages (l'API la prévoit).
- Les liens d'invitation ouvrent la version web ; l'ouverture directe dans l'application
  Android (deep link) n'est pas configurée.
- Pas de chiffrement de bout en bout (reporté par le cahier des charges, §1.5 et §9.5).
- La version iOS n'a pas été compilée : il faut un Mac. Le code et la permission micro
  sont prêts.
