#!/bin/bash
# Usage tests: real searches against the live shops, in Romanian and English. Checks the app's promises
# on every result (no ads, working https links, budget, product type, excluded words, no duplicates,
# at least two sources answering) and, from scripts/queries.txt, that every result title really contains
# what was asked for. Needs internet. Run: ./scripts/usage_test.sh   (add --apple to use Apple's model)
set -uo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product pf >/dev/null 2>&1 || { echo "build failed"; exit 1; }
PF=.build/release/pf
APPLE="--no-apple"; [ "${1:-}" = "--apple" ] && APPLE=""

pass=0; fail=0; failed=()
while IFS= read -r line; do
  [[ -z "$line" || "$line" == \#* ]] && continue
  q="$(echo "${line%%|*}" | xargs)"; req="$(echo "${line#*|}" | xargs)"
  if $PF $APPLE --check --require "$req" "$q"; then pass=$((pass+1)); else fail=$((fail+1)); failed+=("$q"); fi
  sleep 1
done < scripts/queries.txt
# Nonsense must give nothing rather than random products.
if $PF $APPLE --check --expect-none "xqzv blorptastic"; then pass=$((pass+1)); else fail=$((fail+1)); failed+=("xqzv blorptastic"); fi

echo ""
echo "Usage tests: $pass passed, $fail failed"
for f in "${failed[@]+"${failed[@]}"}"; do echo "  failed: $f"; done
[ "$fail" -eq 0 ]
