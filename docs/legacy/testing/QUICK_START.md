# Testing Quick Start

Get started with testing GameGrid in minutes!

## 🚀 Quick Setup

### 1. Install Playwright (one-time)

```bash
npx playwright install --with-deps
```

### 2. Create `.env.test`

```bash
cat > .env.test << EOF
E2E_USERNAME=test@example.com
E2E_PASSWORD=TestPassword123!
BASE_URL=http://localhost:3000
CI=false
EOF
```

### 3. Create Test User

In Supabase dashboard, create a user with:

- Email: `test@example.com`
- Password: `TestPassword123!`

## 🧪 Running Tests

### Unit Tests

```bash
npm run test              # Watch mode (development)
npm run test:run         # Single run (CI)
npm run test:ui          # Visual UI runner
npm run test:coverage    # With coverage report
```

### E2E Tests

```bash
# Start the app in another terminal first:
npm run dev

# Then run tests:
npm run test:e2e                 # Headless mode
npm run test:e2e:ui              # Interactive mode (best for dev)
npm run test:e2e:headed          # Watch browser in real-time
npm run test:e2e:debug           # Step-through debugging
npm run test:e2e:report          # View last test report
```

## 📋 Test Files Overview

### Unit Tests

- `src/lib/utils.test.ts` - Utility functions
- `src/lib/services/*.service.test.ts` - Business logic

### E2E Tests

- `e2e/auth.setup.ts` - Global authentication setup
- `e2e/full-flow.spec.ts` - Basic workflow tests
- `e2e/comprehensive-flow.spec.ts` - **Full end-to-end league management flow** ⭐
- `e2e/helpers/page-objects.ts` - **Page Object Model for reusable test components**

## 🎯 What the Comprehensive E2E Test Does

The new `comprehensive-flow.spec.ts` test validates the **complete league management workflow**:

### Primary Test Case: Full Workflow

1. **User Login** ✅
   - Authenticates with test credentials from `.env.test`
   - Navigates to dashboard

2. **League Creation** ✅
   - Creates a new volleyball league with name and season
   - Retrieves league ID from URL

3. **Team Management** ✅
   - Adds 4 teams to the league (Team Alpha, Team Beta, Team Gamma, Team Delta)

4. **Schedule Generation** ✅
   - Generates double round-robin schedule
   - Validates 12 matches created (4 teams × 3 opponents)

5. **Match Results Entry** ✅
   - Records results for 8 matches with various volleyball scores:
     - 3:0 wins (3 points)
     - 3:1 wins (3 points)
     - 3:2 wins (2 points)
     - 2:3 losses (1 point)
     - 1:3 losses (0 points)
     - 0:3 losses (0 points)

6. **Standings Verification** ✅
   - Verifies standings table is displayed
   - Confirms all teams appear in standings
   - Validates points are calculated correctly

### Additional Test Cases

- **Standings Sorting**: Verifies teams are sorted by points (descending)
- **Team Statistics**: Confirms statistics update after adding results

## 🎓 Page Object Model Pattern

The test suite uses the **Page Object Model (POM)** pattern for clean, maintainable code:

### Available Page Objects

- `AuthPage` - Login functionality
- `LeaguePage` - League creation and navigation
- `TeamPage` - Team management (add, list)
- `SchedulePage` - Schedule generation and viewing
- `MatchResultPage` - Recording match results
- `StandingsPage` - Viewing and verifying standings

### Example Usage

```typescript
import { AuthPage, LeaguePage, TeamPage } from "./helpers/page-objects";

// In your test
const authPage = new AuthPage(page);
const leaguePage = new LeaguePage(page);
const teamPage = new TeamPage(page);

await authPage.login("test@example.com", "password");
await leaguePage.createLeague("My League", "2025");
await teamPage.addTeam("Team A");
```

## 🐛 Debugging Tips

### See what's happening

```bash
npm run test:e2e:headed
```

### Step through test

```bash
npm run test:e2e:debug
```

### View test report

```bash
npm run test:e2e:report
```

### Run single test

```bash
# Run the main comprehensive flow test
npx playwright test comprehensive-flow -g "full workflow"

# Run all tests in a file
npx playwright test comprehensive-flow
```

### View console logs from test

```bash
npm run test:e2e:headed
```

All `console.log()` statements will appear in the terminal with detailed test progress.

## ⚡ Performance Targets

From the PRD, tests validate these performance metrics:

| Operation                          | Target |
| ---------------------------------- | ------ |
| Schedule generation (8 teams)      | < 5s   |
| Standings calculation (30 matches) | < 5s   |
| Page load                          | < 3s   |

## 🆘 Troubleshooting

### Tests won't start

```bash
# Make sure app is running
npm run dev

# In another terminal
npm run test:e2e
```

### Authentication fails

1. Verify `.env.test` has correct credentials
2. Check test user exists in Supabase
3. Try logging in manually first at http://localhost:3000/login

### Elements not found

```bash
# Run in headed mode to see what's happening
npm run test:e2e:headed

# Or debug mode
npm run test:e2e:debug
```

### Timeouts

Increase timeout for slow operations:

```bash
npx playwright test --timeout=60000
```

### Match results not saving

- Ensure schedule was generated (at least 4 teams required)
- Check that match rows have `data-testid="match-row"` attribute
- Verify dropdown score value format (e.g., "3-0" not "3:0")

## 📚 Learn More

- [Full E2E Testing Guide](./README.md)
- [Unit Testing Guide](./README.md)
- [Playwright Documentation](https://playwright.dev/)
- [Page Object Model Pattern](https://playwright.dev/docs/pom)

## ✅ Checklist Before Running Tests

- [ ] Node.js installed (v18+)
- [ ] Dependencies installed (`npm install`)
- [ ] Playwright browsers installed (`npx playwright install --with-deps`)
- [ ] `.env.test` created with test credentials
- [ ] Test user created in Supabase
- [ ] Dev server running (`npm run dev`) - for E2E tests
- [ ] Port 3000 available (or configure `BASE_URL`)

## 🎓 Next Steps

1. **Run the comprehensive E2E test first**:

   ```bash
   npm run dev                      # Terminal 1
   npm run test:e2e:headed         # Terminal 2
   ```

2. **Watch it execute** the full workflow (login → create league → add teams → generate schedule → add results → view standings)

3. **Explore the code**:
   - `e2e/comprehensive-flow.spec.ts` - Test cases with detailed comments
   - `e2e/helpers/page-objects.ts` - Page Object Model implementations
   - `docs/testing/README.md` - Full testing documentation

4. **Write your own tests** using the Page Objects for clean, reusable code

5. **Check the HTML report** for detailed failure information:
   ```bash
   npm run test:e2e:report
   ```

## 💡 Pro Tips

- Use `test.only()` to run a single test during development
- Use `test.skip()` to temporarily disable a test
- Run tests in UI mode (`npm run test:e2e:ui`) for the best experience with visual debugging
- Check the HTML report for detailed failure information with screenshots
- Use VSCode Playwright extension for inline test debugging
- The comprehensive flow test prints detailed console logs showing progress at each step
