-- Create a stored procedure for atomic schedule generation
-- This ensures that delete and insert operations happen as a single transaction
-- If any part fails, the entire operation is rolled back

create or replace function generate_league_schedule(
  p_league_id uuid,
  p_matches jsonb
)
returns table(success boolean, matches_created integer, error_message text) as $$
declare
  v_deleted_count integer;
  v_inserted_count integer;
begin
  begin
    -- Step 1: Delete all existing SCHEDULED matches for the league
    delete from public.matches
    where league_id = p_league_id
      and status = 'SCHEDULED';

    get diagnostics v_deleted_count = row_count;

    -- Step 2: Insert new matches from the jsonb array
    insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at, status)
    select
      (m->>'league_id')::uuid,
      (m->>'home_team_id')::uuid,
      (m->>'away_team_id')::uuid,
      (m->>'scheduled_at')::timestamp with time zone,
      'SCHEDULED'::public.match_status
    from jsonb_array_elements(p_matches) as m;

    get diagnostics v_inserted_count = row_count;

    -- Return success
    return query select true, v_inserted_count, null::text;
  exception when others then
    -- If any error occurs, the transaction is automatically rolled back
    -- Return the error details
    return query select false, 0::integer, sqlerrm;
  end;
end;
$$ language plpgsql security definer;

-- Grant execute permissions to authenticated users
grant execute on function generate_league_schedule(uuid, jsonb) to authenticated;
