#!/usr/bin/env bash
# LOC gate for hand-written Dart: warn at >= 500 lines, fail at >= 1000.
# Generated files (lib/l10n/generated, *.g.dart, *.freezed.dart) are excluded.
set -u
cd "$(git rev-parse --show-toplevel 2>/dev/null || dirname "$0"/..)" || exit 2
WARN=${LOC_WARN:-500}
FAIL=${LOC_FAIL:-1000}
rc=0
while IFS= read -r f; do
  n=$(wc -l < "$f")
  if [ "$n" -ge "$FAIL" ]; then
    echo "::error file=$f::$f has $n lines (limit $FAIL)"; rc=1
  elif [ "$n" -ge "$WARN" ]; then
    echo "::warning file=$f::$f has $n lines (soft limit $WARN)"
  fi
done < <(find lib test -name '*.dart' -not -path 'lib/l10n/generated/*' -not -name '*.g.dart' -not -name '*.freezed.dart' | sort)
[ "$rc" -eq 0 ] && echo "LOC check passed"
exit "$rc"
