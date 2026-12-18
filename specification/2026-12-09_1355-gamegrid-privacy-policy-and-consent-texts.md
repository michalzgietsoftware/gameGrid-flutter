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

- [x] Both pages render without JavaScript and pass the HTML checks used for S67 (`scripts/check_policy_pages.sh` passes for all four pages, slice 1).
- [ ] `/policies/gamegrid` and `/policies/gamegrid/pl` resolve on the Netlify build (rewrites tested with the existing netlify config test, if any, or manually listed in `hitl-todo.md`).
- [x] The declaration and consent version constants are used by S97 and S93 writes (grep).
- [x] Pages contain a visible "Draft, not in force" banner until the owner replaces the TODO body (slice 1: `div.notice.warn.draft-banner` first in `<main>`, PL "Wersja robocza, nie obowiązuje").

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

## Backtrack

Slice 1 (static pages, script, router, hitl; 2026-12-18):

- **Owner instruction overrides the non-goal "No legal drafting by agents".** The owner asked for the full GameGrid policy text, EN and PL, analogous to the VolleyRef pages. The full draft was written in `web/policies/gamegrid/index.html` and `web/policies/gamegrid/pl/index.html`, with the same structure, tone and controller, contact and UODO statements as VolleyRef.
- **The policy text is a DRAFT for the owner and the lawyer review.** It was drafted by an agent from the repository (migrations S92, S93, S94, S104, S125; `lib/domain/team_declaration.dart`; design record S90 section 8). It is not legal advice. The pages carry the banner "Draft, not in force" / "Wersja robocza, nie obowiązuje" and do not say "draft for the lawyer".
- **Visible TODO placeholders** (`<span class="todo">`, style in `policy.css`) mark the facts the repository does not settle: email provider, Supabase region, processing agreements, public team page release, minor threshold per country, retention of invitations and of hosting logs. Each is listed in `hitl-todo.md` under "GameGrid privacy policy (S101)".
- **Retention figures taken from the repository** are used in the page and cited in `hitl-todo.md` for lawyer confirmation: outbox (sent records 30 days after sending, dead records 90 days after creation, payload emptied after 30 days, S104 and S125); teams without a manager and without links purged after 12 months (S90 D8).
- **Check script extended** (`scripts/check_policy_pages.sh`): four pages; parity per family (VolleyRef and GameGrid); the href filter now skips all `/policies/` links (language toggle and cross-links); GameGrid pages must have the draft banner as the first element of `<main>` and a cross-link to their VolleyRef counterpart.
- **Router**: `Routes.policyGamegrid` and `Routes.policyGamegridPl` with `PolicyRedirectPage` routes in `app_router.dart`; tests in `test/router/app_router_test.dart`, `test/pages/policy/policy_redirect_page_test.dart`, and the structure and Netlify rewrite checks in `test/web/policy_pages_test.dart`.
- **Netlify**: four rewrites for `/policies/gamegrid`, `/policies/gamegrid/`, `/policies/gamegrid/pl`, `/policies/gamegrid/pl/`, before the SPA fallback. Not verified on a deploy.
- **VolleyRef pages unchanged.** The VolleyRef pages do not link to GameGrid (one-way cross-link only).
- **Acceptance criteria not ticked** (owner or lawyer): the Netlify resolution check, and the S93/S97 constant usage (slice 2).
- **Interpretation** (lawyer item in `hitl-todo.md`): minors are not shown on a public page at all, including number and position, which is stricter than the number-and-position rule of decision D4.

Slice 2 (constants, l10n, links, tests; 2026-12-18):

- **File renamed:** `lib/domain/team_declaration.dart` is now `lib/domain/consent_texts.dart` (`git mv`, same two classes). Imports updated in `lib/controllers/my_teams_controller.dart`, `lib/pages/teams/person_form_dialog.dart` and three tests. This resolves the note in S97 (`2026-12-09_1335`, items 3 and 12).
- **Values kept:** `team-declaration-2027-01` and `public-consent-2027-01`. The database has no format check on them: `team_profiles.declaration_version` is only `char_length(btrim(...)) > 0`, `team_people.consent_text_version` only has to be non-null together with `public_consent_at`. Fixture rows in `supabase/tests/` already store these values. The doc comments state the `YYYY-MM` format and the rule that the ARB text of `teamDeclarationCheckbox` or `personPublicConsent` requires a version bump. The bump itself is not automated.
- **Test:** `test/domain/consent_texts_test.dart` checks non-empty values and the prefix plus `^\d{4}-\d{2}$` suffix. It does not verify that the text was bumped.
- **Acceptance item ticked** (grep): `TeamDeclaration.version` is sent in `lib/controllers/my_teams_controller.dart` (S97 create) and `PublicConsentText.version` in `lib/pages/teams/person_form_dialog.dart` (consent write, S93/S97).
- **Extra file (not in the file table):** `lib/components/policy_link.dart`, a `PolicyLink` widget (TextButton, l10n `privacyPolicyLink`, `context.go(Routes.policyGamegrid)` or `policyGamegridPl` by locale). It is used by the footer, the register page and the team editor, so the three links share one implementation.
- **Placement:** the footer link is part of `VersionFooter` (after the version line, so it is on every `AppScaffold` page). The register notice (`registerPolicyNotice` with the link) sits under the "Go to sign in" button in the form state, not on the "check your inbox" state. The team editor shows `teamDataNotice` and the link below the "Add person" button (no separate roster section).
- **Link mechanism:** the app has no url launcher, so the link uses go_router to the dev-only `PolicyRedirectPage` route, which replaces the location with the static file on the web. **Known limitation:** off the web (Android, iOS, desktop) the same route shows the 404 page, so the policy cannot be opened from the mobile app yet. Decision for the owner: add `url_launcher` (new dependency) or accept this until the mobile release.
- **Link colour:** `AppColors.textPrimary`, underlined. With `textSecondary` the link failed the WCAG text-contrast guideline in the a11y tests (the footer sits over the painted backdrop).
- **Existing tests adjusted** for the footer link on every page: `test/components/app_scaffold_test.dart` counts only the backdrop painter (`AppBackdropPainter`), not every `CustomPaint` (the link's ink adds one); `test/router/app_router_test.dart` taps the 404 button by its label; the register and team editor tests expect two "Privacy policy" links (footer and form or editor).
- **Not done in this slice:** the Netlify resolution check (still open from slice 1). No legal text changed.
