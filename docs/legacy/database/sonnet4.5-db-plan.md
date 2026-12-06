# Schemat Bazy Danych - GameGrid MVP

## 1. Tabele

### 1.1. profiles

Tabela przechowująca publiczne dane użytkowników, powiązana relacją 1-do-1 z `auth.users`.

| Kolumna      | Typ         | Ograniczenia           | Opis                                                   |
| ------------ | ----------- | ---------------------- | ------------------------------------------------------ |
| id           | UUID        | PRIMARY KEY            | Identyfikator użytkownika (taki sam jak auth.users.id) |
| email        | TEXT        | NOT NULL               | Email użytkownika (kopia z auth.users)                 |
| display_name | TEXT        | NULL                   | Wyświetlana nazwa użytkownika                          |
| avatar_url   | TEXT        | NULL                   | URL do awatara użytkownika                             |
| created_at   | TIMESTAMPTZ | NOT NULL DEFAULT NOW() | Data utworzenia profilu                                |
| updated_at   | TIMESTAMPTZ | NOT NULL DEFAULT NOW() | Data ostatniej aktualizacji                            |
| created_by   | UUID        | NOT NULL               | ID użytkownika tworzącego (self-reference)             |
| updated_by   | UUID        | NOT NULL               | ID użytkownika aktualizującego (self-reference)        |

**Ograniczenia:**

- `id` REFERENCES `auth.users(id)` ON DELETE CASCADE
- `created_by` REFERENCES `profiles(id)` ON DELETE SET NULL
- `updated_by` REFERENCES `profiles(id)` ON DELETE SET NULL

---

### 1.2. leagues

Główna tabela przechowująca dane lig. Każda liga należy do jednego użytkownika.

| Kolumna     | Typ         | Ograniczenia                          | Opis                                          |
| ----------- | ----------- | ------------------------------------- | --------------------------------------------- |
| id          | UUID        | PRIMARY KEY DEFAULT gen_random_uuid() | Unikalny identyfikator ligi                   |
| user_id     | UUID        | NOT NULL                              | Właściciel ligi                               |
| name        | TEXT        | NOT NULL                              | Nazwa ligi                                    |
| season_name | TEXT        | NOT NULL                              | Nazwa sezonu (np. "2024/2025", "Spring 2024") |
| created_at  | TIMESTAMPTZ | NOT NULL DEFAULT NOW()                | Data utworzenia ligi                          |
| updated_at  | TIMESTAMPTZ | NOT NULL DEFAULT NOW()                | Data ostatniej aktualizacji                   |
| created_by  | UUID        | NOT NULL                              | ID użytkownika tworzącego ligę                |
| updated_by  | UUID        | NOT NULL                              | ID użytkownika aktualizującego ligę           |

**Ograniczenia:**

- `user_id` REFERENCES `profiles(id)` ON DELETE CASCADE
- `created_by` REFERENCES `profiles(id)` ON DELETE SET NULL
- `updated_by` REFERENCES `profiles(id)` ON DELETE SET NULL
- UNIQUE constraint na (`user_id`, `name`, `season_name`) - użytkownik nie może mieć dwóch lig o tej samej nazwie i sezonie

---

### 1.3. teams

Tabela przechowująca drużyny przypisane do lig. Zapewnia pełny CRUD wymagany przez MVP.

| Kolumna    | Typ         | Ograniczenia                          | Opis                                   |
| ---------- | ----------- | ------------------------------------- | -------------------------------------- |
| id         | UUID        | PRIMARY KEY DEFAULT gen_random_uuid() | Unikalny identyfikator drużyny         |
| league_id  | UUID        | NOT NULL                              | ID ligi, do której należy drużyna      |
| name       | TEXT        | NOT NULL                              | Nazwa drużyny                          |
| logo_url   | TEXT        | NULL                                  | URL do logo drużyny (opcjonalne w MVP) |
| is_active  | BOOLEAN     | NOT NULL DEFAULT TRUE                 | Czy drużyna jest aktywna (soft delete) |
| created_at | TIMESTAMPTZ | NOT NULL DEFAULT NOW()                | Data utworzenia drużyny                |
| updated_at | TIMESTAMPTZ | NOT NULL DEFAULT NOW()                | Data ostatniej aktualizacji            |

