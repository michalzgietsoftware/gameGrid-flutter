// Shared template helpers (S104): payload validation, HTML escaping and the two-part message layout.
// Every payload value is checked against its kind and escaped before it reaches the HTML part.

export type Locale = "en" | "pl";

export interface Rendered {
  subject: string;
  text: string;
  html: string;
}

/** What a payload value must look like. Values are checked, not sanitised. */
export type FieldKind = "text" | "id" | "token" | "role" | "outcome" | "timestamp";

export interface TemplateDef {
  /** Payload keys the template needs, with their kind. A missing or malformed key fails the row. */
  fields: Record<string, FieldKind>;
  render(payload: Record<string, string>, locale: Locale, siteUrl: string): Rendered;
}

const PATTERNS: Record<FieldKind, RegExp> = {
  text: /^[^\u0000-\u001f\u007f]{1,200}$/,
  id: /^[A-Za-z0-9-]{1,64}$/,
  token: /^[A-Za-z0-9_-]{16,256}$/,
  role: /^(admin|viewer)$/,
  outcome: /^(declined|expired)$/,
  // UTC, minute precision, as the SQL writes it: 2026-12-30T17:00Z
  timestamp: /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}Z$/,
};

/**
 * Returns the problems of `payload` against `def`, as `missing:<key>` or `invalid:<key>`.
 * Only key names are returned, never values, so the list is safe to store and log.
 */
export function payloadProblems(def: TemplateDef, payload: unknown): string[] {
  if (typeof payload !== "object" || payload === null || Array.isArray(payload)) {
    return ["payload_not_object"];
  }
  const obj = payload as Record<string, unknown>;
  const problems: string[] = [];
  for (const [key, kind] of Object.entries(def.fields)) {
    const value = obj[key];
    if (typeof value !== "string" || value.trim() === "") {
      problems.push(`missing:${key}`);
    } else if (!PATTERNS[kind].test(value)) {
      problems.push(`invalid:${key}`);
    }
  }
  return problems;
}

export function escapeHtml(value: string): string {
  return value
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#39;");
}

export function baseUrl(siteUrl: string): string {
  return siteUrl.replace(/\/+$/, "");
}

/** A UTC timestamp from the payload, shown in Warsaw time (the league's time zone) in both locales (S106). */
export function formatWarsaw(utc: string, locale: Locale): string {
  return new Intl.DateTimeFormat(locale === "pl" ? "pl-PL" : "en-GB", {
    timeZone: "Europe/Warsaw",
    dateStyle: "medium",
    timeStyle: "short",
  }).format(new Date(utc));
}

export interface Copy {
  subject: string;
  paragraphs: string[];
  action?: { label: string; url: string };
}

const SIGNATURE = "SMYLE-volley";

/** Builds the text and HTML parts from the same copy, so both carry the same words. */
export function compose(locale: Locale, copy: Copy): Rendered {
  const textParts = [...copy.paragraphs];
  if (copy.action) textParts.push(`${copy.action.label}: ${copy.action.url}`);
  textParts.push(SIGNATURE);

  const htmlParts = copy.paragraphs.map((p) => `<p>${escapeHtml(p)}</p>`);
  if (copy.action) {
    htmlParts.push(
      `<p><a href="${escapeHtml(copy.action.url)}">${escapeHtml(copy.action.label)}</a></p>`,
    );
  }
  htmlParts.push(`<p>${escapeHtml(SIGNATURE)}</p>`);

  return {
    subject: copy.subject,
    text: textParts.join("\n\n"),
    html: `<!doctype html><html lang="${locale}"><body>${htmlParts.join("")}</body></html>`,
  };
}
