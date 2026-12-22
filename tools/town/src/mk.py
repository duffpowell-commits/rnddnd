"""Mix kit: parametric sheets, tubes and locks baked together with sculpted (SDF) parts, and a face built from drawn eye and lip outlines."""
from room3 import *
import core
from scipy.interpolate import CubicSpline, PchipInterpolator, RectBivariateSpline
def cr(pts,t):                          # Catmull-Rom through pts at t in 0..1
    P=A(pts,float); n=len(P); return CubicSpline(np.linspace(0,1,n),P,bc_type='natural')(np.clip(t,0,1))
def pc(xs,ys): return PchipInterpolator(xs,ys)
class SP:
    """parametric surface. f(s,t)->(n,3). thick>0: a cloth sheet with two sides and closed borders; thick=0: a closed tube (outward normal = ds x dt * flip)"""
    def __init__(s,name,f,ns,nt,col,thick=0.,closed=False,flip=1,disp=None,dens=1.,ts=None,ss=None,caps=False,two=1.): s.__dict__.update(name=name,f=f,ns=ns,nt=nt,col=col,thick=thick,closed=closed,flip=flip,disp=disp,dens=dens,ts=ts,ss=ss,caps=caps,two=two)
    def PN(s,a,b,side=1.):
        e=2e-3; P=s.f(a,b); q=lambda x,y: s.f(x,y)
        if s.closed: da=q(a+e,b)-q(a-e,b)
        else: a1,a0=np.clip(a+e,0,1),np.clip(a-e,0,1); da=(q(a1,b)-q(a0,b))
        b1,b0=np.clip(b+e,0,1),np.clip(b-e,0,1); db=q(a,b1)-q(a,b0); N=np.cross(da,db)*s.flip; l=ln(N); bad=l<1e-12
        if bad.any(): b2=np.clip(b,.004,.996); N[bad]=(np.cross(q(a+e if s.closed else np.clip(a+e,0,1),b2)-q(a-e if s.closed else np.clip(a-e,0,1),b2),q(a,np.clip(b2+e,0,1))-q(a,np.clip(b2-e,0,1)))*s.flip)[bad]
        N=nz(N)
        if s.thick: side=np.broadcast_to(side,(len(P),)); return P+N*(s.thick*.5*side)[:,None],N*np.where(side>=0,1.,-1.)[:,None]
        return P,N
    def mesh(s,k=1):
        ss=np.linspace(0,1,s.ns*k+1) if s.ss is None else np.interp(np.linspace(0,1,(len(s.ss)-1)*k+1),np.linspace(0,1,len(s.ss)),s.ss); tt=np.linspace(0,1,s.nt*k+1) if s.ts is None else np.interp(np.linspace(0,1,(len(s.ts)-1)*k+1),np.linspace(0,1,len(s.ts)),s.ts)
        n,m=len(ss),len(tt); a,b=[x.ravel() for x in np.meshgrid(ss,tt,indexing='ij')]; id=lambda i,j,o=0: o+i*m+j; I,J=[x.ravel() for x in np.meshgrid(np.arange(n-1),np.arange(m-1),indexing='ij')]
        q=np.stack([id(I,J),id(I+1,J),id(I+1,J+1),id(I,J+1)],1); alt=((I+J)%2==0)[:,None]; G=np.vstack([np.where(alt,q[:,[0,1,2]],q[:,[0,1,3]]),np.where(alt,q[:,[0,2,3]],q[:,[1,2,3]])])
        if s.flip<0: G=G[:,::-1]
        if not s.thick:
            P,N=s.PN(a,b); s.uv=s.flat(P,n,m,ss); return P,N,G,np.stack([a,b,np.ones(len(a))],1)
        P1,N1=s.PN(a,b,1.); P2,N2=s.PN(a,b,-1.); V=[P1,P2]; Nn=[N1,N2]; S=[np.stack([a,b,np.ones(len(a))],1),np.stack([a,b,-np.ones(len(a))],1)]; o=len(P1); Fs=[G,G[:,::-1]+o]; c=2*o
        U0=s.flat(P1,n,m,ss); wd=U0[:,0].max()-U0[:,0].min()+.02; UV=[U0,U0*A([-1,1])+A([wd+.01,0])]; ofs=[2*wd]
        def strip(idx,outd):
            nonlocal c
            L=len(idx); V.append(np.vstack([P1[idx],P2[idx]])); al=np.append(0,np.cumsum(ln(np.diff(P1[idx],axis=0)))); UV.append(np.vstack([np.stack([al*0+ofs[0],al],1),np.stack([al*0+ofs[0]+s.thick,al],1)])); ofs[0]+=s.thick+.02; d=nz(outd); Nn.append(np.vstack([d,d])); sg=np.stack([a[idx],b[idx]],1); S.append(np.vstack([np.hstack([sg,np.full((L,1),.98)]),np.hstack([sg,np.full((L,1),-.98)])])); k=np.arange(L-1); f=np.vstack([np.stack([k,k+1,k+1+L],1),np.stack([k,k+1+L,k+L],1)])+c
            v=np.vstack(V)[f[0]]; nn=np.cross(v[1]-v[0],v[2]-v[0]); Fs.append(f if nn@d[0]>0 else f[:,::-1]); c+=2*L
        g=lambda i: np.arange(m)+i*m; h=lambda j: np.arange(n)*m+j
        if getattr(s,'nob',False): s.uv=np.vstack(UV); return np.vstack(V),np.vstack(Nn),np.vstack(Fs),np.vstack(S)
        if not s.closed: strip(g(0),P1[g(0)]-P1[g(1)]); strip(g(n-1),P1[g(n-1)]-P1[g(n-2)])
        strip(h(0),P1[h(0)]-P1[h(1)]); strip(h(m-1),P1[h(m-1)]-P1[h(m-2)]); s.uv=np.vstack(UV); return np.vstack(V),np.vstack(Nn),np.vstack(Fs),np.vstack(S)
