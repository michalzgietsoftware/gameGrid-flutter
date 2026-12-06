# S09 CI: analyze, test, ARB check, web build

**Status:** Draft | **Release:** v0.1.0 Foundation | **ID:** S09

**Depends on:** `2026-12-06_0905-l10n-en-pl-and-locale-controller.md`

## TLDR

GitHub Actions workflow running `flutter analyze`, `flutter test`, `flutter build web` (with dummy dart-defines) on PRs and master, plus a Flutter version pin.

## Goal

Replace the old `ci.yml` (lint, tsc, vitest, build) so 'one spec = one PR' has an automatic gate.

## Non-goals

- No deployment (S53).
- No e2e job (S48).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- `.github/workflows/ci.yml` of the old project (lint, type check, unit tests, build).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `.github/workflows/ci.yml` | change | jobs: `analyze`, `test` (with coverage artefact), `build-web` |
| `scripts/check_arb_sync.sh` | create | optional duplicate of the Dart test for quick local use |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [ ] Workflow uses `subosito/flutter-action` with a pinned channel/version from `.fvmrc` or `pubspec.yaml`.
- [ ] Pull requests fail when analyze or tests fail.
- [ ] `flutter build web --dart-define=...` succeeds with placeholder values.
- [ ] Cache of pub dependencies enabled.

## Tests to write

- `(workflow run)`: green run on a PR is the test

## Open questions

- Do we keep the Claude code-review workflows from the old repo? Not specced; owner choice.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
