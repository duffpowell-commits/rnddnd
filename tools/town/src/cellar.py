"""The Cellar Door: every piece of the room under the flooded tavern. metres; the game shows them at 1.2 (one tile = 3.334 m = 4 units).
python3 cellar.py <piece> <res>. walls face -Y, pivot at the middle of the tile edge, floor level 0."""
from places import *
W_=3.334; HT=3.334; OAK=('5a4030','33261f'); WET='46563a'
def beam(name,a,b,w,d,col,seed=0,tris=0,nb=None,ch=.010,wob=None):
    """squared timber or board as eight clean sides and two caps: w, d are half sizes. few triangles, no ragged edges"""
    a,b=A(a,float),A(b,float); L=np.linalg.norm(b-a); T=(b-a)/L; R=aim(a,b,(0,1,0) if abs(T[1])<.9 else (0,0,1)); c_=min(ch,.35*min(w,d)); c=A([(-w+c_,-d),(w-c_,-d),(w,-d+c_),(w,d-c_),(w-c_,d),(-w+c_,d),(-w,d-c_),(-w,-d+c_),(-w+c_,-d)]); pe=np.append(0,np.cumsum(ln(np.diff(c,axis=0)))); pe/=pe[-1]
    nb=nb or max(1,int(L/.8)); e=.03; wb=.010*min(1,min(w,d)/.05) if wob is None else wob; ph=np.random.default_rng(seed).uniform(0,6.28,4)
    def f(s,t):
        s=s%1.; x=np.interp(s,pe,c[:,0]); y=np.interp(s,pe,c[:,1]); k=np.interp(t,[0,e,e*1.6,1-e*1.6,1-e,1],[0,1-c_/max(w,d),1,1,1-c_/max(w,d),0]); z=np.interp(t,[0,e,e*1.6,1-e*1.6,1-e,1],[0,0,min(c_,L*.1),L-min(c_,L*.1),L,L]); q=z/L*6.; return a+np.stack([x*k+wb*np.sin(q+ph[0]),y*k+wb*np.sin(q*.8+ph[1]),z],1)@R.T
    p=SP(name,f,0,0,col,closed=True,ss=pe,ts=np.concatenate([[0,e],np.linspace(e*1.6,1-e*1.6,nb+1),[1-e,1]])); p.ns=8; p.nt=nb+4; q,N=p.PN(A([.03,.5]),A([.5,.5])); m=a+T*(L/2); p.flip=1 if ((q-m)*N).sum()>0 else -1; return p
def board(name,c,h,col,yaw=0.,tilt=None,ax=0,seed=0,wob=.002,nb=1):
    """a board: h half sizes, long side ax"""
    R=rz(yaw)@(tilt if tilt is not None else np.eye(3)); v=np.zeros(3); v[ax]=h[ax]; c=A(c,float); o=[k for k in range(3) if k!=ax]; p=beam(name,c-R@v,c+R@v,.1,.1,col,seed)
    # aim() picks its own side axes, so measure them
    F=aim(c-R@v,c+R@v,(0,1,0) if abs((R@v/np.linalg.norm(v))[1])<.9 else (0,0,1)); u=abs(F[:,0]@R[:,o[0]])>.7; w,d=(h[o[0]],h[o[1]]) if u else (h[o[1]],h[o[0]]); return beam(name,c-R@v,c+R@v,w,d,col,seed,0,nb,min(.008,.4*min(w,d)),wob)
def turn(p,R,o):
    """turn and move a finished part"""
    o=A(o,float); g=p.col; p.col=lambda c: g(rot(c,o,R)); f=p.f
    if isinstance(p,SP): p.f=lambda a,b: f(a,b)@R.T+o; return p
    lo,hi=p.lo,p.hi; p.f=lambda q: f((q-o)@R); cs=A([[x,y,z] for x in(lo[0],hi[0]) for y in(lo[1],hi[1]) for z in(lo[2],hi[2])])@R.T+o; p.lo=cs.min(0); p.hi=cs.max(0); return p
def oak(seed=0,ax=2): return wood(OAK[0],ax,seed,OAK[1])
def wetoak(seed=0,ax=2,z=.45):
    d=damp(z,.9,WET); g=oak(seed,ax)
    def f(c): o=g(c); return dict(c=d(c,o['c']),r=o['r'],m=o['m'],e=o['e'])
    return f
