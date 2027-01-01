"""Pack synthetic prerecorded L/R planes, then compute a direct 5x5 oracle."""
import numpy as np
from numpy.lib.stride_tricks import sliding_window_view

def pack(left, right):
    assert left.shape == right.shape and left.dtype == right.dtype == np.uint8
    return np.stack((left, right), axis=-1).tobytes()

def oracle(left, right):
    h, w = left.shape
    best = np.full((h,w), 8191, dtype='<u2')
    data = np.full((h,w), 255, dtype='<u2')
    roi = np.s_[2:-2,17:-2]
    a = sliding_window_view(left.astype(np.int16), (5,5))[:,15:]
    b = sliding_window_view(right.astype(np.int16), (5,5))
    # Descend and overwrite ties, independent of RTL's increasing key reduction.
    for d in reversed(range(16)):
        cost = np.abs(a - b[:,15-d:w-4-d]).sum(axis=(-2,-1))
        take = cost <= best[roi]
        data[roi][take] = 256+d
        best[roi][take] = cost[take]
    return data, best

if __name__ == '__main__':
    rng = np.random.default_rng(3103)
    for w,h in [(32,8),(640,480)]:
        with open(f'{w}.bin','wb') as f:
            for shift in ([0,15,7,-1] if w==32 else [7,-1]):
                l,r = rng.integers(0,256,(2,h,w),dtype=np.uint8)
                if shift >= 0:
                    r[:,:w-shift] = l[:,shift:]
                if w==32 and shift==0:
                    l.fill(39)
                    r.fill(39)
                data,cost = oracle(l,r)
                if shift >= 0:
                    assert (data[2:-2,17:-2]==256+shift).all()
                f.write(pack(l,r))
                f.write(data.tobytes())
                f.write(cost.tobytes())
