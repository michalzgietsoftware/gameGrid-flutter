# League Admin (GameGrid) - MVP Product Requirements Document

## 1. Executive Summary

### 1.1 Główny Problem

Zarządzanie ligami siatkówki dla organizatorów rozgrywek amatorskich i półprofesjonalnych wymaga narzędzia, które umożliwia prowadzenie pełnego cyklu ligi: od rejestracji drużyn, przez generowanie terminarza, wprowadzanie wyników, do automatycznego obliczania tabeli z pełnym audytem zmian.

### 1.2 Grupa Docelowa

Organizatorzy lig siatkówki w Polsce (na początek - w przyszłości inne sporty).

### 1.3 Cel MVP

Umożliwienie organizatorowi samodzielnego zarządzania sezonem ligowym od początku do końca w czasie poniżej 5 minut na setup, z automatycznym obliczaniem tabeli według zasad FIVB i pełnym dzennikiem zmian.

---

## 2. Decyzje Projektowe

### 2.1 Model Multi-tenant

Każda liga jest prywatna w MVP. Każdy organizator zarządza wyłącznie własnymi ligami. Transfer własności i współedytorzy w post-MVP.

### 2.2 Uwierzytelnianie

Supabase Auth z rejestracją email/hasło, weryfikacją email i resetem hasła. OAuth (Google, Facebook) w post-MVP.

### 2.3 Model Domenowy - Liga i Sezon

**Oddzielne encje:**

- `League` - kontener organizacyjny (nazwa, slug, właściciel)
- `Season` - jednostka rozgrywkowa z maszyną stanów:
  - **szkic** → **aktywny** → **zakończony** → **zarchiwizowany**
  - Przejścia jednokierunkowe, bez cofania

### 2.4 Warunki Aktywacji Sezonu

Sezon może przejść ze stanu "szkic" do "aktywny" tylko gdy:

- ≥4 zespoły
- Pełny wygenerowany terminarz (wszystkie mecze mają datę/godzinę/miejsce)
- Brak rozegranych meczów w chwili aktywacji

### 2.5 Polityka Usuwania i Archiwizacji

- **Twarde usunięcie:** tylko w stanie "szkic"
- **Po generacji terminarza:** zespołów nie usuwa się - status `withdrawn` + anonimizacja (np. "Drużyna #3 [wycofana]")
- **Ligi/sezony:** archiwizowane zamiast usuwane (soft delete z flagą `archived_at`)

### 2.6 Format Rozgrywek

- System "każdy z każdym"
- **BEZ** oznaczenia "dom/wyjazd" w MVP (uproszczenie UI)
- Obsługa nieparzystej liczby zespołów (bye - kolejka wolna)
- Maksymalnie 2 rundy na sezon

### 2.7 Format Meczu

- **Best-of-5** z tie-breakiem (max 5 setów)
- **Statusy meczu:** tylko `scheduled` i `finished`
- W.O. (walkover) obsługiwane jako `finished` z wynikiem 0:3 i flagą `walkover=true`

### 2.8 Wyniki i Walidacje

- **Sety standardowe:** do 25 punktów (+2 przewagi)
- **Tie-break (set 5):** do 15 punktów (+2 przewagi)
- **W.O.:** zapisywane jako `finished` 0:3 z `walkover=true`
- Modal potwierdzenia wyniku przed zapisem

### 2.9 Punktacja i Tabela Ligowa

**Zasady FIVB:**

- Wygrana 3:0 lub 3:1 = 3 pkt
- Wygrana 3:2 = 2 pkt
- Przegrana 2:3 = 1 pkt
- Przegrana 0:3 lub 1:3 = 0 pkt

**Tie-breakery (kolejność):**

1. Punkty ligowe
2. Liczba zwycięstw
3. Stosunek setów (sets won / sets lost)
4. Stosunek małych punktów (points won / points lost)
5. Bezpośredni mecz (head-to-head)

**Prezentacja kolumn:** Pozycja, Drużyna, Mecze, Wygrane, Przegrane, Sety +/-, Punkty +/-, Punkty ligowe

### 2.10 Zespoły i Gracze

**Zespół:**

- Nazwa (unikalna w sezonie)
- Skrót (3 znaki, opcjonalnie)
- Logo (URL, opcjonalnie)

**Gracz:**

- Imię i nazwisko
- Numer (unikalny w zespole)

Upload plików (logo) w post-MVP - w MVP tylko URL.

### 2.11 Szybkie Dodawanie Zespołów

Wklejka wielolinijkowa w formacie:

```
Nazwa zespołu 1
Nazwa zespołu 2;SKR
Nazwa zespołu 3
```

Format: `Nazwa[;SKRÓT]` (skrót opcjonalny). Walidacja duplikatów nazw w sezonie. Import CSV w v2.0.

### 2.12 Slugi (URL-friendly identifiers)

- Generowane z nazwy (kebab-case: `[a-z0-9-]`, max 50 znaków)
- **Niezmienne** po utworzeniu (stabilność linków)
- Unikalne per właściciel (nie globalnie)
- Kolizje rozwiązywane sufiksami numerycznymi (`-2`, `-3`...)
- URL: `/leagues/{league-slug}/seasons/{season-slug}`

### 2.13 Widok Publiczny

**Wyłączony w MVP** (wszystko za logowaniem). Przygotowana flaga funkcji `public_access: boolean` w modelu Season na przyszłość. Opcjonalne udostępnianie w v2.0.

### 2.14 Dziennik Zmian (Audit Log)

**Wymagany od MVP.**

**Logowanie:**

- CRUD na: ligach, sezonach, zespołach, meczach, wynikach, ustawieniach sezonu
- Pola: `timestamp`, `user_id`, `entity_type`, `entity_id`, `action`, `old_value`, `new_value`

**UI:**

- Prosta lista z podstawowymi filtrami (zakres dat, typ akcji, encja)
- Retencja bez limitu w MVP
- Eksport audytu (CSV) w post-MVP

### 2.15 Eksport Danych

**Format:** CSV (UTF-8, separator `;`, nagłówki, daty ISO 8601)

**Co eksportujemy:**

1. **Terminarz:** data, godzina, zespół A, zespół B, miejsce, wynik
2. **Tabela ligowa:** pozycja, drużyna, mecze, wygrane, przegrane, sety +/-, punkty +/-, punkty ligowe

Eksport audytu i JSON w post-MVP.

### 2.16 Limity i Skalowanie

- **5 lig** na konto (organizator)
- **30 zespołów** na ligę (technicznie ~435 meczów przy 2 rundach)
- **Maksymalnie 2 rundy** na sezon
- **Paginacja:** domyślnie 25 elementów/strona
- **Sortowanie:** domyślne według kontekstu (tabela: punkty DESC, terminarz: data ASC)

**Rate limiting:**

- Logowanie: 5 req/min/IP
- Modyfikacje: 30 req/min/user
- Listingi: 120 req/min/user

### 2.17 Strefa Czasowa

