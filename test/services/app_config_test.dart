import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/services/app_config.dart';

void main() {
  test('configured when both values are real', () {
    const c = AppConfig(
      supabaseUrl: 'http://127.0.0.1:54321',
      supabaseAnonKey: 'k',
    );
    expect(c.isSupabaseConfigured, isTrue);
  });

  test('not configured when a value is empty', () {
    const c = AppConfig(supabaseUrl: '', supabaseAnonKey: 'k');
    expect(c.isSupabaseConfigured, isFalse);
  });

  test('not configured when a value is the TODO placeholder', () {
    const a = AppConfig(supabaseUrl: 'TODO', supabaseAnonKey: 'k');
    const b = AppConfig(supabaseUrl: 'http://x', supabaseAnonKey: 'TODO');
    expect(a.isSupabaseConfigured, isFalse);
    expect(b.isSupabaseConfigured, isFalse);
  });
}
