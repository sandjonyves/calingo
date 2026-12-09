# Contrat d'API — Calingo (proposition v0.2)

> Proposition rédigée côté application mobile, **à valider par l'équipe backend / IA**.
> Tant qu'elle n'est pas validée, l'application fonctionne avec des services simulés (mocks)
> qui respectent exactement ce contrat.

- Base REST : `https://<api>/api/v1` (HTTPS obligatoire)
- Temps réel : `wss://<api>/ws/conversations/{conversation_id}?token=<jwt>`
- Authentification : Supabase Auth. Chaque requête porte `Authorization: Bearer <access_token Supabase>`.
- Format : JSON, dates ISO 8601 UTC, identifiants UUID.
- Langues : `"bamoun"` | `"ewondo"` (extensible, cf. exigence d'évolutivité).
- Erreurs : code HTTP adapté (400, 401, 403, 404, 409, 5xx) et corps
  `{ "code": "CONVERSATION_FULL", "message": "Message lisible en français" }`.
  Le `message` est affiché tel quel à l'utilisateur.
- Profil : à l'inscription, l'application enregistre `nom` et `langue` dans les
  `user_metadata` Supabase (présents dans le JWT), puis appelle `PATCH /me` pour que le
  backend crée ou mette à jour la ligne UTILISATEUR.

---

## 1. Utilisateurs

| Méthode | Route | Corps | Réponse |
|---|---|---|---|
| GET | `/me` | — | `User` |
| PATCH | `/me` | `{ "nom"?: string, "langue"?: Language }` | `User` |

```json
// User
{ "id": "uuid", "nom": "Ndam", "email": "a@b.cm", "langue": "bamoun" }
```

## 2. Conversations

| Méthode | Route | Corps | Réponse |
|---|---|---|---|
| GET | `/conversations` | — | `ConversationSummary[]` |
| POST | `/conversations` | — | `Conversation` (contient `code_invitation`) |
| POST | `/conversations/join` | `{ "code": "ABC123" }` | `Conversation` |
| GET | `/conversations/{id}` | — | `Conversation` |
| POST | `/conversations/{id}/close` | — | `Conversation` |

Erreurs spécifiques au `join` :
- `409 CONVERSATION_FULL` — déjà deux participants (RG01, CA02)
- `409 SAME_LANGUAGE` — même langue que l'autre participant (RG02)
- `404 INVALID_CODE`

```json
// Conversation
{
  "id": "uuid",
  "date_creation": "2026-12-06T10:00:00Z",
  "statut": "waiting | active | closed",
  "code_invitation": "ABC123",
  "participants": [ { "id": "uuid", "nom": "Ndam", "langue": "bamoun" } ]
}
// ConversationSummary = Conversation + { "dernier_message": Message | null }
```

## 3. Messages

| Méthode | Route | Corps | Réponse |
|---|---|---|---|
| GET | `/conversations/{id}/messages?before=<iso>&limit=50` | — | `Message[]` |
| POST | `/conversations/{id}/messages/text` | `{ "contenu": string, "audio_demande": bool }` | `Message` (statut `translating`) |
| POST | `/conversations/{id}/messages/voice` | multipart : `audio` (fichier), `duree_ms` | `Message` (statut `transcribing`) |
| POST | `/messages/{id}/confirm` | `{ "texte_corrige"?: string }` | `Message` |
| POST | `/messages/{id}/cancel` | — | `Message` (statut `failed`, code `CANCELLED`) : abandon d'un message à confirmer pour le répéter ; l'expéditeur récupère la parole |
| POST | `/messages/{id}/retry` | — | `Message` |
| GET | `/messages/{id}/audio-url?kind=original\|traduit` | — | `{ "url": string, "expire_le": iso }` (URL signée temporaire, §9.3) |

```json
// Message
{
  "id": "uuid",
  "conversation_id": "uuid",
  "expediteur_id": "uuid",
  "type": "text | voice",
  "contenu": "texte saisi (si text)",
  "date_envoi": "iso",
  "statut": "sending | transcribing | translating | synthesizing | delivered | needs_confirmation | failed",
  "transcription": { "texte_reconnu": "…", "confiance": 0.82 } | null,
  "traduction": {
    "texte_traduit": "…", "langue_source": "bamoun", "langue_cible": "ewondo",
    "confiance": 0.74, "via_pivot": true
  } | null,
  "audio": { "duree_ms": 4200, "original_disponible": true, "traduit_disponible": true } | null,
  "erreur": { "code": "ASR_LOW_CONFIDENCE", "message": "…", "reessayable": true } | null
}
```

Codes d'erreur de traitement (tableau 12 du cahier des charges) :
`ASR_LOW_CONFIDENCE`, `ASR_FAILED`, `NMT_UNCERTAIN`, `NMT_FAILED`, `TTS_UNAVAILABLE`,
`LANGUAGE_UNIDENTIFIED`, `SERVICE_UNAVAILABLE`, `CANCELLED`.

Règles côté serveur attendues par l'application :
- envoyer un message (texte ou vocal) exige d'avoir la parole, sinon `409 NOT_YOUR_TURN` (RG05) ;
- après l'envoi, le tour passe en `processing` ; à la remise du message, le destinataire est invité (`turn.invite`) ;
- en cas d'échec (`failed`), l'expéditeur récupère la parole (`speaking`) pour réessayer ou répéter ;
- en `needs_confirmation`, le tour reste en `processing` jusqu'à `confirm` ou `cancel`.

## 4. Temps réel (WebSocket)

Enveloppe commune : `{ "type": "<event>", "data": { … }, "ts": "iso" }`

Le serveur fait autorité sur l'état du tour : à chaque changement, il diffuse l'état
**complet** (`turn.changed`) aux deux participants, ce qui évite toute désynchronisation (EF11).

### Client → serveur

| type | data | Rôle |
|---|---|---|
| `turn.request` | `{}` | Demander la parole (RG04) |
| `turn.release` | `{}` | Rendre la parole sans envoyer |
| `turn.accept` | `{}` | Accepter l'invitation à répondre |
| `turn.decline` | `{}` | Refuser l'invitation |
| `ping` | `{}` | Maintien de connexion (toutes les 20 s) |

### Serveur → client

| type | data | Rôle |
|---|---|---|
| `session.state` | `SessionState` | Envoyé à chaque connexion / reconnexion (RG12, EF14) |
| `participant.joined` | `Participant` | Le second participant a rejoint la conversation |
| `presence.changed` | `{ "user_id", "en_ligne": bool }` | Connexion / déconnexion d'un participant |
| `turn.changed` | `Tour` + `"raison"?: "sent\|released\|declined\|timeout"` | Nouvel état du tour ; `raison` quand la parole redevient libre (RG10) |
| `turn.denied` | `{ "reason": "BUSY" }` | Envoyé **au seul demandeur** : quelqu'un parle déjà (CA05) |
| `message.created` / `message.updated` | `Message` | Nouveau message / changement de statut ou de résultat |
| `conversation.closed` | `{}` | Conversation fermée |
| `error` | `{ "code", "message" }` | Erreur (ex. action refusée) |
| `pong` | `{}` | |

```json
// Participant
{ "id": "uuid", "nom": "Ndam", "langue": "bamoun" }

// Tour
{ "etat": "free | speaking | processing | inviting", "user_id": "uuid|null", "expire_le": "iso|null" }

// SessionState
{ "conversation": Conversation, "tour": Tour, "en_ligne": ["uuid"] }
```

Cycle attendu d'un tour :
`free` → (`turn.request`) → `speaking` (demandeur) → (envoi d'un message) → `processing`
→ (message remis) → `inviting` (destinataire, avec `expire_le`) → `turn.accept` → `speaking`
(destinataire), ou `turn.decline` / délai dépassé → `free`.

## 5. Paramètres à fixer ensemble

- Délai de réponse à une invitation de tour : **proposé 30 s**.
- Seuils de confiance τ (ASR / NMT) : décidés côté backend après les tests ; le client affiche seulement le statut `needs_confirmation`.
- Durée maximale d'un message vocal : **proposé 60 s**. Format : AAC/M4A (mobile), WebM/Opus (web).
- Durée de conservation des audios (§9.3).
