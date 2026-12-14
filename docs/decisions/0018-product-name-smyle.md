# 0018 Product name SMYLE-volley (temporary)

**Date:** 2026-12-14 | **Decided by:** owner | **Specs:** S121

## Context

GAMEGRID is a registered trademark in the United States, so the product cannot keep the name GameGrid.

## Decision

- The product is renamed to **SMYLE-volley**. SMYLE stands for "Start Managing Your League Easily". The owner treats the name as a temporary option; a later rename must stay cheap.
- Only what a user sees changes (S121): the app name, tab title, manifest, link previews, launcher labels, the brand text of the policy pages, QR download file names, the l10n strings and the referee link fallback page.
- Internal identifiers stay: the Dart package `game_grid`, the class `GameGridApp`, the Android and iOS application ids, the deep link scheme `io.gamegrid.app`, the Supabase `project_id`, container names, the repository name and the example domains in tests. Changing them breaks the referee app contract, the Supabase redirect allow-list and installed apps, and they are not visible to users.
- Documentation, specs and the legacy files keep the old name until a later rename spec; new text should say SMYLE-volley.

## Consequences

- A final rename (package, ids, repository, domain) is a separate decision and spec, once the name is settled.
- The deep link scheme `io.gamegrid.app` and the web policy URLs are not changed here; if the trademark issue reaches the store listing, a new scheme needs the referee app, `supabase/config.toml` and the auth allow-list changed together.