**Ograniczenia:**

- `league_id` REFERENCES `leagues(id)` ON DELETE CASCADE
- UNIQUE constraint na (`league_id`, `name`) WHERE `is_active = TRUE` - w aktywnej lidze nie może być dwóch aktywnych drużyn o tej samej nazwie

---

### 1.4. matches

Tabela przechowująca mecze w ramach lig. Wspiera generowanie terminarza i wprowadzanie wyników.

| Kolumna      | Typ          | Ograniczenia                                     | Opis                                     |
| ------------ | ------------ | ------------------------------------------------ | ---------------------------------------- |
| id           | UUID         | PRIMARY KEY DEFAULT gen_random_uuid()            | Unikalny identyfikator meczu             |
| league_id    | UUID         | NOT NULL                                         | ID ligi, do której należy mecz           |
| home_team_id | UUID         | NOT NULL                                         | ID drużyny gospodarzy                    |
| away_team_id | UUID         | NOT NULL                                         | ID drużyny gości                         |
| match_date   | TIMESTAMPTZ  | NOT NULL                                         | Data i godzina meczu                     |
| round_number | INTEGER      | NOT NULL                                         | Numer kolejki (rundy)                    |
| status       | match_status | NOT NULL DEFAULT 'SCHEDULED'                     | Status meczu (ENUM: SCHEDULED, FINISHED) |
| home_score   | INTEGER      | NULL CHECK (home_score >= 0 AND home_score <= 3) | Wynik gospodarzy (sety: 0-3)             |
| away_score   | INTEGER      | NULL CHECK (away_score >= 0 AND away_score <= 3) | Wynik gości (sety: 0-3)                  |
| created_at   | TIMESTAMPTZ  | NOT NULL DEFAULT NOW()                           | Data utworzenia meczu                    |
| updated_at   | TIMESTAMPTZ  | NOT NULL DEFAULT NOW()                           | Data ostatniej aktualizacji              |

**Ograniczenia:**

- `league_id` REFERENCES `leagues(id)` ON DELETE CASCADE
- `home_team_id` REFERENCES `teams(id)` ON DELETE CASCADE
- `away_team_id` REFERENCES `teams(id)` ON DELETE CASCADE
- CHECK constraint: `home_team_id != away_team_id` - drużyna nie może grać sama ze sobą
- CHECK constraint: `(status = 'FINISHED') = (home_score IS NOT NULL AND away_score IS NOT NULL)` - wynik musi być podany wtedy i tylko wtedy, gdy status to FINISHED
- CHECK constraint na dozwolone wyniki: `(home_score, away_score) IN ((3,0), (3,1), (3,2), (2,3), (1,3), (0,3))`

---

## 2. Typy ENUM

### 2.1. match_status

Definiuje możliwe statusy meczu.

```sql
CREATE TYPE match_status AS ENUM ('SCHEDULED', 'FINISHED');
```

---

## 3. Relacje między Tabelami

### 3.1. profiles ↔ auth.users

- **Kardynalność:** 1-do-1
- **Relacja:** `profiles.id` → `auth.users.id`
- **ON DELETE:** CASCADE (usunięcie użytkownika z auth.users usuwa profil)

### 3.2. profiles → leagues

- **Kardynalność:** 1-do-wielu
- **Relacja:** `leagues.user_id` → `profiles.id`
- **ON DELETE:** CASCADE (usunięcie profilu usuwa wszystkie ligi użytkownika, ale trigger `handle_profile_deletion` zapobiegnie temu, przypisując ligi do archive_user)

### 3.3. profiles → profiles (audyt w profiles)