- `Europe/Warsaw` wybierana przy tworzeniu ligi (pole w formularzu)
- Wszystkie daty przechowywane w **UTC** w bazie
- Wyświetlanie w TZ ligi (konwersja w UI)
- Umożliwia przyszłe międzynarodowe ligi bez przeróbek

### 2.18 Współbieżność

**Optimistic locking:**

- Pole `version` lub `updated_at` w encjach Season, Match, Team
- Przy zapisie sprawdzenie, czy wersja się zgadza
- Konflikt → komunikat użytkownikowi + sugestia odświeżenia
- Unika utraty danych bez złożonego systemu lockowania

### 2.19 Identyfikatory

**UUID v7** (time-ordered)

**Korzyści:**

- Lepsza wydajność indeksów B-tree
- Sortowanie po ID = sortowanie po czasie utworzenia
- Kompatybilność z PostgreSQL `uuid-ossp`

### 2.20 UX i Język

- **Desktop-first** (organizatorzy pracują na laptopach)
- **Język:** polski (hardcoded w MVP)
- **Guardy niezapisanych zmian** + autozapis szkicu co 10s
- **Modal potwierdzenia** przy wprowadzaniu wyniku meczu
- **Minimalne A11y:** focus indicators, nawigacja klawiaturą, kontrast AA
- Internacjonalizacja i pełna WCAG 2.1 AA w v2.0

### 2.21 Stack Technologiczny

- **Frontend:** Astro + TypeScript + React
- **Backend & Auth:** Supabase (PostgreSQL + Auth + Storage)
- **Styling:** TailwindCSS
- **Hosting:** do ustalenia później (Vercel/Netlify/Cloudflare Pages)

### 2.22 Środowiska i CI/CD

- **Środowiska:** DEV (lokalne + shared) i PROD
- **Migracje:** wersjonowane (Supabase Migrations)
- **CI:** na feature branches (linting, type-check, testy jednostkowe)
- **CD:** do PROD po merge do `master`

---

## 3. Dopasowane Rekomendacje

### 3.1 Maszyna Stanów Sezonu

**Uzasadnienie:** Zapobiega niespójnościom danych (np. edycja zespołów po rozpoczęciu rozgrywek). Przejścia jednokierunkowe wymuszają dyscyplinę operacyjną i chronią integralność audytu.

### 3.2 Reguły Wycofania Zespołu

**Uzasadnienie:** Twarde usunięcie po wygenerowaniu terminarza zniszczyłoby historię meczów i tabelę. Anonimizacja + status `withdrawn` zachowuje spójność danych przy zachowaniu RODO.

### 3.3 Minimalne Statusy Meczu

**Uzasadnienie:** Statusy "w trakcie", "odwołany", "przełożony" komplikują UI i logikę bez wyraźnej wartości w MVP. Można dodać w v2.0 jeśli pojawi się rzeczywista potrzeba.

### 3.4 Wklejka Zespołów

**Uzasadnienie:** Organizator z 12 zespołami zaoszczędzi ~10 minut vs. formularz CRUD. Kluczowe dla first-run experience.

### 3.5 Zasady Tabeli FIVB

**Uzasadnienie:** Standardowe zasady znane organizatorom. Automatyczne obliczenia eliminują błędy ręczne i oszczędzają czas.

### 3.6 Slug Niezmienny

**Uzasadnienie:** Zmiana URL-a po udostępnieniu linków zewnętrznych (drukowane plakaty, media społecznościowe) skutkuje broken links. Immutability chroni SEO i user experience.

### 3.7 Archiwizacja zamiast Usuwania

**Uzasadnienie:** Organizatorzy mogą chcieć przywrócić dostęp do historycznych danych. Soft delete umożliwia odzyskanie bez backupu.

### 3.8 Eksport CSV

**Uzasadnienie:** Organizatorzy często drukują terminarz lub wysyłają tabele email. CSV otwiera się w Excel/Google Sheets bez dodatkowych narzędzi.

### 3.9 Optimistic Locking

**Uzasadnienie:** Prostsza implementacja niż pessimistic locking, wystarczająca dla przewidywanej częstotliwości konfliktów (<1% operacji).

### 3.10 UUID v7

**Uzasadnienie:** Marginalne zwiększenie wydajności vs. UUID v4 przy tej samej losowości. Brak wad, tylko korzyści.

### 3.11 Desktop-first

**Uzasadnienie:** Organizatorzy wprowadzają wyniki po meczach (wieczorem, na laptopie). Mobile to ~15% use case według researchu. Responsive design w v2.0.

### 3.12 Autozapis Szkicu

**Uzasadnienie:** Zapobiega utracie danych przy przypadkowym zamknięciu karty. Guardy niezapisanych zmian + autozapis = best practice UX.

---

## 4. Wymagania Funkcjonalne

### 4.1 Moduł: Uwierzytelnianie i Konta

#### FR-AUTH-001: Rejestracja Użytkownika

- Email + hasło (min 8 znaków, wymóg znaku specjalnego)
- Weryfikacja email (link aktywacyjny)
- Jeden poziom uprawnień: organizator

#### FR-AUTH-002: Logowanie

- Email + hasło
- "Zapamiętaj mnie" (session 30 dni)
- Link "Zapomniałeś hasła?"

#### FR-AUTH-003: Reset Hasła

- Email z tokenem resetującym (ważność 1h)
- Formularz nowego hasła

#### FR-AUTH-004: Profil Użytkownika

- Wyświetlanie: email, data rejestracji
- Edycja: zmiana hasła
- Usunięcie konta w post-MVP

---

### 4.2 Moduł: Zarządzanie Ligą i Sezonem

#### FR-LEAGUE-001: Tworzenie Ligi

**Pola:**

- Nazwa (wymagane, max 100 znaków)
- Slug (generowany automatycznie, edytowalny przed zapisem)
- Opis (opcjonalny, textarea)
- Strefa czasowa (domyślnie `Europe/Warsaw`)

**Walidacje:**

- Slug unikalny per właściciel
- Maksymalnie 5 lig na konto

#### FR-LEAGUE-002: Edycja Ligi

- Możliwość edycji nazwy, opisu
- **Slug niezmienny** po utworzeniu (wyświetlany jako readonly)

#### FR-LEAGUE-003: Archiwizacja Ligi

- Soft delete z potwierdzeniem (modal)
- Komunikat: "Zarchiwizowana liga będzie ukryta, ale możesz ją przywrócić w ustawieniach"

#### FR-LEAGUE-004: Lista Lig

- Sortowanie: data modyfikacji DESC
- Filtry: aktywne / zarchiwizowane
- Przycisk "Nowa liga"

#### FR-SEASON-001: Tworzenie Sezonu

**Pola:**

- Nazwa (np. "Sezon 2024/2025", wymagane)
- Slug (generowany)
- Data rozpoczęcia / zakończenia (opcjonalne, informacyjne)
- Stan: `szkic` (domyślnie)

**Walidacje:**

- Slug unikalny w ramach ligi
- Brak limitu liczby sezonów

#### FR-SEASON-002: Maszyna Stanów Sezonu

**Stany:**

