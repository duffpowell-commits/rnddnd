"""The bard: a weathered player in his forties, twice (starting out, and in earned gear). Built arms-out so the game's clips can move him."""
from hero import *
from lute import lute
from hair import hair
BSK=dict(skin='c08a66',skin2='8a5040',blush='a8493a'); BH=('4a403a','1c1614','8f8780')
def trig(): return rig(leg=(.420,.370),ank=.082,hipw=.082,tor=.440,sh=.158,arm=(.240,.225),neck=.052,lean=(0,.0),RA=((-1,0,0),(-1,-.0,0)),LA=((1,0,0),(1,-.0,0)),RL=((-.03,-.03,-1),(-.01,.06,-1)),LL=((.03,-.03,-1),(.01,.06,-1)),RH=(-1,0,0),LH=(1,0,0))
def wrinkles(s,c,q,col,grime=0.):
    m=np.abs(q[:,0]); z=q[:,2]; fr=q[:,1]<-.25; d=H('6e3a2e'); L=lambda pts,ws: sst(.026,-.006,seg2(m,z,pts,ws)); w=np.zeros(c.n)
    for pts in ([(.60,-.03),(.72,.03),(.80,.05)],[(.61,-.08),(.74,-.08),(.82,-.09)],[(.60,-.13),(.71,-.17),(.78,-.22)]): w=np.maximum(w,L(pts,[.002,.004,.001])*.75)          # crow's feet
    w=np.maximum(w,L([(.16,-.40),(.255,-.52),(.285,-.66)],[.003,.009,.002])*.85); w=np.maximum(w,L([(.20,-.235),(.34,-.265),(.47,-.225)],[.001,.004,.001])*.6)                       # smile folds, bags under the eyes
    for zz in(.40,.50): w=np.maximum(w,L([(0,zz),(.24,zz+.03),(.46,zz-.02)],[.004,.004,.001])*.45)
    w=np.maximum(w,L([(.055,.09),(.07,.20)],[.004,.001])*.6); col=mix(col,d,w*fr*.80)
    jw=np.clip(sst(-.44,-.62,z)*fr+sst(.42,.60,m)*sst(-.18,-.42,z)*(q[:,1]<.0),0,1)*(1-sst(.03,.0,np.where(np.abs(q[:,0]-.02)<.24,np.abs(z+.655)-.055,1))); st=(fbm(c.P,520,2,3)>.52)*.35+.45; col=mix(col,H('4a3c38'),np.clip(jw+sst(.10,.03,np.abs(m-.84+.10*np.clip(-z,0,1)))*sst(.02,-.10,z)*sst(-.75,-.5,z)*sst(-.02,-.12,q[:,1]),0,1)*st*.72)
    if grime: col=mix(col,H('4e3c30'),np.clip(sst(.58,.72,fbm(q,4.2,4,7))*grime*(q[:,1]<0),0,1))
    return col
def face(c,R,S=.114,grime=0.,**k):
    d=dict(look=(-.022,-.004),ex=.335,ew=.335,ez=-.09,hu=(.088,.098),hl=(.058,.058),tilt=(-.010,-.004),ir=.108,pup=.044,iris='7d9a86',iris2='23382e',browlift=(-.045,.020),browa=(-.02,.03),browp=[(.09,.135),(.26,.205),(.48,.205),(.66,.120)],jaw=.555,jawz=-.63,cheek=.685,chin=(0,-.70,-.985),chinr=(.185,.15,.135),nl=.235,nw=.078,nz=-.45,nup=-.02,lip='8f5148',mx=(-.19,.215),mz=(-.655,-.668,-.655,-.640,-.605),lu=.034,ll=.052,scalp='342b27',hairz=.16,brow='2e2622',lashw=.022,wing=.03,shade=1.1,extra=lambda s,c_,q,col: wrinkles(s,c_,q,col,grime))
    def older(s,q,m,d_):       # broken nose, folds beside the mouth, heavier brow, hollow cheeks
        d_=su(d_,ell(q,(.018,-.93,-.12),(.060,.055,.085)),.05); d_=ss(d_,chain(m,[(.17,-.86,-.42),(.27,-.74,-.55),(.30,-.62,-.70)],[.010,.022,.008],.02),.05); d_=su(d_,chain(m,[(.10,-.86,.10),(.34,-.82,.155),(.60,-.62,.09)],[.042,.060,.040],.05),.07); return ss(d_,ell(m,(.62,-.42,-.56),(.12,.16,.13)),.16)
    d.update(BSK); d.update(k); return Face(c,S,R,sdf=older,**d)
