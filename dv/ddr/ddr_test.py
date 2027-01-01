"""32x8 deterministic hostile schedules. No imported DUT-side vectors."""
import random
import cocotb
from cocotb.triggers import Timer

W, H = 32, 8
F = W*H
BASE = (0xFFFFFE00, 0x1F80, 0)
rng = random.Random(113)
texture = bytes(rng.randrange(256) for _ in range(F))
frames = [(texture, texture[15:]+bytes(15)), (bytes([255])*F, bytes(F)),
          (texture, bytes(rng.randrange(256) for _ in range(F)))]


def expected(i):
    f, q = divmod(i, F)
    y, x = divmod(q, W)
    left, right = frames[f]
    data, cost = 255, 8191
    if 17 <= x < W-2 and 2 <= y < H-2:
        indices = [q+u+W*v for u in range(-2,3) for v in range(-2,3)]
        cost, d = min((sum(abs(left[p]-right[p-d]) for p in indices), d)
                      for d in range(16))
        data = 256+d
    return data, cost, q == 0, x == W-1


@cocotb.test()
async def check(dut):
    def sample(*names):
        return tuple(int(getattr(dut, k).value) for k in names)

    async def drive(**pins):
        for k,v in pins.items():
            getattr(dut,k).value = int(v)
        await Timer(1, unit="ns")

    async def edge():
        await drive(clk=1)
        await drive(clk=0)

    async def reset():
        await drive(clk=0,aresetn=0,start=0,arready=0,rvalid=0,rdata=0,
                    rresp=0,rlast=0,gate_l=0,gate_r=0,m_ready=0,base_addr=0)
        await edge()
        await drive(aresetn=1)
        assert sample("idle","error","done","pending_pairs","m_valid","fault") == (1,0,0,0,0,0)

    async def launch(addr):
        await drive(start=1,base_addr=addr)
        await edge()
        await drive(start=0)

    for mode in ("misaligned","wrap","response","early","missing","abort","mutant"):
        await reset()
        await launch(dict(misaligned=1,wrap=0xffffff80).get(mode,BASE[0]))
        if mode not in ("misaligned","wrap"):
            await edge()
            await drive(arready=1)
            assert sample("arvalid","araddr")== (1,BASE[0])
            await edge()
            for k in range(16 if mode=="missing" else 1):
                await drive(arready=0,rvalid=1,rresp=2 if mode=="response" else 0,
                            rlast=mode=="early",rdata=texture[0]^1 if mode=="mutant" else 0)
                assert sample("rready")== (1,)
                await edge()
            if mode=="abort":
                await drive(rvalid=0,gate_l=1)
                await edge()
                assert sample("l_valid","r_valid","rready")== (0,1,1)
                continue
            if mode=="mutant":
                # The same monitor used in the passing run must reject this byte.
                await drive(rvalid=0,gate_l=1)
                assert sample("l_valid","l_ready")== (1,1)
                try:
                    pixel(sample,"l",0,0)
                except AssertionError as e:
                    assert e.args[0][0]=="byte"
                    dut._log.info("NEGATIVE CONTROL detected flipped left byte at 0")
                else:
                    raise AssertionError("corrupted payload escaped")
                continue
        await drive(rvalid=0)
        for _ in range(3):
            assert sample("error","idle","arvalid","done")== (1,0,0,0)
            await edge()

    await reset()
    accepted = [0,0]
    ar = beats = out = done = started = 0
    outstanding = None
    held_ar = held_out = None
    peak = 0
    skew = set()
    quiet = 0
    holding = [False,False]
    for t in range(12000):
        launch_now = started < len(BASE) and sample("idle")[0]
        offer = outstanding is not None and t%7 != 2
        data = 0
        if offer:
            f, start, k = outstanding
            for j in range(4):
                p = start+4*k+j
                data |= (frames[f][0][p] | frames[f][1][p]<<8) << (16*j)
        await drive(start=launch_now,base_addr=BASE[started] if launch_now else 7,
                    arready=t%9>=4,rvalid=offer,rdata=data,rresp=0,
                    rlast=offer and outstanding[2]==15,
                    gate_l=holding[0] or (t>=100 and t%5!=0 and accepted!=[F,F]),
                    gate_r=holding[1] or (t>=103 and t%7>=2),
                    m_ready=t%13>=5)
        assert sample("error","fault")== (0,0)
        pending = sample("pending_pairs")[0]
        assert pending == 4*beats-min(accepted) and 0<=pending<=128
        peak = max(peak,pending)
        if sample("done")[0]:
            done += 1
            assert accepted == [done*F]*2
        if launch_now:
            started += 1
        av, ready = sample("arvalid","arready")
        if held_ar is not None:
            assert av and sample("araddr")[0]==held_ar
        held_ar = None
        if av:
            assert outstanding is None
            f,b = divmod(ar,4)
            addr = BASE[f]+128*b
            assert sample("araddr","arlen","arsize","arburst")== (addr,15,3,1)
            assert addr//4096==(addr+127)//4096 and pending<=64
            if ready:
                outstanding = f,64*b,0
                ar += 1
            else:
                held_ar = addr
        if offer:
            assert sample("rready")== (1,)
            beats += 1
            outstanding = None if k==15 else (f,start,k+1)
        for side, prefix in enumerate(("l","r")):
            valid,gate,ack = sample(prefix+"_valid","gate_"+prefix,prefix+"_ready")
            holding[side] = bool(valid and gate and not ack)
            if valid:
                pixel(sample,prefix,side,accepted[side])
                accepted[side] += sample(prefix+"_ready")[0]
        skew.add(accepted[0]-accepted[1])
        mv = sample("m_valid")[0]
        if held_out is not None:
            assert mv
        if mv:
            got = sample("m_data","debug_cost","m_user","m_last")
            assert got == expected(out), (out,got,expected(out))
            if held_out is not None:
                assert got==held_out
            held_out = None if sample("m_ready")[0] else got
            out += held_out is None
        await edge()
        if out==3*F:
            quiet += 1
            if quiet==21:
                break
    assert (ar,beats,accepted,done,out,peak,quiet)==(12,192,[768,768],3,768,128,21)
    assert skew=={-1,0,1}
    dut._log.info("PASS 768 outputs, 12 bursts, peak 128, skew +/-1, abort, 5 faults")


def pixel(sample,prefix,side,i):
    f,q = divmod(i,F)
    value,sof,eol = sample(prefix+"_data",prefix+"_user",prefix+"_last")
    assert value==frames[f][side][q], ("byte",side,i,value,frames[f][side][q])
    assert (sof,eol)==(q==0,q%W==W-1)