def rope(name,pts,r=.016,seed=0): return tubeP(name,pts,[r]*len(pts),paint('9a8258','54452e',.95,seed=seed,extra=lambda c,col: col*(.62+.5*(.5+.5*np.sin(c.S[:,1]*len(pts)*14+c.S[:,0]*6.28)))[:,None]),7,2)
def wall(kind=0):
    sd=60+kind; n3=lambda u,v,f,s: fbm(np.stack([u,v,u*0+kind],1),f,4,s)
    big=lambda u,v: stones(u+9.,v,sd,.30,.36,.80,span=14.,jit=.22); br=lambda u,v: stones(u+9.,v,sd+9,.105,.22,.30,span=14.,jit=.06)
    nich=lambda u,v: np.where(v>1.95,np.sqrt((u-.10)**2+(v-1.95)**2)-.58,np.maximum(np.abs(u-.10)-.58,1.02-v)) if kind==2 else u*0+9.
    crk=lambda u,v: (np.abs(u-.18-.16*np.sin(v*2.1+.6)-.10*(fbm(np.stack([u*0,v,u*0],1),3.1,3,5)-.5)*2)-np.interp(v,[0,.5,1.4,2.2,2.9],[.21,.15,.075,.035,.0])) if kind==1 else u*0+9.
    def hg(u,v):
        lo=v<1.18+.34*(n3(u,v*0,1.6,8)-.5)*2; pl_=(~lo)&(n3(u,v,1.25,20)<.565); s=big(u,v); b=br(u,v); w=.4*(n3(u,v,5.,2)-.5)
        h=np.where(lo,.10+.050*sst(0,.035,s[0]+.012*w)+.030*s[1]+.012*w,np.where(pl_,.108+.016*w,.075+.020*sst(0,.013,b[0]+.006*w)+.012*b[1])); k=nich(u,v); vs=(k>0)&(k<.17); a=np.arctan2(v-1.95,u-.10); h=np.where(vs,.150+.012*np.sign(np.sin(np.where(v>1.95,a*9.,v*13.)))*0+.018*sst(0,.05,np.abs(((np.where(v>1.95,a*.75,v))/.21)%1-.5)*.21*2),h)
        c=crk(u,v); h=np.where(c<.10,h-.02*sst(.10,.0,c),h); h=np.where(c<0,-.16,h); return np.where(k<0,-.30,h),lo,pl_,s,b,k,c
    dp=damp(.66,1.,WET)
    def col(c,_):
        u,v=c.P[:,0],c.P[:,2]; h,lo,pl_,s,b,k,cr_=hg(u,v); nz1=fbm(c.P,11,3,3)
        st=mix(H('6c6a78'),H('4c4a5c'),s[1])*(.74+.5*nz1)[:,None]; st=mix(st,H('7c6a5c'),(s[1]>.74)*.55); st=mix(st,H('23202a'),sst(.022,.004,s[0]))
        bk=mix(H('8a5a4a'),H('5c4450'),b[1])*(.76+.45*nz1)[:,None]; bk=mix(bk,H('3a343c'),sst(.012,.003,b[0]))
        pw=mix(H('a4927a'),H('7c7268'),sst(.32,.68,fbm(c.P,2.1,4,4))); pw=mix(pw,H('565450'),sst(.50,.74,fbm(c.P*A([1.4,1,.20]),4,4,14))*.70); pw=mix(pw,H('4a4448'),sst(.0045,.001,np.abs(fbm(c.P,2.4,4,33)-.5))*.6*sst(.50,.60,fbm(c.P,1.7,3,77))); e=np.abs(n3(u,v,1.25,20)-.565); pw=mix(pw,H('c0ae90'),sst(.020,.004,e)*.45)
        o=np.where(lo[:,None],st,np.where(pl_[:,None],pw,bk)); o=np.where(((k>0)&(k<.17))[:,None],mix(H('8a8478'),H('5c5a62'),fbm(c.P,5,3,9))*(.82+.35*nz1)[:,None],o); o=np.where((k<=0)[:,None],mix(H('4a3c40'),H('2a2430'),fbm(c.P,6,3,3)),o); o=np.where((cr_<0)[:,None],H('1c1a22')*(.7+.6*nz1)[:,None],o)
        o=dp(c,o); return mix(o,H('6a7a4a'),sst(.60,.70,fbm(c.P*A([1,1,.8]),2.3,4,61))*sst(1.7,.5,v)*.55)
    P=[Part('wall',lambda p: np.maximum((-hg(p[:,0],p[:,2])[0]-p[:,1])*.62,p[:,1]-(.34 if kind!=2 else .46)),(-W_/2,-.22,0),(W_/2,.36 if kind!=2 else .48,HT),.0185,paint('ffffff',extra=col,r=.86,ao=.95,edge=.35),2000 if kind!=2 else 2400,None,.0025,.014)]
    if kind==2: P[0].round=.45      # the alcove's back wall is thin: too few triangles and it falls out
    P+=[beam('post',(-W_/2,-.14,-.02),(-W_/2+.02,-.13,HT-.1),.105,.10,wetoak(1+kind),kind,170),beam('tie',(-W_/2,-.17,HT-.11),(W_/2,-.17,HT-.11),.115,.12,oak(5+kind,0),kind+3,130),beam('brc',(-W_/2+.06,-.15,HT-.80),(-W_/2+.62,-.16,HT-.16),.060,.055,oak(8+kind),kind+5,90)]
    if kind==0: P+=[beam('sil',(-W_/2,-.13,.06),(W_/2,-.13,.05),.075,.055,wetoak(3,0),4,150)]
    if kind==1:
        for i,p in enumerate(clump(4,12)): i; P.append(shift(p,A([.18,-.10,.02]),A([.55,.42,.85])))
        for i,(x,z,r) in enumerate(((.36,.05,.10),(-.05,.04,.08),(.10,.03,.12),(.62,.03,.06))): P.append(rock('rk%d'%i,(x,-.20-.05*(i%2),z),(r,r*.8,r*.62),['6c6a78','8a5a4a','545264','7c6a5c'][i],i,150))
    if kind==2:
        cols=('3f6a4a','6a3a34','4a5a70','7a6a34','35504a','5a3048'); rg=np.random.default_rng(3)
        for j,(z,n) in enumerate(((1.02,6),(1.62,5))):
            if j: P.append(board('shf',(.10,.10,z-.02),(.56,.12,.020),oak(9,0)))
            for i in range(n):
                x=.10-.44+.88*(i+.5)/n+rg.uniform(-.03,.03); P+=bottle((x,.06+rg.uniform(-.03,.05),z),rg.uniform(.25,.36),rg.uniform(.038,.055),cols[(i+j*2)%6],'bt%d%d'%(j,i))
        P+=candle((.52,.0,1.62),.10,.022,'cn',seed=1)
    return P
def shift(p,o,s=None):
    """move (and squash) a sheet or tube made around the origin"""
    f=p.f; s=np.ones(3) if s is None else s; p.f=lambda a,b: f(a,b)*s+o; return p
