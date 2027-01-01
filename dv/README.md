# StereoVision M2 independent verification

From the repository root run `bash dv/check.sh` with Bash, Python 3.12, sha256sum, Icarus 12 and Yosys 0.52 on PATH. The adapted runner checks the exact M2 RTL and protocol definitions and independent verification sources against dv/BASELINE.sha256 before rebuilding dv/out/. Run `bash run.sh` for the original regression. Original archive digests are recorded in [provenance](../PROVENANCE.md). Trace columns show pre-edge cycle, zero-based output number, expected and actual hex (16-bit word followed by zero-extended cost), and acceptance. Repeated rows represent stalls. See final PASS lines for counts.

## 1. Specification

One rising edge per step. W=640, H=480, L in {2,4}, default 4. F=WH, D=2W+2, G=16/L. B_k denotes unsigned k-bit words.

* I = B1 reset_n × (B1 valid × B1 SOF × B1 EOL × B8 pixel)^2 × B1 sink_ready.
* O = B1² input_ready × B1 fault × B1 output_valid × B1 SOF × B1 EOL × B16 data × B13 cost.
* Abstract S comprises two optional input tokens, sticky fault, current frame prefix P of at most F stereo pairs, next output ordinal q in [0,F], optional pending output, phase wait/load/issue(g)/final/drain and optional active pair. Initial reset empties all buffers and P, clears fault, q=0, phase wait. Invalid payload is unconstrained. Prefix and q describe the current generation even if the previous last beat is pending.
* λ exposes pending token and fault. Ready_i = reset_n AND !fault AND empty_i. Transfers require valid AND ready AND reset_n.
* δ applies reset first. Otherwise remove an accepted output, capture accepted inputs, and use only pre-edge slot heads for pairing. Wait with both heads, no fault and output space (empty or retiring) consumes both. Compare both markers with (p=0, p mod W=W−1), p=|P|. Any mismatch sets fault and stops pairing until reset. Otherwise save pair and enter load. Load appends pair at (x,y)=(p mod W,floor(p/W)). If x≥19 and y≥4 execute G issue clocks in order then final. Otherwise finish on load. Finish emits for p≥D, advances to wait except at p=F−1 when drain starts. Drain emits on every edge with space. Each emission installs token q and increments q. At q+1=F restart P,q,phase with empty prefix, zero, wait, retaining pending token and any prefetched slots. Unmentioned state holds.
* For (a,b)=(q mod W,floor(q/W)), output markers are (q=0,a=W−1). For 17≤a≤W−3 and 2≤b≤H−3 define C_d = Σ over u,v in [−2,2] of |left(a+u,b+v)−right(a+u−d,b+v)|. Minimize (C_d,d) lexicographically for d=0…15. Emit (256+d,C_d). Else emit (255,8191).
* Environment uses binary synchronous signals, at least one low reset edge with sources stopped initially and at coordinated abort. Discard partial results and restart both at SOF. Sources hold valid and all token bits until accepted or reset, independently. Correct-frame claims require identical ordered frame identities, rectification, raster order, exactly F pixels per channel and correct markers. Fault tests explicitly relax markers. No constraint on sink stalls for safety. Progress requires continued clock, no subsequent reset or error, eventual provision of each required token independent of ready, and infinitely recurring sink ready. No finite fairness bound. Deadline tests additionally assume the exact replay in bench.cpp and 100 MHz.

## 2. Cardinalities

Use structural binary state × raw inputs per edge, including unreachable encodings. There are 24 input bits. State bits = 3 phase + 2 flags + 20 slots + 38 coordinates + 11 warm + 16 pair + 8 group + 17 best + 40960 RAM + 64 old + 1800 taps/work + 200L registered differences + 33 output/fault = 42972+200L. Thus 2^43396 or 2^43796 cases per edge. This excludes simulator loop integers and combinational nets. Legal histories have no fixed length. Even fixed-marker VGA pixel content alone has 2^4915200 possibilities. One independent patch pair has 2^400, one full search footprint 2^1000 (25+100 bytes with overlap). Neither exhaustive frame nor exhaustive patch simulation is feasible under 10^7 cases.

## 3. Feasible projections

Original exhaustive.sv visits (i,j) in [0,255]² exactly once, expected |i−j|. For each t=0…6375 it fills successive differences greedily with min(255,remainder) against zero, expected t. For each mask 1…65535 assign set bits cost zero and others 6375, expect the lowest set bit. These bijections enumerate projections only. The mask test uses a separate 16-comparator chain. It does not establish image realizability of every mask.

## 4. Partition, proof and simulation

For arithmetic, equal absolute differences imply equal contribution, equal sum implies equal cost, equal minimum mask implies equal disparity only. For framing classify each slot by occupancy, valid and marker agreement, phase by group, position by warm/support/EOL/EOF, sink by empty/blocked/retiring and fault/reset by value. These predicates determine branch selection. Preserve exact counters for future boundaries and payloads for data checks. They are symbolic in local proofs. No representative image stands for all histories.

