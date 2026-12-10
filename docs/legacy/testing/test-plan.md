# Plan Testów dla Aplikacji GameGrid

**Wersja:** 1.0
**Data:** 23.10.2025
**Autor:** Gemini 2.5 Pro (jako Inżynier QA)

## 1. Wprowadzenie i Cele Testowania

### 1.1. Wprowadzenie

Niniejszy dokument opisuje strategię, zakres, podejście i zasoby przeznaczone do testowania aplikacji GameGrid - systemu do zarządzania ligami siatkówki. Aplikacja jest zbudowana w oparciu o nowoczesny stos technologiczny, w tym Astro, React, TypeScript i Supabase. Plan ten ma na celu zapewnienie wysokiej jakości produktu końcowego poprzez systematyczne weryfikowanie funkcjonalności, wydajności, bezpieczeństwa i użyteczności.

### 1.2. Cele Testowania

Główne cele procesu testowego to:

- **Weryfikacja zgodności z wymaganiami**: Upewnienie się, że wszystkie funkcjonalności MVP (tworzenie lig, zarządzanie drużynami, generowanie terminarza, wprowadzanie wyników, obliczanie tabeli) działają zgodnie ze specyfikacją.
- **Zapewnienie jakości i niezawodności**: Identyfikacja i eliminacja błędów w celu dostarczenia stabilnego i niezawodnego oprogramowania.
- **Ocena bezpieczeństwa**: Weryfikacja, czy dane użytkowników są odpowiednio chronione, a dostęp do zasobów jest prawidłowo ograniczony (autoryzacja, RLS).
- **Weryfikacja wydajności**: Sprawdzenie, czy kluczowe operacje (generowanie terminarza, obliczanie tabeli) spełniają zdefiniowane kryteria wydajnościowe.
- **Zapewnienie dobrego doświadczenia użytkownika (UX)**: Sprawdzenie, czy interfejs jest intuicyjny, responsywny i wolny od błędów wizualnych.

## 2. Zakres Testów

### 2.1. Funkcjonalności w Zakresie Testów

- **Moduł Uwierzytelniania**: Rejestracja, logowanie, wylogowywanie, resetowanie hasła.
- **Zarządzanie Ligami**: Tworzenie nowej ligi, wyświetlanie listy lig użytkownika, przeglądanie szczegółów ligi.
- **Zarządzanie Drużynami**: Dodawanie, edycja i usuwanie drużyn w ramach ligi.
- **Generowanie Terminarza**: Automatyczne generowanie terminarza w systemie "każdy z każdym" (mecz i rewanż).
- **Zarządzanie Wynikami**: Wprowadzanie wyników zakończonych meczów.
- **Tabela Wyników**: Automatyczne obliczanie i sortowanie tabeli na podstawie wprowadzonych wyników i zasad punktacji siatkówki.

### 2.2. Funkcjonalności Poza Zakresem Testów (dla MVP)

- Powiadomienia w czasie rzeczywistym (Supabase Realtime).
- Zaawansowane statystyki zawodników.
- Integracje z systemami zewnętrznymi.
- Funkcjonalności administracyjne (panel admina).

## 3. Typy Testów do Przeprowadzenia

Proces testowania zostanie podzielony na kilka poziomów, aby zapewnić kompleksowe pokrycie.

### 3.1. Testy Jednostkowe (Unit Tests)

- **Cel**: Weryfikacja poprawności działania pojedynczych funkcji, komponentów i modułów w izolacji.
- **Technologie**: Vitest, React Testing Library.
- **Zakres**:
  - Funkcje pomocnicze (`src/lib/utils.ts`).
  - Logika biznesowa w serwisach (`src/lib/services/*`), np. algorytm generowania terminarza, logika obliczania punktów.
  - Komponenty React (UI i logika stanu), np. walidacja formularzy, interakcje użytkownika.

### 3.2. Testy Integracyjne (Integration Tests)

- **Cel**: Sprawdzenie współpracy między różnymi modułami aplikacji.
- **Technologie**: Vitest, Supertest (dla API), Supabase (testowa baza danych).
- **Zakres**:
  - **Integracja API z Serwisami**: Testowanie punktów końcowych API (`src/pages/api/*`) w celu weryfikacji, czy poprawnie komunikują się z warstwą logiki biznesowej.
  - **Integracja Serwisów z Bazą Danych**: Sprawdzenie, czy operacje CRUD na bazie danych działają zgodnie z oczekiwaniami, w tym działanie triggerów i funkcji składowanych (np. `generate_league_schedule`).
  - **Testy Polityk RLS**: Weryfikacja, czy polityki Row Level Security w Supabase poprawnie izolują dane między użytkownikami.

