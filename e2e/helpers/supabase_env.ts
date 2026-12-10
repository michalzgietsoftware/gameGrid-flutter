import { execFileSync } from "node:child_process";
import { existsSync } from "node:fs";
import { join } from "node:path";

/** Connection settings of the LOCAL Supabase stack. Keys are never logged. */
export interface LocalStack {
  /** API base URL, for example http://127.0.0.1:54321. */
  readonly apiUrl: string;
  /** Anon (publishable) key. Never the service-role key. */
  readonly anonKey: string;
}

const LOCAL_HOSTS = new Set(["127.0.0.1", "localhost"]);

/** Reads KEY="value" lines of `supabase status -o env`. Values are returned, never printed. */
function parseStatusEnv(output: string): Map<string, string> {
  const values = new Map<string, string>();
  for (const line of output.split(/\r?\n/)) {
    const match = /^([A-Z_]+)="?(.*?)"?$/.exec(line.trim());
    if (match) values.set(match[1], match[2]);
  }
  return values;
}

/**
 * Returns the local stack settings: SUPABASE_URL and SUPABASE_ANON_KEY from the environment when both
 * are set, otherwise from `supabase status -o env` (the stack must already be running; this never
 * starts, stops or resets it). Refuses any host other than 127.0.0.1 or localhost.
 */
export function loadLocalStack(repoRoot: string): LocalStack {
  let apiUrl = process.env.SUPABASE_URL ?? "";
  let anonKey = process.env.SUPABASE_ANON_KEY ?? "";
  if (!apiUrl || !anonKey) {
    if (!existsSync(join(repoRoot, "supabase", "config.toml"))) {
      throw new Error(`supabase/config.toml not found under ${repoRoot}.`);
    }
    let output: string;
    try {
      output = execFileSync("supabase", ["status", "-o", "env"], {
        cwd: repoRoot,
        encoding: "utf8",
        stdio: ["ignore", "pipe", "ignore"],
      });
    } catch {
      throw new Error("Local Supabase is not running. Run: mise run db-start (or supabase start).");
    }
    const values = parseStatusEnv(output);
    apiUrl = values.get("API_URL") ?? "";
    anonKey = values.get("ANON_KEY") || values.get("PUBLISHABLE_KEY") || "";
  }
  if (!apiUrl || !anonKey) {
    throw new Error("No API URL or anon key for the local stack. Run: mise run db-start.");
  }
  const host = new URL(apiUrl).hostname;
  if (!LOCAL_HOSTS.has(host)) {
    throw new Error(`Refusing to run e2e tests against host "${host}". Only the local stack (127.0.0.1 or localhost).`);
  }
  return { apiUrl: apiUrl.replace(/\/$/, ""), anonKey };
}