- **Kardynalność:** wiele-do-1 (self-reference dla created_by, updated_by)
- **Relacja:** `profiles.created_by` → `profiles.id`, `profiles.updated_by` → `profiles.id`
- **ON DELETE:** SET NULL

### 3.4. profiles → leagues (audyt w leagues)

- **Kardynalność:** wiele-do-1 (created_by, updated_by)
- **Relacja:** `leagues.created_by` → `profiles.id`, `leagues.updated_by` → `profiles.id`
- **ON DELETE:** SET NULL

### 3.5. leagues → teams

- **Kardynalność:** 1-do-wielu
- **Relacja:** `teams.league_id` → `leagues.id`
- **ON DELETE:** CASCADE (usunięcie ligi usuwa wszystkie jej drużyny)

### 3.6. leagues → matches

- **Kardynalność:** 1-do-wielu
- **Relacja:** `matches.league_id` → `leagues.id`
- **ON DELETE:** CASCADE (usunięcie ligi usuwa wszystkie jej mecze)

### 3.7. teams → matches (gospodarze)

- **Kardynalność:** 1-do-wielu
- **Relacja:** `matches.home_team_id` → `teams.id`
- **ON DELETE:** CASCADE (usunięcie drużyny usuwa wszystkie mecze, w których uczestniczyła)

### 3.8. teams → matches (goście)

- **Kardynalność:** 1-do-wielu
- **Relacja:** `matches.away_team_id` → `teams.id`
- **ON DELETE:** CASCADE (usunięcie drużyny usuwa wszystkie mecze, w których uczestniczyła)

---

## 4. Indeksy

### 4.1. Indeksy na Kluczach Obcych

```sql
-- profiles (id jest już PRIMARY KEY)
CREATE INDEX idx_profiles_created_by ON profiles(created_by);
CREATE INDEX idx_profiles_updated_by ON profiles(updated_by);

-- leagues
CREATE INDEX idx_leagues_user_id ON leagues(user_id);
CREATE INDEX idx_leagues_created_by ON leagues(created_by);
CREATE INDEX idx_leagues_updated_by ON leagues(updated_by);

-- teams
CREATE INDEX idx_teams_league_id ON teams(league_id);

-- matches
CREATE INDEX idx_matches_league_id ON matches(league_id);
CREATE INDEX idx_matches_home_team_id ON matches(home_team_id);
CREATE INDEX idx_matches_away_team_id ON matches(away_team_id);
```

### 4.2. Indeksy Złożone dla Częstych Zapytań

```sql
-- Szybkie wyszukiwanie aktywnych drużyn w lidze
CREATE INDEX idx_teams_league_active ON teams(league_id, is_active) WHERE is_active = TRUE;

-- Szybkie sortowanie meczów według daty w ramach ligi
CREATE INDEX idx_matches_league_date ON matches(league_id, match_date);

-- Szybkie filtrowanie meczów według statusu w ramach ligi
CREATE INDEX idx_matches_league_status ON matches(league_id, status);

-- Szybkie pobieranie meczów drużyny (zarówno jako gospodarz, jak i gość)
CREATE INDEX idx_matches_teams ON matches(league_id, home_team_id, away_team_id);
```

---

## 5. Widoki

### 5.1. league_standings

Widok obliczający aktualną tabelę ligową na podstawie wyników meczów.

**Logika obliczania punktów (zgodnie z PRD):**

- Wygrana 3:0 lub 3:1 → 3 punkty
- Wygrana 3:2 → 2 punkty
- Przegrana 2:3 → 1 punkt
- Przegrana 1:3 lub 0:3 → 0 punktów

**Sortowanie:**

1. Punkty (DESC)
2. Stosunek setów (DESC) - obliczany jako (sety_wygrane - sety_przegrane)
3. Nazwa drużyny (ASC)

