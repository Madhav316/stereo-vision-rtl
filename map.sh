set -eu
for n in 2 4; do
 yosys -p "read_verilog -sv stereo.sv; chparam -set LANES $n stereo; synth_xilinx -family xc7 -top stereo -noiopad -flatten; check; stat -tech xilinx" > "map$n.log" 2>&1
 tail -35 "map$n.log"
done
