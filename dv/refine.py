"""One-clock VGA lemmas and exact finite composition of the supported datapath."""
from pathlib import Path
import sys
import z3 as z

N = int(sys.argv[1])
assert N in (2, 4)
print("VGA", N, "lanes, Z3", z.get_version_string(), "30000 ms per query")
names = ("state x y yout_x yout aresetn take malformed l r pair_q old base prev "
         "best m_valid m_ready m_data debug_cost lf rf fault l_valid r_valid").split()
names += [f"{t}[{h}]" for t in ("left", "right", "work") for h in range(5)]
names += [f"bank[{j}].{t}" for j in range(N) for t in ("u.q", "sad")]
names.append("mem")
model = Path(f"out/vga{N}.smt2").read_text()
model += "(declare-const s stereo_s)(declare-const t stereo_s)(assert (stereo_t s t))"
for name in names:
    port = "m" if name == "mem" else "n"
    model += f"(assert (= (|stereo_{port} {name}| s) (|stereo_{port} {name}| t)))"
# The extra equalities only retrieve ASTs. They are never asserted on the solver.
ast = z.parse_smt2_string(model)
eqs = ast[0].children()
assert all(z.is_eq(e) for e in eqs)
relations = [(e.arg(1), e.arg(0)) for e in eqs]
now = {k: ast[i+1].arg(0) for i, k in enumerate(names)}
nxt = {k: z.substitute(ast[i+1].arg(1), *relations) for i, k in enumerate(names)}


def prove(label, cond, goal):
    solver = z.Solver()
    solver.set(timeout=30000)
    solver.add(cond)
    assert solver.check() == z.sat, label + " infeasible premise"
    solver.add(z.Not(goal))
    result = solver.check()
    print(label, result)
    if result != z.unsat:
        if result == z.sat:
            snapshot = solver.model()
            for key in names:
                print(key, snapshot.eval(now[key]), snapshot.eval(nxt[key]))
        else:
            print(solver.reason_unknown())
        raise RuntimeError(label)


def part(a, i, width=8):
    return z.Extract((i+1)*width-1, i*width, a)


def pack(xs):
    return z.Concat(*reversed(xs))


S, T = now, nxt
x, y, phase = S["x"], S["y"], S["state"]
active = S["aresetn"]
valid = z.And(z.ULT(x, 640), z.ULT(y, 480))
c = z.BitVec("column", 10)
mem = S["mem"]
loading = z.And(active, phase == 1)
pair = z.Concat(part(S["l"], 0), part(S["r"], 0))
prove("take", z.And(S["take"], z.Not(S["malformed"]), valid),
      z.And(T["state"] == 1, T["old"] == mem[x], T["pair_q"] == pair,
            T["x"] == x, T["y"] == y))
word = z.Concat(z.Extract(47, 0, S["old"]), S["pair_q"])
prove("column", z.And(valid, z.ULT(c, 640)),
      T["mem"][c] == z.If(z.And(loading, c == x), word, mem[c]))

# A frame is an arbitrary immutable function of row and column.
image = z.Function("image", z.BitVecSort(9), z.BitVecSort(10), z.BitVecSort(16))
def history(m, col, count):
    return z.And(*[z.Implies(z.UGT(count, h),
                             part(m[col], h, 16) == image(count-1-h, col))
                   for h in range(4)])


def taps(regs, row, count):
    return z.And(*[z.Implies(z.And(z.UGE(row, h), z.UGT(count, i)),
                             part(regs[f"{side}[{h}]"], i) ==
                             part(image(row-h, count-1-i), channel))
                   for h in range(5) for side, depth, channel in
                   [("left", 5, 1), ("right", 20, 0)] for i in range(depth)])


count = z.If(z.ULT(c, x), y+1, y)
load = z.And(valid, loading, S["old"] == mem[x], S["pair_q"] == image(y, x))
prove("vertical induction", z.And(load, z.ULT(c, 640), history(mem, c, count)),
      history(T["mem"], c, z.If(z.ULE(c, x), y+1, y)))
prove("horizontal induction", z.And(load, history(mem, x, y), taps(S, y, x)),
      taps(T, y, x+1))
banks = [f"{s}[{h}]" for s in ("left", "right") for h in range(5)]
prove("tap hold", z.Not(loading), z.And(*[T[k] == S[k] for k in banks]))
prove("work seed", loading, z.And(*[T[f"work[{h}]"] == T[f"right[{h}]"] for h in range(5)]))

# At ISSUE zero, taps hold the complete supported patch. Instantiate those
# proven equalities, leaving every pixel of the arbitrary image symbolic.
support = z.And(valid, z.UGE(x, 19), z.UGE(y, 4))
prove("issue entry", z.And(support, loading),
      z.And(T["state"] == 2, T["base"] == 0, T["x"] == x, T["y"] == y))
window = {}
for h in range(5):
    for side, depth, channel in [("left", 5, 1), ("right", 20, 0)]:
        window[f"{side}[{h}]"] = pack([part(image(y-h, x-i), channel)
                                       for i in range(depth)])
    window[f"work[{h}]"] = window[f"right[{h}]"]
prove("window link", z.And(support, taps(S, y, x+1)),
      z.And(*[S[k] == window[k] for k in banks]))


def diff(h, i, d):
    a = part(image(y-h, x-i), 1)
    b = part(image(y-h, x-i-d), 0)
    return z.If(z.UGE(a, b), a-b, b-a)


def cost(d):
    rows = [sum(z.ZeroExt(3, diff(h, i, d)) for i in range(5)) for h in range(5)]
    return sum(z.ZeroExt(2, row) for row in rows)