1. **szkic** - edycja zespołów, tworzenie terminarza
2. **aktywny** - wprowadzanie wyników, tabela na żywo
3. **zakończony** - brak edycji wyników, dostępna archiwizacja
4. **zarchiwizowany** - readonly, ukryty z głównych widoków

**Przejścia:**

- `szkic → aktywny`: tylko jeśli ≥4 zespoły, pełny terminarz, brak wyników
- `aktywny → zakończony`: ręcznie przez organizatora (przycisk)
- `zakończony → zarchiwizowany`: ręcznie przez organizatora

**Komunikaty błędów:**

- "Nie można aktywować sezonu: brakuje {X} zespołów (minimum 4)"
- "Nie można aktywować sezonu: terminarz niekompletny ({X} meczów bez daty)"

#### FR-SEASON-003: Edycja Sezonu

- W stanie `szkic`: pełna edycja
- W stanie `aktywny` / `zakończony`: tylko nazwa i opis

---

### 4.3 Moduł: Zespoły i Zawodnicy

#### FR-TEAM-001: Dodawanie Zespołu (Pojedynczo)

**Pola:**

- Nazwa (wymagane, max 100 znaków, unikalna w sezonie)
- Skrót (opcjonalnie, 3 znaki uppercase, auto-generowany z nazwy)
- Logo URL (opcjonalnie, walidacja URL)

**Walidacje:**

- Maksymalnie 30 zespołów na sezon
- Nazwa unikalna w sezonie (case-insensitive)

#### FR-TEAM-002: Dodawanie Zespołów (Bulk)

**UI:**

- Textarea z placeholder:
  ```
  Nazwa zespołu 1
  Nazwa zespołu 2;SKR
  Nazwa zespołu 3
  ```
- Przycisk "Importuj zespoły"
- Walidacja przed zapisem: wyświetlenie listy duplikatów (jeśli są)

**Logika:**

- Parse linii: `nazwa.split(';')` → `[nazwa, skrót?]`
- Skrót auto-generowany jeśli brak (pierwsze 3 litery nazwy uppercase)
- Walidacja unikalności nazw (w ramach importu + istniejące zespoły)

#### FR-TEAM-003: Edycja Zespołu

- W stanie `szkic`: pełna edycja
- Po generacji terminarza: tylko logo URL (nazwa i skrót readonly)

#### FR-TEAM-004: Usuwanie Zespołu

- W stanie `szkic` przed generacją terminarza: twarde usunięcie
- Po generacji terminarza: **brak możliwości usunięcia**

#### FR-TEAM-005: Wycofanie Zespołu

**Dostępne:** po generacji terminarza, w stanach `szkic` / `aktywny`

**Działania:**

1. Status zespołu → `withdrawn`
2. Nazwa → anonimizowana: `"Drużyna #{id} [wycofana]"`
3. Przyszłe mecze → automatycznie W.O. 0:3 dla przeciwnika
4. Przeszłe mecze → bez zmian
5. Tabela → przeliczona

**UI:**

- Przycisk "Wycof drużynę" z modalem potwierdzenia
- Komunikat: "Drużyna zostanie zanonimizowana, a przyszłe mecze zostaną zapisane jako W.O. dla przeciwników. Tej operacji nie można cofnąć."

#### FR-TEAM-006: Lista Zawodników

**UI:**

- Prosta lista w ramach karty zespołu (ekspandable section)
- Kolumny: Numer, Imię i nazwisko
- Przyciski: "Dodaj zawodnika", "Usuń" (ikonka)

**Pola zawodnika:**

- Imię i nazwisko (wymagane, max 100 znaków)
- Numer (wymagane, 1-99, unikalny w zespole)

**Walidacje:**

- Numer unikalny w zespole
- Brak limitu liczby zawodników w MVP

---

### 4.4 Moduł: Terminarz i Mecze

#### FR-SCHEDULE-001: Generator Terminarza

**Input:**

- Liczba rund (1 lub 2, dropdown)
- Data startu sezonu (date picker)
- Domyślna godzina meczów (time picker, np. "18:00")
- Domyślne miejsce (text, np. "Hala Sportowa nr 1")

**Logika:**

- Algorytm round-robin "każdy z każdym"
- Obsługa nieparzystej liczby zespołów (bye - team ma wolną kolejkę)
- Generacja dat: co 7 dni (1 kolejka = 1 tydzień)
- Wszystkie mecze w kolejce w tym samym dniu (domyślnie)

**Output:**

- Pełny terminarz zapisany do tabeli `matches`
- Komunikat: "Wygenerowano {X} meczów w {Y} kolejkach"

**Walidacje:**

- Minimum 4 zespoły
- Brak wcześniej wygenerowanego terminarza (przycisk disabled jeśli istnieje)

#### FR-SCHEDULE-002: Regeneracja Terminarza

**Dostępne:** tylko w stanie `szkic` przed aktywacją

**UI:**

- Przycisk "Regeneruj terminarz" z modalem potwierdzenia
- Komunikat: "Obecny terminarz zostanie usunięty i zastąpiony nowym. Kontynuować?"

**Logika:**

- Twarde usunięcie wszystkich meczów w stanie `scheduled`
- Ponowne uruchomienie generatora

#### FR-SCHEDULE-003: Edycja Meczu (Ręczna Korekta)

**Dostępne:** w stanach `szkic` / `aktywny`, tylko dla meczów w stanie `scheduled`

**Pola edytowalne:**

- Data i godzina
- Miejsce
- (zespoły niezmienne po wygenerowaniu)

**Walidacje:**

- Brak konfliktu terminów (ten sam zespół w dwóch meczach tego samego dnia w tym samym czasie)
- Komunikat błędu: "Zespół {nazwa} ma już mecz {data} o {godzina}"

#### FR-MATCH-001: Wprowadzanie Wyniku

**Dostępne:** w stanie `aktywny`, tylko dla meczów w stanie `scheduled`

**UI:**

- Modal z polami:
  - Zespół A: input setów (0-3)
  - Zespół B: input setów (0-3)
  - Dla każdego setu: małe punkty (np. "25:23")
  - Checkbox "W.O." (jeśli zaznaczony, wynik auto-uzupełniany na 0:3)

**Walidacje:**

- Best-of-5: suma setów ≤ 5
- Wynik setów musi być 3:0, 3:1 lub 3:2 (jeden zespół 3 sety)
- Małe punkty: set standardowy do 25 (+2), tie-break do 15 (+2)
- Przykłady poprawnych: 25:23, 27:25, 15:13
- Przykłady błędne: 25:24, 14:12 (brak przewagi +2)

**Potwierdzenie:**

- Przycisk "Zapisz wynik" → modal: "Czy na pewno wynik {3:1 (25:20, 23:25, 25:22, 25:18)} jest poprawny?"
- Przyciski: "Tak, zapisz" / "Anuluj"

**Logika:**

- Status meczu → `finished`
- Aktualizacja wyników w tabeli (trigger na zapisie)
- Wpis do audit log

#### FR-MATCH-002: Edycja Wyniku

**Dostępne:** w stanie `aktywny`, tylko dla meczów w stanie `finished`

**UI:**

- Przycisk "Edytuj wynik" obok meczu
- Ten sam modal co przy wprowadzaniu

