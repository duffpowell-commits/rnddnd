"""Character kit for round 2: faces with real lids and expressions, locks of hair, five-finger hands, layered costume, painted materials."""
from anat import *
import s1,core
core.SMOOTH=14
H=hexc
u_=lambda v: A(v,float)/np.linalg.norm(v)
# ---------- paint
SH=dict(sh=H('2a1a2e'),top=.10)          # per style: shadow tint, top light
def paint(base,b2=None,r=.8,m=0.,nz_=.10,f=9,edge=.35,ao=.85,grad=None,seed=0,extra=None,e=0.,st=(1,1,1)):
    """hand-painted look: soft two-tone, tinted creases, light on top planes and edges, gradient down the piece"""
    a=H(base); b=H(b2) if b2 else a*.80
    def F(c):
        n=fbm(c.P*A(st),f,3,seed); col=mix(b,a,sst(.25,.70,n)); col=col*(1-nz_/2+nz_*fbm(c.P,f*4,2,seed+3))[:,None]; hw=(fbm(c.P*A([1.3,1.3,.7]),7,2,seed+31)-.5)*2; col=col*(1+hw[:,None]*A([.075,.0,-.075]))
        if grad: z=np.clip((c.P[:,2]-grad[0])/(grad[1]-grad[0]),0,1); col=mix(col*(H(grad[2]) if len(grad)>2 else .62),col,z)
        col=col*(1+SH['top']*(c.N[:,2]*.8))[:,None]; rr=np.full(c.n,float(r)); mm=np.full(c.n,float(m)); ee=np.full(c.n,float(e))
        if extra is not None:
            x=extra(c,col); x=x if isinstance(x,dict) else dict(c=x); col=x['c']; rr=x.get('r',rr); mm=x.get('m',mm); ee=x.get('e',ee)
        k=np.clip(1-c.ao,0,1)**1.15*ao; col=mix(col,col*SH['sh']*1.6+SH['sh']*.10,k); col=mix(col,np.minimum(col*1.45+.05,1),np.clip(c.cv*.5,0,.6)*edge/.6*.9)
        return dict(c=np.clip(col,0,1),r=rr,m=mm,e=ee)
    return F
def metal(base='8a8c8c',b2=None,r=.48,m=.6,wear=.6,seed=0,extra=None):
    def ex(c,col):
        w=sst(.60,.78,fbm(c.P,16,4,seed+5)+.2*(1-c.ao))*wear; col=mix(col,col*.45,w); o=dict(c=col,r=np.clip(r+.35*w+.12*(fbm(c.P,40,3,seed)-.5),0,1),m=np.full(c.n,float(m)))
        if extra is not None: x=extra(c,o); o=x if x is not None else o
        return o
    return paint(base,b2 or base,r,m,.12,8,.8,.7,None,seed,ex)
def leath(base='6b4226',r=.68,seed=0,stitch=None,grad=None): 
    def ex(c,col): 
        w=sst(.55,.75,fbm(c.P,22,4,seed+2)); return mix(col,col*1.35+.03,w*.35)
    return paint(base,None,r,0,.18,14,.75,.85,grad,seed,ex)
