"""First-person hands, one per hero: a real fist closed round a handle, with that hero's skin, glove and sleeve. The grip is the
kit's: handle through the origin along AX, thumb end up, pieces face -Y (toward you). The same fist, mirrored, is the left hand.
python3 hands.py <hero> <res>"""
from held import *
E3=u_(AX); E1=u_(A([.95,-.1,0])-E3*(A([.95,-.1,0])@E3)); E2=np.cross(E3,E1); FR=np.stack([E1,E2,E3],1)      # toward the knuckles, round the far side, up the handle
def pol(a,r,z): return A([r*np.cos(a),r*np.sin(a),z])
class Fist:
    """bones in the handle's own frame. thick = finger thickness, size = hand size (the grip hole stays put), age 0..1 brings up veins and folds"""
    def __init__(s,skin,skin2,blush='a4503c',nail='d8a890',thick=1.,size=1.,age=.2,veins=0.,glove=None,hair=None,z0=.020,dirt=.15,ink=None):
        s.__dict__.update(skin=skin,skin2=skin2,blush=blush,nail=nail,age=age,veins=veins,glove=glove,dirt=dirt,ink=ink); k=size; s.k=k
        s.F=[]; q=[1.,1.05,1.,.86]; gap=.0192*k
        for i in range(4):
            z=z0-gap*i; w=q[i]*thick; o=(k-1)*.030; b=[pol(-.60-.03*i,.0365+o,z+.0015*(1.5-i)),pol(.92,.0290*(1+(w-1)*.35)+o*.5,z),pol(2.45,.0250+(w-1)*.008+o*.25,z-.0010),pol(3.92-.06*i,.0232+(w-1)*.008+o*.2,z-.0025)]; s.F.append((b,[.0112*w,.0106*w,.0096*w,.0085*w]))
        s.W=(A([.044,-.080,-.062]))@FR; s.T=[A([.026,-.062,-.034]),A([.0075,-.0415,.014+z0-.020]),A([-.0215,-.0385,.0180+z0-.020]),A([-.0400,-.0170,.0085+z0-.020])]; s.tr=[.0185*thick,.0145*thick,.0124*thick,.0104*thick]
    def q(s,p): return p@FR
    def fingers(s,q):
        """distance, which finger, how far along (0 knuckle .. 3 tip)"""
        D=np.full((4,len(q)),9.); L=np.zeros((4,len(q)))
        for i,(b,r) in enumerate(s.F):
            d=np.full(len(q),9.); l=np.zeros(len(q)); e=None
            for j in range(3):
                a,c=b[j],b[j+1]; v=c-a; t=np.clip(((q-a)@v)/(v@v),0,1); rr=r[j]+(r[j+1]-r[j])*t; rr=rr*(1-.035*np.sin(np.pi*t)*(1.2 if j<2 else .3))      # a finger narrows between its joints
                x=ln(q-a-t[:,None]*v)-rr; m=x<d; l[m]=j+t[m]; d=np.minimum(d,x); e=x if e is None else su(e,x,.0045)
            D[i]=e; L[i]=l
        return D,L
    def thumb(s,q):
        e=None; d=np.full(len(q),9.); l=np.zeros(len(q))
        for j in range(3):
            a,c=s.T[j],s.T[j+1]; v=c-a; t=np.clip(((q-a)@v)/(v@v),0,1); x=ln(q-a-t[:,None]*v)-(s.tr[j]+(s.tr[j+1]-s.tr[j])*t)*(1-.02*np.sin(np.pi*t)*(j>0)); m=x<d; l[m]=j+t[m]; d=np.minimum(d,x); e=x if e is None else su(e,x,.007)
        return e,l
    def parts_(s,q):
        D,L=s.fingers(q); K=[f[0][0] for f in s.F]; k=s.k; mid=(K[1]+K[2])/2; u=u_(s.W-mid); v=u_((K[0]-K[3])-u*((K[0]-K[3])@u)); n=np.cross(u,v); n=n*np.sign(n[0]); o=mid; h=q-o; tu=h@u; ln_=np.linalg.norm(s.W-mid); f=np.clip(tu/ln_,0,1)
        hw=(.0335*(1-f)+.0215*f)*k; ht=(.0125*(1-f)+.0165*f)*k; x=np.abs(h@v)-hw; y=np.abs(h@n+.0055*(1-f)+.002)-ht; zc=np.maximum(-tu-.002,tu-ln_-.02); rd=.0115*k
        x=x+rd; y=y+rd; z=zc+rd*.6; bk=np.sqrt(np.maximum(x,0)**2+np.maximum(y,0)**2+np.maximum(z,0)**2)+np.minimum(np.maximum(x,np.maximum(y,z)),0)-rd
        bk=su(bk,ell(q,mid+u*.040-n*.0125+v*(-.012),(.019*k,.030*k,.020*k)),.016)                              # heel of the hand
        for i in range(4): bk=su(bk,cone(q,K[i]+n*.0002,s.W+v*(.013-.0085*i)+n*.006,.0098*k,.0085*k),.0085)      # the long bones under the back
        bk=su(bk,cone(q,s.W-u*.02,s.W+u*.10,.0265*k,.0275*k),.022)                                               # wrist
        return D,L,bk,f,(o,u,v,n)
    def sd(s,p):
        q=s.q(p); D,L,bk,f,_=s.parts_(q); e=None
        for i in range(4): e=D[i] if e is None else su(e,D[i],.0016+.0055*np.clip(.75-np.minimum(L[i],L[i-1]),0,1))      # skin webs at the base, clean gaps further out
        th,tl=s.thumb(q); th=su(th,ell(q,(s.T[0]*.45+s.T[1]*.55)+A([.006,.004,-.006]),(.017,.017,.027)),.014); d=su(e,bk,.0085); d=su(d,th,.0060*np.clip(1.6-tl,.12,1))
        for i,(b,r) in enumerate(s.F): N=s.nailf(i); d=np.minimum(d,ell((q-N[0])@N[1],(0,0,0),N[2]))
        N=s.nailf(4); d=np.minimum(d,ell((q-N[0])@N[1],(0,0,0),N[2]))
        if s.age: d=d+s.fold(q,D,L,th,tl)*.00042*(.6+s.age)
        if s.veins: d=d-s.vein(q)*.0011*s.veins*np.clip(1-ln(q-s.W*.5)/.09,0,1)
        if s.glove: g=s.gl(q,D,L,bk,th,tl); d=d-.0017*sst(-.0012,.0010,g)-.0011*np.exp(-((g-.0022)/.0011)**2)
        return d
    def nailf(s,i):
        if i<4: b,r=s.F[i]; tip,prev=b[3],b[2]; out=u_(A([tip[0],tip[1],0])*1.+A([0,0,0])); R=r[3]
        else: tip,prev=s.T[3],s.T[2]; out=u_(A([-.80,-.75,.25])); R=s.tr[3]
        t=u_(tip-prev); out=u_(out-t*(out@t)); return tip+out*(R*.83)+t*(R*.10),np.stack([t,np.cross(out,t),out],1),(R*.80,R*.66,R*.30)
    def along(s,q,i,j):
        """metres past joint j, measured along the finger's own bend, so nothing steps where one bone hands over to the next. i = finger per point, or 'thumb'"""
        o=np.full(len(q),9.)
        for k,b in ([(0,s.T)] if isinstance(i,str) else [(k,f[0]) for k,f in enumerate(s.F)]): m=np.ones(len(q),bool) if isinstance(i,str) else i==k; t=u_(u_(b[j]-b[j-1])+u_(b[j+1]-b[j])); o[m]=(q[m]-b[j])@t
        return o
    def fold(s,q,D,L,th,tl):
        o=np.zeros(len(q)); i=D.argmin(0); rad=ln(q[:,:2])
        for j in(1,2):
            a=s.along(q,i,j)
            for dl,w in((-.0024,.55),(0,1.),(.0024,.55)): o=np.maximum(o,w*np.exp(-((a-dl)/.0007)**2)*(rad>.0235)*(D.min(0)<.004)*(D.min(0)<=th))
        a=s.along(q,'thumb',2)
        for dl,w in((-.0026,.5),(0,.9),(.0026,.5)): o=np.maximum(o,w*np.exp(-((a-dl)/.0008)**2)*(th<.004)*(th<D.min(0))*(q@A([-.75,-.65,0])>.012))
        return o
    def vein(s,q): w=q[:,2]*62+2.2*np.sin(q[:,1]*48+q[:,2]*20)+.8*np.sin(q[:,1]*120); return np.exp(-(np.sin(w)/.22)**2)*(q[:,0]>.028)
    def gl(s,q,D,L,bk,th,tl):
        """>0 where the fingerless glove covers, in metres from its edge"""
        i=D.argmin(0); l=L[i,np.arange(len(q))]; f=(.46-l)*.043; t=(1.42-tl)*.034; fd=D.min(0); return np.where((th<fd)&(th<bk+.003),t,np.where(fd<bk-.0005,f,np.maximum(f,.02*(q[:,1]<.0)-.0*fd)))
    def col(s,c):
        q=s.q(c.P); D,L,bk,f,_=s.parts_(q); th,tl=s.thumb(q); i=D.argmin(0); l=L[i,np.arange(len(q))]; B,Sh,R_=H(s.skin),H(s.skin2),H(s.blush); n=c.n; col=np.tile(B,(n,1)); tn=fbm(c.P,34,4,3); mot=fbm(c.P,120,3,9); fd=D.min(0); isf=(fd<bk+.002)|(th<bk+.002)
        col=mix(col,Sh,np.clip(.18+.7*(tn-.5)+.35*(mot-.5),0,.7)); kn=np.maximum(np.exp(-(s.along(q,i,1)/.0070)**2),np.maximum(np.exp(-(s.along(q,i,2)/.0050)**2)*.8,np.exp(-(l/.20)**2)*.8))*(fd<.005)*(fd<=th); kn=np.maximum(kn,np.exp(-(s.along(q,'thumb',2)/.0080)**2)*(th<.005)*(th<fd)*.8); col=mix(col,R_,np.clip(kn*.26+.30*sst(2.55,3.0,np.where(th<fd,tl,l))*isf,0,.6)*(.5+mot))
        col=mix(col,Sh*.66,np.clip(s.fold(q,D,L,th,tl)*(.35+.45*s.age),0,.8)); col=mix(col,mix(B,H('5a7080'),.45),s.vein(q)*s.veins*.45); col=col*(.93+.14*fbm(c.P,420,2,5))[:,None]
        if s.dirt: col=mix(col,H('3a2c24'),np.clip(sst(.50,.74,fbm(c.P,52,4,17))*s.dirt+.35*s.dirt*(1-c.ao),0,1))
        if s.ink: x=np.abs(q[:,1]+.055+.004*np.sin(q[:,2]*130)); col=mix(col,H(s.ink),sst(.0036,.0020,np.abs(x-.006))*(q[:,0]>.030)*.7)
        r=np.full(n,.80)
        for j in range(5):
            o,R,sz=s.nailf(j); e=ell((q-o)@R,(0,0,0),sz); k=(q-o)@R; m=sst(.0005,-.0002,e); nc=mix(np.tile(H(s.nail)*.92,(n,1)),H('d8c4aa'),sst(.62,.86,k[:,0]/sz[0])); nc=mix(nc,H('dcb8a0'),np.exp(-((k[:,0]/sz[0]+.62)/.18)**2)*.5); col=mix(col,Sh*.55,sst(.0016,.0003,np.abs(e-.0004))*.8*(k[:,2]>-sz[2])); col=mix(col,nc,m); r=np.where(m>.5,.52,r)
        if s.glove:
            g=s.gl(q,D,L,bk,th,tl); G,G2=H(s.glove[0]),H(s.glove[1]); w=fbm(c.P,40,3,31); lc=mix(mix(G2,G,.45),G,sst(.25,.70,w)); lc=lc*(.88+.24*fbm(c.P,300,3,8))[:,None]; st=(np.abs(g-.0052)<.0007)*(np.sin(q[:,2]*1900+q[:,1]*1500)>-.1); lc=mix(lc,H(s.glove[2]),st*.75); lc=mix(lc,G*1.35+.02,np.exp(-((g-.0020)/.0013)**2)*.6)
            m=sst(-.0008,.0006,g); col=mix(col,Sh*.5,np.exp(-((g+.0012)/.0012)**2)*.6); col=mix(col,lc,m); r=r*(1-m)+.90*m
        return paint('ffffff',extra=lambda c_,_: dict(c=col,r=r),r=.8,ao=.80,edge=.22,nz_=.04)(c)
    def part(s,tris=3600): return Part('fist',s.sd,A([-.10,-.17,-.16]),A([.14,.09,.08]),.0016,s.col,tris,dens=1.9)
