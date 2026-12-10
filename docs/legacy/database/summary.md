# Podsumowanie Planowania Bazy Danych (MVP v0.0.1)

Finalny plan bazy danych dla MVP jest wynikiem pragmatycznych decyzji, stawiających na prostotę, bezpieczeństwo i szybkość wdrożenia. Świadomie zrezygnowano z bardziej złożonych wzorców na rzecz solidnego fundamentu, który będzie można rozwijać w przyszłości.

## Główne wymagania dotyczące schematu bazy danych

Schemat opiera się na płaskiej, zdenormalizowanej strukturze, idealnej dla MVP. Centralnym punktem jest encja `leagues`, która bezpośrednio agreguje drużyny i mecze w ramach jednego sezonu, co znacząco upraszcza logikę zapytań i aplikacji.

## Kluczowe encje i ich relacje

- **`profiles`**: Przechowuje publiczne dane użytkownika, powiązane relacją 1-do-1 z `auth.users`.
- **`leagues`**: Główna encja, definiująca ligę i sezon. Powiązana z `profiles` (`user_id`).
- **`teams`**: Drużyny przypisane do ligi. Powiązane z `leagues` (`league_id`).
- **`matches`**: Mecze w ramach ligi. Powiązane z `leagues` (`league_id`) oraz dwukrotnie z `teams` (`home_team_id`, `away_team_id`).

## Ważne kwestie dotyczące bezpieczeństwa i skalowalności

- **Bezpieczeństwo**: Dostęp do danych będzie rygorystycznie kontrolowany przez Row Level Security (RLS) na wszystkich kluczowych tabelach, filtrując dane na podstawie `user_id` właściciela ligi. Integralność danych w przypadku usunięcia konta użytkownika jest zapewniona przez trigger, który przypisuje jego ligi do systemowego użytkownika-archiwum, co zapobiega utracie danych.
- **Skalowalność**: Architektura jest przygotowana na przyszły wzrost. Obliczanie tabeli ligowej za pomocą `VIEW` jest wystarczające na start, ale w przyszłości, w razie problemów z wydajnością, może zostać zoptymalizowane do `MATERIALIZED VIEW`. Płaska struktura lig może zostać w przyszłości zmigrowana do bardziej złożonego modelu z oddzielną tabelą `seasons`, gdy wymagania biznesowe będą tego uzasadniać.

---

## Dodatkowe Uwagi

### Decyzje Projektowe

**Płaska struktura danych:**

- Tabela `leagues` zawiera kolumnę `season_name` zamiast osobnej tabeli `seasons`
- Upraszcza to zapytania i logikę aplikacji w fazie MVP
- Możliwa migracja do bardziej złożonego modelu w przyszłości

**Użycie natywnych ENUM:**

- Typ `match_status` jako PostgreSQL ENUM
- Zapewnia lepszą wydajność niż tabele słownikowe
- Wystarczające dla MVP z ograniczoną liczbą statusów

**Uproszczone kolumny audytowe:**

- Pełne kolumny `created_by` i `updated_by` tylko w `profiles` i `leagues`
- Pozostałe tabele mają tylko `created_at` i `updated_at`
- Zmniejsza złożoność i liczbę joinów

**Ochrona przed utratą danych:**

- Trigger `handle_profile_deletion` zabezpiecza ligi przed usunięciem
- Przypisanie do `archive_user` zamiast CASCADE DELETE
- Zachowanie historycznych danych lig

**Anonimizacja zamiast usuwania:**

- Funkcja `anonymize_team` zamiast DELETE
- Zachowuje integralność danych historycznych
- Umożliwia zachowanie wyników meczów

### Punktacja Siatkówki

Widok `league_standings` implementuje standardowy system punktacji siatkówki:

- **3 punkty:** wygrana 3:0 lub 3:1
- **2 punkty:** wygrana 3:2
- **1 punkt:** przegrana 2:3
- **0 punktów:** przegrana 0:3 lub 1:3

Sortowanie tabeli:

1. Punkty (malejąco)
2. Bilans setów (malejąco)
3. Bilans małych punktów (malejąco)

### Skalowalność

**Indeksy wydajnościowe:**

- Wszystkie klucze obce są indeksowane
- Dodatkowe indeksy na często używanych kolumnach (status, data meczu, kolejka)
- Indeks unikalny na (league_id, name) dla teams zapobiega duplikatom

**Przygotowanie na przyszłość:**

- Widok `league_standings` może zostać zamieniony na `MATERIALIZED VIEW` w razie potrzeby
- Struktura umożliwia łatwe dodanie tabel słownikowych w przyszłości
- RLS zapewnia bezpieczeństwo i izolację danych między użytkownikami

### Bezpieczeństwo

**Row Level Security:**

- Wszystkie tabele chronione RLS
- Dostęp tylko do własnych danych (filtracja przez `user_id` właściciela ligi)
- Kaskadowe sprawdzanie uprawnień dla zagnieżdżonych encji

**Constraints:**

- CHECK constraints zapewniają spójność danych (różne drużyny w meczu, prawidłowe wyniki)
- UNIQUE constraints zapobiegają duplikatom
- NOT NULL zapewnia integralność kluczowych pól
