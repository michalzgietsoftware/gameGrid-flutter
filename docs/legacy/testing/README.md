# Testing Documentation

## Overview

GameGrid uses a comprehensive testing strategy covering unit tests, integration tests, and end-to-end tests.

## Testing Stack

- **Vitest** - Unit and integration testing framework
- **React Testing Library** - Component testing
- **Playwright** - End-to-end testing
- **@vitest/coverage-v8** - Code coverage reporting

## Setup

### Initial Installation

All testing dependencies are already installed. To set up Playwright browsers (required only once):

```bash
npx playwright install --with-deps
```

This command installs Chromium, Firefox, and WebKit browsers with their system dependencies.

## Running Tests

### Unit and Integration Tests

```bash
# Run tests in watch mode (recommended for development)
npm run test

# Run tests once (for CI/CD)
npm run test:run

# Run with UI (visual test runner)
npm run test:ui

# Run with coverage report
npm run test:coverage
```

Coverage reports will be generated in the `coverage/` directory. Open `coverage/index.html` in your browser to view the detailed report.

### End-to-End Tests

```bash
# Run E2E tests in headless mode
npm run test:e2e

# Run with Playwright UI (interactive mode)
npm run test:e2e:ui

# Run in headed mode (watch browser)
npm run test:e2e:headed

# Run in debug mode (step through tests)
npm run test:e2e:debug

# View last test report
npm run test:e2e:report
```

## Test Structure

### Unit Tests

Unit tests are located next to the files they test with the `.test.ts` or `.spec.ts` extension:

```
src/
  lib/
    utils.ts
    utils.test.ts          # Unit test for utils
  services/
    schedule.service.ts
    schedule.service.test.ts  # Unit test for schedule service
```

**Example unit test:**

```typescript
import { describe, it, expect } from "vitest";
import { cn } from "./utils";

describe("utils", () => {
  describe("cn", () => {
    it("should merge class names correctly", () => {
      const result = cn("px-4", "py-2");
      expect(result).toBe("px-4 py-2");
    });
  });
});
```

### Integration Tests

Integration tests verify that multiple modules work together correctly. They are typically located in the service layer and test interactions with the database.

**Example integration test:**

```typescript
import { describe, it, expect, beforeEach, vi } from "vitest";
import { generateLeagueSchedule } from "./schedule.service";
import { supabaseClient } from "../../db/supabase.client";

// Mock Supabase client
vi.mock("../../db/supabase.client", () => ({
  supabaseClient: {
    from: vi.fn(),
    rpc: vi.fn(),
  },
}));

describe("schedule.service", () => {
  beforeEach(() => {
    vi.clearAllMocks();
  });

  it("should generate correct number of matches for 4 teams", async () => {
    // Test implementation
  });
});
```

### End-to-End Tests

E2E tests are located in the `e2e/` directory and simulate real user interactions:

```
e2e/
  auth.setup.ts           # Authentication setup
  full-flow.spec.ts       # Complete user flow test
  fixtures/               # Test data and helpers
  __snapshots__/          # Visual regression snapshots
```

**Example E2E test:**

```typescript
import { test, expect } from "@playwright/test";

test("complete user flow", async ({ page }) => {
  await page.goto("/login");
  await page.fill('input[name="email"]', "test@example.com");
  await page.fill('input[name="password"]', "password123");
  await page.click('button[type="submit"]');

  await expect(page).toHaveURL("/dashboard");
});
```

## Writing Tests

### Unit Test Guidelines

1. **Test one thing at a time**: Each test should verify a single behavior
2. **Use descriptive names**: Test names should clearly describe what they test
3. **Follow AAA pattern**: Arrange, Act, Assert
4. **Mock external dependencies**: Use `vi.mock()` for Supabase, external APIs, etc.

### E2E Test Guidelines

1. **Use data-testid attributes**: Add `data-testid` to UI elements for reliable selection
2. **Test user flows, not implementation**: Focus on what users do, not how it works
3. **Keep tests independent**: Each test should be able to run alone
4. **Use page object pattern**: Extract common page interactions into reusable functions

## Coverage Requirements

According to our test plan, we aim for:

