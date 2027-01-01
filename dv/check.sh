set -euo pipefail
cd "$(dirname "$0")"
(cd .. && sha256sum -c dv/BASELINE.sha256)
mkdir -p out
cp *.sv *.py *.inc out/
cd out
cp ../../stereo.sv .
python3 oracle.py
for n in 2 4; do
  iverilog ${IVL:+-B"$IVL"} -g2012 -s tb -Ptb.N=$n -o test stereo.sv tb.sv
  vvp test > trace$n.csv
  grep PASS trace$n.csv
done
cat ../../protocol.inc | sed '$d' > local.inc
# Overapproximate read data. No claim about storage contents in this proof.
sed -e '$d' -e 's/old<=mem\[x\]/old<=arbitrary/' -e '/reg \[63:0\] old;/a\ (* anyseq *) wire [63:0] arbitrary;' stereo.sv > instrumented.sv
cat local.inc step.inc >> instrumented.sv
for n in 2 4; do
 yosys -p "read_verilog -formal -sv instrumented.sv; chparam -set LANES $n stereo; hierarchy -top stereo; expose stereo/check_all; proc; flatten; opt; memory; opt; sat -seq 2 -prove-skip 1 -verify -prove check_all 1" > step$n.log
 grep SUCCESS step$n.log
done
bash ../frame.sh
