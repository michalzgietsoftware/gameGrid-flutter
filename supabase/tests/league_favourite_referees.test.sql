-- S105: favourite referees per league and search_referees. Migration 20261222110000_league_favourite_referees.sql.
-- Catalogue and grants (RLS on, no TRUNCATE, REFERENCES or TRIGGER, search_referees definer with search_path public,
-- execute for authenticated only), RLS by actor (owner, admin, viewer, stranger, anon), insert rules (referee role
-- only, added_by is the caller), delete and update refused, role dropped (hidden, back when restored), search rules
-- (favourites first, empty query, 3+ characters for a name prefix, case-insensitive, wildcards escaped, exact e-mail,
-- per league favourites, 20 rows, no e-mail in the result, owner and admin only).
-- Users: O owner, A admin, V viewer, S stranger, R1 and R2 and R3 favourites, N user without the role, D dropped role,
-- Z referee of another league's favourites only, bulk referees for the 20 row cap.
-- Fixed ids: league L 5105...0001, league L2 5105...0002; users a105....
begin;
create extension if not exists pgtap with schema extensions;
select plan(57);

create function pg_temp.as_user(p_uid uuid)
returns void
language plpgsql
as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_uid, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
end;
$$;

create function pg_temp.as_anon()
returns void
language plpgsql
as $$
begin
  perform set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
  execute 'set local role anon';
end;
$$;

create function pg_temp.as_postgres()
returns void
language plpgsql
as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
end;
$$;

--
-- fixtures (as postgres). The signup trigger creates the profile; the names are set below.
--
insert into auth.users (id, email) values
  ('aaaaaaaa-0105-0000-0000-000000000001', 'owner@fav.test.io'),
  ('aaaaaaaa-0105-0000-0000-000000000002', 'admin@fav.test.io'),
  ('aaaaaaaa-0105-0000-0000-000000000003', 'viewer@fav.test.io'),
  ('aaaaaaaa-0105-0000-0000-000000000004', 'stranger@fav.test.io'),
  ('aaaaaaaa-0105-0000-0000-000000000005', 'jan.kowalski@fav.test.io'),
  ('aaaaaaaa-0105-0000-0000-000000000006', 'anna.nowak@fav.test.io'),
  ('aaaaaaaa-0105-0000-0000-000000000007', 'piotr@fav.test.io'),
  ('aaaaaaaa-0105-0000-0000-000000000008', 'ewa@fav.test.io'),
  ('aaaaaaaa-0105-0000-0000-000000000009', 'ka.zed@fav.test.io'),
  ('aaaaaaaa-0105-0000-0000-00000000000a', 'kaxro.zed@fav.test.io'),
  ('aaaaaaaa-0105-0000-0000-00000000000b', 'dropped@fav.test.io'),
  ('aaaaaaaa-0105-0000-0000-00000000000c', 'maja@fav.test.io'),
  ('aaaaaaaa-0105-0000-0000-00000000000d', 'zofia.kowal@fav.test.io'),
  ('aaaaaaaa-0105-0000-0000-00000000000e', 'lena@fav.test.io');

update public.profiles set full_name = v.name
from (values
  ('aaaaaaaa-0105-0000-0000-000000000001'::uuid, 'Owen Owner'),
  ('aaaaaaaa-0105-0000-0000-000000000002'::uuid, 'Adam Admin'),
  ('aaaaaaaa-0105-0000-0000-000000000003'::uuid, 'Victor Viewer'),
  ('aaaaaaaa-0105-0000-0000-000000000004'::uuid, 'Steve Stranger'),
  ('aaaaaaaa-0105-0000-0000-000000000005'::uuid, 'Jan Kowalski'),
  ('aaaaaaaa-0105-0000-0000-000000000006'::uuid, 'Anna Nowak'),
  ('aaaaaaaa-0105-0000-0000-000000000007'::uuid, 'Kowal Piotr'),
  ('aaaaaaaa-0105-0000-0000-000000000008'::uuid, 'Kowalczyk Ewa'),
  ('aaaaaaaa-0105-0000-0000-000000000009'::uuid, 'Ka_ro Zed'),
  ('aaaaaaaa-0105-0000-0000-00000000000a'::uuid, 'Kaxro Zed'),
  ('aaaaaaaa-0105-0000-0000-00000000000b'::uuid, 'Dropped Ref'),
  ('aaaaaaaa-0105-0000-0000-00000000000c'::uuid, 'Kowalska Maja'),
  ('aaaaaaaa-0105-0000-0000-00000000000d'::uuid, 'Zofia Kowal'),
  ('aaaaaaaa-0105-0000-0000-00000000000e'::uuid, 'Lena Ref')
) as v(id, name)
where public.profiles.id = v.id;

