# Przewodnik Uwierzytelniania dla Aplikacji Mobilnej (Bearer Token Authentication)

> ⚠️ **PLANNED FEATURE - NOT YET IMPLEMENTED**
>
> This document describes a feature that is **planned for v0.3.0** but **not yet implemented**.
> The backend endpoints, middleware modifications, and rate limiting described below **do not exist** in the current codebase.
>
> For implementation status, see: `docs/planning/v0.3.0-mobile-auth-plan.md`

Ten dokument opisuje, jak zintegrować zewnętrzną aplikację mobilną (np. napisaną w DART/Flutter) z systemem uwierzytelniania GameGrid API.

**Architektura:** Email/Password → JWT Tokens → Bearer Authentication (NIE OAuth)

**Ograniczenia:** API umożliwia **jedynie logowanie** istniejących użytkowników. Proces rejestracji musi odbywać się za pośrednictwem aplikacji webowej.

## 1. Założenia i Wymagania po Stronie Backendu

Przed przystąpieniem do integracji, backend musi spełniać następujące warunki:

1.  **Dedykowany Endpoint**: Musi istnieć endpoint `POST /api/auth/externalLogin` przeznaczony wyłącznie dla klientów zewnętrznych.
2.  **Obsługa Tokenów Bearer**: Middleware aplikacji (`src/middleware/index.ts`) musi być dostosowane do weryfikacji tokenów JWT przesyłanych w nagłówku `Authorization: Bearer <token>`, a nie tylko sesji opartych na ciasteczkach.
3.  **Rate Limiting (Krytyczne)**: Endpoint logowania **musi** być chroniony mechanizmem ograniczania liczby żądań (rate limiting) na podstawie adresu IP. Jest to kluczowe zabezpieczenie przed atakami typu brute-force. Przekroczenie limitu powinno skutkować odpowiedzią z kodem `429 Too Many Requests`.

## 2. Bezpieczeństwo: Klucz API

Aby uniemożliwić nieautoryzowany dostęp i ataki na punkt końcowy logowania, dostęp do niego musi być chroniony za pomocą statycznego **klucza API**. Aplikacja mobilna musi dołączyć ten klucz w nagłówku każdego żądania.

### Kroki implementacji:

1.  **Wygeneruj bezpieczny klucz API**: Użyj generatora UUID lub innego narzędzia do stworzenia silnego, losowego ciągu znaków.
2.  **Przechowuj klucz bezpiecznie**:
    *   **W aplikacji mobilnej**: Zapisz klucz jako zmienną środowiskową (np. `flutter_dotenv`).
    *   **Na backendzie**: Zapisz klucz jako zmienną środowiskową na serwerze (np. `MOBILE_API_KEY` w pliku `.env`).
3.  **Wysyłaj klucz w nagłówku**: Aplikacja mobilna musi dodawać nagłówek `X-API-Key` do każdego żądania wysyłanego do `/api/auth/externalLogin`.
4.  **Weryfikuj klucz na backendzie**: Endpoint musi weryfikować `X-API-Key`. W przypadku błędu, zwróć `401 Unauthorized`.

### Rekomendacje dodatkowe:

*   **Rotacja Klucza API**:
    - **Interval produkcyjny**: Co 6 miesięcy (obowiązkowe)
    - **Maksymalny okres**: 12 miesięcy (po tym czasie klucz musi być wymieniony)
    - **Harmonogram**: Planuj rotację w Q2 i Q4 każdego roku
    - **Alert**: Ustaw przypomnienie 30 dni przed planowaną rotacją
*   **Procedura rotacji klucza (dual-key transition):**
    1. Wygeneruj nowy klucz API (np. `MOBILE_API_KEY_V2`)
    2. Zaktualizuj backend do akceptowania OBUKLUCZE (stary i nowy):
       ```typescript
       const validKeys = [
         process.env.MOBILE_API_KEY,     // Old key (deprecated)
         process.env.MOBILE_API_KEY_V2,  // New key (active)
       ];
       const isValidKey = validKeys.includes(requestApiKey);
       ```
    3. Wydaj nową wersję aplikacji mobilnej z nowym kluczem
    4. **Okres przejściowy: 30-60 dni** (uwzględnia app store review + user updates):
       - iOS App Store: 1-7 dni review
       - Google Play: 1-3 dni review
       - User adoption: ~2-4 tygodnie (80% updates)
    5. Monitoruj użycie starego klucza (logging):
       ```typescript
       if (requestApiKey === process.env.MOBILE_API_KEY) {
         console.warn('[API Key] Deprecated key used', { ip, userAgent });
       }
       ```
    6. Po 30-60 dniach: usuń stary klucz z backend validation
    7. Opcjonalnie: Force update dla pozostałych ~20% użytkowników

