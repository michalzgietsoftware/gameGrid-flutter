# S03 Supabase client bootstrap and environment config

**Status:** Done | **Release:** v0.1.0 Foundation | **ID:** S03

**Depends on:** none

## TLDR

Harden the existing `AppConfig` / `Supabase.initialize` in `main.dart`: validated config (URL, anon key, environment name, public site URL), a `SupabaseClient` accessor passed down by injection, and per-environment `--dart-define-from-file` files. The same Supabase project and migrations are kept.

## Goal

One tested place that reads build-time config and creates the only `SupabaseClient`; everything else receives it by constructor. Scaffold baseline already in the repo: `lib/main.dart`, `lib/app.dart` (`GameGridApp`), `lib/services/app_config.dart`, `lib/pages/home_page.dart`, `lib/l10n/app_{en,pl}.arb`, `l10n.yaml`, `test/app_smoke_test.dart`.

## Non-goals

- No service wrappers (S05+), no auth logic (S10).
- Do not commit real keys; example files only.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- Section 0 (how the old app worked), Q-16 (redirect URLs), `docs/legacy/ops/SUPABASE_CONFIGURATION.md`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/services/app_config.dart` | change | add `envName` (`local|integration|prod`), `siteUrl` (used for auth redirect URLs), `validate()` returning a list of problems |
| `lib/services/supabase_provider.dart` | create | `SupabaseProvider` exposing `SupabaseClient client`; test seam |
| `lib/main.dart` | change | validate config; show `ConfigErrorPage` when invalid instead of crashing |
| `lib/pages/config_error_page.dart` | create | lists missing defines |
| `config/env.example.json` | create | `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `ENV_NAME`, `SITE_URL` |
| `agent_docs/environment-setup.md` | change | document `flutter run --dart-define-from-file=config/env.local.json` |

## Service API

```dart
class AppConfig {
  final String supabaseUrl, supabaseAnonKey, siteUrl;
  final AppEnv env; // local | integration | prod
  List<String> validate();
}
class SupabaseProvider { SupabaseClient get client; }
```

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [ ] Missing/invalid defines render `ConfigErrorPage` (no exception at startup).
- [ ] `SITE_URL` is the single source for `emailRedirectTo` / `redirectTo` values (used in S10, S13, S14).
- [ ] `config/env.*.json` except `env.example.json` is git-ignored.
- [ ] No class other than `SupabaseProvider` reads `Supabase.instance`.

## Tests to write

- `test/services/app_config_test.dart`: validate(): empty, bad URL, valid, unknown env name

## Open questions

None.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

Deviations from this spec made during implementation (date 2026-12-07):

- `AppConfig` keeps the raw `envName` string and exposes `AppEnv? env` (null for an unknown name) instead of `final AppEnv env`, so `validate()` can report an invalid `ENV_NAME`.
- `validate()` returns define names (e.g. `SITE_URL`), not prose, so the service layer holds no user-facing text.
- `agent_docs/environment-setup.md` did not exist; created it instead of changing it. Also added `config/env.example.json` and `.gitignore` entries.
- Out of the file list but required (verifier issue): `scripts/run_dev.sh`, `.env.example`, `.github/workflows/build-web.yml`, `build-android.yml` and `agent_docs/ci-cd.md` now pass/document `SITE_URL` and `ENV_NAME` (CI reads them from repository variables `vars.SITE_URL` / `vars.ENV_NAME`; owner TODO in `hitl-todo.md`).
- The config check was first wired only on `/`; S06 moved it to a `MaterialApp.router` builder covering every route.
