## Summary

<!-- What changes and why. -->

## Spec

<!-- Link to specification/<file>.md and the step number. Required for non-trivial work. -->

## Checklist

- [ ] Spec linked (or change is trivial)
- [ ] Tests added/updated (`flutter test`, pgTAP for database changes)
- [ ] `dart format .`, `flutter analyze` clean
- [ ] l10n: strings added to BOTH `app_en.arb` and `app_pl.arb`, `flutter gen-l10n` run
- [ ] CLAUDE.md of every touched folder updated (`scripts/audit_claude_md.sh` passes)
- [ ] RLS considered: new/changed tables have RLS + policies + pgTAP tests; no reliance on client checks
- [ ] No secrets committed; applied migrations untouched
- [ ] Conventional Commit title
