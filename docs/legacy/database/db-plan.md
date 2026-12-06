# Database Schema Plan

## 1. Tables

### profiles

- **id** UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE
- **full_name** TEXT
- **avatar_url** TEXT
- **created_at** TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
- **updated_at** TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
- **created_by** UUID NOT NULL REFERENCES auth.users(id)
- **updated_by** UUID NOT NULL REFERENCES auth.users(id)

### leagues

- **id** UUID PRIMARY KEY DEFAULT uuid_generate_v4()
- **name** TEXT NOT NULL
- **season_name** TEXT NOT NULL
- **user_id** UUID NOT NULL REFERENCES profiles(id)
- **created_at** TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
- **updated_at** TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
- **created_by** UUID NOT NULL REFERENCES auth.users(id)
- **updated_by** UUID NOT NULL REFERENCES auth.users(id)

### teams

- **id** UUID PRIMARY KEY DEFAULT uuid_generate_v4()
- **league_id** UUID NOT NULL REFERENCES leagues(id) ON DELETE CASCADE
- **name** TEXT NOT NULL
- **logo_url** TEXT
- **created_at** TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
- **updated_at** TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()

### match_status (ENUM)

```sql
CREATE TYPE match_status AS ENUM ('SCHEDULED', 'FINISHED');
```

### matches

- **id** UUID PRIMARY KEY DEFAULT uuid_generate_v4()
- **league_id** UUID NOT NULL REFERENCES leagues(id) ON DELETE CASCADE
- **home_team_id** UUID NOT NULL REFERENCES teams(id)
- **away_team_id** UUID NOT NULL REFERENCES teams(id)
- **scheduled_at** TIMESTAMP WITH TIME ZONE NOT NULL
- **status** match_status NOT NULL DEFAULT 'SCHEDULED'
- **home_score** SMALLINT
- **away_score** SMALLINT
  -- Wymuszam różne drużyny w meczu
  ALTER TABLE matches ADD CONSTRAINT matches_teams_different CHECK (home_team_id <> away_team_id);

## 2. Relations

- **profiles ↔ auth.users**: 1:1 (`profiles.id` = `auth.users.id`)
- **profiles → leagues**: 1:N (`leagues.user_id` → `profiles.id`)
- **leagues → teams**: 1:N (`teams.league_id` → `leagues.id`)
- **teams → matches** (home/away): 1:N (`matches.home_team_id` & `matches.away_team_id` → `teams.id`)
- **leagues → matches**: 1:N (`matches.league_id` → `leagues.id`)

## 3. Indexes

- **leagues**: INDEX on (`user_id`)
- **teams**: INDEX on (`league_id`)
- **matches**:
  - INDEX on (`league_id`)
  - INDEX on (`home_team_id`)
  - INDEX on (`away_team_id`)
  - INDEX on (`scheduled_at`)
  - INDEX on (`status`)

## 4. PostgreSQL Security Policies (RLS)

Enable RLS on `leagues`, `teams`, and `matches`:

### Leagues

```sql
ALTER TABLE leagues ENABLE ROW LEVEL SECURITY;
CREATE POLICY league_select ON leagues FOR SELECT USING (auth.uid() = user_id OR user_id = 'archive_user');
CREATE POLICY league_insert ON leagues FOR INSERT WITH CHECK (auth.uid() = created_by);
CREATE POLICY league_update ON leagues FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);
```

### Teams

```sql
ALTER TABLE teams ENABLE ROW LEVEL SECURITY;
CREATE POLICY team_access ON teams FOR ALL USING (
  EXISTS (
    SELECT 1 FROM leagues
    WHERE leagues.id = teams.league_id
      AND (leagues.user_id = auth.uid() OR leagues.user_id = 'archive_user')
  )
);
-- Dodaję WITH CHECK do polityki RLS dla operacji INSERT/UPDATE
ALTER POLICY team_access ON teams WITH CHECK USING (
  EXISTS (
    SELECT 1 FROM leagues
    WHERE leagues.id = teams.league_id
      AND (leagues.user_id = auth.uid() OR leagues.user_id = 'archive_user')
  )
);
```

### Matches

