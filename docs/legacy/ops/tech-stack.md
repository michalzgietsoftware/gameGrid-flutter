# Tech Stack - League Admin (GameGrid)

## Frontend

### Framework

- **Astro 5** - Meta-framework dla budowy nowoczesnych aplikacji webowych
- **React 19** - Biblioteka UI dla komponentów interaktywnych

### Języki i Narzędzia

- **TypeScript 5** - Typowany JavaScript dla bezpieczniejszego kodu

### Styling

- **Tailwind CSS 4** - Utility-first CSS framework
- **Shadcn/ui** - Kolekcja komponentów UI zbudowanych na Radix UI i Tailwind CSS

## Backend i Baza Danych

### Platform

- **Supabase** - Backend-as-a-Service obejmujący:
  - **PostgreSQL** - Relacyjna baza danych
  - **Supabase Auth** - Uwierzytelnianie i autoryzacja (email/hasło)
  - **Row Level Security (RLS)** - Polityki bezpieczeństwa na poziomie bazy danych
  - **Supabase Realtime** - Opcjonalne real-time updates (post-MVP)
  - **Supabase Edge Functions** - Serverless functions (jeśli potrzebne)

## Hosting

### Frontend

- **Netlify**
  - Deploy automatyczny z GitHub
  - Preview deployments dla PR
  - SSL/HTTPS out-of-the-box

### Backend

- **Netlify**

## Monitoring i Analityka

### Error Tracking

- **Sentry** - Frontend i backend error tracking
  - Free tier: 5k events/miesiąc

### Analytics

- **Netlify Analytics** - Web Vitals, performance metrics

### Database Monitoring

- **Supabase Dashboard** - Database metrics, API logs, real-time monitoring

## Testowanie

### Testy Jednostkowe i Integracyjne

- **Vitest** - Szybki framework testowy dla Vite/Astro
  - Testy logiki biznesowej w serwisach
  - Testy funkcji pomocniczych
  - Testy integracyjne API z bazą danych
- **React Testing Library** - Testowanie komponentów React
  - Testy walidacji formularzy
  - Testy interakcji użytkownika
  - Testy logiki stanu komponentów

### Testy End-to-End

- **Playwright** - Automatyczne testy E2E
  - Symulacja pełnych przepływów użytkownika
  - Testy bezpieczeństwa (RLS, autoryzacja)
  - Visual regression testing (snapshot)
  - Cross-browser testing

### Testy Wydajnościowe

- **k6** - Load testing dla API
  - Testy obciążeniowe generowania terminarza
  - Testy wydajności pobierania tabeli
  - Performance monitoring

## Dodatkowe Narzędzia

### Rate Limiting

- **Netlify Edge Functions** (do implementacji)
- **Upstash Redis** (opcjonalnie) - Rate limiting storage
  - Free tier: 10k requests/dzień

### Version Control

- **Git** + **GitHub**

### CI/CD

- **GitHub Actions**
  - Linting (ESLint)
  - Type checking (TypeScript)
  - Unit tests (Vitest)
  - Integration tests (Vitest)
  - E2E tests (Playwright)
  - Automatyczny deploy do Netlify

## Środowiska

- **DEV (local)** - Lokalny development
- **DEV (shared)** - Współdzielone środowisko deweloperskie (Netlify preview)
- **PROD** - Produkcja

**Wersja:** 1.0
**Data:** 2024-10-06
**Status:** Zatwierdzony
