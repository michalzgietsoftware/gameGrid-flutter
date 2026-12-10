# Specyfikacja Techniczna Modułu Autentykacji - GameGrid

**Wersja:** 1.0
**Data:** 2025-10-16
**Autor:** Gemini

## 1. Wprowadzenie

Niniejszy dokument opisuje architekturę i szczegóły implementacyjne modułu autentykacji dla aplikacji GameGrid. Rozwiązanie bazuje na wymaganiach zdefiniowanych w `.ai/prd.md` (User Story #6, #7, #8) oraz stosie technologicznym opisanym w `.ai/tech-stack.md`. Celem jest wdrożenie bezpiecznego i spójnego systemu rejestracji, logowania, wylogowywania i odzyskiwania hasła z wykorzystaniem Supabase Auth.

## 2. Architektura Interfejsu Użytkownika (Frontend)

### 2.1. Strony (Astro)

Zostaną utworzone następujące nowe strony w katalogu `src/pages/`:

- **`login.astro`**: Strona logowania.
  - Będzie renderować komponent React `LoginForm.tsx`.
  - Dostępna publicznie dla niezalogowanych użytkowników. Zalogowani użytkownicy próbujący uzyskać dostęp do tej strony zostaną przekierowani na `/dashboard`.
- **`register.astro`**: Strona rejestracji.
  - Będzie renderować komponent React `RegisterForm.tsx`.
  - Dostępna publicznie. Zalogowani użytkownicy zostaną przekierowani na `/dashboard`.
- **`reset-password.astro`**: Strona do inicjowania procesu odzyskiwania hasła.
  - Będzie renderować komponent React `ResetPasswordForm.tsx`.
- **`update-password.astro`**: Strona, na którą użytkownik jest przekierowywany z maila w celu ustawienia nowego hasła.
  - Będzie renderować komponent `UpdatePasswordForm.tsx`.

### 2.2. Layout (`src/layouts/Layout.astro`)

Do implementacji w ramach zadania:

1.  **Modyfikacja `Layout.astro`**:
    - Layout powinien przyjmować props `showHeader?: boolean` (domyślnie `true`).
    - Na podstawie tego propa, layout będzie warunkowo renderował komponent nagłówka.
    - Strona `index.astro` powinna przekazywać `showHeader={false}`, aby uniknąć duplikacji przycisków akcji, które znajdują się w `HeroSection`.

2.  **Utworzenie `TopBar.astro`**:
    - Należy utworzyć nowy komponent `src/components/layout/TopBar.astro`.
    - Komponent ten będzie renderował `<header>` z logo oraz nawigacją.
    - Nawigacja powinna dynamicznie renderować linki w zależności od stanu sesji (`Astro.locals.session`):
      - **Stan niezalogowany (non-auth):** Przyciski/linki "Zaloguj się" (`/login`) i "Zarejestruj się" (`/register`).
      - **Stan zalogowany (auth):** Nazwa użytkownika (lub email) oraz przycisk "Wyloguj" w formie formularza POST kierującego na endpoint `/api/auth/logout`.

Logika sprawdzająca sesję będzie realizowana po stronie serwera wewnątrz komponentu `TopBar.astro`.

### 2.3. Komponenty (React)

W katalogu `src/components/` zostanie utworzony nowy podkatalog `auth/` zawierający interaktywne formularze.

- **`LoginForm.tsx`**
  - **Stan:** `email`, `password`, `error`, `isLoading`.
  - **Logika:**
    - Obsługa wprowadzania danych w polach formularza.
    - Wysyłanie żądania `POST` na `/api/auth/login` po submicie.
    - Obsługa odpowiedzi: w przypadku sukcesu, przekierowanie na `/dashboard` (`window.location.href`). W przypadku błędu, wyświetlenie komunikatu w komponencie.
  - **Walidacja (Client-Side):**
    - Email: wymagany, poprawny format.
    - Hasło: wymagane, minimum 8 znaków.

- **`RegisterForm.tsx`**
  - **Stan:** `email`, `password`, `confirmPassword`, `error`, `isLoading`, `isSuccess`.
  - **Logika:**
    - Wysyłanie żądania `POST` na `/api/auth/register`.
    - Po pomyślnej rejestracji, formularz jest ukrywany, a na jego miejscu pojawia się komunikat z prośbą o weryfikację adresu email.
  - **Walidacja (Client-Side):**
    - Email: wymagany, poprawny format.
    - Hasło: wymagane, min. 8 znaków, zgodność z `confirmPassword`.

- **`ResetPasswordForm.tsx`**
  - **Stan:** `email`, `error`, `isLoading`, `isSuccess`.
  - **Logika:**
    - Wysyłanie `POST` na `/api/auth/reset-password`.
    - Po sukcesie, wyświetlenie komunikatu o wysłaniu linku do resetu hasła.

- **`UpdatePasswordForm.tsx`**
  - **Stan:** `password`, `confirmPassword`, `error`, `isLoading`, `isSuccess`.
  - **Logika:**
    - Ten komponent będzie obsługiwał zmianę hasła po kliknięciu w link. Supabase Auth dodaje token do URL, który musi zostać obsłużony. Logika komponentu będzie współpracować z Supabase client-side API w celu zakończenia procesu.
    - Po pomyślnej zmianie hasła, użytkownik jest informowany i przekierowywany na stronę logowania.

### 2.4. Scenariusze i obsługa błędów

- **Błędne dane logowania:** Komunikat "Nieprawidłowy email lub hasło." pod formularzem.
- **Użytkownik już istnieje:** Komunikat "Użytkownik o podanym adresie email już istnieje." pod formularzem rejestracji.
- **Błędy walidacji:** Komunikaty pod odpowiednimi polami formularza (np. "Hasła nie są zgodne").
- **Błędy serwera (5xx):** Ogólny komunikat "Wystąpił nieoczekiwany błąd. Spróbuj ponownie później."

## 3. Logika Backendowa

### 3.1. Struktura Endpointów API

Wszystkie endpointy związane z autentykacją znajdą się w `src/pages/api/auth/`. Zgodnie z architekturą, będą to pliki `.ts` eksportujące funkcje dla metod HTTP (`POST`, `GET`). Każdy plik musi zawierać `export const prerender = false;`.

- **`POST /api/auth/register.ts`**
  - **Przeznaczenie:** Rejestracja nowego użytkownika.
  - **Request Body:** `CreateUserCommand { email: string; password: string; }`
  - **Walidacja:** Użycie Zod do walidacji `email` i `password`.
  - **Logika:**
    1.  Walidacja danych wejściowych.
    2.  Wywołanie `supabase.auth.signUp()` z `email` i `password`.
    3.  Supabase automatycznie wyśle email weryfikacyjny.
  - **Odpowiedzi:**
    - `201 Created`: Sukces.
    - `400 Bad Request`: Błąd walidacji.
    - `409 Conflict`: Użytkownik już istnieje.
    - `500 Internal Server Error`: Błąd Supabase.

- **`POST /api/auth/login.ts`**
  - **Przeznaczenie:** Logowanie użytkownika.
  - **Request Body:** `LoginUserCommand { email: string; password: string; }`
  - **Walidacja:** Zod.
  - **Logika:**
    1.  Walidacja danych.
    2.  Wywołanie `supabase.auth.signInWithPassword()`.
    3.  W przypadku sukcesu, Supabase ustawia ciasteczka sesji w odpowiedzi. Astro automatycznie je przekaże do klienta.
  - **Odpowiedzi:**
    - `200 OK`: Zalogowano pomyślnie.
    - `400 Bad Request`: Błąd walidacji.
    - `401 Unauthorized`: Błędne dane logowania.
    - `500 Internal Server Error`: Błąd Supabase.

- **`POST /api/auth/logout.ts`**
  - **Przeznaczenie:** Wylogowanie użytkownika.
  - **Logika:**
    1.  Wywołanie `supabase.auth.signOut()`.
    2.  Przekierowanie użytkownika na stronę główną (`/`).
  - **Odpowiedzi:**
    - `302 Found` (Redirect).

- **`GET /api/auth/callback.ts`**
  - **Przeznaczenie:** Endpoint obsługujący callback od Supabase po kliknięciu linku weryfikacyjnego.
  - **Logika:**
    1.  Wywołanie `supabase.auth.exchangeCodeForSession()` z kodem z parametrów URL.
    2.  Przekierowanie użytkownika na `/dashboard` po pomyślnej weryfikacji.

- **`POST /api/auth/reset-password.ts`**
  - **Przeznaczenie:** Inicjacja resetu hasła.
  - **Request Body:** `ResetPasswordCommand { email: string; }`
  - **Logika:**
    1.  Wywołanie `supabase.auth.resetPasswordForEmail()`.
    2.  Wysłanie `200 OK` niezależnie od tego, czy email istnieje w bazie, aby zapobiec wyliczeniu użytkowników.

### 3.2. Middleware (`src/middleware/index.ts`)

Istniejący middleware będzie kluczowy. Jego zadaniem jest:

1.  Tworzenie klienta Supabase dla każdego żądania.
2.  Pobieranie sesji na podstawie ciasteczek z requestu.
3.  Dołączanie `supabase` i `session` do `Astro.locals`, co udostępnia je w kontekście żądania (w layoutach, stronach i endpointach API).

### 3.3. Ochrona Stron (Server-Side)

Strony wymagające autentykacji (np. `dashboard.astro`) będą miały na początku bloku `---` logikę sprawdzającą sesję:

```astro
---
import Layout from "@/layouts/Layout.astro";

const { session, supabase } = Astro.locals;
if (!session) {
  return Astro.redirect("/login");
}
---

<Layout title="Dashboard">
  <!-- Content for logged-in users -->
</Layout>
```

## 4. System Autentykacji (Supabase Auth)

- **Konfiguracja:**
  - W ustawieniach projektu Supabase należy zweryfikować konfigurację szablonów emaili (weryfikacja, reset hasła). Na ten moment pozostaną one w domyślnym języku angielskim.
  - Należy podać URL strony (`Site URL`) oraz dodatkowe URL-e przekierowań (np. `http://localhost:3000/update-password` dla resetu hasła).
- **RLS (Row Level Security):**
  - Istniejące migracje tymczasowo wyłączające RLS (`temporary_disable_rls_for_mvp.sql`) będą musiały zostać docelowo usunięte.
  - Należy przywrócić polityki RLS, które ograniczają dostęp do danych tylko dla zalogowanych i autoryzowanych użytkowników (`auth.uid() = user_id`).
  - Stała `TEST_USER_ID` zostanie usunięta, a wszystkie odwołania do niej zastąpione przez `session.user.id`.
- **Zmienne środowiskowe:**
  - Aplikacja będzie korzystać ze zmiennych `PUBLIC_SUPABASE_URL` i `PUBLIC_SUPABASE_ANON_KEY` z pliku `.env`.
