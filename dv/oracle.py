from random import Random
from collections import Counter
rng=Random(901)
W,H=37,8
bins=Counter()
with open('vectors','w') as f:
 for k in range(20):
  L=[rng.randrange(256) for _ in range(W*H)]
  R=[rng.randrange(256) for _ in L]
  if k<16: R=L[k:]+[0]*k
  if k==16: L,R=[255]*len(L),[0]*len(L)
  if k==17: L,R=[0]*len(L),[0]*len(L)
  if k==18: L,R=[i%W%2 for i in range(len(L))],[1-i%W%2 for i in range(len(L))]
  for i in range(len(L)):
   x,y=i%W,i//W
   word,c=255,8191
   if 17<=x<W-2 and 2<=y<H-2:
    costs=[sum(abs(L[p]-R[p-d]) for p in
      (i+u+v*W for u in range(-2,3) for v in range(-2,3))) for d in range(16)]
    c=min(costs)
    d=costs.index(c)
    word=256+d
    bins[d]+=1
    bins['ties'+str(costs.count(c))]+=1
    bins['max']+=c==6375
   else: bins['border']+=1
   print('%02x%02x%04x%04x'%(L[i],R[i],word,c),file=f)
assert all(bins[i] for i in range(16)) and bins['ties8'] and bins['ties16'] and bins['max']
print(bins)
