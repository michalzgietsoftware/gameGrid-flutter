-- migration: 20251010190000_add_audit_trigger.sql
-- purpose: create a trigger to automatically manage audit columns (created_by, updated_by).
-- affected_tables: profiles, leagues
-- special_considerations: this ensures audit fields are reliably populated by the database.

--
-- function: handle_audit_fields
--
-- this function is designed to be used by a trigger. it sets the `created_by`
-- and `updated_by` fields on new rows, and updates the `updated_by` field
-- on existing rows. it uses the id of the currently authenticated user.
create function public.handle_audit_fields()
returns trigger
language plpgsql
security definer set search_path = public
as $$
begin
  if tg_op = 'INSERT' then
    new.created_by := auth.uid();
    new.updated_by := auth.uid();
  elsif tg_op = 'UPDATE' then
    new.updated_by := auth.uid();
  end if;
  return new;
end;
$$;

comment on function public.handle_audit_fields() is 'automatically sets created_by and updated_by audit fields.';

--
-- trigger: trigger_set_audit_fields on profiles
--
-- this trigger calls the handle_audit_fields function before any insert or update
-- on the profiles table to ensure audit fields are correctly set.
create trigger trigger_set_audit_fields
before insert or update on public.profiles
for each row execute function public.handle_audit_fields();

comment on trigger trigger_set_audit_fields on public.profiles is 'ensures audit fields are set on profiles table changes.';

--
-- trigger: trigger_set_audit_fields on leagues
--
-- this trigger calls the handle_audit_fields function before any insert or update
-- on the leagues table to ensure audit fields are correctly set.
create trigger trigger_set_audit_fields
before insert or update on public.leagues
for each row execute function public.handle_audit_fields();

comment on trigger trigger_set_audit_fields on public.leagues is 'ensures audit fields are set on leagues table changes.';
