"""The other four: a lapsed city guard, a tide reader, a mask thief and a peat cutter. Same skeleton, same look as the bard.
python3 party.py knight|mage|rogue|barbarian <res>, then skin.py <name>"""
from bard import *
import bard
WET_='4d5a34'
TR=dict(knight=dict(),mage=dict(),rogue=dict(sh=.148,hipw=.080),barbarian=dict(sh=.205,hipw=.098,arm=(.250,.238),neck=.060,tor=.452))
def trig_(n):
    d=dict(leg=(.420,.370),ank=.082,hipw=.082,tor=.440,sh=.158,arm=(.240,.225),neck=.052,lean=(0,.0),RA=((-1,0,0),(-1,-.0,0)),LA=((1,0,0),(1,-.0,0)),RL=((-.03,-.03,-1),(-.01,.06,-1)),LL=((.03,-.03,-1),(.01,.06,-1)),RH=(-1,0,0),LH=(1,0,0)); d.update(TR.get(n,{})); return rig(**d)
def face2(c,skin,skin2,blush,S=.114,lines=0.,stub=0.,grime=0.,scar=None,fold=0.,**k):
    """a calmer face than the bard's: straight nose, clear eyes, age only where asked"""
    def ex(s,c_,q,col):
        m=np.abs(q[:,0]); z=q[:,2]; fr=q[:,1]<-.25; d=H(skin2)*.62; L=lambda pts,ws: sst(.024,-.006,seg2(m,z,pts,ws)); w=np.zeros(c_.n)
        if lines:
            for pts in([(.62,-.05),(.73,-.02),(.80,-.01)],[(.62,-.11),(.73,-.13),(.80,-.16)]): w=np.maximum(w,L(pts,[.002,.004,.001])*.7)
            w=np.maximum(w,L([(.17,-.42),(.25,-.53),(.275,-.65)],[.002,.007,.002])*.8); w=np.maximum(w,L([(.0,.42),(.24,.45),(.44,.41)],[.003,.003,.001])*.35)
        col=mix(col,d,w*fr*lines)
        if stub: jw=np.clip(sst(-.42,-.62,z)*fr+sst(.42,.60,m)*sst(-.18,-.42,z)*(q[:,1]<.0),0,1); col=mix(col,H('3a2e2c'),jw*((fbm(c_.P,520,2,3)>.52)*.35+.40)*stub)
        if scar: e=seg2(q[:,0],z,scar,[.004,.010,.003]); col=mix(col,H('d8a894') if skin>'9' else H('a87a64'),sst(.014,.0,e)*fr*.8)
        if grime: col=mix(col,H('4e3c30'),np.clip(sst(.58,.72,fbm(q,4.2,4,7))*grime*(q[:,1]<0),0,1))
        return col
    def shp(s,q,m,d_):
        if fold: d_=ss(d_,chain(m,[(.17,-.86,-.42),(.27,-.74,-.55),(.30,-.62,-.70)],[.008,.018,.006],.02),.05); d_=ss(d_,ell(m,(.62,-.42,-.56),(.11,.15,.12)),.18*fold)
        return d_
    d=dict(look=(-.012,-.004),skin=skin,skin2=skin2,blush=blush,scalp='2a1c1a',hairz=.16,shade=1.05,extra=ex,sdf=shp,ex=.340,ew=.350,ez=-.09,hu=(.112,.118),hl=(.062,.062),tilt=(.018,.022),ir=.112,pup=.046,browlift=(-.01,.0),lashw=.022,wing=.035); d.update(k); return Face(c,S,np.eye(3),**d)
def plate(P,name,f,lo,hi,res,tris,seed=0,rust=.5,extra=None):
    g=metal('7e838c','464852',.44,.6,.6,seed)
    def col(c): o=g(c); r=sst(.52,.70,fbm(c.P,11,4,seed))*rust; cl=mix(o['c'],H('6e4630'),r*.75); cl=cl if extra is None else extra(c,cl); return dict(c=cl,r=np.clip(o['r']+r*.3,0,1),m=o['m']*(1-r*.6),e=0.)
    P.append(Part(name,f,lo,hi,res,col,tris)); return P[-1]
def dome(name,c,ax,r,h,col,seg=14,lip=.010,n=5,flat=1.):
    """a hammered cap: shoulder plate, knee cup"""
    R=aim((0,0,0),ax,(0,-1,0)); C_=A(c,float)
    def f(s,t): a=2*np.pi*s; ph=t*np.pi/2*1.05; rr=r*np.sin(ph)+lip*sst(.86,1.,t); z=h*np.cos(ph); return C_+np.stack([rr*np.cos(a),flat*rr*np.sin(a),z],1)@R.T
    p=SP(name,f,seg,n,col,closed=False,thick=.007); q,N=p.PN(A([.3]),A([.5]),1.); p.flip=1 if ((q-C_)*N).sum()>0 else -1; return p