gold=lambda seed=0: metal('b08a4c','6e5230',.46,.6,.5,seed)
def band(col,d,w,c2,soft=.0008): return mix(col,H(c2) if isinstance(c2,str) else c2,sst(w+soft,w-soft,np.abs(d)))
# ---------- face
class Head:
    """head space: braincase radius ~1. S = metres per unit. Faces -Y."""
    def __init__(s,c,S,R=None,**k):
        s.c=A(c,float); s.S=S; s.R=np.eye(3) if R is None else R
        d=dict(jw=1.,cw=1.,chin=(0,-.62,-1.02),chinr=(.26,.24,.20),cheek=.24,cheekz=-.38,brow=.10,browy=.0,nose='str',nl=.34,nw=.13,nt=.0,nz=-.42,ex=.35,ey=-.64,ez=-.06,er=.215,au=(24,24),al=(16,16),tilt=(-.18,-.18),look=(0,0),iris='4a7a4a',lash=.030,skin='d9a07a',skin2='c07a58',blush='b8523a',lip='a4584a',smile=[(-.30,-.66),(-.12,-.70),(.12,-.70),(.32,-.60)],mw=.020,md=.12,ear=1.,earp=0.,long=1.,cran=(.93,1.02,.95),stub=0,stubc='4a3a34',lipr=.045,neck=True,mz=0,facey=0.,extra=None,sdf=None)
        d.update(k); s.__dict__.update(d)
    def q(s,p): return ((p-s.c)@s.R)/s.S
    def w(s,v): return s.c+s.R@(A(v,float)*s.S)
    def ec(s,sg): return A([sg*s.ex,s.ey,s.ez])
    def lidn(s,sg,up):
        i=0 if sg<0 else 1; a=np.radians(s.au[i] if up else s.al[i]); t=s.tilt[i]
        return u_([sg*t,np.sin(a),np.cos(a)]) if up else u_([-sg*t*.35,np.sin(a),-np.cos(a)])
    def sdf_(s,p):
        q=s.q(p); q=q*A([1,1,1/s.long]) if s.long!=1 else q; m=np.stack([np.abs(q[:,0]),q[:,1],q[:,2]],1); jw,cw=s.jw,s.cw
        d=ell(q,(0,.10,.25),s.cran); d=su(d,ell(q,(0,-.20+s.facey,-.34),(.70*jw,.70,.80)),.30); ch=A(s.chin,float)
        d=su(d,ell(q,ch,A(s.chinr)*A([cw,1,1])),.22); d=su(d,chain(m,[(.66*jw,.02,-.42),(.50*jw,-.32,-.80+.1*(1-jw)),(.16*cw,ch[1]+.10,ch[2]+.04)],[.15,.16,.14],.1),.20)
        d=su(d,ell(m,(.44,-.56,s.cheekz),(s.cheek*1.1,s.cheek*.9,s.cheek)),.16); d=su(d,chain(m,[(0,-.82+s.browy,.14),(.32,-.82+s.browy,.20),(.62,-.56,.13)],[s.brow*.9,s.brow*1.1,s.brow*.8],.08),.12)
        d=ss(d,ell(m,(s.ex,-1.02,s.ez-.01),(.25,.26,.21)),.10)
        for sg in(-1,1):
            v=q-s.ec(sg); b=ln(v)-(s.er+.030)
            for up in(1,0): n=s.lidn(sg,up); d=su(d,np.maximum(b,-(v@n)+.004),.035)
        n0=A([0,-.80,-.02]); nz_=s.nz; L=s.nl; W=s.nw
        tip=A([0,-.80-L,nz_+s.nt]); d=su(d,chain(q,[n0,(n0+tip)/2+A([0,(-.05 if s.nose=='hook' else .03 if s.nose=='up' else 0),0]),tip],[W*.62,W*.70,W],.08),.10); d=su(d,ell(m,(W*.95,tip[1]+W*1.0,nz_-.02),(W*.62,W*.85,W*.62)),.06); d=ss(d,ell(m,(W*.52,tip[1]+W*.55,nz_-W*.72),(W*.30,W*.42,W*.30)),.03)
        if s.smile is not None:
            pts=[(x,0,z) for x,z in s.smile]; k=q.copy(); k[:,1]=0; ln_=chain(k,pts,[s.mw*.5]+[s.mw]*(len(pts)-2)+[s.mw*.5],.02); fr=np.maximum(q[:,1]+.40,0)*2
            lipm=[(x,0,z) for x,z in s.smile]; l1=chain(k,[(x*.86,0,z-s.lipr*.95*(1-abs(x)*1.4)) for x,z in s.smile],[s.lipr*.4]+[s.lipr]*(len(pts)-2)+[s.lipr*.4],.02); l2=chain(k,[(x*.86,0,z+s.lipr*.80*(1-abs(x)*1.4)) for x,z in s.smile],[s.lipr*.4]+[s.lipr*.8]*(len(pts)-2)+[s.lipr*.4],.02)
            bump=sst(.02,-s.lipr,np.minimum(l1,l2))*s.lipr*.75; d=d-bump*(q[:,1]<-.3); d=np.maximum(d,-np.maximum(ln_,-(d+s.md))) if s.md>.15 else ss(d,np.maximum(ln_,-(d+s.md)),.012)
            for sg in(0,-1): x,z=s.smile[sg]; d=ss(d,ell(q,(x*1.10,-.80,z+.01),(.022,.05,.030)),.05)
        if s.ear: d=su(d,np.maximum(ell(m,(.93,.10,-.12+.0*s.earp),(.085,.19*s.ear,.27*s.ear),rx(-.15)@ry(.25)),-ell(m,(1.02,.05,-.12),(.07,.11*s.ear,.18*s.ear))),.05)
        if s.earp: (lambda a,b: None)(0,0); a_,b_=A([.88,.12,-.05]),A([.95+.95*s.earp,.40*s.earp+.10,.42*s.earp]); RR=aim(a_,b_,(0,1,.2)); kk=(m-a_)@RR; LL=np.linalg.norm(b_-a_); tt=np.clip(kk[:,2]/LL,0,1); ww=.30*np.sin(np.pi*np.clip(tt*.86+.12,0,1))**.9*(1-.35*tt); leaf=np.maximum(np.maximum(np.abs(kk[:,0])-ww,np.abs(kk[:,1]-.55*kk[:,0]**2*np.sign(1)+.03)-.045),np.maximum(-kk[:,2]-.05,kk[:,2]-LL))*.7; d=su(d,leaf,.06)
        if s.sdf is not None: d=s.sdf(s,q,m,d)
        return d*s.S*.9
    def col_(s,c):
        q=s.q(c.P); m=np.abs(q[:,0]); z=q[:,2]; fr=q[:,1]<-.25; col=np.tile(H(s.skin),(c.n,1)); g2=lambda x,zz,a,b: np.exp(-(((m-x)/a)**2+((z-zz)/b)**2))
        col=mix(col,H(s.skin2),np.clip(sst(-.55,-1.05,z)*.55+sst(.55,.95,m)*.45*fr,0,1)); bl=np.clip(g2(.46,s.cheekz-.02,.24,.17)+g2(0,s.nz,.13,.13)*(q[:,1]<-.85),0,1)*fr+(m>.86)*(z<.2)*(q[:,1]>-.1)*.8; col=mix(col,H(s.blush),bl*.42); col=mix(col,H(s.skin2)*.72,g2(s.ex,s.ez,.27,.21)*.28*fr)
        if s.stub: st=np.clip(sst(-.52,-.66,z)*fr+sst(.5,.66,m)*sst(-.15,-.4,z)*fr+g2(0,-.54,.24,.06)*fr,0,1)*(1-sst(.05,.0,s.lipd(q))); col=mix(col,H(s.stubc),st*s.stub*(.6+.5*fbm(c.P,420,2,3)))
        lp=s.lipd(q); 
        if s.smile is not None: col=mix(col,H(s.lip),sst(.012,-.02,lp)*fr*.75); k=q.copy(); k[:,1]=0; pts=[(x,0,zz) for x,zz in s.smile]; ln_=chain(k,pts,[s.mw*.5]+[s.mw]*(len(pts)-2)+[s.mw*.5],.02); col=mix(col,H('3a1418'),sst(.008,-.004,ln_)*fr)
        for sg in(-1,1):
            v=q-s.ec(sg); near=(ln(v)<s.er+.075); du=v@s.lidn(sg,1); col=mix(col,H('1e1216'),sst(s.lash,s.lash*.35,np.abs(du-.004))*near*(v[:,1]<.02)*(s.lash>0)); dl=v@s.lidn(sg,0); col=mix(col,H('4a2420'),sst(.016,.004,np.abs(dl-.004))*near*(v[:,1]<.02)*.7)
        e=0.
        if s.extra is not None: o=s.extra(s,c,q,col); col,e=o if isinstance(o,tuple) else (o,0.)
        return paint('ffffff',extra=lambda c_,_: dict(c=col,e=np.zeros(c.n)+e),r=.66,ao=.50,edge=.12)(c)
    def lipd(s,q):
        if s.smile is None: return np.full(len(q),9.)
        k=q.copy(); k[:,1]=0; return np.minimum(chain(k,[(x*.84,0,z-s.lipr*.95*(1-abs(x)*1.4)) for x,z in s.smile],[s.lipr*.2]+[s.lipr]*(len(s.smile)-2)+[s.lipr*.2],.02),chain(k,[(x*.84,0,z+s.lipr*.75*(1-abs(x)*1.4)) for x,z in s.smile],[s.lipr*.2]+[s.lipr*.75]*(len(s.smile)-2)+[s.lipr*.2],.02))
    def part(s,tris=3600,res=.0021,dens=2.6): lo,hi=s.c-s.S*1.75,s.c+s.S*1.6; e=1.5*(s.earp>0)*s.S; return Part('face',s.sdf_,lo-A([e,0,0]),hi+A([e,0,0]),res,s.col_,tris,dens=dens,cve=.006)
    def eyes(s,glow=0.,white='f2ece2',pup=.30,ir=.60,slit=1.):
        def f(p): q=s.q(p); return np.minimum(ln(q-s.ec(-1)),ln(q-s.ec(1)))*s.S-s.er*s.S
        def col(c):
            q=s.q(c.P); sg=np.sign(q[:,0]); C=np.stack([sg*s.ex,np.full(c.n,s.ey),np.full(c.n,s.ez)],1); v=nz(q-C); lx,lz=s.look; L=nz(np.stack([np.full(c.n,lx)-sg*.05,np.full(c.n,-1.),np.full(c.n,lz)],1)); X=nz(np.cross(L,np.tile(A([0,0,1.]),(c.n,1)))); Z=np.cross(X,L); x,z=(v*X).sum(1),(v*Z).sum(1); fr=(v*L).sum(1)>0; r=np.sqrt(x*x+z*z)
            col=mix(H(white),H('b89a90'),sst(.6,1.,r)*.8); i=H(s.iris); ic=mix(i*.55,np.minimum(i*1.7+.05,1),sst(.35,-.45,z)*sst(pup*.8,ir,r)); ic=mix(ic,i*.22,sst(ir*.80,ir*.98,r)); col=mix(col,ic,sst(ir+.03,ir-.03,r)*fr); pr=np.sqrt((x/slit)**2+z*z); col=mix(col,H('08060a'),sst(pup+.03,pup-.03,pr)*fr); col=col*(1-.45*sst(.15,.75,z))[:,None]
            g=sst(.17,.13,np.sqrt((x+.24)**2+(z-.30)**2)); g2=sst(.09,.06,np.sqrt((x-.22)**2+(z+.26)**2))*.6; g=np.maximum(g,g2)*fr; return dict(c=mix(col,[1,1,1],g),r=.12,e=np.maximum(g*.55,glow*sst(ir+.02,ir-.05,r)*fr))
        E=s.er*s.S*1.2; a,b=s.w(s.ec(-1)),s.w(s.ec(1)); return Part('eyes',f,np.minimum(a,b)-E,np.maximum(a,b)+E,.0020,col,420,dens=2.6)
    def brows(s,pts,w=(.05,.085,.03),col='2a1a14',asym=(0,0),out=.03):
        """pts: list of (x,z) for one side; laid on the skin"""
        def f(p):
            q=s.q(p); d=np.full(len(q),9.)
            for i,sg in enumerate((-1,1)): k=np.stack([q[:,0]*sg,q[:,1]*0,q[:,2]],1); d=np.minimum(d,chain(k,[(x,0,z+asym[i]*(.5+x)) for x,z in pts],list(w),.02))
            sk=s.sdf_(p)/s.S/.9; return np.maximum(np.maximum(d,sk-w[1]*.62),-(sk+.10))*s.S*.8+np.where(q[:,1]>0,1,0)
        return Part('brow',f,s.w((0,0,0))-s.S*1.25,s.w((0,0,0))+s.S*1.25,.0018,hairp(col,gloss=.8),620,dens=1.4)
    def teeth(s,z=-.66,w=.26,h=.07,y=-.76,curve=.5,gap=None,col='efe6d2'):
        def f(p): q=s.q(p); yy=q[:,1]-y-curve*q[:,0]**2; zz=q[:,2]-z; d=np.maximum(np.maximum(np.abs(zz)-h,np.abs(yy)-.06),np.abs(q[:,0])-w); return d*s.S*.8
        def tc(c): q=s.q(c.P); t=np.abs(((q[:,0]/.095)%1)-.5); return mix(H(col),H('9a7a60'),sst(.42,.48,t)*.8)
        return Part('teeth',f,s.w((-w-.1,y-.2,z-h-.1)) if False else s.c-s.S*1.3,s.c+s.S*1.3,.0024,lambda c: dict(c=tc(c)*(.5+.5*c.ao)[:,None],r=.3),160,dens=2.)
