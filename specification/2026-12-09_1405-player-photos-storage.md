# S103 Player photos: private bucket, consent gate and signed URLs

**Status:** Draft | **Release:** v0.10.0 Teams & managers | **ID:** S103

**Depends on:** `2026-12-09_1400-public-team-page-and-visibility-notice.md`

## TLDR

Backend + UI. Managers can add a photo to an adult roster member. The client picks an image, re-encodes it to WebP (JPEG fallback) at most 512 px, which drops EXIF and GPS metadata, and uploads to the private bucket `team-person-photos` at `<team_profile_id>/<person_id>.webp`. Storage RLS lets managers write and read; any other reader may read only when the S95 projection would show that photo (team visible, consent given, not a minor). Pages get 1-hour signed URLs. Deleting the person or the photo deletes the object; a scheduled sweep removes orphans. First use of Storage in this project; S29 (team logo) can reuse the pattern.

## Goal

Photos with the strictest exposure in the feature: consent-gated, revocable, metadata-free.

## Non-goals

- No face detection, cropping UI beyond a square crop, or moderation.
- No team logo upload (S29 stays deferred; it reuses this pattern).
- No photos of minors (S90 D5: checkbox or age below `minor_age_threshold`).

## Legacy behaviour reference

NEW. S29 bucket draft (`team-logos`) for comparison.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_team_person_photos.sql` | create | bucket `team-person-photos` (`public = false`, `file_size_limit = 1048576`, `allowed_mime_types = {image/webp,image/jpeg,image/png}`); `team_people.photo_path text null`; constraint: `photo_path` null when `is_minor`; storage.objects policies; `get_public_team` adds `photo_path` only under the S95 consent rules; `team_photo_object_visible(name text)` helper |
| `supabase/functions/purge-orphan-photos/index.ts` (+ test) | create | scheduled sweep (daily) deleting objects without a matching `team_people.photo_path`, via the Storage API with the function's service role (server only, never in the app) |
| `supabase/tests/team_person_photos.test.sql` | create | pgTAP for storage policies and the projection |
| `lib/services/photo_storage_service.dart` and Supabase implementation and fake | create | upload, delete, signed URL |
| `lib/domain/image_reencode.dart` | create | pure Dart resize/re-encode wrapper (package `image`), strips metadata |
| `pubspec.yaml` | change | `image_picker`, `image` (exact versions in the PR) |
| `lib/pages/teams/person_form_dialog.dart`, `lib/pages/public/public_team_page.dart` | change | photo picker and display |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |
| `supabase/CLAUDE.md`, `lib/services/CLAUDE.md` | change | maps |

## Service API

```dart
abstract class PhotoStorageService {
  /// Re-encodes [bytes] (max 512 px, no metadata) and uploads; returns the stored path.
  Future<Result<String>> uploadPersonPhoto({required String teamProfileId, required String personId,
      required Uint8List bytes});
  Future<Result<void>> deletePersonPhoto(String path);
  /// Signed URL valid for [ttl] (default 1 hour); NotFound when the caller may not read it.
  Future<Result<Uri>> signedUrl(String path, {Duration ttl = const Duration(hours: 1)});
}
```

`TeamRosterService.delete` (S96) calls `deletePersonPhoto` first; a failure is logged and left to the sweep, the row is still deleted (erasure wins).

## Controller API

`TeamEditorController` (S97) gains `Future<Result<void>> setPhoto(String personId, Uint8List bytes)` and `removePhoto(String personId)`.

## l10n keys

| Key | EN | PL |
|---|---|---|
| `personPhotoAdd` | Add photo | Dodaj zdjęcie |
| `personPhotoRemove` | Remove photo | Usuń zdjęcie |
| `personPhotoConsentRequired` | A photo can be shown publicly only with the person's consent. | Zdjęcie może być publiczne tylko za zgodą tej osoby. |
| `personPhotoMinorBlocked` | Photos of people under 18 cannot be added. | Nie można dodać zdjęcia osoby poniżej 18 lat. |
| `personPhotoTooLarge` | The image is too large. | Obraz jest za duży. |

## Acceptance criteria

- [ ] An uploaded file has no EXIF/GPS block (test on a fixture with GPS EXIF).
- [ ] The bucket is private; anon read succeeds only for a consented adult on a visible team; withdrawing consent or making the team private makes new signed URLs fail.
- [ ] Setting `is_minor = true` with a photo is refused until the photo is removed.
- [ ] Deleting a person removes the object (or the sweep does within 24 h; pgTAP/Deno test of the sweep logic with a fake).
- [ ] The app never contains the service-role key (grep in CI unchanged).

## Tests to write

- `supabase/tests/team_person_photos.test.sql`
- `supabase/functions/purge-orphan-photos/index.test.ts`
- `test/domain/image_reencode_test.dart`
- `test/services/supabase/supabase_photo_storage_service_test.dart`
- `test/pages/teams/person_form_dialog_test.dart` (extend)

## Open questions

- Signed URL lifetime 1 hour: default. Shorter lifetimes break cached public pages.
- Whether photos are in scope for v1 at all (lawyer item on image rights); default: last slice, released only after the lawyer confirms.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green; `supabase test db` and Deno tests green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant `CLAUDE.md` maps updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
