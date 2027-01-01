set -euo pipefail
cd "$(dirname "$0")"
mkdir -p out
cd out
prove() {
  local kind=$1 n=$2 w=$3 h=$4
  sed '$d' ../../stereo.sv > "$kind.sv"
  cat "../$kind.inc" >> "$kind.sv"
  local abstraction=""
  if [[ $kind == winner ]]; then
    abstraction="select -assert-count $n stereo/w:*sad; cutpoint stereo/w:*sad;"
  fi
  echo "Checking $kind lanes=$n geometry=${w}x$h"
  local prep="read_verilog -formal -sv $kind.sv; chparam -set LANES $n -set W $w -set H $h stereo; hierarchy -top stereo; delete -output stereo/o:*; expose stereo/contract; proc; flatten; $abstraction opt; memory; opt; check -assert"
  yosys -p "$prep; sat -seq 2 -prove-skip 1 -verify -prove contract 1" > "$kind$n.log"
  grep SUCCESS "$kind$n.log"
}
for n in 2 4; do
  prove frame "$n" 640 480
  prove history "$n" 32 8
  prove winner "$n" 640 480
done
bash ../prefix.sh