def hairp(base,b2=None,seed=0,gloss=.84,hi=.34,ax=2):
    b=H(base)
    def ex(c,col): q=c.P.copy(); q[:,ax]*=.16; s=.6*fbm(q,120,3,seed)+.4*fbm(q,42,2,seed+1); col=mix(b*.62,np.minimum(b*1.30+.02,1),sst(.30,.70,s)); w=sst(.10,.75,c.N[:,2]*.6+.4*s)*hi; return mix(col,np.minimum(b*1.9+.10,1),w*.55)
    return paint(base,b2,gloss,0,.0,9,.5,.85,None,seed,ex)
def lock(q,pts,rs,flat=None,k=.02): return chain(q,pts,rs,k)
def locks(L,k=.012,groove=.0):
    """L: (points, radii) in head units; each lock is a tapered S-curve"""
    def f(q):
        d=None
        for pts,rs in L:
            P=A(pts,float); n=len(P); Q=np.vstack([2*P[0]-P[1],P,2*P[-1]-P[-2]]); C=[];R=[]
            for t in np.linspace(0,n-1,(n-1)*3+1): i=min(int(t),n-2); u=t-i; a,b,c,e=Q[i:i+4]; C.append(.5*((2*b)+(c-a)*u+(2*a-5*b+4*c-e)*u*u+(3*b-a-3*c+e)*u**3)); R.append(np.interp(t,np.arange(n),rs))
            e=chain(q,C,R,.01); d=e if d is None else su(d,e,k)
        return d
    return f
