-- Add set_scores column to matches table for detailed set-by-set scoring
-- This feature is optional and backward compatible - existing matches remain valid without set details
-- Structure: { "sets": [{"home": 25, "away": 23}, ...] }

-- Add the set_scores column as nullable JSONB
alter table public.matches
add column set_scores jsonb default null;

-- Add comment documenting the JSON structure
comment on column public.matches.set_scores is 'Optional detailed set-by-set scores in format: {"sets": [{"home": <0-99>, "away": <0-99>}, ...]}. Each set must have 0-99 points. Entire object is optional for backward compatibility.';

-- Create trigger function to validate set_scores
-- Validates: structure, consistency with final scores, volleyball rules, and set winning rules
create or replace function public.validate_set_scores()
returns trigger as $$
declare
  v_set jsonb;
  v_home_sets_won integer;
  v_away_sets_won integer;
  v_total_sets integer;
  v_set_index integer := 0;
  v_is_fifth_set boolean;
  v_win_threshold integer;
begin
  -- If set_scores is null, validation passes
  if new.set_scores is null then
    return new;
  end if;

  -- Validate structure: must be object with 'sets' array
  if jsonb_typeof(new.set_scores) != 'object' then
    raise exception 'set_scores must be a JSON object';
  end if;

  if not (new.set_scores ? 'sets') then
    raise exception 'set_scores must contain "sets" property';
  end if;

  if jsonb_typeof(new.set_scores -> 'sets') != 'array' then
    raise exception 'set_scores.sets must be an array';
  end if;

  -- Validate each set has home/away properties with 0-99 scores
  for v_set in select jsonb_array_elements(new.set_scores -> 'sets')
  loop
    if jsonb_typeof(v_set) != 'object' then
      raise exception 'each set in set_scores.sets must be an object';
    end if;

    if not (v_set ? 'home' and v_set ? 'away') then
      raise exception 'each set must have "home" and "away" properties';
    end if;

    if (v_set ->> 'home')::integer < 0 or (v_set ->> 'home')::integer > 99 then
      raise exception 'home set score must be between 0 and 99';
    end if;

    if (v_set ->> 'away')::integer < 0 or (v_set ->> 'away')::integer > 99 then
      raise exception 'away set score must be between 0 and 99';
    end if;
  end loop;

  -- Calculate total sets and sets won by each team
  v_total_sets := jsonb_array_length(new.set_scores -> 'sets');
  v_home_sets_won := (
    select count(*)
    from jsonb_array_elements(new.set_scores -> 'sets') as s
    where (s ->> 'home')::integer > (s ->> 'away')::integer
  );
  v_away_sets_won := v_total_sets - v_home_sets_won;

  -- Validate total sets (3-5)
  if v_total_sets < 3 or v_total_sets > 5 then
    raise exception 'total sets must be between 3 and 5';
  end if;

  -- Validate volleyball rules: winner must have 3 sets, loser 0-2
  if not ((v_home_sets_won = 3 and v_away_sets_won between 0 and 2) or
          (v_away_sets_won = 3 and v_home_sets_won between 0 and 2)) then
    raise exception 'winner must have 3 sets and loser must have 0-2 sets';
  end if;

  -- Validate consistency with final scores if present
  if new.home_score is not null and new.away_score is not null then
    if new.home_score != v_home_sets_won or new.away_score != v_away_sets_won then
      raise exception 'set_scores must match final home_score (%) and away_score (%)', v_home_sets_won, v_away_sets_won;
    end if;
  end if;

  -- Validate set winning rules: win_threshold+ points with 2+ difference, handling 5th set
  for v_set in select jsonb_array_elements(new.set_scores -> 'sets')
  loop
    v_set_index := v_set_index + 1;
    v_is_fifth_set := (v_set_index = 5 and v_total_sets = 5);
    v_win_threshold := case when v_is_fifth_set then 15 else 25 end;

    declare
      v_home integer := (v_set ->> 'home')::integer;
      v_away integer := (v_set ->> 'away')::integer;
      v_winner_score integer;
      v_loser_score integer;
    begin
      if v_home = v_away then
        raise exception 'set scores cannot be equal for set %', v_set_index;
      end if;

      if v_home > v_away then
        v_winner_score := v_home;
        v_loser_score := v_away;
      else
        v_winner_score := v_away;
        v_loser_score := v_home;
      end if;

      if v_winner_score < v_win_threshold then
        raise exception 'set winner must score at least % points in set %', v_win_threshold, v_set_index;
      end if;

      if v_winner_score >= v_win_threshold and (v_winner_score - v_loser_score) < 2 then
        raise exception 'set must be won by at least 2 points in set %', v_set_index;
      end if;

      if v_winner_score > v_win_threshold and (v_winner_score - v_loser_score) <> 2 then
        raise exception 'deuce sets must be won by exactly 2 points in set %', v_set_index;
      end if;
    end;
  end loop;

  return new;
end;
$$ language plpgsql;

-- Create trigger on insert and update
drop trigger if exists validate_set_scores_trigger on public.matches;
create trigger validate_set_scores_trigger
before insert or update on public.matches
for each row
execute function public.validate_set_scores();
