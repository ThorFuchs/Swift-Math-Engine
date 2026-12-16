#!/bin/zsh
# Runs the Apple PCC model over img/*.png. Start it in Terminal.app: PCC refuses
# calls whose output goes to a pipe, so each call gets a pseudo-terminal via `script`.
# Usage: zsh pcc.zsh [limit]      then: python3 collect_pcc.py
cd "${0:A:h}"
PROMPT=$(python3 -c 'import run; print(run.PROMPT)')
mkdir -p results/pcc-raw
n=0
for f in $(python3 -c 'import json; print("\n".join("img/%s.png" % s["id"] for s in json.load(open("corpus.json"))))'); do
  id=${f:t:r}
  (( n++ )); [[ -n $1 && $n -gt $1 ]] && break
  [[ -s results/pcc-raw/$id.txt ]] && ! grep -q "not available\|rror" results/pcc-raw/$id.txt && continue
  t0=$EPOCHREALTIME
  script -q results/pcc-raw/$id.txt fm respond --model pcc --image "$f" "$PROMPT" > /dev/null
  printf '%.2f\n' $(( EPOCHREALTIME - t0 )) > results/pcc-raw/$id.sec
  echo "[$n] $id: $(tr -d '\r' < results/pcc-raw/$id.txt | head -c 80)"
done