-- referee role (self-declared, S63): everyone except O, A, V, S and N
insert into public.user_capabilities (user_id, capability) values
  ('aaaaaaaa-0105-0000-0000-000000000005', 'referee'),
  ('aaaaaaaa-0105-0000-0000-000000000006', 'referee'),
  ('aaaaaaaa-0105-0000-0000-000000000007', 'referee'),
  ('aaaaaaaa-0105-0000-0000-000000000009', 'referee'),
  ('aaaaaaaa-0105-0000-0000-00000000000a', 'referee'),
  ('aaaaaaaa-0105-0000-0000-00000000000b', 'referee'),
  ('aaaaaaaa-0105-0000-0000-00000000000c', 'referee'),
  ('aaaaaaaa-0105-0000-0000-00000000000d', 'referee'),
  ('aaaaaaaa-0105-0000-0000-00000000000e', 'referee');

-- 21 more referees for the 20 row cap
with bulk as (
  insert into auth.users (id, email)
  select gen_random_uuid(), 'bulk' || g || '@fav.test.io' from generate_series(1, 21) g
  returning id
)
insert into public.user_capabilities (user_id, capability)
select id, 'referee' from bulk;
update public.profiles set full_name = 'Bulk Ref'
where id in (select id from auth.users where email like 'bulk%@fav.test.io');

insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public) values
  ('5105e000-0000-0000-0000-000000000001', 'Fav League', '2026', 'aaaaaaaa-0105-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0105-0000-0000-000000000001', 'aaaaaaaa-0105-0000-0000-000000000001', false),
  ('5105e000-0000-0000-0000-000000000002', 'Other League', '2026', 'aaaaaaaa-0105-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0105-0000-0000-000000000001', 'aaaaaaaa-0105-0000-0000-000000000001', false);

insert into public.league_members (league_id, user_id, role) values
  ('5105e000-0000-0000-0000-000000000001', 'aaaaaaaa-0105-0000-0000-000000000002', 'admin'),
  ('5105e000-0000-0000-0000-000000000001', 'aaaaaaaa-0105-0000-0000-000000000003', 'viewer');

-- favourites of L: R1 (Jan), R2 (Anna), D (Dropped); Z (Zofia) is a favourite of L2 only
insert into public.league_favourite_referees (league_id, referee_user_id, added_by) values
  ('5105e000-0000-0000-0000-000000000001', 'aaaaaaaa-0105-0000-0000-000000000005', 'aaaaaaaa-0105-0000-0000-000000000001'),
  ('5105e000-0000-0000-0000-000000000001', 'aaaaaaaa-0105-0000-0000-000000000006', 'aaaaaaaa-0105-0000-0000-000000000001'),
  ('5105e000-0000-0000-0000-000000000001', 'aaaaaaaa-0105-0000-0000-00000000000b', 'aaaaaaaa-0105-0000-0000-000000000001'),
  ('5105e000-0000-0000-0000-000000000002', 'aaaaaaaa-0105-0000-0000-00000000000d', 'aaaaaaaa-0105-0000-0000-000000000001');

--
-- 0. catalogue: RLS, grants, function attributes and execute privileges
--
select ok((select relrowsecurity from pg_class where oid = 'public.league_favourite_referees'::regclass),
  'RLS is enabled on league_favourite_referees');
select ok(not exists (
    select 1
    from unnest(array['anon', 'authenticated']) as r(rol),
         unnest(array['TRUNCATE', 'REFERENCES', 'TRIGGER']) as p(priv)
    where has_table_privilege(r.rol, 'public.league_favourite_referees', p.priv)),
  'no TRUNCATE, REFERENCES or TRIGGER for anon or authenticated (S120)');
select ok(not has_table_privilege('anon', 'public.league_favourite_referees', 'SELECT'),
  'anon has no privilege on the table');
select ok(not has_table_privilege('authenticated', 'public.league_favourite_referees', 'UPDATE'),
  'authenticated has no UPDATE privilege (rows are added and removed only)');
select ok(exists (
    select 1 from pg_proc p
    where p.oid = 'public.search_referees(uuid, text)'::regprocedure
      and p.prosecdef and p.proconfig @> array['search_path=public']),
  'search_referees is security definer with search_path public');
