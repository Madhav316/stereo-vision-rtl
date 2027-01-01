set -eu
cd "$(dirname "$0")"
tmp=$(mktemp -d)
cp reference.py matcher.sv tb.sv "$tmp/"
cd "$tmp"
python3 reference.py
if [ "${1:-}" = python ]; then exit 0; fi
iverilog ${IVL:+-B"$IVL"} -g2012 -o sim matcher.sv tb.sv
vvp sim
yosys -p 'read_verilog -sv matcher.sv; synth -top matcher -noabc; check; stat; ltp -noff' > synth.log
grep -E 'Yosys [0-9]|Longest topological|cells|\$_|Found and reported' synth.log | tail -17
echo "Temporary outputs in $tmp"