def STEEL(seed=0,rust=.5):
    g=metal('7e838c','464852',.44,.6,.6,seed)
    def f(c): o=g(c); r=sst(.52,.70,fbm(c.P,11,4,seed))*rust; return dict(c=mix(o['c'],H('6e4630'),r*.75),r=np.clip(o['r']+r*.3,0,1),m=o['m']*(1-r*.6),e=0.)
    return f
def wetcol(z0=.16,amt=1.): return lambda c,col: mix(col,col*.5+H(WET_)*.16,sst(z0+.20,z0-.12,c.P[:,2]+.10*(fbm(c.P,7,3,4)-.5))*amt)
def boots(F,P,c1,c2,sole='2a201e',fold=None,size=1.0,cuff=.62,strap=(.36,),sc='2e201a',bk=BRASS(1)):
    for k,yw in(('R',-.10),('L',.10)): F.boot(k,yw,c1,paint(sole,None,.8),size,cuff,.066,.045,.150,fold=fold,straps=strap,strapc=leath(sc,seed=14),buck=bk,frill=.010)
    P+=F.P; F.P=[]
def legs(P,J,col,r=(.062,.080,.070,.061,.048),up=.5,wr=((.62,4,.009,.055),(.90,3,.008,.05))):
    for k,sd_ in(('R',1),('L',2)): h,kn,an=J['hip'+k],J['kn'+k],J['an'+k]; P.append(armP('leg'+k,[h+A([0,0,.03]),h+(kn-h)*.5,kn+(h-kn)*.10,kn+(an-kn)*.22,kn+(an-kn)*up],list(r),col(sd_),wr=wr,seg=15,nt=22,seed=sd_,up=(0,-1,0)))
