import { fileURLToPath } from "node:url";

/** Absolute path of the repository root (the folder above e2e/). */
export const REPO_ROOT = fileURLToPath(new URL("../..", import.meta.url));

/** The restricted helper that confirms and purges e2e-* users (never touches other rows). */
export const E2E_USERS_SCRIPT = fileURLToPath(new URL("../../scripts/e2e_test_users.sh", import.meta.url));
