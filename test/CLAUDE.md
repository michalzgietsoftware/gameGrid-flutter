# test/ - tests

**Responsibility:** automated tests. The test tree mirrors `lib/`.

## File map

```
app_smoke_test.dart   - boots GameGridApp and checks the placeholder page
services/app_config_test.dart - AppConfig: empty and TODO values mean not configured
components/app_scaffold_test.dart - AppScaffold gutter and 1100 dp content cap (360 and 1400 dp)
components/breakpoints_test.dart - isWide threshold at 840 dp
design/app_theme_test.dart - light and dark themes build and differ in brightness
```

Planned folders (create with the first test): controllers, domain, pages, fakes (shared fake services).

## Who calls whom

Controller tests use fake services from the fakes folder (or `mocktail`). Domain tests are plain `test()`. Widget tests pump pages with fake controllers. No test talks to a real Supabase; database behaviour is covered by pgTAP in `supabase/tests/`.

## Invariants

- New logic ships with tests in the same PR; bug fixes start with a failing test.
- Tests are deterministic (inject clocks/random); no network.
- `flutter test --coverage` must pass in CI.

## Where new behaviour goes

Mirror the path of the file under test: lib/controllers/x.dart -> test/controllers/x_test.dart.

Size: soft limit ~400 LOC per file; split by scenario group.
