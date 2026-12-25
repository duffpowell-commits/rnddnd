"""How a hero looks along the way: worn (1), seasoned (2, plain name in the game: body_knight) and grand (3). Same body, same face.
python3 looks.py knight1|knight2|knight3 <res>, then skin.py knight1|knight|knight3. Knight and mage here, the other three in looks2.py."""
from party import *
import party, people
_Head=people.Head
def aged(more):      # the same face, a little more weathered
    def H_(*a,**k):
        if more>0: k['scars']=list(k.get('scars',[]))+[([(.60,.16),(.66,-.02),(.64,-.16)],[.001,.005,.001],.8)]; k['nlf']=k.get('nlf',.4)+.10; k['creases']=[(p,w,d*1.35) for p,w,d in k.get('creases',[])]
        if more<0: k['scars']=list(k.get('scars',[]))[:1]; k['nlf']=.25; k['creases']=[(p,w,d*.5) for p,w,d in k.get('creases',[])]
        return _Head(*a,**k)
    return H_
def quilt(k=24,axis=None): return lambda c,col: mix(col,col*.55,sst(.40,.5,np.abs(((c.P[:,0]+c.P[:,2])*k)%1-.5)))
def patch(c,col,x0,z0,w,h,new,front=1,seed=0,tilt=.12):
    """a square of other cloth, sewn on with big stitches"""
    x,z=c.P[:,0]-x0,c.P[:,2]-z0; x,z=x+tilt*z,z-tilt*x; on=(c.N[:,1]*front<-.10); d=np.maximum(np.abs(x)-w,np.abs(z)-h); wv=.86+.22*fbm(c.P,60,3,5+int(x0*100)%7)
    col=mix(col,H(new)*wv[:,None],sst(.0015,-.0005,d)*on); st=(np.abs(d+.0055)<.0016)&(np.sin((x+z)*420)>-.1); return mix(col,H('d9cdb8'),st*on*.85)
def grime(c,col,z0=.55,amt=.6): return mix(col,H('4a4232'),sst(.45,.70,fbm(c.P,9,4,21))*sst(z0+.5,z0-.35,c.P[:,2])*amt)
def limbs(J): 
    for k,sd_ in(('R',5),('L',8)): yield k,sd_,J['sh'+k],J['el'+k],J['wr'+k],(-1 if k=='R' else 1),u_(J['el'+k]-J['sh'+k]),('_r' if k=='R' else '_l')

_trig=party.trig_
def trig_(n):       # every head a little lower and further forward, so it sits on the shoulders and not on a post
    J=_trig(n); J['head']=J['head']+A([0,-.003,-.011]); return J
def neck2(F,r,col,man=0.,trap=True,cut=-.050):
    """a neck with a back to it: wide where it meets the shoulders, two cords down to the collarbone, a hollow between"""
    n,hd=F.n,F.J['head']; hc=hd+A([0,-.036,.125]); q=r/.050
    def f(p):
        m=(p-A([n[0],0,0]))*A([1,1,1]); m=np.stack([np.abs(m[:,0]),m[:,1],m[:,2]],1); z=lambda v: A([v[0],v[1],v[2]],float)
        d=cone(m,z(n+A([0,.004,-.050])),z(hd+A([0,-.010,.070])),.0585*q,.0530*q); d=su(d,cone(m,z(hd+A([0,-.024,.046])),z(hc+A([0,-.066,-.084])),.044*q,.024*q),.028)
        if trap: d=su(d,cone(m,z(hd+A([.018,.024,.020])),z(n+A([.105,.014,-.040])),.022*q,.020),.030)
        d=su(d,cone(m,z(hc+A([.074,.026,-.040])),z(n+A([.016,-.056*q,-.006])),.0125*q,.0095),.014)
        d=ss(d,ell(m,n+A([0,-.070*q,.004]),(.012,.014,.012)),.012)
        if man: d=su(d,ell(m,hd+A([0,-.050*q,.012]),(.010,.012,.014)),.014)
        return np.maximum(d,n[2]+cut-p[:,2])
    F.add('neck',f,n-A([.16,.20,.06]),hd+A([.13,.13,.11]),.0032,col,1100)
party.trig_=trig_; party.neck=neck2; neck=neck2
def reneck(P,J,r,col,man=0.,**k):       # today's outfits cut the neck off at the collar: put a whole one in
    F=Fig(J); neck2(F,r,col,man,**k); return [p for p in P if p.name!='neck']+F.P
def knight2():
    people.Head=_Head; P=party.knight(); return reneck(P,trig_('knight'),.050,Sk('c88f6e','8a5242').p,trap=False,cut=-.004)