```sql
CREATE VIEW league_standings AS
WITH team_stats AS (
  SELECT
    t.id AS team_id,
    t.league_id,
    t.name AS team_name,
    COUNT(m.id) AS matches_played,

    -- Obliczanie punktów
    SUM(
      CASE
        -- Jako gospodarz
        WHEN m.home_team_id = t.id AND m.status = 'FINISHED' THEN
          CASE
            WHEN m.home_score = 3 AND m.away_score <= 1 THEN 3  -- Wygrana 3:0 lub 3:1
            WHEN m.home_score = 3 AND m.away_score = 2 THEN 2   -- Wygrana 3:2
            WHEN m.home_score = 2 AND m.away_score = 3 THEN 1   -- Przegrana 2:3
            ELSE 0                                               -- Przegrana 0:3 lub 1:3
          END
        -- Jako gość
        WHEN m.away_team_id = t.id AND m.status = 'FINISHED' THEN
          CASE
            WHEN m.away_score = 3 AND m.home_score <= 1 THEN 3  -- Wygrana 3:0 lub 3:1
            WHEN m.away_score = 3 AND m.home_score = 2 THEN 2   -- Wygrana 3:2
            WHEN m.away_score = 2 AND m.home_score = 3 THEN 1   -- Przegrana 2:3
            ELSE 0                                               -- Przegrana 0:3 lub 1:3
          END
        ELSE 0
      END
    ) AS points,

    -- Sety wygrane
    SUM(
      CASE
        WHEN m.home_team_id = t.id AND m.status = 'FINISHED' THEN m.home_score
        WHEN m.away_team_id = t.id AND m.status = 'FINISHED' THEN m.away_score
        ELSE 0
      END
    ) AS sets_won,

    -- Sety przegrane
    SUM(
      CASE
        WHEN m.home_team_id = t.id AND m.status = 'FINISHED' THEN m.away_score
        WHEN m.away_team_id = t.id AND m.status = 'FINISHED' THEN m.home_score
        ELSE 0
      END
    ) AS sets_lost

  FROM teams t
  LEFT JOIN matches m ON (m.home_team_id = t.id OR m.away_team_id = t.id)
    AND m.league_id = t.league_id
  WHERE t.is_active = TRUE
  GROUP BY t.id, t.league_id, t.name
)
SELECT
  league_id,
  team_id,
  team_name,
  matches_played,
  points,
  sets_won,
  sets_lost,
  (sets_won - sets_lost) AS sets_difference,
  ROW_NUMBER() OVER (
    PARTITION BY league_id
    ORDER BY points DESC, (sets_won - sets_lost) DESC, team_name ASC
  ) AS position
FROM team_stats
ORDER BY league_id, position;
```

---

## 6. Triggery

### 6.1. Trigger: handle_new_user

Automatycznie tworzy profil dla nowo zarejestrowanego użytkownika w `auth.users`.

```sql
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO public.profiles (id, email, created_by, updated_by)
  VALUES (
    NEW.id,
    NEW.email,
    NEW.id,
    NEW.id
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();
```

### 6.2. Trigger: handle_profile_deletion

Zabezpiecza integralność danych przy usuwaniu użytkownika - przypisuje jego ligi do systemowego użytkownika `archive_user` zamiast ich kasować.

**Wymagania wstępne:**

- Musi istnieć specjalny użytkownik systemowy o ID znanym z góry (np. `00000000-0000-0000-0000-000000000000`)

```sql
-- Funkcja obsługująca usuwanie profilu
CREATE OR REPLACE FUNCTION public.handle_profile_deletion()
RETURNS TRIGGER AS $$
DECLARE
  archive_user_id UUID := '00000000-0000-0000-0000-000000000000'::UUID;
BEGIN
  -- Przypisz wszystkie ligi usuwanego użytkownika do archive_user
  UPDATE public.leagues
  SET
    user_id = archive_user_id,
    updated_by = archive_user_id,
    updated_at = NOW()
  WHERE user_id = OLD.id;

  RETURN OLD;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE TRIGGER on_profile_delete
  BEFORE DELETE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.handle_profile_deletion();
```