def floor(kind=0):
    n3=lambda u,v,f,s: fbm(np.stack([u,v,u*0+kind],1),f,4,s); edge=lambda u,v: np.minimum(W_/2-np.abs(u),W_/2-np.abs(v))
    if kind==0:
        def hg(u,v): d,i,_a,_b,_c,_d=stones(u+W_/2,v+W_/2,7,.556,.50,1.05,span=8.,jit=.0); d=np.minimum(d,edge(u,v)+.006); return .030*sst(.0,.032,d+.010*(n3(u,v,5,2)-.5))-.014*i-.035*sst(.55,.72,n3(u,v,.8,3))*sst(0,.5,edge(u,v))-.012*(n3(u,v,3.,6)-.5),i,d
        def col(c):
            u,v=c.P[:,0],c.P[:,1]; h,i,d=hg(u,v); b=mix(H('74707a'),H('545064'),i)*(.74+.48*fbm(c.P,9,4,3))[:,None]; b=mix(b,H('84705c'),(i>.72)*.55); b=mix(b,H('211e28'),sst(.026,.006,d)); b=mix(b,H('4a5a34'),sst(.075,.015,d)*sst(.44,.60,n3(u,v,2.,9))*.85); wt=sst(-.004,-.026,c.P[:,2])*sst(.02,.06,d); b=mix(b,b*.45+H('1c2c30')*.35,wt); ck=sst(.004,.001,np.abs(fbm(c.P,1.9,4,55)-.5))*sst(.54,.62,n3(u,v,1.4,56)); b=mix(b,H('201c26'),ck*.8)
            return paint('ffffff',extra=lambda a,_: dict(c=b,r=.84-.52*wt),ao=.95,edge=.35)(c)
        return [ground('flr',lambda u,v: hg(u,v)[0],W_,col,1900,res=.0165)]
    def hg(u,v):          # planks half sunk in silt
        a=(u+W_/2)/.278; i=np.floor(a); e=(.5-np.abs(a%1-.5))*.278; id_=(np.sin(i*12.98+4)*43758.5)%1; cut=np.abs(v-(id_-.5)*2.2); e=np.minimum(e,cut+.0); pk=.022*sst(0,.010,e)+.016*(id_-.5)+.004*(fbm(np.stack([u*14,v*1.1,u*0+i],1),1.,4,2)-.5); si=.020+.075*(n3(u,v,1.3,5)-.55); return np.maximum(pk,np.where(edge(u,v)<.03,-1,si)),id_,e,si>pk
    def col(c):
        u,v=c.P[:,0],c.P[:,1]; h,i,e,s=hg(u,v); g=fbm(np.stack([u*30,v*2.2,u*0+np.floor((u+W_/2)/.278)],1),1.,4,3); b=mix(H('6a5240'),H('3e3230'),g)*(.80+.4*i)[:,None]; b=mix(b,H('17141a'),sst(.012,.002,e)); m=mix(H('564a40'),H('3c3a38'),fbm(c.P,6,4,3)); m=mix(m,H('4a5a34'),sst(.55,.68,n3(u,v,3.,19))*.5); b=np.where(s[:,None],m,b); return paint('ffffff',extra=lambda a,_: dict(c=b,r=np.where(s,.70,.86)),ao=.95,edge=.35)(c)
    return [ground('flr',lambda u,v: hg(u,v)[0],W_,col,1700,res=.0165)]
def grate():
    I=metal('3e4046','6a4028',.6,.5,.8,3); P=[pt('frm',lambda q: np.maximum(np.maximum(np.abs(q[:,0]),np.abs(q[:,1]))-.60,np.maximum(.47-np.maximum(np.abs(q[:,0]),np.abs(q[:,1])),np.abs(q[:,2])-.045)),(0,0,.0),(.61,.61,-.05,.05),.014,paint('5e5c6a','3c3a48',.9),420),pt('wtr',lambda q: box(q,(0,0,-.03),(.48,.48,.012),.002),(0,0,0),(.49,.49,-.05,.0),.02,lambda c: dict(c=mix(H('16262a'),H('2c4440'),fbm(c.P,5,3,3)),r=.12),12)]
    for i in range(7): x=-.42+.14*i; P.append(tubeP('b%d'%i,[(x,-.50,.028),(x+.004,0,.034),(x,.50,.028)],[.017]*3,I,6,3))
    for y in(-.20,.22): P.append(tubeP('cb',[(-.5,y,.016),(.5,y,.016)],[.014]*2,I,6,2))
    return P
def ceiling():
    P=[board('brd%d'%i,(-0,-W_/2+.278*(i+.5),.09+.008*((i*7)%3)),(W_/2,.137,.030),wood('54402f',0,i,'2c2224')) for i in range(12)]
    for i in range(3): y=(i-1)*W_/3; P.append(beam('jst%d'%i,(y,-W_/2,-.03),(y+.01,W_/2,-.02),.075,.085,oak(20+i,1),i,150))
    return P
def pillar(deco=False):
    P=[pt('foot',lambda q: np.minimum(box(q,(0,0,.13),(.33,.33,.15),.035),box(q,(0,0,.36),(.25,.25,.10),.03))-.016*(fbm(q,6,3,2)-.5),(0,0,0),(.36,.36,-.02,.48),.017,(lambda g: (lambda c: (lambda o: dict(c=damp(.40,1.,WET)(c,o['c']),r=o['r'],m=0,e=0))(g(c))))(paint('6c6a78','45435a',.9)),420),
       beam('post',(0,0,.42),(.015,.01,HT-.18),.155,.155,wetoak(31,2,.62),3,420),board('cap',(0,0,HT-.13),(.62,.12,.085),oak(33,0),nb=2),board('cp2',(0,0,HT-.26),(.30,.18,.055),oak(34,0))]
    for m in(-1,1): P.append(beam('br%d'%m,(m*.10,0,HT-.95),(m*.54,0,HT-.24),.062,.060,oak(35+m),m+2,140))
    for z in(.60,2.05): P.append(board('bnd%d'%int(z*10),(.004,.003,z),(.172,.172,.032),IRON(4),ax=2))
    if deco:
        P.append(rope('rp',[(np.sin(a)*.215,-np.cos(a)*.215,1.42+.030*a/6.28*2) for a in np.linspace(0,6.28*4.2,56)],.021)); P.append(rope('rpt',[(.05,-.215,1.45),(.07,-.235,1.25),(.055,-.23,1.02)],.019,2))
        for i,(a,z,s_,cl) in enumerate(((.15,1.86,.125,'e2d8cc'),(-1.45,1.72,.115,'b8a4b0'),(1.62,1.80,.12,'cfc0a8'))): R=rz(a); P+=halfmask(R@A([0,-.185,0])+A([0,0,z]),R@ry(.12*(-1)**i),s_,'mk%d'%i,cl)
    return P
