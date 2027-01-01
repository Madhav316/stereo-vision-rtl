# Indoor mobile robot stereo • milestone 1
Clean starter. No existing RTL imported. Synthetic rectified pairs only. This is a correspondence experiment, unsuitable as a robot safety interlock.

## Run from the extracted stereo-m1 directory
Use Python 3.12+ in an isolated environment, Bash, Icarus Verilog 12 with vvp and Yosys 0.52 on PATH.
```
python3 -m pip install numpy==2.6.0 opencv-python-headless==5.1.0.95
bash run.sh python
bash run.sh
```
Keep Python assertions enabled. Each run uses a fresh temporary directory. The full run prints its path for vectors.hex, sim and synth.log. results.txt captures a reference run.

## What works
reference.py computes integer SAD via integral images. For center (x,y) in the left image, compare against (x−d,y) for d=0…15. Use 5×5 unsigned 8-bit patches, absolute differences up to 255, row sums up to 1275 (11 bits), total up to 6375 (13 bits). Strict improvement keeps the smallest d. Full search support requires x=17…637, y=2…477 at VGA. Else emit d=255 and software cost=65535. Zero is a valid match with no finite range. Positive ties can also be ambiguous.

matcher.sv consumes 16 accepted 400-bit patch pairs per center, raster order within each patch, same byte order in both. Index is implicit. Hold inputs on stall. Synchronous high reset discards partial groups. Result valid after candidate 15, held until accepted. No framing or line memory yet. tb.sv reads 11,200 vectors with bubbles and output stalls. The independent Python checker sums individual pixels and minimizes (cost,d) at two extreme centers plus 98 seeded samples per scene. RTL checks cost and d on valid cycles and total transfers.

OpenCV StereoBM uses prefiltering, texture and uniqueness checks and fractional refinement. Compare signed 16-bit output /16, discard negative values (min disparity 0), report valid fraction and mean absolute difference from custom SAD over x=20…635, y=4…475. Shifts 0,1,7,15 must recover exactly throughout the custom ROI and BM must exceed 95% valid with error under 0.25 px there in the comparison crop. Shift 19 has no true candidate. Flat identical and opposite constant frames force ties at costs 0 and 6375. BM rejected both in this run. Never treat a positive argmin as proof of an obstacle.

## Next stages and exit criteria
1. Align externally synchronized, rectified grayscale streams. Use per-camera elastic FIFOs with frame IDs from capture, x/y counters, TUSER[0] SOF and TLAST EOL. Transfer only on VALID && READY. Pair equal tags atomically. Require 640 beats/line and 480 lines/frame. Drop partial frames on mismatch, overflow or reset, flag error, invalidate downstream partial frame and seek matching SOFs. Do not infer simultaneous exposures from SOF alone. Pass skew, missing-line and resynchronization tests.
2. Store four prior paired rows (5120 bytes) in read-before-write RAM banks. At each pair advance five rows of horizontal taps (5 left columns, 20 right). At incoming (u,v) center is (u−2,v−2). Clear horizontal eligibility each line. Delay raster metadata 1282 pair positions and inject 1282 drain slots after EOF, generating invalid border tokens. Buffer next frame during drain or backpressure. Freeze taps during candidate groups. Pass exact 307200-token/frame comparison including borders and back-to-back frames.
3. Evaluate four offsets per cycle in four groups. Pipeline absolute differences, balanced sum tree, group minimum then running minimum with d as secondary key. Carry group index, coordinates and validity through elastic stages. Register AXI outputs via skid buffers. Emit 16-bit data with d in [7:0], support in bit 8, rest zero. Regenerate SOF and EOL from output coordinates. Hold all fields while stalled. Pass the throughput and protocol tests below.
4. For equal rectified principal points and calibrated f in pixels and B in mm, supply rounded positive uint32 fB. depth_mm floors fB/d, reserves 0 for unknown including missing calibration, no support and d=0. Otherwise use calibrated reprojection Q. Validate against measured indoor distances before choosing disparity range or thresholds. Require texture, uniqueness and left-right checks plus spatial agreement before reporting near regions. Keep unknown distinct from clear space. Establish error, detection and latency limits from the robot requirements before deployment.

## Capacity and PPA
640×480×30 gives 9.216 M active pairs/s, 18.432 MB/s input and 18.432 MB/s output at 16 bits each, excluding overhead. Parallel line banks read and write four 16-bit words per pair each direction (147.456 MB/s combined). A padded 16-bit cost volume consumes 9,830,400 bytes/frame and 294.912 MB/s just to write. Stream minima instead. Doubling range doubles candidate work and expands right taps.

