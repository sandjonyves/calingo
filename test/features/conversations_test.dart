import 'package:calingo/app/app.dart';
import 'package:calingo/core/di/injection.dart';
import 'package:calingo/core/mock/mock_backend.dart';
import 'package:calingo/features/auth/domain/auth_repository.dart';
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

  Future<void> openNewConversation(WidgetTester tester) async {
    await tester.pumpWidget(const CalingoApp());
    await tester.pumpAndSettle();
    expect(find.textContaining('Aucune conversation'), findsOneWidget);
    await tester.tap(find.text('Nouvelle conversation'));
    await tester.pumpAndSettle();
  }

  testWidgets('créer une conversation affiche son code', (tester) async {
    await openNewConversation(tester);
    await tester.tap(find.text('Créer une conversation'));
    await tester.pumpAndSettle();

    expect(find.text('Copier le code'), findsOneWidget);
    expect(find.text('Ouvrir la conversation'), findsOneWidget);
  });

  testWidgets('CA02 : rejoindre une conversation complète est refusé', (
    tester,
  ) async {
    await openNewConversation(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Code d’invitation'),
      'PLEIN1',
    );
    await tester.tap(find.text('Rejoindre'));
    await tester.pumpAndSettle();

    expect(
      find.text('Cette conversation a déjà deux participants.'),
      findsOneWidget,
    );
  });

  testWidgets('RG02 : rejoindre un locuteur de la même langue est refusé', (
    tester,
  ) async {
    await openNewConversation(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Code d’invitation'),
      'DEMOBA',
    );
    await tester.tap(find.text('Rejoindre'));
    await tester.pumpAndSettle();

    expect(find.textContaining('parle aussi bamoun'), findsOneWidget);
  });

  testWidgets('un code mal formé est signalé', (tester) async {
    await openNewConversation(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Code d’invitation'),
      'AB',
    );
    await tester.tap(find.text('Rejoindre'));
    await tester.pumpAndSettle();

    expect(find.text('Le code contient 6 caractères.'), findsOneWidget);
  });
}
