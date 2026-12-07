# lib/services/ - Supabase access wrappers

**Responsibility:** the ONLY place that talks to Supabase (PostgREST, Auth, Storage, Edge Functions). Thin and injectable.

## File map

```
app_config.dart   - AppConfig: SUPABASE_URL, SUPABASE_ANON_KEY, SITE_URL, ENV_NAME read from --dart-define; validate() lists missing/invalid defines
supabase_provider.dart - SupabaseProvider: owns the one SupabaseClient (only class reading Supabase.instance); test seam via constructor
```

Planned: one abstract interface plus one Supabase implementation per area, e.g. league_repository.dart (interface) and supabase_league_repository.dart; auth_service.dart.

## Who calls whom

Controllers -> services (through abstract interfaces). Services -> `supabase_flutter` and `lib/models/`. Services never import controllers, pages or `lib/domain/`.

## Invariants

- No business rules here: map rows to models, translate errors, nothing else.
- Each service has an abstract interface so controllers are unit-tested with hand-written fakes or `mocktail` mocks.
- Never use the service-role key in the client. The anon key plus RLS is the security boundary.
- Row-to-model mapping lives next to the model (`fromJson`) or in the service, not in the page.

## Where new behaviour goes

New table / RPC / edge function call -> a method on the matching service (or a new service) plus an interface entry. A new migration it depends on -> `supabase/` (see `supabase/CLAUDE.md`).

Size: soft limit ~400 LOC per file. Tests: test/services with a mocked client.