def doorway(leaf=False):
    """frame stands across the tile; the leaf's pivot is its hinge"""
    if leaf:
        P=[]; w=.98
        for i in range(5): x=.10+.196*i; P.append(board('pk%d'%i,(x,0,1.13),(.094,.034,1.09-.012*(i%3)),wetoak(40+i,2,.38),ax=2,seed=i,nb=3,wob=.004))
        for z in(.42,1.78):
            for s_ in(-1,1): P.append(board('hg%d%d'%(int(z*10),s_),(.44,s_*.046,z),(.44,.009,.040),IRON(6),nb=2))
        for s_ in(-1,1): P.append(pt('rng%d'%s_,lambda q: np.minimum(tor(q,(0,0,-.07),.070,.013,1),ell(q,(0,0,0),(.034,.026,.034))),(.86,s_*.060,1.12),(.09,.035,-.16,.05),.008,IRON(7),200))
        return P
    P=[beam('jl',(-.63,0,0),(-.62,0,2.48),.125,.30,wetoak(44),1),beam('jr',(.63,0,0),(.63,0,2.48),.125,.30,wetoak(45),2),beam('ln',(-.88,0,2.44),(.88,0,2.42),.125,.31,oak(46,0),3),board('stp',(0,0,.02),(.52,.30,.040),paint('6c6a78','45435a',.8),nb=2)]
    # stone on both faces, the hole for the door left out
    def face(k):
        big=lambda u,v: stones(u+9.,v,77+k,.30,.34,.72,span=14.,jit=.2); hh=lambda u,v: .19+.045*sst(0,.035,big(u,v)[0])+.026*big(u,v)[1]
        def scol(c,_): u,v=c.P[:,0],c.P[:,2]; s=big(u,v); st=mix(H('6c6a78'),H('4c4a5c'),s[1])*(.74+.5*fbm(c.P,11,3,3))[:,None]; st=mix(st,H('7c6a5c'),(s[1]>.74)*.55); return damp(.66,1.,WET)(c,mix(st,H('23202a'),sst(.022,.004,s[0])))
        return Part('ston%d'%k,lambda p: np.maximum((-hh(p[:,0],p[:,2])-p[:,1])*.62,np.maximum(p[:,1]+.02,-np.maximum(np.abs(p[:,0])-.66,p[:,2]-2.50))),(-W_/2,-.30,0),(W_/2,.03,HT),.0185,paint('ffffff',extra=scol,r=.9,ao=.95,edge=.35),1300,None,.0025,.014)
    P+=[face(0),turn(face(1),rz(np.pi),(0,0,0))]
    for m in(-1,1): P+=[turn(p,rz(0 if m<0 else np.pi),(0,0,0)) for p in glassy(lantern((.0,-.42,2.62),1.5,'ln%d'%m,'3e4248','ffbe5a'))+[tubeP('hk%d'%m,[(0,-.30,2.88),(0,-.41,2.90),(0,-.42,2.82)],[.014,.011,.009],IRON(3),7,3)]]
    return P
def trunk(lid=False):
    BR=BRASS(3); w,d,h=.50,.30,.40; lt=leath('5a2e3a',seed=4)
    if lid:          # pivot at the back edge
        def arch(r,x0=w): return lambda s,t: (lambda a: np.stack([x0*(2*t-1),-d-d*r*np.cos(a),.02+.185*r*np.sin(a)**.8],1))(np.pi*np.clip(s,1e-4,1-1e-4))
        sh=SP('lid',arch(1.),10,2,lt,thick=.022); q_,N=sh.PN(A([.5]),A([.5]),1.); sh.flip=1 if N[0,2]>0 else -1; P=[sh]
        for m in(-1,1): e=SP('le%d'%m,lambda s,t,m=m: arch(.985)(s,t*0+.5+m*.49)*A([1,1,1])*np.stack([t*0+1,t*0+1,t],1)+np.stack([t*0,t*0,.0*t],1),10,2,lt); q_,N=e.PN(A([.5]),A([.5])); e.flip=1 if N[0,0]*m>0 else -1; P.append(e)
        for x in(-.34,0,.34): g=arch(1.055); e=SP('st%d'%int(x*100),lambda s,t,x=x: g(s,t)*A([.07,1,1])+A([x,0,0]),10,1,oak(50),thick=.014); q_,N=e.PN(A([.5]),A([.5]),1.); e.flip=1 if N[0,2]>0 else -1; P.append(e)
        P.append(board('lk',(0,-2*d-.022,.02),(.045,.010,.050),BR)); P.append(pt('lr',lambda q: tor(q,(0,0,0),.022,.006,1),(0,-2*d-.036,-.03),(.03,.01,-.03,.03),.006,BR,90)); return P
    B=[((0,-d+.012,h/2),(w,.012,h/2)),((0,d-.012,h/2),(w,.012,h/2)),((-w+.012,0,h/2),(.012,d,h/2)),((w-.012,0,h/2),(.012,d,h/2)),((0,0,.02),(w,d,.02))]; P=[board('bx%d'%i,c,e,lt,ax=0 if e[0]>.1 else 1,wob=0.) for i,(c,e) in enumerate(B)]
    for x in(-.34,0,.34):
        for sy in(-1,1): P.append(board('sl%d%d'%(int(x*100),sy),(x,sy*(d+.006),h/2),(.030,.010,h/2),oak(51),ax=2))
    for sx in(-1,1):
        for sy in(-1,1): P+=[board('cr%d%d%d'%(sx,sy,z>0),(sx*(w-.03),sy*(d-.03),.045 if z==0 else h-.045),(.042,.042,.045),BR,ax=2) for z in(0,1)]
    # the ball clothes inside: velvet, a ruff, a mask
    P.append(Part('vel',lambda p: (p[:,2]-(h-.10)-.045*np.sin(p[:,0]*13+p[:,1]*7)*np.cos(p[:,1]*11)-.02*np.sin(p[:,0]*31))*.6 if False else np.maximum((p[:,2]-(h-.10)-.045*np.sin(p[:,0]*13+p[:,1]*7)*np.cos(p[:,1]*11)-.02*np.sin(p[:,0]*31))*.6,box(p,(0,0,h/2),(w-.032,d-.032,h/2),.01)),(-w,-d,.12),(w,d,h),.012,cloth(*WINE,seed=3),420)); P.append(ruffP('rf',A([-.18,-.02,h-.02]),rx(.25),.05,.14,13,.012,cloth(*BONE,seed=4,weave=0),k=4,nt=2)); P+=halfmask((.18,-.04,h-.01),rz(.4)@rx(-1.25),.13,'mk','e2d8cc'); return P
