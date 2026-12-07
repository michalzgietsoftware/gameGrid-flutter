# lib/ - application root

**Responsibility:** the app's Dart sources. This file is the entry map; each sub-folder has its own `CLAUDE.md`. Pattern rules (services, fakes, DI, controller lifecycle) are in `agent_docs/architecture.md`.

## File map

```
main.dart           - entry point: reads AppConfig, initialises Supabase when valid, runs GameGridApp
app.dart            - GameGridApp: MaterialApp.router, theme, l10n, router from router/app_router.dart
app_dependencies.dart - AppDependencies (service interfaces and FeatureFlags) and Dependencies.of(context) InheritedWidget
```

Sub-folders: controllers/, components/, design/, domain/, l10n/, models/, pages/, router/, services/.

## Who calls whom

main.dart -> app.dart -> router/ -> pages -> controllers -> services / domain. app_dependencies.dart is read by pages and widget tests.

## Invariants

- No globals, no GlobalKey, no service locator: dependencies are constructor parameters or come from `Dependencies.of`.
- Layering per `agent_docs/architecture.md`; nothing under lib/ imports test code.
