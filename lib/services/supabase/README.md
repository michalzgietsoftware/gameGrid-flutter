# lib/services/supabase/

The only place where Supabase is called: PostgREST queries, RPCs, Auth, Storage and Edge Functions. Each concrete service here implements an abstract interface from `lib/services/` and maps rows with the model's `fromJson`. Every public method returns `Future<Result<T>>`: it catches Supabase and network errors and returns `Err(mapError(e, st))`, so a controller never sees a raw exception. Business rules do not belong here; RLS is the security boundary.

Review rule: no `supabase_flutter` import outside `lib/services/`. This folder holds the per-area implementations; `supabase_provider.dart` and `error_mapper.dart` sit in `lib/services/` itself.
