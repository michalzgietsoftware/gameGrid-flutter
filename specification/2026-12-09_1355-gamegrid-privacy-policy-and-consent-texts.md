# S101 GameGrid privacy policy pages and consent texts

**Status:** Draft | **Release:** v0.8.1 Teams core | **ID:** S101

**Depends on:** `2026-12-06_1245a-static-policy-pages.md`, `2026-12-09_1300-teams-and-managers-design-record.md`

## TLDR

GameGrid has no privacy policy of its own: `web/policies/` holds only the VolleyRef pages (S67). Rosters with names, height, gender and photos of people without accounts need one before any team page is public. Add static GameGrid policy pages (EN `/policies/gamegrid`, PL `/policies/gamegrid/pl`) in the S67 format, link them from the footer, registration and the team editor, and keep the versioned texts of the manager declaration and the public-display consent in one Dart constants file so the stored versions (S92, S93) match the published text. The legal body text is supplied by the owner after the lawyer review; until then the pages carry a marked TODO and S102/S103 must not be released.

## Goal

Published, versioned policy and consent texts that the app references.

## Non-goals

- No legal drafting by agents (section headings and placeholders only).
- No cookie banner (no tracking cookies today).
- No change to the VolleyRef pages.

## Legacy behaviour reference

S67 static policy pages (`web/policies/volleyref/`), `scripts/check_policy_pages.sh`, `netlify.toml` policy rewrites.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `web/policies/gamegrid/index.html`, `web/policies/gamegrid/pl/index.html` | create | plain HTML, no JavaScript, `policy.css`; sections: controller and contact, data categories (accounts, rosters, photos), purposes and legal bases, public display rules, minors, processors and transfers, retention, rights and how to exercise them, changes; body text TODO until the owner supplies it |
| `netlify.toml` | change | rewrites for `/policies/gamegrid` and `/pl` like VolleyRef |
| `lib/domain/consent_texts.dart` | create | `TeamDeclaration.version`, `PublicConsentText.version` (for example `2027-01`); a version bump is required when the ARB text changes |
| `lib/components/version_footer.dart` (or the footer owner) | change | "Privacy" link to `/policies/gamegrid` (EN/PL by locale) |
| `lib/pages/auth/register_page.dart` | change | link to the policy under the form |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |
| `CLAUDE.md` (root, Project Structure) | change | `web/policies/` line names `gamegrid/` |
| `scripts/check_policy_pages.sh` | change only if needed | must keep passing (it checks VolleyRef against the legacy source) |

## Service API

None.

## Controller API

None.

## l10n keys

| Key | EN | PL |
|---|---|---|
| `privacyPolicyLink` | Privacy policy | Polityka prywatności |
| `registerPolicyNotice` | By creating an account you accept the privacy policy. | Zakładając konto, akceptujesz politykę prywatności. |
| `teamDataNotice` | You enter data of other people. Inform them and follow the privacy policy. | Wprowadzasz dane innych osób. Poinformuj je i stosuj się do polityki prywatności. |

## Acceptance criteria

- [ ] Both pages render without JavaScript and pass the HTML checks used for S67.
- [ ] `/policies/gamegrid` and `/policies/gamegrid/pl` resolve on the Netlify build (rewrites tested with the existing netlify config test, if any, or manually listed in `hitl-todo.md`).
- [ ] The declaration and consent version constants are used by S97 and S93 writes (grep).
- [ ] Pages contain a visible "Draft, not in force" banner until the owner replaces the TODO body.

## Tests to write

- `test/domain/consent_texts_test.dart` (versions non-empty, format `YYYY-MM`)
- `test/pages/auth/register_page_test.dart` (extend: policy link)

## Open questions

- Legal text, controller identity and contact address: owner and lawyer (`hitl-todo.md`).
- One policy for GameGrid and VolleyRef or two? Default: two pages, cross-linked.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Root `CLAUDE.md` structure updated for `web/policies/gamegrid/`
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