def knight():
    J=trig_('knight'); F=Fig(J); n,pl=F.n,F.pl; P=[]; S1,S2='d09a78','9c5c48'; sk=Sk(S1,S2); hc=J['head']+A([0,-.036,.125])
    f=face2(hc,S1,S2,'bc5242',lines=.45,scar=[(-.62,.22),(-.50,-.02),(-.56,-.34)],jaw=.500,jawz=-.60,cheek=.640,chin=(0,-.68,-.950),chinr=(.150,.135,.120),nl=.185,nw=.058,nup=.012,ew=.365,hu=(.124,.128),iris='7a8a4a',iris2='3a3a1a',lip='a8544c',lu=.044,ll=.060,mx=(-.185,.195),mz=(-.655,-.668,-.658,-.652,-.640),lashw=.028,wing=.06,brow='5a2c1c',browp=[(.10,.130),(.28,.200),(.48,.205),(.66,.135)],scalp='4a2216')
    P+=[f.part(5000),f.balls(),f.brows((.022,.036,.028,.006),h=.040)]+hair(f,False,.35,33,base='7a3a20',root='34140c',tip='c07a48',px=-.16)
    bod=F.torso((.136,.104),(.114,.096),(.120,.102),sl=.050,zc=.70); neck(F,.050,sk.p); P+=F.P; F.P=[]
    qu=lambda c,col: (lambda k: mix(mix(col,col*.50,sst(.42,.5,np.abs((np.arctan2(k[:,0],-k[:,1])*2.2)%1-.5))),H('8a6a40'),(np.abs(k[:,2]+.0)<.0)*1.))(c.P-pl)
    P.append(skirtP('tails',pl+A([0,0,.070]),-np.pi*.985,np.pi*.985,[(0,.132),(.12,.150),(.5,.182),(1,.212)],.36,cloth(*WINE,seed=3,extra=lambda c,col: wetcol(.42,.7)(c,mix(mix(col,col*.5,sst(.40,.5,np.abs((c.S[:,0]*16)%1-.5))),H('8a6a40'),(np.abs(c.S[:,1]-.955)<.014)*.8))),n=9,amp=.014,seed=4,ns=48,nt=8,sharp=.7,hem=lambda a: .05*np.abs(np.sin(a*5))))
    F.add('vest',lambda p: np.maximum(bod(p)-.012,np.maximum((p-n)[:,2]-.004,-(p-pl)[:,2]+.02)),pl-A([.22,.20,.0]),n+A([.22,.18,.03]),.0050,cloth(*WINE,seed=12,extra=lambda c,col: mix(col,col*.5,sst(.40,.5,np.abs(((c.P[:,0]+c.P[:,2])*24)%1-.5)))),900); P+=F.P; F.P=[]
    # breastplate with a keel, a dent, and the old lantern crest
    dent=n+A([.066,-.12,-.185])
    def bp(p): k=p-pl; keel=.018*np.exp(-(k[:,0]/.045)**2)*sst(.04,.22,k[:,2])*(k[:,1]<0); d=bod(p)-.030-keel+.016*np.exp(-(ln((p-dent)*A([1,.5,1]))/.034)**2); return np.maximum(np.maximum(d,-(d+.010)),np.maximum(np.maximum(k[:,2]-.375+.22*np.clip(.085-np.abs(k[:,0]),0,1)*(k[:,1]<0),.090-k[:,2]),np.abs(k[:,0])-.150+.35*np.clip(k[:,2]-.26,0,1)))
    def crest(c,cl):
        x,z=c.P[:,0]+.0,c.P[:,2]-(n[2]-.165); on=(c.N[:,1]<-.2); b=np.maximum(np.abs(x)-.024-.10*np.clip(-z,0,.02),np.abs(z)-.034); fr=np.abs(b+.003)-.0032; fl=np.sqrt((x/.009)**2+((z+.004)/.018)**2)-1; top=np.maximum(np.abs(x)-.030+.75*np.clip(z-.034,0,1),np.abs(z-.046)-.012); rg=np.abs(np.sqrt(x*x+(z-.068)**2)-.010)-.0026; g=sst(.0014,-.0006,np.min([fr,top,rg],0))*on; cl=mix(cl,H('8a5a30'),g*.95); return mix(cl,H('c07a3a'),sst(.1,-.1,fl)*on*.9)
    plate(P,'bodice',bp,pl-A([.24,.24,-.05]),n+A([.24,.22,.02]),.0048,1900,2,.55,crest)
    P.append(ringP('ruff',n+A([0,-.004,.022]),(0,-.12,1),.064,.050,.010,STEEL(5),flare=.022,seg=20)); P.append(armP('scarfin',[n+A([np.sin(a)*.060,-np.cos(a)*.060-.004,.044-.008*np.cos(a)]) for a in np.linspace(0,2*np.pi,11)],[.018]*11,cloth(*WINE,seed=8),wr=((.5,9,.004,.09),),seg=8,nt=24,seed=2))
    F.belt('belt',.075,.0,.020,leath(LEA,seed=2),.040,.006,bod,tris=420); F.buck('bk',F.front(0.,.075,o=.050),np.eye(3),BRASS(1),.026,.024,.0055); F.pouch('pch',pl+A([.150,-.060,.030]),.95,(.036,.024,.042),leath('6b4630',seed=7),BRASS(4)); P+=F.P; F.P=[]
    legs(P,J,lambda s: cloth('4a4048','2a242c',seed=s,ao=.9)); boots(F,P,leath('4a3026',seed=11,grad=(.0,.30,'3a4030')),None,fold=(leath('6a4630',seed=13),.070),size=1.04)
    for k in 'RL': kn=J['kn'+k]; P.append(dome('b:calf_%s#kc'%k.lower(),kn+A([0,-.048,.004]),(0,-1,.12),.052,.030,STEEL(7),12,.006,4))
    for k,sd_ in(('R',5),('L',8)):
        sh,el,wr=J['sh'+k],J['el'+k],J['wr'+k]; m=-1 if k=='R' else 1; u=u_(el-sh); t='_l' if m>0 else '_r'
        P.append(armP('slv'+k,[sh-A([m*.03,0,0]),sh+u*.03,sh+u*.12,el,el+(wr-el)*.55],[.050,.058,.056,.050,.046],cloth(*WINE,seed=sd_,extra=lambda c,col: mix(col,col*.5,sst(.40,.5,np.abs((c.S[:,1]*11)%1-.5)))),wr=((.55,4,.006,.09),),seg=14,nt=20,seed=sd_,up=(0,-1,0)))
        for i in range(3): P.append(dome('b:%s%s#pd%d'%('clavicle' if i==0 else 'upperarm',t,i),sh+A([m*(-.012+.030*i),0,.016-.018*i]),(m*(.55+.32*i),-.04,1-.30*i),.088-.008*i,.056,STEEL(10+i+sd_),14,.007,4,.95))
        P.append(ringP('cuf'+k,el+(wr-el)*.62,u,.045,.120,.007,STEEL(12+sd_),flare=.012,seg=16)); P.append(ringP('b:lowerarm_%s#cb'%k.lower(),el+(wr-el)*.92,u,.052,.018,.006,BRASS(3),seg=16))
    # scabbard on the left hip
    a,b=pl+A([.175,-.02,.055]),pl+A([.235,.16,-.52]); P.append(tubeP('b:pelvis#scb',[a,(a+b)/2,b],[.028,.025,.016],leath('2e2024',seed=4),8,4,.42,up=(0,1,0))); P.append(tubeP('b:pelvis#sct',[b+(a-b)*.05,b+(a-b)*.005,b-(a-b)*.02],[.021,.020,.004],BRASS(2),8,2,.5,up=(0,1,0)))
    hands(F,sk,'3a261e',P,.052); return P