**Logika:**

- Aktualizacja wyniku
- Przeliczenie tabeli
- Wpis do audit log (old_value vs new_value)

#### FR-MATCH-003: Obsługa W.O.

**UI:**

- Checkbox "W.O." w modalu wyniku
- Po zaznaczeniu: pola setów auto-uzupełniane na 0:3, małe punkty ukryte

**Logika:**

- Wynik: 0:3 (lub 3:0 w zależności który zespół nie stawił się)
- Flaga `walkover = true`
- Tabela: zwycięzca dostaje 3 pkt, przegrany 0 pkt

---

### 4.5 Moduł: Tabela Ligowa

#### FR-TABLE-001: Automatyczne Obliczanie Tabeli

**Trigger:** po każdym zapisie/edycji wyniku

**Kolumny:**

- Pozycja (1, 2, 3...)
- Drużyna (nazwa + logo)
- Mecze rozegrane
- Wygrane
- Przegrane
- Sety wygrane / przegrane (format: "45:32" lub iloraz "1.406")
- Punkty małe wygrane / przegrane (format: "1250:1180" lub iloraz "1.059")
- Punkty ligowe

**Sortowanie (tie-breakery):**

1. Punkty ligowe DESC
2. Liczba zwycięstw DESC
3. Stosunek setów DESC
4. Stosunek małych punktów DESC
5. Bezpośredni mecz (head-to-head) - wynik meczu między remisującymi drużynami

**Prezentacja ilorazów:**

- 3 miejsca po przecinku (np. "1.406")
- Separator dziesiętny: "." (kropka)

#### FR-TABLE-002: Wyświetlanie Tabeli

**UI:**

- Tabela responsywna (sticky header)
- Kolorowanie wierszy: top 3 (złoty/srebrny/brązowy background subtle)
- Drużyny wycofane: tekst przekreślony, suffix "[wycofana]"

#### FR-TABLE-003: Eksport Tabeli (CSV)

**Format:**

```csv
Pozycja;Drużyna;Mecze;Wygrane;Przegrane;Sety +;Sety -;Stosunek setów;Punkty +;Punkty -;Stosunek punktów;Punkty ligowe
1;KS Volley Wrocław;12;10;2;32;18;1.778;850;720;1.181;28
```

**Kodowanie:** UTF-8 z BOM
**Separator:** `;` (średnik)
**Nazwa pliku:** `tabela_{league-slug}_{season-slug}_{YYYY-MM-DD}.csv`

---

### 4.6 Moduł: Dziennik Zmian (Audit Log)

#### FR-AUDIT-001: Logowanie Operacji

**Co logujemy:**

- CRUD na: League, Season, Team, Player, Match, MatchResult
- Pola zmieniane: wszystkie (oprócz `updated_at`, `version`)

**Struktur wpisu:**

```json
{
  "id": "uuid-v7",
  "timestamp": "2024-10-06T18:30:15Z",
  "user_id": "uuid",
  "entity_type": "Match",
  "entity_id": "uuid",
  "action": "update",
  "old_value": { "home_score": "3", "away_score": "0" },
  "new_value": { "home_score": "3", "away_score": "1" }
}
```

**Akcje:**

- `create`, `update`, `delete`, `withdraw` (dla zespołów), `activate` / `finish` / `archive` (dla sezonów)

#### FR-AUDIT-002: Wyświetlanie Dziennika

**UI:**

- Lista wpisów (paginacja 25/strona)
- Kolumny: Data/godzina, Użytkownik (email), Akcja, Encja, Szczegóły
- Szczegóły: diff old → new (np. "Wynik: 3:0 → 3:1")

**Filtry:**

- Zakres dat (date range picker)
- Typ akcji (dropdown: wszystkie / create / update / delete)
- Typ encji (dropdown: wszystkie / League / Season / Team / Match)

**Sortowanie:**

- Domyślnie: timestamp DESC (najnowsze na górze)

---

### 4.7 Moduł: Eksport Danych

#### FR-EXPORT-001: Eksport Terminarza (CSV)

**Format:**

```csv
Data;Godzina;Zespół A;Zespół B;Miejsce;Wynik
2024-10-13;18:00;KS Volley Wrocław;AZS Politechnika;Hala Sportowa nr 1;3:1 (25:20, 23:25, 25:22, 25:18)
```

**Kodowanie:** UTF-8 z BOM
**Separator:** `;`
**Daty:** ISO 8601 (YYYY-MM-DD)
**Godziny:** HH:MM (24h)
**Nazwa pliku:** `terminarz_{league-slug}_{season-slug}_{YYYY-MM-DD}.csv`

**Filtrowanie:**

- Tylko mecze `finished` / tylko `scheduled` / wszystkie (radio buttons w modalu eksportu)

---

## 5. Historie Użytkownika

### US-001: Pierwszy Setup Ligi

**Jako** organizator nowej ligi siatkówki
**Chcę** szybko założyć ligę, dodać zespoły i wygenerować terminarz
**Aby** rozpocząć sezon w mniej niż 5 minut

**Kroki:**

1. Rejestracja i weryfikacja email (2 min)
2. Kliknięcie "Nowa liga" → formularz (nazwa: "Liga Amatorska Wrocław 2024", TZ: Europe/Warsaw) → Zapisz
3. Kliknięcie "Nowy sezon" → formularz (nazwa: "Runda jesienna") → Zapisz
4. Zakładka "Zespoły" → kliknięcie "Importuj zespoły" → wklejka:
   ```
   KS Volley Wrocław;KSV
   AZS Politechnika;AZS
   Siatkarze Amatorzy;SAM
   Volleyball Masters;VBM
   ```
   → Importuj (4 zespoły dodane)
5. Zakładka "Terminarz" → "Generuj terminarz" → modal (1 runda, start: 2024-10-13, godzina: 18:00, miejsce: "Hala nr 1") → Generuj
6. Komunikat: "Wygenerowano 6 meczów w 3 kolejkach"
7. Przycisk "Aktywuj sezon" → modal potwierdzenia → Aktywuj
8. Status sezonu: `aktywny`

**Kryteria akceptacji:**

- Całość w <5 min (mierzone w UAT)
- Terminarz kompletny (wszystkie mecze mają daty)
- Sezon w stanie `aktywny`

---

### US-002: Wprowadzanie Wyniku po Meczu

**Jako** organizator
**Chcę** wprowadzić wynik meczu zaraz po jego zakończeniu
**Aby** tabela była aktualna na żywo

**Kroki:**

1. Przejście do zakładki "Terminarz"
2. Znalezienie meczu "KS Volley Wrocław vs AZS Politechnika" (2024-10-13, 18:00)
3. Kliknięcie "Wprowadź wynik"
4. Modal:
   - KSV: 3 sety
   - AZS: 1 set
   - Sety: 25:20, 23:25, 25:22, 25:18
5. Kliknięcie "Zapisz wynik" → modal potwierdzenia: "Czy wynik 3:1 (25:20, 23:25, 25:22, 25:18) jest poprawny?"
6. Kliknięcie "Tak, zapisz"
7. Status meczu → `finished`
8. Automatyczne przejście do zakładki "Tabela" → KSV na 1. miejscu (3 pkt)

