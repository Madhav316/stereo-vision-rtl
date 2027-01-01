set -euo pipefail
cd "$(dirname "$0")"
export PYTHONPATH="$PWD${PYTHONPATH:+:$PYTHONPATH}"
mkdir -p ../out/ddr
cd ../out/ddr
yosys -p 'read_verilog -sv ../../../replay/reader.sv; prep -top reader; check -assert; write_smt2 -wires reader.smt2' > reader.log
python3 -u ../../ddr/prove.py | tee proof.log
COMPILE_ARGS="${IVL:+-B$IVL} -Ptest_top.W=32 -Ptest_top.H=8" \
 make -B -f "$(cocotb-config --makefiles)/Makefile.sim" SIM=icarus TOPLEVEL_LANG=verilog \
 VERILOG_SOURCES="$PWD/../../../stereo.sv $PWD/../../../replay/reader.sv $PWD/../../../replay/test_top.sv" \
 COCOTB_TOPLEVEL=test_top COCOTB_TEST_MODULES=ddr_test
