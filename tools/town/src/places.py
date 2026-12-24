"""Two places: a lamplit street going under, and the hall where the ball goes on."""
from hero import *
import core
def warp(name,fn):           # bend a finished piece (crooked houses)
    f=open(core.OUT+name+'.bin','rb').read(); nv,nf=np.frombuffer(f,'i4',2); V=np.frombuffer(f,'f4',nv*3,8).reshape(-1,3).copy(); Z=np.stack([V[:,0],-V[:,2],V[:,1]],1); Z=fn(Z); V=np.stack([Z[:,0],Z[:,2],-Z[:,1]],1).astype('f4'); open(core.OUT+name+'.bin','wb').write(f[:8]+V.tobytes()+f[8+nv*12:])
TB=('4e3a30','2e2224')
def timber(seed,ax=2): return wood(TB[0],ax,seed,TB[1])
def damp(z0,amt=1.,c='4a5a38'):           # rising damp and algae
    def f(c_,col): k=sst(z0+.18,z0-.25,c_.P[:,2]+.30*(fbm(c_.P,3.1,4,3)-.5))*amt; col=mix(col,col*.5+H(c)*.18,k); return mix(col,H(c),np.exp(-((c_.P[:,2]+.30*(fbm(c_.P,3.1,4,3)-.5)-z0)/.05)**2)*.45*amt)
    return f
def windowP(name,c,w,h,glow=('ffcf7a','d9702a'),e=.75,yaw=0.,tilt=0.,box_=False,shut=None,seed=0):
    c=A(c,float); T=ry(tilt); P=[]; fr=lambda q: np.min([np.maximum(np.maximum(np.abs(np.abs(q[:,0])-w)-.030,np.abs(q[:,2])-h-.03),np.abs(q[:,1])-.045),np.maximum(np.maximum(np.abs(np.abs(q[:,2])-h)-.030,np.abs(q[:,0])-w-.03),np.abs(q[:,1])-.050),box(q,(0,0,0),(.014,.026,h),.003),box(q,(0,0,h*.18),(w,.026,.013),.003),box(q,(0,-.03,-h-.045),(w+.07,.080,.024),.006),box(q,(0,-.02,h+.05),(w+.06,.060,.026),.006)],0)
    P.append(pt(name,fr,c,(w+.09,.13,-h-.09,h+.10),.0125,timber(seed+3),620,yaw,T))
    def pane(cc):
        q=(cc.P-c)@(rz(yaw)@T); a=np.abs(((q[:,0]+q[:,2])/.105)%1-.5); b=np.abs(((q[:,0]-q[:,2])/.105)%1-.5); ld=np.maximum(a,b); cell=np.sin(np.floor((q[:,0]+q[:,2])/.105)*12.9+np.floor((q[:,0]-q[:,2])/.105)*78.2+seed)*43758.5; cell=cell%1; r=np.sqrt((q[:,0]/w)**2+((q[:,2]+h*.25)/h)**2); col=mix(np.tile(H(glow[0]),(cc.n,1)),H(glow[1]),sst(.15,1.15,r)); col=col*(.72+.42*cell)[:,None]; cur=sst(w*.52,w*.60,np.abs(q[:,0])+.02*np.sin(q[:,2]*30))*(q[:,2]>-h*.7); col=mix(col,col*H('b0605a'),cur*.8); col=mix(col,H('2a1a18'),sst(.438,.462,ld)); return dict(c=col,r=.3,e=e*(1-.95*sst(.43,.46,ld))*(1-.35*cur))
    P.append(pt(name+'g',lambda q: box(q,(0,-.016,0),(w-.01,.010,h-.01),.002),c,(w,.04,-h,h),.012,pane,24,yaw,T))
    if shut:
        for m in(-1,1): g=.55 if m<0 else .25; o=c+rz(yaw)@A([m*(w+.035),-.055,0]); P.append(pt(name+'s%d'%(m+1),lambda q,m=m: np.min([box(q,(m*w*(.17+.33*i),0,0),(w*.155,.013,h*.98),.004) for i in range(3)]+[box(q,(m*w*.5,-.016,z),(w*.48,.010,.030),.004) for z in(-h*.6,h*.6)],0),o,(w*1.05,.035,-h,h),.0140,wood(shut,2,seed+5),420,yaw+m*g*.9))
    return P
