<conversation_summary>
<decisions>

1.  **Dashboard as a Landing Page**: Po zalogowaniu użytkownik trafia na Dashboard, który zawiera listę jego lig oraz sekcję "Nadchodzące mecze" (oznaczoną jako "coming soon").
2.  **League Details View**: Strona szczegółów ligi (`/leagues/{id}`) będzie zorganizowana przy użyciu zakładek (Tabs) dla "Drużyn", "Terminarza" i "Tabeli".
3.  **UI for CRUD**: Operacje tworzenia i edycji (ligi, drużyny) będą realizowane w oknach modalnych (`Dialog`). Usuwanie drużyn będzie wymagało potwierdzenia w `AlertDialog`.
4.  **Loading & Empty States**: Do obsługi stanów ładowania zostanie użyty komponent `Skeleton` z animacją `pulse`. Puste stany będą komunikowane za pomocą tekstowych wiadomości z wezwaniem do działania (CTA).
5.  **Error Handling & Notifications**: Odpowiedzi API będą komunikowane za pomocą komponentu `Toast` (sukces - zielony, błąd klienta - czerwony, błąd serwera - żółty). Błąd `401 Unauthorized` spowoduje przekierowanie na stronę logowania. Błędy walidacji formularzy będą wyświetlane pod polem input z czerwoną ramką.
6.  **Realtime Updates**: Funkcjonalność aktualizacji w czasie rzeczywistym (Supabase Realtime) zostaje odłożona na okres po MVP. Dane będą odświeżane ręcznie po każdej mutacji.
7.  **Form Validation**: Walidacja formularzy po stronie klienta zostanie zaimplementowana przy użyciu biblioteki `Zod`.
8.  **Responsiveness**: Aplikacja będzie tworzona w podejściu "desktop-first", a responsywność dla urządzeń mobilnych będzie zapewniona przez klasy pomocnicze Tailwind CSS.
9.  **Dark/Light Mode**: Aplikacja będzie wspierać tryb jasny i ciemny, z możliwością ręcznego przełączenia przez użytkownika w nagłówku. Wybór zostanie zapamiętany.
10. **Pagination**: Paginacja dla list drużyn i meczów zostaje pominięta w MVP z założeniem, że listy nie będą zbyt długie.
11. **Match Result Input**: Wprowadzanie wyniku meczu będzie realizowane za pomocą dwóch pól `Select` (dla gospodarza i gościa) z dynamiczną logiką ograniczającą niemożliwe kombinacje wyników.
12. **Team Logos**: Funkcjonalność dodawania logo drużyny jako URL zostanie zaimplementowana w MVP, włącznie z podglądem obrazu w formularzu.
13. **State Management**: Do zarządzania stanem serwera zostanie wykorzystana biblioteka TanStack Query.
    </decisions>
    <matched_recommendations>
14. **UI Library**: Wykorzystanie biblioteki komponentów Shadcn/ui do budowy spójnego interfejsu (Card, Dialog, Tabs, Table, Toast, Select, itp.).
15. **Dashboard Structure**: Zastosowanie siatki kart (Grid of Cards) do prezentacji listy lig na dashboardzie dla lepszej wizualizacji i interaktywności.
16. **Global Header**: Implementacja globalnego nagłówka zawierającego logo, przełącznik motywu oraz menu użytkownika (DropdownMenu) z opcją wylogowania.
17. **League Details Header**: Umieszczenie statycznego nagłówka na stronie szczegółów ligi (nad zakładkami) z nazwą ligi i sezonem w celu zachowania kontekstu.
18. **Team Deletion Flow**: Użycie komponentu `AlertDialog` w celu uzyskania jawnego potwierdzenia od użytkownika przed usunięciem drużyny, co zapobiega przypadkowym akcjom.
19. **Mobile Tables**: Adaptacja tabel na urządzeniach mobilnych do układu "karta na wiersz" (card per row) w celu poprawy czytelności na małych ekranach.
20. **Client-Side State Management**: Wykorzystanie TanStack Query (React Query) do uproszczenia logiki pobierania, buforowania i odświeżania danych z API.
21. **Accessibility (a11y)**: Zapewnienie zgodności z podstawowymi zasadami dostępności od samego początku: nawigacja klawiaturą, stany `:focus`, semantyczny HTML i etykietowanie formularzy.
    </matched_recommendations>
    <ui_architecture_planning_summary>