def whiskers(f,neat=True,seed=5):
    rg=np.random.default_rng(seed); P=[]; i=0
    def add(pts,w,up=(0,-1,.2),flat=.45,seg=5,sub=3): nonlocal i; P.append(lock('hbd%d'%i,[f.w(p) for p in pts],w*f.S,lockcol('5a4e48','2a2220','a39b94',i,.25),flat,up=tuple(f.R@A(up,float)),seg=seg,sub=sub,prof=((0,.35),(.25,1),(.65,.75),(1,.03)))); i+=1
    for m in(-1,1):          # moustache
        for k in range(4): x0=.020+.035*k; add([(m*x0,-1.015+.04*k,-.545-.012*k),(m*(x0+.10),-.985+.05*k,-.575-.018*k),(m*(x0+.19),-.90+.05*k,-.625-.012*k),(m*(x0+(.27 if neat else .22)),-.80+.05*k,(-.590 if neat else -.72)+.018*k)],.046)
    for k in range(17):      # chin beard
        a=(k-8)/8*1.15; x=np.sin(a)*.21; y=-.80-.10*np.cos(a); z=-.845-.03*np.cos(a); L=(.27 if neat else .20)*(1-.35*abs(a)/1.15)*rg.uniform(.8,1.2); add([(x,y+.05,z+.045),(x*1.12,y-.045,z-.05),(x*.90,y-.055,z-.05-L*.6),(x*(.35 if neat else .95)+rg.uniform(-.03,.03),y-.02,z-.06-L)],.062)
    for k in range(7): x=(k-3)*.022; add([(x,-.905,-.735),(x*1.1,-.93,-.79),(x*1.0,-.915,-.86)],.032,sub=2)
    return P
def beret(f):
    """soft velvet cap pulled to one side, with a heron plume"""
    P=[]; W=f.w; T=f.R@ry(.24)@rx(-.10); o=W((.04,.10,.92)); s=f.S
    def loc(p): return (p-o)@T/s
    def cap(p):
        q=loc(p); a=np.arctan2(q[:,0],-q[:,1]); r=ln(q[:,:2]); pl_=.030*np.sin(a*9+1.3*np.sin(a*2))*sst(.35,1.1,r)*sst(1.5,1.0,r); d=ell(q,(-.20,.06,.20),(1.26,1.18,.38)); d=su(d,ell(q,(0,.02,.04),(1.02,1.05,.30)),.12); d=d-pl_; return np.maximum(d,-(q[:,2]+.12))*s*.75
    P.append(Part('hat',cap,o-A([1.65,1.45,.45])*s,o+A([1.45,1.45,.95])*s,.0046,paint('472540','23111f',.92,extra=lambda c,col: mix(col,np.minimum(col*1.7+.02,1),sst(.3,.9,1-np.abs(c.N[:,1]))*.10),ao=.95),2200)); R_=1.03
    def band(a,t): th=2*np.pi*a; r=R_+.018*np.sin(np.pi*t)+.012*np.sin(th*7); return o+(np.stack([r*np.sin(th),.02-r*1.02*np.cos(th),-.17+.19*t],1)*s)@T.T
    b=SP('hband',band,34,3,cloth(*WINE,seed=4,extra=lambda c,col: mix(col,H('8a6a40'),(np.abs(np.abs(c.S[:,1]-.5)-.38)<.06)*.8)),thick=.012); q_,N=b.PN(A([0.]),A([.5]),1.); b.flip=1 if (N[0]@T)[1]<0 else -1; P.append(b)
    pin=o+(A([.78,-.70,-.05])*s)@T.T; P.append(Part('hpin',lambda p: np.minimum(ell((p-pin)@T,(0,0,0),(.014,.010,.014)),tor((p-pin)@T,(0,-.004,0),.014,.0035,1)),pin-.022,pin+.022,.0024,BRASS(3),160))
    for k,(L,a,w_,cl) in enumerate(((2.5,.0,.026,('b9b2b8','6e6874')),(1.75,.35,.020,('3a3040','1a141e')))):
        v=lambda x,y,z: o+(A([x,y,z])*s)@T.T; P.append(leafP('hplm%d'%k,[v(.78,-.66,-.04),v(1.02+.1*a,-.30,.50+a*.2),v(1.12+.2*a,.45*L/2.5,.98+.3*a),v(1.0+.5*a,.45+L*.42,.92+.25*a),v(.86+.7*a,.45+L*.62,.55+.2*a)],w_,cloth(*cl,k,weave=0,extra=lambda c,col: mix(mix(col,H('e6e0e0'),(np.abs(c.S[:,0]-.5)<.05)*.8),col*.62,sst(.32,.5,np.abs(((c.S[:,1]*1.0+.10*np.abs(c.S[:,0]-.5)*2)/.035)%1-.5))*.5*(np.abs(c.S[:,0]-.5)>.06))),up=T@A([.7,-.3,.6]),nt=11,ns=2,cup=.35,prof=((0,.10),(.12,.55),(.45,1),(.8,.8),(1,.08)),thick=.003))
    return P
