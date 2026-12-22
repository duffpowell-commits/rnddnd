"""SDF sculpt -> low-poly mesh + baked atlas (colour, orm, object-space normal). Z up, faces -Y. Metres."""
import numpy as np, json, time, sys, os
from numba import njit, prange
from skimage import measure
from scipy.spatial import cKDTree
from scipy import ndimage
from PIL import Image
import fast_simplification as fs, xatlas
SMOOTH=5
A=np.array; OUT=__import__('os').environ.get('TOWN_OUT','/tmp/town/')
def ln(v): return np.sqrt((v*v).sum(-1))
def nz(v): return v/np.maximum(ln(v),1e-12)[...,None]
def sst(a,b,x): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
def mix(a,b,t):
    t=np.asarray(t)
    if t.ndim==1: t=t[:,None]
    return np.asarray(a)*(1-t)+np.asarray(b)*t
def hexc(h): h=h.lstrip('#'); return A([int(h[i:i+2],16)/255 for i in (0,2,4)])
# ---------- sdf
def cone(p,a,b,ra,rb):
    a,b=A(a,float),A(b,float); ba=b-a; t=np.clip(((p-a)@ba)/(ba@ba),0,1); return ln(p-a-t[:,None]*ba)-(ra+(rb-ra)*t)
def fcone(p,a,b,ra,rb,fl=(1,1,1)):       # cone squashed in space
    s=A(fl,float); return cone(p/s,A(a)/s,A(b)/s,ra,rb)*s.min()
def cyl(p,a,b,r,rd=.003,r2=None):         # flat-capped (tapered) cylinder
    a,b=A(a,float),A(b,float); L=np.linalg.norm(b-a); u=(b-a)/L; q=p-a; h=q@u; R=ln(q-h[:,None]*u); rr=r if r2 is None else r+(r2-r)*np.clip(h/L,0,1)
    dx=R-(rr-rd); dy=np.abs(h-L/2)-(L/2-rd); return np.sqrt(np.maximum(dx,0)**2+np.maximum(dy,0)**2)+np.minimum(np.maximum(dx,dy),0)-rd
def chain(p,pts,rs,k=.02):
    d=None
    for i in range(len(pts)-1):
        e=cone(p,pts[i],pts[i+1],rs[i],rs[i+1]); d=e if d is None else su(d,e,k)
    return d
def ell(p,c,r,R=None):
    q=p-A(c,float)
    if R is not None: q=q@R
    r=A(r,float); k0=ln(q/r); k1=ln(q/(r*r)); return np.where(k1>1e-9,k0*(k0-1)/np.maximum(k1,1e-9),-r.min())
def box(p,c,h,r=.01,R=None):
    q=p-A(c,float)
    if R is not None: q=q@R
    q=np.abs(q)-(A(h,float)-r); return ln(np.maximum(q,0))+np.minimum(q.max(-1),0)-r
def tor(p,c,R,r,ax=2):
    q=p-A(c,float); i=[k for k in range(3) if k!=ax]; return np.sqrt((np.sqrt(q[:,i[0]]**2+q[:,i[1]]**2)-R)**2+q[:,ax]**2)-r
def su(a,b,k): h=np.clip(.5+.5*(b-a)/k,0,1); return b*(1-h)+a*h-k*h*(1-h)
def ss(a,b,k): return -su(-a,b,k)
def si(a,b,k): return -su(-a,-b,k)
def rx(t): c,s=np.cos(t),np.sin(t); return A([[1,0,0],[0,c,-s],[0,s,c]])
def ry(t): c,s=np.cos(t),np.sin(t); return A([[c,0,s],[0,1,0],[-s,0,c]])
def rz(t): c,s=np.cos(t),np.sin(t); return A([[c,-s,0],[s,c,0],[0,0,1]])
def aim(a,b,up=(0,1,0)):                 # frame whose z runs a->b ; columns are axes
    z=nz(A(b,float)-A(a,float)); x=np.cross(A(up,float),z); x=x/max(np.linalg.norm(x),1e-6); return np.stack([x,np.cross(z,x),z],1)
