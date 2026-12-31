# S182 Policies, terms and consent texts for team management

**Status:** Draft | **Release:** v0.11.0 Team management | **ID:** S182

**Depends on:** `2026-12-31_0900-team-management-design-record.md`, `2026-12-09_1355-gamegrid-privacy-policy-and-consent-texts.md`

## TLDR

Content. Before player accounts and notes reach production, the GameGrid and VolleyRef policy pages, the terms and the declaration texts must cover them (S172 section 8). This spec adds the ban on health data with the way to report and remove such an entry (measure M2), the 18+ rule, the new data and readers, the 3-month retention after a plan ends, what VolleyRef stores on the phone, and the lawyer items in `hitl-todo.md`. The legal wording comes from the owner and the lawyer; this spec fixes the structure and the list of points.

## Goal

Nobody is given an account or a note field before the texts that govern them are published.

## Non-goals

- No legal advice. No cookie or consent banner change.
- No age check at registration (open question 2).

## Legacy behaviour reference

NEW. Extends S67 and S101 (`web/policies/gamegrid/`, `web/policies/volleyref/`, EN and PL).

## Design notes

**Points the pages must cover** (each in EN and PL, same structure in both; `scripts/check_policy_pages.sh` checks the parity):

| # | Point | Page |
|---|---|---|
| 1 | The service is for adults (18+); accounts of minors are not offered; a roster may hold a minor without an account under the existing rules | GameGrid |
| 2 | Health and medical information must not be entered anywhere. How to report such an entry (to the team manager, or by e-mail to the operator) and that it is then deleted (M2) | GameGrid, terms |
| 3 | Notes about a person: who writes them (managers, coaching staff), who reads them, that the team decides what the player sees, and that a person can ask the manager or the operator for every note about them | GameGrid |
| 4 | Account link of a player or staff member and the adult statement | GameGrid |
| 5 | Availability status without a reason | GameGrid |
| 6 | Statistics reports (PDF): who sends, who reads, where they are stored | GameGrid, VolleyRef |
| 7 | Match squad: the league admin reads name, number and position of a linked team's players to set the squad | GameGrid |
| 8 | Plan: when it ends, access to notes, player accounts and reports stops; the data is deleted 3 months later; the owner can delete earlier | GameGrid, terms |
| 9 | Minor mark: the checkbox set by the manager; no age is calculated (T27) | GameGrid |
| 10 | VolleyRef: synced teams and event teams are stored on the phone; event teams are deleted at the next start of the app after the date; names stay in reports already made; data may be part of the phone backup unless excluded | VolleyRef |
| 11 | VolleyRef: live sharing with player names is not available for synced and event teams | VolleyRef |

**Texts in the app.** The team declaration (`teamDeclarationCheckbox`) gains the sentences on notes and on the ban on health data; its version in `lib/domain/consent_texts.dart` is bumped. The member declarations of S177 get their version constants here if S177 has not landed.

**`hitl-todo.md`, lawyer items.** Notes as personal data and the legal basis; the right of access to hidden notes; the 3-month retention; names of minors on a referee's device; the league admin as a reader of the roster; the controller model for notes (S90 section 8); the Play Console data safety form of VolleyRef.

**Order.** This spec is merged before S177 and S178 reach production.

## Files to create / change

Paths use the layout of today. If the regrouping of the app code by context (S172 T30) has landed, the files go to the matching context folder.

| Path | Action | Purpose |
|---|---|---|
| `web/policies/gamegrid/index.html`, `web/policies/gamegrid/pl/index.html` | change | points 1 to 9 |
| `web/policies/volleyref/index.html`, `web/policies/volleyref/pl/index.html` | change | points 6, 10, 11 |
| `lib/domain/consent_texts.dart`, `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | team declaration text and version |
| `hitl-todo.md` | change | lawyer items, owner steps |
| `specification/2026-12-09_1300-teams-and-managers-design-record.md` | change | section 8 table: pointer to S172 section 8 |

## Service API

None.

## Controller API

None.

## l10n keys

| Key | EN | PL |
|---|---|---|
| `teamDeclarationCheckbox` (changed) | adds: "I will not enter health information about anyone, and I have told the people on the roster about the notes kept about them." | dodaje: „Nie będę wpisywać informacji o zdrowiu żadnej osoby i poinformowałem(-am) osoby z kadry o prowadzonych o nich notatkach.” |

## Acceptance criteria

- [ ] Each of the eleven points is present on its pages in EN and PL; `scripts/check_policy_pages.sh` passes.
- [ ] S172 measure M2: the ban on health data and the report-and-remove procedure are in the GameGrid policy and the terms.
- [ ] The team declaration version is bumped and `arb_sync_test` is green.
- [ ] `hitl-todo.md` lists every lawyer item above.
- [ ] The pages stay plain HTML without JavaScript (S67).

## Tests to write

- `test/domain/consent_texts_test.dart` (version format)
- `scripts/check_policy_pages.sh` (run in CI)

## Open questions

1. Is there a separate terms page, or are the terms a section of the policy page? Default: a section "Terms of use" on the GameGrid policy page, unless a terms page exists by then.
2. Does registration ask for an "I am at least 18" confirmation? Default: no in v0.11.0; the statement is in the terms and is confirmed when an account is linked to a roster entry (S177).

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `scripts/check_policy_pages.sh` and `flutter test` green
- [ ] Relevant `CLAUDE.md` maps updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