The original math SAT miter proves magnitude against signed subtraction and packed choice against explicit cost-first comparison for every binary operand. Each row ≤1275 fits 11 bits and five rows ≤6375 fit 13. The lane registers 25 independent differences on issue and holds otherwise. Explicit extensions make every unsigned partial sum fit. A group at offset gL reads bytes gL+j through gL+j+4. The next issue uses registered differences and prev=gL. At prev=0 the seed exceeds every legal key. Each comparator preserves the least prefix key by induction. FINAL folds the last group. This arithmetic argument presupposes correct window contents and scheduling.

For history, each good load at x writes newest pair plus three preceding pairs from the read at take. Induction on row count gives four prior rows after four complete rows. The current pair forms the fifth. After 20 loads in a line every right tap and all five left taps are current-frame data. Low byte corresponds to newest column, so shift by d selects x−d. Thus stale reset RAM cannot influence a supported patch under ideal RTL memory semantics. At p≥D the corresponding q=p−D, so a=x−2,b=y−2 on support. For x<2 wrap lands in the preceding row's right border. The first D loads emit nothing, then F−D finishes and D drain edges produce F tokens. The last D centers lie outside support. This is a manual refinement argument, with no machine proof of the complete history relation.

check.sh extends the original protocol theorem in a scratch copy. Arbitrary RAM read data overapproximates every concrete read. Two SAT time points with arbitrary initial registers and only the second checked prove a universal single-transition implication, not a two-cycle reset trace. Reset establishes legal (pending implies wait or drain), and the step preserves legal and stalled output. Therefore the stall invariant holds indefinitely by induction. Slot balance, capture, marker fault, reset coordinates, valid recurrence, border emissions, marker generation from internal counters and load/issue progression are local equalities. No ignored cells in this added proof. monitor.sv supplies additional concurrent SVA templates, unbound and unexecuted. Connect lp,rp as {SOF,EOL,data}, payload as {data,cost,SOF,EOL}, phase as state, N as lanes and reference queue from the spec. Disable the progress assertion for error and unfair runs.

For progress, a pending beat eventually retires under fairness. Empty slots eventually fill. A pair consumes in wait, then finishes after 1 or G+2 additional edges. No output can block this active work. Drain decreases remaining tokens on each available edge. Induction over finite F gives conditional progress in the abstract model. Ideal work from first take through final drain emission = 2F+(G+1)(W−19)(H−4)+D, or 3276046/2093662 edges, excluding final retirement. No universal wall-clock bound.

Independent oracle.py/tb.sv exercise 37×8, 16 shifts, maximum contrast, flat, periodic and random frames under skew and stalls. Each lane configuration saw 4480 borders, 1224 unique minima, 72 eight-way and 144 sixteen-way ties including 72 maximum costs. Baseline 40×10 covers all disparity × stalled bins, eight malformed markers and six reset contexts. VGA replays shift 7 and random under random and paced flow. These sample integration and scheduling beyond the local proofs.

### Frame proof for issue #2

Run `bash dv/check.sh` for the suite or `bash dv/frame.sh` for the new obligations. Logs in dv/out/ end in the lane count. Each two-sample SAT query takes an arbitrary pre-state and checks one transition. Observers are appended in scratch files. No initial RAM values are assumed.

**Order.** In frame.inc, p and q count completed pairs and installed outputs modulo F. Outside drain, q=max(0,p−D), warm=max(0,D−p). In drain p=0, warm=0 and F−D≤q<F. Reset establishes the invariant. The step proves preservation, phase transitions, wrap, installation iff (finish ∧ p≥D) or (drain ∧ space), and FINAL iff supported on installation. Every supported installation has (x,y)=(a+2,b+2). These statements hold for VGA with arbitrary backpressure and skew. The separate step proof links markers to those counters.

Let Aᵢ count accepted inputs, B atomic takes, E installations and R retirements since reset. Summing the proven slot and pending recurrences gives Aᵢ−B=fullᵢ and E−R=valid, including simultaneous retirement and replacement. Each slot retains its head until take. Thus take k pairs accept k on both streams. Each good take starts one load, each completed sequence increments p once, and no later take intervenes. Each installation advances q once, blocked beats hold, and retirement preserves installation order. This gives no loss or duplication in a continuing legal epoch. These identities are manual consequences of the transition proofs. Abort discards the suffix. A marker error consumes the offending pair and prevents further work until reset.

**History.** history.inc checks a constant arbitrary column c on 32×8 with real RAM, plus all taps. At take old′=mem[x]. At load only c=x can change and its new low-first sequence is (pair,old₀,old₁,old₂). Induct on visits to c. After k writes this frame, entry j equals pair(c,k−1−j) for j<min(k,4). After loading column x, byte j of tap h equals channel(x−j,y−h) when h≤y, j≤x and within tap depth. The shift recurrence supplies the induction step. Reset invalidates the history logically while data registers persist. The parameter-general composition is manual. No size lifting by SAT is claimed.

