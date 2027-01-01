# Verification matrix • executed unless marked
Bit-exact scoreboard uses M1 Python integral-image SAD. RTL independently shifts taps and reduces absolute differences. OpenCV StereoBM has different semantics, so it is not the bit oracle. Seeds 717 for images and 590 for stalls. Frame contents include random texture, known shifts, unmatched texture, flat and periodic ties.

| Scope and risk | Expected contract and construction | Observed coverage |
|---|---|---|
| Exhaustive abs8, sign or truncation | Ordered bytes, 256², compare against integer magnitude | 65536/65536, Icarus |
| Exhaustive result values, carry loss | 25×255=6375 fits 13 bits. For s=255q+r use q maximal differences, one residual if nonzero, then zeroes | 6376/6376 totals in lane, one witness per sum |
| Exhaustive minimum subsets, tie priority | Nonempty subsets of 16 offsets, assign members 0 and others 6375, lowest set bit wins | 65535/65535 masks in a chain of actual choose units. Abstract costs, not all physically realizable |
| Combinational SAT, comparator correctness | Independent signed 9-bit magnitude and cost-first then d ordering, arbitrary two 17-bit keys including sentinel codes | Yosys proof succeeded over 2^16 and 2^34 input domains |
| Sequential SAT, data corruption or phantom output | Reset empties slots and output. Slot flags follow acceptance/consumption, good pair advances to LOAD with saved bytes, bad marker latches fault. Pending output only in WAIT_PAIR or DRAIN, stable while stalled absent reset | Both VGA variants passed one-step induction over arbitrary current state satisfying pending-output invariant, reset establishes base. RAM cut to unconstrained values. No formal proof of FIFO progress, memory or full pixel arithmetic |
| Exact image coordinates, borders and order | Each LOAD matches pair bytes and raster counters. Check every valid output against d, cost, SOF, EOL, and completion counts. Hold during stall, then watch 20 extra cycles | 2×(8000+2×614400)=2,473,600 accepted output comparisons, zero mismatches |
| Small scenes, wrong disparity and ambiguous texture | 40×10, shifts 0…15, flat, maximal contrast, independent noise, period-3 shift 2 | 20 frames per variant. Each hit 32/32 d × ready/blocked valid bins. Periodic tie selects 2 over 5,8,11,14 |
| Framing and reset, stale state | Missing/extra SOF and early/missing EOL on each input, fault and halt required. Interrupt five FSM states and blocked output | 8/8 faults and 6/6 reset scenarios per variant on small geometry. Reset checks empty output and clear fault. Not a reset × coordinate sweep |
| Stress and skew, cropping and duplication | Independently gate new L/R offers with probabilities 3/4 and 2/3, sink ready 2/3. Hold valid offers. Force first cycle blocked on every SOF or EOL | Both skew directions, both builds. Each variant saw 20+2+2 forced SOFs and 200+960+960 forced EOLs including paced runs |
| Full VGA pacing, headroom | Two prerecorded frames, shift 7 then independent noise. Check exact frame-end deadlines | See below. No real DDR, timing closure, camera or UVM execution |

## Reachability and limits
For incoming (u,v), taps are current row through v−4, and u through u−4 on left or u−19 on right. Before writing column u, its memory holds the four preceding rows by induction on row number. After four rows arbitrary RAM initialization is irrelevant. After 20 column shifts prior-line history is irrelevant. Valid comparisons require u>=19 and v>=4. Subtracting 2W+2 from raster index gives center (u−2,v−2) there. The 621×476 supported centers leave 11,604 invalid tokens including line wraps and drain. Testing every output against a coordinate-indexed oracle catches displacement even when markers agree.

For one lane the 50 pixel bytes give 2^400 possible ordered patches. Across 16 candidates the shared footprint is 25+100 bytes, 2^1000 assignments. Min reduction preserves the lexicographically smallest prefix by induction. Registering the previous group index aligns it with its differences. The scalar and comparator proofs, all-sum witnesses and frame tests do not exhaust these patches or arbitrary protocol histories.

## VGA schedule
At a hypothetical 100 MHz, schedule active arrivals at floor((frame×420000 + y×800 + x)×1000/126) cycles. This models 800×525 total at 30 Hz, a 12.6 MHz source, 640×480 active. Right offers lag three clocks. Sink blocks first 12 cycles of each 257 plus first cycle of each SOF/EOL. External peak counts arrived pairs minus the lesser accepted count before handshake, including in-service head. Each RTL input slot peaked at one. Peak replay backlog is simulated with an unbounded queue. It does not set a universal FIFO bound.

| Lanes | Random stress batch cycles / effective FPS | Paced frame completion cycles from start | Slack to next SOF, cycles | Peak queued pairs |
|---|---|---|---|---:|
| 2 | 6,862,618 / 29.14 | 3,351,397 and 6,684,731 | −18,064 and −18,065 | 27,822 |
| 4 | 4,500,027 / 44.44 | 3,047,698 and 6,381,031 | +285,635 and +285,635 | 2 |

The two-lane run passes correctness but misses the selected deadlines. Completion intervals are about one frame for both. Negative slack alone does not prove sustained backlog growth. Four lanes meet both simulated deadlines with 2.85635 ms to spare at the assumed clock. The paced finite_batch_fps field excludes trailing blanking, so do not use it as sustained throughput. RTL clock feasibility, long-run burst tolerance and physical throughput remain open.
