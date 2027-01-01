set -euo pipefail
cd "$(dirname "$0")"
(cd .. && sha256sum -c dv/BASELINE.sha256)
mkdir -p out
for n in 2 4; do
  yosys -p "read_verilog -sv ../stereo.sv; chparam -set LANES $n stereo; hierarchy -top stereo; proc; flatten; opt; memory_collect; dffunmap; opt_clean; check -assert; write_smt2 -wires out/vga$n.smt2" > "out/vga$n.log"
  python3 -u refine.py "$n" | tee "out/refine$n.log"
done
