#!/bin/bash
# Usage tests: real searches against the live shops, checking the app's promises on every result
# (no ads, working https links, budget respected, product type matched, excluded words absent,
# no duplicates, at least two sources answering). Needs internet. Run: ./scripts/usage_test.sh
set -uo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product pf >/dev/null 2>&1 || { echo "build failed"; exit 1; }
PF=.build/release/pf

QUERIES=(
  "casti wireless noise cancelling sub 500 lei"
  "noise cancelling headphones under 300 eur"
  "mechanical keyboard tkl"
  "tastatura mecanica"
  "air fryer 5l"
  "laptop backpack waterproof under 300 lei"
  "iphone 15 case"
  "aspirator robot fara sac"
  "sony wh-1000xm5"
  "cafea boabe arabica"
  "rasnita cafea manuala"
  "insulated travel mug 500ml"
  "parfum femei"
  "tricou bumbac barbati"
  "yoga mat"
  "hrana pisici sterilizate"
  "lego technic"
  "monitor 27 inch 144hz"
  "bormasina fara fir"
  "smartwatch without subscription"
)

pass=0; fail=0
for q in "${QUERIES[@]}"; do
  if $PF --no-apple --check "$q"; then pass=$((pass+1)); else fail=$((fail+1)); fi
  sleep 1
done
# Nonsense must give nothing rather than random products.
if $PF --no-apple --check --expect-none "xqzv blorptastic"; then pass=$((pass+1)); else fail=$((fail+1)); fi

echo ""
echo "Usage tests: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