def knight1():
    """before anyone had heard of her: a guard's quilted coat with the colour washed out, one shoulder plate, a rope for a belt"""
    people.Head=aged(-1); J=trig_('knight'); F=Fig(J); n,pl=F.n,F.pl; P=[]; S1,S2='c88f6e','8a5242'; sk=Sk(S1,S2); hc=J['head']+A([0,-.036,.125])
    f,Q=people.knight_head(hc); P+=Q
    OLD=('7d5650','4a302e'); T1,T2='6c6a4e','9a8a6a'
    bod=F.torso((.136,.104),(.114,.096),(.120,.102),sl=.050,zc=.70); neck(F,.050,sk.p); P+=F.P; F.P=[]
    def coat(c,col):
        col=quilt()(c,col); col=mix(col,H('9a7a70'),sst(.52,.75,fbm(c.P,7,4,3))*.45); col=patch(c,col,.052,pl[2]+.265,.036,.040,T1); col=patch(c,col,-.066,pl[2]+.150,.028,.034,T2,tilt=-.2)
        x,z=c.P[:,0],c.P[:,2]-pl[2]; lace=(np.abs(np.abs(((z-.20)/.036)%1-.5)-np.abs(x)/.044)<.10)*(np.abs(x)<.020)*(z>.23)*(z<.43)*(c.N[:,1]<0); col=mix(col,H('2a1c1a'),(np.abs(x)<.004)*(z>.10)*(c.N[:,1]<0)*.9); return grime(c,mix(col,H('c8b89a'),lace*.9),.9,.5)
    F.add('vest',lambda p: np.maximum(bod(p)-.018,np.maximum((p-n)[:,2]-.026,-(p-pl)[:,2]+.02)),pl-A([.22,.20,.0]),n+A([.22,.18,.06]),.0046,cloth(*OLD,seed=12,extra=coat),1500,lambda p: -.0030*sst(.38,.5,np.abs(((p[:,0]+p[:,2])*24)%1-.5))); P+=F.P; F.P=[]
    def tails(c,col): col=mix(col,col*.6,sst(.40,.5,np.abs((c.S[:,0]*16)%1-.5))); col=patch(c,col,-.085,pl[2]-.13,.036,.044,T1,tilt=.25); col=patch(c,col,.110,pl[2]-.20,.030,.036,T2,tilt=-.15); return wetcol(.46,.9)(c,grime(c,col,.6,.8))
    P.append(skirtP('tails',pl+A([0,0,.070]),-np.pi*.985,np.pi*.985,[(0,.134),(.12,.152),(.5,.180),(1,.204)],.31,cloth(*OLD,seed=3,extra=tails),n=9,amp=.016,seed=4,ns=64,nt=8,sharp=.7,hem=lambda a: .16*np.abs(np.sin(a*4.3))*np.abs(np.sin(a*1.7+1))+.05*np.sin(a*23)))
    rope=paint('a88c62','6a5438',.95,extra=lambda c,col: col*(.62+.55*(.5+.5*np.sin(c.S[:,1]*330+c.S[:,0]*6.28)))[:,None])
    P.append(tubeP('ropeb',[pl+A([np.sin(a)*.150,-np.cos(a)*.132,.070+.005*np.sin(a*2)]) for a in np.linspace(0,2*np.pi,15)],[.0115]*15,rope,7,2)); kx=pl+A([.030,-.142,.066]); P.append(ell_2('b:pelvis#kn',kx,(.017,.015,.016),rope))
    for i,(dx,L) in enumerate(((-.012,.15),(.018,.11))): P.append(tubeP('b:pelvis#re%d'%i,[kx,kx+A([dx*.6,-.012,-L*.4]),kx+A([dx*1.6,-.004,-L])],[.0085,.0085,.0110],rope,6,3))
    P.append(armP('scarfin',[n+A([np.sin(a)*.066,-np.cos(a)*.066-.004,.040-.010*np.cos(a)]) for a in np.linspace(0,2*np.pi,11)],[.021]*11,cloth('6a4a44','3a2826',seed=8,extra=lambda c,col: grime(c,col,1.4,.5)),wr=((.5,9,.005,.09),),seg=8,nt=24,seed=2))
    sd=nz(A([[-.62,0,.78]]))[0]; F.add('strap',lambda p: (lambda k: np.maximum(np.abs(bod(p)-.026)-.0045,np.maximum(np.abs(k[:,0]*sd[2]+(k[:,2]-.300)*sd[0])-.014,(p-n)[:,2]-.020)))(p-pl),pl-A([.22,.20,.02]),n+A([.20,.18,.05]),.0040,leath('5a3e2a',seed=5),620); P+=F.P; F.P=[]
    legs(P,J,lambda s: cloth('5a5048','332c28',seed=s,ao=.9,extra=lambda c,col,s=s: grime(c,patch(c,col,J['hip'+'RL'[s-1]][0]*1.06,J['knR'][2]+(.02 if s==1 else .10),.034,.040,T2 if s==1 else T1),.5,.7)))
    boots(F,P,leath('54402f',seed=11,grad=(.0,.34,'3a4030')),None,cuff=.50,size=1.0,strap=(),bk=None)
    for k in 'RL':       # rags wound round the shins
        kn,an=J['kn'+k],J['an'+k]; P.append(armP('shin'+k,[kn+(an-kn)*t for t in(.34,.55,.76)],[.063,.062,.060],cloth('9a8c72','5e5444',seed=4,extra=lambda c,col: grime(c,mix(col,col*.5,sst(.34,.5,np.abs((c.S[:,1]*6+c.S[:,0]*1.)%1-.5))),.5,.9)),seg=14,nt=12,up=(0,-1,0)))
    for k,sd_,sh,el,wr,m,u,t in limbs(J):
        P.append(armP('slv'+k,[sh-A([m*.03,0,0]),sh+u*.03,sh+u*.12,el,el+(wr-el)*.55],[.053,.061,.058,.052,.047],cloth(*OLD,seed=sd_,extra=lambda c,col,m=m: grime(c,patch(c,mix(col,col*.55,sst(.40,.5,np.abs((c.S[:,1]*11)%1-.5))),m*.36,J['shR'][2]-.004,.030,.030,T1 if m<0 else T2),1.3,.4)),wr=((.55,4,.006,.09),),seg=16,nt=20,seed=sd_,up=(0,-1,0)))
        P.append(armP('wrp'+k,[el+(wr-el)*.46,el+(wr-el)*.72,el+(wr-el)*.98],[.048,.045,.036],cloth('a89a80','6a5e4c',seed=sd_,extra=lambda c,col: mix(mix(col,col*.5,sst(.34,.5,np.abs((c.S[:,1]*6+c.S[:,0])%1-.5))),H('7a4a3c'),sst(.60,.75,fbm(c.P,30,3,6))*.35)),seg=14,nt=12,seed=sd_,up=(0,-1,0)))
        if m>0:
            for i in range(2): P.append(dome('b:%s%s#pd%d'%('clavicle' if i==0 else 'upperarm',t,i),sh+A([m*(-.012+.034*i),0,.020-.018*i]),(m*(.55+.32*i),-.04,1-.30*i),.088-.008*i,.054,STEEL(10+i+sd_,1.0),14,.007,4,.95))
    a,b=pl+A([.175,-.02,.055]),pl+A([.235,.16,-.52]); P.append(tubeP('b:pelvis#scb',[a,(a+b)/2,b],[.028,.025,.016],leath('4a3828',seed=4),8,4,.42,up=(0,1,0)))
    hands(F,sk,None,P,.052); return P

