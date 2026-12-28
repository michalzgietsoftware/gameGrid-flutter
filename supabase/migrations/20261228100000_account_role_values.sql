-- migration: 20261228100000_account_role_values.sql
-- purpose: S137 account roles, part 1: the two new values of the user_capability enum (decision 0023).
-- spec: specification/2026-12-28_1010-account-roles-schema-and-gates.md
-- contents:
--   1. enum values organizer (creates a league) and team_owner (creates a team profile)
-- rules:
--   - a new enum value cannot be used in the transaction that adds it, so the values sit in their own migration;
--     the uses (policies, functions, backfill) are in 20261228100100_account_roles.sql
-- rollback: none for enum values in Postgres; drop the values only by recreating the type (not worth it: unused values
--           are harmless, and the second migration's rollback removes every row that holds them)

alter type public.user_capability add value if not exists 'organizer';
alter type public.user_capability add value if not exists 'team_owner';
