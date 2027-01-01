"""Drive accepted data from the scalar oracle and monitor the pre-edge bus."""
from pathlib import Path

import cocotb
from cocotb.triggers import Timer
import pyuvm as uvm

W, H = 37, 8
F = W * H
V = [bytes.fromhex(line) for line in Path("vectors").read_text().splitlines()]


class Scoreboard(uvm.uvm_subscriber):
    def build_phase(self):
        self.cross = set()
        self.skews = set()
        self.flush()

    def flush(self):
        self.count = [0, 0]
        self.q = 0
        self.held = None

    def write(self, beat):
        if beat is None:
            self.flush()
            return
        inputs, output, ready = beat
        if self.held is not None:
            assert output == self.held
        if output is not None:
            q = self.q
            assert q < len(V)
            assert min(self.count) > min(q + 2*W + 2, (q//F + 1)*F - 1)
            expected = (q % F == 0, q % W == W-1,
                        int.from_bytes(V[q][2:4], "big"), int.from_bytes(V[q][4:], "big"))
            assert output == expected, (q, output, expected)
            if output[2] != 255:
                self.cross.add((output[2]-256, ready))
            self.q += ready
        self.held = None if ready else output
        for side, token in enumerate(inputs):
            if token is not None:
                k = self.count[side]
                assert token == (k % F == 0, k % W == W-1, V[k][side])
                self.count[side] += 1
        skew = self.count[0] - self.count[1]
        assert abs(skew) <= 1
        self.skews.add(skew)


@uvm.test()
class Replay(uvm.uvm_test):
    def build_phase(self):
        self.bus = uvm.uvm_analysis_port("bus", self)
        self.score = Scoreboard("score", self)

    def connect_phase(self):
        self.bus.connect(self.score.analysis_export)

    async def run_phase(self):
        self.raise_objection()
        dut = cocotb.top
        dut.clk.value = 0
        pending = [False, False]
        sent = [0, 0]
        abort = False
        restarted = False
        quiet = 0
        for t in range(100000):
            reset = t == 0 or abort
            if reset:
                sent = [0, 0]
                pending = [False, False]
                restarted |= abort
                abort = False
            dut.aresetn.value = int(not reset)
            dut.m_ready.value = int(t % 11 >= 4)
            for side, prefix in enumerate(("l_", "r_")):
                k = sent[side]
                offer = t % (5+2*side) > side
                if k == 0 and not sent[1-side]:
                    offer = side == int(restarted)
                pending[side] |= not reset and k < len(V) and offer
                for name, value in zip(("valid","user","last","data"),
                                       (pending[side], k%F == 0, k%W == W-1, V[k%len(V)][side])):
                    getattr(dut, prefix+name).value = int(value)
            await Timer(1, unit="ns")
            def sample(name):
                return int(getattr(dut, name).value)
            if reset:
                self.bus.write(None)
            else:
                assert not sample("fault")
                inputs = []
                for side, prefix in enumerate(("l_", "r_")):
                    token = None
                    if sample(prefix+"valid") and sample(prefix+"ready"):
                        token = tuple(sample(prefix+n) for n in ("user","last","data"))
                        sent[side] += 1
                        pending[side] = False
                    inputs.append(token)
                output = None
                if sample("m_valid"):
                    output = tuple(sample(n) for n in ("m_user","m_last","m_data","debug_cost"))
                ready = sample("m_ready")
                # Force a blocked presentation of each previously unseen winner.
                if output and output[2] != 255 and (output[2]-256, 0) not in self.score.cross:
                    ready = 0
                    dut.m_ready.value = 0
                    await Timer(1, unit="ns")
                    abort = not restarted
                self.bus.write((inputs, output, ready))
            dut.clk.value = 1
            await Timer(1, unit="ns")
            dut.clk.value = 0
            if self.score.q == len(V):
                quiet += 1
                if quiet == 21:
                    break
        assert restarted and quiet == 21 and sent == [len(V)]*2
        assert len(self.score.cross) == 32 and self.score.skews == {-1, 0, 1}, (self.score.cross, self.score.skews)
        self.logger.info("PASS restart under stall, 5920 retirements, disparity x ready 32/32, skew 3/3")
        self.drop_objection()
