-- migration: 20261214160000_revoke_truncate_api_roles.sql
-- purpose: S120. anon and authenticated held TRUNCATE on every public relation (found by the S57 matrix).
--          TRUNCATE is not subject to row level security, so these roles could empty a table
--          (the foreign keys only refuse it today). The privilege is revoked from the existing relations
--          and from the default privileges of the migration owner (postgres), so new tables get no TRUNCATE either.
-- spec: specification/2026-12-14_1100-revoke-truncate-from-api-roles.md (S120)
-- scope: only TRUNCATE. SELECT, INSERT, UPDATE and DELETE grants, policies, and the grants of service_role,
--        postgres and supabase_admin are not touched. The Supabase platform default privileges (supabase_admin) are not changed.
-- rollback: see the S120 rollback SQL (outside the repo) and the Backtrack in the spec.

revoke truncate on all tables in schema public from anon, authenticated;

alter default privileges in schema public revoke truncate on tables from anon, authenticated;
alter default privileges for role postgres in schema public revoke truncate on tables from anon, authenticated;

-- REFERENCES and TRIGGER: not used through the API (creating a foreign key or a trigger is owner DDL).
-- Revoked in the same way; the pgTAP suite and the DB integration tests pass without them (S120 Backtrack).
revoke references, trigger on all tables in schema public from anon, authenticated;

alter default privileges in schema public revoke references, trigger on tables from anon, authenticated;
alter default privileges for role postgres in schema public revoke references, trigger on tables from anon, authenticated;