### 3.3. Testy End-to-End (E2E)

- **Cel**: Symulacja rzeczywistych scenariuszy użytkowania aplikacji z perspektywy użytkownika końcowego, od interfejsu po bazę danych.
- **Technologie**: Playwright lub Cypress.
- **Zakres**: Testowanie kompletnych przepływów użytkownika, np.:
  - Rejestracja -> Logowanie -> Stworzenie ligi -> Dodanie 4 drużyn -> Wygenerowanie terminarza -> Wprowadzenie wyniku meczu -> Sprawdzenie aktualizacji tabeli.
  - Próba dostępu do ligi innego użytkownika i weryfikacja odmowy dostępu.

### 3.4. Testy Wydajnościowe

- **Cel**: Ocena, jak system zachowuje się pod obciążeniem.
- **Technologie**: k6, Artillery.
- **Zakres**:
  - Testy obciążeniowe dla API generowania terminarza (dla 8, 16, 30 drużyn).
  - Testy obciążeniowe dla API pobierania tabeli wyników dla ligi z dużą liczbą zakończonych meczów.

### 3.5. Testy Wizualnej Regresji

- **Cel**: Automatyczne wykrywanie niezamierzonych zmian w interfejsie użytkownika.
- **Technologie**: Playwright (wbudowane snapshot testing) lub Chromatic (dla Storybook).
- **Zakres**: Kluczowe komponenty UI i widoki stron.

## 4. Scenariusze Testowe dla Kluczowych Funkcjonalności

### 4.1. Tworzenie Ligi

| ID      | Scenariusz                                     | Oczekiwany Rezultat                                   | Priorytet |
| ------- | ---------------------------------------------- | ----------------------------------------------------- | --------- |
| TC-L-01 | Użytkownik tworzy ligę z poprawnymi danymi     | Liga zostaje utworzona i pojawia się na liście lig    | Wysoki    |
| TC-L-02 | Użytkownik próbuje utworzyć ligę bez nazwy     | Formularz wyświetla błąd walidacji, liga nie powstaje | Wysoki    |
| TC-L-03 | Niezalogowany użytkownik próbuje utworzyć ligę | Użytkownik jest przekierowywany na stronę logowania   | Wysoki    |

### 4.2. Generowanie Terminarza

| ID      | Scenariusz                                                           | Oczekiwany Rezultat                                                     | Priorytet |
| ------- | -------------------------------------------------------------------- | ----------------------------------------------------------------------- | --------- |
| TC-S-01 | Użytkownik generuje terminarz dla 4 drużyn                           | Terminarz (12 meczów) zostaje poprawnie wygenerowany i zapisany         | Wysoki    |
| TC-S-02 | Użytkownik generuje terminarz dla nieparzystej liczby drużyn (np. 5) | Terminarz (20 meczów) zostaje poprawnie wygenerowany (pauzy)            | Średni    |
| TC-S-03 | Użytkownik próbuje wygenerować terminarz dla mniej niż 4 drużyn      | Wyświetlany jest komunikat o błędzie, terminarz nie jest generowany     | Wysoki    |
| TC-S-04 | Ponowne generowanie terminarza dla tej samej ligi                    | Stary terminarz (tylko mecze `SCHEDULED`) zostaje usunięty, nowy dodany | Wysoki    |

### 4.3. Bezpieczeństwo (RLS)

| ID        | Scenariusz                                                   | Oczekiwany Rezultat                                              | Priorytet |
| --------- | ------------------------------------------------------------ | ---------------------------------------------------------------- | --------- |
| TC-SEC-01 | Użytkownik A próbuje wyświetlić szczegóły ligi użytkownika B | Odpowiedź API zwraca błąd 404 (lub 403), dostęp jest zablokowany | Krytyczny |
| TC-SEC-02 | Użytkownik A próbuje dodać drużynę do ligi użytkownika B     | Odpowiedź API zwraca błąd, operacja jest niemożliwa              | Krytyczny |

## 5. Środowisko Testowe

- **Środowisko lokalne**: Programiści uruchamiają testy jednostkowe i integracyjne lokalnie przed wypchnięciem zmian do repozytorium.
- **Środowisko CI/CD (GitHub Actions)**: Automatyczne uruchamianie testów jednostkowych i integracyjnych dla każdego Pull Requesta. Testy E2E uruchamiane po zmergowaniu do głównego brancha.
- **Środowisko Staging**: Dedykowany projekt Supabase i deployment na Vercel, który jest wierną kopią środowiska produkcyjnego. Na tym środowisku przeprowadzane będą testy manualne, E2E oraz wydajnościowe.
- **Baza Danych**: Każde środowisko (CI, Staging) będzie miało własną, odizolowaną instancję bazy danych Supabase, regularnie czyszczoną i zasilaną danymi testowymi.