def _flat(self,P,n,m,ss):
    """unroll the grid: width follows the real width at each step, height the real length"""
    G=P.reshape(n,m,3); wx=np.vstack([np.zeros((1,m)),np.cumsum(ln(np.diff(G,axis=0)),0)]); u=wx-wx[-1:]/2; u=(wx/np.maximum(wx[-1:],1e-9)-.5)*wx[-1].mean() if getattr(self,'rect',False) else u; hy=np.append(0,np.cumsum(ln(np.diff(G,axis=1)).mean(0))); return np.stack([u,np.tile(hy,(n,1))],-1).reshape(-1,2)
SP.flat=_flat
def tubeP(name,pts,rad,col,seg=6,sub=5,flat=1.,up=(0,0,1),dens=1.,disp=None,prof=None,twist=0.):
    """swept tube; col gets c.S = (angle 0..1, along 0..1). prof(angle)->radius factor"""
    P0=A(pts,float); n=len(P0); C=CubicSpline(np.linspace(0,1,n),P0,bc_type='natural'); R=pc(np.linspace(0,1,len(rad)),rad); tt=np.linspace(0,1,81); X=C(tt); T=nz(np.gradient(X,axis=0)); s0=np.cross(T[0],A(up,float)); s0=s0 if np.linalg.norm(s0)>.05 else np.cross(T[0],A([0,-1.,.1])); s0/=max(np.linalg.norm(s0),1e-6); Sd=[s0]
    for i in range(1,81): v=Sd[-1]-T[i]*(Sd[-1]@T[i]); Sd.append(v/np.linalg.norm(v))
    Sd=A(Sd); Cs=CubicSpline(tt,Sd); Ct=C.derivative()
    def f(a,t):
        q=np.clip(t,0,1); c=C(q); tn=nz(Ct(q)); s=Cs(q); s=nz(s-tn*(s*tn).sum(1)[:,None]); o=np.cross(s,tn); th=2*np.pi*a-np.pi/2+twist*q; r=R(q)
        if prof is not None: r=r*prof(a%1)
        return c+(r*np.cos(th))[:,None]*s+(flat*r*np.sin(th))[:,None]*o
    p=SP(name,f,seg,sub*(n-1),col,closed=True,dens=dens,disp=disp); a=A([.1,.35,.6,.85]); b=np.full(4,.45); q,N=p.PN(a,b); 
    if ((q-C(b))*N).sum()<0: p.flip=-1
    p.C=C; return p
