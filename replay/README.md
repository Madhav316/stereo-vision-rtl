# Prerecorded stereo replay

Run `bash replay/run.sh` from the repository root with the M2 toolchain. This builds test_top in scratch, runs independent Python vectors through a behavioral memory and the four-lane M2 core, then maps reader alone with Yosys. No board, camera or downloaded image data is needed.

## ARM and PL contract

1. Prepare synchronized rectified unsigned 8-bit planes with identical frame IDs. `vectors.py:pack` interleaves L0,R0,L1,R1,… row-major without stride padding. For VGA reserve 614400 contiguous bytes per descriptor. Place a 128-byte aligned buffer in a DMA-accessible 32-bit address range. Use its device address, never a CPU virtual pointer. Synchronize CPU writes for device access before launch.
2. Connect reader.sv to an AXI read interconnect. Provide a shared clock and active-low synchronous reset. Wire l_* and r_* directly to stereo.sv and return each ready separately. test_top.sv illustrates that connection with extra simulation gates. Supply a stable base_addr and pulse start on an idle edge from control logic. Address and start are PL signals. A CPU register bridge, coherency setup, PS interconnect and software driver remain integration work.
3. The read-only AXI4 subset uses one outstanding fixed-ID transaction, 64-bit beats, 16-beat INCR, 128-byte aligned addresses. Tie unused request sidebands for ordinary nonexclusive reads as required by the system. Route only this master's responses back. Width, protocol and clock conversion belong at the interconnect. Every legal burst ends at or before a 4 KiB boundary. Require W≥20, H≥5, W×H divisible by 64 and frame bytes within signed 32-bit arithmetic. Default VGA and test 32×8 meet these restrictions.
4. The 32-word FIFO admits an address only at occupancy ≤16. At most 16 beats can arrive before the next reservation. A word leaves after four complete pairs. A two-bit handshake history prevents either side from accepting the same pixel twice. Occupancy in pairs is 4×word count minus consumed slots, including any half-accepted head. The next descriptor may start after done, which marks the last **input** pair accepted. Count W×H accepted m_valid/m_ready transfers for output completion. Keep output buffers separate. No output DDR writer is implemented.
5. Reject misalignment or address wrap. Any bad response or unexpected RLAST latches error and blocks new commands. Treat queued data and partial outputs as invalid. On error or M2 fault discard the current frame and coordinate reset across the reader, transport and stereo core so no orphan responses survive. Do not reset only the master with requests in flight. Provide a system watchdog for missing responses. Retry from paired SOF.

## Verification scope

The little-endian C++ model checks every burst address, length, size and type before serving its indexed frame. Test bases begin at offset 3968 within a page. The oracle uses direct signed 5×5 differences across all 16 offsets, descending with replacement on ties. It checks exact 16-bit outputs and 13-bit debug costs including borders. The scoreboard also checks both pixel sequences, channel and output markers, stability while blocked, skew ≤1, done counts, occupancy and trailing duplicates.

Small frames run back-to-back with flat ties, shifts 15 and 7 and unrelated texture. Directed aborts cover pending AR, a half-accepted pair and blocked output. Error tests inject misalignment, address wrap, response failure and early or missing RLAST. VGA uses shift 7 then unrelated texture. Seed 453 drives the memory and stalls. The memory accepts addresses with probability 3/4, delays the first beat by 12–32 cycles plus 120 every 31st request, then offers beats with probability 4/5. The reader always accepts outstanding beats. Independent gate attempts block left 1/8 and right 1/5 of cycles except held offers. The sink blocks 12 cycles per 257 and once on each SOF and EOL.

## Observed simulation

At a hypothetical 100 MHz, issue one VGA descriptor every 1/30 s from prerecorded memory. Demand is 9.216 million pairs/s or 18.432 MB/s of packed reads. The two frame launches occur at cycles 0 and 3,333,333. Final output transfers complete by cycles 2,195,229 and 5,528,561. That leaves 1,138,104 and 1,138,105 cycles before the respective deadlines. Active service is 13.994 million pairs/s including initial fill and final drain, excluding inter-frame idle. This is a two-frame simulation under specified assumptions. Hardware timing and sustained DDR service remain unknown.

- VGA passed 614,400 outputs and 9,600 bursts with 201,652 blocked output cycles and a peak FIFO occupancy of 126/128 pairs. One side led the other for 1,139 left-leading and 358 right-leading cycles.
- Four 32×8 frames passed 1,024 outputs and 16 bursts with a peak of 127/128 pairs. Both abort/restart and error tests passed.
- This measures resident prefetch data, unlike M2's external arrival backlog. The reader throttles requests by design. The FIFO peaks are observations for this seed.
- Yosys 0.52 xc7 mapping for reader alone yielded 148 LUT primitives, 98 flip-flops and 11 RAM32M primitives. No routing or timing claim. No end-to-end formal proof of the reader.
