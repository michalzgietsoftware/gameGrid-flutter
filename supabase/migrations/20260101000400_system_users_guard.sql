-- migration: 20260101000400_system_users_guard.sql
-- purpose: guarded, idempotent bootstrap of the two STRUCTURAL auth users.
--   system user  00000000-...-0001: owns audit columns of seeded/system rows
--   archive user 00000000-...-0002: receives the leagues of deleted profiles (handle_profile_deletion)
-- rules:
--   - neither user can sign in: banned_until = 'infinity' and no password is ever set
--   - only id, email and banned_until are inserted, so the block also runs on hosted projects
--     whose auth.users carries extra Supabase columns
--   - the applied baseline (20260101000000_schema.sql) is never edited; this block re-asserts
--     the same rows and bans them on projects where the baseline already ran
--   - re-running the block changes nothing
-- demo and test data never go here: see supabase/seed.sql (local db reset only).

do $$
declare
  system_user_id constant uuid := '00000000-0000-0000-0000-000000000001';
  archive_user_id constant uuid := '00000000-0000-0000-0000-000000000002';
begin
  insert into auth.users (id, email, banned_until)
  values
    (system_user_id, 'system@example.com', 'infinity'),
    (archive_user_id, 'archive@example.com', 'infinity')
  on conflict do nothing;

  -- rows created by the baseline on existing projects: ban them as well
  update auth.users
  set banned_until = 'infinity'
  where id in (system_user_id, archive_user_id)
    and banned_until is distinct from 'infinity';

  -- the signup trigger may already have created a profile named after the (missing) email;
  -- rename it so the profile reads correctly. Re-running keeps the same values.
  insert into profiles (id, full_name, created_by, updated_by)
  values
    (system_user_id, 'System User', system_user_id, system_user_id),
    (archive_user_id, 'Archive User', system_user_id, system_user_id)
  on conflict (id) do update set full_name = excluded.full_name;
end;
$$;