def house(kind=1,W=2.3):
    P=[]; k2=kind==2; pl1,pl2=(('b3a083','8c8070'),('93a08c','6c7a70'))[kind-1]; st=lambda u,v: stones(u,v,40+kind,.13,.20,.36,jit=.15)
    hole=lambda u,v: fbm(np.stack([u,v,u*0+kind],1),1.7,4,20+kind)
    def hg(u,v):
        b=(v<.62+.30*(fbm(np.stack([u,v*0,u*0+kind],1),2.2,3,8)-.5)*2)|(hole(u,v)>.665); w_=.5*(fbm(np.stack([u,v,u*0],1),2.4,3,2)-.5); s=st(u,v); return np.where(b,.012+.022*sst(0,.016,s[0]+.008*(fbm(np.stack([u,v,u*0],1),16,2,3)-.5))+.012*s[1],.044+.018*w_),b,s
    dp=damp(.62)
    def wc(c,_):
        u,v=c.P[:,0],c.P[:,2]; h,b,s=hg(u,v); br=mix(H('7a5a52'),H('545060'),s[1])*(.80+.4*fbm(c.P,12,3,3))[:,None]; br=mix(br,H('38343e'),sst(.012,.002,s[0])); pl_=mix(H(pl1),H(pl2),sst(.35,.65,fbm(c.P,2.2,4,4))); pl_=mix(pl_,H('5c5a56'),sst(.52,.74,fbm(c.P*A([1,1,.22]),4,4,14))*.65); pl_=mix(pl_,H('4a4448'),sst(.004,.001,np.abs(fbm(c.P,2.6,4,33)-.5))*.55*sst(.50,.60,fbm(c.P,1.9,3,77))); return dp(c,np.where(b[:,None],br,pl_))
    H1=2.15; H2_=3.95; P.append(slab('low',lambda u,v: hg(u,v)[0],W,0,H1+.1,paint('ffffff',extra=wc,r=.93,ao=.9,edge=.3),2600,res=.016)); jy=.24
    up_=slab('upp',lambda u,v: hg(u,v+3.)[0],W+.10,H1,H2_,None,2000,res=.018); f0=up_.f; P.append(Part('upp',lambda p: f0(p+A([0,jy,0])),up_.lo-A([0,jy,0]),up_.hi-A([0,jy,0]),.018,paint('ffffff',extra=lambda c,_: (lambda u,v,h: (lambda pl_: np.where((hole(u,v+3.)>.665)[:,None],mix(mix(H('7a5a52'),H('545060'),h[2][1]),H('38343e'),sst(.012,.002,h[2][0])),pl_))(mix(mix(mix(H(pl1),H(pl2),sst(.35,.65,fbm(c.P,2.2,4,9))),H('5c5a56'),sst(.50,.74,fbm(c.P*A([1,1,.22]),4,4,17))*.65),H('4a4448'),sst(.004,.001,np.abs(fbm(c.P,2.6,4,35)-.5))*.55*sst(.50,.60,fbm(c.P,1.9,3,78))[:])))(c.P[:,0],c.P[:,2],hg(c.P[:,0],c.P[:,2]+3.)),r=.93,ao=.9,edge=.3),2000,None,.0025,.014))
    # side returns so the ends aren't paper
    for m in(-1,1): P.append(Part('ret%d'%(m+1),lambda p,m=m: np.minimum(box(p,(m*(W/2-.03),.55,H1/2),(.05,.60,H1/2),.01),box(p,(m*(W/2+.02),.45,(H1+H2_)/2),(.05,.70,(H2_-H1)/2),.01)),(min(m*(W/2-.1),m*(W/2+.1)),-.30,0),(max(m*(W/2-.1),m*(W/2+.1)),1.2,H2_+.02),.030,paint('ffffff',extra=lambda c,_: dp(c,mix(H(pl1)*.9,H(pl2)*.8,sst(.35,.65,fbm(c.P,2.2,4,4)))),r=.93),160))
    T=timber(1); X=timber(2,0); a=W/2
    B=[((-a+.05,-.05,0),(-a+.04,-.05,H1),.085,.055,T),((a-.05,-.05,0),(a-.03,-.05,H1),.085,.055,T),((-a-.04,-.05,1.02),(a+.04,-.05,1.05),.060,.045,X),((-a-.10,-.02-jy*.5,H1+.02),(a+.10,-.02-jy*.5,H1-.02),.10,jy*.62,X),((-a,-jy-.05,H1+.16),(-a,-jy-.05,H2_),.075,.05,T),((a,-jy-.05,H1+.16),(a,-jy-.05,H2_),.075,.05,T),((-a-.06,-jy-.05,H2_-.06),(a+.06,-jy-.05,H2_-.02),.085,.055,X),((-a,-jy-.05,H1+.98),(a,-jy-.05,H1+1.0),.055,.042,X)]
    if not k2: B+=[((-.30,-jy-.045,H1+.16),(-.34,-jy-.045,H2_-.1),.055,.042,T),((-a+.05,-jy-.04,H1+.18),(-.36,-jy-.04,H1+.95),.050,.036,T),((a-.06,-jy-.04,H1+1.02),(a-.55,-jy-.04,H2_-.1),.050,.036,T),((.16,-.045,1.08),(.14,-.045,H1-.08),.055,.042,T)]
    else: B+=[((.28,-jy-.045,H1+.16),(.30,-jy-.045,H2_-.1),.055,.042,T),((-a+.05,-jy-.04,H1+1.02),(-a+.60,-jy-.04,H2_-.1),.050,.036,T),((a-.05,-jy-.04,H1+.18),(.36,-jy-.04,H1+.95),.050,.036,T)]
    for i in range(5): x=-a+.12+i*(W-.24)/4; B.append(((x,-.02,H1-.12),(x,-jy-.10,H1-.10),.050,.050,timber(i,1)))
    P+=[beam('bm%d'%i,p,q,w*.62,d*.8,c,i,130) for i,(p,q,w,d,c) in enumerate(B)]
    if not k2:
        P+=windowP('w1',(.60,-.055,1.55),.24,.30,shut='5a6a5c',tilt=.03,seed=1); P+=windowP('w2',(-.72,-jy-.055,H1+1.36),.21,.27,tilt=-.05,seed=2); P+=windowP('w3',(.42,-jy-.055,H1+1.34),.23,.30,tilt=.04,shut='6a4038',seed=3); dx=-.52
    else:
        P+=windowP('w1',(-.55,-.055,1.52),.30,.34,tilt=-.03,seed=4); P+=windowP('w2',(-.42,-jy-.055,H1+1.36),.26,.30,tilt=.05,shut='4c5c66',seed=5); P+=windowP('w3',(.72,-jy-.055,H1+1.40),.17,.22,glow=('9fb0a0','4a5a5a'),e=.18,tilt=-.05,seed=6); dx=.50
    P+=[pt('door',lambda q: np.min([box(q,(x,0,.90),(.115,.026,.88),.008) for x in(-.235,0,.235)]+[box(q,(0,-.03,z),(.35,.014,.055),.006) for z in(.36,1.40)]+[tor(q-A([.24,-.05,.92]),(0,0,0),.035,.008,1)],0),(dx,-.03,.02),(.39,.09,0,1.82),.0150,wood(('5a3038','3c5250')[k2],2,6,None),900),pt('dfr',lambda q: np.min([box(q,(x,0,.93),(.050,.060,.95),.012) for x in(-.42,.42)]+[box(q,(0,-.01,1.89),(.52,.075,.060),.014),box(q,(0,-.12,.0),(.46,.16,.06),.02)],0),(dx,-.03,.0),(.54,.29,-.02,1.98),.0130,timber(5),520)]
    # roof: rows of split shingles, sagging in the middle
    N_=11; ov=.34
    def rf(s,t):
        x=(s-.5)*(W+.50); sag=.10*np.sin(s*np.pi)*(1-.3*t); r_=np.clip(t,0,.9999)*N_; fr_=r_%1; lift_=.035*(1-fr_)+.012*np.sin(np.floor(r_)*7.1+np.floor(s*17+.5*(np.floor(r_)%2))*3.7); y=-jy-ov+t*1.32; z=H2_-.13+t*1.95+t*t*.25-sag; n_=A([0,-.83,.56]); return np.stack([x,y+n_[1]*lift_,z+n_[2]*lift_],1)
    tt=np.unique(np.concatenate([[i/N_,(i+.93)/N_] for i in range(N_)]+[[1.]]))
    def rc(c,col):
        s,t=c.S[:,0],c.S[:,1]; r_=np.floor(np.clip(t,0,.9999)*N_); u=s*17+.5*(r_%2); i=np.floor(u); id_=(np.sin(i*12.98+r_*78.2)*43758.5)%1; e=np.abs(u%1-.5); col=mix(H('5a4a58'),H('3c3a4c'),id_)*(.75+.5*fbm(c.P*A([1,.3,.3]),18,3,3))[:,None]; col=mix(col,H('1c1a24'),sst(.44,.49,e)); col=mix(col,col*.5,sst(.12,.0,(t*N_)%1)*.6); return mix(col,H('55683c'),sst(.54,.68,fbm(c.P,2.6,4,6)+.10*(.5-t))*.8)
    P.append(SP('roof',rf,34,0,paint('ffffff',extra=rc,r=.85,ao=.9),thick=.05,ts=tt)); q,N=P[-1].PN(A([.5]),A([.52]),1.); P[-1].flip=1 if N[0,2]>0 else -1
    P.append(pt('chm',lambda q: np.minimum(box(q,(0,0,.55),(.17,.17,.60),.02),box(q,(0,0,1.17),(.21,.21,.05),.015))-.006*(fbm(q,18,2,3)-.5),(.55*(1 if not k2 else -1),.40,H2_+.70),(.24,.24,-.05,1.25),.020,paint('5e4c50','40363e',.95),300))
    if k2:       # shop sign
        P.append(Part('brk',lambda p: np.min([chain(p,[(-.05,-.05,2.02),(-.05,-.62,2.06),(-.05,-.68,2.02)],[.014,.013,.010],.01),chain(p,[(-.05,-.05,1.84),(-.05,-.25,1.95),(-.05,-.36,2.05)],[.011,.010,.010],.01)],0),(-.10,-.72,1.8),(.0,-.0,2.1),.0075,IRON(2),300)); P.append(pt('sgn',lambda q: np.maximum(np.maximum(np.sqrt(q[:,1]**2+q[:,2]**2)-.20,np.abs(q[:,0])-.016),-q[:,2]-.17),(-.05,-.42,1.80),(.03,.21,-.21,.21),.0090,lambda c: paint('6a4030',None,.7,extra=lambda cc,col: (lambda y,z: mix(mix(col,H('b08a4c'),sst(.012,.004,np.abs(np.sqrt(y*y+z*z)-.172))),H('d8cdb4'),sst(.006,-.002,np.maximum(np.sqrt((y/.13)**2+((z-.0)/.075)**2)-1,-np.minimum(np.sqrt(((np.abs(y)-.055)/.032)**2+((z-.0)/.028)**2)-1,9))*.07)))(cc.P[:,1]+.42,cc.P[:,2]-1.80))(c),260))
    return P
