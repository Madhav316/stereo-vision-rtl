# DDR reader integration DV

Frozen design e2f605ca87d6c24383568b5566048185509f79c5, reader SHA-256 2eba96f7fde0c71cbc1e4527ce9c790d15476fae097db565f82527e8d0c404f8. From the repository root with the existing replay toolchain, Python 3.12, Icarus 12, Yosys 0.52 and make, run in a virtual environment with Python assertions enabled.

~~~bash
python3 -m pip install z3-solver==4.13.4.0 cocotb==2.0.1
bash replay/run.sh
bash dv/ddr/run.sh
~~~

## 1. Contract

One rising edge per step. F=WH, B=F/64, W=640, H=480 in formal. The independent test uses 32×8 and four matcher lanes. Reader inputs I are reset_n, start, base[32], ARREADY, RDATA[64], RVALID, RLAST, RRESP[2] and two pixel readies. Outputs O are idle/done/error, AR address/valid/len/size/burst, RREADY, two (byte,valid,SOF,EOL) channels and pending[8].

Abstract state S holds mode, descriptor base b, accepted request count k, pending request flag, outstanding beat position, ordered queue Q of uncompleted byte pairs, two sent flags and completed pair count p. λ offers b+128k with (15,3,INCR), accepts responses while outstanding, and presents Q.head separately to each unsent side. SOF iff p=0, EOL iff p mod W=W−1. Pending=|Q| including a half-sent head.

δ resets to empty idle on a synchronous low edge. An idle start accepts aligned b≤2^32−2F or latches error. Reserve 16 words when running with requests left, no outstanding request or held address, and ≤16 resident words. Hold until AR transfer, then increment k and expect beat 0. Each accepted OKAY beat with RLAST iff index 15 appends four little-endian (L,R) pairs in increasing byte order. Mark accepted sides and remove one pair exactly when both sides have accepted it. Advance p once per removal. The last removal pulses done and returns to idle. Any bad response latches error and blocks new issues. Discard residual data and reset together. A missing final RLAST can leave RREADY high until reset.

Assume synchronous binary pins, initial coordinated reset, idle launch pulse, immutable packed rectified frames, single ordered response stream, payload held until handshake and no orphan responses across reset. Independent gates retain blocked offers. For conditional completion require no abort or error, eventual AR acceptance and complete correct responses, eventual service of each pixel and recurring sink ready. There is no unconditional deadline. Count output retirement separately from reader done.

For output ordinal (x,y), use the minimum lexicographic pair (Σ|L(x+i,y+j)−R(x+i−d,y+j)|,d), i,j=−2…2 and d=0…15. Expected word is 256+d with that cost on 17≤x<W−2 and 2≤y<H−2, otherwise 255 with cost 8191. Compare output SOF and per-row TLAST at the output ordinal. No metric depth inference.

## 2. Size

VGA structural state includes 2048 FIFO bits, 13 remaining, 4 beat, 10 pointers, 6 count, 2 slot, 19 coordinates, 2 sent, 2 running/outstanding, 2 done/error and 33 address/valid. Thus |S_RTL|×|I|=2^2141×2^105=2^2246 per edge including unreachable encodings. Even one VGA pair of images has 2^4915200 assignments. There are 33549633 legal VGA bases (2^25−4800+1).

## 3. Enumeration decision

Both spaces exceed 10^7. No exhaustive simulation claim. For each sampled frame the scoreboard enumerates all F output indices exactly once on retirement and rechecks every stalled presentation.

## 4. Induction and classes

Yosys exports the default reader including the actual FIFO array. Z3 checks satisfiable premises and the negation of each conclusion with a 90 s timeout per query. Reset establishes the invariant, and one arbitrary transition preserves it with the ghost base replaced on idle launch. No reset-trace depth limit applies to these local claims.

Write C=count, P=4C−slot, M=remaining and U=outstanding ? 16−beat : 0. Good running states satisfy p+P+64M+4U=307200, C+U≤32 and ARADDR=b+128(4800−M) modulo 2^32. Pending AR implies C≤16 and no outstanding response. The address may wrap after the last request only. Pointer distance modulo 32 equals C modulo 32. Empty has no sent side or consumed slot. At most one side is marked sent.

Empty/1…16/17…31/full distinguish validity, admission and capacity. Beat 15 versus earlier selects RLAST, slot 3 versus earlier selects pop, and the two sent flags distinguish skew. SOF/EOL/EOF select markers and completion. These are branch partitions only. Actual data, addresses, counters and simultaneous push/pop remain symbolic. Since push requires C<32, a write cannot alias an occupied position in the circular queue. Storage, pointer and sent recurrences imply ordering by induction on queue operations. That composition is manual.

## 5. Evidence

|Property|Statement|Method and result|
|---|---|---|
|Reset and reservation|reset ⇒ empty idle, invariant ⇒ invariant′|VGA SMT induction|
|Request|launch at b, advance by 128 only on acceptance, held AR stable, page offset ≤3968|VGA SMT local checks and address invariant|
|Response and failure|accepted beats increment modulo 16, bad descriptor/status/last ⇒ sticky error|VGA SMT step and five directed faults|
|Capacity|P′=P+4push−advance, push ⇒ C<32, advance ⇒ C>0|VGA SMT step|
|Pair order|FIFO write at wr, read at rd and slot, held side stable, advance once per pair|VGA SMT transitions plus manual queue induction|
|Markers and done|SOF/EOL from p, done′ iff last pair advances in a clean epoch|VGA SMT step|
|Integration|each output equals independent tuple and holds during stalls|sampled 768 retirements, 12 bursts, 192 beats, peak 128 pairs, skew −1/0/+1|
|Progress|fair legal descriptor ⇒ eventual F output transfers|sampled only, no temporal proof|

The periodic gate schedule alone missed one skew direction. The final schedule delays left at the second descriptor until right is accepted. Seed 113 exercises disparity 15, maximal contrast with all ties, and independent texture. Bases include the last legal address, a burst ending exactly at a page boundary followed by the next page, and zero. The test aborts mid-burst with one side sent. Misalignment, wrap, failing response and early/missing RLAST each require error before coordinated recovery. The negative control flips bit zero of the first L byte and requires the normal pixel monitor to report that exact mismatch. The original replay runner also passed 1024 small and 614400 VGA outputs plus reader mapping. See dv/out/ddr/proof.log for per-query outcomes.

## 6. Review and limits

Review reset coordination, fixed ID, alignment, byte order, frame IDs, cache synchronization, watchdog and discard policy. The memory is behavioral. No actual DDR timing, camera, ARM driver, CDC, mapped equivalence, board timing or safety claims. No machine proof connects every arbitrary response payload through FIFO and matcher to all frame outputs. Malformed transfers after fault, arbitrary geometries and unbounded starvation remain outside completion claims.
