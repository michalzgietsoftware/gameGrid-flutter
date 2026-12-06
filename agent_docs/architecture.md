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

## State

`ChangeNotifier` for a feature's state, `ValueNotifier` for single values. Views use `ListenableBuilder` / `ValueListenableBuilder`. Each controller exposes explicit loading, error and data state.

## Errors

Services translate Supabase errors into a small set of app exceptions; controllers turn them into state; pages show localized messages (never raw server text).

## Routing

`go_router` in `lib/app.dart`. Public routes (match page via QR) need no session; admin routes redirect to sign-in when there is no session. Redirects are UX only; RLS enforces access.

## Security stance

The client is untrusted. Authorization lives in RLS (`agent_docs/supabase-rls-rbac.md`). Only the anon / publishable key ships in the app, supplied through `--dart-define`.

## Legacy

Behaviour and data model come from the Astro + React project; its specs are in `docs/legacy/`. The `transition-league-status` edge function and migrations are reused unchanged.