select ok(not has_function_privilege('anon', 'public.search_referees(uuid, text)', 'EXECUTE'),
  'anon cannot execute search_referees');
select ok(has_function_privilege('authenticated', 'public.search_referees(uuid, text)', 'EXECUTE'),
  'authenticated can execute search_referees');
select ok(not has_function_privilege('authenticated', 'public.guard_favourite_referee()', 'EXECUTE'),
  'the trigger function is not executable by authenticated');
select is(
  (select array_length(proargnames, 1) from pg_proc where oid = 'public.search_referees(uuid, text)'::regprocedure),
  6,
  'search_referees returns user_id, display_name, avatar_url and is_favourite (no other column)');
select ok(not exists (
    select 1 from pg_proc p, unnest(p.proargnames) as n(name)
    where p.oid = 'public.search_referees(uuid, text)'::regprocedure and n.name = 'email'),
  'search_referees has no email column');

--
-- 1. adding favourites (owner) and the read by each actor
--
select pg_temp.as_user('aaaaaaaa-0105-0000-0000-000000000001');
select lives_ok($$
  insert into public.league_favourite_referees (league_id, referee_user_id, added_by)
  values ('5105e000-0000-0000-0000-000000000001', 'aaaaaaaa-0105-0000-0000-000000000007', 'aaaaaaaa-0105-0000-0000-000000000001')
$$, 'owner adds a referee to the league favourites');
select is((select count(*)::int from public.league_favourite_referees), 5, 'owner (owner of L and L2) reads the four favourites of L and the one of L2');
select pg_temp.as_user('aaaaaaaa-0105-0000-0000-000000000002');
select is((select count(*)::int from public.league_favourite_referees where league_id = '5105e000-0000-0000-0000-000000000001'), 4,
  'admin reads the favourites of L');
select pg_temp.as_user('aaaaaaaa-0105-0000-0000-000000000003');
select is((select count(*)::int from public.league_favourite_referees), 0, 'viewer reads no favourite');
select pg_temp.as_user('aaaaaaaa-0105-0000-0000-000000000004');
select is((select count(*)::int from public.league_favourite_referees), 0, 'stranger reads no favourite');
select pg_temp.as_anon();
select throws_ok($$ select count(*) from public.league_favourite_referees $$, '42501', null,
  'anon cannot read the favourites');

--
-- 2. adding refused: viewer, stranger, non-referee, added_by of someone else
--
select pg_temp.as_user('aaaaaaaa-0105-0000-0000-000000000003');
select throws_ok($$
  insert into public.league_favourite_referees (league_id, referee_user_id, added_by)
  values ('5105e000-0000-0000-0000-000000000001', 'aaaaaaaa-0105-0000-0000-00000000000e', 'aaaaaaaa-0105-0000-0000-000000000003')
$$, '42501', null, 'viewer cannot add a favourite');
select pg_temp.as_user('aaaaaaaa-0105-0000-0000-000000000004');
select throws_ok($$
  insert into public.league_favourite_referees (league_id, referee_user_id, added_by)
  values ('5105e000-0000-0000-0000-000000000001', 'aaaaaaaa-0105-0000-0000-00000000000e', 'aaaaaaaa-0105-0000-0000-000000000004')
$$, '42501', null, 'stranger cannot add a favourite');
select pg_temp.as_user('aaaaaaaa-0105-0000-0000-000000000001');
select throws_ok($$
  insert into public.league_favourite_referees (league_id, referee_user_id, added_by)
  values ('5105e000-0000-0000-0000-000000000001', 'aaaaaaaa-0105-0000-0000-000000000008', 'aaaaaaaa-0105-0000-0000-000000000001')
$$, 'P0001', 'not_a_referee', 'a user without the referee role cannot be added');
select throws_ok($$
  insert into public.league_favourite_referees (league_id, referee_user_id, added_by)
  values ('5105e000-0000-0000-0000-000000000001', 'aaaaaaaa-0105-0000-0000-00000000000e', 'aaaaaaaa-0105-0000-0000-000000000002')
$$, '42501', null, 'added_by must be the caller');
select throws_ok($$
  insert into public.league_favourite_referees (league_id, referee_user_id, added_by)
  values ('5105e000-0000-0000-0000-000000000001', 'aaaaaaaa-0105-0000-0000-000000000005', 'aaaaaaaa-0105-0000-0000-000000000001')
$$, '23505', null, 'a second row for the same referee and league is refused');
select throws_ok($$
  update public.league_favourite_referees set added_at = now()
  where referee_user_id = 'aaaaaaaa-0105-0000-0000-000000000005'
$$, '42501', null, 'owner cannot update a favourite row (no UPDATE grant)');