def tokens():
    P=[]; rg=np.random.default_rng(2)
    for i in range(22): r=.034; a=rg.uniform(0,6.28); d=rg.uniform(0,.16); z=.006+.011*max(0,(5-int(d*34)))*rg.uniform(.2,1); P.append(pt('tk%d'%i,lambda q: cyl(q,(0,0,-.005),(0,0,.005),r,.002),(np.cos(a)*d,np.sin(a)*d,z),(r+.004,r+.004,-.01,.01),.0062,BRASS(i) if i%4 else paint('7c2230','4a1424',.4),36,0,rx(rg.uniform(-.4,.4))@ry(rg.uniform(-.4,.4))))
    return P
def wetbarrel(c,h=.95,r=.36,name='b',yaw=0.,lay=False):
    """a turned barrel: one clean surface with sunk ends, hoops that sit on it"""
    Rz=lambda z: r*(.84+.18*np.sin(np.clip(z/h,0,1)*np.pi)); zz=[0,.12,.32,.5,.68,.88,1]; pr=[(0.,.035),(Rz(0)-.030,.035),(Rz(0)-.026,0.)]+[(float(Rz(z*h)),z*h) for z in zz]+[(Rz(h)-.026,h),(Rz(h)-.030,h-.035),(0.,h-.035)]; pr=A(pr); tl=np.append(0,np.cumsum(ln(np.diff(pr,axis=0)))); tl/=tl[-1]; pr[0,0]=pr[-1,0]=1e-4
    st=lambda c_,col: (lambda a,rr: mix(mix(col*(.86+.28*((np.sin(np.floor(a*13)*12.98)*43758.5)%1))[:,None],H('1a1212'),sst(.455,.49,np.abs((a*13)%1-.5))*((c_.P[:,2]>.004)&(c_.P[:,2]<h-.004)&(rr>Rz(c_.P[:,2])-.02))),H('1a1212'),sst(.46,.49,np.abs((c_.P[:,0]/.125)%1-.5))*(rr<Rz(0)-.028)))(np.arctan2(c_.P[:,1],c_.P[:,0])/6.2832+.5,ln(c_.P[:,:2]))
    g=wood('6a4836',2,int(r*100)); e=wood('6a4836',0,3)
    def col(c_):
        o=g(c_); o2=e(c_); fl=(ln(c_.P[:,:2])<Rz(0)-.028)[:,None]; return dict(c=st(c_,np.where(fl,o2['c'],o['c'])),r=o['r'],m=0.,e=0.)
    def f(s,t): x=np.interp(t,tl,pr[:,0]); z=np.interp(t,tl,pr[:,1]); a=2*np.pi*s; return np.stack([x*np.cos(a),x*np.sin(a),z],1)
    p=SP(name,f,16,0,col,closed=True,ts=tl); p.nt=len(tl)-1; q,N=p.PN(A([.2]),A([.5])); p.flip=1 if (q*A([1,1,0])*N).sum()>0 else -1; P=[p]
    for i,z in enumerate((.09,.30,.70,.91)): P.append(ringP(name+'h%d'%i,(0,0,z*h),(0,0,1),float(Rz(z*h))+.006,.042,.010,metal('5a5650'),seg=16))
    R=rz(yaw)@(rx(np.pi/2) if lay else np.eye(3)); o=A(c,float)+(R@A([0,0,-h/2])+A([0,0,r*1.0]) if lay else 0); P=[turn(p,R,o) for p in P]
    for p in P: g_=p.col; p.col=(lambda g_: lambda c_: (lambda o_: dict(c=damp(.24,1.,WET)(c_,o_['c']),r=o_['r'],m=o_['m'],e=0.))(g_(c_)))(g_)
    return P
def box2(c,s,col,name,yaw=0.):
    """a crate of real boards"""
    a,b,h=s; R=rz(yaw); P=[board('in',(0,0,h),(a*.95,b*.95,h*.95),wood('2e2220',0,1),wob=0.)]; k=0
    for z in(.30,1.,1.70):
        for y in(-1,1): k+=1; P.append(board('a%d'%k,(0,y*b,h*z),(a,.012,h*.31),wood(col,0,k),seed=k))
        for x in(-1,1): k+=1; P.append(board('a%d'%k,(x*a,0,h*z),(.012,b,h*.31),wood(col,1,k),ax=1,seed=k))
    for i in range(3): k+=1; P.append(board('a%d'%k,(0,(i-1)*b*.66,2*h),(a,b*.31,.012),wood(col,0,k),seed=k))
    for x in(-1,1):
        for y in(-1,1): k+=1; P.append(board('a%d'%k,(x*(a-.02),y*(b+.016),h),(.034,.012,h),wood(col,2,k,'4a3428'),ax=2,seed=k))
    for p in P: p.name=name+p.name
    return [turn(p,R,c) for p in P]
def rot(c,o,R):
    d=type(c)(); d.__dict__.update(c.__dict__); d.P=(c.P-o)@R; d.N=c.N@R; return d
