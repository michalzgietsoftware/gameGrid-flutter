-- migration: 20261215120000_league_name_no_control_chars.sql
-- purpose: S126 a league name never contains a control character (U+0001-U+001F, U+007F), in the app and in
--          the database. A newline or tab in the name reached the invitation e-mail payload (S60), the worker
--          rejected it and the pending invitation blocked the address for 7 days.
-- spec: specification/2026-12-15_1010-league-name-no-control-characters.md (S126)
-- contents:
--   1. normalise existing rows: control characters become a space, the value is trimmed, and a name that
--      would be empty becomes a placeholder ('League ' plus the first 8 characters of the id). Only rows that
--      hold a control character are touched; the updated_at/version side effects are the usual update ones.
--   2. CHECK leagues_name_no_control_chars: name must not match [\x01-\x1f\x7f]. The same set as the
--      worker's text rule (supabase/functions/email-worker/templates/common.ts), ASCII only.
-- The hosted database is recreated from zero (decision 0016); this file matters for local data and for a
-- fresh `supabase db reset`.

-- 1. normalise existing data (the CHECK below would otherwise fail on such rows)
update public.leagues
   set name = btrim(regexp_replace(name, '[\x01-\x1f\x7f]', ' ', 'g'))
 where name ~ '[\x01-\x1f\x7f]';

update public.leagues
   set name = 'League ' || left(id::text, 8)
 where btrim(name) = '';

-- 2. the rule
alter table public.leagues
  add constraint leagues_name_no_control_chars
  check (name !~ '[\x01-\x1f\x7f]');

comment on constraint leagues_name_no_control_chars on public.leagues is 'S126: the league name holds no control character (U+0001-U+001F, U+007F); the app validator and the e-mail worker use the same set.';
