"""Universal rising-edge checks on the default reader, including the FIFO array."""
from pathlib import Path
import re
import z3 as z

src = Path("reader.smt2").read_text()
names = re.findall(r"define-fun \|reader_n (\w+)\|", src) + ["fifo"]
src += "(declare-const s reader_s)(declare-const t reader_s)(assert (reader_t s t))"
for k in names:
    p = "m" if k == "fifo" else "n"
    src += f"(assert (= (|reader_{p} {k}| s) (|reader_{p} {k}| t)))"
# Only the first assertion describes the transition. Others retrieve expressions.
ast = z.parse_smt2_string(src)
eqs = ast[0].children()
assert all(z.is_eq(e) for e in eqs)
subs = [(e.arg(1), e.arg(0)) for e in eqs]
S = {k: ast[i+1].arg(0) for i,k in enumerate(names)}
T = {k: z.substitute(ast[i+1].arg(1), *subs) for i,k in enumerate(names)}
base = z.BitVec("descriptor", 32)
wide = lambda v: z.ZeroExt(32-v.size(), v)
bit = lambda b: z.If(b, z.BitVecVal(1,32), z.BitVecVal(0,32))
aligned = lambda b: z.And(b & 127 == 0, z.ULE(b, 2**32-614400))
pos = lambda s: wide(s["y"])*640 + wide(s["x"])
pending = lambda s: wide(s["count"])*4-wide(s["slot"])


def inv(s, b):
    c, a, o = wide(s["count"]), s["arvalid"], s["outstanding"]
    rem = wide(s["remaining"])
    reserve = z.If(o, 16-wide(s["beat"]), 0)
    return z.And(z.ULE(c,32), s["wr"]-s["rd"] == z.Extract(4,0,c),
        z.Not(z.And(s["left_sent"],s["right_sent"])),
        z.Implies(c==0,z.And(s["slot"]==0, z.Not(s["left_sent"]),z.Not(s["right_sent"]))),
        z.Implies(a,z.And(z.Not(o),z.Not(s["error"]),s["running"],rem!=0,z.ULE(c,16))),
        z.Implies(z.Not(s["error"]),z.And(
            z.ULE(c+reserve,32),z.ULT(s["x"],640),z.ULT(s["y"],480),
            z.If(s["running"],z.And(aligned(b),z.ULE(rem,4800),
                s["araddr"]==b+128*(4800-rem),
                pos(s)+pending(s)+64*rem+4*reserve==307200),
                z.And(c==0,z.Not(o),pos(s)==0)))))


def check(label, pre, post):
    q = z.Solver()
    q.set(timeout=90000)
    q.add(pre)
    assert q.check()==z.sat, label+" vacuous"
    q.add(z.Not(post))
    r = q.check()
    print(label, r)
    if r==z.sat:
        for k in names:
            if k!="fifo":
                print(k,q.model().eval(S[k]),q.model().eval(T[k]))
    if r!=z.unsat:
        raise RuntimeError(label)


reset = z.Not(S["aresetn"])
active = z.And(z.Not(reset),inv(S,base))
launch = z.And(S["idle"],S["start"])
ar = z.And(S["arvalid"],S["arready"])
rx = z.And(S["rvalid"],S["rready"])
bad = z.And(rx,z.Or(S["rresp"]!=0,S["rlast"]!=(S["beat"]==15)))
push = z.And(rx,z.Not(bad),z.Not(S["error"]))
left = z.And(S["l_valid"],S["l_ready"])
right = z.And(S["r_valid"],S["r_ready"])
step = z.And(z.Or(left,S["left_sent"]),z.Or(right,S["right_sent"]))
check("reset",reset,z.And(inv(T,base),z.Not(T["running"]),z.Not(T["error"]),z.Not(T["done"])))
check("induction",active,inv(T,z.If(launch,S["base_addr"],base)))
check("request",z.And(active,S["arvalid"]),z.And(
    S["arlen"]==15,S["arsize"]==3,S["arburst"]==1,
    z.ULE(S["araddr"] & 4095,3968),z.UGE(S["araddr"],base),
    z.If(ar,z.And(T["outstanding"],T["beat"]==0,T["remaining"]==S["remaining"]-1,
                  T["araddr"]==S["araddr"]+128,z.Not(T["arvalid"])),
         z.And(T["arvalid"],T["araddr"]==S["araddr"]))))
check("errors",active,T["error"]==z.Or(S["error"],bad,z.And(launch,z.Not(aligned(S["base_addr"])))))
check("accounting",active,z.And(S["rready"]==S["outstanding"],
    z.Implies(push,z.ULT(S["count"],32)),z.Implies(step,S["count"]!=0),
    wide(S["pending_pairs"])==pending(S),pending(T)==pending(S)+4*bit(push)-bit(step),
    T["left_sent"]==z.And(z.Not(step),z.Or(S["left_sent"],left)),
    T["right_sent"]==z.And(z.Not(step),z.Or(S["right_sent"],right))))
i = z.BitVec("address",5)
check("storage",active,z.And(T["fifo"][i]==z.If(z.And(push,S["wr"]==i),S["rdata"],S["fifo"][i]),
    T["wr"]==S["wr"]+z.If(push,z.BitVecVal(1,5),z.BitVecVal(0,5)),
    T["rd"]==S["rd"]+z.If(z.And(step,S["slot"]==3),z.BitVecVal(1,5),z.BitVecVal(0,5)),
    T["slot"]==S["slot"]+z.If(step,z.BitVecVal(1,2),z.BitVecVal(0,2))))
word = z.LShR(S["fifo"][S["rd"]],z.ZeroExt(62,S["slot"])*16)
check("pixel",active,z.And(z.Concat(S["r_data"],S["l_data"])==z.Extract(15,0,word),
    *[z.And(S[p+"_valid"]==z.And(S["count"]!=0,z.Not(S[side+"_sent"])),
            S[p+"_user"]==(pos(S)==0),S[p+"_last"]==(S["x"]==639))
      for p,side in [("l","left"),("r","right")]]))
last = z.And(step,pos(S)==307199)
check("cursor",z.And(active,z.Not(S["error"])),z.And(
    T["done"]==last,pos(T)==z.If(last,0,pos(S)+bit(step)),
    T["running"]==z.Or(z.And(S["running"],z.Not(last)),z.And(launch,aligned(S["base_addr"])))))
check("beat",z.And(active,S["outstanding"]),z.And(
    T["outstanding"]==z.Not(z.And(rx,S["rlast"])),
    T["beat"]==z.If(rx,S["beat"]+1,S["beat"])))
for p in ("l","r"):
    check("hold "+p,z.And(active,S[p+"_valid"],z.Not(S[p+"_ready"]),T["aresetn"]),
          z.And(T[p+"_valid"],*[T[p+k]==S[p+k] for k in ("_data","_user","_last")]))
check("launch",z.And(active,launch,aligned(S["base_addr"])),
      z.And(T["running"],T["araddr"]==S["base_addr"],T["remaining"]==4800,
            z.Not(T["outstanding"]),z.Not(T["arvalid"])))
issue = z.And(S["running"],z.Not(S["error"]),z.Not(S["outstanding"]),
              S["remaining"]!=0,z.ULE(S["count"],16))
check("issuance",active,T["arvalid"]==z.If(S["arvalid"],z.Not(S["arready"]),issue))
