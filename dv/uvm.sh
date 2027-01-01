set -euo pipefail
cd "$(dirname "$0")"
mkdir -p out/uvm
export PYTHONPATH="$PWD${PYTHONPATH:+:$PYTHONPATH}"
cd out/uvm
python3 ../../oracle.py
for n in 2 4; do
  COMPILE_ARGS="${IVL:+-B$IVL} -Pstereo.W=37 -Pstereo.H=8 -Pstereo.LANES=$n" make -B -f "$(cocotb-config --makefiles)/Makefile.sim" SIM=icarus TOPLEVEL_LANG=verilog \
    VERILOG_SOURCES="$PWD/../../../stereo.sv" COCOTB_TOPLEVEL=stereo \
    COCOTB_TEST_MODULES=replay_uvm SIM_BUILD="sim$n"
done