## 3. Proces Uwierzytelniania

### Krok 1: Logowanie użytkownika

*   **Endpoint**: `POST /api/auth/externalLogin`
*   **Nagłówki**:
    *   `Content-Type: application/json`
    *   `X-API-Key: <Twój-Klucz-API>`
*   **Ciało żądania (Body)**:

    ```json
    {
      "email": "user@example.com",
      "password": "secret-password"
    }
    ```

*   **Odpowiedź (Sukces `200 OK`)**:
    Serwer zwraca obiekt sesji. Aplikacja mobilna musi bezpiecznie przechować `access_token` oraz `refresh_token` (np. używając `flutter_secure_storage`).

    ```json
    {
      "user": { ... },
      "session": {
        "access_token": "ey...",
        "refresh_token": "az...",
        "expires_in": 3600,
        ...
      }
    }
    ```

### Krok 2: Dostęp do chronionych zasobów

Aplikacja dołącza `access_token` jako token okaziciela (`Bearer Token`) do nagłówka `Authorization` przy każdym żądaniu do chronionych zasobów.

*   **Przykład**: `GET /api/leagues`
*   **Nagłówki**: `Authorization: Bearer <access_token>`

### Krok 3: Odświeżanie sesji

Gdy `access_token` wygaśnie (domyślnie po 1 godzinie), aplikacja mobilna używa `refresh_token` do uzyskania nowej pary tokenów.

**Supabase token expiration:**
- `access_token`: 1 godzina (3600 sekund)
- `refresh_token`: 7 dni (604800 sekund)

**Implementacja odświeżania:**
```dart
// Przykład w Dart/Flutter
Future<void> refreshSession(String refreshToken) async {
  final response = await supabase.auth.refreshSession(refreshToken);
  // Zapisz nowe tokeny w bezpiecznym storage
  await secureStorage.write(key: 'access_token', value: response.session!.accessToken);
  await secureStorage.write(key: 'refresh_token', value: response.session!.refreshToken);
}
```

**Best practices:**
- Implementuj automatyczne odświeżanie tokenu przy otrzymaniu odpowiedzi `401 Unauthorized`
- Odśwież token proaktywnie przed jego wygaśnięciem (np. 5 minut przed `expires_in`)

### Krok 4: Wylogowanie

*   **Endpoint**: `POST /api/auth/logout`
*   **Nagłówki**: `Authorization: Bearer <access_token>`
*   **Działanie**: Serwer unieważnia sesję, a aplikacja mobilna usuwa tokeny.

## 4. Obsługa Błędów

Aplikacja mobilna musi być przygotowana na obsługę następujących kodów odpowiedzi HTTP:

### Endpoint `/api/auth/externalLogin`

*   **`400 Bad Request`**: Wysłano niekompletne lub nieprawidłowo sformatowane dane. Ciało odpowiedzi powinno zawierać szczegóły błędu walidacji.
    *   *Przyczyna*: Brak pola `email` lub `password`, nieprawidłowy format emaila.
*   **`401 Unauthorized`**: Uwierzytelnienie nie powiodło się.
    *   *Przyczyna*: Nieprawidłowy `X-API-Key`, błędny `email` lub `password`.
*   **`429 Too Many Requests`**: Przekroczono dozwoloną liczbę prób logowania w danym czasie.
    *   *Przyczyna*: Działanie mechanizmu Rate Limiting. Aplikacja powinna zablokować możliwość ponownej próby na określony czas (sprawdź nagłówek `Retry-After` jeśli dostępny).
*   **`500 Internal Server Error`**: Wystąpił nieoczekiwany błąd po stronie serwera.
    *   *Przyczyna*: Problem z połączeniem do bazy danych, błąd w logice biznesowej.

### Chronione endpointy (z Bearer token)

*   **`401 Unauthorized`**: Token wygasł lub jest nieprawidłowy.
    *   *Akcja*: Spróbuj odświeżyć token używając `refresh_token`. Jeśli refresh token również jest nieprawidłowy, wyloguj użytkownika.