def lane(W=3.2):
    hh=lambda u,v: fbm(np.stack([u,v,u*0],1),.9,3,41)-.5
    def hg(u,v): d1,d2,i=wor(np.stack([u,v*1.12,u*0+.5],1),5.2,17); return .042*np.sqrt(np.clip((d2-d1)*1.8,0,1))-.030+.014*i+.10*hh(u,v)-.030*sst(.75,1.4,np.abs(u)),i,d2-d1
    def col(c): h,i,e=hg(c.P[:,0],c.P[:,1]); b=mix(H('6a6a74'),H('4a4c58'),i)*(.78+.42*fbm(c.P,11,3,3))[:,None]; b=mix(b,H('7a675c'),(i>.78)*.6); b=mix(b,H('23222c'),sst(.20,.03,e)); b=mix(b,H('4a5a34'),sst(.24,.06,e)*sst(.42,.60,fbm(c.P,2.3,3,9))*.85); wt=sst(.52,.64,fbm(c.P,1.3,3,71))*sst(.03,.20,e); return paint('ffffff',extra=lambda a,_: dict(c=b*(1-.30*wt)[:,None],r=.86-.42*wt),ao=.95,edge=.35)(c)
    return [ground('lane',lambda u,v: hg(u,v)[0],W,col,6500,res=.013)]
