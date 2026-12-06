#!/usr/bin/env bash
# Audits every CLAUDE.md against the real file tree.
#   STALE   : a backticked path in a CLAUDE.md / agent_docs/*.md that does not exist
#   MISSING : a direct child (file or dir) of a folder with a micro CLAUDE.md that the doc never mentions
# Planned (not yet existing) files must be written WITHOUT backticks.
# Exit code 1 when anything is reported. Run from anywhere; operates on the repo root.
set -u
cd "$(git rev-parse --show-toplevel 2>/dev/null || dirname "$0"/..)" || exit 2

stale=0
missing=0
docs_checked=0

# Paths owned by other workflows or created at runtime.
skip_path() {
  case "$1" in
    specification/*|docs/legacy/*|.env|.env.*|build/*|coverage/*|supabase/.temp/*|lib/l10n/generated/*) return 0 ;;
  esac
  return 1
}

# Bare names (no slash) are resolved anywhere in the repo.
exists_anywhere() {
  [ -n "$(find . -name "$(basename "$1")" -not -path './.git/*' -not -path './.dart_tool/*' -not -path './build/*' -print -quit 2>/dev/null)" ]
}

mapfile -t docs < <(find . -name CLAUDE.md -not -path './build/*' -not -path './.dart_tool/*' -not -path './node_modules/*' | sed 's|^\./||' | sort)
for f in agent_docs/*.md; do [ -e "$f" ] && docs+=("$f"); done

for doc in "${docs[@]}"; do
  docs_checked=$((docs_checked + 1))
  dir=$(dirname "$doc")
  while IFS= read -r p; do
    case "$p" in *'<'*|*'*'*|*'{'*|*' '*|http*|*'://'*|--*) continue ;; esac
    p="${p%/}"
    [ -z "$p" ] && continue
    skip_path "$p" && continue
    if [ -e "$p" ] || [ -e "$dir/$p" ]; then continue; fi
    case "$p" in */*) ;; *) exists_anywhere "$p" && continue ;; esac
    echo "STALE   $doc -> $p"
    stale=$((stale + 1))
  done < <(grep -oE '`[A-Za-z0-9_./-]+(/|\.(dart|md|arb|yaml|yml|toml|sh|sql|ts|json|example))`' "$doc" | tr -d '`' | sort -u)
done

# MISSING: every visible direct child of a micro-guide folder must be named in its CLAUDE.md.
for doc in "${docs[@]}"; do
  [ "$(basename "$doc")" = "CLAUDE.md" ] || continue
  dir=$(dirname "$doc")
  [ "$dir" = "." ] && continue
  for entry in "$dir"/*; do
    [ -e "$entry" ] || continue
    name=$(basename "$entry")
    [ "$name" = "CLAUDE.md" ] && continue
    grep -qF -- "$name" "$doc" || { echo "MISSING $doc lacks $dir/$name"; missing=$((missing + 1)); }
  done
done

echo "Audit: $docs_checked docs checked, $stale stale, $missing missing"
[ "$stale" -eq 0 ] && [ "$missing" -eq 0 ]
