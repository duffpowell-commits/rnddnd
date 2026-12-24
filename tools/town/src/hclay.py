"""grey look at a fist: python3 hclay.py hero"""
import sys
from hands import *
from PIL import Image as I_
def trace(f,R,W=330,H_=330,sp=.20,ctr=(.008,-.018,-.012)):
    x,z=np.meshgrid((np.arange(W)+.5)/W-.5,.5-(np.arange(H_)+.5)/H_); o=np.stack([x.ravel()*sp,np.full(x.size,-.22),z.ravel()*sp],1)@R.T+A(ctr); dr=R@A([0,1,0.]); t=np.zeros(len(o)); live=np.ones(len(o),bool); hit=np.zeros(len(o),bool)
    for i in range(70):
        k=np.nonzero(live)[0]
        if len(k)==0: break
        d=f(o[k]+dr*t[k][:,None]); t[k]+=d*.8; h=np.abs(d)<.0002; hit[k[h]]=1; live[k[h]]=0; live[k[t[k]>.45]]=0
    p=o+dr*t[:,None]; n=np.zeros_like(p); k=np.nonzero(hit)[0]; e=.0006
    for a in range(3): v=np.zeros(3); v[a]=e; n[k,a]=f(p[k]+v)-f(p[k]-v)
    n=nz(n+1e-12); L=lambda v,c: np.clip(n@nz(A([v]))[0],0,1)[:,None]*A(c); Rl=lambda v: R@A(v,float); c=L(Rl((-.6,-.7,.65)),(.95,.85,.72))*.85+L(Rl((.9,-.3,.2)),(.35,.42,.62))*.55+.10; c[~hit]=[.16,.2,.25]; return (np.clip(c,0,1)**.8*255).astype('u1').reshape(H_,W,3)
w=sys.argv[1]; f=FISTS[w]()[0].f; hd=lambda p: np.minimum(f(p),np.maximum(ln(p-(p@AX)[:,None]*AX)-.0135,np.abs(p@AX)-.09))
I_.fromarray(np.hstack([trace(hd,R) for R in(np.eye(3)@rx(-.30),rz(.9)@rx(-.2),rz(-.9)@rx(-.2),rz(np.pi)@rx(-.1))])).save(OUT+'hc_%s.png'%w)
