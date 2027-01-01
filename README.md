# stereo-vision-rtl

Streaming integer disparity for indoor mobile robot perception. The [DDR replay adapter](replay/README.md) feeds synchronized grayscale frames to the [four-lane core](stereo.sv). The 5×5 SAD search covers disparities 0–15. Supported matches are not calibrated depth or evidence that a path is clear.

## First review

- [ ] Check the [pixel order, border codes, tie policy and coordinated restart](docs/architecture.md) against the replay client. Match frame IDs externally.
- [ ] Run the checks below. Review [coverage](MATRIX.md), the [independent specification and proof limits](dv/README.md), and the [source hashes](PROVENANCE.md).
- [ ] Confirm the actual Blackboard part and revision. Run the Vivado trial below and inspect unconstrained paths, setup, hold and BRAM inference before relying on 100 MHz.

## Reproduce from repository root

Use little-endian Linux, Bash, sha256sum, Python 3.12, Icarus 12, Verilator 5.032, g++, make and Yosys 0.52 with ABC. Use a clean Python virtual environment.

~~~bash
python3 -m pip install numpy==2.6.0 opencv-python-headless==5.1.0.95
bash host/run.sh          # [host registers] frame retirement, stalls and recovery
bash replay/run.sh        # Packed AXI reads, skew, faults and VGA comparison
# Independent DDR proof and scoreboard: see dv/ddr/README.md
bash dv/check.sh          # Independent scalar oracle, protocol tests and SAT
bash run.sh               # M2 proof, Verilator regression and xc7 mapping
bash stereo-m1/run.sh     # Serial RTL, reference and OpenCV comparison
~~~

For a shorter run use `bash run.sh proof`, `bash run.sh sim` or `bash run.sh map`. The M2 script prints a scratch directory. Audit traces go under dv/out/. The [M1 review questions and resources](stereo-m1/README.md) include a proposed UVM plan.

## Evidence and decision

| Lanes | xc7 LUT primitives | FF | BRAM36 / DSP | Peak replay queue, pairs | Cycles before next frame |
|---|---:|---:|---:|---:|---:|
| 2 | 2,481 | 2,298 | 2 / 0 | 27,822 | −18,064 / −18,065 |
| 4 | 4,006 | 2,696 | 2 / 0 | 2 | +285,635 / +285,635 |

In the original M2 test only four lanes met both simulated 640×480 at 30 FPS deadlines under the [specified stalls and 100 MHz assumption](MATRIX.md). Mapping is pre-route. The baseline checked 2,473,600 outputs. Independent DV checked 5,920 per lane configuration and proved local transitions with abstract RAM reads. Exhaustive byte differences, witnesses for each SAD total and minimum-mask tests do not cover all images.

## Next milestones

1. Run `vivado -mode batch -source vivado.tcl -tclargs 4` for provisional xc7z007sclg400-1. Repeat for 2. Archive timing and utilization summaries after checking route completion. No bitstream or verified clock yet.
2. Prove end-to-end ordering, line history and winner equivalence, then progress under fair stalls. Add UVM reset and skew coverage. Current formal checks leave these obligations open.
3. Bridge the [tested frame registers](host/README.md) to the PS and add DDR output capture. Check cache synchronization, output capture and sustained queue occupancy on hardware. Physical board, dual camera input, calibration, obstacle decisions and safety validation remain open.

Local tags `m1`, `m2`, `m2-dv` distinguish the serial baseline, streaming implementation and independent verification snapshot.