# ---------- hands
def hand5(p,w,d,up,side,r=.0125,L=1.,curl=(.25,.35,.3),spread=.12,thumb=(.8,.35),each=None):
    """fleshy hand. w wrist, d fingers' direction, up = back of the hand, side=+1 when the thumb is on +cross(d,up)"""
    d=u_(d); up=u_(A(up,float)-d*(A(up)@d)); x=np.cross(d,up)*side; w=A(w,float); R=np.stack([x,up,d],1); q=(p-w)@R
    o=su(ell(q,(0,0,.045*L),(.040*L,.0175*L,.046*L)),ell(q,(.018*L,-.006*L,.030*L),(.022*L,.018*L,.032*L)),.012)
    for i in range(4):
        f=(i-1.5)*spread; c=each[i] if each else curl; b=A([(1.5-i)*.0195*L,0,.080*L-.004*abs(i-1.2)*L]); dd=A([-np.sin(f),0,np.cos(f)]); ls=A((.034,.024,.020))*L*(1-.09*abs(i-1.3)); pt=[b]; a=0
        for j,l in enumerate(ls): a+=c[j]; pt.append(pt[-1]+(dd*np.cos(a)-A([0,1,0])*np.sin(a))*l)
        o=su(o,chain(q,pt,[r*1.02,r*.98,r*.90,r*.74],.006),.008)
    a,b=thumb; t0=A([.030*L,-.006*L,.028*L]); t1=t0+A([np.sin(a),-.35*b,np.cos(a)])*.034*L; t2=t1+u_([np.sin(a*.72),-.9*b,np.cos(a*.72)])*.028*L; return su(o,chain(q,[t0,t1,t2],[r*1.35,r*1.12,r*.82],.008),.014)
