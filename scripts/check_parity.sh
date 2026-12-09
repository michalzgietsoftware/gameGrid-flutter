#!/usr/bin/env bash
# Checks docs/parity-checklist.md (S50) against docs/legacy/behaviour-inventory.md:
#   - every inventory id (headings and Q-* rows) appears exactly once as a checklist row
#   - no checklist row id is missing from the inventory
#   - every status is one of done, partial, deviation, deferred, unverified
#   - every deviation row links a decision record, a spec or a Q-id in its notes
#   - every done row names an existing test file
#   - every test path mentioned in the checklist exists
# Exit code 1 when anything is reported. Plain bash and grep/awk only.
set -u
cd "$(git rev-parse --show-toplevel 2>/dev/null || dirname "$0"/..)" || exit 2

INV=docs/legacy/behaviour-inventory.md
CHK=docs/parity-checklist.md
ID_RE='(SCR|TAB|DLG|API|DB|RULE|Q)-[A-Z0-9-]*[A-Z0-9]'
errors=0
fail() { echo "parity: $1"; errors=$((errors + 1)); }

[ -f "$INV" ] || { echo "parity: missing $INV"; exit 1; }
[ -f "$CHK" ] || { echo "parity: missing $CHK"; exit 1; }

# Inventory ids: heading lines (## to ####), the RULE-* bullets of section 4 and the Q-table rows of section 9.
inv_ids=$(grep -E '^(#{2,4} |- RULE-|\| Q-[0-9]+ )' "$INV" | grep -oE "\b$ID_RE" | sort -u)
inv_count=$(printf '%s\n' "$inv_ids" | grep -c .)

# Checklist id rows: first table cell is exactly an inventory-style id.
rows=$(grep -E "^\| (SCR|TAB|DLG|API|DB|RULE|Q)-[A-Z0-9-]*[A-Z0-9] \|" "$CHK")
row_ids=$(printf '%s\n' "$rows" | awk -F'|' '{gsub(/ /, "", $2); print $2}')

for id in $inv_ids; do
  n=$(printf '%s\n' "$row_ids" | grep -cx "$id")
  if [ "$n" -eq 0 ]; then
    fail "inventory id $id has no row in $CHK"
  elif [ "$n" -gt 1 ]; then
    fail "inventory id $id appears $n times in $CHK"
  fi
done

while IFS= read -r id; do
  [ -z "$id" ] && continue
  printf '%s\n' "$inv_ids" | grep -qx "$id" || fail "checklist id $id is not in the inventory"
done <<< "$row_ids"

# Per-row checks: columns are inventory id | covered by spec | test file | status | notes.
while IFS= read -r line; do
  id=$(printf '%s' "$line" | awk -F'|' '{gsub(/ /, "", $2); print $2}')
  tests=$(printf '%s' "$line" | awk -F'|' '{print $4}')
  status=$(printf '%s' "$line" | awk -F'|' '{gsub(/^ +| +$/, "", $5); print $5}')
  notes=$(printf '%s' "$line" | awk -F'|' '{print $6}')
  case "$status" in
    done|partial|deviation|deferred|unverified) ;;
    *) fail "$id: status '$status' is not one of done, partial, deviation, deferred, unverified" ;;
  esac
  if [ "$status" = deviation ]; then
    if ! printf '%s' "$notes" | grep -qE 'docs/decisions/|S[0-9]{2,3}|Q-[0-9]{2}|0[0-9]{3}'; then
      fail "$id: deviation without a decision record, spec or Q-id in notes"
    fi
  fi
  if [ "$status" = done ] && ! printf '%s' "$tests" | grep -qE '`(test|integration_test_db|supabase/tests|netlify)/'; then
    fail "$id: done without a test file"
  fi
done <<< "$rows"

# Every test path mentioned anywhere in the checklist must exist.
paths=$(grep -oE '`(test|integration_test_db|supabase/tests|netlify)/[A-Za-z0-9_./-]+`' "$CHK" | tr -d '`' | sort -u)
for p in $paths; do
  [ -e "$p" ] || fail "test path $p (in $CHK) does not exist"
done

echo "parity: inventory ids $inv_count, checklist rows $(printf '%s\n' "$row_ids" | grep -c .), test paths $(printf '%s\n' "$paths" | grep -c .)"
if [ "$errors" -gt 0 ]; then
  echo "parity: $errors problem(s)"
  exit 1
fi
echo "parity: OK"