--
-- 3. admin adds and removes; viewer removal is silently filtered; owner removes
--
select pg_temp.as_user('aaaaaaaa-0105-0000-0000-000000000002');
select lives_ok($$
  insert into public.league_favourite_referees (league_id, referee_user_id, added_by)
  values ('5105e000-0000-0000-0000-000000000001', 'aaaaaaaa-0105-0000-0000-00000000000e', 'aaaaaaaa-0105-0000-0000-000000000002')
$$, 'admin adds a referee');
select pg_temp.as_user('aaaaaaaa-0105-0000-0000-000000000003');
select lives_ok($$
  delete from public.league_favourite_referees where referee_user_id = 'aaaaaaaa-0105-0000-0000-00000000000e'
$$, 'viewer delete runs but removes nothing');
select pg_temp.as_postgres();
select is((select count(*)::int from public.league_favourite_referees
  where league_id = '5105e000-0000-0000-0000-000000000001' and referee_user_id = 'aaaaaaaa-0105-0000-0000-00000000000e'), 1,
  'the viewer delete left the row in place');
select pg_temp.as_user('aaaaaaaa-0105-0000-0000-000000000001');
select lives_ok($$
  delete from public.league_favourite_referees where referee_user_id = 'aaaaaaaa-0105-0000-0000-00000000000e'
$$, 'owner removes a favourite');
select is((select count(*)::int from public.league_favourite_referees where referee_user_id = 'aaaaaaaa-0105-0000-0000-00000000000e'), 0,
  'the removed favourite is gone');

-- favourites of L now: Jan, Anna, Piotr, Dropped
--
-- 4. search (owner): empty query, default argument, admin, refusals
--
select is((select count(*)::int from public.search_referees('5105e000-0000-0000-0000-000000000001', '')), 4,
  'empty query returns the favourites only');
select is((select count(*)::int from public.search_referees('5105e000-0000-0000-0000-000000000001')), 4,
  'the query defaults to empty');
select is((select count(*)::int from public.search_referees('5105e000-0000-0000-0000-000000000001') where is_favourite), 4,
  'every row of the empty query is a favourite');
select is((select count(*)::int from public.search_referees('5105e000-0000-0000-0000-000000000001', 'Kow')), 5,
  'name prefix Kow: four favourites and the non-favourite Kowalska Maja');
select ok((select bool_and(is_favourite) from (
    select * from public.search_referees('5105e000-0000-0000-0000-000000000001', 'Kow') limit 4) s),
  'favourites come first');
select is((select display_name from public.search_referees('5105e000-0000-0000-0000-000000000001', 'Kow') offset 4 limit 1),
  'Kowalska Maja', 'the non-favourite match comes after the favourites');
select ok(exists (select 1 from public.search_referees('5105e000-0000-0000-0000-000000000001', 'kow')
    where display_name = 'Kowalska Maja'), 'the name prefix is case-insensitive');
select ok(not exists (select 1 from public.search_referees('5105e000-0000-0000-0000-000000000001', 'Kowal')
    where display_name = 'Zofia Kowal'), 'a name match is a prefix, not a substring');
select is((select count(*)::int from public.search_referees('5105e000-0000-0000-0000-000000000001', 'Ko')), 4,
  'a query under 3 characters matches no name (favourites only)');
select is((select count(*)::int from public.search_referees('5105e000-0000-0000-0000-000000000001', 'Ka%')), 4,
  'a percent sign in the query is literal (no match)');
select ok(exists (select 1 from public.search_referees('5105e000-0000-0000-0000-000000000001', 'Ka_')
    where display_name = 'Ka_ro Zed'), 'an underscore in the query matches itself');
select ok(not exists (select 1 from public.search_referees('5105e000-0000-0000-0000-000000000001', 'Ka_')
    where display_name = 'Kaxro Zed'), 'an underscore in the query is not a wildcard');
select ok(exists (select 1 from public.search_referees('5105e000-0000-0000-0000-000000000001', 'ZOFIA.KOWAL@fav.test.io')
    where display_name = 'Zofia Kowal' and not is_favourite), 'an exact e-mail match finds the referee (case-insensitive)');
select ok(not exists (select 1 from public.search_referees('5105e000-0000-0000-0000-000000000001', 'zofia.kowal@fav')
    where display_name = 'Zofia Kowal'), 'a partial e-mail matches nothing');
