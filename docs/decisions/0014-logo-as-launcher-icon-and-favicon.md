# 0014 VolleyRef logo as launcher icon and favicon

**Date:** 2026-12-07 | **Decided by:** owner | **Specs:** S77

## Decision

The VolleyRef logo (`assets/images/volleyref_logo.png`) is the app's launcher icon (Android, iOS) and the web favicon and PWA icons. `flutter_launcher_icons` generates them (`dart run flutter_launcher_icons`) and the generated files are committed.

## Reasoning

The Flutter scaffold icons would otherwise ship in the installed app and in the browser tab. The same brand mark already appears in the app (`AppLogo`, S73), so no new artwork is needed for now.

## Consequences

The source is the 192x192 logo until the owner supplies a 1024x1024 original (`hitl-todo.md`). Then the generator is rerun. The file list is in spec S77.