### 6.3. Trigger: update_updated_at_timestamp

Automatycznie aktualizuje kolumnę `updated_at` przy każdej modyfikacji rekordu.

```sql
CREATE OR REPLACE FUNCTION public.update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Zastosowanie do wszystkich odpowiednich tabel
CREATE TRIGGER update_profiles_updated_at
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

CREATE TRIGGER update_leagues_updated_at
  BEFORE UPDATE ON public.leagues
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

CREATE TRIGGER update_teams_updated_at
  BEFORE UPDATE ON public.teams
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

CREATE TRIGGER update_matches_updated_at
  BEFORE UPDATE ON public.matches
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
```

---

## 7. Row Level Security (RLS)

RLS zapewnia, że użytkownicy mają dostęp tylko do swoich danych.

### 7.1. Włączenie RLS na Tabelach

```sql
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.leagues ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.teams ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.matches ENABLE ROW LEVEL SECURITY;
```

### 7.2. Polityki dla profiles

```sql
-- Użytkownicy mogą czytać tylko swój profil
CREATE POLICY "Users can view their own profile"
  ON public.profiles FOR SELECT
  USING (auth.uid() = id);

-- Użytkownicy mogą aktualizować tylko swój profil
CREATE POLICY "Users can update their own profile"
  ON public.profiles FOR UPDATE
  USING (auth.uid() = id)
  WITH CHECK (auth.uid() = id);

-- Profil jest tworzony automatycznie przez trigger (nie przez użytkownika bezpośrednio)
-- Ale gdyby potrzebna była możliwość ręcznego tworzenia:
CREATE POLICY "Users can insert their own profile"
  ON public.profiles FOR INSERT
  WITH CHECK (auth.uid() = id);
```

### 7.3. Polityki dla leagues

```sql
-- Użytkownicy mogą czytać tylko swoje ligi
CREATE POLICY "Users can view their own leagues"
  ON public.leagues FOR SELECT
  USING (auth.uid() = user_id);

-- Użytkownicy mogą tworzyć ligi dla siebie
CREATE POLICY "Users can create their own leagues"
  ON public.leagues FOR INSERT
  WITH CHECK (auth.uid() = user_id AND auth.uid() = created_by);

-- Użytkownicy mogą aktualizować tylko swoje ligi
CREATE POLICY "Users can update their own leagues"
  ON public.leagues FOR UPDATE
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id AND auth.uid() = updated_by);

-- W MVP nie ma usuwania lig, ale dla przyszłości:
CREATE POLICY "Users can delete their own leagues"
  ON public.leagues FOR DELETE
  USING (auth.uid() = user_id);
```

### 7.4. Polityki dla teams

```sql
-- Użytkownicy mogą czytać drużyny tylko ze swoich lig
CREATE POLICY "Users can view teams from their leagues"
  ON public.teams FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.leagues
      WHERE leagues.id = teams.league_id
        AND leagues.user_id = auth.uid()
    )
  );

-- Użytkownicy mogą dodawać drużyny tylko do swoich lig
CREATE POLICY "Users can create teams in their leagues"
  ON public.teams FOR INSERT
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.leagues
      WHERE leagues.id = teams.league_id
        AND leagues.user_id = auth.uid()
    )
  );

-- Użytkownicy mogą aktualizować drużyny tylko w swoich ligach
CREATE POLICY "Users can update teams in their leagues"
  ON public.teams FOR UPDATE
  USING (
    EXISTS (
      SELECT 1 FROM public.leagues
      WHERE leagues.id = teams.league_id
        AND leagues.user_id = auth.uid()
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.leagues
      WHERE leagues.id = teams.league_id
        AND leagues.user_id = auth.uid()
    )
  );

-- Użytkownicy mogą usuwać drużyny tylko w swoich ligach
CREATE POLICY "Users can delete teams from their leagues"
  ON public.teams FOR DELETE
  USING (
    EXISTS (
      SELECT 1 FROM public.leagues
      WHERE leagues.id = teams.league_id
        AND leagues.user_id = auth.uid()
    )
  );
```

