import { execFileSync } from "node:child_process";
import { E2E_USERS_SCRIPT, REPO_ROOT } from "./paths";

/**
 * Removes every e2e-* test user and the leagues they own, through scripts/e2e_test_users.sh purge
 * (the pattern guard is in the script and in the SQL). Throws when the purge fails, so a failed
 * cleanup fails the run. run_e2e.sh runs the same purge on exit as a second guard.
 */
export function purgeE2eData(): void {
  try {
    execFileSync(E2E_USERS_SCRIPT, ["purge"], {
      cwd: REPO_ROOT,
      stdio: ["ignore", "ignore", "pipe"],
    });
  } catch (error) {
    const stderr = (error as { stderr?: Buffer }).stderr?.toString().trim() ?? "";
    throw new Error(`e2e cleanup failed (scripts/e2e_test_users.sh purge). ${stderr}`);
  }
}

/** Playwright globalTeardown (playwright.config.ts). */
export default function globalTeardown(): void {
  purgeE2eData();
}
