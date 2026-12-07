import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app.dart';
import 'package:game_grid/pages/config_error_page.dart';
import 'package:game_grid/services/app_config.dart';

void main() {
  testWidgets('boots and shows the placeholder page', (tester) async {
    await tester.pumpWidget(
      GameGridApp(
        config: const AppConfig(
          supabaseUrl: 'http://127.0.0.1:54321',
          supabaseAnonKey: 'k',
          siteUrl: 'http://localhost:8080',
          envName: 'local',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('GameGrid'), findsOneWidget);
    expect(find.text('League admin for amateur volleyball'), findsOneWidget);
  });

  testWidgets('invalid config shows ConfigErrorPage instead of crashing', (
    tester,
  ) async {
    await tester.pumpWidget(
      GameGridApp(
        config: const AppConfig(
          supabaseUrl: '',
          supabaseAnonKey: '',
          siteUrl: '',
          envName: '',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ConfigErrorPage), findsOneWidget);
    expect(find.text('SUPABASE_URL'), findsOneWidget);
  });
}
