# S09 CI: analyze, test, ARB check, web build

**Status:** Done | **Release:** v0.1.0 Foundation | **ID:** S09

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
| `scripts/check_arb_sync.sh` | create | optional duplicate of the Dart test for quick local use (not created, see Backtrack) |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [x] Workflow uses `subosito/flutter-action` with a pinned channel/version from `.fvmrc` or `pubspec.yaml`.
- [ ] Pull requests fail when analyze or tests fail.
- [x] `flutter build web --dart-define=...` succeeds with placeholder values.
- [x] Cache of pub dependencies enabled.

## Tests to write

- `(workflow run)`: green run on a PR is the test

## Open questions

- Do we keep the Claude code-review workflows from the old repo? Not specced; owner choice.

## Done when

- [ ] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

- Verified locally (not a PR run): `gen-l10n` drift check clean, `dart format --set-exit-if-changed` clean, `flutter analyze` clean, `flutter test --coverage` 118 tests passed, `flutter build web --release` with the four placeholder dart-defines succeeded, `ci.yml` and `build-web.yml` parse as YAML (Dart `yaml` package). Repo scripts: `audit_claude_md.sh` 19 docs, 0 stale, 0 missing; `check_specs.sh` OK (75 specs, 75 ids); `loc_check.sh` passed.
- Acceptance "Pull requests fail when analyze or tests fail" left unticked: it can only be proven by a real PR run (the `(workflow run)` test). "One PR" left open: the PR is not opened yet.
- `scripts/check_arb_sync.sh` not created: the spec marks it optional. The Dart test `test/l10n/arb_sync_test.dart` already runs in the `test` job and with `flutter test`; a shell copy would only drift from it.
- Jobs: the spec's `analyze`, `test` and `build-web` are used as written. The repo-hygiene steps from the old single `checks` job (format, gen-l10n drift, audit, specs, LOC) moved into `analyze`, and the ARB check is not a separate job (it is covered by the Dart test).
- Status check names changed from `CI / checks` to `CI / analyze`, `CI / test`, `CI / build-web`. Branch protection must be updated by the owner (HITL in `hitl-todo.md`).
- Flutter pin: `FLUTTER_VERSION: '3.47.9'` in the `env:` block of `ci.yml` with `channel: stable`. The repo has no `.fvmrc`, and `pubspec.yaml` only pins the Dart SDK constraint (`^3.13.7`), so neither file could be used as the source. The version equals the locally installed `flutter --version` and is a published stable release.
- `build-web` duplicates work: `build-web.yml` already builds the web on pull requests (with repository secrets/variables) to produce the Netlify preview. The `ci.yml` `build-web` job is kept as a secret-free gate with placeholder defines, because the spec requires it and it must not depend on secrets. The duplicate PR build is accepted; `build-web.yml` was not changed.
- Open question (keep the Claude code-review workflows): no such workflows exist in `.github/workflows/`, so nothing was changed. Left to the owner in `hitl-todo.md`.
