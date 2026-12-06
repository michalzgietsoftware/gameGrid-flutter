# API Service Layer - Unit Test Coverage Plan

**Status:** 📋 Planning
**Created:** 2025-10-25
**Priority:** High
**Related CR:** [PR #40 - TanStack Query Migration](https://github.com/aboshii/gameGrid/pull/40)

---

## Overview

This document outlines the unit test coverage plan for the new API service layer introduced in PR #40. The refactoring migrated from manual data fetching to TanStack Query with a centralized API client and service modules.

---

## Architecture Overview

### New API Layer Structure

```
src/lib/api/
├── apiClient.ts          # Core HTTP client with timeout, error handling
├── leagues.api.ts        # League-related API calls
├── teams.api.ts          # Team-related API calls
└── matches.api.ts        # Match-related API calls

src/lib/query/
├── queryClient.ts        # TanStack Query configuration
└── queryKeys.ts          # Query key factory
```

---

## Test Coverage Goals

| Module | Target Coverage | Priority |
|--------|----------------|----------|
| `apiClient.ts` | 90%+ | **Critical** |
| `leagues.api.ts` | 85%+ | High |
| `teams.api.ts` | 85%+ | High |
| `matches.api.ts` | 85%+ | High |
| `queryKeys.ts` | 100% | Medium |
| Integration Tests | Core flows | High |

---

## 1. Core API Client Tests (`apiClient.test.ts`)

### Test Suite Structure

```typescript
describe('apiClient', () => {
  describe('fetchApi', () => {
    // Core functionality tests
  });

  describe('HTTP Methods', () => {
    describe('GET', () => { /* ... */ });
    describe('POST', () => { /* ... */ });
    describe('PATCH', () => { /* ... */ });
    describe('DELETE', () => { /* ... */ });
  });

  describe('Error Handling', () => { /* ... */ });
  describe('Timeout', () => { /* ... */ });
});
```

### Test Cases

#### **1.1 Successful Requests**
- ✅ Should successfully fetch data with GET
- ✅ Should successfully create resource with POST
- ✅ Should successfully update resource with PATCH
- ✅ Should successfully delete resource with DELETE
- ✅ Should parse JSON response correctly
- ✅ Should include credentials in all requests

#### **1.2 Error Handling**
- ✅ Should throw ApiError for 400 Bad Request
- ✅ Should throw ApiError for 401 Unauthorized
- ✅ Should throw ApiError for 404 Not Found
- ✅ Should throw ApiError for 500 Internal Server Error
- ✅ Should extract error message from response body
- ✅ Should fallback to status text when response isn't JSON
- ✅ Should wrap network errors in ApiError
- ✅ Should preserve original ApiError when re-throwing

#### **1.3 Timeout Support**
- ✅ Should use default timeout (30s) when not specified
- ✅ Should use custom timeout when specified
- ✅ Should abort request after timeout
- ✅ Should throw ApiError with 408 status on timeout
- ✅ Should clear timeout after successful request
- ✅ Should clear timeout after failed request

#### **1.4 Request Configuration**
- ✅ Should set Content-Type: application/json header
- ✅ Should preserve custom headers
- ✅ Should stringify body for POST/PATCH requests
- ✅ Should handle undefined body gracefully
- ✅ Should use AbortController signal for timeout

#### **1.5 Type Safety**
- ✅ Should return correctly typed response
- ✅ Should handle generic type parameter

---

## 2. Leagues API Tests (`leagues.api.test.ts`)

### Test Cases

#### **2.1 fetchLeague()**
- ✅ Should fetch league details by ID
- ✅ Should return LeagueDetailsDto type
- ✅ Should handle 404 for non-existent league
- ✅ Should call GET /api/leagues/:id

#### **2.2 generateSchedule()**
- ✅ Should generate schedule for league
- ✅ Should return array of MatchDto
- ✅ Should call POST /api/leagues/:id/generate-schedule
- ✅ Should use longer timeout (60s) for schedule generation
- ✅ Should handle validation errors (< 4 teams)

---

## 3. Teams API Tests (`teams.api.test.ts`)

### Test Cases

#### **3.1 fetchTeams()**
- ✅ Should fetch all teams for a league
- ✅ Should return array of TeamDto
- ✅ Should call GET /api/leagues/:leagueId/teams
- ✅ Should return empty array for league with no teams

#### **3.2 addTeam()**
- ✅ Should add team to league
- ✅ Should send AddTeamCommand payload
- ✅ Should return created TeamDto
- ✅ Should call POST /api/leagues/:leagueId/teams
- ✅ Should handle validation errors (duplicate name, etc.)

#### **3.3 updateTeam()**
- ✅ Should update existing team
- ✅ Should send UpdateTeamCommand payload
- ✅ Should return updated TeamDto
- ✅ Should call PATCH /api/leagues/:leagueId/teams/:teamId
- ✅ Should handle 404 for non-existent team

#### **3.4 deleteTeam()**
- ✅ Should delete (anonymize) team
- ✅ Should call DELETE /api/leagues/:leagueId/teams/:teamId
- ✅ Should return void
- ✅ Should handle 404 for non-existent team

---

## 4. Matches API Tests (`matches.api.test.ts`)

### Test Cases

#### **4.1 fetchMatches()**
- ✅ Should fetch all matches for a league
- ✅ Should return array of MatchDto
- ✅ Should call GET /api/leagues/:leagueId/matches
- ✅ Should return empty array for league with no schedule

#### **4.2 fetchStandings()**
- ✅ Should fetch standings for a league
- ✅ Should return array of StandingDto
- ✅ Should call GET /api/leagues/:leagueId/standings
- ✅ Should return empty array for league with no results

#### **4.3 addMatchResult()**
- ✅ Should add result to match
- ✅ Should send AddMatchResultCommand payload
- ✅ Should return updated MatchDto
- ✅ Should call POST /api/leagues/:leagueId/matches/:matchId/result
- ✅ Should validate volleyball score format (3:0, 3:1, 3:2, etc.)

---

## 5. Query Keys Tests (`queryKeys.test.ts`)

### Test Cases

#### **5.1 Hierarchy & Consistency**
- ✅ Should generate consistent keys for same inputs
- ✅ Should generate different keys for different inputs
- ✅ Should use hierarchical structure (leagueKeys.all → detail → teams)
- ✅ Should include 'as const' for type safety

#### **5.2 League Keys**
- ✅ `leagueKeys.all` should return `['leagues']`
- ✅ `leagueKeys.detail(id)` should return `['leagues', id]`
- ✅ `leagueKeys.teams(id)` should return `['leagues', id, 'teams']`
- ✅ `leagueKeys.matches(id)` should return `['leagues', id, 'matches']`
- ✅ `leagueKeys.standings(id)` should return `['leagues', id, 'standings']`

#### **5.3 Invalidation Patterns**
- ✅ Invalidating `leagueKeys.all` should clear all league queries
- ✅ Invalidating `leagueKeys.detail(id)` should only clear that league
- ✅ Invalidating `leagueKeys.teams(id)` should not affect matches/standings

---

## 6. Integration Tests

### **6.1 Full API Flow Tests**

Test complete user flows end-to-end with mocked API:

#### Test: Create League → Add Teams → Generate Schedule → Add Results

```typescript
describe('Full League Management Flow', () => {
  it('should handle complete league lifecycle', async () => {
    // 1. Create league
    const league = await leaguesApi.createLeague({ name: 'Test League', sport: 'VOLLEYBALL' });

    // 2. Add 4 teams
    const team1 = await teamsApi.addTeam(league.id, { name: 'Team A' });
    const team2 = await teamsApi.addTeam(league.id, { name: 'Team B' });
    const team3 = await teamsApi.addTeam(league.id, { name: 'Team C' });
    const team4 = await teamsApi.addTeam(league.id, { name: 'Team D' });

    // 3. Generate schedule
    const matches = await leaguesApi.generateSchedule(league.id);
    expect(matches).toHaveLength(12); // 4 teams * 3 opponents = 12 matches

    // 4. Add match result
    const updatedMatch = await matchesApi.addMatchResult(
      league.id,
      matches[0].id,
      { home_score: 3, away_score: 1 }
    );
    expect(updatedMatch.result).toBeDefined();

    // 5. Verify standings updated
    const standings = await matchesApi.fetchStandings(league.id);
    expect(standings).toHaveLength(4);
    expect(standings[0].points).toBeGreaterThan(0);
  });
});
```

#### Test: Request Deduplication

```typescript
describe('Request Deduplication', () => {
  it('should deduplicate simultaneous identical requests', async () => {
    const fetchSpy = vi.spyOn(global, 'fetch');

    // Simulate 3 components requesting same data simultaneously
    const results = await Promise.all([
      leaguesApi.fetchLeague('league-123'),
      leaguesApi.fetchLeague('league-123'),
      leaguesApi.fetchLeague('league-123'),
    ]);

    // Should only make 1 actual API call
    expect(fetchSpy).toHaveBeenCalledTimes(1);

    // All should receive same data
    expect(results[0]).toEqual(results[1]);
    expect(results[1]).toEqual(results[2]);
  });
});
```

### **6.2 Error Recovery Tests**

- ✅ Should retry failed requests (queries only, not mutations)
- ✅ Should not retry mutations (per queryClient config)
- ✅ Should handle network failures gracefully
- ✅ Should handle timeout gracefully for long-running operations

---

## 7. React Hook Tests (with TanStack Query)

### **7.1 useLeagueDetails Hook**

```typescript
describe('useLeagueDetails', () => {
  it('should fetch league and teams on mount', async () => {
    const { result } = renderHook(() => useLeagueDetails('league-123'), {
      wrapper: createQueryWrapper(),
    });

    await waitFor(() => expect(result.current.isLoading).toBe(false));

    expect(result.current.league).toBeDefined();
    expect(result.current.teams).toHaveLength(4);
  });

  it('should optimistically update cache when adding team', async () => {
    const { result } = renderHook(() => useLeagueDetails('league-123'), {
      wrapper: createQueryWrapper(),
    });

    await waitFor(() => expect(result.current.isLoading).toBe(false));

    // Add team
    await act(async () => {
      await result.current.addTeam({ name: 'New Team' });
    });

    // Cache should be updated immediately (optimistic)
    expect(result.current.teams).toHaveLength(5);
  });
});
```

---

## Implementation Guide

### Setup

1. **Test Environment Setup**

```typescript
// vitest.config.ts
export default defineConfig({
  test: {
    globals: true,
    environment: 'happy-dom', // or 'jsdom'
    setupFiles: ['./src/test/setup.ts'],
    coverage: {
      provider: 'v8',
      reporter: ['text', 'html', 'lcov'],
      exclude: ['**/*.test.ts', '**/*.spec.ts', '**/node_modules/**'],
    },
  },
});
```

2. **Test Utilities**

```typescript
// src/test/setup.ts
import { afterEach } from 'vitest';
import { cleanup } from '@testing-library/react';

// Cleanup after each test
afterEach(() => {
  cleanup();
});

// Mock fetch globally
global.fetch = vi.fn();
```

3. **Test Helpers**

```typescript
// src/test/helpers.ts
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';

export function createQueryWrapper() {
  const queryClient = new QueryClient({
    defaultOptions: {
      queries: { retry: false }, // Disable retries in tests
      mutations: { retry: false },
    },
  });

  return ({ children }: { children: React.ReactNode }) => (
    <QueryClientProvider client={queryClient}>
      {children}
    </QueryClientProvider>
  );
}

export function mockFetchSuccess(data: unknown) {
  (global.fetch as any).mockResolvedValueOnce({
    ok: true,
    json: async () => data,
  });
}

export function mockFetchError(status: number, message: string) {
  (global.fetch as any).mockResolvedValueOnce({
    ok: false,
    status,
    statusText: 'Error',
    json: async () => ({ message }),
  });
}
```

---

## Execution Plan

### Phase 1: Core API Client (Week 1)
1. ✅ Set up Vitest configuration
2. ✅ Create test utilities and helpers
3. ✅ Write `apiClient.test.ts` (target: 90%+ coverage)
4. ✅ Write `queryKeys.test.ts` (target: 100% coverage)

**Deliverable:** Core HTTP client fully tested with timeout support

### Phase 2: Service Layer (Week 2)
1. ✅ Write `leagues.api.test.ts`
2. ✅ Write `teams.api.test.ts`
3. ✅ Write `matches.api.test.ts`

**Deliverable:** All API service modules tested (85%+ coverage)

### Phase 3: Integration & Hooks (Week 2)
1. ✅ Write integration tests for full user flows
2. ✅ Write React hook tests (useLeagueDetails, useScheduleTab)
3. ✅ Add request deduplication tests

**Deliverable:** End-to-end flows validated

### Phase 4: CI/CD Integration (Week 3)
1. ✅ Add test coverage reporting
2. ✅ Configure GitHub Actions to run tests on PR
3. ✅ Set coverage thresholds (fail if < 80%)

**Deliverable:** Automated testing pipeline

---

## Success Criteria

- ✅ Core `apiClient.ts`: **90%+ coverage**
- ✅ API service modules: **85%+ coverage**
- ✅ Query key factory: **100% coverage**
- ✅ Integration tests cover critical user flows
- ✅ Tests run in CI/CD pipeline
- ✅ No flaky tests (all tests deterministic)
- ✅ Test execution time < 10 seconds for unit tests

---

## Resources

- [Vitest Documentation](https://vitest.dev/)
- [Testing Library - React](https://testing-library.com/docs/react-testing-library/intro/)
- [TanStack Query Testing Guide](https://tanstack.com/query/latest/docs/react/guides/testing)
- [MSW (Mock Service Worker) for API Mocking](https://mswjs.io/)

---

## Related Files

- Implementation: `src/lib/api/*.ts`
- Query Config: `src/lib/query/queryClient.ts`
- Existing Tests: `src/lib/services/*.test.ts` (pattern reference)

---

**Author:** AI Assistant
**Last Updated:** 2025-10-25
**Status:** Living Document
