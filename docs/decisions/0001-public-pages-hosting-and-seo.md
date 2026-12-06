# 0001 Public pages hosting and SEO

**Date:** 2026-12-06 | **Decided by:** owner | **Specs:** S47, S67, S68

## Decision

Option C plus D. The app stays one Flutter Web build. A Netlify edge function injects per-page `<title>` and Open Graph meta for `/matches/*` and `/leagues/*` (data from Supabase with the anon key). `/policies/*` are plain static HTML files, notably `/policies/volleyref*` which the referee app store listings point to.

## Reasoning

Link previews (WhatsApp, Slack, Facebook) get real titles at low cost and with one UI codebase. The edge function is for bots only: humans always get the Flutter app. Policy pages stay robust for store reviewers and crawlers without JS. Organic search for full public league content is NOT a goal (no SSR).

## Consequences

S47 becomes this record. S67 (static policy pages) and S68 (edge meta injection) are new specs; S46 (Flutter policy pages) is superseded by S67. S53 (cutover) depends on S67 and S68.
