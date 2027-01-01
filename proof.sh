set -eu
iverilog ${IVL:+-B"$IVL"} -g2012 -s exhaustive -o ex stereo.sv exhaustive.sv
vvp ex
yosys -p 'read_verilog -sv stereo.sv math.sv; prep -top math -flatten; sat -verify -prove ok 1' > math.log
grep SUCCESS math.log
sed '$d' stereo.sv > formal.sv
cat protocol.inc >> formal.sv
for n in 2 4; do
 yosys -p "read_verilog -sv formal.sv; chparam -set LANES $n stereo; hierarchy -top stereo; expose stereo/theorem; proc; flatten; opt; memory -nomap; opt; sat -ignore_unknown_cells -seq 2 -prove-skip 1 -verify -prove theorem 1" > "proof$n.log"
 grep SUCCESS "proof$n.log"
done
