# 0017 VolleyRef policy content update

**Date:** 2026-12-10 | **Decided by:** owner (authorised the change of the legal text) | **Specs:** S67

## Context

The published VolleyRef privacy policy was copied verbatim from the legacy Astro pages, which date from v0.3.0. It was false for v0.5.0 and later: it claimed there was no server-side storage, a "Settings > Privacy > Clear Local Data" action that does not exist, and an in-app analytics switch everywhere. It omitted live match sharing, Crashlytics, Remote Config, anonymous Firebase sign-in, quota records and the web viewer.

## Decision

- `web/policies/volleyref/index.html` (EN) and `web/policies/volleyref/pl/index.html` (PL) were rewritten to describe the shipped app. The HTML pages are now the source of truth for the text; the legacy Astro files in `docs/legacy/` are history only and are not edited.
- `scripts/check_policy_pages.sh` no longer compares the text with the Astro source. It checks structure and EN/PL parity (sections, headings, links).
- Facts that only the owner can confirm were checked by the owner on 2026-12-10 (Google Analytics event retention 2 months, Cloud Functions logs 30 days, Firestore region europe-west1, AdMob EU and US-state messages active) or are worded neutrally. New owner-only facts must be marked with `<!-- OWNER CHECK ... -->` comments until confirmed.

## Consequences

- Any change of the legal text needs an owner review. The guard cannot check that the text is true.
- No lawyer review has been done (owner decision). The text was drafted with AI assistance and is not legal advice.
- When player names in shared matches or any other new data flow are enabled, the policy is updated first.