*   **`403 Forbidden`**: Użytkownik nie ma uprawnień do danego zasobu.
    *   *Przyczyna*: RLS (Row-Level Security) policies w Supabase zablokowały dostęp.

## 5. Bezpieczeństwo - CORS

Backend musi mieć skonfigurowane odpowiednie nagłówki CORS dla aplikacji mobilnej.

**Wymagane nagłówki:**
```http
Access-Control-Allow-Origin: *
Access-Control-Allow-Methods: GET, POST, PATCH, DELETE, OPTIONS
Access-Control-Allow-Headers: Content-Type, Authorization, X-API-Key
Access-Control-Max-Age: 86400
```

**⚠️ VERIFICATION REQUIRED:**

Netlify **should** handle CORS automatically for Astro API routes, but this MUST be tested:

1. **Test Setup:**
   ```dart
   // Flutter test from actual device/emulator
   final response = await http.post(
     Uri.parse('https://yourdomain.netlify.app/api/auth/externalLogin'),
     headers: {
       'Content-Type': 'application/json',
       'X-API-Key': apiKey,
     },
     body: jsonEncode({'email': 'test@test.com', 'password': 'test'}),
   );
   ```

2. **Expected Behavior:**
   - ✅ Response should succeed (200/401, NOT 0/network error)
   - ✅ No CORS errors in logs
   - ✅ Response headers include `access-control-allow-origin: *`

3. **If CORS fails:**

   **Option A: Netlify Headers (netlify.toml)**
   ```toml
   [[headers]]
     for = "/api/*"
     [headers.values]
       Access-Control-Allow-Origin = "*"
       Access-Control-Allow-Methods = "GET, POST, PATCH, DELETE, OPTIONS"
       Access-Control-Allow-Headers = "Content-Type, Authorization, X-API-Key"
       Access-Control-Max-Age = "86400"
   ```

   **Option B: Middleware CORS (src/middleware/index.ts)**
   ```typescript
   export const onRequest = async (context, next) => {
     // Handle preflight OPTIONS request
     if (context.request.method === 'OPTIONS') {
       return new Response(null, {
         status: 204,
         headers: {
           'Access-Control-Allow-Origin': '*',
           'Access-Control-Allow-Methods': 'GET, POST, PATCH, DELETE, OPTIONS',
           'Access-Control-Allow-Headers': 'Content-Type, Authorization, X-API-Key',
           'Access-Control-Max-Age': '86400',
         },
       });
     }

     const response = await next();

     // Add CORS headers to all responses
     response.headers.set('Access-Control-Allow-Origin', '*');
     return response;
   };
   ```

4. **Testing Checklist:**
   - [ ] Test from Android emulator
   - [ ] Test from iOS simulator
   - [ ] Test from actual devices
   - [ ] Test preflight OPTIONS requests
   - [ ] Verify all endpoints (/api/auth/*, /api/leagues/*)

**Production Note:**
For mobile apps, `Access-Control-Allow-Origin: *` is acceptable since:
- Mobile apps don't run in browser (no cross-origin security model)
- API key + rate limiting provide sufficient protection
- Native HTTP clients don't enforce CORS

## 6. Monitoring i Logging

**Zalecane zdarzenia do logowania:**
- Nieudane próby logowania (błędny email/hasło)
- Przekroczenie limitu rate limiting
- Użycie nieprawidłowego `X-API-Key`
- Wygaśnięte refresh tokeny

**Narzędzia:** Sentry (planowane w projekcie według CLAUDE.md)

## Podsumowanie Endpointów

| Akcja       | Metoda      | Endpoint                   | Wymagany `X-API-Key`? | Wymagany `Authorization`? | Ciało (Body)                                |
|-------------|-------------|----------------------------|-----------------------|---------------------------|---------------------------------------------|
| Logowanie   | POST        | `/api/auth/externalLogin`  | ✅ Tak                | ❌ Nie                    | `{ "email": "...", "password": "..." }`     |
| Wylogowanie | POST        | `/api/auth/logout`         | ❌ Nie                | ✅ Tak                    | -                                           |
| Zasoby      | GET/POST... | `/api/leagues/*`           | ❌ Nie                | ✅ Tak                    | Zależne od zasobu                           |
