# Architecture

## Layers

```
pages (views) -> controllers (ChangeNotifier) -> services (Supabase) / domain (pure rules) -> models
```

- **Pages** build widgets from controller state and forward intents. No logic.
- **Controllers** (`lib/controllers/`) own state, validation orchestration, loading/error handling. They depend on abstract service interfaces and on `lib/domain/`.
- **Services** (`lib/services/`) are thin wrappers over `supabase_flutter`. The only code that imports it.
- **Domain** (`lib/domain/`) is pure Dart: standings, round-robin schedule, set validation.
- **Models** (`lib/models/`) are immutable data classes with `fromJson` / `toJson`.

## Dependency injection

Constructor injection only. `main.dart` builds the concrete services, creates controllers, passes them down (via `GameGridApp` and route builders). Tests construct controllers with fakes. No service locator, no `GlobalKey` access to controllers.

## Service and fake pattern

- An abstract interface in `lib/services/` (e.g. league_repository.dart). The Supabase implementation in `lib/services/supabase/` (e.g. supabase_league_repository.dart) is the code importing `supabase_flutter` for that area; nothing outside `lib/services/` imports it.
- Every service method returns `Future<Result<T>>` (`lib/domain/result.dart`); a thrown error becomes `Err(mapError(e, st))` (see `error-codes.md`).
- `lib/app_dependencies.dart`: `AppDependencies` holds the service interfaces; `Dependencies.of(context)` reads them from an `InheritedWidget`. `lib/app_bootstrap.dart` (`bootstrapApp`) builds the dependencies, the loaded `LocaleController` and the Supabase provider; `main.dart` wraps `GameGridApp` in `Dependencies`. Feature screens read it through `Dependencies.of`. No GlobalKey, no service locator.
- Fakes: hand-written classes in `test/fakes/` implementing the interface and recording calls through `CallRecorder`. Helpers `ok`, `okVoid`, `err` build results. Mocks (`mocktail`) are allowed for a single test.
- Widget tests use `pumpApp(tester, child, deps: ..., locale: ...)` from `test/helpers/pump_app.dart`.

## Controller lifecycle

- A controller is a `ChangeNotifier` that mixes in `LoadableController` (`lib/controllers/base_controller.dart`). Its action calls go through `run(() => service.x())`, which sets `ViewState.loading`, maps `Err` to `error` and notifies.
- The page `State` creates the controller in `initState` (with the dependencies from `Dependencies.of(context)`), calls `dispose()` in `dispose()`, and listens with `ListenableBuilder`. Nothing else owns the controller.
- A notification after `dispose` is dropped, so late service results are safe.

## Review checklist

- No `import 'package:supabase_flutter/...'` outside `lib/services/` (per-area implementations live in `lib/services/supabase/`; `lib/main.dart` only if it ever needs it).
- Services return `Result`; controllers never see raw exceptions.
- Every new controller has a test with fakes; every new service method has an error-mapping test.

## State

`ChangeNotifier` for a feature's state, `ValueNotifier` for single values. Views use `ListenableBuilder` / `ValueListenableBuilder`. Each controller exposes explicit loading, error and data state.

## Errors

Services translate Supabase errors into a small set of app exceptions; controllers turn them into state; pages show localized messages (never raw server text).

## Routing

`go_router` in `lib/app.dart`. Public routes (match page via QR) need no session; admin routes redirect to sign-in when there is no session. Redirects are UX only; RLS enforces access.

## Design system

Provenance: the palette, the component format and the bundled Roboto are a one-time copy of the referee app's v0.6.0 design (`refereeApp` repo, commit `c88b4dfc`), made in S80. There is no runtime link or sync; a palette change in the referee app is a new spec here. Layers: `lib/design/palette.dart` (hex values only) -> `tokens.dart` (`AppColors`, context-aware) and `component_tokens.dart` -> `theme_components.dart` / `app_theme.dart` (Material 3 themes, no `ColorScheme.fromSeed`). Fonts: `assets/fonts/` (Roboto, Apache 2.0). Rules and file map: `lib/design/CLAUDE.md`.

## Security stance

The client is untrusted. Authorization lives in RLS (`agent_docs/supabase-rls-rbac.md`). Only the anon / publishable key ships in the app, supplied through `--dart-define`.

## Legacy

Behaviour and data model come from the Astro + React project; its specs are in `docs/legacy/`. The `transition-league-status` edge function and migrations are reused unchanged.
