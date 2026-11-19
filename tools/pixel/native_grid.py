# Exact game pixels from a window capture: the block size and grid phase measured from the
# picture itself (runs of identical pixels), never assumed.
import numpy as np
from collections import Counter
def block_grid(a):
    H,W=a.shape[:2]
    rc=Counter()
    for y in range(H//4,3*H//4,23):
        row=a[y]; c=1
        for i in range(1,W):
            if (row[i]==row[i-1]).all(): c+=1
            else: rc[c]+=1; c=1
    # the block size: the smallest run that's common (others are multiples)
    common=[k for k,v in rc.items() if v>=max(rc.values())*0.2]
    b=min(common)
    # phase: where colour changes happen, modulo b
    ph=Counter()
    for y in range(H//4,3*H//4,23):
        d=np.where((a[y,1:]!=a[y,:-1]).any(-1))[0]+1
        ph.update((d%b).tolist())
    px=ph.most_common(1)[0][0]
    ph=Counter()
    for x in range(W//4,3*W//4,23):
        d=np.where((a[1:,x]!=a[:-1,x]).any(-1))[0]+1
        ph.update((d%b).tolist())
    py=ph.most_common(1)[0][0]
    return b,px,py
def native(a):
    b,px,py=block_grid(a)
    ys=np.arange(py+b//2,a.shape[0],b); xs=np.arange(px+b//2,a.shape[1],b)
    return a[ys][:,xs], b