**Kryteria akceptacji:**

- Walidacja małych punktów działa (błąd przy 25:24)
- Tabela przeliczona w <2s
- Wpis w audit log widoczny

---

### US-003: Wycofanie Drużyny w Trakcie Sezonu

**Jako** organizator
**Chcę** wycofać drużynę, która zrezygnowała w połowie sezonu
**Aby** kontynuować rozgrywki z pozostałymi zespołami

**Scenariusz:**

- Sezon `aktywny`, 8 zespołów, 10/28 meczów rozegranych
- Zespół "Volleyball Masters" rezygnuje

**Kroki:**

1. Zakładka "Zespoły" → karta "Volleyball Masters"
2. Przycisk "Wycof drużynę" → modal: "Drużyna zostanie zanonimizowana, a przyszłe mecze zostaną zapisane jako W.O. dla przeciwników. Tej operacji nie można cofnąć."
3. Kliknięcie "Potwierdź"
4. Nazwa zespołu → "Drużyna #4 [wycofana]"
5. Status → `withdrawn`
6. Przyszłe mecze (18 szt.) → automatycznie W.O. 0:3 dla przeciwników (status `finished`, flaga `walkover=true`)
7. Tabela → przeliczona, "Drużyna #4 [wycofana]" na ostatnim miejscu, tekst przekreślony

**Kryteria akceptacji:**

- Przeszłe mecze bez zmian (wyniki zachowane)
- Przyszłe mecze W.O. dla przeciwników (każdy dostaje 3 pkt)
- Tabela poprawna (suma punktów się zgadza)
- Audit log: wpis `withdraw` dla zespołu + wpisy `update` dla 18 meczów

---

### US-004: Edycja Wyniku (Korekta Błędu)

**Jako** organizator
**Chcę** poprawić błędnie wprowadzony wynik
**Aby** tabela była poprawna

**Scenariusz:**

- Mecz "KSV vs AZS" zapisany jako 3:1 (25:20, 23:25, 25:22, 25:18)
- Rzeczywisty wynik: 3:2 (25:20, 23:25, 25:22, 20:25, 15:12)

**Kroki:**

1. Zakładka "Terminarz" → znalezienie meczu "KSV vs AZS" (status `finished`)
2. Kliknięcie "Edytuj wynik"
3. Modal → zmiana:
   - AZS: 2 sety (było 1)
   - Dodanie setu 5: 20:25, 15:12
4. Kliknięcie "Zapisz wynik" → modal potwierdzenia
5. Kliknięcie "Tak, zapisz"
6. Tabela → przeliczona:
   - KSV: 2 pkt (wygrana 3:2, było 3 pkt za 3:1)
   - AZS: 1 pkt (przegrana 2:3, było 0 pkt za 1:3)

**Kryteria akceptacji:**

- Audit log: wpis `update` z old_value i new_value
- Tabela poprawna po przeliczeniu
- Zmiana widoczna w ciągu <2s

---

### US-005: Konflikt Współbieżności (Optimistic Locking)

**Jako** organizator
**Chcę** być ostrzeżony jeśli ktoś inny edytował dane podczas mojej edycji
**Aby** nie nadpisać cudzych zmian

**Scenariusz:**

- Dwóch organizatorów (współdzielone konto lub przyszła funkcja współedytorów)
- Obaj otwierają edycję meczu "KSV vs AZS" jednocześnie

**Kroki:**

1. **User A:** otwiera modal edycji wyniku (wersja `v1`)
2. **User B:** otwiera modal edycji wyniku (wersja `v1`)
3. **User B:** zmienia wynik na 3:2, zapisuje → sukces, wersja → `v2`
4. **User A:** zmienia wynik na 3:1, próbuje zapisać
5. Backend: sprawdzenie wersji → konflikt (`v1` vs `v2`)
6. Odpowiedź: HTTP 409 Conflict
7. UI: komunikat: "Dane zostały zmienione przez innego użytkownika. Odśwież stronę i spróbuj ponownie."
8. **User A:** odświeża stronę → widzi wynik 3:2 (zmiana User B)

**Kryteria akceptacji:**

- Brak utraty danych User B
- Komunikat zrozumiały dla użytkownika
- Konflikt wykryty w 100% przypadków

---

### US-006: Generowanie i Ręczna Korekta Terminarza

**Jako** organizator
**Chcę** wygenerować terminarz automatycznie i poprawić kilka dat ręcznie
**Aby** dopasować rozgrywki do dostępności hali

**Kroki:**

1. Generowanie terminarza (6 zespołów, 1 runda, start: 2024-10-13, co 7 dni)
2. Wygenerowano 15 meczów w 5 kolejkach
3. Przejście do zakładki "Terminarz"
4. Znalezienie meczu "KSV vs AZS" (2024-10-20, 18:00)
5. Kliknięcie "Edytuj" → zmiana daty na 2024-10-21 (poniedziałek zamiast niedzieli)
6. Walidacja: brak konfliktu (KSV i AZS nie mają innych meczów 2024-10-21)
7. Zapisz → sukces
8. Próba zmiany meczu "SAM vs VBM" na 2024-10-21, 18:00
9. Walidacja: błąd "Zespół SAM ma już mecz 2024-10-21 o 18:00"
10. Zmiana godziny na 20:00 → sukces

**Kryteria akceptacji:**

- Walidacja konfliktów działa w czasie rzeczywistym
- Komunikaty błędów jasne i konkretne
- Możliwość edycji dat/godzin/miejsca bez ograniczeń (poza konfliktami)

---

### US-007: Eksport Terminarza do CSV

**Jako** organizator
**Chcę** wyeksportować terminarz do CSV
**Aby** wydrukować go i powiesić w hali

**Kroki:**

1. Zakładka "Terminarz"
2. Przycisk "Eksportuj CSV"
3. Modal: "Eksportuj wszystkie mecze / tylko zaplanowane / tylko rozegrane" → wybór "wszystkie"
4. Kliknięcie "Eksportuj"
5. Plik `terminarz_liga-amatorska-wroclaw-2024_runda-jesienna_2024-10-06.csv` pobrany
6. Otwarcie w Excel → dane poprawnie wyświetlone (polskie znaki OK)

**Kryteria akceptacji:**

- Kodowanie UTF-8 z BOM (polskie znaki w Excel)
- Separator `;` (Excel rozpoznaje kolumny)
- Daty ISO 8601 (YYYY-MM-DD)
- Wszystkie mecze w pliku

---

### US-008: Przeglądanie Dziennika Zmian

**Jako** organizator
**Chcę** zobaczyć historię zmian w lidze
**Aby** sprawdzić kto i kiedy edytował wyniki

**Kroki:**

1. Zakładka "Dziennik zmian"
2. Lista wpisów (domyślnie: ostatnie 25, sortowanie timestamp DESC)
3. Filtry:
   - Zakres dat: 2024-10-01 do 2024-10-06
   - Typ akcji: "update"
   - Typ encji: "Match"