# ---------------------------------------------------------------- arms
WA,WB=A([.040,-.080,-.060]),A([.120,-.340,-.250]); WX=u_(WB-WA)
def cuffed(cuff,slv,lace=False,wide=1.,wr=((.5,4,.006,.18),),z=(.105,.080)):
    P=[]
    if lace: P.append(ruffP('lace',WA+WX*.062,aim((0,0,0),-WX),.034,.074,11,.012,cloth(*BONE,seed=4),droop=.0,k=5,nt=2))
    if cuff: P.append(ringP('cuf',WA+WX*(z[0]+.012),-WX,.053*wide,z[1],.009,cuff,flare=.018*wide,seg=24))
    if slv: P.append(armP('slv',[WA+WX*.045,WA+WX*.13,WA+WX*.26,WA+WX*.46],[.036,.052*wide,.062*wide,.072*wide],slv,wr=wr,seg=20,nt=14,up=(0,-1,0)))
    return P
trimc=lambda t: lambda c,col: mix(col,H(t),(np.abs(np.abs(c.S[:,1]-.5)-.40)<.035)*.9)
def f_knight(): return [Fist('c88f6e','8a5242',thick=.98,size=.98,age=.45,veins=.25,glove=('5a3b2a','33211a','a8845c')).part()]+cuffed(metal('7a7e86','44464e',.46,.6,.6,2),cloth(*WINE,seed=3,extra=lambda c,col: mix(col,col*.5,sst(.40,.5,np.abs((c.S[:,1]*9)%1-.5)))),wide=1.0)
def f_mage(): return [Fist('875640','4a2a22',blush='7a3c2c',nail='c09078',thick=.90,size=.95,age=1.,veins=.9,dirt=.15).part()]+cuffed(cloth(*PLUM,seed=6,extra=lambda c,col: mix(col,H('8a8a48'),(np.abs(np.abs(c.S[:,1]-.5)-.36)<.05)*.8)),cloth('4a3a52','2a2030',seed=4),wide=1.32,z=(.120,.085))
def f_rogue(): return [Fist('b98458','74452f',thick=.92,size=.98,age=.25,veins=.3,glove=('3a2c30','20181c','8a7a6a'),dirt=.25).part()]+cuffed(leath('4a3438',seed=3),cloth('4a2a40','2a1628',seed=5),wide=.92)
def f_bard(): return [Fist('c08a66','7c4636',thick=.97,size=1.,age=.5,veins=.3,glove=('4a3128','2a1c18','b08a5c')).part()]+cuffed(cloth(*WINE,seed=2,extra=trimc('a07c44')),cloth(*PLUM,seed=3),lace=True)
def f_barbarian():
    fa=paint('bd8560','7a4430',.80,ao=.9,extra=lambda c,col: mix(col*(.9+.2*fbm(c.P,60,3,4))[:,None],H('3e5a5a'),sst(.012,.004,np.abs(np.abs((c.S[:,1]-.80)*.40+.010*np.sin(c.S[:,0]*6.283*4))-.016))*.75))
    return [Fist('bd8560','7a4430',thick=1.14,size=1.10,age=.6,veins=.8,dirt=.22).part(),tubeP('farm',[WA+WX*.02,WA+WX*.12,WA+WX*.25,WA+WX*.46],[.028,.035,.050,.058],fa,18,5)]+[ringP('cuf',WA+WX*.150,-WX,.047,.110,.009,leath('4e3626',seed=3),flare=.012,seg=22)]+[ringP('st%d'%i,WA+WX*(.118+.062*i),-WX,.0525+.004*i,.013,.004,leath('2e2018',seed=5+i),seg=18) for i in range(2)]