### 7.5. Polityki dla matches

```sql
-- Użytkownicy mogą czytać mecze tylko ze swoich lig
CREATE POLICY "Users can view matches from their leagues"
  ON public.matches FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.leagues
      WHERE leagues.id = matches.league_id
        AND leagues.user_id = auth.uid()
    )
  );

-- Użytkownicy mogą tworzyć mecze tylko w swoich ligach
CREATE POLICY "Users can create matches in their leagues"
  ON public.matches FOR INSERT
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.leagues
      WHERE leagues.id = matches.league_id
        AND leagues.user_id = auth.uid()
    )
  );

-- Użytkownicy mogą aktualizować mecze tylko w swoich ligach
CREATE POLICY "Users can update matches in their leagues"
  ON public.matches FOR UPDATE
  USING (
    EXISTS (
      SELECT 1 FROM public.leagues
      WHERE leagues.id = matches.league_id
        AND leagues.user_id = auth.uid()
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.leagues
      WHERE leagues.id = matches.league_id
        AND leagues.user_id = auth.uid()
    )
  );

-- W MVP nie ma usuwania meczów, ale dla przyszłości:
CREATE POLICY "Users can delete matches from their leagues"
  ON public.matches FOR DELETE
  USING (
    EXISTS (
      SELECT 1 FROM public.leagues
      WHERE leagues.id = matches.league_id
        AND leagues.user_id = auth.uid()
    )
  );
```

---

## 8. Funkcje Pomocnicze

### 8.1. Funkcja: anonymize_team

Funkcja do "anonimizacji" drużyny (soft delete) zamiast fizycznego usuwania.

```sql
CREATE OR REPLACE FUNCTION public.anonymize_team(team_uuid UUID)
RETURNS VOID AS $$
BEGIN
  UPDATE public.teams
  SET
    name = 'Deleted Team ' || id::TEXT,
    logo_url = NULL,
    is_active = FALSE,
    updated_at = NOW()
  WHERE id = team_uuid;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
```

### 8.2. Funkcja: validate_match_result

Funkcja walidująca poprawność wyniku meczu przed zapisem.

```sql
CREATE OR REPLACE FUNCTION public.validate_match_result(
  p_home_score INTEGER,
  p_away_score INTEGER
)
RETURNS BOOLEAN AS $$
BEGIN
  -- Sprawdź czy wynik jest jednym z dozwolonych
  RETURN (p_home_score, p_away_score) IN (
    (3, 0), (3, 1), (3, 2),
    (2, 3), (1, 3), (0, 3)
  );
END;
$$ LANGUAGE plpgsql IMMUTABLE;
```

---

## 9. Inicjalizacja Danych Systemowych

### 9.1. Użytkownik Archiwum

Wymagany dla prawidłowego działania triggera `handle_profile_deletion`.

```sql
-- Tworzenie specjalnego użytkownika systemowego (wykonać ręcznie w Supabase Dashboard)
-- Ten użytkownik musi zostać najpierw utworzony w auth.users przez Supabase Auth
-- Następnie należy zaktualizować jego profil:

INSERT INTO public.profiles (id, email, display_name, created_by, updated_by)
VALUES (
  '00000000-0000-0000-0000-000000000000'::UUID,
  'archive@system.local',
  'Archived User',
  '00000000-0000-0000-0000-000000000000'::UUID,
  '00000000-0000-0000-0000-000000000000'::UUID
)
ON CONFLICT (id) DO NOTHING;
```

---

## 10. Uwagi i Decyzje Projektowe

### 10.1. Strategia Audytu

Uproszczony mechanizm audytowy został zastosowany zgodnie z wytycznymi z sesji planowania:

