import numpy as np, cv2

def match(l,r):
    assert l.shape==r.shape and l.ndim==2 and l.dtype==r.dtype==np.uint8
    h,w=l.shape
    assert h>=5 and w>=20
    best=np.full((h,w),65535,np.uint16)
    disp=np.full((h,w),255,np.uint8)
    for d in range(16):
        diff=np.abs(l[:,d:].astype(np.int16)-r[:,:w-d])
        ii=np.pad(diff.cumsum(0).cumsum(1),((1,0),(1,0)))
        cost=(ii[5:,5:]+ii[:-5,:-5]-ii[5:,:-5]-ii[:-5,5:])[:,15-d:]
        roi=np.s_[2:-2,17:-2]
        win=cost<best[roi]
        disp[roi][win]=d
        best[roi][win]=cost[win]
    return disp,best

def scalar(l,r,x,y):
    a=l[y-2:y+3,x-2:x+3]
    bs=[r[y-2:y+3,x-d-2:x-d+3] for d in range(16)]
    cost,d=min((sum(abs(int(i)-int(j)) for i,j in zip(a.flat,b.flat)),k)
               for k,b in enumerate(bs))
    return a,bs,cost,d

def depth_mm(d,fB=None):
    z=np.zeros_like(d,dtype=np.uint32)
    if fB is not None:
        assert 0<fB<=2**32-1 and isinstance(fB,int)
        mask=(d>0)&(d<16)
        z[mask]=fB//d[mask].astype(np.uint32)
    return z

if __name__=='__main__':
    rng=np.random.default_rng(580)
    print('OpenCV',cv2.__version__,'numpy',np.__version__)
    bm=cv2.StereoBM_create(16,5)
    bm.setTextureThreshold(10)
    bm.setUniquenessRatio(15)
    with open('vectors.hex','w') as f:
        for shift in (0,1,7,15,19,'flat','max'):
            l=rng.integers(0,256,(480,640),dtype=np.uint8)
            r=np.zeros_like(l)
            if isinstance(shift,int):
                r[:,:640-shift]=l[:,shift:]
            else:
                l.fill(255 if shift=='max' else 0)
            d,c=match(l,r)
            assert (d!=255).sum()==476*621
            if shift!=19:
                assert np.all(d[2:-2,17:-2]==(shift if isinstance(shift,int) else 0))
                assert np.all(c[2:-2,17:-2]==(6375 if shift=='max' else 0))
            raw=bm.compute(l,r)
            assert raw.dtype==np.int16
            cv=raw[4:-4,20:-4]/16.
            ok=cv>=0
            err=np.abs(cv[ok]-d[4:-4,20:-4][ok])
            print(shift,'BM valid %.3f'%ok.mean(),'MAE vs SAD',round(err.mean(),4) if err.size else 'NA')
            if isinstance(shift,int) and shift<16:
                assert ok.mean()>.95 and err.mean()<.25
            if shift=='flat': assert not ok.any() and np.all(raw==-16)
            for x,y in [(17,2),(637,477)]+list(zip(rng.integers(17,638,98),rng.integers(2,478,98))):
                a,bs,cost,k=scalar(l,r,x,y)
                assert (c[y,x],d[y,x])==(cost,k)
                for i,b in enumerate(bs):
                    print(a.tobytes().hex(),b.tobytes().hex(),i,cost,k,file=f)
    assert depth_mm(np.array([255,0,7,15]),30000).tolist()==[0,0,4285,2000]
    assert not depth_mm(np.array([7])).any()
    print('PASS 700 scalar comparisons')
