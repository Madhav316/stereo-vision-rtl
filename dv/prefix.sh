# Run in dv/out after frame.sh. Twelve sampled rising edges, reset at edge one.
set -euo pipefail
for n in 2 4; do
  prep="read_verilog -formal -sv frame.sv; chparam -set LANES $n stereo; hierarchy -top stereo; delete -output stereo/o:*; expose stereo/witness stereo/m_valid; proc; flatten; opt; memory; opt; check -assert"
  reset="-set-at 1 aresetn 0 -set-at 1 l_valid 0 -set-at 1 r_valid 0"
  yosys -p "$prep; sat -seq 12 $reset -prove-skip 1 -verify -prove m_valid 0" > "prefix$n.log"
  grep SUCCESS "prefix$n.log"
  # Force valid left only, then right only, then check atomic take.
  drive="-set aresetn 1 -set l_valid 0 -set r_valid 0 -set-at 2 l_valid 1 -set-at 3 r_valid 1"
  yosys -p "$prep; sat -seq 4 $reset $drive -prove-skip 3 -falsify -prove witness 0 -show-ports" > "cover$n.log"
  grep 'model found: FAIL' "cover$n.log" >/dev/null
  echo "COVER lanes=$n skewed SOF take at sample 4"
done
