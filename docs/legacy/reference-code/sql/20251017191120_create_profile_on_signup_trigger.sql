-- migration: 20251017191120_create_profile_on_signup_trigger.sql
-- purpose: automatically create a profile when a new user is added to auth.users
-- affected_tables: profiles (insert trigger on auth.users)
-- special_considerations: ensures atomicity of user and profile creation, prevents orphaned auth records
-- related_issue: critical - profile creation failure leaves orphaned auth records

-- create the trigger function that inserts a new profile
-- this function will be executed after a new user is inserted into auth.users
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  username text;
begin
  -- extract username from email (everything before @)
  -- fallback to 'user' if email is null or malformed
  username := coalesce(split_part(new.email, '@', 1), 'user');

  -- insert new profile with user id, name derived from email, and audit fields
  insert into public.profiles (id, full_name, created_by, updated_by)
  values (
    new.id,
    username,
    new.id,
    new.id
  );

  -- return new record (required for trigger)
  return new;
exception
  when others then
    -- log the error (will appear in postgres logs)
    raise warning 'failed to create profile for user %: %', new.id, sqlerrm;
    -- re-raise the exception to prevent user creation if profile creation fails
    -- this ensures atomicity: either both user and profile are created, or neither
    raise;
end;
$$;

comment on function public.handle_new_user() is 'automatically creates a user profile when a new user signs up';

-- create the trigger that executes the function after insert on auth.users
create trigger on_auth_user_created
  after insert on auth.users
  for each row
  execute function public.handle_new_user();
