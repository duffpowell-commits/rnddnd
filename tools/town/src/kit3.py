"""Figure builder on top of kit2: lathe garments, sleeves, boots, belts, hands."""
from kit2 import *
def lathe(o,prof,sq=1.15,fold=None,th=.006,front=None,back=None,hem=None,top=0.,solid=False,sx=0.,sy=0.,k=.72):
    """cloth of revolution round a vertical axis at o. prof: [(t down, radius)]; fold=(n,amp,t0,t1); front(t)=half opening angle at the front"""
    T,Rr=A(prof,float).T; o=A(o,float); L=T[-1]
    def f(p):
        q=p-o; t=-q[:,2]; tt=np.clip(t,0,9); x=q[:,0]-sx*tt; y=q[:,1]-sy*tt; a=np.arctan2(x,-y); r=np.sqrt(x*x+(y*sq)**2); rr=np.interp(t,T,Rr)
        if fold: n,am,t0,t1=fold[:4]; w=sst(t0,t1,t); rr=rr+am*w*(np.sin(a*n+1.1*np.sin(t*5+a*2))*.65+.35*np.sin(a*(n*1.9)+t*4+1.3))
        d=(r-rr-th) if solid else np.abs(r-rr)-th; h=L+(hem(a) if hem else 0); d=np.maximum(np.maximum(d,top-t),t-h)
        if front is not None: d=np.maximum(d,(front(t)-np.abs(a))*rr*.7)
        if back is not None: d=np.maximum(d,(back(t)-(np.pi-np.abs(a)))*rr*.7)
        return d*k
    f.o=o; f.L=L; f.R=Rr.max()+ (fold[1] if fold else 0)+.02; f.hem=lambda P: (lambda q: L+(hem(np.arctan2(q[:,0]-sx*np.clip(-q[:,2],0,9),-(q[:,1]-sy*np.clip(-q[:,2],0,9)))) if hem else 0)+q[:,2])(P-o); f.ang=lambda P: np.arctan2((P-o)[:,0]-sx*np.clip(-(P-o)[:,2],0,9),-((P-o)[:,1]-sy*np.clip(-(P-o)[:,2],0,9))); f.t=lambda P: -(P-o)[:,2]
    f.sh=(sx*L,sy*L); return f
