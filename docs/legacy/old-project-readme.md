## GameGrid — League Admin

![Node](https://img.shields.io/badge/node-20-339933?logo=node.js&logoColor=white)
![Astro](https://img.shields.io/badge/Astro-5-FF5D01?logo=astro&logoColor=white)
![React](https://img.shields.io/badge/React-19-61DAFB?logo=react&logoColor=0b2a37)
![TypeScript](https://img.shields.io/badge/TypeScript-5-3178C6?logo=typescript&logoColor=white)
![TailwindCSS](https://img.shields.io/badge/Tailwind%20CSS-4-38B2AC?logo=tailwindcss&logoColor=white)
![Version](https://img.shields.io/badge/version-0.0.1-blue)
![License](https://img.shields.io/badge/license-Proprietary-red)

GameGrid is a lightweight admin for managing amateur volleyball leagues. Organizers can create leagues, add teams, generate round‑robin schedules, record results, and see standings update automatically.

[![Netlify Status](https://api.netlify.com/api/v1/badges/aa58d6d1-23df-47f3-846e-ce4bb33389b6/deploy-status)](https://app.netlify.com/projects/gamegrid-volley/deploys)

### Table of Contents

- [Project name](#gamegrid-—-league-admin)
- [Project description](#project-description)
- [Tech stack](#tech-stack)
- [Getting started locally](#getting-started-locally)
- [Available scripts](#available-scripts)
- [Project scope](#project-scope)
- [Status](#status)
- [Project status](#project-status)
- [License](#license)

### Project description

Future plan and main reason behind GameGrid: integration with an external mobile application (under development) for volleyball referees
GameGrid focuses on the essential workflow for league organizers:

- Create and manage leagues with full lifecycle support (PLANNED → STARTED → FINISHED)
- Manage teams (CRUD) with logo support
- Generate a double round‑robin schedule with auto‑dates (every 7 days, Saturday 18:00)
- Enter match results with optional detailed set-by-set scoring (volleyball rules validation)
- View match details via public QR codes (mobile-friendly)
- Auto‑calculate standings with volleyball‑specific scoring rules and live updates
- Archive completed leagues to preserve match history

See the MVP requirements for details: [PRD](./.ai/prd.md).

### Tech stack

- Frontend: Astro 5, React 19, TypeScript 5
- Styling: Tailwind CSS 4, Shadcn/ui, Radix UI
- Backend/DB: Supabase (PostgreSQL, Supabase Auth, RLS; Realtime post‑MVP)
- Hosting: Netlify (`@astrojs/netlify` adapter, SSR output)
- Testing: Vitest (unit/integration), React Testing Library, Playwright (E2E)
- Monitoring: none configured (Sentry is only mentioned in `TODO` comments in `src/pages/api/auth/callback.ts`)
- Tooling: ESLint, Prettier, Husky, lint‑staged, GitHub Actions

Additional details: [Tech Stack](./.ai/tech-stack.md).

Note: The version in `package.json` is 0.0.1; the "v0.2.0" label used below is an internal feature milestone, not a package version.

### Getting started locally

Prerequisites:

- Node.js 20 (see `.nvmrc`; use `nvm use`)
- npm (the repo uses `package-lock.json`)
- A Supabase project (URL + key). Schema, RLS policies, views, triggers and the cron job are defined in `supabase/migrations/` (13 migrations).

1. Clone and install

```bash
git clone https://github.com/aboshii/gameGrid.git
cd gameGrid
nvm use
npm install
```

2. Environment variables

Copy `.env.example` to `.env` and fill in the values (see the file for the variable names: `SUPABASE_URL`, `SUPABASE_KEY`, `MOBILE_API_KEY`). Never commit `.env`.

3. Run in development

```bash
npm run dev
# open the URL shown in the terminal (Astro default: http://localhost:4321)
```

4. Build and preview

```bash
npm run build
npm run preview
```

### Available scripts

#### Development

- `npm run dev`: start the Astro dev server
- `npm run build`: build the site for production
- `npm run preview`: preview the production build locally
- `npm run astro`: run the Astro CLI directly

#### Code Quality

- `npm run lint`: run ESLint across the project
- `npm run lint:fix`: auto‑fix lint issues where possible
- `npm run format`: format files with Prettier
- Type check (as in CI): `npx tsc --noEmit`

#### Testing

- `npm run test`: run unit tests in watch mode
- `npm run test:ui`: open Vitest UI (visual test runner)
- `npm run test:run`: run all unit tests once (CI mode)
- `npm run test:coverage`: generate coverage report (v8 provider)
- `npm run test:e2e`: run E2E tests (headless mode)
- `npm run test:e2e:ui`: run E2E tests with Playwright UI
- `npm run test:e2e:headed`: run E2E tests in headed mode
- `npm run test:e2e:debug`: debug E2E tests step‑by‑step
- `npm run test:e2e:report`: view last E2E test report
- `npm run dev:e2e`, `build:e2e`, `preview:e2e`: variants used by the E2E setup (node adapter / test mode)

See [Testing Documentation](./docs/testing/README.md) for more details.

##### Test User Setup

E2E tests require a test user to exist in your Supabase database. Before running E2E tests:

1. Create a test user account via Supabase Auth Dashboard or signup form:
   - Email: `test@example.com`
   - Password: `TestPassword123!`

2. (Optional) Use environment variables for custom test credentials:

   ```bash
   # Add to .env
   TEST_USER_EMAIL="your-test-email@example.com"
   TEST_USER_PASSWORD="YourTestPassword123!"
   ```

3. The `e2e/auth.setup.ts` file handles authentication and saves the session state to `playwright/.auth/user.json` for test reuse.

**Note**: For CI/CD pipelines, consider creating a dedicated test database or using Supabase's test environment features.

### Project scope

#### Core Features (v0.2.0)

**Authentication & Authorization**

- Email/password authentication via Supabase Auth
- Protected routes with session management
- Redirect to `/login` for unauthenticated users

**League Management**

- Create leagues with name, season, start date, and public/private visibility
- Full lifecycle management: PLANNED → STARTED → FINISHED
  - **PLANNED**: Setup phase - teams can be modified, schedule can be generated
  - **STARTED**: Active phase - teams frozen, matches being played
  - **FINISHED**: Completed - all matches done, read-only state
- Automatic status transitions via database triggers and daily cron job
- Archive completed leagues (soft delete preserving match history)
- Delete only PLANNED leagues (hard delete with cascade)
- Dashboard organized by league status (planned/started/finished)

**Team Management (CRUD)**

- Create teams with name and optional logo URL
- List, update, and delete teams
- Team modifications restricted to PLANNED leagues only

**Schedule Generation**

- Double round‑robin tournament format (each team plays every other twice)
- Auto-dates: every 7 days on Saturdays at 18:00
- Visible "Generate Schedule" button when ≥4 teams
- Example: 6 teams → 30 matches (15 rounds × 2)
- Schedule locked once league is STARTED

**Match Results**

- Simple result entry: dropdown (3:0, 3:1, 3:2, 2:3, 1:3, 0:3)
- Optional detailed set-by-set scoring with volleyball rules validation:
  - 3-5 sets required (best-of-5 format)
  - Regular sets: winner reaches 25+ with 2+ point lead
  - Tie-break set (5th): winner reaches 15+ with 2+ point lead
  - Client-side and server-side validation
- One-time entry (no editing after submission)
- Match status: SCHEDULED → FINISHED

**Match Detail Pages**

- Public match detail pages (no authentication required)
- QR code generation for mobile access
- Server-side rendered (Astro SSR) for fast loading
- QR codes visible only to league owner

**Standings**

- Volleyball-specific scoring rules:
  - Win 3:0 or 3:1 → 3 points
  - Win 3:2 → 2 points
  - Loss 2:3 → 1 point
  - Loss 0:3 or 1:3 → 0 points
- Sort order: points DESC → set ratio DESC → team name ASC
- Live updates after result entry (database view with automatic calculation)

**Public Leagues**

- Optional `is_public` flag for leagues
- Public leagues viewable by anyone (unauthenticated access)
- RLS policies allow SELECT on public leagues, teams, and matches

#### Non‑functional Goals

**Performance Targets**

- Schedule generation for 8 teams: < 5s (actual: ~100ms)
- Standings calculation for 30 matches: < 5s (actual: instant via DB view)
- Page load: < 3s (desktop)
- Match page load: < 2s
- QR code generation: < 100ms

**Testing**

- Vitest: 245 tests passing, 2 skipped (16 test files; run with `npm run test:run`)
- Coverage (`npm run test:coverage`, run 2026-12-03): 70% statements, 65.24% branches, 66.46% functions, 69.77% lines. The coverage thresholds in `vitest.config.ts` are set to 0, so no minimum is enforced.
- Playwright: 28 E2E tests in `e2e/` (they require a Supabase test user, see above); they are not run in CI

**CI**

- GitHub Actions (`.github/workflows/ci.yml`, on push to `master`): `npm ci`, ESLint, `tsc --noEmit`, Vitest (`npm run test:run`), `npm run build`
- Other workflows: `pull-request.yml`, `claude.yml`, `claude-code-review.yml`
- Deployment to Netlify is configured in `netlify.toml`; the CI workflow does not deploy

For planned features beyond v0.2.0, see our [Roadmap](./docs/roadmapTo1.0.md).

### Status

GameGrid is a project from the 10xDevs 2.0 course. Development has been on hold since 2026-02 (last commit: 2026-01-12). The referee mobile app mentioned above is a plan only and is not part of this repository.

### Project status

- Package version: 0.0.1 (`package.json`); the "v0.2.0" feature set described above is a milestone label
- Last README update: 2026-12-03
- Planning documents: [PRD](./.ai/prd.md), [Tech Stack](./.ai/tech-stack.md), [Roadmap](./docs/roadmapTo1.0.md)

### License

Copyright © 2025. All Rights Reserved. (No LICENSE file is present in the repository.)

This project is proprietary software. You are not permitted to use, copy, modify, or distribute this software without express written permission from the copyright holder.