4. Kliknięcie "Filtruj"
5. Lista: 12 wpisów (edycje wyników)
6. Przykładowy wpis:
   - Data: 2024-10-06 18:45
   - Użytkownik: jan.kowalski@example.com
   - Akcja: update
   - Encja: Match (KSV vs AZS)
   - Szczegóły: Wynik: 3:1 → 3:2
7. Kliknięcie "Zobacz szczegóły" → JSON diff old_value vs new_value

**Kryteria akceptacji:**

- Wszystkie edycje wyników zalogowane
- Filtry działają poprawnie
- Paginacja działa (25 wpisów/strona)

---

### US-009: Aktywacja Sezonu z Walidacją

**Jako** organizator
**Chcę** aktywować sezon tylko jeśli spełnione są wszystkie warunki
**Aby** uniknąć problemów w trakcie rozgrywek

**Scenariusz 1: Za mało zespołów**

1. Sezon w stanie `szkic`, 3 zespoły
2. Kliknięcie "Aktywuj sezon"
3. Komunikat błędu: "Nie można aktywować sezonu: brakuje 1 zespołu (minimum 4)"
4. Dodanie 4. zespołu
5. Kliknięcie "Aktywuj sezon" → sukces

**Scenariusz 2: Terminarz niekompletny**

1. Sezon w stanie `szkic`, 4 zespoły, terminarz wygenerowany
2. Usunięcie daty z 2 meczów (ręczna edycja)
3. Kliknięcie "Aktywuj sezon"
4. Komunikat błędu: "Nie można aktywować sezonu: terminarz niekompletny (2 mecze bez daty)"
5. Uzupełnienie dat
6. Kliknięcie "Aktywuj sezon" → sukces

**Kryteria akceptacji:**

- Walidacja po stronie backendu (nie tylko frontend)
- Komunikaty błędów konkretne (liczba brakujących elementów)
- Brak możliwości obejścia walidacji

---

### US-010: Zakończenie i Archiwizacja Sezonu

**Jako** organizator
**Chcę** zakończyć sezon po rozegraniu wszystkich meczów
**Aby** zablokować edycję wyników i zachować dane historyczne

**Kroki:**

1. Sezon w stanie `aktywny`, wszystkie mecze rozegrane (status `finished`)
2. Zakładka "Ustawienia sezonu"
3. Przycisk "Zakończ sezon" → modal: "Po zakończeniu sezonu nie będzie można edytować wyników. Kontynuować?"
4. Kliknięcie "Tak, zakończ"
5. Status sezonu → `zakończony`
6. Próba edycji wyniku → przycisk "Edytuj wynik" disabled, tooltip: "Sezon zakończony - brak możliwości edycji"
7. Przycisk "Archiwizuj sezon" → dostępny
8. Kliknięcie "Archiwizuj sezon" → modal potwierdzenia
9. Status → `zarchiwizowany`
10. Sezon znika z głównej listy (filtr "aktywne"), widoczny w filtrze "zarchiwizowane"

**Kryteria akceptacji:**

- Brak możliwości edycji wyników w stanie `zakończony`
- Możliwość przeglądania tabeli i terminarza (readonly)
- Możliwość eksportu CSV w każdym stanie

---

### US-011: Obsługa Nieparzystej Liczby Zespołów (Bye)

**Jako** organizator ligi z 7 zespołami
**Chcę** aby generator terminarza obsłużył bye (wolną kolejkę)
**Aby** każdy zespół miał równą liczbę meczów

**Kroki:**

1. Dodanie 7 zespołów do sezonu
2. Generacja terminarza (1 runda, start: 2024-10-13)
3. Generator: wykrycie nieparzystej liczby → dodanie wirtualnego zespołu "BYE"
4. Wygenerowano 21 meczów w 7 kolejkach
5. Każda kolejka: 3 mecze + 1 zespół z bye
6. Przegląd terminarza:
   - Kolejka 1: KSV vs AZS, SAM vs VBM, Team5 vs Team6, Team7 (bye)
   - Kolejka 2: KSV vs SAM, AZS vs Team5, VBM vs Team7, Team6 (bye)
   - ...
7. Zespoły z bye nie mają meczu w danej kolejce (pusta komórka w kalendarzu)

**Kryteria akceptacji:**

- Każdy zespół ma równą liczbę meczów (6 meczów w 1 rundzie)
- Każdy zespół ma dokładnie 1 bye w rundzie
- Terminarz czytelny (bye wyraźnie oznaczone)

---

### US-012: Automatyczne W.O. po Wycofaniu Zespołu

**Jako** organizator
**Chcę** aby przyszłe mecze wycofanego zespołu były automatycznie W.O.
**Aby** nie wprowadzać wyników ręcznie dla każdego meczu

**Scenariusz:**

- Sezon `aktywny`, 8 zespołów, 10/28 meczów rozegranych
- Zespół "VBM" wycofany (18 przyszłych meczów)

**Kroki:**

1. Wycofanie zespołu "VBM" (US-003)
2. Przejście do zakładki "Terminarz"
3. Przyszłe mecze VBM (18 szt.):
   - Status → `finished`
   - Wynik → 0:3 (lub 3:0 dla przeciwnika)
   - Flaga `walkover = true`
   - Ikona W.O. obok wyniku
4. Tabela:
   - Przeciwnicy VBM: każdy +3 pkt (automatycznie)
   - VBM: 0 pkt z przyszłych meczów, tekst przekreślony

**Kryteria akceptacji:**

- Wszystkie przyszłe mecze automatycznie W.O. (bez ręcznej interwencji)
- Tabela poprawna (suma punktów się zgadza)
- Audit log: wpisy `update` dla każdego meczu

---

## 6. Kryteria Sukcesu i Pomiar

### 6.1 Kryteria Sukcesu MVP

#### KS-001: Szybkość First-Run Setup

**Cel:** Utworzenie ligi + dodanie ≥4 zespołów + generacja terminarza w <5 minut

**Pomiar:**

- Testy UAT z rzeczywistymi organizatorami (≥5 osób)
- Timer od kliknięcia "Nowa liga" do kliknięcia "Aktywuj sezon"
- Target: 80% użytkowników w <5 min

#### KS-002: Poprawność Obliczeń Tabeli

**Cel:** 100% poprawność punktacji i tie-breakerów

**Pomiar:**

- Testy jednostkowe dla wszystkich kombinacji wyników (3:0, 3:1, 3:2)
- Testy integracyjne dla ≥20 meczów (scenariusze z tie-breakerami)
- Testy UAT: porównanie z ręcznymi obliczeniami organizatora
- Target: 0 błędów w 100 testowych meczach

#### KS-003: Stabilność dla Jednoczesnych Użytkowników

**Cel:** Obsługa ≥3 jednoczesnych użytkowników bez błędów

**Pomiar:**

- Testy smoke w DEV (3 sesje przeglądarki, jednoczesne wprowadzanie wyników)
- Testy load (JMeter/k6): 10 req/s przez 5 minut
- Target: 0 błędów 5xx, optimistic locking działa w 100% przypadków konfliktów