def ragcuff(c1='a89a80',c2='6a5e4c',seed=1): return cloth(c1,c2,seed=seed,extra=lambda c,col: mix(col,col*.5,sst(.34,.5,np.abs((c.S[:,1]*5+c.S[:,0])%1-.5))))
def goldtrim(t='c0924e'): return lambda c,col: mix(col,H(t),((np.abs(np.abs(c.S[:,1]-.5)-.40)<.045)|(np.abs(np.abs((c.S[:,0]*6)%1-.5)/.34+np.abs(c.S[:,1]-.5)/.26-.8)<.18))*.92)
def polish(seed):
    g=metal('a4acb4','5a5e6c',.32,.6,.6,seed); b=metal('b98a4a','6a4a28',.40,.6,.5,seed)
    def f(c): o,q=g(c),b(c); k=sst(.40,.42,np.abs(c.S[:,1]-.5)); return dict(c=mix(o['c'],q['c'],k),r=o['r']*(1-k)+q['r']*k,m=o['m'],e=0.)
    return f
def wrapped(slv,wide=1.,col=('a89a80','6a5e4c')): return [armP('wr',[WA+WX*.040,WA+WX*.12,WA+WX*.20],[.036,.043,.050],ragcuff(*col),seg=18,nt=12,up=(0,-1,0))]+cuffed(None,slv,wide=wide)
quil=lambda c,col: mix(col,col*.5,sst(.40,.5,np.abs((c.S[:,1]*9)%1-.5)))
def bare_(rags,ink):         # the barbarian's forearm, wrapped or in a bracer
    base=f_barbarian(); fa=paint('bd8560','7a4430',.80,ao=.9,extra=lambda c,col: mix(col*(.9+.2*fbm(c.P,60,3,4))[:,None],H('3e5a5a' if rags else '2e6460'),sst(.012,.004,np.abs(np.abs((c.S[:,1]-.80)*.40+.010*np.sin(c.S[:,0]*6.283*4))-.016))*ink)); P=[base[0],tubeP('farm',[WA+WX*.02,WA+WX*.12,WA+WX*.25,WA+WX*.46],[.028,.035,.050,.058],fa,18,5)]
    if rags: return P+[armP('wr',[WA+WX*.060,WA+WX*.14,WA+WX*.22],[.038,.043,.051],ragcuff(),seg=18,nt=12,up=(0,-1,0))]
    return P+[ringP('cuf',WA+WX*.150,-WX,.047,.120,.009,polish(3),flare=.012,seg=22)]+[ringP('st%d'%i,WA+WX*(.100+.050*i),-WX,.0545+.003*i,.012,.005,metal('b98a4a','6a4a28',.40,.6,.5,i),seg=18) for i in range(3)]
