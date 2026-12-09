import { expect, type Locator, type Page } from "@playwright/test";

/**
 * Locators for the Flutter web build (S48). Flutter draws to a canvas; the semantics tree is the DOM the
 * tests use. Widgets carry the identifiers of lib/components/test_id.dart as `flt-semantics-identifier`.
 * Text fields are real <input> elements inside their identified node: fill them after a click, otherwise
 * the value does not reach Flutter (observed on the password field).
 */

/** The semantics node of the widget with identifier `id` (see e2e/README.md for the table). */
export function control(page: Page, id: string): Locator {
  return page.locator(`flt-semantics[flt-semantics-identifier="${id}"]`);
}

/** The <input> of the text field with identifier `id`. */
export function textField(page: Page, id: string): Locator {
  return control(page, id).locator("input, textarea").first();
}

/**
 * Turns the semantics tree on. Flutter web places a placeholder button that enables it when activated;
 * an E2E build already calls ensureSemantics() (lib/main.dart), so the placeholder may be absent.
 */
export async function enableSemantics(page: Page): Promise<void> {
  await page.evaluate(() => {
    const placeholder = document.querySelector<HTMLElement>("flt-semantics-placeholder");
    placeholder?.click();
  });
  await page.waitForSelector("flt-semantics", { state: "attached", timeout: 30_000 });
}

/** Resolves after two animation frames: the deterministic signal that a route or dialog has settled. */
export async function settleFrames(page: Page): Promise<void> {
  await page.evaluate(
    () => new Promise<void>((resolve) => requestAnimationFrame(() => requestAnimationFrame(() => resolve()))),
  );
}

/** Backspace presses that empty a text field before typing (more than any value the tests type). */
const CLEAR_PRESSES = 60;

/**
 * Types `value` into the text field `id` (S48 input recipe, see e2e/README.md):
 * 1. click the field, then wait until the browser focus is the DOM editing element inside that field
 *    (Flutter web routes key events only to it);
 * 2. clear, and type with real key events (keyboard.type, not locator.fill, which sets the
 *    DOM value without Flutter's key events);
 * 3. leave the field with Tab and wait two frames: Flutter re-renders the editing element from its own
 *    state on blur, so the value still there means Flutter kept it. If not, the whole cycle is retried.
 */
export async function fillField(page: Page, id: string, value: string): Promise<void> {
  const input = textField(page, id);
  await expect(input).toBeVisible();
  for (let attempt = 1; attempt <= 3; attempt++) {
    await input.click();
    await page.waitForFunction((fieldId) => {
      const active = document.activeElement;
      return (
        active instanceof HTMLInputElement &&
        active.closest(`[flt-semantics-identifier="${fieldId}"]`) !== null
      );
    }, id);
    // Clear with End and a fixed run of Backspace: Control+A and Delete do not reach a Flutter field inside
    // a dialog, and the DOM value can be shorter than Flutter's own text (leftovers from a retry), so the
    // length of the DOM value is no guide. Backspace on an empty field does nothing.
    await page.keyboard.press("End");
    for (let i = 0; i < CLEAR_PRESSES; i++) {
      await page.keyboard.press("Backspace");
    }
    await page.keyboard.type(value, { delay: 30 });
    await page.keyboard.press("Tab");
    await settleFrames(page);
    if ((await input.inputValue()) === value) return;
  }
  throw new Error(`Text field "${id}" lost its value on blur after 3 attempts.`);
}

/** Clicks the widget `id` (button, tab, row, chip). */
export async function tap(page: Page, id: string): Promise<void> {
  await control(page, id).click();
}

/** The node with identifier `id` or a node inside it that Flutter marks aria-disabled="true". */
export function disabledIn(page: Page, id: string): Locator {
  return control(page, id).locator('xpath=descendant-or-self::*[@aria-disabled="true"]');
}
