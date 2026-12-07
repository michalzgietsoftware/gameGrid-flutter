# test/ - tests

**Responsibility:** automated tests. The test tree mirrors `lib/`.

## File map

```
app_smoke_test.dart   - boots GameGridApp (valid config shows the placeholder; invalid config shows ConfigErrorPage)
pages/config_error_page_test.dart - ConfigErrorPage lists the problem define names
services/app_config_test.dart - AppConfig: missing, TODO, bad URL, unknown ENV_NAME, validate()
domain/result_test.dart - Result: when, map, valueOrNull for Ok and Err
services/error_mapper_test.dart - table-driven: each exception or code to its AppError
services/supabase_provider_test.dart - SupabaseProvider returns the injected client
components/app_scaffold_test.dart - AppScaffold gutter and 1100 dp content cap (360 and 1400 dp)
components/breakpoints_test.dart - isWide threshold at 840 dp
design/app_theme_test.dart - light and dark themes build and differ in brightness
```

Planned folders (create with the first test): controllers, fakes (shared fake services).

## Who calls whom

Controller tests use fake services from the fakes folder (or `mocktail`). Domain tests are plain `test()`. Widget tests pump pages with fake controllers. No test talks to a real Supabase; database behaviour is covered by pgTAP in `supabase/tests/`.

## Invariants

- New logic ships with tests in the same PR; bug fixes start with a failing test.
- Tests are deterministic (inject clocks/random); no network.
- `flutter test --coverage` must pass in CI.

## Where new behaviour goes

Mirror the path of the file under test: lib/controllers/x.dart -> test/controllers/x_test.dart.

Size: soft limit ~400 LOC per file; split by scenario group.