def lamppost():
    I=IRON(1); P=[tubeP('post',[(0,0,0),(.01,0,.5),(.0,0,1.2),(-.02,0,1.9),(.0,0,2.42)],[.050,.036,.030,.027,.024],I,10,5)]
    for z,r,h in((.05,.085,.10),(.16,.060,.08),(.62,.044,.05),(2.30,.036,.05)): P.append(ringP('lr',(0.004 if z<1 else -.005,0,z),(0,0,1),r*.55,h,r*.6,I,seg=12))
    P.append(tubeP('arm',[(0,0,2.38),(0,-.06,2.66),(0,-.26,2.80),(0,-.44,2.72),(0,-.47,2.60)],[.020,.017,.015,.013,.010],I,8,5)); P.append(tubeP('crl',[(0,-.02,2.45),(0,-.20,2.50),(0,-.27,2.62),(0,-.20,2.68),(0,-.16,2.60)],[.010,.010,.009,.008,.005],I,6,5)); P+=lantern((0,-.47,2.33),1.7,'lamp','3e4248','ffbe5a'); return P
def clump(seed=1,n=26,mask=False):
    rg=np.random.default_rng(seed); P=[]
    for i in range(n): a=rg.uniform(0,6.28); r=rg.uniform(.0,.24)**.9; b=A([np.cos(a)*r,np.sin(a)*r*.8,-.05]); h=rg.uniform(.55,1.35); l=A([np.cos(a),np.sin(a)])*rg.uniform(.05,.34); P.append(leafP('rd%d'%i,[b,b+A([l[0]*.35,l[1]*.35,h*.6]),b+A([l[0]*1.3,l[1]*1.3,h*rg.uniform(.86,1.)])],rg.uniform(.013,.022),cloth(*[('7f8a4a','3a4a34'),('8f8a55','4a4e34'),('5f7040','2c3a2c')][i%3],seed=i,weave=0,grad=(.0,.8,'5a6a6a')),up=(0.2,-1,.1),nt=6,cup=.5,prof=((0,.7),(.4,1),(1,.04))))
    for i in range(6): a=rg.uniform(0,6.28); r=rg.uniform(.02,.2); b=A([np.cos(a)*r,np.sin(a)*r,-.05]); d=A([rg.uniform(-.14,.14),rg.uniform(-.14,.14),rg.uniform(.95,1.45)]); P.append(tubeP('st%d'%i,[b,b+d*.5+A([.01,0,0]),b+d],[.010,.008,.006],paint('7a7a48','4a5230',.9),6,3)); P.append(tubeP('ct%d'%i,[b+d*.93,b+d*.955,b+d*1.09,b+d*1.12],[.010,.024,.024,.007],paint('5e3a26','38221c',.95),9,3))
    return P