- **80% code coverage** for business logic
- **100% of critical paths** (authentication, schedule generation, standings calculation)

Critical test cases from the PRD:

### Round-Robin Algorithm (minimum 3 test cases)

- ✅ 4 teams = 12 matches (4 × 3)
- ✅ 6 teams = 30 matches (6 × 5)
- ✅ 8 teams = 56 matches (8 × 7)

### Standings Calculator (minimum 5 test cases)

- Win 3:0 or 3:1 → 3 points
- Win 3:2 → 2 points
- Loss 2:3 → 1 point
- Loss 0:3 or 1:3 → 0 points
- Sort by: points DESC → set ratio DESC → name ASC

### Full E2E Flow (1 test case)

- ✅ Login → Create league → Add teams → Generate schedule → Add results → View standings

## CI/CD Integration

Tests are automatically run in GitHub Actions on:

1. **Every pull request**: Linting, type checking, unit tests, integration tests
2. **Merge to main**: All tests + E2E tests + deployment

## Debugging Tests

### Debugging Unit Tests

1. Use Vitest UI: `npm run test:ui`
2. Add `console.log()` statements
3. Use `.only` to run a single test: `it.only('should ...', () => {})`
4. Use `.skip` to skip tests: `it.skip('should ...', () => {})`

### Debugging E2E Tests

1. Run in debug mode: `npm run test:e2e:debug`
2. Use Playwright Inspector to step through tests
3. View trace files in the report: `npm run test:e2e:report`
4. Take screenshots: `await page.screenshot({ path: 'debug.png' })`

## Performance Targets

From the PRD:

- Schedule generation for 8 teams: **< 5 seconds**
- Standings calculation for 30 matches: **< 5 seconds**
- Page load: **< 3 seconds** (desktop)

## Troubleshooting

### Common Issues

**Vitest: "Cannot find module '@testing-library/jest-dom/vitest'"**

- Ensure all dependencies are installed: `npm install`
- Check that `src/test/setup.ts` is correctly referenced in `vitest.config.ts`

**Playwright: "Executable doesn't exist"**

- Run: `npx playwright install --with-deps`

**Tests timing out**

- Increase timeout in test: `test('...', async ({ page }) => { test.setTimeout(60000); });`
- Or globally in `playwright.config.ts`

**Database connection errors**

- Ensure `.env` file has correct Supabase credentials
- Check that Supabase project is running

## Resources

- [Vitest Documentation](https://vitest.dev/)
- [React Testing Library](https://testing-library.com/docs/react-testing-library/intro/)
- [Playwright Documentation](https://playwright.dev/)
- [Testing Best Practices](https://kentcdodds.com/blog/common-mistakes-with-react-testing-library)

## Page Object Model (POM) Pattern

Encapsulates page interactions into reusable classes for better maintainability and reduced code duplication.

### Available Page Objects

Located in `e2e/helpers/page-objects.ts`:

- **AuthPage**: Login and authentication flows
- **LeaguePage**: League CRUD operations and navigation
- **TeamPage**: Team management (add, list, delete)
- **SchedulePage**: Schedule generation and match viewing
- **MatchResultPage**: Match result entry and verification
- **StandingsPage**: Standings table viewing and data verification

### Example Usage

```typescript
const leaguePage = new LeaguePage(page);
await leaguePage.createLeague("My League", "2025");
const leagueId = await leaguePage.getLeagueId();

const teamPage = new TeamPage(page);
await teamPage.addMultipleTeams(["Team A", "Team B", "Team C", "Team D"]);

const schedulePage = new SchedulePage(page);
await schedulePage.generateSchedule();
const matchCount = await schedulePage.getMatchCount();
```

### Benefits

- **Centralized Selectors**: All CSS/XPath selectors in one place
- **Improved Readability**: Tests read like user stories
- **Easier Maintenance**: UI changes only require POM updates
- **Reusability**: Common workflows shared across tests
- **Type Safety**: Full TypeScript support for method contracts

### Adding New Page Objects

1. Create a new class in `e2e/helpers/page-objects.ts`
2. Accept a `Page` object in the constructor
3. Implement methods for user interactions
4. Use descriptive method names reflecting user actions
5. Include JSDoc comments for complex methods
