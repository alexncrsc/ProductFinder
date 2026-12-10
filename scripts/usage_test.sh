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

pass=0; fail=0; failed=(); times=$(mktemp)
while IFS= read -r line; do
  [[ -z "$line" || "$line" == \#* ]] && continue
  q="$(echo "${line%%|*}" | xargs)"; req="$(echo "${line#*|}" | xargs)"
  out="$($PF $APPLE --check --require "$req" "$q")"; status=$?
  echo "$out" | grep -E "^[✓✗]|^     -"
  # "✓   5.1s (first  0.9s) ..." → "0.9 5.1"
  echo "$out" | grep -E "^[✓✗]" | sed -E 's/^[^0-9]*([0-9.]+)s \(first +([0-9.]+)s\).*/\2 \1/' >> "$times"
  if [ $status -eq 0 ]; then pass=$((pass+1)); else fail=$((fail+1)); failed+=("$q"); fi
  sleep 1
done < scripts/queries.txt
# Nonsense must give nothing rather than random products.
if $PF $APPLE --check --expect-none "xqzv blorptastic"; then pass=$((pass+1)); else fail=$((fail+1)); failed+=("xqzv blorptastic"); fi

echo ""
echo "Usage tests: $pass passed, $fail failed"
# Speed: time to the first results shown and to the complete result.
pct() { sort -n | awk -v p="$1" '{ a[NR]=$1 } END { i=int(NR*p+0.999); if (i<1) i=1; printf "%.1f", a[i] }'; }
n=$(grep -c . "$times")
if [ "$n" -gt 0 ]; then
  echo "Speed: first results median $(cut -d' ' -f1 "$times" | pct 0.5)s, p90 $(cut -d' ' -f1 "$times" | pct 0.9)s" \
       "· complete median $(cut -d' ' -f2 "$times" | pct 0.5)s, p90 $(cut -d' ' -f2 "$times" | pct 0.9)s ($n searches)"
fi
rm -f "$times"
for f in "${failed[@]+"${failed[@]}"}"; do echo "  failed: $f"; done
[ "$fail" -eq 0 ]