def extr(d2,z,h,r=.0): dx=d2+r; dy=np.abs(z)-h+r; return np.sqrt(np.maximum(dx,0)**2+np.maximum(dy,0)**2)+np.minimum(np.maximum(dx,dy),0)-r
def poly2(x,y,pts):                       # signed distance to polygon
    P=A(pts,float); n=len(P); d=np.full(len(x),1e9); s=np.ones(len(x))
    for i in range(n):
        a,b=P[i],P[i-1]; e=b-a; wx,wy=x-a[0],y-a[1]; t=np.clip((wx*e[0]+wy*e[1])/max(e@e,1e-12),0,1); d=np.minimum(d,(wx-e[0]*t)**2+(wy-e[1]*t)**2)
        c1=y>=a[1]; c2=y<b[1]; c3=e[0]*wy>e[1]*wx; s=np.where((c1&c2&c3)|(~c1&~c2&~c3),-s,s)
    return s*np.sqrt(d)
def seg2(x,y,pts,ws=None):                # distance to polyline, minus width
    P=A(pts,float); d=np.full(len(x),1e9); ws=[0]*len(P) if ws is None else ws
    for i in range(len(P)-1):
        a,b=P[i],P[i+1]; e=b-a; t=np.clip(((x-a[0])*e[0]+(y-a[1])*e[1])/max(e@e,1e-12),0,1); d=np.minimum(d,np.sqrt((x-a[0]-e[0]*t)**2+(y-a[1]-e[1]*t)**2)-(ws[i]+(ws[i+1]-ws[i])*t))
    return d
# ---------- noise
@njit(cache=True)
def _h(x,y,z,s):
    n=(x*374761393+y*668265263+z*2147483647+s*1274126177)&0xffffffff; n=((n^(n>>13))*1274126177)&0xffffffff; n=((n^(n>>16))*668265263)&0xffffffff; return ((n^(n>>15))&0xffffff)/16777215.
@njit(parallel=True,cache=True)
def vnoise(P,s):
    o=np.empty(len(P))
    for i in prange(len(P)):
        a=np.floor(P[i,0]);b=np.floor(P[i,1]);c=np.floor(P[i,2]); u=P[i,0]-a;v=P[i,1]-b;w=P[i,2]-c; u=u*u*(3-2*u);v=v*v*(3-2*v);w=w*w*(3-2*w); x=int(a);y=int(b);z=int(c); r=0.
        for dx in range(2):
            for dy in range(2):
                for dz in range(2): r+=_h(x+dx,y+dy,z+dz,s)*(u if dx else 1-u)*(v if dy else 1-v)*(w if dz else 1-w)
        o[i]=r
    return o
def fbm(P,f=1.,o=4,s=0,g=.5):
    P=np.ascontiguousarray(np.asarray(P,float)*f); r=0;a=1;t=0
    for i in range(o): r=r+a*vnoise(P*2**i+i*17.3,s+i); t+=a; a*=g
    return r/t
@njit(parallel=True,cache=True)
def _wor(P,s):
    o=np.empty((len(P),3))
    for i in prange(len(P)):
        x=int(np.floor(P[i,0]));y=int(np.floor(P[i,1]));z=int(np.floor(P[i,2])); d1=9.;d2=9.;id=0.
        for dx in range(-1,2):
            for dy in range(-1,2):
                for dz in range(-1,2):
                    X=x+dx;Y=y+dy;Z=z+dz; a=X+_h(X,Y,Z,s)-P[i,0];b=Y+_h(X,Y,Z,s+1)-P[i,1];c=Z+_h(X,Y,Z,s+2)-P[i,2]; d=np.sqrt(a*a+b*b+c*c)
                    if d<d1: d2=d1;d1=d;id=_h(X,Y,Z,s+3)
                    elif d<d2: d2=d
        o[i,0]=d1;o[i,1]=d2;o[i,2]=id
    return o
def wor(P,f=1.,s=0): r=_wor(np.ascontiguousarray(np.asarray(P,float)*f),s); return r[:,0],r[:,1],r[:,2]
@njit(parallel=True,cache=True)
def _worc(P,s):
    o=np.empty((len(P),6))
    for i in prange(len(P)):
        x=int(np.floor(P[i,0]));y=int(np.floor(P[i,1]));z=int(np.floor(P[i,2])); d1=99.;id=0.;cx=0.;cy=0.;cz=0.
        for dx in range(-1,2):
            for dy in range(-1,2):
                for dz in range(-1,2):
                    X=x+dx;Y=y+dy;Z=z+dz; a=X+.15+.7*_h(X,Y,Z,s);b=Y+.15+.7*_h(X,Y,Z,s+1);c=Z+.15+.7*_h(X,Y,Z,s+2); d=(a-P[i,0])**2+(b-P[i,1])**2+(c-P[i,2])**2
                    if d<d1: d1=d;id=_h(X,Y,Z,s+3);cx=a;cy=b;cz=c
        e=99.
        for dx in range(-2,3):
            for dy in range(-2,3):
                for dz in range(-2,3):
                    X=x+dx;Y=y+dy;Z=z+dz; a=X+.15+.7*_h(X,Y,Z,s);b=Y+.15+.7*_h(X,Y,Z,s+1);c=Z+.15+.7*_h(X,Y,Z,s+2); u=a-cx;v=b-cy;w=c-cz; L=np.sqrt(u*u+v*v+w*w)
                    if L<1e-6: continue
                    q=((a+cx)/2-P[i,0])*u/L+((b+cy)/2-P[i,1])*v/L+((c+cz)/2-P[i,2])*w/L
                    if q<e: e=q
        o[i,0]=e;o[i,1]=id;o[i,2]=cx;o[i,3]=cy;o[i,4]=cz;o[i,5]=d1
    return o