def mage():
    J=trig_('mage'); F=Fig(J); n,pl=F.n,F.pl; P=[]; S1,S2='8a5a40','4e2c24'; sk=Sk(S1,S2); hc=J['head']+A([0,-.036,.125])
    f=face2(hc,S1,S2,'8a3c30',lines=.75,fold=.6,jaw=.480,cheek=.665,chin=(0,-.68,-.970),chinr=(.145,.13,.12),nl=.205,nw=.078,nup=.0,ew=.355,hu=(.102,.106),iris='b0803a',iris2='4a2a12',lip='7a3a34',lu=.048,ll=.066,mx=(-.20,.215),mz=(-.650,-.665,-.655,-.642,-.618),lashw=.026,wing=.05,brow='8a8078',browp=[(.10,.150),(.28,.215),(.48,.215),(.66,.130)],scalp='4a4240')
    P+=[f.part(5000),f.balls(),f.brows((.022,.036,.028,.006),h=.040)]+hair(f,True,0.,12,base='8e867e',root='4a423e',tip='d8d2c8')
    # a wide hat woven from reeds, dented, tipped back so the face stays in the light
    T=ry(-.07)@rx(-.20); o=f.w((0,.12,.80)); S=f.S
    def rf(s,t): a=2*np.pi*s; r=np.interp(t,[0,.12,.26,.36,1],[.04,.55,.86,1.02,2.75])*S; z=np.interp(t,[0,.12,.26,.36,1],[.92,.86,.52,.16,-.34])*S; w=sst(.36,1.,t); z=z+w*S*(.16*np.sin(a*2+.6)+.07*np.sin(a*5)-.10*(np.cos(a)>9)); return o+np.stack([r*np.sin(a),-r*np.cos(a),z],1)@T.T
    def rc(c,col): a,t=c.S[:,0],c.S[:,1]; w1=.5+.5*np.sin(a*2*np.pi*64); w2=.5+.5*np.sin(t*150+np.pi*(np.floor(a*64)%2)); b=mix(H('8a7a46'),H('b09a5c'),w2)*(.62+.48*w1)[:,None]; b=mix(b,H('4e5a34'),sst(.52,.70,fbm(c.P,9,3,5))*.55); b=mix(b,H('57304a'),((t>.27)&(t<.35))*.95); return mix(b,b*.55,(c.S[:,2]<0)*.6)
    h_=SP('hat',rf,40,16,cloth('9a8a52','5a5030',seed=2,weave=0,extra=rc),thick=.009); q,N=h_.PN(A([.3]),A([.8]),1.); h_.flip=1 if N[0,2]>0 else -1; P.append(h_)
    for i in range(6): a=1.0+.72*i; P.append(leafP('b:Head#fr%d'%i,[*(rf(A([a/6.283]),A([v]))[0]+A([0,0,-.004]) for v in(.97,1.)),rf(A([a/6.283]),A([1.]))[0]+A([.01*np.sin(a*3),0,-.045-.02*(i%3)])],.008,cloth(*REED,seed=i,weave=0),nt=3,ns=1))
    # long braid over the shoulder
    bx=[hc+A([.080,.060,-.09]),n+A([.105,-.030,.045]),n+A([.118,-.125,-.060]),n+A([.105,-.150,-.200]),n+A([.095,-.150,-.330])]
    for i in range(3): ph=i*2.094; C=CubicSpline(np.linspace(0,1,5),A(bx)); tt=np.linspace(0,1,22); X=C(tt); P.append(tubeP('b:spine_03#bd%d'%i,[x+A([np.cos(t*26+ph)*.013,np.sin(t*26+ph)*.010,0]) for x,t in zip(X,tt)],[.016*(1-.45*t) for t in tt],strands_('8e867e','4a423e','d8d2c8',i),6,1))
    P.append(ringP('b:spine_03#bt',bx[-1]+A([0,0,.012]),(0,0,1),.017,.022,.005,cloth(*PLUM),seg=8))
    bod=F.torso((.122,.092),(.104,.088),(.112,.094),sl=.042,zc=.70); neck(F,.044,sk.p); rob=lambda c,col: (lambda k: mix(col,H('8a8a48'),sst(.0060,.0035,np.where(k[:,1]<0,np.abs(np.abs(bod.x(k)-.02-.30*np.clip(k[:,2]-.10,0,1))-.014),1))*.8))(c.P-pl)
    F.add('bodice',lambda p: np.maximum(np.abs(bod(p)-.016)-.006,np.maximum(-(p-pl)[:,2]-.02,(p-n)[:,2]+.002+.40*np.clip(.050-np.abs(p[:,0]),0,1)*(p[:,1]<0))),pl-A([.22,.20,.05]),n+A([.22,.18,.03]),.0044,cloth(*PLUM,seed=2,extra=rob),1700); F.add('chest',lambda p: np.maximum(bod(p)-.004,-(p-n)[:,2]-.11),n-A([.12,.14,.12]),n+A([.12,.05,.03]),.0050,cloth('6a6a48','3a4030',seed=1),220); P+=F.P; F.P=[]
    P.append(skirtP('tails',pl+A([0,0,.060]),.13,2*np.pi-.13,[(0,.122),(.10,.142),(.4,.182),(.75,.232),(1,.275)],.80,cloth(*PLUM,seed=3,extra=lambda c,col: (lambda q: mix(q,H('2a1626'),(c.S[:,2]<0)*1.))(wetcol(.26,1.)(c,mix(col,H('8a8a48'),((np.abs(c.S[:,1]-.90)<.010)|(np.abs(c.S[:,1]-.93)<.004))*.8)))),n=11,amp=.024,seed=6,ns=60,nt=14,sharp=.8,hem=lambda a: .02*np.sin(a*7)))
    P.append(armP('belt',[pl+A([np.sin(a)*.128,-np.cos(a)*.112,.075+.004*np.sin(a*3)]) for a in np.linspace(0,2*np.pi,15)],[.026]*15,cloth('7a7a44','424a2c',seed=5),wr=((.5,14,.005,.06),),seg=8,nt=30,seed=2)); 
    for i,x in enumerate((-.05,-.02,.015)): P.append(leafP('ropeb%d'%i,[pl+A([x,-.128,.07]),pl+A([x-.01,-.160,-.10]),pl+A([x-.015,-.178,-.27-.04*i])],.017,cloth('7a7a44','424a2c',seed=i),nt=6,ns=2,prof=((0,.8),(.5,1),(1,.7))))
    # a fishing net shawl hung with glass floats
    P.append(skirtP('shawl',n+A([.0,.006,.024]),.42,2*np.pi-.42,[(0,.060),(.16,.118),(.45,.186),(1,.236)],lambda a: .20+.05*(1-np.cos(a))/2,cloth('5a6a60','2e3a38',seed=6,weave=0,extra=lambda c,col: (lambda x,y: mix(col*.62,H('a89a70'),sst(.40,.47,np.maximum(np.abs((x+y)%1-.5),np.abs((x-y)%1-.5)))))(c.S[:,0]*22,c.S[:,1]*4.2)),n=9,amp=.012,seed=7,sq=1.02,ns=46,nt=8,hem=lambda a: .10*np.sin(a*8),fs=.2,thick=.008))
    gc=[('58a890','1e4a48'),('8a9a4a','3a4a20'),('5a80a0','223a50')]
    for i,a in enumerate((-.95,-.62,.70,1.05,2.2,-2.3)): d=A([np.sin(a),-np.cos(a),0]); c0=n+d*.232+A([0,0,-.225-.012*(i%2)]); P.append(Part('b:spine_03#fl%d'%i,lambda p,c0=c0: ell(p,c0,(.024,.024,.024)),c0-.028,c0+.028,.0046,lambda c,g=gc[i%3]: dict(c=mix(H(g[1]),H(g[0]),sst(-.6,.9,c.N[:,2]+.4*c.N[:,0])),r=.14,e=.10),110))
    legs(P,J,lambda s: cloth('4a4640','2a2828',seed=s),up=.6); boots(F,P,leath('4a3a30',seed=11,grad=(.0,.30,'3a4030')),None,size=.96,cuff=.45,strap=())
    for k,sd_ in(('R',5),('L',8)):
        sh,el,wr=J['sh'+k],J['el'+k],J['wr'+k]; u=u_(el-sh); m=-1 if k=='R' else 1; P.append(armP('slv'+k,[sh-A([m*.03,0,0]),sh+u*.04,el,el+(wr-el)*.5,el+(wr-el)*.86],[.044,.052,.054,.072,.098],cloth(*PLUM,seed=sd_,extra=lambda c,col: mix(col,H('8a8a48'),((np.abs(c.S[:,1]-.955)<.012)|(np.abs(c.S[:,1]-.92)<.005))*.8)),wr=((.45,5,.007,.09),),seg=16,nt=22,seed=sd_,up=(0,-1,0))); F.fore(k,sk.p,(.030,.0225))
    P+=F.P; F.P=[]; hands(F,sk,None,P,.05); return P