def stuff():
    P=barrel((0,0,0),.62,.21,'6e4a34',name='b1')+crate((.44,-.06,0),(.17,.16,.15),'7a5c42','c1',.3)+crate((.40,-.02,.30),(.12,.11,.10),'866448','c2',-.25)+lantern((.40,-.03,.60),.85,'ln','4b4e54','ffbe5a')+sack((-.34,-.14,0),.15,.26,'8a7a5c','s1'); 
    P.append(tubeP('coil',[(.0+np.cos(a)*(.14-.006*a*.3),np.sin(a)*(.14-.006*a*.3),.635+.004*a) for a in np.linspace(0,12.5,40)],[.014]*40,paint('8a7452','54442e',.95),6,1)); return P
def bridge():         # plank walk and mooring posts in the flooded part
    P=[]; rg=np.random.default_rng(2)
    for i in range(12): y=i*.27; P.append(pt('pl%d'%i,lambda q: box(q,(0,0,0),(.62,.115,.022),.008)-.006*(fbm(q*A([.3,1,1]),14,3,i)-.5),(rg.uniform(-.03,.03),y,.12+rg.uniform(-.008,.008)),(.64,.13,-.04,.04),.0125,wood('6a5a4a',0,i,'3a3630'),130,rg.uniform(-.05,.05),rx(rg.uniform(-.03,.03))))
    for x,y,h in((-.66,.1,.95),(.68,.9,.80),(-.68,1.9,.9),(.66,2.8,1.0)): P.append(tubeP('ps',[(x,y,-.2),(x+.02,y,h*.5),(x-.01,y,h)],[.058,.055,.050],wood('5a4a3c',2,int(x*9+20),'34302c'),10,5)); P.append(tubeP('rp',[(x+np.sin(a)*.062,y+np.cos(a)*.062,h*.8+.012*a/3) for a in np.linspace(0,9.4,22)],[.011]*22,paint('9a8258','5e4e34',.95),6,1)); P.append(pt('pc',lambda q: ell(q,(0,0,0),(.066,.066,.028)),(x-.01,y,h),(.07,.07,-.03,.03),.010,paint('55683c','36452c',.95),80))
    return P