def neck(F,r,col): n=F.n; hd=F.J['head']; F.add('neck',lambda p: np.maximum(su(cone(p,n-A([0,0,.03]),hd+A([0,.010,.045]),r,r*.93),F.bod(p)+.004,.02),-(p[:,2]-n[2]+.035)),n-A([.13,.13,.05]),hd+A([.10,.11,.095]),.0036,col,420)
def hands(F,sk,gl,P,cut):
    for k in 'RL': F.open(k,(0,0,1.),sk,gl,cut=cut,r=.0112,L=1.00,curl=(.05,.06,.06),spread=.07,thumb=(.62,.42),side=(-1 if k=='R' else 1),tris=1300)
    P+=F.P; F.P=[]
def bard():
    J=trig(); F=Fig(J); n,pl=F.n,F.pl; P=[]; sk=Sk(BSK['skin'],BSK['skin2']); hc=J['head']+A([0,-.036,.125]); f=face(hc,np.eye(3)); P+=[f.part(5200),f.balls(),f.brows((.034,.056,.044,.008),h=.052)]+whiskers(f)+hair(f,True)+beret(f); hp=f.w((.86,-.02,-.36)); P.append(Part('hoop',lambda p: tor(p-hp,(0,0,-.010),.012,.0022,0),hp-A([.01,.02,.03]),hp+A([.01,.02,.01]),.0016,BRASS(5),160))
    bod=F.torso((.132,.098),(.110,.090),(.114,.096),sl=.044,zc=.70); neck(F,.050,sk.p)
    def wc(c,col): k=c.P-pl; x=bod.x(k); z=k[:,2]; q=np.maximum(np.abs(((x+z)/.040)%1-.5),np.abs(((x-z)/.040)%1-.5)); col=mix(col,col*.55,sst(.44,.5,q)); return mix(col,H('3a1420'),(np.abs(x)<.0035)*(c.N[:,1]<-.2)*.9)
    F.add('vest',lambda p: np.maximum(bod(p)-.010,np.maximum((p-n)[:,2]+.012,-(p-pl)[:,2]-.030+.35*np.abs((p-pl)[:,0]))),pl-A([.2,.18,.12]),n+A([.2,.16,.03]),.0044,paint(*WINE,.72,extra=wc,ao=.9),1300,lambda p: -.0022*sst(.40,.5,np.maximum(np.abs(((bod.x(p-pl)+(p-pl)[:,2])/.040)%1-.5),np.abs(((bod.x(p-pl)-(p-pl)[:,2])/.040)%1-.5))))
    for i in range(5): c=F.front(0,.10+.062*i,o=.013); F.bx('btn%d'%i,lambda p,c=c: ell(p,c,(.0085,.006,.0085)),(c,),.013,.0024,BRASS(i),44)
    fr=lambda z: .058+.060*sst(.10,.40,z)
    def cb(p): k=p-pl; return np.maximum(np.maximum(np.abs(bod(p)-.024)-.0060,np.maximum(-(k[:,2]+.010),(p-n)[:,2]+.004)),np.where(k[:,1]<0,(fr(k[:,2])-np.abs(bod.x(k)))*.8,-1))
    F.add('bodice',cb,pl-A([.24,.22,.03]),n+A([.24,.20,.03]),.0044,paint(*PLUM,.9,extra=lambda c,col: (lambda k: mix(col,H('8a6a40'),sst(.0055,.0035,np.where(k[:,1]<0,np.abs(np.abs(bod.x(k))-fr(k[:,2])-.012),1))*.85))(c.P-pl),ao=.9),1900); P+=F.P; F.P=[]
    lin=lambda c,col: (lambda m: mix(m,H(WINE[0])*.9,(c.S[:,2]<0)*1.))(tail_mark(c,mix(col,np.minimum(col*1.55+.03,1),sst(.80,.9,np.sin(c.S[:,0]*70)*np.sin(c.S[:,1]*34+np.sin(c.S[:,0]*35)*2))*.35),trim='8a6a40'))
    P.append(skirtP('tails',pl+A([0,0,.030]),.58,2*np.pi-.58,[(0,.132),(.06,.160),(.22,.182),(.55,.226),(1,.270)],lambda a: .44+.10*(1-np.cos(a))/2,cloth(*PLUM,seed=3,extra=lin,wet=(.20,'5c6a3c')),n=8,amp=.024,seed=4,ns=54,nt=13,sharp=.8))
    F.belt('belt',.045,.0,.019,leath(LEA,seed=2),.032,.006,bod,tris=460); F.buck('bk',F.front(0.,.045,o=.038),np.eye(3),BRASS(1),.024,.022,.0050); F.pouch('pch',pl+A([-.140,-.050,.000]),-.95,(.034,.022,.038),leath('6b4630',seed=7),BRASS(4))
    # a strap across the chest carries the lute
    sd=nz(A([[.62,0,.78]]))[0]; F.add('strap',lambda p: (lambda k: np.maximum(np.abs(bod(p)-.036)-.0045,np.maximum(np.abs(k[:,0]*sd[2]+(k[:,2]-.235)*sd[0])-.015,(p-n)[:,2]-.045)))(p-pl),pl-A([.22,.20,.06]),n+A([.20,.18,.05]),.0040,leath('4a3024',seed=5),620); P+=F.P; F.P=[]
    for k,sd_ in(('R',1),('L',2)): h,kn,an=J['hip'+k],J['kn'+k],J['an'+k]; P.append(armP('leg'+k,[h+A([0,0,.03]),h+(kn-h)*.5,kn+(h-kn)*.10,kn+(an-kn)*.22,kn+(an-kn)*.5],[.062,.080,.070,.061,.048],cloth('3a3038','241c2a',seed=sd_,ao=.9),wr=((.62,4,.009,.055),(.90,3,.008,.05)),seg=16,nt=24,seed=sd_,up=(0,-1,0)))
    bl=leath('46302a',seed=11,grad=(.0,.30,'3a4030')); wetb=lambda base: (lambda c: (lambda o: (lambda k_: dict(c=mix(o['c'],o['c']*.55+H('4d5a34')*.12,k_),r=o['r']-.32*k_,m=o['m'],e=o['e']))(sst(.17,.05,c.P[:,2]+.05*(fbm(c.P,14,3,2)-.5))))(base(c)))
    for k,yw in(('R',-.10),('L',.10)): F.boot(k,yw,wetb(bl),wetb(paint('2a201e',None,.8)),1.02,.66,.068,.045,.150,fold=(leath('7a553a',seed=13),.072),straps=(.36,),strapc=leath('2e201a',seed=14),buck=BRASS(1),frill=.010)
    P+=F.P; F.P=[]
    for k,sd_ in(('R',5),('L',8)):
        sh,el,wr=J['sh'+k],J['el'+k],J['wr'+k]; m=-1 if k=='R' else 1; u=u_(el-sh); sl=lambda c,col: mix(col,H('a84c5e'),sst(.10,.16,np.cos(c.S[:,0]*2*np.pi*6)-.58)*sst(.10,.16,c.S[:,1])*sst(.93,.87,c.S[:,1])*.9)
        P.append(armP('puff'+k,[sh-A([m*.030,0,-.004]),sh+u*.020,sh+u*.075,sh+u*.125,sh+u*.140],[.050,.066,.073,.058,.043],cloth(*PLUM,seed=sd_,extra=sl),seg=24,nt=9,seed=sd_,up=(0,-1,0),flute=lambda th,t: .0055*np.cos(th*6)*np.sin(np.pi*np.clip(t,0,1)))); P.append(ringP('pbnd'+k,sh+u*.140,u,.0455,.014,.008,leath(LEA,seed=3),seg=14))
        P.append(armP('slv'+k,[sh+u*.138,el-u*.03,el+u*.03,el+(wr-el)*.62],[.044,.046,.045,.045],cloth(*PLUM,seed=sd_+1),wr=((.42,4,.0065,.085),),seg=14,nt=20,seed=sd_,up=(0,-1,0))); P.append(ringP('cuf'+k,el+(wr-el)*.66,u,.050,.066,.007,cloth(*WINE,seed=sd_,extra=lambda c,col: mix(col,H('8a6a40'),(np.abs(np.abs(c.S[:,1]-.5)-.40)<.035)*.9)),flare=.018,seg=20)); P.append(ruffP('lace'+k,el+(wr-el)*.90,aim((0,0,0),u),.031,.056,10,.009,cloth(*BONE,seed=4,weave=0),droop=-.010,k=4,nt=2)); F.bx('arm'+k,lambda p,a=el+(wr-el)*.55,b=wr: cone(p,a,b,.028,.0200),(el,wr),.03,.0040,paint('35241f',None,.6),140)
    P+=F.P; F.P=[]; hands(F,sk,'35241f',P,.052)
    P.append(ruffP('ruff',n+A([.0,-.010,.026]),aim((0,0,0),u_(A([.0,-.26,1.]))),.052,.112,15,.0115,cloth(*BONE,seed=9,weave=0,extra=lambda c,col: mix(col,H('b8848e'),sst(.90,.95,c.S[:,1])*.7)),droop=.014,k=5,gap=.42)); P+=reedcape(n,J,1,rows=((.092,.120,17,.0),(.106,.135,20,.052),(.120,.150,22,.108)),span=(-.42,4.25)); return P
