-- migration: 20261229100000_platform_admin_value.sql
-- purpose: S143 admin panel, part 1: the platform_admin value of the user_capability enum (decision 0024).
-- spec: specification/2026-12-29_1000-admin-role-panel-and-user-roles.md
-- contents:
--   1. enum value platform_admin (the platform owner's role; granted only in the SQL editor, never from the app)
-- rules:
--   - a new enum value cannot be used in the transaction that adds it, so the value sits in its own migration;
--     the uses (helper, functions, audit log) are in 20261229100100_admin_panel.sql
-- rollback: none for enum values in Postgres; an unused value is harmless (the second migration's rollback drops
--           every function and the table that use it)

alter type public.user_capability add value if not exists 'platform_admin';
