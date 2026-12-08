import 'package:calingo/app/app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  setUp(setUpTestDependencies);

  Future<void> startApp(WidgetTester tester) async {
    await tester.pumpWidget(const CalingoApp());
    await tester.pumpAndSettle();
  }

  testWidgets("sans session, l'application ouvre l'écran de connexion", (
    tester,
  ) async {
    await startApp(tester);
    expect(find.text('Se connecter'), findsOneWidget);
    expect(find.text('Mode simulé'), findsOneWidget);
  });

  testWidgets('connexion avec le compte de démonstration', (tester) async {
    await startApp(tester);
    await tester.tap(find.text('Remplir'));
    await tester.tap(find.text('Se connecter'));
    await tester.pumpAndSettle();

    expect(find.text('Conversations'), findsOneWidget);
  });

  testWidgets('identifiants incorrects : message d’erreur', (tester) async {
    await startApp(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Adresse électronique'),
      'inconnu@test.cm',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Mot de passe'),
      'mauvais',
    );
    await tester.tap(find.text('Se connecter'));
    await tester.pumpAndSettle();

    expect(find.text('Adresse ou mot de passe incorrect.'), findsOneWidget);
  });

  testWidgets("CA03 : l'inscription exige le choix de la langue", (
    tester,
  ) async {
    await startApp(tester);
    await tester.tap(find.text('Pas encore de compte ? Créer un compte'));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextFormField, 'Nom'), 'Ateba');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Adresse électronique'),
      'ateba@test.cm',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Mot de passe'),
      'secret1',
    );
    await tester.tap(find.text('Créer mon compte'));
    await tester.pumpAndSettle();
    expect(find.text('Choisissez votre langue.'), findsOneWidget);

    await tester.tap(find.text('Ewondo'));
    await tester.tap(find.text('Créer mon compte'));
    await tester.pumpAndSettle();
    expect(find.text('Conversations'), findsOneWidget);

    // Le profil affiche la langue choisie, puis on se déconnecte.
    await tester.tap(find.byTooltip('Profil'));
    await tester.pumpAndSettle();
    expect(find.text('ateba@test.cm'), findsOneWidget);
    await tester.tap(find.text('Se déconnecter'));
    await tester.pumpAndSettle();
    expect(find.text('Se connecter'), findsOneWidget);
  });
}
