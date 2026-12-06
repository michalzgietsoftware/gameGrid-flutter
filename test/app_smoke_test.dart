import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app.dart';
import 'package:game_grid/services/app_config.dart';

void main() {
  testWidgets('boots and shows the placeholder page', (tester) async {
    await tester.pumpWidget(
      GameGridApp(
        config: const AppConfig(supabaseUrl: '', supabaseAnonKey: ''),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('GameGrid'), findsOneWidget);
    expect(find.text('League admin for amateur volleyball'), findsOneWidget);
  });
}