#### KS-004: Kompletność Audytu

**Cel:** 100% kluczowych operacji zalogowanych

**Pomiar:**

- Weryfikacja audit log po każdym teście UAT
- Checklist operacji: create league, add team, generate schedule, enter result, edit result, withdraw team, finish season
- Target: wszystkie operacje w audit log, diff old/new value poprawny

#### KS-005: Użyteczność Eksportu CSV

**Cel:** Organizator może wydrukować terminarz/tabelę bez dodatkowych narzędzi

**Pomiar:**

- Test: eksport → otwarcie w Excel/Google Sheets → wydruk
- Walidacja: polskie znaki OK, kolumny rozpoznane, daty poprawne
- Target: 100% success rate w testach UAT (≥5 organizatorów)

---

### 6.2 Metryki Produktowe (Post-Launch)

#### MP-001: Adoption Rate

- **Definicja:** % zarejestrowanych użytkowników, którzy utworzyli ≥1 ligę w ciągu 7 dni
- **Target:** ≥60%

#### MP-002: Completion Rate

- **Definicja:** % lig, które przeszły ze stanu `szkic` do `aktywny`
- **Target:** ≥70%

#### MP-003: Retention (30-day)

- **Definicja:** % użytkowników, którzy wrócili po 30 dniach (≥1 login)
- **Target:** ≥40%

#### MP-004: Average Time to First Match Result

- **Definicja:** Czas od aktywacji sezonu do wprowadzenia pierwszego wyniku
- **Target:** ≤7 dni (zakładając mecze co tydzień)

#### MP-005: Error Rate (Client-side)

- **Definicja:** % sesji z ≥1 błędem JavaScript (Sentry)
- **Target:** ≤2%

#### MP-006: API Error Rate (Server-side)

- **Definicja:** % requestów z odpowiedzią 5xx
- **Target:** ≤0.5%

---

## 7. Nierozwiązane Kwestie

### NRK-001: Precyzja Wyświetlania Ilorazów w Tabeli

**Problem:** Czy stosunek setów/punktów wyświetlać jako iloraz (1.406) czy ułamek (45:32)?

**Kontekst:**

- Iloraz: kompaktowy, łatwiejszy do porównania
- Ułamek: bardziej intuicyjny, zgodny z tradycją papierowych tabel

**Propozycja:**

- MVP: iloraz z 3 miejscami po przecinku (np. "1.406")
- v2.0: toggle użytkownika (iloraz / ułamek)

**Decyzja wymagana:** Przed implementacją UI tabeli

---

### NRK-002: Polityka Backupów i Monitoringu w PROD

**Problem:** Brak zdefiniowanego harmonogramu backupów, retencji i narzędzi monitoringu

**Kontekst:**

- Supabase oferuje automatyczne backupy (daily, retencja 7 dni w planie darmowym)
- Monitoring: Supabase Dashboard + opcjonalnie Sentry (errory) + Vercel Analytics (performance)

**Propozycja:**

- **Backupy:** Supabase automatic daily backups (retencja 7 dni) + manual backup przed każdym critical update
- **Monitoring:**
  - Supabase Dashboard: database metrics, API logs
  - Sentry: client & server error tracking (plan darmowy: 5k events/month)
  - Vercel Analytics: Web Vitals, performance metrics
- **Alerty:** email przy ≥10 błędów 5xx/h lub database downtime >5min

**Decyzja wymagana:** Przed launch do PROD

---

### NRK-003: Zakres Eksportu Audytu (CSV/JSON)

**Problem:** Czy eksport audit log wchodzi do MVP?

**Kontekst:**

- Obecny scope MVP: przeglądanie audit log w UI (lista + filtry)
- Eksport CSV/JSON może być przydatny dla zaawansowanych użytkowników (analiza w Excel, archiwizacja)

**Propozycja:**

- **MVP:** brak eksportu (tylko UI)
- **v2.0:** eksport CSV z możliwością filtrowania przed eksportem

**Decyzja:** Podjęta - eksport audytu poza MVP

---

### NRK-004: Hosting Frontend i Backend

**Problem:** Brak decyzji o platformie hostingowej dla produkcji

**Kontekst:**

- Frontend (Astro + React): Vercel / Netlify / Cloudflare Pages
- Backend: Supabase (hosting bazy + Auth + Edge Functions)

**Propozycja:**

- **Frontend:** Vercel (integracja z Astro, darmowy plan: 100GB bandwidth, SSL, preview deployments)
- **Backend:** Supabase (plan darmowy: 500MB database, 50k MAU, 2GB transfer)
- **Custom domain:** do zakupu (np. gamegrid.pl)

**Decyzja wymagana:** Przed konfiguracją CI/CD

---

### NRK-005: Limit Zawodników w Zespole

**Problem:** Czy wprowadzić limit liczby zawodników w zespole?

**Kontekst:**

- Standardowa drużyna siatkówki: 12-15 osób (6 na boisku + rezerwy)
- MVP: lista zawodników to prosta lista (bez statystyk indywidualnych)

**Propozycja:**

- **MVP:** brak limitu (uproszczenie walidacji)
- **v2.0:** soft limit 20 osób z warningiem "Średnia drużyna ma 12-15 zawodników"

**Decyzja:** Brak limitu w MVP (do weryfikacji w testach UAT)

---

### NRK-006: Polityka Usuwania Konta Użytkownika

**Problem:** Czy użytkownik może usunąć konto? Co się dzieje z danymi lig?

**Kontekst:**

- RODO: prawo do usunięcia danych
- Ligi są prywatne (brak współdzielenia w MVP)

**Propozycja:**

- **MVP:** brak funkcji usuwania konta (post-MVP)
- **v2.0:** usuwanie konta → soft delete użytkownika + anonimizacja danych w ligach (zastąpienie email → "użytkownik usunięty")
- Retencja 30 dni (możliwość przywrócenia), potem hard delete

**Decyzja:** Post-MVP (do implementacji przed publicznym launchem)

---

### NRK-007: Rate Limiting - Konkretne Wartości

**Problem:** Czy wartości rate limiting (5/30/120 req/min) są odpowiednie?

**Kontekst:**

- Brak danych o rzeczywistym użyciu
- Wartości oparte na założeniach (organizator wprowadza ~10 wyników/sesja)

**Propozycja:**

- **MVP:** zastosować proponowane wartości (5/30/120)
- **Post-launch:** monitoring przez 2 tygodnie → analiza 95th percentile → ewentualna korekta

**Decyzja:** Zastosować proponowane wartości, weryfikacja post-launch

---

## 8. Model Danych (Wysokopoziomowy)

### 8.1 Encje Główne

