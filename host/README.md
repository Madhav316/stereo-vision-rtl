# Single-frame control

Run `bash host/run.sh` from the root with Icarus 12 and Yosys 0.52. The 32×8 integrated simulation checks 1,024 transfers for shifts 3, 0, 7 and 15 with memory gaps and sink stalls. It includes a corrupt final marker at the controller input, blocked final transfers, rejected writes, an invalid address, a mid-frame reset and recovery. Yosys synthesizes and checks the controller alone.

Connect frame_control to the reader and stereo as in tb.sv, omitting error injection. Use the same dimensions and synchronous reset throughout. The controller observes the sink handshake without driving ready. The single-clock register port uses aligned byte offsets, combinational reads and one rising edge of wr for each full 32-bit write.

| Offset | Access | Meaning |
|---|---|---|
| 0x0 | RW | Packed input base, 128-byte aligned. Writes ignored while busy or faulted. |
| 0x4 | W | Set bit 0 to launch one frame. No queue. |
| 0x8 | R | Bits 0 busy, 1 complete, 2 failed, 3 rejected launch, 4 reader finished |
| 0xC | R | Accepted output transfers during this job, including a transfer that failed marker checks |

After reset write the base, then launch. Poll status with a timeout. A successful launch clears completion, rejection, input-finished and count. A rejected launch leaves the active job intact. Reader finish permits no new launch until all W×H outputs retire. Even a launch on the final busy edge is rejected. Validate completion and count together. Failure overrides completion and requires discarding the partial frame and coordinating reset with the transport, reader and core before retry. Follow the [replay reset and memory contract](../replay/README.md).

Completion indicates acceptance at the monitored stream sink. It cannot certify DDR writes or cache visibility. An ARM driver, AXI-Lite bridge, output writer, CDC and hardware validation remain open.
