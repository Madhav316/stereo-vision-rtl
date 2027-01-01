import numpy as np,sys
sys.path.insert(0,'stereo-m1')
from reference import match
rng=np.random.default_rng(717)
for w,h,name,scenes in [(40,10,'small',list(range(16))+['flat','max','rand','repeat']), (640,480,'vga',[7,'rand'])]:
    with open(name+'.bin','wb') as f:
        for s in scenes:
            l=rng.integers(0,256,(h,w),dtype=np.uint8)
            r=np.zeros_like(l)
            if isinstance(s,int): r[:,:w-s]=l[:,s:]
            elif s=='flat': l.fill(0)
            elif s=='max': l.fill(255)
            elif s=='repeat':
                l[:]=np.arange(w)%3
                r[:]=np.roll(l,-2,1)
            else: r=rng.integers(0,256,(h,w),dtype=np.uint8)
            d,c=match(l,r)
            if isinstance(s,int): assert np.all(d[2:-2,17:-2]==s)
            if s=='repeat': assert np.all(d[2:-2,17:-2]==2)
            if s=='max': assert np.all(c[2:-2,17:-2]==6375)
            for a in [l,r,d,c.astype('<u2')]: f.write(a.tobytes())
