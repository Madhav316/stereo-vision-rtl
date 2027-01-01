# StereoVision M2 • FPGA streaming core
For civilian indoor robot perception from prerecorded, synchronized, rectified 8-bit grayscale pairs. This is a disparity experiment. No live capture, physical range validation or safety function. Source is the retrieved M1 ZIP, unmodified in stereo-m1/. frames.py imports its integral-image reference. New RTL is independent of unavailable ECE385 display source.

## Reproduce
From the extracted stereo-m2 directory on little-endian Linux, use Bash, Python 3.12, g++, make, Icarus 12, Verilator 5.032 and Yosys 0.52 with ABC on PATH. Use a Python virtual environment if desired.
```
python3 -m pip install numpy==2.6.0 opencv-python-headless==5.1.0.95
bash run.sh
```
Individual targets are bash run.sh sim, bash run.sh proof and bash run.sh map. Full run prints its scratch path. Keep assertions enabled. The supplied results.txt is an abbreviated transcript. See MATRIX.md for checks. To repeat the separate OpenCV comparison run bash stereo-m1/run.sh python. Generated binaries are synthetic prerecorded frames loaded before RTL clocks run. Each frame stores W×H left bytes, then right bytes, then expected disparity bytes, then little-endian unsigned 16-bit costs. No external dataset needed.

## Integration
stereo.sv top stereo, parameters W>=20, H>=5, LANES=2 or 4, default 640×480 and 4. One clock. Assert synchronous aresetn low for at least one rising edge with sources stopped. Restart both sources at matching SOF. Each input prefix l_ or r_ has data[7:0], valid, ready, user (SOF only), last (EOL every line). AXI4-Stream Video subset with ACLKEN tied high and all bytes valid. No blanking beats. Hold payload and markers until transfer. Output m_ uses the same handshake. m_data=0x0100+d for supported centers or 0x00FF at borders. debug_cost is synchronous with output, 0…6375 or 8191 for borders. Support says the search fits. It guarantees neither texture nor confidence. d=0 has no finite calibrated depth.

An independent one-word slot captures each input. Consume both heads atomically only in WAIT_PAIR with output space. Validate each marker against the current pair index. On error latch fault, stop accepting and require coordinated reset and replay, discarding the partial output frame in the client. No automatic frame ID matching, missing-stream timeout or CDC. A whole missing frame with identical markers is undetectable. Use identical frame IDs in DDR descriptors, enforce paired launch and monitor timeout externally.

LOAD shifts one 64-bit BRAM word per column, storing four previous pairs. Read on pair consumption and write one cycle later. Five row taps shift in the new 16-bit column. Left holds 5 columns, right 20. A working right copy shifts LANES columns per ISSUE, preserving history. Absolute differences register before sum and lexicographic reduction, FINAL consumes the last group. Frame borders never use stale taps. After 2W+2 warmup positions emit one token per pair, then DRAIN emits 2W+2 invalid tokens. No full-frame storage. A blocked result prevents the next computation, while input slots can fill.

## Architecture decision
Choose four lanes for the first integration. At 100 MHz the average budget is 10.8507 cycles/pair. Each supported center takes 3+16/LANES cycles without stalls, including consume, load and final. Unsupported locations take two, then add 1282 drain cycles. Ideal frame work is 3,276,046 cycles (two) or 2,093,662 (four), excluding startup. Two has little spare capacity. The pacing test includes horizontal and vertical gaps and sink stalls. See MATRIX.md for measured deadlines.

| xc7 mapping | LUT1–6 sum | FDRE+FDSE | CARRY4 | RAMB36E1 | DSP48E1 |
|---|---:|---:|---:|---:|---:|
| 2 lanes | 2481 | 2298 | 345 | 2 | 0 |
| 4 lanes | 4006 | 2696 | 674 | 2 | 0 |

Yosys synth_xilinx -family xc7 -noiopad -flatten. Primitive counts before packing and routing, no PS, AXI DMA or display. ABC and mapping versions can change results. Narrow differences, sums and comparisons use carry logic. Keep DSPs free for later calibrated processing. 640×64 bits = 40,960 bits of line storage. Yosys issued memory replacement warnings for taps and RAMB port resizing warnings. No post-map simulation. Confirm BRAM operation and timing in Vivado.

## Board path
Provisional xc7z007sclg400-1. [Real Digital](https://www.realdigital.org/doc/9c908d94497abb1eac41175d1ab05b88) describes a single Cortex-A9, 512 MB DDR3, J6 HDMI source and lists 60 DSP slices. Use the device-specific [AMD DS190 table 1](https://docs.amd.com/api/khub/documents/juMnxca71Tf2gfjmNyjM8A/content) values of 66 DSPs, 50 BRAM36, 14,400 LUTs and 28,800 FFs. Verify actual board revision before assigning pins. [Board](https://www.amd.com/en/corporate/university-program/aup-boards/blackboard.html) • [schematic](https://www.realdigital.org/downloads/bfea4bfc8ec2d05539fc8e2fa9cd66aa.pdf) • [UG934 video stream guidance](https://docs.amd.com/r/en-US/ug934_axi_videoIP).

Vivado out-of-context trial, unexecuted here
```
vivado -mode batch -source vivado.tcl -tclargs 4
vivado -mode batch -source vivado.tcl -tclargs 2
```
Use the same 10 ns clock and provisional 1.5 ns I/O budgets. Check ooc4/timing.rpt for unconstrained paths and setup/hold, route.rpt for completion and util.rpt for mapping. No bitstream or board constraints included. If the row adder and minimum chain fail, pipeline the tree with delayed group tags and repeat the deadline tests.

Next integrate PS DDR replay with one interleaved L/R 16-bit source and atomic splitter, or paired VDMA readers. Use video-aware SOF/EOL generation and backpressure. For 30 FPS budget 18.432 MB/s read and 18.432 MB/s write before bus overhead. Reserve 614400 bytes per paired frame and the same per output. Compare DDR captures byte for byte against the reference after cache maintenance, include interrupted-frame recovery and measure burst occupancy before sizing FIFOs. HDMI is a potential display sink only. No purchased hardware required.