def check_dependencies(expr):
    # After plugging in the window, no implicitly frozen input or register
    # may remain except the two address projections used by image().
    seen = set()
    todo = [expr]
    while todo:
        node = todo.pop()
        if node.get_id() in seen or node.eq(x) or node.eq(y):
            continue
        seen.add(node.get_id())
        assert str(node.sort()) != "stereo_s", "uncarried state or input"
        todo.extend(node.children())


def evaluate(expr, values):
    return z.simplify(z.substitute(expr, *((S[k], val) for k, val in values.items())),
                      bv_sort_ac=True)


# Phase, reset and index premises come from frame.inc and step.inc. Carry
# the real work registers, q and best through every ISSUE and FINAL.
regs = dict(window, aresetn=z.BoolVal(True), state=z.BitVecVal(2, 3),
            base=z.BitVecVal(0, 4))
keys = ["base", "prev", "best"] + list(window) + [f"bank[{j}].u.q" for j in range(N)]
least = z.BitVecVal(131071, 17)
for group in range(0, 16, N):
    prove(f"phase after {group}", support,
          evaluate(T["state"], regs) == (2 if group+N < 16 else 3))
    regs = {k: evaluate(T[k], regs) for k in keys}
    regs.update(aresetn=z.BoolVal(True), state=z.BitVecVal(2 if group+N < 16 else 3, 3))
    for j in range(N):
        d = group+j
        lane = f"bank[{j}]"
        expected = pack([diff(h, i, d) for h in range(5) for i in range(5)])
        check_dependencies(regs[lane+".u.q"])
        prove(f"registered patch d={d}", support, regs[lane+".u.q"] == expected)
        actual = evaluate(S[lane+".sad"], regs)
        score = z.simplify(cost(d), bv_sort_ac=True)
        prove(f"SAD d={d}", support, actual == score)
        key = z.Concat(score, z.BitVecVal(d, 4))
        least = z.simplify(z.If(z.ULT(least, key), least, key), bv_sort_ac=True)

for signal in ("m_data", "debug_cost", "m_valid"):
    check_dependencies(evaluate(T[signal], regs))
prove("FINAL cost and disparity", support,
      z.And(evaluate(T["debug_cost"], regs) == z.Extract(16, 4, least),
            evaluate(T["m_data"], regs) == z.Concat(z.BitVecVal(16, 12), z.Extract(3, 0, least)),
            evaluate(T["m_valid"], regs)))

# Lexicographic distance to installation of the last output of this frame.
# Wait distances 20..23, LOAD 19, ISSUE 17..2, FINAL 1.
def rank(r):
    state = r["state"]
    b = lambda n: z.BitVecVal(n, 5)
    waiting = b(20) + sum(z.If(v, b(1), b(0)) for v in
                          [z.Not(r["lf"]), z.Not(r["rf"]), r["m_valid"]])
    sub = z.If(state == 0, waiting, z.If(state == 1, b(19),
               z.If(state == 2, b(17)-z.ZeroExt(1, r["base"]), b(1))))
    return z.If(state == 4,
                z.Concat(z.BitVecVal(0, 1), ~r["yout"], ~r["yout_x"], waiting),
                z.Concat(z.BitVecVal(1, 1), ~r["y"], ~r["x"], sub))


move = z.Or(z.Not(S["m_valid"]), S["m_ready"])
last = z.And(phase == 4, S["yout"] == 479, S["yout_x"] == 639, move)
legal = z.And(valid, active, z.Not(S["fault"]), z.ULE(phase, 4),
              z.ULT(S["yout"], 480), z.ULT(S["yout_x"], 640),
              z.Implies(phase != 4, z.ULT(S["yout"], 478)),
              z.Implies(S["take"], z.Not(S["malformed"])),
              z.Implies(phase == 2, S["base"] % N == 0))
stall = z.And(S["m_valid"], z.Not(S["m_ready"]))
wait = z.And(phase == 0, z.Or(stall, z.Not(S["lf"]), z.Not(S["rf"])),
             z.Implies(z.Not(S["lf"]), z.Not(S["l_valid"])),
             z.Implies(z.Not(S["rf"]), z.Not(S["r_valid"])),
             z.Implies(S["m_valid"], stall))
idle = z.Or(wait, z.And(phase == 4, stall))
same = z.And(*[S[k] == T[k] for k in ("state", "lf", "rf", "m_valid")])
prove("progress rank", z.And(legal, z.Not(last)),
      z.Or(z.ULT(rank(T), rank(S)), z.And(idle, same, rank(T) == rank(S))))
prove("last installation", z.And(legal, last),
      z.And(T["m_valid"], T["state"] == 0, T["yout"] == 0, T["yout_x"] == 0))

# Transfer the history predicates across the processing interval. A supported
# LOAD advances its logical column immediately, but the RTL cursor waits for
# FINAL. No additional load can occur in the interval (frame.inc).
finished = z.Or(phase == 3, z.And(phase == 1, z.Not(support)))
advance = z.And(active, valid, finished, z.Or(x != 639, y != 479))
after = z.If(z.ULE(c, x), y+1, y)
before_next = z.If(z.ULT(c, T["x"]), T["y"]+1, T["y"])
prove("history cursor", z.And(advance, z.ULT(c, 640)),
      z.And(after == before_next,
            z.Or(T["x"] == 0, z.And(T["x"] == x+1, T["y"] == y))))
prove("empty history at frame start", z.And(x == 0, y == 0),
      z.And(history(mem, c, count), taps(S, y, x)))
