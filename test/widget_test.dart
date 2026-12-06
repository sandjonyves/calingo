import 'package:calingo/app/app.dart';
import 'package:calingo/core/config/app_config.dart';
import 'package:calingo/core/di/injection.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() async {
    await sl.reset();
    await configureDependencies(AppConfig.fromEnvironment());
  });

  testWidgets("L'application démarre en mode simulé", (tester) async {
    await tester.pumpWidget(const CalingoApp());
    await tester.pumpAndSettle();

    expect(find.text('Calingo'), findsOneWidget);
    expect(find.text('Mode simulé (mocks)'), findsOneWidget);
  });
}