# ---------------------------------------------------------------- the hall
def hallwall(W=3.7,H_=5.0,win=True):
    dp=damp(.50,1.,'46563a'); rl=1.10
    def pat(u,v): a=u/.42; r=np.floor(v/.62); a=a+.5*(r%2); x=(a%1-.5)*.42; z=(v%.62)-.31; og=np.abs(np.abs(x)/.21+np.abs(z)/.31*(.9+.1*np.cos(z*9))-1.); hd=seg2(x,z,[(0,-.17),(0,.07)],[.004,.004]); lf=np.min([seg2(np.abs(x),z,[(.004,-.12+.075*i),(.055-.008*i,-.055+.075*i)],[.010,.0015]) for i in range(3)],0); cat=np.sqrt((x/.019)**2+((z-.12)/.052)**2)-1; return og,np.minimum(hd,lf),cat*.02
    hgt=lambda u,v: np.where(v<rl,.045+.022*sst(.0,.018,np.minimum(np.abs((u/.62)%1-.5)*.62-.0,1))*0+.018*((np.abs((u/.74+.5)%1-.5)*.74<.30)&(v>.22)&(v<rl-.16))*-1.,.022+.006*(fbm(np.stack([u,v,u*0],1),2,2,2)-.5))
    def col(c,_):
        u,v=c.P[:,0],c.P[:,2]; og,lf,ct=pat(u,v); pp=mix(H('4e2440'),H('381a30'),sst(.3,.7,fbm(c.P,2.,3,4))); pp=mix(pp,H('8a5a4c'),sst(.040,.018,og)*.55); pp=mix(pp,H('75803e'),sst(.003,-.002,lf)*.75); pp=mix(pp,H('8a5236'),sst(.003,-.002,ct)*.85); pl_=sst(.60,.66,fbm(c.P*A([1,1,.6]),1.7,4,31)); pp=mix(pp,mix(H('8c8078'),H('6a6460'),fbm(c.P,6,3,3)),pl_*(v<3.6)); pp=mix(pp,pp*.55,sst(.5,.75,fbm(c.P*A([2,1,.18]),3,4,8))*.6); g=fbm(c.P*A([1,1,.08]),40,4,3); wd=mix(H('45261f'),H('26161a'),g); wd=mix(wd,H('140c10'),sst(.012,.004,np.abs(np.abs((u/.74+.5)%1-.5)*.74-.30))*((v>.20)&(v<rl-.14))*.8); return dp(c,np.where((v<rl)[:,None],wd,pp))
    P=[slab('wall',hgt,W,0,H_,paint('ffffff',extra=col,r=.75,ao=.9),3000,res=.022)]; X=wood('4a2a20',0,3,'28181a'); P+=[beam('rail',(-W/2,-.06,rl),(W/2,-.06,rl),.045,.045,X,1,160),beam('skirt',(-W/2,-.055,.08),(W/2,-.055,.08),.080,.035,X,2,160),beam('crn',(-W/2,-.10,H_-.12),(W/2,-.10,H_-.12),.10,.09,X,3,160),beam('crn2',(-W/2,-.06,H_-.36),(W/2,-.06,H_-.36),.035,.05,X,4,120)]
    if win:       # tall arched window onto the drowned town
        c=A([0,-.03,2.62]); w,h=.62,1.12; arch=lambda q,d=0.: (lambda x,z: np.where(z>h*.45,np.sqrt(x*x+((z-h*.45)*1.05)**2)-(w-d),np.maximum(np.abs(x)-(w-d),-z-h+d)))(q[:,0],q[:,2])
        fr=lambda q: np.min([np.maximum(np.abs(arch(q))-.045,np.abs(q[:,1])-.075),np.maximum(arch(q),np.maximum(np.abs(q[:,0])-.016,np.abs(q[:,1])-.03)),np.maximum(arch(q),np.maximum(np.abs(np.abs(q[:,0])-.33)-.010,np.abs(q[:,1])-.025))]+[np.maximum(arch(q),np.maximum(np.abs(q[:,2]-z)-.012,np.abs(q[:,1])-.028)) for z in(-.62,-.10,.44)]+[box(q,(0,-.07,-h-.03),(w+.12,.12,.035),.01)],0); P.append(pt('win',fr,c,(w+.14,.20,-h-.08,h+.10),.0125,wood('6a4a34',2,7,'3a2620'),1900))
        def view(cc):       # painted: moon, fog bands, leaning roofs, one lit window, reeds
            q=cc.P-c; x,z=q[:,0],q[:,2]; col=mix(H('3f6a70'),H('12283a'),sst(-.4,1.1,z)); col=mix(col,H('8fb0a0'),np.exp(-((z+.35)/.30)**2)*.55); m=np.sqrt((x-.20)**2+(z-.72)**2); col=mix(col,H('dfe6c8'),sst(.125,.115,m)); col=mix(col,H('b8cbb4'),np.exp(-(m/.30)**2)*.45); rng=np.random.default_rng(5)
            for lay,(cl,b) in enumerate((('2f5058',-.12),('1e3640',-.30))):
                r_=np.full(cc.n,-9.)
                for i in range(6): x0=-.75+.28*i+lay*.13+rng.uniform(-.04,.04); w_=rng.uniform(.10,.15); hh_=b+rng.uniform(.10,.42); ln_=rng.uniform(-.12,.12); xx=x-ln_*(z+.6); r_=np.maximum(r_,np.minimum(hh_-np.maximum(np.abs(xx-x0)-0,0)*2.2+.0,np.where(np.abs(xx-x0)<w_,9,-9)))
                hz=fbm(np.stack([x*3+lay*7,z*2,x*0],1),1.6,3,lay); col=mix(col,H(cl),sst(-.004,.006,r_-z)*(1-.75*sst(-.35,-.70,z+.12*hz)))
            for x0,z0 in((-.36,-.32),(-.28,-.32),(.42,-.40),(.10,-.46)): col=mix(col,H('ffb84a'),sst(.030,.022,np.maximum(np.abs(x-x0)*1.4,np.abs(z-z0))))
            col=mix(col,H('6f938c'),sst(-.52,-.86,z+.10*np.sin(x*5))*.8); ld=np.maximum(np.abs(((x+z)/.15)%1-.5),np.abs(((x-z)/.15)%1-.5)); col=mix(col,H('0c1418'),sst(.470,.488,ld)*.75); return dict(c=col,r=.4,e=.42)
        P.append(pt('winv',lambda q: np.maximum(arch(q,.02),np.abs(q[:,1]+.030)-.014),c,(w+.02,.05,-h,h+.04),.013,view,160))
        for m in(-1,1):      # wine curtains, tied back
            def cur(s,t,m=m): x0=m*(.50+.0*t); wd=np.interp(t,[0,.45,.60,.72,1],[.52,.40,.20,.24,.42]); cx=m*np.interp(t,[0,.45,.60,.72,1],[.80,.90,1.02,1.00,.92]); x=cx+(s-.5)*wd; return np.stack([x,-.17-.030*np.sin(s*24+t*2+m)*(1-.35*np.exp(-((t-.6)/.08)**2))-.012*np.sin(s*53+t*5),4.42-3.55*t+.05*np.sin(s*9)*t],1)
            p=SP('cur%d'%(m+1),cur,46,18,cloth('6e1f2f','34101c',seed=3,extra=lambda c_,col: mix(dp(c_,col),H('9a7a48'),sst(.006,.003,np.abs(c_.S[:,1]-.975)))),thick=.010); q_,N=p.PN(A([.5]),A([.3]),1.); p.flip=1 if N[0,1]<0 else -1; P.append(p); P.append(tubeP('tie%d'%(m+1),[(m*1.02+np.sin(a)*.115,-.17-np.cos(a)*.075,2.29+.03*np.sin(a)) for a in np.linspace(0,6.28,11)],[.016]*11,gold(2),7,2))
        P.append(tubeP('rod',[(-1.30,-.17,4.45),(0,-.17,4.47),(1.30,-.17,4.45)],[.026]*3,BRASS(4),8,4)); P.append(pt('val',lambda q: np.maximum(np.abs(q[:,1]+.02*np.sin(q[:,0]*26))-.010,np.maximum(q[:,2],-q[:,2]-.26-.12*np.abs(np.sin(q[:,0]*3.6)))),(0,-.22,4.46),(1.22,.05,-.40,.01),.016,cloth('5e1a2a','2c0e18',seed=4,weave=0,extra=lambda c_,col: mix(col,H('9a7a48'),sst(.020,.010,np.abs(-(c_.P[:,2]-4.46)-.24-.12*np.abs(np.sin(c_.P[:,0]*3.6)))))),900))
        for x,z,s_,yw,cl in((-1.42,2.55,.135,.10,'e2d8cc'),(1.44,2.75,.125,-.12,'cfc0a8'),(-1.40,3.35,.12,-.10,'b8a4b0'),(1.42,1.95,.12,.10,'d8c6c0')): P+=halfmask((x,-.12,z),rz(yw)@ry(yw*1.2),s_,'mk%d'%int(x*10+z*100),cl)
        for m in(-1,1): P.append(tubeP('sc%d'%(m+1),[(m*1.42,-.05,1.52),(m*1.42,-.16,1.46),(m*1.42,-.22,1.52),(m*1.42,-.22,1.58)],[.018,.012,.012,.030],BRASS(1),8,4)); P+=candle((m*1.42,-.22,1.585),.13,.020,'sd%d'%(m+1),seed=m)
    return P