def barrels(): return wetbarrel((0,0,-.10),1.02,.38,'b',.3)+[board('ld',(.02,0,.90),(.03,.30,.015),oak(3,1),ax=1)]
def barrelstack(): return wetbarrel((-.33,0,0),.80,.29,'b1',.10,True)+wetbarrel((.33,.02,0),.80,.29,'b2',-.12,True)+wetbarrel((.0,.0,.47),.78,.28,'b3',.05,True)+[board('wg%d'%i,(x,0,.045),(.05,.30,.045),oak(i,1),ax=1) for i,x in enumerate((-.66,.66,0))]
def keg(): return wetbarrel((0,0,.16),.62,.24,'k',0.,True)+[beam('l%d%d'%(sx>0,sy>0),(sx*.22,sy*.20,0),(sx*.12,sy*.20,.24),.026,.026,oak(4),1,60) for sx in(-1,1) for sy in(-1,1)]+[tubeP('tap',[(0,-.30,.36),(0,-.40,.36),(0,-.42,.30)],[.018,.016,.013],BRASS(2),8,3),tubeP('tph',[(-.045,-.385,.395),(.045,-.385,.395)],[.010,.010],BRASS(2),6,2)]
def table():
    T=ry(-.20); P=[pt('top',lambda q: np.maximum(np.maximum(ln(q[:,:2]*A([1,1.0]))-.62,np.abs(q[:,2])-.032)+.004*sst(.44,.5,np.abs((q[:,1]/.16)%1-.5)),-(q[:,0]+q[:,1]*.35+.50+.05*np.sin(q[:,1]*17))),(0,0,.60),(.64,.64,-.05,.05),.016,oak(60,0),520,0,T),
        beam('leg',(-.02,0,.56),(.03,.01,.06),.055,.055,oak(61),1,140),beam('f1',(-.36,0,.05),(.36,0,.05),.05,.045,wetoak(62,0),2,90),beam('f2',(0,-.36,.05),(0,.36,.05),.05,.045,wetoak(63,1),3,90),beam('bl',(-.70,-.35,.04),(-.36,-.52,.07),.05,.045,oak(64),4,90)]
    rg=np.random.default_rng(4); up=lambda x,y,z=0.: A([0,0,.60])+T@A([x,y,.036+z])
    for i in range(7): x,y=rg.uniform(-.25,.42),rg.uniform(-.36,.36); P.append(pt('cd%d'%i,lambda q: box(q,(0,0,0),(.044,.064,.0025),.001),up(x,y,.003*i),(.05,.07,-.006,.006),.0058,paint('d9cdb8','a2937f',.8,extra=lambda c,col,i=i: mix(col,H(['7c2230','2f2a34'][i%2]),(fbm(c.P,60,2,i)>.62)*.8)),14,rg.uniform(0,3),T))
    P+=candle(up(.18,.10),.09,.024,'cn',seed=2); P+=bottle(up(-.05,-.18),.30,.045,'3f6a4a','bt'); return P
def stool(): return [pt('st',lambda q: np.maximum(ln(q[:,:2])-.21,np.abs(q[:,2])-.026),(0,0,.46),(.22,.22,-.03,.03),.013,oak(70,0),180)]+[beam('l%d'%i,(np.cos(a)*.10,np.sin(a)*.10,.44),(np.cos(a)*.19,np.sin(a)*.19,0),.025,.025,oak(71+i),i,60) for i,a in enumerate((.3,2.4,4.5))]
def crates():
    P=box2((0,0,0),(.42,.36,.30),'7a5c42','c1',.08)+box2((-.06,.03,.615),(.32,.28,.21),'866448','c2',-.22); hb=lambda c,r,h,cl,n,s: [pt(n,lambda q: np.minimum(cyl(q,(0,0,0),(0,0,h),r,.01),cyl(q,(0,0,h*.72),(0,0,h+.012),r+.014,.008)),c,(r+.02,r+.02,0,h+.02),.013,cloth(*cl,seed=s,weave=0,extra=lambda cc,col: mix(col,H('b8a070'),(np.abs(np.sin(np.arctan2(cc.P[:,1]-c[1],cc.P[:,0]-c[0])*7))<.18)*.5)),260),ringP(n+'rb',A(c)+A([0,0,h*.40]),(0,0,1),r+.004,.045,.004,cloth(*WINE,seed=s,weave=0),seg=18)]
    return P+hb((-.10,.0,1.045),.24,.20,PLUM,'hb1',1)+hb((.62,-.10,0),.27,.26,('6a6a48','3a4030'),'hb2',2)
def shelves():
    P=[beam('p%d%d'%(sx>0,sy>0),(sx*.78,sy*.17-.02,0),(sx*.78,sy*.17-.02,2.1),.040,.034,wetoak(80+sx),1,90) for sx in(-1,1) for sy in(-1,1)]; rg=np.random.default_rng(8); cols=('3f6a4a','6a3a34','4a5a70','7a6a34','35504a','5a3048','8a8478')
    for j,z in enumerate((.30,.88,1.44,1.98)):
        P.append(board('sh%d'%j,(0,-.02,z),(.82,.22,.024),oak(84+j,0),0,ry(.02*(-1)**j),nb=2,wob=.004))
        if j==3: continue
        x=-.68
        while x<.66:
            k=rg.random(); 
            if k<.55: P+=bottle((x,-.04+rg.uniform(-.06,.05),z+.024),rg.uniform(.22,.36),rg.uniform(.036,.050),cols[rg.integers(6)],'b%d%d'%(j,int(x*100))); x+=.13
            elif k<.80: h=rg.uniform(.14,.24); r=rg.uniform(.065,.09); P.append(pt('jr%d%d'%(j,int(x*100)),lambda q: np.minimum(cyl(q,(0,0,0),(0,0,h),r,.02),cyl(q,(0,0,h),(0,0,h+.03),r*.8,.006)),(x+.04,-.03,z+.024),(r+.01,r+.01,0,h+.04),.010,paint(['9a8a70','6a7a72','7a4a3a'][rg.integers(3)],None,.35),130)); x+=.21
            else: P+=book((x+.05,-.02,z+.026),(.075,.10,.028),['7a2f2a','4a5a4c','57304a'][rg.integers(3)],rg.uniform(-.2,.2),'bk%d%d'%(j,int(x*100))); x+=.22
    return P