### a. Główne wymagania dotyczące architektury UI

Architektura UI będzie oparta na stacku technologicznym Astro z wyspami React dla interaktywnych komponentów. Do budowy interfejsu zostanie wykorzystana biblioteka komponentów **Shadcn/ui** oparta na Tailwind CSS, co zapewni spójność wizualną i dostęp do gotowych wzorców. Aplikacja będzie wspierać **tryb jasny i ciemny** z możliwością przełączania przez użytkownika. Zarządzanie stanem serwera (pobieranie, buforowanie, mutacje danych) zostanie powierzone bibliotece **TanStack Query**. Walidacja formularzy po stronie klienta będzie realizowana za pomocą **Zod**.

### b. Kluczowe widoki, ekrany i przepływy użytkownika

- **Widoki publiczne**: Prosty Landing Page z informacjami o aplikacji oraz osobne strony z formularzami logowania (`/login`) i rejestracji (`/register`).
- **Dashboard (`/dashboard`)**: Główny ekran po zalogowaniu. Będzie zawierał siatkę kart z ligami użytkownika oraz kartę zastępczą (placeholder) dla przyszłej funkcjonalności "Nadchodzące mecze".
- **Szczegóły Ligi (`/leagues/{id}`)**: Centralny widok zarządzania ligą. Składa się z nagłówka (nazwa ligi i sezon) oraz trzech zakładek:
  - **Drużyny**: Lista drużyn z opcjami CRUD (dodawanie w modalu, edycja w modalu, usuwanie z potwierdzeniem).
  - **Terminarz**: Tabela z listą meczów, pogrupowanych według rund. Zawiera przycisk do generowania terminarza (nieaktywny, jeśli jest mniej niż 4 drużyny) oraz przyciski do dodawania wyników.
  - **Tabela**: Widok z aktualną tabelą ligową.
- **Globalna nawigacja**: Aplikacja będzie posiadać stały nagłówek z logo, przełącznikiem motywu oraz menu użytkownika ((awatar jeżeli istnieje), email, przycisk wylogowania).

### c. Strategia integracji z API i zarządzania stanem

- **Zarządzanie stanem**: TanStack Query będzie głównym narzędziem do zarządzania cyklem życia danych z API. Zapewni obsługę stanów ładowania (wizualizowanych przez `Skeleton`), błędów oraz automatyczne odświeżanie danych po pomyślnych mutacjach (np. odświeżenie listy drużyn po dodaniu nowej).
- **Uwierzytelnianie**: Astro middleware będzie odpowiedzialne za sprawdzanie tokena JWT w ciasteczkach i ochronę tras. W przypadku braku autoryzacji (`401`), aplikacja automatycznie przekieruje użytkownika do strony logowania.
- **Obsługa błędów**: Błędy API będą komunikowane za pomocą globalnych powiadomień `Toast`. Błędy walidacji formularzy będą wyświetlane bezpośrednio przy odpowiednich polach, poprawiając doświadczenie użytkownika.

### d. Kwestie dotyczące responsywności, dostępności i bezpieczeństwa

- **Responsywność (RWD)**: Projekt UI będzie realizowany w podejściu "desktop-first". Widoki tabelaryczne na urządzeniach mobilnych zostaną przekształcone w bardziej czytelny układ kart.
- **Dostępność (a11y)**: Od początku projektu zostanie położony nacisk na dostępność: pełna obsługa za pomocą klawiatury, wyraźne stany `:focus` dla elementów interaktywnych, stosowanie semantycznych znaczników HTML i poprawne etykietowanie pól formularzy.
- **Bezpieczeństwo**: Uwierzytelnianie oparte na tokenach JWT przechowywanych w bezpiecznych ciasteczkach (`httpOnly`) i weryfikowanych po stronie serwera (w middleware) stanowi podstawę bezpieczeństwa aplikacji po stronie UI.

</ui_architecture_planning_summary>
<unresolved_issues>
Brak zidentyfikowanych nierozwiązanych kwestii na tym etapie planowania. Wszystkie poruszone tematy zostały omówione i zakończone decyzją.
</unresolved_issues>
</conversation_summary>