def hallside(): return hallwall(3.4,5.0,False)+[beam('pil',(0,-.10,0),(0,-.10,4.8),.14,.09,wood('4a2a20',2,8,'28181a'),5,260),pt('cap',lambda q: np.min([box(q,(0,0,0),(.20,.15,.05),.015),box(q,(0,0,-.10),(.17,.13,.03),.01)],0),(0,-.10,4.55),(.22,.17,-.15,.06),.015,BRASS(3),200),pt('bas',lambda q: box(q,(0,0,0),(.19,.15,.14),.02),(0,-.10,.14),(.2,.16,-.14,.14),.015,wood('4a2a20',2,8,'28181a'),80)]
def hallfloor(W=3.4):
    T_=.56; low=lambda u,v: fbm(np.stack([u,v,u*0],1),.75,3,12)
    def hg(u,v): a,b=(u+v)/T_/1.414,(u-v)/T_/1.414; e=np.minimum(.5-np.abs(a%1-.5),.5-np.abs(b%1-.5))*T_; id_=(np.sin(np.floor(a)*12.9+np.floor(b)*78.2)*43758.5)%1; return .006*sst(0,.012,e)-.010*id_-.05*sst(.50,.72,low(u,v)),e,((np.floor(a)+np.floor(b))%2)>.5,id_
    def col(c): h,e,k,i=hg(c.P[:,0],c.P[:,1]); b=np.where(k[:,None],mix(H('a89888'),H('857872'),fbm(c.P,5,3,3)),mix(H('4a2032'),H('2e1524'),fbm(c.P,5,3,3))); b=b*(.86+.24*i)[:,None]; vn=sst(.010,.002,np.abs(fbm(c.P,3.4,4,7)-.5)); b=mix(b,b*.65,vn*.30); b=mix(b,H('1a1016'),sst(.010,.003,e)); ck=sst(.004,.001,np.abs(fbm(c.P,1.6,4,55)-.5))*sst(.52,.60,fbm(c.P,1.3,3,56))*.8; b=mix(b,H('201820'),ck); wt=sst(-.022,-.045,c.P[:,2]); b=mix(b,b*.5+H('36482f')*.25,wt); return paint('ffffff',extra=lambda a,_: dict(c=b,r=.34-.22*wt),ao=.8,edge=.2)(c)
    return [ground('floor',lambda u,v: hg(u,v)[0],W,col,3600,res=.016)]