def rubble():
    rg=np.random.default_rng(5); P=[]
    for i in range(13): a=rg.uniform(0,6.28); d=rg.uniform(0,.62)**1.0; s=rg.uniform(.09,.22)*(1.25-d*.8); P.append(rock('r%d'%i,(np.cos(a)*d,np.sin(a)*d*.7,s*.35+max(0,.26-d*.6)),(s*1.2,s,s*.75),['6c6a78','8a5a4a','545264','7c6a5c','5c4450'][i%5],i,150,damp(.12,1.,WET)))
    P+=[beam('bm',(-.75,.12,.06),(.55,-.10,.72),.085,.075,oak(90),2,150)]; 
    for i,p in enumerate(clump(9,9)): P.append(shift(p,A([.35,.20,0]),A([.6,.6,.62])))
    return P
def stairs():
    N=8; run,rise=.30,.24; P=[]
    for i in range(N): P.append(board('s%d'%i,(0,run*(i+.5),rise*(i+1)/2),(.86,run*.5+.02,rise*(i+1)/2),(lambda g: lambda c: (lambda o: dict(c=damp(.40,1.,WET)(c,o['c']),r=o['r'],m=0,e=0))(g(c)))(paint('74707a','4c4a5c',.82,seed=i,extra=lambda c,col: col*(.80+.4*fbm(c.P,7,3,2))[:,None])),nb=3,wob=.006))
    for m in(-1,1): P.append(beam('rl%d'%m,(m*.93,-.02,.86),(m*.93,run*N,.86+rise*N),.040,.045,oak(95+m),1,90)); P+=[beam('bp%d%d'%(m,j),(m*.93,run*(j+.3),rise*j*.98),(m*.93,run*(j+.3),.84+rise*(j+.3)),.040,.040,oak(97+j),j,70) for j in(0,3,6)]
    return P
def banner():
    def ex(c_,col):
        x,z=c_.P[:,0],c_.P[:,2]-1.55; col=mix(col,H('c0a868'),sst(.012,.004,np.abs(np.abs(x)-.34))*.8); r=np.sqrt(x*x+(z-.05)**2); col=mix(col,H('d9cdb8'),sst(.010,.0,np.maximum(np.sqrt((np.abs(x)-.10)**2/1.6+(z-.05)**2)-.085,-(np.sqrt((np.abs(x)-.095)**2/1.8+(z-.055)**2)-.034)))*.9); col=mix(col,H('c0a868'),sst(.006,.0,np.abs(r-.27)-.006)*.7); col=mix(col,H('742031'),.55*(np.abs(np.abs(x)-.34)>.012)*(ln(col-H('d9cdb8'))>.12)*(ln(col-H('c0a868'))>.12)); return mix(col,col*.45+H(WET)*.12,sst(.60,.70,fbm(c_.P*A([1,1,.5]),2.2,4,3))*.7)
    return [pt('bnr',lambda q: np.maximum(np.maximum(np.abs(q[:,1]-.022*np.sin(q[:,0]*11+q[:,2]*3)*sst(0,-.7,q[:,2]))-.008,np.abs(q[:,0])-.42),np.maximum(q[:,2],-q[:,2]-1.55-.16*np.abs(np.sin(q[:,0]*7.4+1))-.10*(fbm(q*A([9,0,0]),1.,2,3)-.5))),(0,-.16,2.55),(.44,.05,-1.85,.01),.0135,cloth(*WINE,seed=5,extra=ex),760),tubeP('rod',[(-.50,-.16,2.56),(0,-.16,2.57),(.50,-.16,2.56)],[.020]*3,oak(3,0),8,3)]+[pt('fn%d'%m,lambda q: ell(q,(0,0,0),(.045,.036,.036)),(m*.52,-.16,2.56),(.05,.04,-.04,.04),.010,BRASS(2),70) for m in(-1,1)]
def curtain():
    def cur(s,t): x=(s-.5)*np.interp(t,[0,.5,1],[1.7,1.55,1.75]); tear=.62*np.exp(-((s-.68)/.10)**2)+.22*np.abs(np.sin(s*13)); return np.stack([x,-.16-.050*np.sin(s*36+t*2)*(.5+.5*t)-.016*np.sin(s*71+t*5),2.62-(2.05-tear)*t],1)
    p=SP('cur',cur,48,12,cloth('6e1f2f','34101c',seed=3,extra=lambda c_,col: mix(mix(col,H('641c2b')*(.75+.35*np.sin(c_.S[:,0]*36+c_.S[:,1]*2)**2)[:,None],.6),col*.5+H(WET)*.15,sst(.75,1.,c_.S[:,1])*.8)),thick=.012); q_,N=p.PN(A([.5]),A([.3]),1.); p.flip=1 if N[0,1]<0 else -1
    return [p,tubeP('rod',[(-.98,-.16,2.64),(0,-.17,2.62),(.98,-.16,2.64)],[.024]*3,IRON(2),8,3)]+[ringP('rg%d'%i,(-.80+.32*i,-.16,2.63),(1,0,0),.036,.012,.006,BRASS(i),seg=10) for i in range(6)]