class Fig:
    def __init__(s,J): s.J=J; s.P=[]; s.n=J['neck']; s.pl=J['pel']
    def add(s,name,f,lo,hi,res,col,tris,disp=None,**k): s.P.append(Part(name,f,lo,hi,res,col,tris,disp,**k)); return f
    def bx(s,name,f,pts,pad,res,col,tris,disp=None,**k): lo,hi=bbox(pad,*pts); return s.add(name,f,lo,hi,res,col,tris,disp,**k)
    def lat(s,name,f,res,col,tris,disp=None,extra=.08,**k):
        R=f.R; lo=f.o-A([R,R,f.L+extra]); hi=f.o+A([R,R,.03]); lo[:2]=np.minimum(lo[:2],lo[:2]+A(f.sh)); hi[:2]=np.maximum(hi[:2],hi[:2]+A(f.sh)); return s.add(name,f,lo,hi,res,col,tris,disp,**k)
    def torso(s,chest,waist,hip,bust=0,sl=.05,zc=.70,zw=.28,back=0.):
        n,pl=s.n,s.pl; L=np.linalg.norm(n-pl); ax=(n-pl)/n[2]*0; lx=(n[0]-pl[0])/L; ly=(n[1]-pl[1])/L; J=s.J
        def f(p):
            k=p-pl; q=np.stack([np.abs(k[:,0]-lx*k[:,2]),k[:,1]-ly*k[:,2],k[:,2]],1); d=su(ell(q,(0,.004,L*zc),(chest[0],chest[1],L*.34)),ell(q,(0,0,L*zw),(waist[0],waist[1],L*.32)),.06); d=su(d,fcone(p,J['shR'],J['shL'],sl,sl,(1,1,.9)),.05); d=su(d,ell(q,(0,.004,-.005),(hip[0],hip[1],.085)),.05)
            if bust: d=su(d,ell(q,(chest[0]*.42,-chest[1]*.62,L*(zc-.02)),(bust,bust*.86,bust*.92)),.03)
            return d
        f.x=lambda k: k[:,0]-lx*k[:,2]; s.bod=f; return f
    def neck(s,r,col,hz=.03,tris=500): n=s.n; hd=s.J['head']; return s.add('neck',lambda p: su(cone(p,n-A([0,0,.05]),hd+A([0,.010,hz]),r,r*.93),np.maximum(s.bod(p)-.002,-(p[:,2]-n[2]+.15)),.02),n-A([.13,.13,.16]),hd+A([.10,.11,hz+.05]),.0036,col,tris)
    def sleeve(s,k,col,r=(.060,.056),puff=0.,rip=.0050,upto=1.,end=.018,tris=1000):
        sh,el,wr=(s.J[a+k] for a in('sh','el','wr')); u=u_(el-sh); L=np.linalg.norm(el-sh)
        def f(p): t=(p-sh)@u; d=cone(p,sh,el,r[0],r[1]); d=su(d,ell(p,sh+u*L*.45,(r[0]+puff,r[0]+puff,L*.52),aim(sh,el)),.02) if puff else d; return np.maximum(d+rip*np.sin(t*105+2*np.sin(p[:,0]*40)),t-L*upto-end)
        s.bx('slv'+k,f,(sh,el),r[0]+puff+.035,.0040,col,tris)
    def fsleeve(s,k,col,r=(.056,.050,.042),rip=.0045,tris=800):
        sh,el,wr=(s.J[a+k] for a in('sh','el','wr')); u=u_(wr-el); s.bx('fsl'+k,lambda p: np.maximum(chain(p,[el,el+(wr-el)*.5,wr],[r[0],r[1],r[2]],.01)+rip*np.sin(((p-el)@u)*110+2*np.sin(p[:,0]*50+1)),(p-wr)@u),(el,wr),r[0]+.03,.0036,col,tris)
    def roll(s,k,col,r=.049,t=.0145): el=s.J['el'+k]; u=u_(el-s.J['sh'+k]); s.bx('roll'+k,lambda p: (lambda q: np.minimum(tor(q,(0,0,.012),r,t,2),tor(q,(0,0,-.010),r+.002,t+.001,2)))((p-el)@aim((0,0,0),u)),(el,),r+.03,.0032,col,420)
    def fore(s,k,col,r=(.040,.027)): el,wr=s.J['el'+k],s.J['wr'+k]; s.bx('arm'+k,lambda p: su(cone(p,el,wr,r[0],r[1]),ell(p,el+(wr-el)*.28,(r[0]*1.03,r[0]*1.03,.062),aim(el,wr)),.02),(el,wr),.06,.0036,col,420)
    def cuff(s,k,col,a=.45,b=1.,r=(.048,.038),lip=0.,tris=460,disp=None,name='brc'):
        el,wr=s.J['el'+k],s.J['wr'+k]; A0,B0=el+(wr-el)*a,el+(wr-el)*b; ax=u_(B0-A0)
        def f(p): d=np.maximum(cone(p,A0,B0,r[0],r[1]),np.maximum(-(p-A0)@ax,(p-B0)@ax)); return d if not lip else np.minimum(np.minimum(d,tor((p-A0)@aim((0,0,0),ax),(0,0,.004),r[0],lip,2)),tor((p-B0)@aim((0,0,0),ax),(0,0,-.004),r[1],lip,2))
        s.bx(name+k,f,(A0,B0),r[0]+.03,.0032,col,tris,disp)
    def strap(s,k,ts,r,col,w=.007,th=.004,seg='fore'):
        a,b=(s.J['el'+k],s.J['wr'+k]) if seg=='fore' else (s.J['sh'+k],s.J['el'+k]); ax=u_(b-a)
        for i,t in enumerate(ts): c0=a+(b-a)*t; rr=r[0]+(r[1]-r[0])*t; s.bx('st%s%s%d'%(seg,k,i),lambda p,c0=c0,rr=rr: (lambda q: np.maximum(np.abs(ln(q[:,:2])-rr)-th,np.abs(q[:,2])-w))((p-c0)@aim((0,0,0),ax)),(c0,),rr+.012,.0028,col[i%len(col)] if isinstance(col,list) else col,260)
    def grip(s,k,gx,skin,glove=None,cut=.022,r=.0145,L=1.12,hr=.0135,dist=.074,tris=1500):
        wr,hd=s.J['wr'+k],s.J['hd'+k]; gc=wr+hd*dist*L/1.1; side=1 if k=='R' else -1; gx=u_(gx)
        col=skin if glove is None else paint(skin.base,skin.b2,.6,extra=lambda c,col: mix(col,H(glove),((c.P-gc)@hd<cut)*1.)) if isinstance(skin,Sk) else skin
        s.bx('hand'+k,lambda p: fist(p,gc,gx,hd,side,r,L,hr,wr),(gc,wr),.09*L,.0027,col if not isinstance(col,Sk) else col.p,tris,dens=1.3); return gc,gx
    def open(s,k,up,skin,glove=None,cut=.088,r=.0135,L=1.12,curl=(.35,.45,.35),spread=.12,thumb=(.9,.2),side=None,each=None,tris=1600):
        wr,hd=s.J['wr'+k],s.J['hd'+k]; side=side if side is not None else (-1 if k=='L' else 1); col=skin.p if glove is None else paint(skin.base,skin.b2,.6,extra=lambda c,col: mix(col,H(glove),((c.P-wr)@hd<cut*L)*1.))
        s.bx('hand'+k,lambda p: su(hand5(p,wr+hd*.004,hd,up,side,r,L,curl,spread,thumb,each),cone(p,wr-hd*.02,wr+hd*.03,r*2.2,r*2.1),.014),(wr,wr+hd*.10*L),.085*L,.0027,col,tris,dens=1.3)
    def leg(s,k,col,r=(.078,.056,.044),tris=900,upto=1.): h,kn,an=(s.J[a+k] for a in('hip','kn','an')); s.bx('leg'+k,lambda p: su(cone(p,h,kn,r[0],r[1]),cone(p,kn,an,r[1]*.97,r[2]),.02)+creases(p,kn,kn-h,3,.026,-.005,.007)+creases(p,h+(kn-h)*.15,kn-h,2,.03,-.004,.008),(h,kn,an),r[0]+.03,.0050,col,tris)
    def boot(s,k,yaw,col,sole,size=1.3,cuff=.62,rc=.072,ra=.052,toe=.155,fold=None,straps=(),strapc=None,buck=None,frill=.018):
        kn,an=s.J['kn'+k],s.J['an'+k]; up,so,(a0,Rf,cu,ax)=boot(an,kn,yaw,size,cuff,rc,ra,toe); lo,hi=bbox(.13*size,an,cu); lo[1]-=.07*size; lo[2]=-.01; s.add('boot'+k,up,lo,hi,.0042,col,1300,dens=1.1); s.add('sole'+k,so,lo,A([hi[0],hi[1],.03*size+.01]),.0036,sole,420)
        if fold: c2,rr=fold; s.bx('cuff'+k,lambda p: (lambda q: np.maximum(np.abs(ln(q[:,:2])-(rr+.30*np.clip(q[:,2]+.01,0,1)))-.0060,np.maximum(q[:,2]-.018,-q[:,2]-.058+frill*np.sin(np.arctan2(q[:,0],q[:,1])*2)))*.85)((p-cu)@aim((0,0,0),ax)),(cu,),rr+.05,.0036,c2,700)
        for j,t in enumerate(straps):
            c0=an+(kn-an)*t; rr=ra*size+(rc-ra*size)*t/cuff+.004; s.bx('bs%s%d'%(k,j),lambda p,c0=c0,rr=rr: (lambda q: np.maximum(np.abs(ln(q[:,:2])-rr)-.0060,np.abs(q[:,2])-.0100))((p-c0)@aim((0,0,0),ax)),(c0,),rr+.02,.0032,strapc,320); fr=u_(Rf@A([0,-1,0])-ax*((Rf@A([0,-1,0]))@ax)); c3=c0+fr*(rr+.006); BRt=np.stack([np.cross(-fr,ax),-fr,ax],1); buck and s.bx('bb%s%d'%(k,j),buckle(c3,BRt,.015,.015,.0045),(c3,),.03,.0019,buck,200)
    def belt(s,name,z,tilt,w,col,o=.030,th=.006,surf=None,tris=700): f=surf or s.bod; pl=s.pl; s.add(name,lambda p: np.maximum(np.abs(f(p)-o)-th,np.abs((p-pl)[:,2]-z-tilt*(p-pl)[:,0])-w),pl+A([-.30,-.26,z-.06-abs(tilt)*.2]),pl+A([.30,.26,z+.06+abs(tilt)*.2]),.0036,col,tris)
    def front(s,x,z,f=None,o=.0):       # point on the front of a surface
        f=f or s.bod; pl=s.pl; y=np.linspace(-.40,0,400); p=np.stack([np.full(400,pl[0]+x),pl[1]+y,np.full(400,pl[2]+z)],1); d=f(p)-o; i=np.argmax(d<0); return p[i]
    def buck(s,name,c,R,col,w=.027,h=.024,t=.0055): s.bx(name,buckle(c,R,w,h,t),(c,),max(w,h)+.02,.0022,col,300)
    def pouch(s,name,c,yaw,sz,col,btn=None): c=A(c,float); s.bx(name,pouch(c,rz(yaw),sz),(c,),max(sz)*1.8,.0030,col,380); q0=c+rz(yaw)@A([0,-sz[1]*1.25,sz[2]*.25]); btn and s.bx(name+'b',lambda p: ell(p,q0,(.0068,.005,.0068)),(q0,),.010,.0018,btn,50)
    def hair(s,hd,L,base,cut=None,b2=None,tip=None,k=.022,res=.0028,tris=5600,crown=(0,.12,.30),cr=(.99,1.08,1.00),nst=7,seed=0,name='hair',gl=.80):
        """locks with real strands: colour and grooves follow each lock's own direction"""
        hf=locks(L,k); C=[];Tn=[];U=[];Rr=[]
        for pts,rs in L:
            P=A(pts,float); n=len(P); Q=np.vstack([2*P[0]-P[1],P,2*P[-1]-P[-2]]); c=[];r=[]; tt=np.linspace(0,n-1,(n-1)*8+1)
            for t in tt: i=min(int(t),n-2); u=t-i; a_,b_,c_,e_=Q[i:i+4]; c.append(.5*((2*b_)+(c_-a_)*u+(2*a_-5*b_+4*c_-e_)*u*u+(3*b_-a_-3*c_+e_)*u**3)); r.append(np.interp(t,np.arange(n),rs))
            c=A(c); g=nz(np.gradient(c,axis=0)); C.append(c);Tn.append(g);U.append(tt/(n-1));Rr.append(r)
        C=np.vstack(C);Tn=np.vstack(Tn);U=np.concatenate(U);Rr=np.concatenate(Rr); T=cKDTree(C); lid=np.concatenate([np.full((len(l[0])-1)*8+1,i) for i,l in enumerate(L)])
        def loc(P):
            q=hd.q(P); d,i=T.query(q,k=4,workers=2); j=np.argmin(d-Rr[i]*.9,1); i=i[np.arange(len(q)),j]; v=q-C[i]; t=Tn[i]; ref=nz(np.cross(t,np.tile(A([.31,.9,.29]),(len(q),1)))); w=np.cross(t,ref); return np.arctan2((v*w).sum(1),(v*ref).sum(1)),U[i],lid[i]
        def st(P): an,u,l=loc(P); return np.sin(an*nst+l*1.7+1.2*np.sin(u*7+l))*.6+.4*np.sin(an*(nst*2.3)+l*3.1+2*u)
        B=H(base); B2=H(b2) if b2 else B*.58; Tp=H(tip) if tip else np.minimum(B*1.28+.03,1)
        def ex(c,col): an,u,l=loc(c.P); s_=np.sin(an*nst+l*1.7+1.2*np.sin(u*7+l))*.6+.4*np.sin(an*(nst*2.3)+l*3.1+2*u); col=mix(B2,B,sst(-.9,.5,s_)); col=mix(col,Tp,sst(.45,1.,u)*.55+sst(.3,1.,s_)*.25*sst(-.1,.7,c.N[:,2])); return col*(.92+.16*((l*.37)%1))[:,None]
        Pp=A([x for l,_ in L for x in l]); lo=Pp.min(0)-.35; hi=Pp.max(0)+.35; cs=[hd.w((a_,b_,c_)) for a_ in(lo[0],hi[0]) for b_ in(lo[1],hi[1]) for c_ in(lo[2],hi[2])]
        if cut is not None: cs+=[hd.w((a_*1.1,b_*1.2+.12,1.35*c_)) for a_ in(-1,1) for b_ in(-1,1) for c_ in(0,1)]
        cs=A(cs); f=(lambda p: (lambda q: su(hf(q),np.maximum(ell(q,crown,cr),-cut(q)),.04))(hd.q(p))*hd.S*.85) if cut is not None else (lambda p: hf(hd.q(p))*hd.S*.85)
        s.add(name,f,cs.min(0),cs.max(0),res,paint(base,None,gl,0,.0,9,.55,.7,None,seed,ex),tris,lambda P: hd.S*.018*st(P),dens=1.3)
class Sk:
    def __init__(s,base,b2): s.base,s.b2=base,b2; s.p=paint(base,b2,.6,edge=.15,ao=.75)
def knit(a=.0010,f=900): return lambda p: a*np.sin(p[:,0]*f)*np.sin(p[:,2]*f)
def bake_main(g,defaults={}):
    w=sys.argv[1]; r=int(sys.argv[2]) if len(sys.argv)>2 else 1024; base=dict(hero=dict(floor=0.,ao=.20),early=dict(floor=0.,ao=.20),monster=dict(floor=0.,ao=.20),wall=dict(ao=.22),side=dict(ao=.22),floor=dict(ao=.15),props=dict(floor=0.,ao=.25),hand=dict(ao=.10)); base.update(defaults); bake(os.path.basename(sys.argv[0])[:-3]+'_'+w,g[w](),r,**base.get(w,{}))