select ok(not exists (select 1 from public.search_referees('5105e000-0000-0000-0000-000000000001', 'ewa@fav.test.io')
    where display_name = 'Kowalczyk Ewa'), 'an e-mail of a user without the referee role matches nothing');
select is((select count(*)::int from public.search_referees('5105e000-0000-0000-0000-000000000001', 'zofia.kowal@fav.test.io')
    where not is_favourite), 1, 'the exact e-mail adds one non-favourite row');
select ok(not exists (select 1 from public.search_referees('5105e000-0000-0000-0000-000000000001', 'zofia.kowal@fav.test.io') r
    where row_to_json(r)::text like '%@%'), 'no e-mail in the result row');
select is((select is_favourite from public.search_referees('5105e000-0000-0000-0000-000000000002', 'Zofia')
    where display_name = 'Zofia Kowal'), true,
  'a favourite of the other league is a favourite there');
select is((select is_favourite from public.search_referees('5105e000-0000-0000-0000-000000000001', 'Zofia')
    where display_name = 'Zofia Kowal'), false,
  'favourites are per league: Zofia is not a favourite of L');
select is((select count(*)::int from public.search_referees('5105e000-0000-0000-0000-000000000001', 'Bulk')), 20,
  'at most 20 rows');
select pg_temp.as_user('aaaaaaaa-0105-0000-0000-000000000002');
select is((select count(*)::int from public.search_referees('5105e000-0000-0000-0000-000000000001', '')), 4,
  'admin can search');
select pg_temp.as_user('aaaaaaaa-0105-0000-0000-000000000003');
select throws_ok($$ select * from public.search_referees('5105e000-0000-0000-0000-000000000001', '') $$, '42501',
  'not_league_admin', 'viewer cannot search');
select pg_temp.as_user('aaaaaaaa-0105-0000-0000-000000000004');
select throws_ok($$ select * from public.search_referees('5105e000-0000-0000-0000-000000000001', 'Kow') $$, '42501',
  'not_league_admin', 'stranger cannot search');
select pg_temp.as_anon();
select throws_ok($$ select * from public.search_referees('5105e000-0000-0000-0000-000000000001', 'Kow') $$, '42501', null,
  'anon cannot search');

--
-- 5. the referee role: dropped (hidden, refused as a new favourite) and restored (back)
--
select pg_temp.as_postgres();
delete from public.user_capabilities where user_id = 'aaaaaaaa-0105-0000-0000-00000000000b';
select pg_temp.as_user('aaaaaaaa-0105-0000-0000-000000000001');
select is((select count(*)::int from public.league_favourite_referees where referee_user_id = 'aaaaaaaa-0105-0000-0000-00000000000b'), 1,
  'the favourite row of a user who dropped the role stays');
select is((select count(*)::int from public.search_referees('5105e000-0000-0000-0000-000000000001', '')), 3,
  'a favourite who dropped the role is not returned');
select ok(not exists (select 1 from public.search_referees('5105e000-0000-0000-0000-000000000001', 'Dropped')
    where display_name = 'Dropped Ref'),
  'a dropped-role favourite is not found by name either');
select throws_ok($$
  insert into public.league_favourite_referees (league_id, referee_user_id, added_by)
  values ('5105e000-0000-0000-0000-000000000002', 'aaaaaaaa-0105-0000-0000-00000000000b', 'aaaaaaaa-0105-0000-0000-000000000001')
$$, 'P0001', 'not_a_referee', 'a user who dropped the role cannot be added as a favourite');
select pg_temp.as_postgres();
insert into public.user_capabilities (user_id, capability) values ('aaaaaaaa-0105-0000-0000-00000000000b', 'referee');
select pg_temp.as_user('aaaaaaaa-0105-0000-0000-000000000001');
select is((select count(*)::int from public.search_referees('5105e000-0000-0000-0000-000000000001', '')), 4,
  'the favourite reappears when the role comes back');

--
-- 6. a league admin without the referee role is refused as a favourite of another league
--
select throws_ok($$
  insert into public.league_favourite_referees (league_id, referee_user_id, added_by)
  values ('5105e000-0000-0000-0000-000000000002', 'aaaaaaaa-0105-0000-0000-000000000002', 'aaaaaaaa-0105-0000-0000-000000000001')
$$, 'P0001', 'not_a_referee', 'the trigger refuses a user without the referee role in any league');

select * from finish();
rollback;
