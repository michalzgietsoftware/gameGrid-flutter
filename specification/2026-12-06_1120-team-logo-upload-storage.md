# S29 Team logo upload to Supabase Storage (optional, NEW)

**Status:** Deferred (2026-12-06, Backlog) | **Release:** Backlog | **ID:** S29

**Depends on:** `2026-12-06_1110-team-create-edit-dialogs.md`

## TLDR

OPTIONAL new capability: pick an image (web and mobile) and upload it to a `team-logos` Supabase Storage bucket, storing the public URL in `teams.logo_url`. The old app only accepted a URL text field; nothing uses Storage.

## Goal

Let organisers upload a logo instead of hosting one, while keeping the URL field as an advanced option.

## Non-goals

- No image cropping/editing; no migration of existing URLs.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- DLG-ADD-TEAM (URL-only logo; 'there is no image upload anywhere in the old app').

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<timestamp>_team_logos_bucket.sql` | create | bucket `team-logos` (public read), policy: authenticated users can write under `<league_id>/` only for leagues they own |
| `lib/services/storage_service.dart` | create | `uploadTeamLogo(leagueId, bytes, mime)` -> public URL |
| `lib/services/supabase/supabase_storage_service.dart` | create | impl |
| `lib/pages/league/team_dialog.dart` | change | image picker button (`image_picker`/`file_selector`) |
| `pubspec.yaml` | change | add picker dependency |

## Service API

```dart
abstract class StorageService {
  Future<Result<String>> uploadTeamLogo(String leagueId, Uint8List bytes, String mimeType);
}
```

## Controller API

None in this spec.

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`.

| Key | EN | PL |
|---|---|---|
| `teamLogoUpload` | Upload logo | Wyślij logo |
| `teamLogoTooLarge` | Image must be smaller than 1 MB | Obraz musi być mniejszy niż 1 MB |
| `teamLogoBadType` | Use a PNG, JPEG or WebP image | Użyj obrazu PNG, JPEG lub WebP |

## Design notes

**Decision (2026-12-06, owner):** logo upload to Storage is deferred to the Backlog (needs a backend migration). Team logos and app branding reuse the existing VolleyRef logo asset (S73). Record: `docs/decisions/0006-optional-extras-scope.md`.

## Acceptance criteria

- [ ] Max 1 MB, PNG/JPEG/WebP only, validated before upload; error messages localised.
- [ ] Storage policy mirrors league ownership; anonymous read allowed (public logos).
- [ ] URL text field remains and wins when both are set.
- [ ] Orphaned files are acceptable (documented).

## Tests to write

- `test/services/storage_service_test.dart`: path building and validation (pure parts)
- `test/pages/league/team_dialog_upload_test.dart`: picker result fills the URL

## Open questions

None. Resolved 2026-12-06: deferred to the Backlog. Until then team logos use the URL field plus the default avatar from the VolleyRef logo (S73).

- 2026-12-09 (S90, S103): S103 introduces the first Storage bucket (`team-person-photos`, private, signed URLs, client re-encode). When this spec is revived, reuse that pattern; team profiles (S92) also get a `logo_url` that this upload could fill.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
