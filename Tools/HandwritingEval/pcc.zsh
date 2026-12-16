#!/bin/zsh
# Runs the Apple PCC model over img/*.png. Start it in Terminal.app itself: PCC refuses
# calls from other contexts and when its output goes to a pipe; a file redirect works.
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
  fm respond --model pcc --no-stream --image "$f" "$PROMPT" > results/pcc-raw/$id.txt 2>&1
  printf '%.2f\n' $(( EPOCHREALTIME - t0 )) > results/pcc-raw/$id.sec
  echo "[$n] $id: $(tr -d '\r' < results/pcc-raw/$id.txt | head -c 80)"
done