def cells(P,size,seed=0):
    """true distance to the nearest cell wall (m), id, centre"""
    s=np.broadcast_to(np.asarray(size,float),(3,)); r=_worc(np.ascontiguousarray(np.asarray(P,float)/s),seed); return r[:,0]*s.min(),r[:,1],r[:,2:5]*s
# ---------- meshing
def ev(f,p,n=600000): return np.concatenate([f(p[i:i+n]) for i in range(0,len(p),n)]) if len(p) else np.zeros(0)
def mc(f,lo,hi,res,iso=0.):
    lo,hi=A(lo,float),A(hi,float); K=4; n=(np.ceil((hi-lo)/res/K).astype(int)+1)*K+1
    cax=[lo[i]+np.arange(0,n[i],K)*res for i in range(3)]; cg=np.stack(np.meshgrid(*cax,indexing='ij'),-1); cd=ev(f,cg.reshape(-1,3)).reshape(cg.shape[:3])-iso
    near=np.abs(cd)<K*res*2.4; d=np.repeat(np.repeat(np.repeat(cd,K,0),K,1),K,2)[:n[0],:n[1],:n[2]]
    m=np.zeros(n,bool); b=ndimage.binary_dilation(near,np.ones((3,3,3))); m=np.repeat(np.repeat(np.repeat(b,K,0),K,1),K,2)[:n[0],:n[1],:n[2]]
    ix=np.stack(np.nonzero(m),1); d[m]=ev(f,lo+ix*res)-iso; d=np.pad(d,1,constant_values=1.)
    v,F,_,_=measure.marching_cubes(d,0.); v=lo+(v-1)*res; a,b,c=v[F[:,0]],v[F[:,1]],v[F[:,2]]
    if np.einsum('ij,ij->',a-v.mean(0),np.cross(b-v.mean(0),c-v.mean(0)))<0: F=F[:,::-1]
    return v,F.astype('i4').copy()
def grad(f,P,e):
    g=np.empty_like(P)
    s=0
    for k in range(3):
        d=np.zeros(3); d[k]=e; a=ev(f,P+d); b=ev(f,P-d); g[:,k]=a-b; s=s+a+b
    return g/(2*e),s
class C: pass
class Part:
    def __init__(s,name,f,lo,hi,res,col,tris=600,disp=None,de=.0015,cve=.008,flat=False,grp=None,dens=1.): s.__dict__.update(dens=dens,name=name,f=f,lo=lo,hi=hi,res=res,col=col,tris=tris,disp=disp,de=de,cve=cve,flat=flat,grp=grp)
@njit(cache=True)
def _rast(uv,F,W,H,tri,bar):
    for t in range(len(F)):
        x0,y0=uv[F[t,0]];x1,y1=uv[F[t,1]];x2,y2=uv[F[t,2]]; D=(x1-x0)*(y2-y0)-(x2-x0)*(y1-y0)
        if abs(D)<1e-9: continue
        for y in range(max(0,int(min(y0,y1,y2)-1)),min(H-1,int(max(y0,y1,y2)+1))+1):
            for x in range(max(0,int(min(x0,x1,x2)-1)),min(W-1,int(max(x0,x1,x2)+1))+1):
                px=x+.5;py=y+.5; b=((px-x0)*(y2-y0)-(x2-x0)*(py-y0))/D; c=((x1-x0)*(py-y0)-(px-x0)*(y1-y0))/D; a=1-b-c; m=min(a,b,c)
                if m>=-1e-4 or (tri[y,x]<0 and m>-.02): tri[y,x]=t;bar[y,x,0]=a;bar[y,x,1]=b;bar[y,x,2]=c