def BR(s=0): return metal('b98a4a','6a4a28',.40,.6,.5,s)
def POL(seed=0,rim=.86,rust=.0):       # polished plate with a brass lip
    g=metal('a4acb4','5a5e6c',.32,.6,.6,seed); br=metal('b98a4a','6a4a28',.40,.6,.5,seed)
    def f(c): o,b=g(c),br(c); k=sst(rim-.01,rim+.01,c.S[:,1]); w=sst(.30,.0,c.N[:,2]*.5+.5)*.25; return dict(c=mix(o['c']*(1-w)[:,None],b['c'],k),r=o['r']*(1-k)+b['r']*k,m=o['m'],e=0.)
    return f
def hemmed(k,w=.060):       # a brass band, and a row of reeds standing on it
    def f(c,col):
        s_,t=c.S[:,0],c.S[:,1]; u=((s_*k)%1-.5); v=(1-w)-t; b=np.maximum(sst(.004,.001,np.abs(t-(1-w))-.005),sst(.004,.001,np.abs(t-(1-w*.35))-.004)); st=(np.abs(u)<.040)*(v>0)*(v<.16); hd=((u/.10)**2+((v-.18)/.055)**2<1); lf=(np.abs(np.abs(u)-.02-1.5*np.clip(v,0,.13))<.050)*(v>.01)*(v<.13)
        return mix(col,H('c0924e'),np.clip(b+(st|hd|lf)*1.,0,1)*(c.S[:,2]>=0)*.92)
    return f
