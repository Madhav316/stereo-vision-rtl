set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
iverilog ${IVL:+-B"$IVL"} -g2012 -s tb -o "$tmp/test" stereo.sv replay/reader.sv host/frame_control.sv host/tb.sv
vvp "$tmp/test"
yosys -q -p 'read_verilog -sv host/frame_control.sv; synth -top frame_control -noabc; check -assert'
