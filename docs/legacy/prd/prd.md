# GameGrid

### Główny problem

Zarządzanie ligami siatkówki dla organizatorów rozgrywek. Możliwość tworzenia lig, dodawania drużyn, wprowadzania wyników meczów i automatycznego generowania tabeli ligowej i terminarza.

#### 1. Główne Wymagania Funkcjonalne

**A. Autentykacja**

- Rejestracja użytkownika (email + hasło)
- Logowanie/wylogowanie
- Protected routes z przekierowaniem na /login
- Wykorzystanie Supabase Auth

**B. Zarządzanie Ligami**

- Tworzenie nowej ligi (nazwa + sezon)
- Lista lig użytkownika
- Usuwanie ligi
- Brak edycji w MVP

**C. Zarządzanie Drużynami**

- **Create**: Dodawanie drużyny do ligi (tylko nazwa, opcjonalnie logo)
- **Read**: Wyświetlanie listy drużyn w lidze
- **Update**: Edycja nazwy drużyny
- **Delete**: Usuwanie drużyny
- Brak list zawodników w MVP

**D. Generator Terminarza**

- Algorytm round-robin (każdy z każdym, 2 mecze: dom/wyjazd)
- Automatyczne generowanie dat (co 7 dni, sobota 18:00)
- Przycisk "Generate Schedule"
- Dla 6 drużyn = 30 meczów (15 kolejek × 2 rundy)
- Wyświetlanie listy wygenerowanych meczów

**E. Wprowadzanie Wyników**

- Formularz z dropdown'em: 3:0, 3:1, 3:2, 2:3, 1:3, 0:3
- Wynik można wprowadzić tylko raz (brak edycji w MVP)
- Update statusu meczu po wprowadzeniu wyniku

**F. Tabela Ligowa**

- Automatyczne obliczanie na podstawie wyników:
  - 3 punkty za wygraną 3:0 lub 3:1
  - 2 punkty za wygraną 3:2
  - 1 punkt za przegraną 2:3
  - 0 punktów za przegraną 0:3 lub 1:3
- Bilans setów (wygrane:przegrane)
- Sortowanie: punkty → stosunek setów → nazwa drużyny
- Real-time update po wprowadzeniu wyniku

#### 2. Kluczowe Historie Użytkownika

**User Story 0: Użytkownik nie jest zalogowany**

```
JAKO niezalogowany użytkownik
MUSZĘ zostać przeniesiony na stronę logowania.
```

**Akceptacja:**

- Niezalogowany użytkownik zostaje przeniesiony na stronę logowania.

**User Story #1: Utworzenie ligi**

```
JAKO organizator ligi
CHCĘ utworzyć nową ligę z nazwą i sezonem
ABY móc zarządzać rozgrywkami
```

**Akceptacja:**

- Formularz z polami: nazwa, sezon
- Walidacja: pola wymagane
- Po utworzeniu przekierowanie do widoku ligi

**User Story #2: Zarządzanie drużynami (CRUD)**

```
JAKO organizator ligi
CHCĘ dodawać, edytować i usuwać drużyny
ABY przygotować uczestników rozgrywek
```

**Akceptacja:**

- Dodanie drużyny: formularz z polem nazwa
- Lista drużyn z przyciskami Edit/Delete
- Edycja: modal z możliwością zmiany nazwy
- Usuwanie: potwierdzenie przed usunięciem

**User Story #3: Generowanie terminarza**

```
JAKO organizator ligi
CHCĘ automatycznie wygenerować terminarz dla wszystkich drużyn
ABY zaoszczędzić czas na ręcznym planowaniu
```

**Akceptacja:**

- Przycisk "Generate Schedule" widoczny gdy min. 4 drużyny
- Algorytm generuje wszystkie pary (każdy z każdym × 2)
- Daty: co 7 dni, sobota 18:00, start od najbliższej soboty
- Lista meczów: data, godzina, gospodarz vs gość

**User Story #4: Wprowadzanie wyników**

```
JAKO organizator ligi
CHCĘ wprowadzić wynik meczu
ABY zaktualizować tabelę ligową
```

**Akceptacja:**

- Lista meczów z przyciskiem "Add Result" dla meczów bez wyniku
- Dropdown z opcjami: 3:0, 3:1, 3:2, 2:3, 1:3, 0:3
- Po zapisie: disabled button, wynik widoczny
- Automatyczny update tabeli

**User Story #5: Przeglądanie tabeli**

```
JAKO organizator ligi
CHCĘ zobaczyć aktualną tabelę ligową
ABY śledzić postępy drużyn
```

**Akceptacja:**

- Tabela z kolumnami: pozycja, drużyna, mecze, punkty, bilans setów
- Sortowanie: punkty DESC, bilans setów DESC, nazwa ASC
- Real-time update po dodaniu wyniku

**User Story #6: Rejestracja**

```
JAKO niezalogowany użytkownik
CHCĘ mieć możliwość rejestracji
ABY założyć konto
```

**Akceptacja:**

- Update w tabeli użytkowników
- Weryfikacja, czy dany adres mailowy nie jest już użyty

**User Story #7: Logowanie**

```
JAKO niezalogowany użytkownik
CHCĘ mieć możliwość logowania
ABY mieć dostęp do platformy
```

- Przekierowanie do /dashboard po logowaniu

**User Story #8: Odzyskiwanie hasła**

```
JAKO niezalogowany użytkownik
CHCĘ mieć możliwość odzyskania hasła
ABY mieć dostęp do platformy
```

TBD

```

#### 3. Kryteria Sukcesu i Miary

**Kryteria funkcjonalne:**
1. ✅ Użytkownik może utworzyć ligę + dodać 6 drużyn + wygenerować terminarz w <5 minut
2. ✅ Poprawne obliczanie tabeli dla minimum 15 rozegranych meczów
3. ✅ Algorytm round-robin generuje poprawną liczbę meczów (n*(n-1) dla n drużyn)
4. ✅ Każda drużyna gra z każdą dokładnie 2 razy (raz dom, raz wyjazd)

**Kryteria techniczne (wymagania kursu):**
1. ✅ Działająca autentykacja z protected routes
2. ✅ Pełny CRUD dla co najmniej jednego zasobu (drużyny)
3. ✅ Unit testy dla algorytmu round-robin (min. 3 test cases)
4. ✅ Unit testy dla kalkulatora tabeli (min. 5 test cases)
5. ✅ E2E test pokrywający cały flow: login → create league → add teams → generate schedule → add results → view standings
6. ✅ GitHub Actions workflow: lint → typecheck → tests → deploy

**Kryteria wydajnościowe:**
- Generowanie terminarza dla 8 drużyn: <5 sekund
- Obliczanie tabeli dla 30 meczów: <5 sekund
- Czas ładowania strony: <3 sekundy (desktop)

**Kryteria UX:**
- Formularz dodawania drużyny: max 2 pola
- Dodanie wyniku: max 2 kliknięcia
- Responsive: działa na desktop (primary) i mobile (secondary)
```