def occ(V,F,P,N,n=40,dist=.35,floor=None,seed=0):
    from embreex import rtcore_scene as rs
    from embreex.mesh_construction import TriangleMesh
    sc=rs.EmbreeScene(); TriangleMesh(sc,V[F].astype('f4'))
    if floor is not None: q=A([[[-9,-9,floor],[9,-9,floor],[9,9,floor]],[[-9,-9,floor],[9,9,floor],[-9,9,floor]]],'f4'); TriangleMesh(sc,q)
    def part(ix,sd):
        rg=np.random.default_rng(sd); r=np.zeros(len(ix)); O=(P[ix]+N[ix]*.004).astype('f4')
        for i in range(n):
            d=rg.normal(size=(len(ix),3)); d=nz(nz(d)*.98+N[ix]).astype('f4'); h=sc.run(O,d,dists=np.full(len(ix),dist,'f4'),query='OCCLUDED'); r+=(np.asarray(h)!=-1)
        return 1-r/n
    import multiprocessing as mp, warnings; k=4 if len(P)>8000 else 1; I=np.array_split(np.arange(len(P)),k)
    if k==1: return part(I[0],seed)
    warnings.simplefilter('ignore'); cx=mp.get_context('fork'); q_=[cx.SimpleQueue() for _ in I]; W=[cx.Process(target=lambda q,ix,j: q.put(part(ix,seed+j)),args=(q,ix,j)) for j,(q,ix) in enumerate(zip(q_,I))]
    for w in W: w.start()
    o=np.concatenate([q.get() for q in q_]); [w.join() for w in W]; return o
