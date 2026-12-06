# S73 App branding and default team logo from the VolleyRef asset

**Status:** Draft | **Release:** v0.1.0 Foundation | **ID:** S73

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

- [ ] `assets/images/volleyref_logo.png` is registered in `pubspec.yaml` and loads in a widget test (no missing-asset exception).
- [ ] `TeamAvatar(logoUrl: null)` and `TeamAvatar(logoUrl: '')` render the default asset; a non-empty URL renders a network image whose `errorBuilder` shows the default asset.
- [ ] `AppLogo` has a localised semantics label; no hardcoded strings.
- [ ] Consumers (S17 top bar, S26 team list, S33 match row, S40 standings, S43 match page) use `TeamAvatar`/`AppLogo` when they land; this spec only provides the components.

## Tests to write

- `test/components/team_avatar_test.dart`: null, empty, URL, URL error
- `test/components/app_logo_test.dart`: renders asset with semantics

## Open questions

None. Decided 2026-12-06 (owner): reuse the VolleyRef logo asset for branding and default team avatar; the logo file is the owner's own asset.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
