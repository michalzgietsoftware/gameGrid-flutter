/**
 * @module features/flags
 * This module provides a simple, universal feature flag system.
 * It allows enabling or disabling features based on the current environment.
 * The configuration is static and stored within this file.
 *
 * How to use:
 * 1. Define your feature flag in the `FeatureFlags` type.
 * 2. Add the configuration for each environment in `featureFlagsConfig`.
 * 3. Use the `isFeatureEnabled` function in your code to check if a feature is active.
 *
 * @example
 * ```ts
 * import { isFeatureEnabled } from '@/features/flags';
 *
 * if (isFeatureEnabled('auth.canRegister')) {
 *   // Show registration form
 * }
 * ```
 */

// --- 1. Type Definitions ---

export const Environments = {
  LOCAL: "local",
  INTEGRATION: "integration",
  PRODUCTION: "prod",
} as const;

export type Environment = (typeof Environments)[keyof typeof Environments];

/**
 * Defines the structure of all feature flags in the application.
 * Use a nested, domain-driven structure.
 * e.g., 'auth.canRegister', 'league.canDelete'
 */
export interface FeatureFlags {
  auth: {
    registerAccount: boolean;
  };
  league: {
    deleteLeague: boolean;
    lifecycle: boolean;
  };
  match: {
    detailPages: boolean;
  };
}

// Helper types to generate all possible dot-notation paths from FeatureFlags type.
// This provides type safety and autocompletion for isFeatureEnabled.
type Prev = [never, 0, 1, 2, 3, 4, ...0[]];
type Join<K, P> = K extends string | number
  ? P extends string | number
    ? `${K}${"" extends P ? "" : "."}${P}`
    : never
  : never;
type Paths<T, D extends number = 3> = [D] extends [never]
  ? never
  : T extends object
    ? {
        [K in keyof T]-?: K extends string | number ? `${K}` | Join<K, Paths<T[K], Prev[D]>> : never;
      }[keyof T]
    : "";

export type FeatureFlagPath = Paths<FeatureFlags>;

// --- 2. Feature Flag Configuration ---

const featureFlagsConfig: Record<Environment, Partial<FeatureFlags>> = {
  [Environments.LOCAL]: {
    auth: {
      registerAccount: true,
    },
    league: {
      deleteLeague: true,
      lifecycle: true,
    },
    match: {
      detailPages: true,
    },
  },
  [Environments.INTEGRATION]: {
    auth: {
      registerAccount: true,
    },
    league: {
      deleteLeague: true,
      lifecycle: true,
    },
    match: {
      detailPages: true,
    },
  },
  [Environments.PRODUCTION]: {
    auth: {
      registerAccount: true,
    },
    league: {
      deleteLeague: true,
      lifecycle: false,
    },
    match: {
      detailPages: false,
    },
  },
};

// --- 3. Core Logic ---

/**
 * Retrieves the current environment from Vite's/Astro's environment variables.
 * The 'PUBLIC ENV NAME' variable must be exposed to the client.
 * If the variable is not set or is invalid, the function returns undefined.
 *
 * @returns {Environment | undefined} The current environment, or undefined if not set.
 */
function getEnvironment(): Environment | undefined {
  const envName = import.meta.env.PUBLIC_ENV_NAME;
  if (envName && Object.values(Environments).includes(envName as Environment)) {
    return envName as Environment;
  }
  return undefined;
}

/**
 * Checks if a specific feature is enabled for the current environment.
 * If a flag is not explicitly defined for an environment, it defaults to `false`.
 * If the environment is not set, all features default to `false`.
 *
 * @param featurePath - The dot-notation path to the feature flag (e.g., "auth.registerAccount").
 * @returns {boolean} - `true` if the feature is enabled, `false` otherwise.
 */
export function isFeatureEnabled(featurePath: FeatureFlagPath): boolean {
  const environment = getEnvironment();

  // If the environment is not defined, all features are disabled by default.
  if (!environment) {
    return false;
  }

  const configForEnv = featureFlagsConfig[environment];

  // If there's no config for the environment, no features are enabled.
  if (!configForEnv) {
    return false;
  }

  // Traverse the nested config object using the dot-notation path.
  const pathParts = featurePath.split(".");
  let current: unknown = configForEnv;

  for (const part of pathParts) {
    if (typeof current === "object" && current !== null && part in current) {
      current = (current as Record<string, unknown>)[part];
    } else {
      // Path does not exist in the config for this environment, so it's disabled.
      return false;
    }
  }

  // Ensure the final value is a boolean.
  return typeof current === "boolean" ? current : false;
}
