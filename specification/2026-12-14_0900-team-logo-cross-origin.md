# S117 Team logo from any HTTPS host (web)

**Status:** Draft | **Release:** v0.7.1 Branding and sharing | **ID:** S117

**Depends on:** `2026-12-06_0900a-app-branding-and-default-team-logo.md`, `2026-12-06_1105-team-list-tab.md`, `2026-12-06_1110-team-create-edit-dialogs.md`

## TLDR

A team logo set by URL does not show on the deployed web app when the image host sends no CORS header: Flutter web (CanvasKit) fetches images with XHR, the browser blocks the response and `TeamAvatar` silently shows the default brand image. The fix is `webHtmlElementStrategy: WebHtmlElementStrategy.fallback` on the network image, so the browser loads the image through an `<img>` element when the XHR fails. Owner bug report 2026-12-14 (example host: `volleybox.net`, which returns the image but no `Access-Control-Allow-Origin`).

## Goal

The logo from a valid `http(s)` image URL is shown wherever `TeamAvatar` is used, whether or not the host allows CORS. The default image still appears only for no URL or a URL that is not an image.

## Non-goals

- No logo upload and no storage (S29 stays in the Backlog; it is the way to remove third-party requests).
- No change of `validateLogoUrl`, the CSP (`img-src` already has `https:`) or the team model.
- No image proxy and no caching layer.

## Legacy behaviour reference

- RULE-LOGO and the team avatar (S73). NEW scope: bug found on the first production deploy.

## Behaviour

- `TeamAvatar` builds `Image.network(url, webHtmlElementStrategy: WebHtmlElementStrategy.fallback, ...)`. On mobile and in tests the parameter has no effect.
- The `errorBuilder` stays: a URL that is not an image, a 404 or an `http://` URL blocked as mixed content still shows the default brand image.
- The avatar keeps exactly one semantics node (S78).
- Security note (owner question 2026-12-14): an `<img>` does not run scripts (also for SVG), the host already receives the request today (it sees IP and User-Agent; `Referrer-Policy: strict-origin-when-cross-origin` limits the referrer to the origin), and the app never reads the pixels. No new exposure; third-party requests disappear only with S29.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/components/team_avatar.dart` | change | `webHtmlElementStrategy: fallback`, doc comment names the CORS reason |
| `test/components/team_avatar_test.dart` | change | the network image uses the fallback strategy; error still shows the default image |
| `lib/pages/dev_gallery/avatar_section.dart` | change (optional) | one more labelled example: a valid image URL without CORS (a note only; the gallery is dev tooling) |

## Service API and Controller API

None.

## l10n keys

None.

## Acceptance criteria

- [ ] `TeamAvatar` passes `WebHtmlElementStrategy.fallback` to `Image.network` (widget test inspects the `Image` widget's provider or the `Image.network` arguments).
- [ ] No URL, a blank URL and a failing URL still show the default brand image; one semantics node in every state.
- [ ] The CSP in `netlify.toml` is unchanged; `pubspec.yaml` has no new dependency.
- [ ] Manual check on the deployed site (owner): a team whose logo URL is `https://volleybox.net/media/upload/teams/1633085909GNND9.png` shows that image on the team card and in the match row, in light and dark mode, and a scrolling list of 20 teams stays smooth.

## Tests to write

- `test/components/team_avatar_test.dart` (extended)

## Open questions

1. Is a platform view per avatar acceptable for a list of about 20 teams (the web `<img>` fallback creates one HTML element each)? Default: yes; the owner checks scrolling on the deployed site. If it is not smooth, the Backlog thread is S29 (upload to Supabase Storage).

## Done when

The standard checklist; the owner sees the logo on the deployed site.