def knight3():
    """the one the songs are about: full plate, a lit lantern on her chest, a plum cloak"""
    people.Head=aged(1); J=trig_('knight'); F=Fig(J); n,pl=F.n,F.pl; P=[]; S1,S2='c88f6e','8a5242'; sk=Sk(S1,S2); hc=J['head']+A([0,-.036,.125])
    f,Q=people.knight_head(hc); P+=Q; DW=('5e3050','2c162c'); PL_=('8e2638','4a1424')
    bod=F.torso((.136,.104),(.114,.096),(.120,.102),sl=.050,zc=.70); neck(F,.050,sk.p,trap=False,cut=-.004); P+=F.P; F.P=[]
    P.append(skirtP('tails',pl+A([0,0,.070]),-np.pi*.985,np.pi*.985,[(0,.134),(.12,.148),(.5,.172),(1,.196)],.45,cloth(*DW,seed=3,extra=hemmed(17)),n=9,amp=.010,seed=4,ns=50,nt=10,sharp=.8))
    F.add('vest',lambda p: np.maximum(bod(p)-.012,np.maximum((p-n)[:,2]-.034,-(p-pl)[:,2]+.02)),pl-A([.22,.20,.0]),n+A([.22,.18,.06]),.0050,cloth(*DW,seed=12,extra=quilt()),900); P+=F.P; F.P=[]
    top=lambda k: .378+.22*np.clip(.085-np.abs(k[:,0]),0,1)*(k[:,1]<0)
    def bp(p): k=p-pl; keel=.024*np.exp(-(k[:,0]/.040)**2)*sst(.04,.22,k[:,2])*(k[:,1]<0); d=bod(p)-.032-keel; return np.maximum(np.maximum(d,-(d+.010)),np.maximum(np.maximum(k[:,2]-top(k),.082-k[:,2]),np.abs(k[:,0])-.156+.35*np.clip(k[:,2]-.26,0,1)))
    g=metal('a4acb4','5a5e6c',.32,.6,.6,2); br=BR(4)
    def bcol(c):
        o,b=g(c),br(c); k=c.P-pl; x,z=k[:,0],c.P[:,2]-(n[2]-.165); on=(c.N[:,1]<-.2); ed=np.minimum(np.minimum(top(k)-k[:,2],k[:,2]-.082),.156-.35*np.clip(k[:,2]-.26,0,1)-np.abs(x)); w=sst(.012,.009,ed)
        bx=np.maximum(np.abs(x)-.030-.10*np.clip(-z,0,.03),np.abs(z)-.044); fr=np.abs(bx+.003)-.0042; tp=np.maximum(np.abs(x)-.038+.75*np.clip(z-.044,0,1),np.abs(z-.058)-.014); rg=np.abs(np.sqrt(x*x+(z-.084)**2)-.012)-.0032; w=np.maximum(w,sst(.0014,-.0006,np.min([fr,tp,rg],0))*on)
        for m in(-1,1):    # a reed on each side of the lantern
            xx=x*m; st=np.abs(xx-.052-.10*np.clip(z+.05,0,1)**1.2)-.0020; hd=np.sqrt(((xx-.066)/.0065)**2+((z-.052)/.022)**2)-1; lf=np.abs(xx-.052-.55*np.clip(z+.030,0,.040)-.002)-.0024*(z<.012); w=np.maximum(w,np.maximum(sst(.001,-.0005,st)*(z>-.055)*(z<.034),np.maximum(sst(.10,-.10,hd),sst(.001,-.0005,lf)*(z>-.030)*(z<.008)))*on)
        fl=np.sqrt((x/.012)**2+((z+.004)/.026)**2)-1; gl=sst(.1,-.1,fl)*on; ins=sst(.002,-.002,bx+.008)*on; cl=mix(mix(o['c'],b['c'],w),H('5a2c14'),ins*(1-w)*(1-gl)*.8); cl=mix(cl,H('ffd890'),gl)
        return dict(c=cl,r=o['r']*(1-w)+b['r']*w,m=o['m']*(1-gl)*(1-ins*(1-w)),e=np.clip(gl*.95+ins*(1-w)*.18,0,1))
    P.append(Part('bodice',bp,pl-A([.24,.24,-.04]),n+A([.24,.22,.02]),.0044,bcol,2600))
    P.append(ringP('ruff',n+A([0,-.004,.010]),(0,-.12,1),.074,.040,.010,POL(5,.80),flare=.020,seg=24)); P.append(ruffP('ruffl',n+A([.0,-.010,.052]),aim((0,0,0),u_(A([.0,-.30,1.]))),.052,.122,16,.0125,cloth(*BONE,seed=9,weave=0,extra=lambda c,col: mix(col,H('b8848e'),sst(.90,.95,c.S[:,1])*.7)),droop=-.004,k=5,gap=.0))
    F.belt('belt',.072,.0,.024,leath('3a2420',seed=2),.044,.006,bod,tris=460); F.buck('bk',F.front(0.,.072,o=.054),np.eye(3),BR(1),.036,.031,.0070); F.pouch('pch',pl+A([.158,-.060,.026]),.95,(.036,.024,.042),leath('5a2a30',seed=7),BR(4)); P+=F.P; F.P=[]
    for i,(a0,a1) in enumerate(((-1.02,-.20),(.20,1.02),(-1.95,-1.14),(1.14,1.95))):       # plates over the hips
        for j in range(2): P.append(skirtP('b:pelvis#t%d%d'%(i,j),pl+A([0,0,.052-.066*j]),a0,a1,[(0,.160+.012*j),(1,.188+.014*j)],.090,POL(20+i*2+j,.84),n=1,amp=0.,seed=1,ns=16,nt=5,thick=.008,hem=(lambda a,q=(a0+a1)/2: .55*np.sqrt(np.clip(1-((a-q)/.42)**2,0,1))) if j else None))
    legs(P,J,lambda s: cloth('3a3040','20182a',seed=s,ao=.9)); boots(F,P,leath('3a2226',seed=11,grad=(.0,.22,'3a4030')),None,fold=(leath('6a2a34',seed=13),.070),size=1.06,strap=(),bk=None)
    for k in 'RL':
        kn,an=J['kn'+k],J['an'+k]; lo=k.lower(); P.append(dome('b:calf_%s#kc'%lo,kn+A([0,-.050,.006]),(0,-1,.12),.060,.040,POL(7),14,.007,5)); P.append(ringP('b:calf_%s#gr'%lo,kn+(an-kn)*.56,kn-an,.068,.150,.007,POL(9,.88),flare=.012,seg=18))
    for k,sd_,sh,el,wr,m,u,t in limbs(J):
        P.append(armP('slv'+k,[sh-A([m*.03,0,0]),sh+u*.03,sh+u*.12,el,el+(wr-el)*.55],[.050,.058,.056,.050,.046],cloth(*DW,seed=sd_,extra=lambda c,col: mix(col,col*.55,sst(.40,.5,np.abs((c.S[:,1]*11)%1-.5)))),wr=((.55,4,.006,.09),),seg=14,nt=20,seed=sd_,up=(0,-1,0)))
        for i in range(4): P.append(dome('b:%s%s#pd%d'%('clavicle' if i==0 else 'upperarm',t,i),sh+A([m*(-.010+.032*i),0,.026-.020*i]),(m*(.50+.32*i),-.04,1-.28*i),.106-.010*i,.070-.004*i,POL(10+i+sd_,.88),18,.010,5,.95))
        P.append(ringP('b:clavicle%s#ds'%t,sh+A([-m*.036,-.098,.004]),(m*.25,-1,.35),.024,.010,.006,BR(3),seg=14)); P.append(ell_2('b:clavicle%s#dt'%t,sh+A([-m*.036,-.100,.004]),(.019,.010,.019),paint('7c2230','4a1424',.3)))
        P.append(ringP('cuf'+k,el+(wr-el)*.58,u,.047,.140,.007,POL(12+sd_,.88),flare=.020,seg=18)); P.append(dome('b:lowerarm%s#ec'%t,el+A([0,.040,.0]),(0,1,.0),.046,.030,POL(14),12,.006,4))
    cz=lambda a: 1.02+.05*np.cos(a)
    P.append(skirtP('clk',n+A([.0,.030,.034]),1.30,2*np.pi-1.30,[(0,.095),(.05,.190),(.14,.262),(.5,.330),(1,.420)],cz,cloth(*PL_,seed=6,extra=lambda c,col: (lambda o: mix(o,mix(H('5e3050')*.8,H('c0924e'),(np.minimum(c.S[:,0],1-c.S[:,0])<.014)*1.),(c.S[:,2]<0)*1.))(wetcol(.12,.7)(c,mix(hemmed(18,.045)(c,col),H('c0924e'),(np.abs(np.minimum(c.S[:,0],1-c.S[:,0])-.016)<.007)*.92)))),n=7,amp=.024,seed=7,sq=1.02,ns=46,nt=15,sharp=.5,thick=.010))
    a,b=pl+A([.180,-.02,.055]),pl+A([.245,.16,-.54]); P.append(tubeP('b:pelvis#scb',[a,(a+b)/2,b],[.029,.026,.016],leath('5a1c2a',seed=4),8,4,.42,up=(0,1,0)))
    for q,(t0,t1) in enumerate(((0,.055),(.30,.335),(.93,1.0))): P.append(tubeP('b:pelvis#sr%d'%q,[a+(b-a)*t0,a+(b-a)*(t0+t1)/2,a+(b-a)*t1],[.031,.031,.030] if q<2 else [.021,.019,.004],BR(2),8,2,.5,up=(0,1,0)))
    hands(F,sk,'4a1e28',P,.052); return P