Budget all pixels conservatively at 16 candidates each, 147.456 M candidates/s or 3.6864 billion absolute differences/s. Serial II=16 at hypothetical 100 MHz yields 6.25 M pairs/s. Four lanes II=4 yield 25 M pairs/s before stalls. Including drain, require at least (307200+1282)×30×4/100e6 = 37.018% useful cycles rounded up. Two lanes suffice ideally at 100 MHz. Measure sustained accepted frames and worst backlog. Continuous active bursts can exceed the average due to blanking. Size FIFOs by maximum cumulative arrivals minus service over burst intervals using camera timing and bounded stalls. Unlimited stalls defeat finite buffering.

Yosys generic synth -noabc on matcher only yielded 4680 cells including 22 enabled synchronous reset flops and a 55-step topological path. No time units. For comparable variants fix device or characterized library, voltage, temperature, RAM mapping, tool versions, placement seeds, IO budgets and clock uncertainty. Constrain 10 ns as a trial, check unconstrained paths, report post-route setup/hold slack, utilization, RAMs, frame rate under identical traffic and power from identical activity traces with annotation coverage. Compare energy per accepted frame. No target PDK, routed timing or measured power here.

## UVM plan (unexecuted)
Two active camera agents, sink ready agent and reset sequencer. Virtual sequences randomize independent gaps, skew, line length, duplicate SOF, missing EOL, reset during candidate 15 or stalled output, 0/1/2–15/16+ stall cycles, periodic textures, noise, occlusions and exposure offsets. Input monitors reconstruct accepted frames independently. Scoreboard queues reference.py outputs by frame and coordinate, compares every accepted output and metadata, flushes aborted epochs, detects extras and requires empty queues after bounded drain. Add a watchdog only under explicit sink fairness.
Assert valid && !ready |=> valid && $stable({data,user,last}) outside reset, counters stable without transfers, TLAST iff accepted x=639 on transfers, SOF only at origin, no cross-frame pairing, cost <=6375 on valid matcher results. Cover all disparities, tie and overflow boundaries, corner/edge/interior × stall length, error type × recovery, reset × group position. Close with zero mismatches/assertion failures and all reachable bins hit or reviewed exclusions.

## Primary reading
- [AMD UG934 video framing](https://docs.amd.com/r/en-US/ug934_axi_videoIP)
- [OpenCV calibration and reprojection](https://docs.opencv.org/4.x/d9/d0c/group__calib3d.html)
- [OpenCV StereoBM implementation, 4.x for background](https://github.com/opencv/opencv/blob/4.x/modules/calib3d/src/stereobm.cpp)
- [Accellera UVM standard and reference implementations](https://www.accellera.org/downloads/standards/uvm)

## Design review questions
1. Why start at x=17? How many supported centers?
2. Can 12 bits hold the SAD? Which test exposes overflow?
3. What does replacing < with <= change?
4. What happens at d=0 or when true d=19?
5. Why might BM return 113 when RTL says 7?
6. What breaks if only the data stalls?
7. Can one lane sustain VGA30 at 100 MHz? Why four?
8. How much range resolution separates d=7 and 8 with fB=30000?
9. Does a 55-step path pass 10 ns?
10. Why do aligned SOFs still need frame IDs?

## Answer key and checks
1. 17−15−2=0 is the leftmost right tap. 621×476=295596 centers, checked for each scene.
2. 4095 < 25×255=6375. The opposite constants case checks the actual maximum.
3. Last tie wins, yielding 15 on flat input. Scalar tuple ordering and RTL flat tests require 0.
4. Division by zero is undefined. A 19-pixel shift can alias to an arbitrary in-range winner. The out-of-range run illustrates disagreement.
5. 113/16=7.0625 px. Fractional refinement can shift even a correct integer minimum.
6. Metadata or taps advance independently, mislabeling pixels. Stall checks must include sidebands.
7. 100/16=6.25 < 9.216. Four lanes give more stall margin than the two-lane minimum.
8. Floor values 4285 and 3750 mm differ by 535 mm. Integer disparity is coarse at long range.
9. Unknown until mapped delays and routing are timed. A gate count supplies no clock guarantee.
10. Losing one frame can pair different capture times even when both heads indicate origin. Inject a dropped frame to check recovery.
