# lib/ - application root

**Responsibility:** the app's Dart sources. This file is the entry map; each sub-folder has its own `CLAUDE.md`. Pattern rules (services, fakes, DI, controller lifecycle) are in `agent_docs/architecture.md`.

## File map

```
main.dart           - entry point, kept thin: bootstrapApp, then runApp(Dependencies(GameGridApp))
app_bootstrap.dart  - bootstrapApp(config, preferences): AppBootstrap (Supabase when valid, LocaleController loaded, AppDependencies with FeatureFlags.forEnv and BuildInfo from config, enableDevGallery via isDevGalleryEnabled: local only); pure wiring, tested
app.dart            - GameGridApp: MaterialApp.router, theme, l10n, router from router/app_router.dart; the builder mounts OfflineBanner above the navigator when a ConnectivityController is passed (S52)
app_dependencies.dart - AppDependencies (service interfaces: auth, leagues, teams, schedule, matches (S33), invitations (S62), team links (teamLinks, S98, optional); SessionController, FeatureFlags, BuildInfo for the footer, siteUrl for the match page QR (S88)) and Dependencies.of(context) InheritedWidget
```

Sub-folders: controllers/, components/, design/, domain/, l10n/, models/, pages/, router/, services/.

## Who calls whom

main.dart -> app.dart -> router/ -> pages -> controllers -> services / domain. app_dependencies.dart is read by pages and widget tests.

## Invariants

- No globals, no GlobalKey, no service locator: dependencies are constructor parameters or come from `Dependencies.of`.
- Layering per `agent_docs/architecture.md`; nothing under lib/ imports test code.