def bake(name,parts,res=1024,ao=.35,floor=None,extra_occ=None,log=True,hires=1.):
    t0=time.time(); lows=[]; his=[]; off=0; ntri=[]
    for p in parts:
        v,F=mc(p.f,p.lo,p.hi,p.res*hires); 
        if len(F)<20: print('EMPTY',p.name); continue
        his.append((v,F)); v2,F2=v,F
        if len(F)>p.tris: v2,F2=fs.simplify(v.astype('f4'),F.astype('i4'),target_reduction=1-p.tris/len(F),agg=4)
        v2=np.asarray(v2,float)
        for _ in range(2): g,_s=grad(p.f,v2,p.res*.5); d=ev(p.f,v2); st=d[:,None]*nz(g); st*=np.minimum(1,p.res*1.5/np.maximum(ln(st),1e-9))[:,None]; v2=v2-st
        n=nz(grad(p.f,v2,p.res*.6)[0]); lows.append((v2,np.asarray(F2,'i4'),n)); ntri.append(len(F2)); p.ok=True
    parts=[p for p in parts if getattr(p,'ok',0)]
    if log: print(name,'mesh',round(time.time()-t0,1),dict(zip([p.name for p in parts],ntri)),sum(ntri))
    vo=np.cumsum([0]+[len(l[0]) for l in lows]); V=np.vstack([l[0] for l in lows]); N=np.vstack([l[2] for l in lows]); F=np.vstack([l[1]+o for l,o in zip(lows,vo)]); pid=np.repeat(np.arange(len(lows)),ntri)
    at=xatlas.Atlas(); at.add_mesh((V*np.repeat([p.dens for p in parts],np.diff(vo))[:,None]).astype('f4'),F.astype('u4'),N.astype('f4')); co=xatlas.ChartOptions(); co.max_iterations=1; co.normal_deviation_weight=1.2; po=xatlas.PackOptions(); po.resolution=res; po.padding=max(2,res//512); po.bruteForce=False; at.generate(co,po)
    vm,Fi,uv=at[0]; V2,N2=V[vm],N[vm]; Fi=Fi.astype('i4')
    # xatlas keeps face order
    if log: print(' uv',round(time.time()-t0,1),'charts',at.chart_count,'util',round(at.utilization,2),at.width,at.height)
    tri=np.full((res,res),-1,'i4'); bar=np.zeros((res,res,3)); sc=max(at.width,at.height); uvp=uv.astype(float)*A([at.width,at.height])/sc; uv=uvp; _rast(uvp*res,Fi,res,res,tri,bar)
    ys,xs=np.nonzero(tri>=0); t=tri[ys,xs]; b=bar[ys,xs]; P=np.einsum('ij,ijk->ik',b,V2[Fi[t]]); LN=nz(np.einsum('ij,ijk->ik',b,N2[Fi[t]])); pt=pid[t]
    n=len(P); NN=np.zeros((n,3)); col=np.zeros((n,3)); rgh=np.zeros(n); met=np.zeros(n); emi=np.zeros(n); ex=np.zeros(n); cv=np.zeros(n)
    for i,p in enumerate(parts):
        m=np.nonzero(pt==i)[0]; q=P[m]
        for _ in range(3): g,_s=grad(p.f,q,p.de); d=ev(p.f,q); st=d[:,None]*nz(g); st*=np.minimum(1,.02/np.maximum(ln(st),1e-9))[:,None]; q=q-st
        g,_s=grad(p.f,q,p.de); nn=nz(g); bad=(nn*LN[m]).sum(1)<-.2; nn[bad]=LN[m][bad]; e=p.cve; g2,s6=grad(p.f,q,e); cv[m]=np.clip(s6/e/e*e,-3,3); P[m]=q; NN[m]=nn
    HV=np.vstack([h[0] for h in his]); ho=np.cumsum([0]+[len(h[0]) for h in his]); HF=np.vstack([h[1]+o for h,o in zip(his,ho)])
    if extra_occ is not None: HF=np.vstack([HF,extra_occ[1]+len(HV)]); HV=np.vstack([HV,extra_occ[0]])
    k=min(n,70000); sel=np.random.default_rng(1).choice(n,k,replace=False); a=occ(HV,HF,P[sel],NN[sel],36 if SMOOTH<6 else 56,ao,floor)
    w=.03; dd,ii=cKDTree(np.hstack([P[sel],NN[sel]*w])).query(np.hstack([P,NN*w]),k=SMOOTH,workers=3); ww=np.exp(-(dd/np.maximum(dd[:,min(6,SMOOTH-1)],1e-4)[:,None])**2*1.2) if SMOOTH>6 else 1/np.maximum(dd,1e-4); aot=(a[ii]*ww).sum(1)/ww.sum(1)
    if log: print(' ao',round(time.time()-t0,1))
    for i,p in enumerate(parts):
        m=np.nonzero(pt==i)[0]; c=C(); c.P,c.N,c.ao,c.cv,c.n=P[m],NN[m],aot[m],cv[m],len(m); r=p.col(c); r=r if isinstance(r,dict) else dict(c=r)
        col[m]=np.clip(r['c'],0,1); rgh[m]=r.get('r',.7); met[m]=r.get('m',0); emi[m]=r.get('e',0); ex[m]=r.get('x',0)
        if 'n' in r: NN[m]=r['n']; c.N=NN[m]
        if p.disp is not None:
            g,_s=grad(p.disp,c.P,p.de); g-=c.N*(g*c.N).sum(1)[:,None]; NN[m]=nz(c.N-g)
    gd=lambda v: np.stack([v[:,0],v[:,2],-v[:,1]],1)
    def img(arr,fill=0):
        I=np.zeros((res,res,arr.shape[1])); I[ys,xs]=arr; mk=tri<0; idx=ndimage.distance_transform_edt(mk,return_distances=False,return_indices=True); I=I[idx[0],idx[1]]; return (np.clip(I,0,1)*255+.5).astype('u1')
    st=lambda x: x[:,None]
    Image.fromarray(img(np.hstack([col,st(emi)]))).save(OUT+name+'_col.png'); Image.fromarray(img(np.hstack([st(aot),st(rgh),st(met)]))).save(OUT+name+'_orm.png'); Image.fromarray(img(np.hstack([gd(NN)*.5+.5,st(ex)]))).save(OUT+name+'_nrm.png')
    write(name,V2,N2,uv,Fi); print(name,'DONE',round(time.time()-t0,1),'s tris',len(Fi),flush=True)
def write(name,V,N,uv,F,col=None):
    gd=lambda v: np.stack([v[:,0],v[:,2],-v[:,1]],1).astype('f4')
    col=np.ones((len(V),4),'f4') if col is None else col.astype('f4')
    # godot front faces are clockwise
    with open(OUT+name+'.bin','wb') as f: f.write(np.array([len(V),len(F)],'i4').tobytes()); f.write(gd(np.asarray(V)).tobytes()); f.write(gd(np.asarray(N)).tobytes()); f.write(np.asarray(uv,'f4').tobytes()); f.write(col.tobytes()); f.write(np.asarray(F)[:,::-1].astype('i4').tobytes())
def wall_occ(y=0.): return None
