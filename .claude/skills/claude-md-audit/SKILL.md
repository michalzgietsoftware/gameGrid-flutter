---
name: claude-md-audit
description: Use to audit every CLAUDE.md (root, lib/*, supabase/, test/) and agent_docs/*.md against the real file tree. Reports stale paths and files missing from a folder's file map. Run whenever files are added, removed or renamed, before opening a PR, and before a release.
---

# CLAUDE.md audit

Keeps the nested CLAUDE.md network truthful. Rule: any change that adds, removes or renames files in a folder must update that folder's CLAUDE.md in the same PR.

## Steps

1. Run `scripts/audit_claude_md.sh` from the repo root. It reports:
   - `STALE   <doc> -> <path>`: a backticked path in a CLAUDE.md or `agent_docs/*.md` that does not exist.
   - `MISSING <doc> lacks <dir>/<name>`: a direct child of a folder with a micro CLAUDE.md that the doc never mentions.
   Exit code is non-zero when anything is reported (CI runs the same script).
2. Fix only unambiguous findings: update the file-map line, remove the stale reference, add the missing row (one line: file - responsibility).
3. Things the script cannot see; check by hand with Grep/Read:
   - the "Who calls whom" and "Invariants" sections still match the code (imports, layering);
   - Project Structure and Dev Commands in the root `CLAUDE.md` match `pubspec.yaml`, `l10n.yaml`, `scripts/`;
   - skills named in docs exist under `.claude/skills/`;
   - folders that grew past ~5 files or ~400 LOC per file have (or need) their own micro CLAUDE.md.
4. A folder with files but no CLAUDE.md (under `lib/`, `supabase/`, `test/`) is a finding: propose one using the template (Responsibility, File map, Who calls whom, Invariants, Where new behaviour goes, Size).
5. Re-run the script until it exits 0 (max 3 rounds), then report:

```
CLAUDE.md audit: PASS | FAIL
  STALE / MISSING lines from the script
  Manual findings: ...
```

Decisions that change meaning (which of two contradicting docs is right) go to the user.