- Pełne kolumny audytowe (`created_by`, `updated_by`, `created_at`, `updated_at`) są obecne w tabelach `profiles` i `leagues`
- Tabele `teams` i `matches` mają tylko kolumny timestamp (`created_at`, `updated_at`), bez `created_by`/`updated_by`
- To uproszczenie jest uzasadnione dla MVP i może być rozszerzone w przyszłości

### 10.2. Soft Delete vs Hard Delete

- **Drużyny (`teams`)**: Stosowany jest soft delete przez kolumnę `is_active`. Pozwala to zachować historię i integralność danych meczów
- **Ligi, Mecze**: Hard delete (CASCADE), ale w MVP nie ma funkcji usuwania tych encji
- **Profile**: Trigger `handle_profile_deletion` zapobiega utracie danych lig przez przypisanie ich do archive_user

### 10.3. Normalizacja vs Denormalizacja

Schemat jest znormalizowany do 3NF z następującymi świadomymi odstępstwami:

- `email` w tabeli `profiles` jest duplikacją z `auth.users.email` - ułatwia to zapytania i wyświetlanie bez joinowania z auth schema
- `season_name` jest bezpośrednio w tabeli `leagues` zamiast oddzielnej tabeli `seasons` - płaska struktura dla MVP, zgodna z decyzjami z sesji planowania

### 10.4. Wydajność

- **Indeksy**: Utworzone na wszystkich kluczach obcych oraz często używanych kombinacjach kolumn
- **Widok `league_standings`**: Zwykły VIEW (nie MATERIALIZED) jest wystarczający dla MVP. W przypadku problemów z wydajnością można przejść na MATERIALIZED VIEW
- **Ograniczenia CHECK**: Zastosowane walidacje na poziomie bazy danych zapewniają integralność danych bez dodatkowego kosztu w warstwie aplikacyjnej

### 10.5. Bezpieczeństwo

- **RLS**: Wszystkie tabele są chronione przez Row Level Security
- **SECURITY DEFINER**: Funkcje triggerowe używają SECURITY DEFINER, aby działały z uprawnieniami właściciela funkcji
- **Walidacja**: Ograniczenia CHECK zapewniają, że tylko poprawne wyniki meczów mogą zostać zapisane

### 10.6. Skalowalność

Projekt jest przygotowany na przyszły wzrost:

- Struktura pozwala na łatwą migrację do bardziej złożonego modelu (np. dodanie tabeli `seasons`)
- Soft delete w `teams` umożliwia przyszłe funkcje archiwizacji
- Indeksy są zaprojektowane z myślą o typowych wzorcach zapytań w większych zbiorach danych
- VIEW można łatwo przekształcić w MATERIALIZED VIEW gdy zajdzie taka potrzeba

### 10.7. Zgodność z PRD

Schemat w pełni wspiera wszystkie wymagania funkcjonalne z PRD:

- ✅ Autentykacja (integracja z Supabase Auth)
- ✅ Zarządzanie ligami (tworzenie, lista)
- ✅ Pełny CRUD dla drużyn
- ✅ Generator terminarza (struktura `matches` z `round_number`, `match_date`)
- ✅ Wprowadzanie wyników (status ENUM, walidacja wyników)
- ✅ Tabela ligowa (widok `league_standings` z automatycznym obliczaniem)

### 10.8. Kryteria Techniczne

Schemat spełnia wymagania techniczne określone w PRD:

- ✅ Algorytm round-robin może być zaimplementowany w warstwie aplikacji i zapisywany w tabeli `matches`
- ✅ Struktura danych umożliwia łatwe testowanie jednostkowe kalkulatora tabeli
- ✅ RLS zapewnia bezpieczeństwo na poziomie bazy danych
- ✅ Indeksy gwarantują wydajność dla wymaganych operacji

---

**Wersja:** 1.0  
**Data:** 2025-10-08  
**Status:** Gotowy do implementacji  
**Autor:** Claude Sonnet 4.5
