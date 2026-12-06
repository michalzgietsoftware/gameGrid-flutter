# S51 Responsive layout and accessibility polish

**Status:** Draft | **Release:** v0.7.0 Parity hardening (e2e, polish, cutover) | **ID:** S51

**Depends on:** `2026-12-06_1215-standings-table-ui.md`, `2026-12-06_1155-set-by-set-result-dialog.md`, `2026-12-06_1110-team-create-edit-dialogs.md`

## TLDR

Sweep all screens for phone/tablet/desktop layouts, keyboard navigation on web, focus order, semantics labels, contrast, text scaling and Polish text overflow.

## Goal

Reach at least the old app's a11y level (tab roles, labelled inputs, live regions) on every screen.

## Non-goals

- No redesign.
- No dark-mode toggle.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- Section 3 accessibility bullet, `eslint-plugin-jsx-a11y` expectations in the old project.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `test/a11y/semantics_test.dart` | create | per-screen `meetsGuideline(...)` checks (tap target, labeled) |
| `lib/**` | change | fixes found by the sweep |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [ ] All interactive widgets >= 48 dp tap target and have labels.
- [ ] Dialogs trap focus and close with Esc on web; Enter submits forms.
- [ ] No overflow at 320 dp width and 200 % text scale for the screens in the route table.
- [ ] Polish strings (longest 30 % more) do not clip in buttons and table headers.

## Tests to write

- `test/a11y/semantics_test.dart`: guideline checks on login, dashboard, league tabs, result dialog, match page

## Open questions

None.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