```
User
├── id: uuid (PK)
├── email: string (unique)
├── created_at: timestamp
└── Leagues[] (1:many)

League
├── id: uuid (PK)
├── owner_id: uuid (FK → User)
├── name: string
├── slug: string (unique per owner)
├── timezone: string (default: Europe/Warsaw)
├── created_at: timestamp
├── archived_at: timestamp | null
└── Seasons[] (1:many)

Season
├── id: uuid (PK)
├── league_id: uuid (FK → League)
├── name: string
├── slug: string (unique per league)
├── state: enum (draft, active, finished, archived)
├── start_date: date | null
├── end_date: date | null
├── public_access: boolean (default: false)
├── version: integer (optimistic locking)
├── created_at: timestamp
├── updated_at: timestamp
├── Teams[] (1:many)
└── Matches[] (1:many)

Team
├── id: uuid (PK)
├── season_id: uuid (FK → Season)
├── name: string (unique per season)
├── short_name: string (3 chars)
├── logo_url: string | null
├── status: enum (active, withdrawn)
├── version: integer
├── created_at: timestamp
├── updated_at: timestamp
└── Players[] (1:many)

Player
├── id: uuid (PK)
├── team_id: uuid (FK → Team)
├── full_name: string
├── number: integer (unique per team, 1-99)
├── created_at: timestamp
└── updated_at: timestamp

Match
├── id: uuid (PK)
├── season_id: uuid (FK → Season)
├── home_team_id: uuid (FK → Team)
├── away_team_id: uuid (FK → Team)
├── round: integer (1 or 2)
├── matchday: integer (kolejka)
├── date: date | null
├── time: time | null
├── venue: string | null
├── status: enum (scheduled, finished)
├── home_sets: integer | null (0-3)
├── away_sets: integer | null (0-3)
├── sets_detail: jsonb | null (array of {home: int, away: int})
├── walkover: boolean (default: false)
├── version: integer
├── created_at: timestamp
└── updated_at: timestamp

AuditLog
├── id: uuid (PK)
├── timestamp: timestamp
├── user_id: uuid (FK → User)
├── entity_type: string (League, Season, Team, Match...)
├── entity_id: uuid
├── action: enum (create, update, delete, withdraw, activate, finish, archive)
├── old_value: jsonb | null
└── new_value: jsonb | null
```

### 8.2 Maszyna Stanów Sezonu (State Machine)

```
       ┌─────────┐
       │  draft  │
       └────┬────┘
            │ activate (if: ≥4 teams, full schedule, no results)
            ▼
       ┌─────────┐
       │ active  │
       └────┬────┘
            │ finish (manual)
            ▼
       ┌──────────┐
       │ finished │
       └────┬─────┘
            │ archive (manual)
            ▼
       ┌───────────┐
       │ archived  │
       └───────────┘
```

**Dozwolone operacje per stan:**

| Operacja              | draft | active | finished | archived |
| --------------------- | ----- | ------ | -------- | -------- |
| Edit teams            | ✓     | ✗      | ✗        | ✗        |
| Generate schedule     | ✓     | ✗      | ✗        | ✗        |
| Edit match date/venue | ✓     | ✓      | ✗        | ✗        |
| Enter/edit result     | ✗     | ✓      | ✗        | ✗        |
| Withdraw team         | ✓     | ✓      | ✗        | ✗        |
| View table/schedule   | ✓     | ✓      | ✓        | ✓        |
| Export CSV            | ✓     | ✓      | ✓        | ✓        |

---

## 9. Roadmapa (Post-MVP)

### v2.0 (Q1 2025)

- System powołań sędziów (referee assignments)
- Współedytorzy ligi (role: admin / moderator / referee)
- Widok publiczny (opcjonalne udostępnianie sezonu przez link)
- Import zespołów z CSV
- Oznaczenie "dom/wyjazd" w meczach
- Internacjonalizacja (EN)
- Pełna WCAG 2.1 AA

### v2.5 (Q2 2025)

- Turnieje (pucharowe, grupowe)
- Mecze "wolne" / sparingi poza ligą
- Statystyki indywidualne zawodników (MVP gra, najlepszy atakujący)
- Upload logo zespołów (Supabase Storage)
- Eksport audytu (CSV/JSON)

### v3.0 (Q3 2025)

- Aplikacja mobilna sędziowska (wprowadzanie wyniku live)
- Integracja z aplikacją sędziowską (automatyczny import wyników)
- Marketplace sędziowskie "kto pierwszy ten lepszy"
- Notyfikacje email/SMS (przypomnienia o meczach)

### v4.0 (2026+)

- Rozszerzenie na inne sporty (koszykówka, piłka nożna, piłka ręczna)
- Multi-tenant SaaS (płatne plany: Pro, Enterprise)
- API publiczne (integracje z zewnętrznymi platformami)

---

## 10. Zależności i Ryzyka

### 10.1 Zależności Techniczne

- **Supabase:** stabilność usługi, limity planu darmowego (500MB DB, 50k MAU)
- **Astro + React:** kompatybilność wersji, ekosystem pluginów
- **Hosting:** koszty skalowania poza plan darmowy

### 10.2 Ryzyka Biznesowe

- **Adopcja:** czy organizatorzy amatorskich lig będą korzystać z narzędzia online vs. Excel?
- **Konkurencja:** istnienie alternatywnych rozwiązań (np. LeagueOS, TeamSnap)
- **Monetyzacja:** brak modelu biznesowego w MVP (koszt infrastruktury vs. 0 przychodów)

### 10.3 Ryzyka Techniczne

- **Skalowanie:** czy plan darmowy Supabase wystarczy dla ≥100 użytkowników?
- **Bezpieczeństwo:** czy Supabase RLS (Row Level Security) wystarczy do izolacji danych między organizatorami?
- **Wydajność:** czy obliczenia tabeli dla 30 zespołów (435 meczów) nie będą zbyt wolne?

### 10.4 Mitigacje

- **Adopcja:** testy UAT z ≥5 rzeczywistymi organizatorami przed publicznym launchem
- **Skalowanie:** monitoring limitów Supabase, plan migracji do płatnego planu (Pro: $25/msc)
- **Bezpieczeństwo:** code review RLS policies, penetration testing przed PROD
- **Wydajność:** testy load w DEV, indeksy DB, caching (React Query)

---

## 11. Appendix

### 11.1 Glosariusz

- **BYE:** Kolejka wolna (zespół nie gra meczu w danej rundzie)
- **W.O. (Walkover):** Wynik meczu nierozegrany (kontumacja, jeden zespół się nie stawił)
- **Tie-breaker:** Kryterium rozstrzygające przy równej liczbie punktów
- **Slug:** URL-friendly identyfikator (np. `liga-amatorska-wroclaw-2024`)
- **Optimistic locking:** Mechanizm wykrywania konfliktów współbieżności (pole `version`)
- **Soft delete:** Logiczne usunięcie (flaga `deleted_at`) bez fizycznego usunięcia z bazy
- **Audit log:** Dziennik zmian (kto, kiedy, co zmienił)

### 11.2 Referencje

- [FIVB Volleyball Rules](https://www.fivb.com/en/volleyball/rules)
- [Supabase Documentation](https://supabase.com/docs)
- [Astro Documentation](https://docs.astro.build/)
- [WCAG 2.1 Guidelines](https://www.w3.org/WAI/WCAG21/quickref/)

---

**Wersja dokumentu:** 1.0
**Data:** 2024-10-06
**Status:** Draft (do akceptacji przed rozpoczęciem implementacji)