DULL=('75646c','44383e')
L1=dict(knight1=lambda: [Fist('c88f6e','8a5242',thick=.98,size=.98,age=.45,veins=.25,dirt=.3).part()]+wrapped(cloth('7d5650','4a302e',seed=3,extra=quil)),
    mage1=lambda: [Fist('875640','4a2a22',blush='7a3c2c',nail='c09078',thick=.90,size=.95,age=1.,veins=.9,dirt=.3).part()]+wrapped(cloth(*DULL,seed=4),wide=1.15),
    rogue1=lambda: [Fist('b98458','74452f',thick=.92,size=.98,age=.25,veins=.3,dirt=.4).part()]+wrapped(cloth('9c8e74','5e5442',seed=5),wide=.92),
    barbarian1=lambda: bare_(True,.45),
    bard1=lambda: [Fist('c08a66','7c4636',thick=.97,size=1.,age=.5,veins=.3,dirt=.3).part()]+wrapped(cloth('5a4a4c','322628',seed=3)))
L3=dict(knight3=lambda: [Fist('c88f6e','8a5242',thick=.98,size=.98,age=.5,veins=.3,glove=('4a1e28','2a1016','c0924e')).part()]+cuffed(polish(2),cloth('5e3050','2c162c',seed=3,extra=quil),wide=1.05,z=(.108,.095)),
    mage3=lambda: [Fist('875640','4a2a22',blush='7a3c2c',nail='c09078',thick=.90,size=.95,age=1.,veins=.9,dirt=.05).part(),ringP('br',WA+WX*.050,-WX,.036,.026,.005,metal('b98a4a','6a4a28',.40,.6,.5,6),seg=20)]+cuffed(cloth('54304c','281628',seed=6,extra=lambda c,col: mix(col,H('c0924e'),((np.abs(c.S[:,1]-.90)<.05)|(np.abs(c.S[:,1]-.70-.06*np.sin(c.S[:,0]*6.283*7))<.035)|(np.abs(c.S[:,1]-.52-.06*np.sin(c.S[:,0]*6.283*7))<.018))*.95)),cloth('54304c','281628',seed=4),wide=1.36,z=(.120,.095)),
    rogue3=lambda: [Fist('b98458','74452f',thick=.92,size=.98,age=.25,veins=.3,glove=('2a1820','140a10','c0924e')).part()]+cuffed(cloth('8e2638','4a1424',seed=3,extra=goldtrim()),cloth('4a2342','200e20',seed=5),lace=True),
    barbarian3=lambda: bare_(False,.85),
    bard3=lambda: [Fist('c08a66','7c4636',thick=.97,size=1.,age=.5,veins=.3,glove=('4a1e28','2a1016','c0924e')).part()]+cuffed(cloth('7a2036','3a0e1e',seed=2,extra=goldtrim()),cloth('4e2a4a','221022',seed=3,extra=lambda c,col: mix(col,H('c0924e'),(np.abs(np.abs(((c.S[:,1]*5)%1)-.5)-np.abs(((c.S[:,0]*4)%1)-.5))<.06)*.75)),lace=True,wide=1.05))
FISTS=dict(knight=f_knight,mage=f_mage,rogue=f_rogue,barbarian=f_barbarian,bard=f_bard,**L1,**L3)
if __name__=='__main__': w=sys.argv[1]; bake2('h_'+w,FISTS[w](),int(sys.argv[2]),ao=.08,rays=int(os.environ.get('RAYS',64)))