def fist(p,c,ax,palm,side,r=.0145,L=1.,hr=.014,wr=None):
    d=grip(p,c,ax,palm,r,L,side,hr); return d if wr is None else su(d,cone(p,wr,wr+(A(c)-wr)*.45,r*2.1,r*2.2),.016)
# ---------- costume
def limbs(p,a,b,c,r,k=.02): return su(cone(p,a,b,r[0],r[1]),cone(p,b,c,r[1]*1.02,r[2]),k)
def creases(p,at,ax,n=3,gap=.022,h=.006,w=.010,seed=0):
    """soft cloth rolls around a joint"""
    t=(p-A(at,float))@u_(ax); s=0
    for i in range(n): s=s+np.exp(-(((t-(i-(n-1)/2)*gap+.006*np.sin(p[:,0]*60+i*2.1+seed))/w)**2))
    return h*s
def tb(a,b,pad): return np.min([a,b],0)-pad if np.ndim(a) else None
def bbox(pad,*pts): P=A([np.asarray(x,float) for x in pts]); return P.min(0)-pad,P.max(0)+pad
def shellband(f,o,t,pl):      # strap lying on surface f: offset o, half-thickness t, pl(p)=signed half-width test (<0 inside)
    return lambda p: np.maximum(np.abs(f(p)-o)-t,pl(p))
