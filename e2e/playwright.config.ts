import { existsSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { defineConfig, devices } from "@playwright/test";

// Playwright runs against the Flutter web build served by e2e/serve-web.mjs (scripts/run_e2e.sh builds it
// first and sets the Supabase defines). Browser: E2E_BROWSER_PATH (a Chromium-based executable), else the
// `chromium` build that `npx playwright install chromium` provides (CI). run_e2e.sh sets E2E_BROWSER_PATH
// to /usr/sbin/brave-browser on a local machine when it is not set and that file exists.
const port = Number(process.env.E2E_WEB_PORT ?? 3100);
const browserPath = process.env.E2E_BROWSER_PATH;
if (browserPath && !existsSync(browserPath)) {
  throw new Error(`E2E_BROWSER_PATH points to a missing file: ${browserPath}`);
}

export default defineConfig({
  testDir: "./specs",
  // One shared local stack and one signed-in flow at a time: no parallel workers, no retries that hide flakes.
  fullyParallel: false,
  workers: 1,
  retries: 0,
  timeout: 180_000,
  expect: { timeout: 15_000 },
  // list for the console, html for the CI artifact (e2e/playwright-report, see .github/workflows/e2e.yml).
  reporter: [["list"], ["html", { open: "never" }]],
  globalTeardown: "./helpers/teardown.ts",
  use: {
    baseURL: `http://127.0.0.1:${port}`,
    trace: "retain-on-failure",
    screenshot: "only-on-failure",
  },
  webServer: {
    command: "node serve-web.mjs",
    cwd: fileURLToPath(new URL(".", import.meta.url)),
    url: `http://127.0.0.1:${port}/`,
    reuseExistingServer: false,
    timeout: 30_000,
    env: { E2E_WEB_PORT: String(port) },
  },
  projects: [
    {
      name: "web",
      use: {
        ...devices["Desktop Chrome"],
        // Flutter builds only the rows on screen into the semantics tree: a tall viewport keeps all 12
        // matches of a 4-team league in the DOM (the app layout is unchanged).
        viewport: { width: 1280, height: 2600 },
        ...(browserPath ? { launchOptions: { executablePath: browserPath } } : { channel: "chromium" as const }),
      },
    },
  ],
});
