"""quick clay look at a head's shape (no paint, no engine): python3 clay.py name... -> clay_name.jpg"""
import sys,time
from people import *
from PIL import Image as I_
def trace(f,ang,el=0.,W=300,H_=360,sp=2.75):
    x,z=np.meshgrid((np.arange(W)+.5)/W-.5,.5-(np.arange(H_)+.5)/H_); sx=sp*W/H_; o=np.stack([x.ravel()*sx,np.full(x.size,-2.3),z.ravel()*sp+.05],1); R=rz(ang); o=o@R.T; dr=R@A([0,1,0.]); t=np.zeros(len(o)); live=np.ones(len(o),bool); hit=np.zeros(len(o),bool)
    for i in range(46):
        k=np.nonzero(live)[0]
        if len(k)==0: break
        d=f((o[k]+dr*t[k][:,None])*S_); d/=S_; t[k]+=d*1.05; h=np.abs(d)<.0025; hit[k[h]]=1; live[k[h]]=0; live[k[t[k]>4.2]]=0
    p=(o+dr*t[:,None]); n=np.zeros_like(p); k=np.nonzero(hit)[0]; e=.006
    for a in range(3): v=np.zeros(3); v[a]=e; n[k,a]=f((p[k]+v)*S_)-f((p[k]-v)*S_)
    n=nz(n+1e-12); L=lambda v,c: np.clip(n@nz(A([v]))[0],0,1)[:,None]*A(c); Rl=lambda v: R@A(v,float)
    c=L(Rl((-.6,-.7,.65)),(.95,.85,.72))*.85+L(Rl((.9,-.3,.2)),(.35,.42,.62))*.55+.10+.10*n[:,2:3]; c[~hit]=[.16,.2,.25]; return (np.clip(c,0,1)**.8*255).astype('u1').reshape(H_,W,3)
for w in sys.argv[1:]:
    f,P=HEADS[w](A([0,0,0.]))[:2]; S_=f.S; bl_=P[1].f; g=lambda p: np.minimum(f.sdf_(p),bl_(p)); I_.fromarray(np.hstack([trace(g,a) for a in(0,-.75,-1.5)])).save(OUT+'clay_%s.jpg'%w,quality=88)