**Winner.** winner.inc cuts exactly L lane SAD wires to unconstrained 13-bit values shared by reference and RTL. In group zero the reference takes its first candidate unconditionally. Later groups require best.d<prev. Each strict improvement chooses a lower score, retaining the earlier index on equality. SAT proves next best or the registered FINAL word and cost for every such group. The premise follows by induction since a completed group g has winner index <(g+1)L and the next prev is (g+1)L. This includes ties across groups. It does not connect the cut wires to pixels.

**Reachability.** prefix.sh checks no pending token at samples 2…12 after reset at sample 1. Later resets are allowed. A separate existential query drives reset, left only, right only, then neither. The negated witness must fail at sample 4, demonstrating an aligned SOF take. The intentional FAIL in cover logs is required by `-falsify`. The bounded check alone says nothing after sample 12. Simulation witnesses drain, supported pixels and ties.

**Python UVM replay.** Install `python3 -m pip install pyuvm==4.0.1 cocotb==2.0.1` in the active environment with Icarus and make. Run `bash dv/uvm.sh` from the root. The subscriber checks oracle data, framing, input order, earliest possible presentation and stall stability. It flushes on synchronous reset while a supported token is blocked. Opposite SOF skews straddle reset. A periodic sink pattern missed the aggregate coverage target, so the adjusted test forces a stall on the first unseen winner of each disparity. Coverage counts presentations across both epochs including the aborted one. Both runs passed with 5,920 retirements after restart and 20 quiet clocks. They reuse the same 37×8 images. No SystemVerilog UVM simulation is claimed.

## 5. Completeness

|Property|Formal statement|Method|Status|
|---|---|---|---|
|Pixel|d=abs(a−b)|exhaustive sim + SAT|all 65536|
|Choice|z=min_lex(a,b)|formal SAT|all 2^34 ordered key pairs|
|Cost and ties|C≤6375, d=min argmin|width and fold argument + exhaustive projections|conditional on correct operands and sequence, integrated sampled|
|Reset|low ⇒ next empty, wait, counters zero, warm D|formal step|proved VGA both L, payload don't-care|
|Admission|ready_i=reset_n ∧ ¬fault ∧ empty_i|direct RTL identity|all cycles|
|Slots|outside reset, full′=(full ∧ ¬take) ∨ accept, head′=accept?token:head|formal step|proved VGA both L|
|Pair/error|good take ⇒ next load with both bytes, fault′=fault ∨ bad take outside reset|formal step|proved relative to internal position|
|Hold|active stalled ⇒ next valid and identical token|formal induction|proved after reset|
|Output|valid′=emit ∨ blocked, emitted markers match internal q, nonfinal emit gives border|formal step|proved outside reset|
|Groups|load ⇒ base′=0, issue ⇒ base′=(base+L) mod 16 and prev′=base|formal step|proved outside reset|
|Order|p,q advance once per finish, installation respectively, supported coordinates align|SAT induction + count argument|VGA both L, arbitrary stalls, legal epochs|
|History|column recurrence and row shifts|formal step + manual induction|32×8 both L, VGA history composition open|
|Winner|strict minimum with earlier ties, packed result|formal step + prefix argument|VGA both L, symbolic scores|
|Reset prefix|no pending result at samples 2…12|bounded proof|both L, skew cover reached at 4|
|Restart|output sequence restarts at q=0|sampled pyuvm|each L passed 32/32 disparity × ready and 3/3 signed skew bins|
|Frame|accepted outputs equal ordered F-token spec including markers, costs and drain|sampled + manual derivation|5920 independent per L, 8000 small and 614400 per VGA schedule per L in baseline, zero observed mismatches|
|Liveness|fair correct frame ⇒ eventually F retirements|abstract argument + sampled RTL|no unbounded RTL temporal proof|
|Deadline|retire by next replay frame start|sampled|two lanes fail by 18064 and 18065 clocks, four pass by 285635 each|

Open work includes machine composition of VGA history, SAD and output data and temporal fairness checking. DDR adapters are outside this DUT. The independent simulation watchdog is 100000 cycles, not a proof depth. No assumption reachability proof for all combinations. Valid frames witness joint satisfiability. Fault and malformed scenarios are excluded by correct-frame assumptions and tested separately. Invalid data, partial-abort output semantics beyond client discard, identity mismatch, missing streams, timeout, X propagation and unsupported parameters have no broader guarantee. No mapped equivalence, hardware, BRAM collision model validation, Vivado place/route, physical timing or robot safety verification. Yosys mapping warnings remain for review.

## 6. Human review

Confirm pixel order, disparity sign, lowest-tie policy, sentinel encoding, crop and restart contract with the consuming system. Check synchronized frame IDs externally, source hold and fairness, replay buffering, clock and actual Blackboard XC7Z007S part. Review the arbitrary-read abstraction, memory inference and manual induction premises before relying on them. Validate calibration, texture, occlusion and the treatment of zero disparity independently before using disparity for obstacle avoidance.
