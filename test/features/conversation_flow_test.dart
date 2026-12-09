import 'package:calingo/app/app.dart';
import 'package:calingo/core/di/injection.dart';
import 'package:calingo/core/mock/mock_backend.dart';
import 'package:calingo/features/auth/domain/auth_repository.dart';
import 'package:calingo/features/chat/domain/audio_services.dart';
import 'package:calingo/features/conversations/domain/conversation_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

void main() {
  setUp(() async {
    await setUpTestDependencies();
    await sl<AuthRepository>().signIn(
      email: MockBackend.demoEmail,
      password: MockBackend.demoPassword,
    );
  });

  /// Avance le temps simulé par petits pas : les indicateurs de progression
  /// tournent en continu, et `pumpAndSettle` ferait expirer l'invitation.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Ouvre une conversation avec l'interlocuteur simulé (ewondo).
  Future<void> openConversation(WidgetTester tester) async {
    await tester.runAsync(() async {
      await sl<ConversationRepository>().create();
      // Laisse l'interlocuteur simulé rejoindre la conversation.
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pumpWidget(const CalingoApp());
    await settle(tester);
    await tester.tap(find.text('Ateba (simulé)'));
    await settle(tester);
  }

  /// Démonte l'application et arrête les minuteries du serveur simulé.
  Future<void> cleanUp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await sl<MockBackend>().dispose();
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('conversation texte complète avec tours de parole', (
    tester,
  ) async {
    await openConversation(tester);
    expect(find.textContaining('Vous parlez bamoun'), findsOneWidget);

    // RG05 : la saisie n'est possible qu'après avoir obtenu la parole.
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text('Demander la parole'));
    await settle(tester);
    expect(find.text('Vous avez la parole'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Bonjour');
    await tester.pump();
    await tester.tap(find.byTooltip('Envoyer'));
    await settle(tester);

    // Original et traduction affichés séparément (§8.3).
    expect(find.text('Bonjour'), findsOneWidget);
    expect(find.text('[Ewondo · simulé] Bonjour'), findsOneWidget);

    // L'interlocuteur simulé répond, puis invite l'utilisateur (RG09).
    expect(find.textContaining('[Bamoun · simulé]'), findsOneWidget);
    expect(find.text('Ateba (simulé) vous invite à répondre'), findsOneWidget);

    await tester.tap(find.text('Répondre'));
    await settle(tester);
    expect(find.text('Vous avez la parole'), findsOneWidget);

    // Rendre la parole sans envoyer.
    await tester.tap(find.text('Rendre la parole'));
    await settle(tester);
    expect(find.text('Demander la parole'), findsOneWidget);

    await cleanUp(tester);
  });

  testWidgets('message vocal : enregistrement, traduction et lecture', (
    tester,
  ) async {
    await openConversation(tester);
    await tester.tap(find.text('Demander la parole'));
    await settle(tester);

    await tester.tap(find.byTooltip('Enregistrer un message vocal'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Enregistrement'), findsOneWidget);

    await tester.tap(find.byTooltip('Envoyer le message vocal'));
    await settle(tester);

    // Mon message vocal, avec le texte reconnu et sa traduction.
    expect(find.text('Mon message'), findsOneWidget);
    expect(find.textContaining('[Ewondo · simulé]'), findsOneWidget);

    await tester.tap(find.byTooltip('Écouter').first);
    await settle(tester);
    expect((sl<AudioPlayerService>() as FakePlayer).played, isNotEmpty);

    await cleanUp(tester);
  });

  testWidgets('traduction en échec : réessayer est proposé', (tester) async {
    await openConversation(tester);
    await tester.tap(find.text('Demander la parole'));
    await settle(tester);

    await tester.enterText(find.byType(TextField), 'Bonjour #erreur');
    await tester.pump();
    await tester.tap(find.byTooltip('Envoyer'));
    await settle(tester);

    expect(find.text('Échec du traitement'), findsOneWidget);
    expect(find.text('Réessayer'), findsOneWidget);
    // L'expéditeur garde la parole.
    expect(find.text('Vous avez la parole'), findsOneWidget);

    await cleanUp(tester);
  });

  testWidgets('traduction peu fiable : avertissement côté expéditeur', (
    tester,
  ) async {
    await openConversation(tester);
    await tester.tap(find.text('Demander la parole'));
    await settle(tester);

    await tester.enterText(find.byType(TextField), 'Bonjour #doute');
    await tester.pump();
    await tester.tap(find.byTooltip('Envoyer'));
    await settle(tester);

    expect(find.text('Traduction incertaine'), findsOneWidget);

    await cleanUp(tester);
  });

  testWidgets('CA12 : la session est restaurée après une coupure', (
    tester,
  ) async {
    await openConversation(tester);
    await tester.tap(find.byTooltip('Options'));
    await settle(tester);
    await tester.tap(find.text('Simuler une coupure réseau'));
    // Le menu déclenche l'action après son animation de fermeture.
    await settle(tester);
    expect(find.textContaining('Reconnexion en cours'), findsOneWidget);

    await tester.pump(const Duration(seconds: 4));
    await settle(tester);
    expect(find.textContaining('Reconnexion en cours'), findsNothing);
    expect(find.text('Demander la parole'), findsOneWidget);

    await cleanUp(tester);
  });

  testWidgets('fermer la conversation bloque les échanges', (tester) async {
    await openConversation(tester);
    await tester.tap(find.byTooltip('Options'));
    await settle(tester);
    await tester.tap(find.text('Fermer la conversation'));
    await settle(tester);
    await tester.tap(find.text('Fermer'));
    await settle(tester);

    expect(find.text('Conversation fermée'), findsOneWidget);

    await cleanUp(tester);
  });
}