def walllamp(): return [tubeP('arm',[(0,0,.42),(0,-.10,.50),(0,-.28,.52),(0,-.36,.46),(0,-.36,.40)],[.022,.018,.016,.013,.010],IRON(1),8,4),tubeP('crl',[(0,-.02,.24),(0,-.16,.30),(0,-.22,.42),(0,-.15,.46)],[.013,.011,.010,.005],IRON(1),7,4),board('plt',(0,-.012,.34),(.055,.012,.17),IRON(2),ax=2)]+glassy(lantern((0,-.36,.16),1.75,'ln','3e4248','ffbe5a'))
def candles(): return [pt('pl',lambda q: np.maximum(cyl(q,(0,0,0),(0,0,.022),.10,.006),-cyl(q,(0,0,.010),(0,0,.05),.085,.004)),(0,0,0),(.11,.11,0,.03),.0075,IRON(3),200)]+candle((0,0,.012),.20,.034,'c1',seed=1)+candle((.055,.03,.012),.10,.024,'c2',seed=3)
def lutecase():
    f=lambda q: np.maximum(su(ell(q*A([1,1,0])+A([0,0,0]),(-.18,0,0),(.33,.21,9)),box(q,(.38,0,0),(.32,.060,9),.03),.10),np.abs(q[:,2])-.085); return [pt('cs',lambda q: f(q)-.012*0,(0,0,.09),(.72,.23,-.09,.09),.0135,leath('4a3438',seed=9),520),pt('bd',lambda q: np.maximum(f(q)-.012,np.abs(q[:,2])-.014),(0,0,.09),(.75,.26,-.02,.02),.0095,BRASS(4),260),pt('hl',lambda q: tor(q,(0,0,0),.055,.010,1),(.02,-.215,.09),(.07,.02,-.07,.07),.0085,leath('3a241c'),110)]
def oars():
    P=[]
    for m in(-1,1): R=ry(m*.72); a=R@A([0,0,-.95])+A([0,-.17-.02*m,0]); b=R@A([0,0,.75])+A([0,-.17-.02*m,0]); P.append(tubeP('sh%d'%m,[a,(a+b)/2,b],[.020,.024,.022],oak(100+m),8,4)); P.append(pt('bl%d'%m,lambda q: np.maximum(ell(q,(0,0,0),(.095,.022,.34)),-q[:,2]-.30),b+R@A([0,0,.20]),(.10,.03,-.32,.35),.012,wood('7a4a44',2,3,'4a2a30'),200,0,R))
    def anchor(c,_):
        x,z=c.P[:,0],c.P[:,2]; b=mix(H('3c5250'),H('26363a'),fbm(c.P*A([2,1,14]),3,3,3)); b=mix(b,H('c0a868'),sst(.010,.002,np.abs(np.sqrt((x/1.25)**2+z*z)-.225)))
        shaft=np.maximum(np.abs(x)-.012,np.abs(z)-.13); arc=np.maximum(np.abs(np.sqrt(x*x+(z+.03)**2)-.10)-.012,z+.03); ring=np.abs(np.sqrt(x*x+(z-.155)**2)-.026)-.008; bar=np.maximum(np.abs(z-.085)-.010,np.abs(x)-.055); return mix(b,H('d9cdb8'),sst(.006,.0,np.min([shaft,arc,ring,bar],0)))
    P.append(pt('sg',lambda q: np.maximum(np.maximum(np.sqrt((q[:,0]/1.25)**2+q[:,2]**2)-.27,np.abs(q[:,1])-.022),-q[:,2]-.22),(0,-.235,0),(.36,.03,-.28,.28),.0135,paint('ffffff',None,.8,extra=anchor),340)); return P
def keyring(): return [tubeP('nl',[(0,.03,.10),(0,-.06,.10),(0,-.07,.13)],[.010,.009,.007],IRON(1),6,2),pt('rg',lambda q: tor(q,(0,0,0),.085,.008,1),(0,-.055,.015),(.10,.02,-.10,.10),.0062,IRON(2),260)]+[p for i,a in enumerate((-.35,.0,.38)) for p in key_('k%d'%i,A([np.sin(a)*.085,-.060-.008*i,.015-np.cos(a)*.085]),ry(-a*.6),.17+.03*(i==1),BRASS(i) if i!=1 else IRON(5))]
def key_(n,o,R,L,col): q=lambda p: (p-o)@R; f=lambda p: (lambda k: np.min([tor(k,(0,0,-.022),.022,.0055,1),cyl(k,(0,0,-.044),(0,0,-L),.0060,.001),box(k,(.018,0,-L+.012),(.016,.004,.008),.001),box(k,(.014,0,-L+.036),(.012,.004,.006),.001)],0))(q(p)); return [Part(n,f,o+A([-.09,-.03,-L-.03]),o+A([.09,.03,.03]),.0046,col,170)]
def glassy(P):
    for p in P:
        if p.name.endswith('g'): p.tris=140; p.res*=.6
    return P
def handlantern(): return lantern((0,0,0),1.0,'ln','4b4238','ffbe5a')+[pt('bl',lambda q: np.maximum(tor(q,(0,0,0),.058,.0065,1),-q[:,2]-.01),(0,0,.118),(.07,.012,-.02,.07),.0045,IRON(2),160)]
PC2=dict(handlantern=handlantern,wall0=lambda: wall(0),wall1=lambda: wall(1),wall2=lambda: wall(2),floor0=lambda: floor(0),floor1=lambda: floor(1),grate=grate,ceiling=ceiling,pillar0=pillar,pillar1=lambda: pillar(True),doorway=doorway,door=lambda: doorway(True),trunk=trunk,trunk_lid=lambda: trunk(True),tokens=tokens,barrels=barrels,barrelstack=barrelstack,keg=keg,table=table,stool=stool,crates=crates,shelves=shelves,rubble=rubble,stairs=stairs,banner=banner,curtain=curtain,lamp=walllamp,candles=candles,lutecase=lutecase,oars=oars,keyring=keyring)
AO=dict(trunk_lid=.03,wall0=.35,wall1=.35,wall2=.35,floor0=.15,floor1=.15,ceiling=.35,doorway=.35)
FL=('trunk','barrels','barrelstack','keg','table','stool','crates','shelves','rubble','stairs','tokens','candles','lutecase','pillar0','pillar1')
if __name__=='__main__':
    w=sys.argv[1]; bake2('c_'+w,PC2[w](),int(sys.argv[2]),ao=AO.get(w,.22),floor=0. if w in FL else None,rays=int(os.environ.get('RAYS',64)))
