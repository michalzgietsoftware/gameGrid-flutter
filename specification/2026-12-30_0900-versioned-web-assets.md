# S163 Versioned web assets per deploy

**Status:** Done | **Release:** v0.9.3 Polish after the v0.9.2 test | **ID:** S163

**Depends on:** `2026-12-29_1500-ui-polish-after-admin-panel-review.md`

## TLDR

Flutter web emits its assets under fixed names (`assets/fonts/MaterialIcons-Regular.otf`, `assets/FontManifest.json`, ...). The icon font is tree-shaken, so each deploy that uses a new icon ships a different file under the same URL. S162 made `/assets/*` revalidate, but a browser that stored the file under the old one-week header keeps it until that week ends: on 2026-12-29 the test site still drew no `lock_reset` icon from a cached 12 096 B font while the server had the 12 736 B one. This spec serves the assets under a per-deploy path, so a new deploy always loads new URLs.

## Goal

After any deploy, every browser loads the assets of that deploy, whatever it cached before.

## Non-goals

- `main.dart.js`, `flutter_bootstrap.js`, `index.html` (already `no-cache` / `must-revalidate`).
- `canvaskit/` (changes only with the Flutter pin; keeps its week).
- A service worker or offline mode.

## Legacy behaviour reference

NEW (owner test of v0.9.2, 2026-12-29). Builds on S53 (caching headers) and S162 (`/assets/*` revalidation).

## Design notes

- **Build id.** CI passes the short commit sha (the same `git describe` source as `APP_VERSION`, S81) as `BUILD_ID`.
- **Bootstrap.** A custom `web/flutter_bootstrap.js` (Flutter's template tokens `{{flutter_js}}` and `{{flutter_build_config}}`) calls `_flutter.loader.load({ config: { assetBase: "b/<BUILD_ID>/" } })`. The build step writes the id with one `sed` on `build/web/flutter_bootstrap.js` (a placeholder such as `__BUILD_ID__`). A local build or `flutter run` that keeps the placeholder uses no `assetBase` (the plain `assets/` path), so development is unchanged.
- **Netlify.** A rewrite `/b/:build/*` -> `/:splat` with status 200 serves the same files from the versioned path; `/b/*` gets `Cache-Control = "public, max-age=31536000, immutable"` (the path changes with every deploy). `/assets/*` keeps the S162 revalidation for any request that still uses the plain path.
- **Check before choosing.** The generator verifies with a local `flutter build web` and a static server that every request the app makes for fonts, `AssetManifest.bin.json`, `FontManifest.json` and images goes to `b/<id>/assets/...`. If `assetBase` does not cover one of them, that asset is listed in `## Backtrack` with the fallback used (for example a post-build move of `build/web/assets` to `build/web/b/<id>/assets` plus the same rewrite).

## Files to create / change

| Path | Purpose |
|---|---|
| `web/flutter_bootstrap.js` (new) | custom bootstrap with `assetBase` from the build id placeholder |
| `.github/workflows/build-web.yml` | write the build id into `build/web/flutter_bootstrap.js` after `flutter build web` |
| `netlify.toml` | `/b/:build/*` rewrite and immutable header for `/b/*` |
| `scripts/run_e2e.sh` | only if the e2e build needs the placeholder replaced (it must keep working) |
| `agent_docs/ci-cd.md` | the caching section: versioned asset path |

## Service API

None.

## Controller API

None.

## l10n keys

None.

## Acceptance criteria

- [x] A local `flutter build web` with the id written in loads every asset from `b/<id>/assets/...` (checked with the browser's network list or a static server log).
- [x] Without the id (placeholder kept, `flutter run -d chrome`) the app loads `assets/...` as before.
- [x] `netlify.toml` has the `/b/:build/*` rewrite (status 200) and the immutable header for `/b/*`; `/assets/*` keeps `max-age=0, must-revalidate`.
- [x] `build-web.yml` writes the id for every target (production, test, PR preview).
- [x] e2e (`scripts/run_e2e.sh`) still passes.
- [ ] After the test deploy, the network list shows the icon font from `b/<sha>/assets/fonts/...` and the admin panel shows the `lock_reset` icon in a browser that had the old font cached. (Owner check after the test deploy, `hitl-todo.md`.)

## Tests to write

No Dart test (no Dart change). The check is the local build plus the e2e run; the spec records the network evidence in its Backtrack or PR.

## Open questions

- Q-S163-1: if `assetBase` turns out not to cover the font requests, is the post-build move acceptable? Default: yes, with the same rewrite.

## Done when

The standard checklist; on the test site the owner opens the admin panel in the browser used on 2026-12-29 (without a hard reload) and sees the reset-link icon.

## Backtrack

- Evidence (local `flutter build web --release`, build id `abc1234` written with `sed` into a copy of `build/web`, served by a static server that strips `/b/<id>/` like the Netlify rewrite, loaded in headless Brave). Server log: `GET /b/abc1234/assets/FontManifest.json`, `/b/abc1234/assets/fonts/MaterialIcons-Regular.otf`, `/b/abc1234/assets/assets/fonts/Roboto-{Light,Regular,Medium,Bold}.ttf`, `/b/abc1234/assets/packages/cupertino_icons/assets/CupertinoIcons.ttf`. With the placeholder kept the same requests go to `/assets/...` (FontManifest, fonts), as before. `assetBase` therefore covers the font requests; no post-build move is needed (Q-S163-1 not triggered). `AssetManifest.bin.json` and the logo image were not requested on the first screen of this config-less build (the engine loads them lazily); they use the same asset base in the Flutter engine, but this run did not observe them.
- Added `web/flutter_bootstrap.js` to the root `CLAUDE.md` project map (docs rule). `scripts/run_e2e.sh` is unchanged: the e2e build keeps the placeholder and uses the plain `assets/` path.
- The "after the test deploy" acceptance criterion is not checkable in this run (no deploy); it is an owner step.
- Verifier evidence (2026-12-30, Flutter 3.47.9, headless Brave, the same static server, loaded at `/` and at the deep route `/leagues/abc/admin`): with id `abc1234` the server log also shows `/b/abc1234/assets/AssetManifest.bin.json` and `/b/abc1234/assets/assets/images/volleyref_logo.png`, no plain `/assets/` request and no `/leagues/b/...` request (the relative `assetBase` resolves against `<base href="/">`). So every asset the first criterion names was observed under `b/<id>/assets/`.
- The build id comes from `git rev-parse --short=7 HEAD` in `build-web.yml`, the commit `git describe` (`scripts/version.sh`) names, not parsed from its output; the step fails the build if the placeholder stays.
- The "placeholder kept" criterion was checked with a placeholder-kept `flutter build web --release` served statically (same request set under `/assets/...`), which stands in for `flutter run -d chrome`: both use the unchanged `web/flutter_bootstrap.js` without the sed step.
- e2e: `E2E_SKIP_BUILD=1 scripts/run_e2e.sh` passed 6/6 in the verifier's run (19.2 min, local stack); one earlier generator run failed `full_flow.spec.ts:34` once and did not reproduce.