def strands_(b,r,t,i):
    from hair import strands
    return strands(b,r,t,i)
def rogue():
    J=trig_('rogue'); F=Fig(J); n,pl=F.n,F.pl; P=[]; S1,S2='c8966c','8c5642'; sk=Sk(S1,S2); hc=J['head']+A([0,-.036,.125])
    f=face2(hc,S1,S2,'b04c3c',grime=.25,jaw=.470,cheek=.635,chin=(0,-.67,-.950),chinr=(.135,.125,.115),nl=.165,nw=.056,nup=.035,ew=.375,hu=(.128,.140),tilt=(.040,.045),iris='6a5a8a',iris2='2a1e3e',lip='9c4a48',lu=.044,ll=.060,mx=(-.18,.22),mz=(-.662,-.672,-.660,-.640,-.600),lashw=.028,wing=.075,brow='241a1c',browlift=(-.03,.03),browp=[(.10,.140),(.28,.215),(.48,.225),(.66,.145)],scalp='1c1518')
    P+=[f.part(5000),f.balls(),f.brows((.022,.038,.028,.006),h=.040)]+hair(f,False,.9,57,base='342830',root='120c12',tip='6a5a68',px=.22)
    # tonight's best mask, pushed up on the brow
    P+=ren([p for p in halfmask(f.w((-.10,-.62,.98)),rx(-.95)@ry(-.12),.112,'mk','ece4da')],'Head')
    bod=F.torso((.120,.092),(.100,.086),(.108,.092),sl=.042,zc=.70); neck(F,.044,sk.p); F.add('tunic',lambda p: np.maximum(bod(p)-.009,np.maximum((p-n)[:,2]+.010+.45*np.clip(.050-np.abs(p[:,0]),0,1)*(p[:,1]<0),-(p-pl)[:,2]-.04)),pl-A([.2,.18,.08]),n+A([.2,.16,.03]),.0046,cloth('b8ac94','746a58',seed=2),900); F.add('chest',lambda p: np.maximum(bod(p)-.002,-(p-n)[:,2]-.10),n-A([.12,.14,.11]),n+A([.12,.05,.03]),.0050,sk.p,220)
    fr=lambda z: .040+.075*sst(.12,.40,z); JK=cloth('4e2a46','28162a',seed=3,extra=lambda c,col: (lambda k: mix(mix(col,H('a07c44'),sst(.0050,.003,np.where(k[:,1]<0,np.abs(np.abs(bod.x(k))-fr(k[:,2])-.010),1))*.8),H('a07c44'),(np.abs(k[:,2]-.055)<.004)*.7))(c.P-pl))
    F.add('bodice',lambda p: (lambda k: np.maximum(np.maximum(np.abs(bod(p)-.022)-.0065,np.maximum(.045-k[:,2],(p-n)[:,2]+.002)),np.where(k[:,1]<0,(fr(k[:,2])-np.abs(bod.x(k)))*.8,-1)))(p-pl),pl-A([.24,.22,-.03]),n+A([.24,.20,.03]),.0044,JK,1700); P+=F.P; F.P=[]
    col_=SP('b:spine_03#clr',lambda s,t: (lambda a,r: n+np.stack([np.sin(a)*r,-np.cos(a)*r*.92,.006+.075*t-.030*t*np.cos(a)],1))((.55+(2*np.pi-1.10)*s),.066+.030*t),22,4,cloth('4e2a46','28162a',seed=5,extra=lambda c,cl: mix(cl,H('7c2230'),(c.S[:,2]<0)*1.)),thick=.007); q,N=col_.PN(A([.5]),A([.5]),1.); col_.flip=1 if ((q-n)*A([1,1,0])*N).sum()>0 else -1; P.append(col_)
    P.append(armP('scarf0',[n+A([np.sin(a)*(.068),-np.cos(a)*.066-.004,.030-.014*np.cos(a)]) for a in np.linspace(0,2*np.pi,12)],[.021]*12,cloth('8a8a48','4c5a34',seed=8),wr=((.5,10,.005,.08),),seg=8,nt=26,seed=2)); P.append(leafP('scarf1',[n+A([.03,-.080,.02]),n+A([.055,-.128,-.07]),n+A([.060,-.130,-.19])],.030,cloth('8a8a48','4c5a34',seed=9),nt=6,ns=2,prof=((0,.6),(.5,1),(1,.85))))
    F.belt('belt',.030,.10,.018,leath(LEA,seed=2),.026,.006,bod,tris=420); F.belt('beltb',.012,-.16,.012,leath('3a261e',seed=3),.034,.005,bod,tris=380); F.buck('bk',F.front(0.,.030,o=.036),np.eye(3),BRASS(1),.022,.020,.0050); F.pouch('pch',pl+A([.128,-.066,-.005]),.80,(.034,.022,.038),leath('6b4630',seed=7),BRASS(4)); P+=F.P; F.P=[]
    for i,(a,z,cl,s_) in enumerate(((-1.05,-.060,'e2d8cc',.080),(-1.75,-.075,'b8a4b0',.076),(-.42,-.085,'cfc0a8',.070))): d=A([np.sin(a),-np.cos(a),0]); q_=[p for p in halfmask(pl+d*A([.146,.134,1])+A([0,0,z]),rz(a)@ry(.18*(-1)**i),s_,'mk%d'%i,cl) if 'pl' not in p.name]; [setattr(p,'tris',360) for p in q_]; P+=ren(q_,'pelvis')
    sd=nz(A([[-.62,0,.78]]))[0]; F.add('strap',lambda p: (lambda k: np.maximum(np.abs(bod(p)-.034)-.0045,np.maximum(np.abs(k[:,0]*sd[2]-(k[:,2]-.235)*sd[0]*-1.)-.015,(p-n)[:,2]-.030)))(p-pl),pl-A([.22,.20,.02]),n+A([.20,.18,.04]),.0042,leath('4a3024',seed=5),560); P+=F.P; F.P=[]
    legs(P,J,lambda s: cloth('3e3a44','221f28',seed=s,ao=.9),r=(.058,.074,.064,.056,.045)); boots(F,P,leath('38282a',seed=11,grad=(.0,.30,'3a4030')),None,size=.96,cuff=.80,strap=(.30,.62),fold=(leath('5a3e34',seed=13),.066))
    for k,sd_ in(('R',5),('L',8)):
        sh,el,wr=J['sh'+k],J['el'+k],J['wr'+k]; u=u_(el-sh); m=-1 if k=='R' else 1; P.append(armP('slv'+k,[sh-A([m*.03,0,0]),sh+u*.035,sh+u*.10,el,el+(wr-el)*.34],[.044,.054,.050,.045,.050],cloth('4e2a46','28162a',seed=sd_),wr=((.45,4,.006,.09),(.90,3,.007,.05)),seg=14,nt=20,seed=sd_,up=(0,-1,0))); P.append(armP('wrp%s0'%k,[el+(wr-el)*.26,el+(wr-el)*.6,el+(wr-el)*.90],[.038,.034,.028],cloth('b8ac94','746a58',seed=sd_),seg=12,nt=8,seed=sd_,up=(0,-1,0))); P.append(ringP('cuf'+k,el+(wr-el)*.76,u,.033,.060,.006,leath('38282a',seed=2),flare=.0,seg=14))
    hands(F,sk,'2a2228',P,.060); return P
