# S170 v0.9.1 review: backend docs gaps

**Status:** Approved | **Release:** v0.9.3 Polish after the v0.9.2 test | **ID:** S170

**Depends on:** `2026-12-28_1040-cancel-team-invitation-removes-entry.md`

## TLDR

The cold review of v0.9.1 (change `v0-9-1-account-roles`, PR #113, merged into dev) approved it with minor findings. The owner chose on 2026-12-30 to fix them inside v0.9.3. This spec takes the documentation gaps; the app findings are S171, and the `request_team_link` fix (behaviour F4) is in S165, whose migration already redefines that function.

## Goal

The backend docs list every pgTAP file and state the column-grant rule, and the v0.9.1 theme says what really changed the schema.

## Non-goals

- Any code, migration or test change.

## Legacy behaviour reference

NEW (docs only). Review reports, git-ignored and read-only: `/home/zgietmt/Documents/Development/gameGrid-flutter/.ai/.tasks/v0-9-1-account-roles/reviews/integration/` (architect F1, F2; repo-rules F1). Line numbers in the reports are at commit 56c3979; check them against this branch.

## Design notes

- `supabase/CLAUDE.md` (the pgTAP list, about line 61): add `team_invitation_entry` (repo-rules F1).
- `supabase/CLAUDE.md`, the S140 bullet: the standing rule "a new `teams` column that clients write needs a column grant in its own migration" (architect F1). Today it lives only as a comment in `20261228120000_team_invitation_entry.sql`.
- `specification/roadmap.md`, the v0.9.1 theme: replace "Frontend only, no schema change" with a sentence saying that only S136 is frontend only (architect F2).

## Files to create / change

| Path | Purpose |
|---|---|
| `supabase/CLAUDE.md` | pgTAP list, column-grant rule |
| `specification/roadmap.md` | v0.9.1 theme sentence |

## Service API

None.

## Controller API

None.

## l10n keys

None.

## Acceptance criteria

- [ ] Every file in `supabase/tests/` is named in `supabase/CLAUDE.md`.
- [ ] `supabase/CLAUDE.md` states the `teams` column-grant rule.
- [ ] The v0.9.1 theme no longer says the whole release has no schema change.
- [ ] `scripts/audit_claude_md.sh` and `scripts/check_specs.sh` pass.

## Tests to write

None (docs only).

## Open questions

None.

## Done when

The standard checklist.