def bake2(name,parts,res=1024,ao=.2,floor=None,log=True,rays=64,knn=22,aomul=1.,skin=False):
    t0=time.time(); Vs,Ns,Fs,Ss,ds=[],[],[],[],[]; hi=[]; keep=[]; lo=float(os.environ.get('LOWF',0))
    if lo:           # the light version: same pieces, same paint, fewer triangles, nothing smaller than a fingertip
        name='lo_'+name; res=int(os.environ.get('LOWRES',res)); rays=48; K=[]
        for p in parts:
            if isinstance(p,SP):
                q=p.f(A([0,.25,.5,.75,0,.5,0,.5,.25]),A([0,0,0,0,1,1,.5,.5,.8])); big=np.ptp(q,0).max(); 
                if big<.014: continue
                k=lo**.5*(1. if big>.06 else .8)
                if getattr(p,'round',0): k=max(k,p.round)          # glass and the like: too few sides and a bottle turns into a splinter
                if getattr(p,'whole',False): K.append(p); continue          # a blade is only a few triangles; thinning it eats the base
                if p.ss is None: p.ns=max(4 if p.closed else (2 if p.ns<=2 else 3),int(round(p.ns*k)))
                if p.ts is not None and p.name.startswith('roof'): p.ts=None; p.nt=3; p.ns=8
                elif p.ts is not None: p.ts=np.asarray(p.ts)[::2] if len(p.ts)%2 else np.append(np.asarray(p.ts)[:-1:2],1.)
                else: p.nt=max(2,int(round(p.nt*k)))
                if p.thick and p.thick<.006 and p.ns*p.nt<14 and big<.5: p.nt=2; p.ns=2; p.nob=True
            else: p.tris=max(20,int(p.tris*max(lo,getattr(p,'round',0))))
            K.append(p)
        parts=K
    for p in parts:
        if isinstance(p,SP):
            V,N,F,S=p.mesh(1); p.uv0=p.uv; H_=p.mesh(int(np.clip(np.sqrt(9000/(p.ns*p.nt)),1,4)) if p.thick else (1 if p.ns*p.nt>2500 else 2)); hi.append((H_[0],H_[2]))
        else:
            
            try: v,F0=mc(p.f,p.lo,p.hi,p.res)
            except ValueError as e: print('EMPTY',p.name,e); continue
            if len(F0)<20: print('EMPTY',p.name); continue
            hi.append((v,F0)); V,F=v,F0
            if len(F0)>p.tris: V,F=fs.simplify(v.astype('f4'),F0.astype('i4'),target_reduction=1-p.tris/len(F0),agg=3)
            if len(F)>p.tris*1.10: V,F=fs.simplify(v.astype('f4'),F0.astype('i4'),target_reduction=1-p.tris/len(F0),agg=9)
            V=np.asarray(V,float); F=np.asarray(F,'i4')
            for _ in range(2): g,_s=grad(p.f,V,p.res*.5); d=ev(p.f,V); st=d[:,None]*nz(g); st*=np.minimum(1,p.res*1.5/np.maximum(ln(st),1e-9))[:,None]; V=V-st
            N=nz(grad(p.f,V,p.res*.6)[0]); S=np.zeros((len(V),3))
            if skin and p.name=='face':      # the coarse face leans on its own triangles; the fine shape comes from the normal map. A lip vertex's true normal would smear a dark tick across the chin
                w3=np.cross(V[F[:,1]]-V[F[:,0]],V[F[:,2]]-V[F[:,0]]); N2_=np.zeros_like(V); [np.add.at(N2_,F[:,k_],w3) for k_ in range(3)]; g_=(N2_*N).sum(1).sum(); N=nz(N2_*np.sign(g_)+1e-15)
        e1=np.cross(V[F[:,1]]-V[F[:,0]],V[F[:,2]]-V[F[:,0]]); F=F[ln(e1)>1e-11]; keep.append(p); Vs.append(V);Ns.append(N);Fs.append(F);Ss.append(S); ds.append(p.dens)
    parts=keep; vo=np.cumsum([0]+[len(v) for v in Vs]); V=np.vstack(Vs);N=np.vstack(Ns);S=np.vstack(Ss);F=np.vstack([f+o for f,o in zip(Fs,vo)]); pid=np.repeat(np.arange(len(Fs)),[len(f) for f in Fs])
    if log:
        from collections import Counter; ct=Counter()
        for p,f in zip(parts,Fs): ct[p.name.rstrip('0123456789')]+=len(f)
        print(name,'mesh',round(time.time()-t0,1),dict(ct.most_common(40)),len(F),flush=True)
    # sculpted parts get cut into charts; sheets and tubes unroll in one piece, so no seams run along a lock or a fold
    isp=A([isinstance(p,SP) for p in parts]); vm0=[];UVs=[];F3=[];off=0;pid2=[]; X0=0.; sd=[i for i in range(len(parts)) if not isp[i]]
    if sd:
        at=xatlas.Atlas(); vv=np.vstack([Vs[i]*ds[i] for i in sd]); nn_=np.vstack([Ns[i] for i in sd]); oo=np.cumsum([0]+[len(Vs[i]) for i in sd]); ff=np.vstack([Fs[i]+o for i,o in zip(sd,oo)]); gl=np.concatenate([np.arange(vo[i],vo[i+1]) for i in sd]); at.add_mesh(vv.astype('f4'),ff.astype('u4'),nn_.astype('f4')); co=xatlas.ChartOptions(); co.max_iterations=2; co.normal_deviation_weight=1.2; po=xatlas.PackOptions(); po.resolution=2048; po.padding=2; at.generate(co,po); vm,fi,uv=at[0]; tpu=at.texels_per_unit; vm0.append(gl[vm]); UVs.append(uv*A([at.width,at.height])/tpu); F3.append(fi.astype('i8')); pid2.append(np.repeat(sd,[len(Fs[i]) for i in sd])); off=len(vm); X0=UVs[0][:,0].max()+.1
    for i in np.nonzero(isp)[0]: u=parts[i].uv0*ds[i]; u=u-u.min(0)+A([X0,0]); X0=u[:,0].max()+.05; vm0.append(np.arange(vo[i],vo[i+1])); UVs.append(u); F3.append(Fs[i]+off); off+=len(u); pid2.append(np.full(len(Fs[i]),i))
    vm0=np.concatenate(vm0);UVs=np.vstack(UVs);F3=np.vstack(F3);pid=np.concatenate(pid2); at=xatlas.Atlas(); at.add_uv_mesh((UVs*1000).astype('f4'),F3.astype('u4')); po=xatlas.PackOptions(); po.resolution=res; po.padding=max(2,res//600); po.bruteForce=False; po.rotate_charts=True; at.generate(xatlas.ChartOptions(),po); vm,Fi,uv=at[0]; vm=vm0[vm]
    V2,N2,S2=V[vm],N[vm],S[vm]; Fi=Fi.astype('i4'); tri=np.full((res,res),-1,'i4'); bar=np.zeros((res,res,3)); sc=max(at.width,at.height); uv=uv.astype(float)*A([at.width,at.height])/sc; core._rast(uv*res,Fi,res,res,tri,bar)
    if log: print(' uv',round(time.time()-t0,1),'charts',at.chart_count,at.width,at.height,'used',round((tri>=0).mean(),2),flush=True)
    ys,xs=np.nonzero(tri>=0); t=tri[ys,xs]; b=bar[ys,xs]; b=np.clip(b,0,1); b/=b.sum(1)[:,None]; P=np.einsum('ij,ijk->ik',b,V2[Fi[t]]); LN=nz(np.einsum('ij,ijk->ik',b,N2[Fi[t]])); ST=np.einsum('ij,ijk->ik',b,S2[Fi[t]]); pt=pid[t]; n=len(P); NN=LN.copy(); col=np.zeros((n,3)); rgh=np.zeros(n);met=np.zeros(n);emi=np.zeros(n);ex=np.zeros(n);cv=np.zeros(n)
    od=np.argsort(pt,kind='stable'); bd=np.searchsorted(pt[od],np.arange(len(parts)+1)); ID=[od[bd[i]:bd[i+1]] for i in range(len(parts))]
    for i,p in enumerate(parts):
        m=ID[i]
        if len(m)==0: continue
        if isinstance(p,SP):
            sd=ST[m,2]; q,nn=p.PN(ST[m,0],ST[m,1],np.sign(sd) if p.thick else 1.); 
            if p.thick: ed=np.abs(sd)<.985; q[ed]=P[m][ed]; nn[ed]=LN[m][ed]
            P[m]=q; NN[m]=nn
        else:
            q=P[m]
            for _ in range(3): g,_s=grad(p.f,q,p.de); d=ev(p.f,q); st=d[:,None]*nz(g); st*=np.minimum(1,getattr(p,'pull',.02)/np.maximum(ln(st),1e-9))[:,None]; q=q-st
            g,_s=grad(p.f,q,p.de); nn=nz(g); bad=(nn*LN[m]).sum(1)<-.2; nn[bad]=LN[m][bad]; e=p.cve; g2,s6=grad(p.f,q,e); cv[m]=np.clip(s6/e,-3,3); P[m]=q; NN[m]=nn
    HV=np.vstack([h[0] for h in hi]); ho=np.cumsum([0]+[len(h[0]) for h in hi]); HF=np.vstack([h[1]+o for h,o in zip(hi,ho)]); k=min(n,int(os.environ.get('AOK',110000))); sel=np.random.default_rng(1).choice(n,k,replace=False); a=occ(HV,HF,P[sel],NN[sel],rays,ao,floor); w=.03
    dd,ii=cKDTree(np.hstack([P[sel],NN[sel]*w])).query(np.hstack([P,NN*w]),k=knn,workers=4); ww=np.exp(-(dd/np.maximum(dd[:,8],1e-4)[:,None])**2*1.1); aot=(a[ii]*ww).sum(1)/ww.sum(1)
    if log: print(' ao',round(time.time()-t0,1),flush=True)
    for i,p in enumerate(parts):
        m=ID[i]
        if len(m)==0: continue
        c=C(); c.P,c.N,c.ao,c.cv,c.n,c.S=P[m],NN[m],aot[m],cv[m],len(m),ST[m]; r=p.col(c); r=r if isinstance(r,dict) else dict(c=r); col[m]=np.clip(r['c'],0,1); rgh[m]=r.get('r',.7); met[m]=r.get('m',0); emi[m]=r.get('e',0); ex[m]=r.get('x',0)
        if p.disp is not None:
            if isinstance(p,SP):      # height over (s,t) turned into a slope
                e=1e-3; h0=p.disp(ST[m,0],ST[m,1]); P0=p.f(ST[m,0],ST[m,1]); du=p.f((ST[m,0]+e) if p.closed else np.clip(ST[m,0]+e,0,1),ST[m,1])-P0; dv=p.f(ST[m,0],np.clip(ST[m,1]+e,0,1))-P0; hu=p.disp(ST[m,0]+e,ST[m,1])-h0; hv=p.disp(ST[m,0],ST[m,1]+e)-h0; g=du*(hu/np.maximum((du*du).sum(1),1e-12))[:,None]+dv*(hv/np.maximum((dv*dv).sum(1),1e-12))[:,None]; g=np.clip(g,-1.5,1.5)
                if p.thick: g=g*np.sign(ST[m,2])[:,None]
            else: g,_s=grad(p.disp,c.P,p.de)
            g=g-c.N*(g*c.N).sum(1)[:,None]; NN[m]=nz(c.N-g)
    if skin:         # normals relative to the bent surface, plus the tangents and part of every vertex
        e1,e2=V2[Fi[:,1]]-V2[Fi[:,0]],V2[Fi[:,2]]-V2[Fi[:,0]]; u1,u2=uv[Fi[:,1]]-uv[Fi[:,0]],uv[Fi[:,2]]-uv[Fi[:,0]]; dt=u1[:,0]*u2[:,1]-u2[:,0]*u1[:,1]; ok=np.abs(dt)>1e-14; iv=np.where(ok,1/np.where(ok,dt,1),0)[:,None]; tf=(e1*u2[:,1:]-e2*u1[:,1:])*iv; bf=(e2*u1[:,:1]-e1*u2[:,:1])*iv; Tn=np.zeros_like(V2);Bn=np.zeros_like(V2)
        for k_ in range(3): np.add.at(Tn,Fi[:,k_],nz(tf)*ok[:,None]); np.add.at(Bn,Fi[:,k_],nz(bf)*ok[:,None])
        Nv=nz(N2); Tn=Tn-Nv*(Tn*Nv).sum(1)[:,None]; bad=ln(Tn)<1e-6; Tn[bad]=np.cross(Nv[bad],[.3,.9,.2]); Tn=nz(Tn); w_=np.where((np.cross(Nv,Tn)*Bn).sum(1)<0,-1.,1.)
        Tt=np.einsum('ij,ijk->ik',b,Tn[Fi[t]]); Bt=np.einsum('ij,ijk->ik',b,(np.cross(Nv,Tn)*w_[:,None])[Fi[t]]); Nt=np.einsum('ij,ijk->ik',b,Nv[Fi[t]]); M=np.stack([Tt,Bt,Nt],2); det=np.abs(np.linalg.det(M)); M[det<1e-3]=np.eye(3); ns=np.linalg.solve(M,NN[:,:,None])[:,:,0]; ns[det<1e-3]=[0,0,1]; ns=nz(ns); ns[:,2]=np.maximum(ns[:,2],.05); ns=nz(ns)
        vp=np.full(len(V2),-1,'i4'); vp[Fi.ravel()]=np.repeat(pid,3); np.savez(OUT+name+'_skin.npz',V=V2,T=Tn,w=w_,part=vp,names=A([p.name for p in parts])); NNs=NN; 
    gd=lambda v: np.stack([v[:,0],v[:,2],-v[:,1]],1); idx=ndimage.distance_transform_edt(tri<0,return_distances=False,return_indices=True)
    def img(arr): I=np.zeros((res,res,arr.shape[1]),'f4'); I[ys,xs]=arr; I=I[idx[0],idx[1]]; return (np.clip(I,0,1)*255+.5).astype('u1')
    st=lambda x: x[:,None]; Image.fromarray(img(np.hstack([col,st(emi)]))).save(OUT+name+'_col.png',compress_level=1); Image.fromarray(img(np.hstack([st(1-(1-aot)*aomul),st(rgh),st(met)]))).save(OUT+name+'_orm.png',compress_level=1); Image.fromarray(img(np.hstack([(ns if skin else gd(NN))*.5+.5,st(ex)]))).save(OUT+name+'_nrm.png',compress_level=1)
    write(name,V2,N2,uv,Fi); print(name,'DONE',round(time.time()-t0,1),'s tris',len(Fi),flush=True); return len(Fi)
# ---------------------------------------------------------------- face
def eyeline(cx,cz,w,hu,hl,tilt=.0,pk=.42,pl=.55,n=18,inn=.0):
    """drawn eye outline for the +x eye: inner corner -> over the top -> outer corner -> back under. returns closed polygon, upper curve, lower curve"""
    x0,x1=cx-w/2,cx+w/2; t=np.linspace(0,1,n); up=pc([0,.16,pk,.80,1],[0,.62,1,.62,0])(t)*hu; lo=pc([0,.25,pl,.85,1],[0,.72,1,.60,0])(t)*hl; base=cz+tilt*(t-.5); X=x0+(x1-x0)*t; U=np.stack([X,base+up],1); L=np.stack([X,base-lo],1); L[0,1]-=inn; return np.vstack([U,L[::-1][1:-1]]),U,L
class Face:
    """head units (skull radius ~1); S metres per unit; faces -Y. eyes and lips are drawn outlines cut into the sculpt."""
    def __init__(s,c,S,R=None,**k):
        s.c=A(c,float); s.S=S; s.R=np.eye(3) if R is None else R
        d=dict(jaw=.485,jawz=-.62,cheek=.655,chin=(0,-.665,-.955),chinr=(.15,.13,.12),nl=.165,nw=.062,nz=-.41,nup=.030,ex=.355,ez=-.10,ew=.385,hu=(.155,.175),hl=(.085,.075),tilt=(.035,.035),browlift=(0,0),look=(.0,.0),ir=.138,pup=.060,iris='c98a2e',iris2='5a2c10',skin='c98f68',skin2='a4624a',blush='b04a3c',lip='9c4a44',lipd='4a1c22',mx=(-.19,.23),mz=(-.655,-.672,-.660,-.640,-.590),lu=.052,ll=.070,brow='2a2028',browp=[(.10,.150),(.30,.235),(.50,.235),(.66,.150)],browa=(0,0),freckle=.0,scar=False,scalp=None,hairz=.30,white='f3ece0',lash='1a1016',lashw=.030,shade=1.,extra=None,sdf=None,powder=0.,wing=.07,eyes=True,ear=True,muz=.0)
        d.update(k); s.__dict__.update(d); s.E=[]
        for i,sg in enumerate((-1,1)): s.E.append(eyeline(s.ex,s.ez,s.ew,s.hu[i],s.hl[i],s.tilt[i]))
        t=np.linspace(0,1,5); s.mc_=PchipInterpolator(t,s.mz); s.up_=pc([0,.18,.38,.5,.62,.82,1],[0,.50,1.,.72,1.,.50,0]); s.lo_=pc([0,.15,.5,.85,1],[0,.55,1.,.55,0])
    def q(s,p): return ((p-s.c)@s.R)/s.S
    def w(s,v): return s.c+s.R@(A(v,float)*s.S)
    def eye2(s,q):
        """signed distance to the eye outlines (<0 inside), side index, height over the lid mid-line"""
        i=(q[:,0]>0).astype(int); X=np.abs(q[:,0]); d=np.full(len(q),9.); up=np.zeros(len(q))
        for k in(0,1):
            m=np.nonzero((i==k)&(np.abs(X-s.ex)<.55)&(np.abs(q[:,2]-s.ez)<.55)&(q[:,1]<-.2))[0]
            if len(m): poly,U,L=s.E[k]; d[m]=poly2(X[m],q[m,2],poly); mid=(U+L)/2; up[m]=q[m,2]-np.interp(X[m],mid[:,0],mid[:,1])
        return d,i,up
    def mouth(s,q):
        t=(q[:,0]-s.mx[0])/(s.mx[1]-s.mx[0]); tc=np.clip(t,0,1); m=s.mc_(tc); u=s.up_(tc)*s.lu; l=s.lo_(tc)*s.ll; out=np.maximum(np.abs(t-.5)-.5,0)*(s.mx[1]-s.mx[0]); return t,q[:,2]-m,u,l,out
    def base(s,q):
        m=np.stack([np.abs(q[:,0]),q[:,1],q[:,2]],1); d=ell(q,(0,.12,.30),(.92,1.00,.93)); d=su(d,ell(q,(0,-.20,-.22),(s.cheek+.02,.66,.74)),.22)
        d=su(d,chain(m,[(s.jaw+.06,.06,s.jawz+.24),(s.jaw,-.10,s.jawz),(.24,-.46,-.83),(.0,s.chin[1]+.10,s.chin[2]+.02)],[.14,.15,.15,.14],.14),.26); d=su(d,ell(q,s.chin,s.chinr),.17)
        d=su(d,ell(m,(.44,-.50,-.36),(.24,.22,.18)),.14)                                 # cheekbone
        d=su(d,ell(q,(0,-.585,-.64),(.25,.24+s.muz,.17)),.14)                                # mouth mound
        d=su(d,chain(m,[(.06,-.84,.13),(.34,-.80,.19),(.62,-.58,.12)],[.040,.052,.040],.06),.09)     # brow
        d=ss(d,ell(m,(s.ex-.01,-1.06,s.ez+.02),(.24,.27,.20)),.12)                           # socket
        z=s.nz; tip=A([0,-.84-s.nl,z+s.nup]); w=s.nw; d=su(d,chain(q,[(0,-.80,.10),(0,-.86-s.nl*.28,-.10),tip],[w*.62,w*.72,w*1.02],.05),.075); d=su(d,ell(q,tip,(w*1.15,w*1.05,w*.98)),.03); d=su(d,ell(m,(w*1.25,tip[1]+w*1.45,z-.01),(w*.66,w*.95,w*.66)),.035); d=ss(d,ell(m,(w*.60,tip[1]+w*.95,z-w*.82),(w*.34,w*.52,w*.30)),.02)
        d=ss(d,ell(q,(0,-.985,-.525),(.028,.10,.065)),.05)                                  # groove under the nose
        if s.sdf is not None: d=s.sdf(s,q,m,d)
        return d
    def sdf_(s,p):
        q=s.q(p); d=s.base(q); near=d<.25
        if near.any():
            k=q[near]; dn=d[near]; fr=k[:,1]<-.3; t,h,u,l,out=s.mouth(k); up=np.where(h>=0,h/np.maximum(u,1e-3),-h/np.maximum(l,1e-3)); lip=np.sqrt(np.clip(1-(up*1.0-.42)**2/.58**2*.98,0,1))*np.where(h>=0,s.lu*.46*np.clip(u/s.lu*1.6,0,1),s.ll*.62*np.clip(l/s.ll*1.5,0,1))*(out<1e-6); dn=dn-lip*fr; dn=dn+(.024*np.exp(-(h/.010)**2)+.014*np.exp(-(h/.028)**2))*(out<1e-6)*fr*sst(0,.12,np.minimum(t,1-t)+.03)
            for x,z in((s.mx[0]-.012,s.mz[0]+.004),(s.mx[1]+.012,s.mz[-1]+.004)): dn=dn+.030*np.exp(-(((k[:,0]-x)/.030)**2+((k[:,2]-z)/.036)**2))*fr; 
            sg=1 if s.mz[-1]>s.mz[0] else -1; dn=dn-.030*np.exp(-(((k[:,0]-(s.mx[1] if sg>0 else s.mx[0])-sg*.10)/.07)**2+((k[:,2]-max(s.mz)-.06)/.09)**2))*fr      # cheek pushed by the smile
            if s.eyes:
                e,i,hh=s.eye2(k); dn=dn-.020*np.exp(-((e-.040)/.036)**2)*sst(-.02,.05,hh)-.008*np.exp(-((e-.035)/.030)**2)*sst(.02,-.03,hh)+.012*np.exp(-((e-.115)/.022)**2)*sst(.03,.09,hh); dn=ss(dn,np.maximum(e,k[:,1]+.35),.012)
            d[near]=dn
        if s.ear:
            m=np.stack([np.abs(q[:,0]),q[:,1],q[:,2]],1); R=rx(-.12)@ry(.32)@rz(-.25); k=(m-A([.86,.10,-.13]))@R; e=np.maximum(ell(k,(0,0,0),(.055,.155,.23)),-ell(k,(.05,-.02,.0),(.055,.105,.165))); e=su(e,ell(k,(.0,.045,-.05),(.04,.035,.09)),.03); d=su(d,e,.035)
        return d*s.S*.82
    def skin_(s,c):
        q=s.q(c.P); m=np.abs(q[:,0]); z=q[:,2]; fr=sst(-.15,-.45,q[:,1]); g2=lambda x,zz,a,b: np.exp(-(((m-x)/a)**2+((z-zz)/b)**2)); col=np.tile(H(s.skin),(c.n,1)); sh=H(s.skin2)
        col=mix(col,sh,np.clip(sst(-.70,-1.12,z)*.60+sst(.50,.86,m)*.42*fr+(1-fr)*.25,0,1)); col=mix(col,np.minimum(H(s.skin)*1.16+.03,1),(g2(0,.42,.40,.26)*.5+g2(.40,-.30,.16,.10)*.55+g2(0,-.22,.05,.22)*.6)*fr)
        col=mix(col,H(s.blush),np.clip(g2(.46,-.42,.20,.12)*.34+g2(0,s.nz-.01,.10,.08)*.55*(q[:,1]<-.9)+g2(0,-.98,.16,.08)*.25,0,1)*fr+(m>.84)*.45*(1-fr)); col=mix(col,sh*.80,np.clip(g2(.0,s.nz-.10,.075,.045)*.60+g2(s.ex-.02,s.ez+.15,.24,.07)*.42+g2(.13,s.ez+.02,.05,.10)*.30+g2(0,-.79,.13,.035)*.42,0,1)*fr)
        if s.powder: col=mix(col,H('efe6e6'),s.powder*fr)
        if s.freckle:
            d1,_,i_=wor(np.stack([q[:,0],q[:,1]*.3,z],1),17.,5); f_=sst(.26,.14,d1)*(i_>.42)*np.clip(g2(.34,-.33,.26,.10)+g2(0,-.24,.12,.09),0,1); col=mix(col,sh*.72,f_*s.freckle)
        t,h,u,l,out=s.mouth(q); inl=(out<.004)&(q[:,1]<-.3); ul=sst(-.004,.006,u-h)*(h>=0); lw=sst(-.004,.006,l+h)*(h<0); L_=H(s.lip); col=mix(col,L_*.80,ul*inl*.86); col=mix(col,L_*1.10,lw*inl*.72); col=mix(col,np.minimum(L_*1.65+.08,1),lw*inl*np.exp(-(((-h/np.maximum(l,1e-3))-.42)/.22)**2)*np.exp(-((t-.5)/.22)**2)*.38)
        wd=.0085*np.sin(np.pi*np.clip(t*1.04-.02,0,1))**.35+.001; col=mix(col,H(s.lipd),sst(wd+.007,wd-.002,np.abs(h))*(np.abs(t-.5)<.535)*(q[:,1]<-.3))
        if s.eyes:
            e,i,hh=s.eye2(q); X=m; wg=np.interp(X,[s.ex-s.ew/2,s.ex-s.ew*.2,s.ex+s.ew*.25,s.ex+s.ew/2+.03],[.35,.75,1.15,1.35]); col=mix(col,sh*.62,np.exp(-((e-.112)/.014)**2)*sst(.05,.11,hh)*.70*(q[:,1]<-.3)); col=mix(col,sh*.75,np.exp(-((e-.060)/.016)**2)*sst(-.04,-.09,hh)*.36); ls=sst(s.lashw*wg+.009,s.lashw*wg-.004,e)*sst(-.012,.022,hh+.02*(X>s.ex+s.ew*.42)); col=mix(col,H(s.lash),ls*(q[:,1]<-.3)); col=mix(col,H(s.lash)*1.6+.05,sst(.012,.002,e)*(hh<=.02)*.55)
            for k,sg in enumerate((-1,1)):
                U=s.E[k][1]; o=U[-1]; g_=seg2(q[:,0]*sg,z,[U[-4],o,o+A([s.wing,s.wing*.55])],[s.lashw*.9,s.lashw*.80,.001]); col=mix(col,H(s.lash),sst(.006,-.004,g_)*(q[:,1]<-.2))
            cor=np.exp(-(((X-(s.ex-s.ew/2))/.030)**2+((z-s.ez+.02)/.030)**2))*(e<.01); col=mix(col,H('b0584e'),cor*.7)
        if s.scalp: hl=q[:,2]+s.hairz-1.05*np.clip(-q[:,1]-.05,0,1)-.10*np.exp(-(m/.22)**2)*fr+.05*(fbm(np.stack([q[:,0]*3,q[:,1]*3,q[:,2]*.6],1),3.,3,8)-.5); sc_=H(s.scalp)*(.72+.62*fbm(np.stack([q[:,0]*34,q[:,1]*5,q[:,2]*5],1),1.,3,4))[:,None]; hl=hl+.10*(fbm(np.stack([q[:,0]*26,q[:,1]*4,q[:,2]*3],1),1.,2,6)-.5); col=mix(col,sc_,sst(-.075,.060,hl)*(1-(m>.80)*(np.abs(z+.13)<.26)*(np.abs(q[:,1]-.1)<.22)))
        if s.extra is not None: col=s.extra(s,c,q,col)
        return paint('ffffff',extra=lambda c_,_: col,r=.62,ao=.46*s.shade,edge=.08,nz_=.05)(c)
    def part(s,tris=6200,res=.0019,dens=2.8): lo,hi=s.c-s.S*1.55,s.c+s.S*1.55; return Part('face',s.sdf_,lo,hi,res,s.skin_,tris,dens=dens,cve=.005,de=.0009)
    def balls(s,glow=0.,slit=1.,dens=2.6):
        r=.25; yb=-.783+r
        def f(p): q=s.q(p); return np.maximum(np.minimum(ln(q-A([-s.ex,yb,s.ez]))-r,ln(q-A([s.ex,yb,s.ez]))-r),np.minimum(s.eye2(q)[0],.3)-.018)*s.S*.9
        def col(c):
            q=s.q(c.P); sg=np.sign(q[:,0]); X=np.abs(q[:,0]); lx,lz=s.look; x=q[:,0]-sg*(s.ex-.012)-lx; z=q[:,2]-s.ez-lz-.012; r_=np.sqrt(x*x+z*z); e,i,hh=s.eye2(q); col=mix(H(s.white),H('a88f98'),sst(.12,.24,np.abs(q[:,0]-sg*s.ex))*.55); a,b=H(s.iris2),H(s.iris); an=np.arctan2(z,x); fib=.5+.5*np.sin(an*23+3*np.sin(an*5)); ic=mix(a,b,sst(.10,-.09,z+.0*x)*.85+.12*fib); ic=mix(ic,np.minimum(b*1.5+.12,1),np.exp(-(((z+.075)/.045)**2+(x/.085)**2))*.85); ic=mix(ic,a*.35,sst(s.ir*.80,s.ir*.97,r_)); col=mix(col,ic,sst(s.ir+.006,s.ir-.006,r_)); pr=np.sqrt((x/slit)**2+z*z); col=mix(col,H('07050a'),sst(s.pup+.007,s.pup-.007,pr))
            up=np.where(hh>-.3,np.interp(X,s.E[1][1][:,0],s.E[1][1][:,1])*(sg>0)+np.interp(X,s.E[0][1][:,0],s.E[0][1][:,1])*(sg<0)-q[:,2],0); col=col*(1-.62*np.exp(-np.clip(up,0,1)/.045))[:,None]; g=np.maximum(sst(.036,.028,np.sqrt((x+.052)**2+((z-.050)*1.0)**2)),sst(.017,.011,np.sqrt((x-.060)**2+(z+.060)**2))*.75)
            return dict(c=mix(col,[1,1,1],g),r=.25,e=np.maximum(g*.45,glow*sst(s.ir+.01,s.ir-.03,r_)))
        L=A([s.w((x,y,z)) for x in(-s.ex-r-.05,s.ex+r+.05) for y in(yb-r-.05,yb+.05) for z in(s.ez-r-.05,s.ez+r+.05)]); return Part('eyes',f,L.min(0),L.max(0),.0024,col,620,dens=dens)
    def brows(s,w=(.030,.046,.034,.006),tris=700,h=.040):
        def f(p):
            q=s.q(p); d=np.full(len(q),9.)
            for i,sg in enumerate((-1,1)): pts=[(x,0,z+s.browlift[i]+s.browa[i]*(x-.36)) for x,z in cr(s.browp,np.linspace(0,1,9))]; k=np.stack([q[:,0]*sg,q[:,1]*0,q[:,2]],1); d=np.minimum(d,chain(k,pts,np.interp(np.linspace(0,1,9),np.linspace(0,1,4),w),.01))
            sk=s.sdf_(p)/s.S/.82; return np.maximum(np.maximum(d,sk-h),-(sk+.06))*s.S*.7+np.where(q[:,1]>-.1,1,0)
        L=A([s.w((x,y,z)) for x in(-.95,.95) for y in(-1.1,-.2) for z in(-.05,.60)]); return Part('brow',f,L.min(0),L.max(0),.0017,hairp(s.brow,gloss=.8,ax=0),tris,dens=1.6)
# ---------------------------------------------------------------- hair
def lockcol(base,root,tip,seed=0,hi=.5,streak=None):
    B,Rt,T=H(base),H(root),H(tip); rg=np.random.default_rng(seed); k=rg.uniform(.90,1.10); ph=rg.uniform(0,6.28)
    def f(c):
        a,t=c.S[:,0],c.S[:,1]; g=.5+.5*np.sin(a*2*np.pi*3+ph+2.2*np.sin(t*3+ph)); g2=.5+.5*np.sin(a*2*np.pi*7+ph*2+1.5*np.sin(t*4)); col=mix(Rt,B,sst(.0,.38,t)); col=mix(col,T,sst(.45,1.,t)*.75); col=col*(k*(.80+.26*g+.10*g2))[:,None]; top=sst(.05,.75,c.N[:,2]*.7-c.N[:,1]*.45)*np.exp(-((t-.42)/.20)**2)*(.35+.65*g); col=mix(col,np.minimum(B*2.1+.14,1),top*hi)
        if streak is not None: col=mix(col,H(streak),.8*sst(.2,.3,t))
        kk=np.clip(1-c.ao,0,1)**1.1*.80; col=mix(col,col*SH['sh']*1.5+SH['sh']*.08,kk); return dict(c=col,r=.52)
    return f
def lock(name,pts,w,col,flat=.42,up=(0,-1,.3),seg=8,sub=5,prof=((0,.55),(.22,1),(.58,.80),(.85,.40),(1,.02)),dens=1.1,ridge=.16):
    n=len(pts); r=np.interp(np.linspace(0,1,9),[p[0] for p in prof],[p[1] for p in prof])*w; return tubeP(name,pts,r,col,seg,sub,flat,up,dens,disp=lambda a,t: .0011*np.sin(a*2*np.pi*5+2*np.sin(t*4))*sst(0,.1,t),prof=lambda a: 1-ridge*np.cos(2*np.pi*a*2)*.5+ridge*.6*np.maximum(0,-np.cos(2*np.pi*a))**6)

# ---------------------------------------------------------------- clothes
def fold(a,n,seed=0,sharp=.6):          # cloth-like waves: narrow ridges, wide valleys, uneven spacing
    r=np.random.default_rng(seed); p=r.uniform(0,6.28,4); x=a*n+.9*np.sin(a*n*.31+p[0])+.5*np.sin(a*n*.57+p[1]); y=.5+.5*np.sin(x+p[2]); return y**(1+sharp*1.6)*2-1+.22*np.sin(x*2.1+p[3])
def skirtP(name,o,a0,a1,prof,L,col,n=9,amp=.03,seed=0,sq=1.12,sway=(0,0),hem=None,thick=.006,ns=56,nt=16,fs=.10,open_=None,rot=0.,disp=None,dens=1.,lift=None,tw=0.,sharp=.6):
    """hanging cloth round a vertical axis. angles in radians, 0 = front, + = +x side. prof: [(0..1 down, radius)]; L length or L(angle)"""
    R=pc([p[0] for p in prof],[p[1] for p in prof]); o=A(o,float); sw=A(sway,float)
    def f(s,t):
        a=a0+(a1-a0)*s; 
        if open_ is not None: a=a*(1-open_*t*0)+0
        ln_=(L(a) if callable(L) else L); ln_=ln_*(1 if hem is None else 1+hem(a)); w=sst(fs,.75,t)*(.55+.45*t); aa=a+tw*t*t; r=R(np.clip(t,0,1))+amp*w*fold(a,n,seed,sharp)+amp*.35*w*fold(a+t*.25,n*2.3,seed+5,.2); x=r*np.sin(aa+rot); y=-r*np.cos(aa+rot)/sq; z=-t*ln_; k=t**1.6; up=0 if lift is None else lift(a)*t**1.7
        return np.stack([o[0]+x+sw[0]*k,o[1]+y+sw[1]*k,o[2]+z+up],1)
    p=SP(name,f,ns,nt,col,thick=thick,disp=disp,dens=dens); q,N=p.PN(A([.5]),A([.4]),1.); 
    if (N[0,:2]@(p.f(A([.5]),A([.4]))[0,:2]-o[:2]))<0: p.flip=-1
    return p
def ruffP(name,c,R,r0,r1,n,amp,col,droop=.02,thick=.0035,k=6,up=0.,gap=0.,nt=4,yo=1.):
    c=A(c,float)
    def f(s,t): a=gap+(2*np.pi-2*gap)*s; w=np.sin(a*n); r=r0+(r1-r0)*t; z=up+amp*w*(.35+.65*t)-droop*t*t; q=np.stack([r*np.sin(a+.28/n*np.sin(2*a*n)*2),-r*yo*np.cos(a+.28/n*np.sin(2*a*n)*2),z],1); return c+q@R.T
    p=SP(name,f,n*k,nt,col,thick=thick,closed=False,flip=-1); p.rect=True; return p
def armP(name,pts,rad,col,wr=(),seg=20,nt=44,seed=0,flat=1.,up=(0,0,1),dens=1.,disp=None,flute=None):
    """sleeve or trouser leg: a tube with cloth rolls. wr: [(at, count, depth, spacing)]"""
    r=np.random.default_rng(seed); W=[(c+(i-(n-1)/2)*g+r.uniform(-.2,.2)*g,d*r.uniform(.6,1.15),r.uniform(0,6.28),r.uniform(.4,1.)) for c,n,d,g in wr for i in range(n)]
    base=tubeP(name,pts,rad,col,seg,4,flat,up,dens); g=base.f; C=base.C
    def f(a,t):
        P=g(a,t); c=C(np.clip(t,0,1)); th=2*np.pi*a; h=0
        for t0,d,ph,q in W: x=(t-t0-.018*np.sin(th+ph)-.006*np.sin(2*th+ph*2))/.012; h=h+d*np.exp(-np.abs(x)**1.5)*(.35+.65*(.5+.5*np.cos(th-ph))**q)
        if flute is not None: h=h+flute(th,t)
        v=P-c; return P+nz(v)*(h if np.ndim(h) else np.full(len(P),h))[:,None]
    p=SP(name,f,seg,nt,col,closed=True,flip=base.flip,dens=dens,disp=disp); p.C=C; return p
def ringP(name,c,ax,r,h,th,col,flare=0.,seg=26,fl=None,flat=1.,up=(0,-1,0)):
    """band or cuff around an axis; flare widens it along the axis"""
    R=aim((0,0,0),ax,up); c=A(c,float)
    def f(s,t): a=2*np.pi*s; z=(t-.5)*h; rr=r+flare*t+(fl(a,t) if fl else 0); return c+np.stack([rr*np.cos(a),rr*np.sin(a)*flat,z],1)@R.T
    p=SP(name,f,seg,3,col,thick=th); return p
def leafP(name,pts,w,col,up=(0,-1,0),nt=5,ns=2,cup=.25,prof=((0,.5),(.3,1),(.7,.8),(1,.03)),thick=.0024,dens=.8):
    P=A(pts,float); C=CubicSpline(np.linspace(0,1,len(P)),P,bc_type='natural'); W=pc([p[0] for p in prof],[p[1] for p in prof]); up=A(up,float)
    def f(s,t): c=C(t); T=nz(C.derivative()(t)); sd=nz(np.cross(T,up)); o=np.cross(sd,T); x=(s-.5)*2; r=W(np.clip(t,0,1))*w; return c+sd*(x*r)[:,None]+o*(-cup*r*x*x)[:,None]
    p=SP(name,f,ns,nt,col,thick=thick,dens=dens); q,N=p.PN(A([.5]),A([.5]),1.); 
    if N[0]@up<0: p.flip=-1
    return p
def cloth(base,b2=None,seed=0,grad=None,extra=None,edge=None,r=.88,weave=1.,ao=.85,wet=None):
    """extra(c,col) gets c.S (s,t,side). edge=(colour,width in t from the hem)"""
    def ex(c,col):
        w=.5+.5*np.sin(c.P[:,0]*900+c.P[:,1]*500)*np.sin(c.P[:,2]*900); col=col*(1-.05*weave+.10*weave*w)[:,None]
        if edge is not None: col=mix(col,H(edge[0]),sst(1-edge[1]-.006,1-edge[1]+.004,c.S[:,1]))
        rr=np.full(c.n,float(r))
        if wet is not None: k=sst(wet[0]+.10,wet[0]-.02,c.P[:,2]+.06*(fbm(c.P,9,3,seed+4)-.5)); col=mix(col,col*.42+H(wet[1])*.16,k); rr=rr-.42*k; ln_=np.exp(-((c.P[:,2]+.06*(fbm(c.P,9,3,seed+4)-.5)-wet[0]-.05)/.014)**2); col=mix(col,H(wet[1]),ln_*.55)
        o=dict(c=col,r=rr)
        if extra is not None: x=extra(c,col); o=x if isinstance(x,dict) else dict(c=x,r=rr)
        return o
    return paint(base,b2,r,0,.10,8,.35,ao,grad,seed,ex)
