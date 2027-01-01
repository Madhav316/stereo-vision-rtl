set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d)
echo "Replay scratch: $tmp"
cp ../stereo.sv reader.sv test_top.sv bench.cpp vectors.py "$tmp/"
cd "$tmp"
python3 vectors.py
for w in 32 640; do
    h=8
    if [ "$w" = 640 ]; then h=480; fi
    verilator --cc --exe --build -j 4 -Wno-WIDTH --top-module test_top -GW=$w -GH=$h \
        --Mdir obj_$w -CFLAGS "-DWIDTH=$w -DHEIGHT=$h" stereo.sv reader.sv test_top.sv bench.cpp > build$w.log
    obj_$w/Vtest_top
done
yosys -p 'read_verilog -sv reader.sv; synth_xilinx -family xc7 -top reader -noiopad; check -assert; stat' > map.log
tail -24 map.log