def ragged():
    J=trig(); F=Fig(J); n,pl=F.n,F.pl; P=[]; sk=Sk(BSK['skin'],BSK['skin2']); hc=J['head']+A([0,-.036,.125]); SCK=('7d705c','4e443c'); f=face(hc,np.eye(3),grime=.6,browlift=(.01,.01),browa=(-.13,-.13),look=(.02,-.01),mz=(-.668,-.655,-.650,-.655,-.666)); P+=[f.part(5200),f.balls(),f.brows((.034,.056,.044,.008),h=.052)]+whiskers(f,False)+hair(f,False,.6,21)
    bod=F.torso((.124,.092),(.108,.088),(.110,.094),sl=.042,zc=.70); neck(F,.049,sk.p); stitch=lambda c,col,L: [col:=mix(mix(col,H(cl),sst(.001,-.001,d:=np.maximum(np.abs(c.P[:,0]-x)-a,np.abs(c.P[:,2]-z)-b))*sg),H('cfc4a8'),(np.abs(d+.006)<.0016)*(np.sin((c.P[:,0]+c.P[:,2])*520)>0)*.9*sg) for x,z,a,b,cl,sg in L][-1]
    front=lambda c: (c.N[:,1]<0)*1.
    F.add('tunic',lambda p: np.maximum(bod(p)-.013+.003*np.sin(p[:,2]*70+4*np.sin(p[:,0]*22)),np.maximum((p-n)[:,2]+.006+.35*np.clip(.055-np.abs(p[:,0]),0,1)*(p[:,1]<0),-(p-pl)[:,2]-.02)),pl-A([.2,.18,.06]),n+A([.2,.16,.03]),.0044,cloth(*SCK,seed=2,extra=lambda c,col: stitch(c,col,[(.052,pl[2]+.20,.034,.030,'5f6a5a',front(c)),(-.060,pl[2]+.09,.026,.036,'74483e',front(c))])),1300); F.add('chest',lambda p: np.maximum(bod(p)-.002,-(p-n)[:,2]-.10),n-A([.12,.14,.11]),n+A([.12,.05,.03]),.0050,sk.p,240); P+=F.P; F.P=[]
    rh=lambda a: -.16+.18*np.abs(np.sin(a*4.3+1))+.12*np.sin(a*11+2)+.09*np.sin(a*19); P.append(skirtP('skrt',pl+A([0,0,.040]),-np.pi,np.pi,[(0,.122),(.25,.146),(1,.188)],.25,cloth(*SCK,seed=3,extra=lambda c,col: mix(col,col*.55,sst(.80,1.,c.S[:,1])*.7)),n=8,amp=.018,seed=2,ns=46,nt=8,hem=rh,sharp=.5))
    rp=paint('a88c62','6a5438',.95,extra=lambda c,col: col*(.62+.55*(.5+.5*np.sin(c.S[:,1]*330+c.S[:,0]*6.28)))[:,None]); rc=pl+A([0,0,.045]); P.append(tubeP('rope',[rc+A([np.sin(a)*.127,-np.cos(a)*.114,.004*np.sin(a*3)]) for a in np.linspace(0,2*np.pi,13)],[.0095]*13,rp,7,2)); P.append(tubeP('ropeb',[rc+A([.01,-.116,0]),rc+A([.022,-.139,-.05]),rc+A([.016,-.154,-.12]),rc+A([.03,-.158,-.17])],[.009,.008,.008,.011],rp,6,2))
    sd=nz(A([[.62,0,.78]]))[0]; F.add('strap',lambda p: (lambda k: np.maximum(np.abs(bod(p)-.026)-.0075+.004*np.abs(np.sin(k[:,2]*160+k[:,0]*160)),np.maximum(np.abs(k[:,0]*sd[2]+(k[:,2]-.235)*sd[0])-.0085,(p-n)[:,2]-.045)))(p-pl),pl-A([.22,.20,.06]),n+A([.20,.18,.05]),.0040,paint('a88c62','6a5438',.95),620); P+=F.P; F.P=[]
    P.append(skirtP('shawl',n+A([.0,.004,.028]),.30,2*np.pi-.30,[(0,.062),(.16,.112),(.42,.178),(1,.232)],lambda a: .165+.040*(1-np.cos(a))/2,cloth('5a6455','363e38',seed=6,extra=lambda c,col: mix(mix(col,H('84764c'),(np.abs(np.sin(c.S[:,1]*24))<.10)*.45),col*.5,sst(.52,.62,fbm(c.P,34,3,5))*.45)),n=9,amp=.016,seed=7,sq=1.02,ns=50,nt=9,hem=lambda a: .16*np.sin(a*9)+.12*np.sin(a*17+1),fs=.2,thick=.009))
    for k,sd_ in(('R',1),('L',2)):
        h,kn,an=J['hip'+k],J['kn'+k],J['an'+k]; P.append(armP('leg'+k,[h+A([0,0,.03]),h+(kn-h)*.5,kn+(h-kn)*.10,kn+(an-kn)*.25,kn+(an-kn)*.52],[.062,.076,.068,.063,.058],cloth('4c4642','2f2a2e',seed=sd_,extra=lambda c,col,kn=kn,sd_=sd_: stitch(c,col,[(kn[0],kn[2]+.01,.028,.030,'7a6248' if sd_==1 else '6a4038',front(c))])),wr=((.60,4,.010,.055),(.88,3,.009,.05)),seg=16,nt=24,seed=sd_,up=(0,-1,0))); P.append(ringP('roll'+k,kn+(an-kn)*.52,u_(kn-an),.056,.034,.014,cloth('5a524c','3a3436',seed=sd_),seg=16)); F.bx('shin'+k,lambda p,kn=kn,an=an: su(cone(p,kn+(an-kn)*.4,an,.042,.030),ell(p,kn+(an-kn)*.55+A([0,.012,0]),(.040,.042,.07)),.02),(kn,an),.05,.0050,sk.p,240)
        wrap=paint('8f8570','5e5548',.95,extra=lambda c,col: mix(mix(col,col*.45,sst(.36,.5,np.abs(((c.P[:,2]+c.P[:,1]*.45+.25*c.P[:,0])/.021)%1-.5))),H('4a4634'),sst(.050,.0,c.P[:,2])*.7)); F.boot(k,-.10 if k=='R' else .10,wrap,paint('4a4034',None,.95),.94,.30,.047,.037,.150)
    P+=F.P; F.P=[]
    for k,sd_ in(('R',5),('L',8)):
        sh,el,wr=J['sh'+k],J['el'+k],J['wr'+k]; u=u_(wr-el); P.append(armP('slv'+k,[sh-u*.02,sh+(el-sh)*.5,el,el+(wr-el)*.30],[.050,.054,.050,.054],cloth(*SCK,seed=sd_),wr=((.6,4,.008,.09),),seg=14,nt=18,seed=sd_,up=(0,-1,0))); F.fore(k,sk.p,(.033,.0240))
        for i in range(3): P.append(ringP('wrp%s%d'%(k,i),el+(wr-el)*(.68+.11*i),u+A([0,.10*(-1)**i,.05]),.0295-.0014*i,.024,.004,cloth('8f8570','5e5548',seed=i),seg=12))
    P+=F.P; F.P=[]; hands(F,sk,None,P,.05); return P
def lute1(): return lute((0,0,0),np.eye(3),.92)
def lute0(): return lute((0,0,0),np.eye(3),.92,plain=True)
if __name__=='__main__':
    w=sys.argv[1]; r=int(sys.argv[2]); g=dict(bard=bard,ragged=ragged,lute1=lute1,lute0=lute0)[w]; bake2('bd_'+w,g(),r,ao=.18,floor=0. if w in('bard','ragged') else None,skin=w in('bard','ragged'))
