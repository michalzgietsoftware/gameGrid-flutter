# S91 Remote config values in an app_config table

**Status:** Draft | **Release:** v0.8.1 Teams core | **ID:** S91

**Depends on:** `2026-12-06_1320-cutover-deploy-and-rollback.md`, `2026-12-09_1300-teams-and-managers-design-record.md`

## TLDR

Backend + service. The project has no remote config today. Add a Supabase table `app_config(key, value jsonb, client_visible, description, updated_at)` that the operator edits in the Supabase dashboard (no client writes), a SQL helper `app_config_int(key, default)` that triggers use for server-side limits, and a Flutter `RemoteConfigService` that reads client-visible values for display. Keys seeded: `max_teams_per_manager = 3` (S92, owner decision D3) and `minor_age_threshold = 15` (S93, D5); S104 reads `email_max_per_minute` (default 30) when present. Design record S90 section 4.

## Goal

One remote source of tunable values, enforced in the database and shown in the app, changeable without a release.

## Non-goals

- No admin UI for editing values (the operator uses the dashboard or SQL; `hitl-todo.md`).
- No per-user overrides (Backlog).
- No Firebase Remote Config.

## Legacy behaviour reference

NEW. No legacy equivalent.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_app_config.sql` | create | table, RLS (select for `anon`, `authenticated` where `client_visible`; no insert/update/delete policy, no client write grant), `app_config_int(p_key text, p_default int) returns int` (`stable`, `security definer`, `set search_path = ''`, returns the default for a missing, non-integer or negative value), insert of the default rows `('max_teams_per_manager', '3', true, ...)`, `('minor_age_threshold', '15', true, ...)` and `('email_max_per_minute', '30', false, ...)` with `on conflict do nothing` |
| `supabase/tests/app_config.test.sql` | create | pgTAP |
| `lib/services/remote_config_service.dart` | create | interface |
| `lib/services/supabase/supabase_remote_config_service.dart` | create | reads `app_config` once per session, caches the map |
| `test/fakes/fake_remote_config_service.dart` | create | fake with scripted values |
| `lib/services/CLAUDE.md`, `supabase/CLAUDE.md`, `test/CLAUDE.md` | change | file maps |
| `lib/main.dart` (dependencies wiring) | change | build the service into the app dependencies |

## Service API

```dart
abstract class RemoteConfigService {
  /// Integer value of [key], or [fallback] when the key is missing, not an integer or the read fails.
  /// Never throws; the first call loads all client-visible values, later calls use the cache.
  Future<int> getInt(String key, {required int fallback});

  /// Drops the cache (used after sign-in/out).
  void invalidate();
}

abstract final class RemoteConfigKeys {
  static const maxTeamsPerManager = 'max_teams_per_manager';
  static const maxTeamsPerManagerDefault = 3;
  static const minorAgeThreshold = 'minor_age_threshold';
  static const minorAgeThresholdDefault = 15;
}
```

The name avoids `lib/services/app_config.dart` (build-time environment config, S03).

## Controller API

None in this spec.

## l10n keys

None (no UI).

## Acceptance criteria

- [ ] `anon` and `authenticated` can select client-visible rows only; insert, update and delete are denied for both (pgTAP).
- [ ] `app_config_int('max_teams_per_manager', 3)` returns 3 on a fresh reset; returns the default for a missing key, a string value and a negative value.
- [ ] Migration sorts after `20261208150200` and the S89 delta; no applied migration edited.
- [ ] `RemoteConfigService.getInt` returns the fallback on a network error (unit test with the fake transport) and never throws.

## Tests to write

- `supabase/tests/app_config.test.sql`
- `test/services/supabase/supabase_remote_config_service_test.dart`

## Open questions

None. Decided 2026-12-09 (S90 D3, D5): 3 teams per user, minor threshold 15; the operator may change the values in the dashboard (`hitl-todo.md`).

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green; `supabase test db` green
- [ ] No new user-facing strings
- [ ] Relevant `CLAUDE.md` file maps updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
