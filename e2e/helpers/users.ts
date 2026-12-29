import { execFileSync } from "node:child_process";
import { randomBytes } from "node:crypto";
import { E2E_USERS_SCRIPT, REPO_ROOT } from "./paths";
import { loadLocalStack, type LocalStack } from "./supabase_env";

/** A test account created for one run. The password is random and never printed. */
export interface E2eUser {
  readonly email: string;
  readonly password: string;
}

/** Same pattern as scripts/e2e_test_users.sh: only these addresses are ever confirmed or purged. */
export const E2E_EMAIL_PATTERN = /^e2e-[a-z0-9]{8,40}@example\.test$/;

/** Random lowercase hex, `bytes` bytes long (two characters per byte). */
export function randomTag(bytes = 6): string {
  return randomBytes(bytes).toString("hex");
}

/**
 * Signs a new user up through the real Auth endpoint with the anon key (as the app does), then marks
 * the address confirmed through scripts/e2e_test_users.sh (the local Auth config requires it; the same call grants
 * the organizer and team_owner account roles, S137).
 */
export async function createE2eUser(stack: LocalStack = loadLocalStack(REPO_ROOT)): Promise<E2eUser> {
  const email = `e2e-${randomTag()}@example.test`;
  const password = `Pw-${randomTag(12)}-Aa1`;
  if (!E2E_EMAIL_PATTERN.test(email)) {
    throw new Error("Generated e2e address does not match the e2e pattern.");
  }
  const response = await fetch(`${stack.apiUrl}/auth/v1/signup`, {
    method: "POST",
    headers: { apikey: stack.anonKey, "Content-Type": "application/json" },
    body: JSON.stringify({ email, password }),
  });
  if (!response.ok) {
    throw new Error(`Sign-up of an e2e test user failed with HTTP ${response.status}.`);
  }
  execFileSync(E2E_USERS_SCRIPT, ["confirm", email], {
    cwd: REPO_ROOT,
    stdio: ["ignore", "ignore", "pipe"],
  });
  return { email, password };
}