def buckle(c,R,w=.026,h=.022,t=.005): return lambda p: (lambda q: np.minimum(np.maximum(np.abs(box(q,(0,0,0),(w,.02,h),.006))-t*.9,np.abs(q[:,1])-t*1.1),box(q,(w*.35,0,0),(w*.62,t*.7,t*.55),.002)))((p-A(c,float))@R)
def pouch(c,R,s=(.040,.026,.046)): return lambda p: (lambda q: su(box(q,(0,0,0),s,.016),box(q,(0,-.006,s[2]*.55),(s[0]*1.06,s[1]*1.05,s[2]*.42),.012),.003))((p-A(c,float))@R)
def boot(an,kn,yaw,s=1.,cuff=.55,rc=.066,ra=.050,toe=.155,flop=0.):
    """returns (upper, sole, frame) for a chunky boot"""
    an=A(an,float); a0=A([an[0],an[1],0]); Rf=rz(yaw); cu=an+(A(kn)-an)*cuff; ax=u_(A(kn)-an)
    def up(p): g=(p-a0)@Rf; d=su(chain(g,[(0,.030*s,.055*s),(0,-.050*s,.056*s),(0,-toe*s*.86,.046*s)],[.048*s,.049*s,.046*s],.03),cone(p,an,cu,ra*s,rc),.04); d=np.maximum(d,(p-cu)@ax); d=np.maximum(d,-(g[:,2]-.018*s)); return d+creases(p,an+ax*.02,ax,3,.020,-.0035,.006)*1.
    def so(p): g=(p-a0)@Rf; x=g[:,0]; y=g[:,1]; d2=np.maximum(np.sqrt((x/(.052*s))**2+(np.clip(np.abs(y+.062*s)-.075*s,0,None)/(.052*s))**2)-1,0)*0+(np.sqrt(x**2+np.clip(np.abs(y+.058*s)-(.045+toe*.20)*s,0,None)**2)-.050*s); arch=.006*s*np.exp(-((y+.02*s)/(.025*s))**2); return np.maximum(np.maximum(d2,g[:,2]-.024*s),-(g[:,2]-arch))
    return up,so,(a0,Rf,cu,ax)
def blade_(gc,gx,face,out,th=.0055,hl=.0):
    """flat blade from an outline in (x,z) grip space"""
    R=aim(gc,A(gc)+u_(gx),face); return (lambda p: (lambda k: (lambda d2: np.maximum(d2,np.abs(k[:,1])-np.minimum(th,.0012+.28*np.clip(-d2,0,.03))))(poly2(k[:,0],k[:,2],out)))((p-A(gc))@R)*.8),R
def fur(f,amp=.014,fr=60,ax=(1,1,.3),seed=0): return lambda p: f(p)+amp*.55-amp*fbm(p*A(ax),fr,3,seed)