## 6. Narzędzia do Testowania

- **Framework do testów jednostkowych i integracyjnych**: [Vitest](https://vitest.dev/)
- **Biblioteka do testowania komponentów React**: [React Testing Library](https://testing-library.com/docs/react-testing-library/intro/)
- **Framework do testów E2E**: [Playwright](https://playwright.dev/)
- **Narzędzie do testów wydajnościowych**: [k6](https://k6.io/)
- **CI/CD**: [GitHub Actions](https://github.com/features/actions)
- **Zarządzanie błędami**: [GitHub Issues](https://docs.github.com/en/issues)

## 7. Harmonogram Testów

Testowanie będzie procesem ciągłym, zintegrowanym z cyklem rozwoju oprogramowania (CI/CD).

- **Sprint Planning**: Definiowanie kryteriów akceptacji i scenariuszy testowych dla nowych historyjek użytkownika.
- **Podczas Developmentu**: Programiści piszą i uruchamiają testy jednostkowe i integracyjne dla tworzonych funkcjonalności.
- **Code Review / Pull Request**: Automatyczne uruchomienie zestawu testów (linting, unit, integration) w GitHub Actions.
- **Po Deploymencie na Staging**: Uruchomienie pełnego zestawu testów E2E oraz przeprowadzenie testów eksploracyjnych.
- **Przed Wydaniem (Release)**: Wykonanie testów regresji i testów wydajnościowych.

## 8. Kryteria Akceptacji Testów

### 8.1. Kryteria Wejścia (Rozpoczęcia Testów)

- Kod źródłowy został zmergowany i wdrożony na środowisku testowym.
- Wszystkie testy jednostkowe i integracyjne w CI/CD zakończyły się sukcesem.
- Środowisko testowe jest stabilne i dostępne.

### 8.2. Kryteria Wyjścia (Zakończenia Testów)

- 100% krytycznych i wysokich scenariuszy testowych zakończyło się sukcesem.
- Pokrycie kodu testami jednostkowymi wynosi co najmniej 80% dla logiki biznesowej.
- Nie istnieją żadne niezaadresowane błędy o priorytecie krytycznym lub wysokim.
- Wyniki testów wydajnościowych spełniają założone cele (np. generowanie terminarza < 5s).

## 9. Role i Odpowiedzialności

- **Programiści**:
  - Pisanie testów jednostkowych i integracyjnych dla swojego kodu.
  - Naprawianie błędów wykrytych na wszystkich etapach testowania.
  - Utrzymywanie i aktualizacja testów w CI/CD.
- **Inżynier QA (Rola)**:
  - Tworzenie i utrzymanie planu testów.
  - Projektowanie i implementacja testów E2E i wydajnościowych.
  - Przeprowadzanie testów manualnych i eksploracyjnych.
  - Zarządzanie procesem raportowania błędów.
- **Product Owner**:
  - Definiowanie kryteriów akceptacji.
  - Priorytetyzacja naprawy błędów.
  - Ostateczna akceptacja funkcjonalności.

## 10. Procedury Raportowania Błędów

1.  **Zgłoszenie Błędu**: Każdy znaleziony błąd musi zostać zgłoszony jako "Issue" w repozytorium GitHub projektu.
2.  **Szablon Zgłoszenia**: Zgłoszenie błędu musi zawierać:
    - **Tytuł**: Krótki, zwięzły opis problemu.
    - **Środowisko**: Gdzie błąd wystąpił (np. local, staging, prod).
    - **Kroki do odtworzenia**: Dokładna, ponumerowana lista kroków potrzebnych do odtworzenia błędu.
    - **Obserwowany rezultat**: Co się stało.
    - **Oczekiwany rezultat**: Co powinno się stać.
    - **Dodatkowe informacje**: Zrzuty ekranu, logi z konsoli, nagrania wideo.
3.  **Triage Błędu**: Product Owner i zespół deweloperski oceniają błąd, przypisując mu priorytet (Krytyczny, Wysoki, Średni, Niski) i etykietę (np. `bug`, `ui`, `backend`).
4.  **Naprawa i Weryfikacja**: Programista naprawia błąd w osobnym branchu. Po zmergowaniu na środowisko staging, QA weryfikuje, czy błąd został poprawnie naprawiony, a następnie zamyka zgłoszenie.