def ren(P,to):
    for i,p in enumerate(P): p.name='b:%s#%s%d'%(to,p.name,i)
    return P
def barbarian():
    J=trig_('barbarian'); F=Fig(J); n,pl=F.n,F.pl; P=[]; S1,S2='c28a66','8a5040'; sk=Sk(S1,S2); hc=J['head']+A([0,-.036,.128]); HC=('6a4226','2a140c','b4824e')
    f=face2(hc,S1,S2,'b04838',S=.118,lines=.55,fold=.4,grime=.45,jaw=.600,jawz=-.60,cheek=.710,chin=(0,-.70,-.970),chinr=(.20,.16,.14),nl=.195,nw=.086,nup=.0,ew=.330,hu=(.100,.104),iris='5a7a9a',iris2='1e3040',lip='94504a',mx=(-.20,.20),mz=(-.665,-.668,-.664,-.664,-.655),brow='4a2814',browp=[(.09,.115),(.26,.175),(.48,.190),(.68,.120)],browa=(-.05,-.05),scalp='3a2014')
    P+=[f.part(4800),f.balls(),f.brows((.036,.060,.048,.010),h=.052)]+hair(f,False,.5,41,base=HC[0],root=HC[1],tip=HC[2],px=.02)
    # beard: a full one, two braids
    rg=np.random.default_rng(4); from hair import strands
    for k in range(17):
        a=(k-8)/8*1.45; x=np.sin(a)*.60; y=-.46-.46*np.cos(a); z=-.66-.12*np.cos(a); L=.52*(1-.30*abs(a)/1.45)*rg.uniform(.9,1.1); P.append(lock('hbd%d'%k,[f.w(p) for p in((x,y+.06,z+.14),(x*1.06,y-.10,z-.04),(x*.98,y-.14,z-.04-L*.55),(x*.72,y-.08,z-.04-L))],.150*f.S,strands(*HC,k+3),.55,up=(np.sin(a),-np.cos(a),0),seg=6,sub=4,prof=((0,.4),(.2,1),(.6,.85),(1,.06))))
    for m in(-1,1):
        for k in range(3): x0=.02+.05*k; P.append(lock('hbdm%d%d'%(m,k),[f.w(p) for p in((m*x0,-1.03+.04*k,-.53),(m*(x0+.14),-1.0+.05*k,-.60),(m*(x0+.26),-.88+.05*k,-.72),(m*(x0+.32),-.80+.04*k,-.90))],.085*f.S,strands(*HC,k),.5,up=(0,-1,.2),seg=6,sub=3))
        P.append(tubeP('hbdb%d'%m,[f.w((m*.20,-.96,-1.10)),f.w((m*.21,-1.00,-1.34)),f.w((m*.19,-.98,-1.56))],[.022,.019,.010],strands(*HC,9),7,4)); P.append(ringP('hbdr%d'%m,f.w((m*.205,-.99,-1.40)),(0,0,1),.018,.020,.005,BRASS(2),seg=9))
    bod=F.torso((.182,.132),(.150,.120),(.146,.118),sl=.064,zc=.70); neck(F,.064,sk.p)
    F.add('chest',lambda p: np.maximum(bod(p)-.002,np.maximum((p-n)[:,2]-.02,-(p-pl)[:,2]+.16)),pl-A([.28,.22,-.12]),n+A([.28,.20,.04]),.0056,paint(S1,S2,.62,extra=lambda c,col: (lambda k: mix(col,H('5a3422'),sst(.62,.80,fbm(k*A([90,90,26]),1.,2,3))*sst(.12,.02,np.abs(k[:,0]))*sst(.20,.30,k[:,2])*(k[:,1]<0)*.5))(c.P-pl),ao=.95),1300)
    F.add('vest',lambda p: (lambda k: np.maximum(np.maximum(np.abs(bod(p)-.014)-.008,np.maximum(-k[:,2]-.02,(p-n)[:,2]+.02)),np.where(k[:,1]<0,(.075+.10*sst(.10,.36,k[:,2])-np.abs(k[:,0]))*.8,-1)))(p-pl),pl-A([.28,.24,.04]),n+A([.28,.22,.02]),.0056,leath('5a4030',seed=6),1200); P+=F.P; F.P=[]
    P.append(armP('belt',[pl+A([np.sin(a)*.172,-np.cos(a)*.140,.045+.006*np.sin(a*3)]) for a in np.linspace(0,2*np.pi,15)],[.034]*15,cloth(*WINE,seed=5),wr=((.5,12,.007,.07),),seg=9,nt=32,seed=2)); P.append(tubeP('ropeb',[pl+A([np.sin(a)*.196,-np.cos(a)*.166,.046]) for a in np.linspace(0,2*np.pi,15)],[.0125]*15,paint('a88c62','6a5438',.95,extra=lambda c,col: col*(.62+.55*(.5+.5*np.sin(c.S[:,1]*330+c.S[:,0]*6.28)))[:,None]),7,2))
    P.append(skirtP('skrt',pl+A([0,0,.030]),-np.pi*.985,np.pi*.985,[(0,.156),(.2,.186),(1,.250)],.42,cloth('5c4c3a','2e2822',seed=3,extra=lambda c,col: wetcol(.44,.8)(c,mix(mix(col,H('7a6a44'),(np.abs((c.S[:,0]*13)%1-.5)<.05)*.45),H('4a2430'),(np.abs((c.S[:,1]*4)%1-.5)<.07)*.55))),n=10,amp=.022,seed=8,ns=50,nt=9,sharp=.9,hem=lambda a: .05*np.sin(a*9)+.04*np.sin(a*17)))
    # moss cape: hanks of bog moss on a hide
    cp=skirtP('shawl',n+A([.0,.010,.034]),.62,2*np.pi-.62,[(0,.082),(.14,.160),(.36,.262),(1,.310)],lambda a: .26+.34*(1-np.cos(a))/2,cloth('4a5a34','26301e',seed=6,weave=0,extra=lambda c,col: mix(col,H('7a8a48'),sst(.50,.70,fbm(c.P,24,3,5))*.7)),n=10,amp=.020,seed=7,sq=1.02,ns=48,nt=10,hem=lambda a: .10*np.sin(a*9)+.08*np.sin(a*17+1),fs=.15,thick=.012); P.append(cp)
    for i in range(46):
        a=.75+(2*np.pi-1.5)*((i*.618)%1); t=.10+.80*((i*.377)%1); q=cp.f(A([(a-.62)/(2*np.pi-1.24)]),A([t]))[0]; d=A([np.sin(a),-np.cos(a),.0]); L=rg.uniform(.07,.13); P.append(leafP('reed%d'%i,[q+d*.006+A([0,0,.02]),q+d*.028+A([0,0,-L*.4]),q+d*.014+A([rg.uniform(-.02,.02),0,-L])],rg.uniform(.016,.028),cloth(*[('6f7e3e','3a482a'),('8a8a48','4c5a34'),('55683c','2e3c24')][i%3],seed=i,weave=0),up=d,nt=3,ns=2,cup=.5,prof=((0,.5),(.4,1),(1,.05))))
    P.append(ell_2('b:spine_03#pin',n+A([.075,-.150,-.020]),(.030,.012,.030),BRASS(6)))
    legs(P,J,lambda s: cloth('4c4438','2a2620',seed=s),r=(.074,.092,.078,.070,.056)); wrap=paint('8f8570','5e5548',.95,extra=lambda c,col: mix(mix(col,col*.45,sst(.36,.5,np.abs(((c.P[:,2]+c.P[:,1]*.45+.25*c.P[:,0])/.026)%1-.5))),H('4a4634'),sst(.12,.0,c.P[:,2])*.7)); boots(F,P,wrap,None,'3a2a20',size=1.16,cuff=.70,strap=(.42,.62),sc='4a3024',bk=None)
    for k,sd_ in(('R',5),('L',8)):
        sh,el,wr=J['sh'+k],J['el'+k],J['wr'+k]; u=u_(el-sh); m=-1 if k=='R' else 1; P.append(armP('slv'+k,[sh-A([m*.03,0,0]),sh+u*.05,sh+u*.13,el-u*.02,el+(wr-el)*.22,el+(wr-el)*.62,wr],[.060,.072,.068,.050,.056,.044,.031],paint(S1,S2,.62,ao=.95,extra=lambda c,col: mix(col,H('3e5a5a'),sst(.012,.004,np.abs(np.abs((c.S[:,1]-.30)*.52+.012*np.sin(c.S[:,0]*6.283*4))-.018))*.75)),seg=14,nt=16,seed=sd_,up=(0,-1,0))); P.append(ringP('cuf'+k,el+(wr-el)*.70,u,.047,.100,.008,leath('4e3626',seed=3),flare=-.004,seg=16))
    hands(F,sk,None,P,.05); return P
def ell_2(name,c,r,col): return Part(name,lambda p: ell(p,c,r),A(c)-A(r)*1.1,A(c)+A(r)*1.1,.004,col,150)
PARTY=dict(knight=knight,mage=mage,rogue=rogue,barbarian=barbarian)
if __name__=='__main__': w=sys.argv[1]; bake2('bd_'+w,PARTY[w](),int(sys.argv[2]),ao=.18,floor=0.,skin=True,rays=int(os.environ.get('RAYS',64)))
