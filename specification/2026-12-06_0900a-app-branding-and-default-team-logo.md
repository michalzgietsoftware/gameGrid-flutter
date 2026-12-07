# S73 App branding and default team logo from the VolleyRef asset

**Status:** Done | **Release:** v0.1.0 Foundation | **ID:** S73

**Depends on:** `2026-12-06_0900-app-shell-theme-layout.md`

## TLDR

NEW. Reuse the existing VolleyRef logo (copied from the referee app, `web/icons/Icon-192.png`, 192x192 PNG, about 21 KB, now `assets/images/volleyref_logo.png`) as app branding and as the default team avatar when a team has no logo URL. Registers the asset in `pubspec.yaml`, adds an `AppLogo` component for the top bar, landing page and auth screens, and a `TeamAvatar` component that shows the team logo URL or falls back to the default.

## Goal

One consistent brand mark and no broken or empty team avatars while logo upload (S29) is deferred.

## Non-goals

- No logo upload (S29, Backlog), no new artwork, no launcher-icon or favicon generation (a later spec may reuse the same file).
- No change to `teams.logo_url` semantics: it stays an optional URL.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- DLG-ADD-TEAM (logo is an optional URL text field), SCR-LANDING (header brand). NEW scope; no legacy equivalent.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `assets/images/volleyref_logo.png` | already copied | source asset (provenance: referee app `web/icons/Icon-192.png`) |
| `pubspec.yaml` | change | register `assets/images/volleyref_logo.png` under `flutter: assets:` |
| `lib/components/app_logo.dart` | create | `AppLogo({double size = 32})`, `Image.asset` with `semanticLabel` from l10n |
| `lib/components/team_avatar.dart` | create | `TeamAvatar({String? logoUrl, double size})`: `Image.network` with `errorBuilder` and empty-URL fallback to the default asset (circular crop) |
| `lib/components/CLAUDE.md` | change | list the two components |
| `test/components/team_avatar_test.dart` | create | tests |
| `test/components/app_logo_test.dart` | create | tests |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

| Key | EN | PL |
|---|---|---|
| `appLogoSemantics` | GameGrid logo | Logo GameGrid |
| `teamAvatarSemantics` | Team logo | Logo drużyny |

## Acceptance criteria

- [x] `assets/images/volleyref_logo.png` is registered in `pubspec.yaml` and loads in a widget test (no missing-asset exception).
- [x] `TeamAvatar(logoUrl: null)` and `TeamAvatar(logoUrl: '')` render the default asset; a non-empty URL renders a network image whose `errorBuilder` shows the default asset.
- [x] `AppLogo` has a localised semantics label; no hardcoded strings.
- [x] Consumers (S17 top bar, S26 team list, S33 match row, S40 standings, S43 match page) use `TeamAvatar`/`AppLogo` when they land; this spec only provides the components.

## Tests to write

- `test/components/team_avatar_test.dart`: null, empty, URL, URL error
- `test/components/app_logo_test.dart`: renders asset with semantics

## Open questions

None. Decided 2026-12-06 (owner): reuse the VolleyRef logo asset for branding and default team avatar; the logo file is the owner's own asset.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/CLAUDE.md`, the repo's name for AGENTS.md) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

- `lib/design/tokens.dart`: added `AppLayout.logoSize = 32` so the `AppLogo` default is a token, not a literal (no literal sizes outside `lib/design`). `lib/design/CLAUDE.md` updated. The `AppLogo({double size = 32})` signature is unchanged. Reason: project rule on tokens.
- `lib/components/app_logo.dart` exports the `brandLogoAsset` constant, which `team_avatar.dart` reuses (single source for the asset path). Not a separate file.
- `TeamAvatar` also treats a whitespace-only URL as empty (default asset, no network request). Reason: a blank `teams.logo_url` would otherwise request an invalid URL.
- Tests: `team_avatar_test.dart` has an extra blank-URL case and `app_logo_test.dart` has extra size, asset-load and PL-label cases beyond the two listed in the spec. Additions only; no acceptance criterion changed.
- Checklist wording: "micro maps (`lib/**/AGENTS.md`)" read as `CLAUDE.md`, as the repo uses CLAUDE.md files.
