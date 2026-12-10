# Podsumowanie E2E Test Teardown

Ten dokument podsumowuje mechanizm automatycznego czyszczenia danych po testach E2E.

## 1. Problem: Dane testowe nie były usuwane

Początkowo, dane tworzone podczas testów E2E (np. ligi) nie były automatycznie usuwane z bazy danych. Główne przyczyny to:

- **Problem z CSRF**: Wbudowana ochrona w Astro blokowała żądania `DELETE` wysyłane przez Playwright, zwracając błąd `403 Forbidden`.
- **Błędy w konfiguracji**: Proces "teardown" (sprzątania) czasami w ogóle się nie uruchamiał z powodu złej konfiguracji zależności projektów w `playwright.config.ts` lub używania flagi `--no-deps`.

## 2. Rozwiązanie: Bezpośrednie usuwanie z bazy danych

Wdrożono nowy, niezawodny mechanizm "teardown", który omija problem z CSRF:

- **Bezpośrednie połączenie z bazą**: Nowy skrypt `e2e/global.teardown-direct-db.ts` łączy się bezpośrednio z Supabase przy użyciu `service_role_key`.
- **Ominięcie API**: Usuwanie danych odbywa się za pomocą zapytań SQL, co całkowicie omija warstwę API i jej zabezpieczenia CSRF.
- **Automatyzacja**: Proces jest w pełni zautomatyzowany i uruchamia się po każdej sesji testowej dzięki poprawnej konfiguracji w `playwright.config.ts`.

## 3. Jak to działa?

1.  **Śledzenie danych**: Gdy test E2E tworzy nową ligę, jej ID jest zapisywane w pliku `playwright/.cleanup/test-data.json`.
2.  **Uruchomienie Teardown**: Po zakończeniu wszystkich testów, Playwright automatycznie uruchamia projekt `cleanup`.
3.  **Połączenie z bazą**: Skrypt `global.teardown-direct-db.ts` odczytuje ID lig z pliku śledzenia i łączy się z bazą danych Supabase.
4.  **Usuwanie danych**: Skrypt usuwa wszystkie śledzone ligi bezpośrednio z bazy. Dzięki `ON DELETE CASCADE`, usuwane są również wszystkie powiązane dane (drużyny, mecze).
5.  **Czysty stan**: Baza danych wraca do czystego stanu, gotowa na kolejną sesję testową.

## 4. Użycie

Aby skorzystać z mechanizmu teardown, wystarczy uruchomić testy standardową komendą:

```bash
# Uruchamia pełny cykl: setup -> testy -> cleanup
npm run test:e2e
```

### Wymagania konfiguracyjne

Upewnij się, że plik `.env.test` istnieje i zawiera następujące zmienne:

```
SUPABASE_URL="https://<your-project-ref>.supabase.co"
SUPABASE_KEY="<your-service-role-key>"
E2E_USERNAME="test@example.com"
E2E_PASSWORD="TestPassword123!"
BASE_URL="http://localhost:3000"
```

Klucz `SUPABASE_KEY` znajdziesz w panelu Supabase w `Settings > API`.

## 5. Troubleshooting (Rozwiązywanie problemów)

Jeśli dane testowe wciąż pozostają w bazie danych, sprawdź poniższe punkty:

- **Czy teardown się uruchomił?**
  - W logach z testów poszukaj sekcji `========== GLOBAL TEARDOWN: Direct Database Cleanup ==========`.
  - Upewnij się, że nie uruchamiasz testów z flagą `--no-deps`.

- **Problem z poświadczeniami Supabase:**
  - Sprawdź, czy plik `.env.test` zawiera poprawne `SUPABASE_URL` i `SUPABASE_KEY`.
  - Błąd "Supabase credentials not configured" wskazuje na brak tych zmiennych.

- **Błędy podczas usuwania:**
  - Błąd "Error deleting league" może oznaczać, że `service_role_key` jest nieprawidłowy lub polityki RLS w Supabase blokują operację `DELETE`.

- **Brak pliku autoryzacji `user.json`:**
  - Jeśli brakuje pliku `playwright/.auth/user.json` lub jest on przestarzały, uruchom ponownie proces setupu:
    ```bash
    npx playwright test --project setup
    ```
