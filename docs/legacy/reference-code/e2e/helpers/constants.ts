/**
 * E2E Test Constants
 *
 * Centralized configuration for timeouts and other constants used across e2e tests.
 * This ensures consistency and makes it easy to adjust timeouts globally.
 */

/**
 * Default timeout for element visibility checks
 * @default 10000ms (10 seconds)
 */
export const DEFAULT_TIMEOUT = 10000;

/**
 * Timeout for dialog/modal interactions
 * @default 5000ms (5 seconds)
 */
export const DIALOG_TIMEOUT = 5000;

/**
 * Timeout for schedule generation and complex operations
 * @default 15000ms (15 seconds)
 */
export const SCHEDULE_GENERATION_TIMEOUT = 15000;

/**
 * Timeout for navigation and page loads
 * @default 10000ms (10 seconds)
 */
export const NAVIGATION_TIMEOUT = 10000;

/**
 * Timeout for database operations and API responses
 * @default 15000ms (15 seconds)
 */
export const DATABASE_OPERATION_TIMEOUT = 15000;

/**
 * Timeout for standings table loading
 * @default 10000ms (10 seconds)
 */
export const STANDINGS_LOAD_TIMEOUT = 10000;

/**
 * Delay between adding multiple teams or results to allow UI updates
 * @default 500ms
 */
export const UI_UPDATE_DELAY = 500;

/**
 * Maximum number of retries for flaky operations
 * @default 3
 */
export const MAX_RETRIES = 3;

/**
 * Timeout for cleanup operations during teardown
 * @default 30000ms (30 seconds)
 */
export const CLEANUP_TIMEOUT = 30000;
