set -eu
python3 frames.py
for w in 40 640; do
 h=10; if [ "$w" = 640 ]; then h=480; fi
 for n in 2 4; do
 dir=obj_${w}_$n
 verilator -Wno-WIDTH --cc --exe --build -j 4 --top-module stereo -GW=$w -GH=$h -GLANES=$n --Mdir "$dir" -CFLAGS "-DWIDTH=$w -DHEIGHT=$h -DLANE_COUNT=$n" stereo.sv bench.cpp > "$dir.log"
 "$dir/Vstereo"
 done
done