def chand():
    I=BRASS(5); P=[tubeP('stem',[(0,0,1.3),(0,0,.45),(0,0,.36),(0,0,.24),(0,0,.12),(0,0,0),(0,0,-.10),(0,0,-.17)],[.008,.012,.040,.022,.055,.070,.030,.006],I,12,4)]
    for i in range(8):
        a=i*np.pi/4+.2; d=A([np.cos(a),np.sin(a),0]); r=.52; P.append(tubeP('arm%d'%i,[d*.04+A([0,0,.05]),d*.20+A([0,0,-.12]),d*.40+A([0,0,-.10]),d*r+A([0,0,.0]),d*r+A([0,0,.06])],[.014,.013,.011,.010,.028],I,7,3)); P+=candle(d*r+A([0,0,.055]),.13 if i%3 else .08,.018,'cn%d'%i,seed=i); 
        for j in range(2): b=d*(.20+.17*j)+A([0,0,-.13]); P.append(tubeP('drop%d_%d'%(i,j),[b,b-A([0,0,.03]),b-A([0,0,.075]),b-A([0,0,.095])],[.002,.012,.015,.001],paint('b8c8c0','7a9088',.12,e=.10),6,2))
    P.append(tubeP('swag',[(np.cos(a)*.52,np.sin(a)*.52,-.03-.05*np.sin(a*4)**2) for a in np.linspace(0,6.283,49)],[.005]*49,I,5,1))
    rg=np.random.default_rng(3)
    for i in range(26): a=rg.uniform(0,6.28); r=rg.uniform(.15,.54); b=A([np.cos(a)*r,np.sin(a)*r,-.08]); P.append(leafP('ms%d'%i,[b,b+A([.01,0,-.10]),b+A([.015,.01,-rg.uniform(.18,.42)])],rg.uniform(.007,.014),cloth('5f7040','36452c',seed=i,weave=0),up=(np.cos(a),np.sin(a),0),nt=3,cup=.4))
    return P
HV=(1,(.95,-.1,0))
def hand():
    """what you see of yourself: glove, lace, cuff, and the lamp-staff"""
    a,b=A([.040,-.080,-.060]),A([.120,-.340,-.250]); ax=u_(b-a); ax_=u_((-.10,.02,1.)); LR=aim((0,0,0),ax_,(.25,1,0)); LR=np.stack([LR[:,0],LR[:,1],LR[:,2]],1); P=__import__('lute').lute(-ax_*.10*1.25,LR,1.25); skn=SKIN['skin']
    HS,HP=HV; P.append(Part('fist',lambda p: su(grip(p,A([0,0,0]),(-.10,.02,1.),HP,.0140,1.12,HS,.0210),chain(p,[np.append(A(HP[:2])*.030,-.006),(.044,-.080,-.062)],[.024,.028],.02),.016),(-.10,-.14,-.12),(.12,.10,.11),.0026,paint(skn,SKIN['skin2'],.6,extra=lambda c,col: mix(H('4a3024')*(.8+.4*fbm(c.P,30,3,2))[:,None],H('2e1e18'),sst(.012,.006,c.P@u_([.45,.8,0]))*1.)),2300,dens=1.3))
    P.append(ruffP('lace',a+ax*.055,aim((0,0,0),-ax),.034,.074,12,.012,cloth(*BONE,seed=4),droop=.0,k=6,nt=3)); P.append(ringP('cuf',a+ax*.135,-ax,.064,.095,.009,cloth(*WINE,seed=2,extra=lambda c,col: mix(col,H('a07c44'),(np.abs(np.abs(c.S[:,1]-.5)-.40)<.035)*.9)),flare=.022,seg=30)); P.append(armP('slv',[a+ax*.12,a+ax*.26,a+ax*.42],[.056,.064,.072],cloth(*PLUM,seed=3),wr=((.5,4,.006,.18),),seg=22,nt=16,up=(0,-1,0))); return P
def crooked(sx,by=.0): return lambda Z: np.stack([Z[:,0]+sx*Z[:,2]+.035*np.sin(Z[:,2]*1.7+1),Z[:,1]-by*Z[:,2]**2*.5,Z[:,2]+.03*np.sin(Z[:,0]*2.2)*np.clip(Z[:,2],0,1)],1)
PC=dict(house1=(lambda: house(1),dict(ao=.35)),house2=(lambda: house(2),dict(ao=.35)),lane=(lane,dict(ao=.15)),lamp=(lamppost,{}),clump=(clump,{}),stuff=(stuff,dict(floor=0.)),bridge=(bridge,{}),hwall=(hallwall,dict(ao=.30)),hside=(hallside,dict(ao=.3)),hfloor=(hallfloor,dict(ao=.10)),chand=(chand,{}),hand=(hand,dict(ao=.10)))
if __name__=='__main__':
    w=sys.argv[1]; r=int(sys.argv[2]); g,k=PC[w]; bake2('p_'+w,g(),r,**{**dict(ao=.22),**k})
    L='lo_' if float(os.environ.get('LOWF',0)) else ''
    if w=='house1': warp(L+'p_house1',crooked(.055,.030))
    if w=='house2': warp(L+'p_house2',crooked(-.045,.040))