def floats(P,n,pts,glow=0.,r=.024):
    gc=[('58a890','1e4a48'),('8a9a4a','3a4a20'),('5a80a0','223a50')]
    for i,c0 in enumerate(pts): P.append(Part('b:%s#fl%d'%(n,i),lambda p,c0=c0: ell(p,c0,(r,r,r)),c0-r*1.2,c0+r*1.2,.0046,lambda c,g=gc[i%3]: (lambda k: dict(c=mix(mix(H(g[1]),H(g[0]),k),H('d8ffe8'),sst(.55,1.,k)*glow),r=.14,e=.10+.55*glow*k))(sst(-.6,.9,c.N[:,2]+.4*c.N[:,0])),110))
def mage(look):
    people.Head=aged(look-2); J=trig_('mage'); F=Fig(J); n,pl=F.n,F.pl; P=[]; S1,S2='8a5a40','4e2c24'; sk=Sk(S1,S2); hc=J['head']+A([0,-.036,.125])
    f,Q,cap=people.mage_head(hc); P+=Q; old=look==1; ROBE=('75646c','44383e') if old else ('54304c','281628'); TR='8a7a5a' if old else 'c0924e'
    # the hat: gnawed and sagging, then wide, bound in brass and hung with lit floats
    T=ry(-.10 if old else -.05)@rx(-.20 if old else -.17); o=cap.w((0,.12,.80)); S=cap.S; W=2.25 if old else 3.05
    def rf(s_,t):
        a=2*np.pi*s_; r_=np.interp(t,[0,.12,.26,.36,1],[.04,.55,.86,1.02,W] if old else [.03,.30,.72,1.02,W])*S; z=np.interp(t,[0,.12,.26,.36,1],[.80,.76,.46,.16,-.52] if old else [1.62,1.22,.66,.16,-.22])*S; w=sst(.36,1.,t); r_=r_*(1-w*(.16*np.clip(np.sin(a*3+1),0,1)**3+.10*np.clip(np.sin(a*7+2),0,1)**4)*old)
        z=z+w*S*((.24*np.sin(a*2+.6)+.12*np.sin(a*5)) if old else (.12*np.sin(a*2+.6)+.05*np.sin(a*4))); return o+np.stack([r_*np.sin(a),-r_*np.cos(a),z],1)@T.T
    def rc(c,col):
        a,t=c.S[:,0],c.S[:,1]; w1=.5+.5*np.sin(a*2*np.pi*64); w2=.5+.5*np.sin(t*150+np.pi*(np.floor(a*64)%2)); b=mix(H('74684a' if old else '9a8648'),H('8e8060' if old else 'c2a862'),w2)*(.62+.48*w1)[:,None]; b=mix(b,H('4a4a34' if old else '5a6a38'),sst(.44 if old else .56,.70,fbm(c.P,9,3,5))*.6)
        if old: b=mix(b,H('5a4a4a'),((t>.27)&(t<.33))*.9)
        else: u=(a*16)%1-.5; st=(np.abs(u)/.30+np.abs(t-.80)/.055<1)|((np.abs(u)<.05)&(np.abs(t-.80)<.085)); b=mix(b,H('54304c'),((t>.24)&(t<.36))*.95); b=mix(b,H('c0924e'),(((np.abs(t-.245)<.010)|(np.abs(t-.355)<.010)|(t>.955)|st)*.92))
        return mix(b,b*.55,(c.S[:,2]<0)*.6)
    h_=SP('hat',rf,44,18,cloth('9a8a52','5a5030',seed=2,weave=0,extra=rc),thick=.009); q,N=h_.PN(A([.3]),A([.8]),1.); h_.flip=1 if N[0,2]>0 else -1; P.append(h_)
    if old:
        for i in range(17): a=(i*.618)%1; L=.035+.035*((i*.377)%1); q0=rf(A([a]),A([.97]))[0]; q1=rf(A([a]),A([1.]))[0]; d=nz((q1-q0)[None])[0]; P.append(leafP('b:Head#fr%d'%i,[q0-A([0,0,.003]),q1,q1+d*L*.6-A([0,0,L])],.0085,cloth('8e8060','5a5038',seed=i,weave=0),nt=3,ns=1))
    else:
        hp=[]
        for i,a in enumerate((.115,.245,.385,.615,.755,.885)): q1=rf(A([a]),A([.97]))[0]; L=.060+.018*(i%2); P.append(tubeP('b:Head#fs%d'%i,[q1,q1-A([0,0,L*.5]),q1-A([0,0,L])],[.0035]*3,paint('a88c62','6a5438'),5,2)); hp.append(q1-A([0,0,L+.020]))
        floats(P,'Head',hp,1.,.023)
    bx=[hc+A([.080,.060,-.09]),n+A([.105,-.030,.045]),n+A([.118,-.125,-.060]),n+A([.105,-.150,-.200]),n+A([.095,-.150,-.330])]
    for i in range(3): ph=i*2.094; C=CubicSpline(np.linspace(0,1,5),A(bx)); tt=np.linspace(0,1,22); X=C(tt); P.append(tubeP('b:spine_03#bd%d'%i,[x+A([np.cos(t*26+ph)*.013,np.sin(t*26+ph)*.010,0]) for x,t in zip(X,tt)],[.016*(1-.45*t) for t in tt],party.strands_('8e867e' if look<3 else 'b8b0a6','4a423e' if look<3 else '6e665e','d8d2c8' if look<3 else 'f0ebe2',i),6,1))
    P.append(ringP('b:spine_03#bt',bx[-1]+A([0,0,.012]),(0,0,1),.017,.022,.005,cloth('75646c') if old else BR(3),seg=8))
    if not old:
        for t in(.35,.65): X=CubicSpline(np.linspace(0,1,5),A(bx))(t); P.append(ringP('b:spine_03#bu%d'%int(t*100),X,(0,.0,1),.026,.013,.005,BR(5),seg=10))
    bod=F.torso((.122,.092),(.104,.088),(.112,.094),sl=.042,zc=.70); neck(F,.048,sk.p); T1,T2='6c6a4e','8a6a5a'
    def rob(c,col):
        k=c.P-pl; ed=np.where(k[:,1]<0,np.abs(np.abs(bod.x(k)-.02-.30*np.clip(k[:,2]-.10,0,1))-.014),1)
        if old: return grime(c,patch(c,mix(col,H(TR),sst(.0060,.0035,ed)*.5),-.070,pl[2]+.24,.030,.036,T1,tilt=.2),.9,.6)
        return mix(col,H(TR),sst(.0085,.0060,ed)*.95)
    F.add('bodice',lambda p: np.maximum(np.abs(bod(p)-.016)-.006,np.maximum(-(p-pl)[:,2]-.02,(p-n)[:,2]+.002+.40*np.clip(.050-np.abs(p[:,0]),0,1)*(p[:,1]<0))),pl-A([.22,.20,.05]),n+A([.22,.18,.03]),.0044,cloth(*ROBE,seed=2,extra=rob),1700); F.add('chest',lambda p: np.maximum(bod(p)-.004,-(p-n)[:,2]-.11),n-A([.12,.14,.12]),n+A([.12,.05,.03]),.0050,cloth('6a6a48','3a4030',seed=1),220); P+=F.P; F.P=[]
    def tails(c,col):
        if old: col=patch(c,col,.095,pl[2]-.12,.036,.044,T1,tilt=.2); col=patch(c,col,-.115,pl[2]-.27,.034,.034,T2,tilt=-.15); return wetcol(.46,1.)(c,grime(c,col,.7,.9))
        s_,t=c.S[:,0],c.S[:,1]; w=np.sin(s_*2*np.pi*15); wv=(np.abs(t-.905-.018*w)<.008)|(np.abs(t-.945)<.007)|(np.abs(t-.865-.018*w)<.004); u=(s_*15+.25)%1-.5; mo=(np.abs(np.sqrt((u*1.1)**2+((t-.77)*5.5)**2)-.17)<.035)&(u*1.1+.06>-.12); col=mix(col,H(TR),(wv|mo)*.92); return mix(wetcol(.10,.7)(c,col),H('2f4a4c'),(c.S[:,2]<0)*1.)
    P.append(skirtP('tails',pl+A([0,0,.060]),.13,2*np.pi-.13,[(0,.122),(.10,.142),(.4,.178),(.75,.214),(1,.240)] if old else [(0,.122),(.10,.142),(.4,.186),(.75,.240),(1,.292)],.60 if old else .84,cloth(*ROBE,seed=3,extra=tails),n=11,amp=.020 if old else .022,seed=6,ns=64,nt=16,sharp=.8,hem=(lambda a: .16*np.abs(np.sin(a*3.7))*np.abs(np.sin(a*1.9+1))+.05*np.sin(a*19)) if old else (lambda a: .02*np.sin(a*7))))
    if old:
        rope=paint('a88c62','6a5438',.95,extra=lambda c,col: col*(.62+.55*(.5+.5*np.sin(c.S[:,1]*330+c.S[:,0]*6.28)))[:,None]); P.append(tubeP('ropeb',[pl+A([np.sin(a)*.136,-np.cos(a)*.122,.074+.005*np.sin(a*2)]) for a in np.linspace(0,2*np.pi,15)],[.0115]*15,rope,7,2)); kx=pl+A([-.030,-.130,.070]); P.append(ell_2('b:pelvis#kn',kx,(.017,.015,.016),rope))
        for i,(dx,L) in enumerate(((-.014,.17),(.016,.12))): P.append(tubeP('b:pelvis#re%d'%i,[kx,kx+A([dx*.6,-.018,-L*.4]),kx+A([dx*1.6,-.024,-L])],[.0085,.0085,.0110],rope,6,3))
    else:
        P.append(armP('belt',[pl+A([np.sin(a)*.128,-np.cos(a)*.112,.075+.004*np.sin(a*3)]) for a in np.linspace(0,2*np.pi,15)],[.030]*15,cloth('3e6664','1e3a3c',seed=5),wr=((.5,14,.005,.06),),seg=8,nt=30,seed=2)); d0=pl+A([.0,-.150,.076]); P.append(ringP('b:spine_01#dk',d0,(0,-1,.05),.044,.012,.010,BR(2),seg=20)); P.append(ell_2('b:spine_01#dm',d0+A([0,-.003,0]),(.038,.010,.038),lambda c: (lambda q: dict(c=mix(mix(H('1e3a3c'),H('58a890'),sst(.9,.2,q)),H('c0924e'),((np.abs(q-.70)<.06)|((np.abs(np.sin(np.arctan2(c.P[:,0]-d0[0],c.P[:,2]-d0[2])*4))<.10)&(q>.35)))*1.),r=.3,e=.30*sst(.45,.1,q)))(np.sqrt((c.P[:,0]-d0[0])**2+(c.P[:,2]-d0[2])**2)/.038)))
        for i,x in enumerate((-.055,.0,.050)): P.append(leafP('ropeb%d'%i,[pl+A([x,-.128,.05]),pl+A([x*1.2,-.176,-.14]),pl+A([x*1.4,-.206,-.36-.05*(i==1)])],.030,cloth('3e6664','1e3a3c',seed=i,extra=lambda c,col: mix(col,H('c0924e'),((np.abs(np.abs(c.S[:,0]-.5)-.40)<.05)|(np.abs((c.S[:,1]*9)%1-.5)<.06))*.85)),nt=8,ns=3,cup=.1,prof=((0,.8),(.5,1),(.9,1),(1,.35))))
    net=lambda bg: (lambda c,col: (lambda x,y: mix(H(bg)*.7,H('a89a70'),sst(.40,.47,np.maximum(np.abs((x+y)%1-.5),np.abs((x-y)%1-.5)))))(c.S[:,0]*22,c.S[:,1]*4.2))
    if old: P.append(skirtP('shawl',n+A([.0,.006,.024]),.9,2*np.pi-1.6,[(0,.060),(.16,.118),(.45,.182),(1,.214)],lambda a: .16+.07*np.sin(a*1.3),cloth('5a5a4c','2e3230',seed=6,weave=0,extra=net('4a4c42')),n=9,amp=.014,seed=7,sq=1.02,ns=40,nt=7,hem=lambda a: .30*np.sin(a*8)+.2*np.sin(a*17),fs=.2,thick=.008)); a=.95; floats(P,'spine_03',[n+A([np.sin(a),-np.cos(a),0])*.226+A([0,0,-.21])])
    else:
        P.append(skirtP('clk',n+A([.0,.030,.030]),1.25,2*np.pi-1.25,[(0,.075),(.06,.160),(.16,.225),(.5,.300),(1,.400)],1.06,cloth('2f5654','16302f',seed=6,extra=lambda c,col: (lambda s_,t: (lambda e,w: mix(mix(wetcol(.10,.6)(c,col),H('c0924e'),((np.abs(e-.018)<.007)|(np.abs(t-.95)<.006)|(np.abs(t-.90-.016*w)<.006)|(np.abs(t-.86-.016*w)<.0035)|(np.abs(t-.82-.016*w)<.002))*.92),H('54304c')*.9,(c.S[:,2]<0)*1.))(np.minimum(s_,1-s_),np.sin(s_*2*np.pi*13)))(c.S[:,0],c.S[:,1])),n=7,amp=.024,seed=7,sq=1.02,ns=46,nt=15,sharp=.5,thick=.010))
        P.append(skirtP('shawl',n+A([.0,.006,.026]),.42,2*np.pi-.42,[(0,.060),(.16,.122),(.45,.196),(1,.250)],lambda a: .20+.05*(1-np.cos(a))/2,cloth('5a6a60','2e3a38',seed=6,weave=0,extra=net('2f5654')),n=9,amp=.012,seed=7,sq=1.02,ns=46,nt=8,hem=lambda a: .10*np.sin(a*8),fs=.2,thick=.008))
        floats(P,'spine_03',[n+A([np.sin(a),-np.cos(a),0])*.246+A([0,0,-.225-.012*(i%2)]) for i,a in enumerate((-1.0,-.68,.72,1.05))],.7,.026)
        P.append(skirtP('ruff',n+A([0,.012,-.004]),.75,2*np.pi-.75,[(0,.064),(1,.100)],-.115,cloth(*ROBE,seed=8,extra=lambda c,col: mix(mix(col,H('c0924e'),((c.S[:,1]>.90)|(np.minimum(c.S[:,0],1-c.S[:,0])<.02))*.95),H('2f5654'),((c.S[:,2]<0)&(c.S[:,1]<.90))*1.)),n=5,amp=.004,seed=3,ns=30,nt=5,thick=.007))
    legs(P,J,lambda s: cloth('5a5048' if old else '3a3440','332c28' if old else '20202a',seed=s,extra=(lambda c,col: grime(c,col,.5,.8)) if old else None),up=.6)
    if old: boots(F,P,cloth('8a7c64','544a3c',seed=11,extra=lambda c,col: grime(c,mix(col,col*.5,sst(.34,.5,np.abs(((c.P[:,2]+.4*c.P[:,1])*34)%1-.5))),.6,.9)),None,size=.93,cuff=.34,strap=(),bk=None)
    else: boots(F,P,leath('4a2c30',seed=11,grad=(.0,.20,'3a4030')),None,size=.98,cuff=.50,strap=(.20,),bk=BR(2))
    for k,sd_,sh,el,wr,m,u,t in limbs(J):
        def slv(c,col,m=m):
            t=c.S[:,1]
            if old: return grime(c,patch(c,col,m*.30,J['shR'][2]-.002,.028,.026,T2 if m<0 else T1),1.3,.6)
            w=np.sin(c.S[:,0]*2*np.pi*7); return mix(mix(col,H(TR),((np.abs(t-.965)<.014)|(np.abs(t-.915-.012*w)<.007)|(np.abs(t-.875-.012*w)<.0035))*.95),H('2f5654'),(c.S[:,2]<0)*1.)
        P.append(armP('slv'+k,[sh-A([m*.03,0,0]),sh+u*.04,el,el+(wr-el)*.5,el+(wr-el)*(.62 if old else .88)],[.044,.052,.052,.058,.066] if old else [.046,.056,.058,.080,.116],cloth(*ROBE,seed=sd_,extra=slv),wr=((.45,5,.007,.09),),seg=18,nt=22,seed=sd_,up=(0,-1,0))); F.fore(k,sk.p,(.030,.0225))
        if old: P.append(armP('wrp'+k,[el+(wr-el)*.66,el+(wr-el)*.82,el+(wr-el)*.98],[.034,.033,.030],cloth('a89a80','6a5e4c',seed=sd_,extra=lambda c,col: mix(col,col*.5,sst(.34,.5,np.abs((c.S[:,1]*5+c.S[:,0])%1-.5)))),seg=12,nt=10,seed=sd_,up=(0,-1,0)))
        else: P.append(ringP('b:lowerarm%s#br'%t,el+(wr-el)*.93,u,.034,.030,.005,BR(6),seg=14))
    P+=F.P; F.P=[]; hands(F,sk,None,P,.05); return P
def mage2(): people.Head=_Head; return reneck(party.mage(),trig_('mage'),.048,Sk('8a5a40','4e2c24').p,trap=False,cut=-.05)
LOOKS=dict(mage1=lambda: mage(1),mage2=mage2,mage3=lambda: mage(3),knight1=knight1,knight2=knight2,knight3=knight3)
if __name__=='__main__':
    w=sys.argv[1]
    if w not in LOOKS: import looks2; LOOKS=looks2.LOOKS
    P=LOOKS[w]()
    keep=dict(face=.36,bootR=.5,bootL=.5,hat=.5,handR=.66 if w[:-1]=='knight' else .5); keep['handL']=keep['handR']      # her palm rests on the pommel
    for p in P:                                                      # the light set may thin a cloak, not a face, a hand that closes on a staff, or a thin shell: a boot comes off its sole, a beret folds up
        if p.name in keep: p.round=keep[p.name]
    bake2('bd_'+(w[:-1] if w[-1]=='2' else w),P,int(sys.argv[2]),ao=.18,floor=0.,skin=True,rays=int(os.environ.get('RAYS',64)))