```sql
ALTER TABLE matches ENABLE ROW LEVEL SECURITY;
CREATE POLICY match_access ON matches FOR ALL USING (
  EXISTS (
    SELECT 1 FROM leagues
    WHERE leagues.id = matches.league_id
      AND (leagues.user_id = auth.uid() OR leagues.user_id = 'archive_user')
  )
);
-- Dodaję WITH CHECK do polityki RLS dla operacji INSERT/UPDATE
ALTER POLICY match_access ON matches WITH CHECK USING (
  EXISTS (
    SELECT 1 FROM leagues
    WHERE leagues.id = matches.league_id
      AND (leagues.user_id = auth.uid() OR leagues.user_id = 'archive_user')
  )
);
```

## 5. Additional Objects

### View: league_standings

Aggregates match results per team:

```sql
CREATE VIEW league_standings AS
SELECT
  t.league_id,
  t.id AS team_id,
  COUNT(m.id) FILTER (WHERE m.status = 'FINISHED') AS matches_played,
  SUM(CASE WHEN m.home_team_id = t.id AND m.home_score > m.away_score THEN 1
           WHEN m.away_team_id = t.id AND m.away_score > m.home_score THEN 1
           ELSE 0 END) AS wins,
  SUM(CASE WHEN m.status = 'FINISHED'
           AND ((m.home_team_id = t.id AND m.home_score < m.away_score)
             OR (m.away_team_id = t.id AND m.away_score < m.home_score)) THEN 1
           ELSE 0 END) AS losses,
  SUM(CASE WHEN m.home_team_id = t.id THEN
             CASE m.home_score
               WHEN 3 THEN CASE WHEN m.away_score IN (0,1) THEN 3 WHEN m.away_score = 2 THEN 2 END
               WHEN 2 THEN CASE WHEN m.away_score = 3 THEN 1 END
             END
           WHEN m.away_team_id = t.id THEN
             CASE m.away_score
               WHEN 3 THEN CASE WHEN m.home_score IN (0,1) THEN 3 WHEN m.home_score = 2 THEN 2 END
               WHEN 2 THEN CASE WHEN m.home_score = 3 THEN 1 END
             END END) AS points,
  SUM(CASE WHEN m.home_team_id = t.id THEN m.home_score WHEN m.away_team_id = t.id THEN m.away_score END) AS sets_won,
  SUM(CASE WHEN m.home_team_id = t.id THEN m.away_score WHEN m.away_team_id = t.id THEN m.home_score END) AS sets_lost
FROM teams t
LEFT JOIN matches m ON m.home_team_id = t.id OR m.away_team_id = t.id
GROUP BY t.league_id, t.id;
```

### Trigger: handle_profile_deletion

On `profiles` to reassign orphaned leagues:

```sql
CREATE FUNCTION handle_profile_deletion() RETURNS TRIGGER AS $$
BEGIN
  UPDATE leagues
  SET user_id = 'archive_user'
  WHERE user_id = OLD.id;
  RETURN OLD;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trigger_handle_profile_deletion
  BEFORE DELETE ON profiles
  FOR EACH ROW EXECUTE FUNCTION handle_profile_deletion();
```

### Function: anonymize_team

Performs anonymization instead of deletion:

```sql
CREATE FUNCTION anonymize_team(team_id UUID) RETURNS VOID AS $$
BEGIN
  UPDATE teams
  SET name = 'Team_' || team_id,
      logo_url = NULL
  WHERE id = team_id;
END;
$$ LANGUAGE plpgsql;
```

## 6. Notes & Decisions

- Flat structure: `season_name` in `leagues` (no separate seasons table).
- Only `profiles` and `leagues` have audit columns (`created_by`, `updated_by`).
- RLS policies enforce data isolation per user and allow archive user access.
- `league_standings` is a read-only VIEW; materialize later if performance requires.
- ENUM `match_status` used for clarity and efficiency in status filtering.
  -- For 2:3 lose losing team acquires 1 point.
  -- System user:
  INSERT INTO auth.users (id) VALUES ('system_user');
  -- System archive user:
  INSERT INTO auth.users (id) VALUES ('archive_user');
