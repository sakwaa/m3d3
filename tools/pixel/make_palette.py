# 32-colour scene palette from renders: 3 backdrop, 4 reds (brick / wood), 25 surfaces
# (sqrt-balanced across 8 material groups, vivid outliers left out), +8% saturation, warm
# near-neutrals. usage: make_palette.py out.png render1.png [render2.png ...]
import sys, numpy as np
from PIL import Image
def lin(c): return np.where(c<=0.04045,c/12.92,((c+0.055)/1.055)**2.4)
def srgb(c): return np.where(c<=0.0031308,c*12.92,1.055*np.power(np.clip(c,0,None),1/2.4)-0.055)
M1=np.array([[0.4122214708,0.5363325363,0.0514459929],[0.2119034982,0.6806995451,0.1073969566],[0.0883024619,0.2817188376,0.6299787005]])
M2=np.array([[0.2104542553,0.7936177850,-0.0040720468],[1.9779984951,-2.4285922050,0.4505937099],[0.0259040371,0.7827717662,-0.8086757660]])
ok=lambda rgb: np.cbrt(lin(rgb)@M1.T)@M2.T
unok=lambda lab: srgb(((lab@np.linalg.inv(M2).T)**3)@np.linalg.inv(M1).T)
x=ok(np.concatenate([np.asarray(Image.open(f).convert('RGB'))[17:1817:5,28:2996:5].reshape(-1,3)/255 for f in sys.argv[2:]]))
def km(x,K,w=None,it=40,seed=1):
    w=np.ones(len(x)) if w is None else w
    c=x[np.random.default_rng(seed).choice(len(x),K,replace=False,p=w/w.sum())]
    for _ in range(it):
        i=np.argmin(((x[:,None]-c[None])**2).sum(2),1)
        for k in range(K):
            m=i==k
            if m.any(): c[k]=(x[m]*w[m,None]).sum(0)/w[m].sum()
    return c,i
hue=np.arctan2(x[:,2],x[:,1]); chroma=np.hypot(x[:,1],x[:,2])
back=(x[:,0] < 0.32) & (chroma < 0.05) & (x[:,2] < 0)
red=(~back) & (chroma > 0.06) & (hue > -0.6) & (hue < 0.75)
cb,_=km(x[back],3)
nr=4 if red.sum() >= 200 else 0  # (no reds in the scene: their slots go to surfaces)
cred=km(x[red],nr)[0] if nr else np.zeros((0,3))
r=x[~back & ~red]; r=r[np.hypot(r[:,1],r[:,2]) < np.quantile(np.hypot(r[:,1],r[:,2]),0.995)]
g,gi=km(r,8); w=1.0/np.sqrt(np.bincount(gi,minlength=8)[gi])
cr,_=km(r,29-nr,w)
c=np.concatenate([cr,cred]); c[:,1:]*=1.08
ch=np.hypot(c[:,1],c[:,2]); neutral=ch < 0.04
c[neutral,1]+=0.006; c[neutral,2]=np.maximum(c[neutral,2],0)+0.018
c=np.concatenate([c,cb])
order=np.lexsort((c[:,0],np.round(np.arctan2(c[:,2],c[:,1])*3)))
Image.fromarray((unok(c[order]).clip(0,1)*255+0.5).astype(np.uint8)[None]).save(sys.argv[1])
