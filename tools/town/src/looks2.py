"""Worn (1) and grand (3) for the rogue, the barbarian and the bard; 2 is today's outfit with the new neck."""
import looks
from looks import *
from looks import _Head
import bard as bard_
from hair import strands
GOLD='c0924e'
ROPE=lambda: paint('a88c62','6a5438',.95,extra=lambda c,col: col*(.62+.55*(.5+.5*np.sin(c.S[:,1]*330+c.S[:,0]*6.28)))[:,None])
def ropebelt(P,pl,rx_,ry_,z,x=.03,L=(.15,.11)):
    P.append(tubeP('ropeb',[pl+A([np.sin(a)*rx_,-np.cos(a)*ry_,z+.005*np.sin(a*2)]) for a in np.linspace(0,2*np.pi,15)],[.0118]*15,ROPE(),7,2)); kx=pl+A([x,-ry_-.008,z-.004]); P.append(ell_2('b:pelvis#kn',kx,(.017,.015,.016),ROPE()))
    for i,(dx,l) in enumerate(((-.014,L[0]),(.017,L[1]))): P.append(tubeP('b:pelvis#re%d'%i,[kx,kx+A([dx*.6,-.016,-l*.4]),kx+A([dx*1.6,-.012,-l])],[.0085,.0085,.0110],ROPE(),6,3))
def rags(P,name,a,b,ra,rb,col=('a89a80','6a5e4c'),k=5,seed=0,dirt=.6,seg=13): P.append(armP(name,[a,a+(b-a)*.5,b],[ra,(ra+rb)/2+.001,rb],cloth(*col,seed=seed,extra=lambda c,cl: grime(c,mix(cl,cl*.5,sst(.34,.5,np.abs((c.S[:,1]*k+c.S[:,0])%1-.5))),.6,dirt)),seg=seg,nt=12,seed=seed,up=(0,-1,0)))
def cloak(n,col,lining,pat,L=1.02,open_=1.30,r=((0,.095),(.05,.185),(.14,.250),(.5,.320),(1,.410)),o=(0,.030,.032),amp=.024,wet=.12): return skirtP('clk',n+A(o),open_,2*np.pi-open_,list(r),L,cloth(*col,seed=6,extra=lambda c,cl: mix(pat(c,wetcol(wet,.7)(c,cl)),H(lining)*.9,(c.S[:,2]<0)*1.)),n=7,amp=amp,seed=7,sq=1.02,ns=46,nt=15,sharp=.5,thick=.010)
def edge(c,col,w=.007): return mix(col,H(GOLD),(np.abs(np.minimum(c.S[:,0],1-c.S[:,0])-.018)<w)*.92)
def masks(P,pl,L,R=(.146,.134)):
    for i,(a,z,cl,s_) in enumerate(L): d=A([np.sin(a),-np.cos(a),0]); q_=[p for p in party.halfmask(pl+d*A([*R,1])+A([0,0,z]),rz(a)@ry(.18*(-1)**i),s_,'mk%d'%i,cl) if 'pl' not in p.name]; [setattr(p,'tris',360) for p in q_]; P+=ren(q_,'pelvis')
def diamonds(k,t0,h): return lambda c: (lambda u,v: (np.abs(u)/.34+np.abs(v)/h<1)&(np.abs(u)/.20+np.abs(v)/(h*.58)>1))((c.S[:,0]*k)%1-.5,c.S[:,1]-t0)

def rogue(look):
    old=look==1; people.Head=aged(look-2); J=trig_('rogue'); F=Fig(J); n,pl=F.n,F.pl; P=[]; S1,S2='b98458','74452f'; sk=Sk(S1,S2); hc=J['head']+A([0,-.036,.125]); T1,T2='6c6a4e','8a5a4a'
    f,Q=people.rogue_head(hc); P+=Q; mk=[p for p in party.halfmask(f.w((-.08,-.50,.93)),rx(-.92)@ry(-.12),.104 if old else .116,'mk','a89c86' if old else 'd8a850') if not(old and 'pl' in p.name)]; P+=ren(mk,'Head')
    if not old:       # three plumes on tonight's mask
        for k_,(x,z,cl) in enumerate(((.30,1.55,('8e2638','4a1424')),(.46,1.36,('e4dccf','a89a8c')),(.16,1.68,('54304c','281628')))): P.append(leafP('b:Head#pm%d'%k_,[f.w((.34,-.62,.86)),f.w((x+.42,-.40,z*.88)),f.w((x+.66,.05,z*.98)),f.w((x+.70,.46,z*.82)),f.w((x+.62,.74,z*.56))],.030,cloth(*cl,k_,weave=0,extra=lambda c,col: mix(mix(col,np.minimum(col*1.5,1),(np.abs(c.S[:,0]-.5)<.05)*.7),col*.6,sst(.32,.5,np.abs(((c.S[:,1]+.2*np.abs(c.S[:,0]-.5))/.035)%1-.5))*.5)),up=tuple(A([.6,-.5,.6])),nt=11,ns=2,cup=.35,prof=((0,.12),(.15,.6),(.5,1),(.85,.8),(1,.10)),thick=.003))
    bod=F.torso((.120,.092),(.100,.086),(.108,.092),sl=.042,zc=.70); neck(F,.050,sk.p,1.,trap=old)
    LN=('9c8e74','5e5442') if old else ('e2d8c6','a0927e')
    F.add('tunic',lambda p: np.maximum(bod(p)-.009,np.maximum((p-n)[:,2]+.010+.45*np.clip(.050-np.abs(p[:,0]),0,1)*(p[:,1]<0),-(p-pl)[:,2]-.04)),pl-A([.2,.18,.08]),n+A([.2,.16,.03]),.0046,cloth(*LN,seed=2,extra=(lambda c,col: grime(c,patch(c,patch(c,col,.050,pl[2]+.235,.030,.034,T1),-.060,pl[2]+.130,.026,.030,T2,tilt=-.2),.9,.7)) if old else None),1200); F.add('chest',lambda p: np.maximum(bod(p)-.002,-(p-n)[:,2]-.10),n-A([.12,.14,.11]),n+A([.12,.05,.03]),.0050,sk.p,220); P+=F.P; F.P=[]
    if old:
        P.append(skirtP('tails',pl+A([0,0,.040]),-np.pi*.985,np.pi*.985,[(0,.120),(.2,.136),(1,.172)],.24,cloth(*LN,seed=3,extra=lambda c,col: grime(c,patch(c,col,-.080,pl[2]-.10,.030,.034,T1,tilt=.2),.7,.9)),n=9,amp=.014,seed=4,ns=56,nt=7,sharp=.7,hem=lambda a: .22*np.abs(np.sin(a*3.9))*np.abs(np.sin(a*1.7+1))+.06*np.sin(a*21)))
        ropebelt(P,pl,.132,.118,.040,-.02)
        P.append(armP('scarf0',[n+A([np.sin(a)*(.080),-np.cos(a)*.076-.004,.016-.022*np.cos(a)]) for a in np.linspace(0,2*np.pi,12)],[.030]*12,cloth('5a5a44','2e3024',seed=8,extra=lambda c,col: grime(c,col,1.4,.6)),wr=((.5,10,.007,.08),),seg=9,nt=28,seed=2))      # a hood, thrown back
        P.append(skirtP('scarfh',n+A([0,.030,.020]),1.9,2*np.pi-1.9,[(0,.060),(.4,.094),(1,.050)],.17,cloth('5a5a44','2e3024',seed=9,extra=lambda c,col: grime(c,col,1.4,.6)),n=5,amp=.012,seed=3,ns=26,nt=8,thick=.010))
        sd=nz(A([[-.62,0,.78]]))[0]; F.add('strap',lambda p: (lambda k: np.maximum(np.abs(bod(p)-.018)-.0045,np.maximum(np.abs(k[:,0]*sd[2]+(k[:,2]-.235)*sd[0])-.010,(p-n)[:,2]-.020)))(p-pl),pl-A([.22,.20,.02]),n+A([.20,.18,.04]),.0040,leath('5a4632',seed=5),420); P+=F.P; F.P=[]; F.pouch('pch',pl+A([.120,-.080,.0]),.80,(.034,.022,.038),cloth('7a6a4e','443a2c',seed=7),None); P+=F.P; F.P=[]
    else:
        CT=('4a2342','200e20'); fr=lambda z: .044+.085*sst(.12,.40,z)
        def jk(c,col): k=c.P-pl; q=np.where(k[:,1]<0,np.abs(bod.x(k))-fr(k[:,2]),9); w=(np.abs(q-.012)<.0045)|(np.abs(q-.032-.007*np.sin(k[:,2]*130))<.0032)|(np.abs(k[:,2]-.055)<.004); return mix(col,H(GOLD),w*.95)
        F.add('vst2',lambda p: (lambda k: np.maximum(np.maximum(np.abs(bod(p)-.016)-.004,np.maximum(.03-k[:,2],k[:,2]-.330+.9*np.abs(k[:,0]))),k[:,1]))(p-pl),pl-A([.20,.20,.0]),n+A([.20,.02,.0]),.0040,cloth('8e2638','4a1424',seed=4,extra=lambda c,col: (lambda k: mix(mix(col,H(GOLD),((np.abs(((k[:,0]+k[:,2])/.036)%1-.5)<.05)|(np.abs(((k[:,0]-k[:,2])/.036)%1-.5)<.05))*.75),H(GOLD),(np.abs(k[:,0])<.003)*1.))(c.P-pl)),900)
        F.add('bodice',lambda p: (lambda k: np.maximum(np.maximum(np.abs(bod(p)-.024)-.0065,np.maximum(.045-k[:,2],(p-n)[:,2]+.002)),np.where(k[:,1]<0,(fr(k[:,2])-np.abs(bod.x(k)))*.8,-1)))(p-pl),pl-A([.24,.22,-.03]),n+A([.24,.20,.03]),.0042,cloth(*CT,seed=3,extra=jk),2100); P+=F.P; F.P=[]
        P.append(skirtP('tails',pl+A([0,0,.075]),.62,2*np.pi-.62,[(0,.130),(.08,.158),(.4,.212),(1,.272)],lambda a: .46+.16*(1-np.cos(a))/2,cloth(*CT,seed=3,extra=lambda c,col: mix(edge(c,mix(wetcol(.18,.6)(c,col),H(GOLD),((np.abs(c.S[:,1]-.955)<.008)|(np.abs(c.S[:,1]-.90-.014*np.sin(c.S[:,0]*2*np.pi*14))<.006)|diamonds(14,.78,.07)(c))*.92),.008),H('8e2638')*.9,(c.S[:,2]<0)*1.)),n=8,amp=.018,seed=4,ns=60,nt=14,sharp=.7))
        P.append(skirtP('ruff',n+A([0,.012,-.004]),.62,2*np.pi-.62,[(0,.066),(1,.112)],-.105,cloth(*CT,seed=8,extra=lambda c,col: mix(mix(col,H(GOLD),((c.S[:,1]>.90)|(np.minimum(c.S[:,0],1-c.S[:,0])<.02))*.95),H('8e2638'),((c.S[:,2]<0)&(c.S[:,1]<.90))*1.)),n=5,amp=.003,seed=3,ns=30,nt=5,thick=.007))
        for i,(z,w_) in enumerate(((.012,.030),(-.022,.040),(-.062,.046))): P.append(leafP('b:spine_03#jb%d'%i,[n+A([0,-.066-.006*i,z+.012]),n+A([0,-.094-.012*i,z-.024]),n+A([0,-.108-.012*i,z-.066])],w_,cloth(*BONE,seed=i,weave=0,extra=lambda c,col: mix(col,H('b8848e'),(c.S[:,1]>.86)*.6)),nt=6,ns=6,cup=.3,prof=((0,.35),(.4,.9),(1,1.))))      # a lace fall at the throat
        F.belt('belt',.030,.10,.018,leath('3a2020',seed=2),.034,.006,bod,tris=420); F.buck('bk',F.front(0.,.030,o=.044),np.eye(3),BR(1),.026,.024,.0055); P+=F.P; F.P=[]
        P.append(cloak(n,('8e2638','4a1424'),'54304c',lambda c,col: edge(c,mix(col,H(GOLD),((np.abs(c.S[:,1]-.955)<.007)|diamonds(15,.86,.075)(c))*.92)),L=.74,open_=1.75,r=((0,.100),(.07,.180),(.2,.225),(.6,.290),(1,.345)),o=(0,.022,.020),wet=.0))
        masks(P,pl,((-1.05,-.075,'e2d8cc',.080),(-.62,-.110,'d8a850',.070)),(.178,.166))
    legs(P,J,lambda s: cloth('54493c' if old else '2a2432','2e2822' if old else '14101a',seed=s,ao=.9,extra=(lambda c,col,s=s: grime(c,patch(c,col,J['hip'+'RL'[s-1]][0]*1.06,J['knR'][2]+(.10 if s==1 else .02),.030,.036,T1 if s==1 else T2),.5,.7)) if old else None),r=(.058,.074,.064,.056,.045))
    if old: boots(F,P,leath('54402f',seed=11,grad=(.0,.34,'3a4030')),None,size=.93,cuff=.42,strap=(),bk=None); [rags(P,'shin'+k,J['kn'+k]+(J['an'+k]-J['kn'+k])*.42,J['kn'+k]+(J['an'+k]-J['kn'+k])*.78,.058,.055,('8a7e66','544a3a'),6,4,.9) for k in 'RL']
    else:
        boots(F,P,leath('241a20',seed=11,grad=(.0,.16,'3a4030')),None,size=.97,cuff=.86,strap=(.30,.62),fold=(leath('8e2638',seed=13),.068),bk=BR(1))
    for k,sd_,sh,el,wr,m,u,t in limbs(J):
        if old:
            P.append(armP('slv'+k,[sh-A([m*.03,0,0]),sh+u*.035,sh+u*.10,el,el+(wr-el)*.22],[.044,.052,.050,.046,.050],cloth(*LN,seed=sd_,extra=lambda c,col,m=m: grime(c,patch(c,col,m*.29,J['shR'][2]-.002,.024,.024,T2 if m<0 else T1),1.3,.6)),wr=((.45,4,.006,.09),(.90,3,.007,.05)),seg=16,nt=20,seed=sd_,up=(0,-1,0))); F.fore(k,sk.p,(.036,.0235)); rags(P,'wrp%s'%k,el+(wr-el)*.55,el+(wr-el)*.98,.034,.028,k=6,seed=sd_)
        else:
            P.append(armP('slv'+k,[sh-A([m*.03,0,0]),sh+u*.035,sh+u*.10,el,el+(wr-el)*.62],[.046,.060,.052,.045,.043],cloth(*CT,seed=sd_,extra=lambda c,col: mix(col,H(GOLD),((np.abs(c.S[:,1]-.27)<.010)|(np.abs(c.S[:,1]-.23-.014*np.sin(c.S[:,0]*2*np.pi*6))<.006))*.9)),wr=((.55,4,.006,.09),),seg=16,nt=22,seed=sd_,up=(0,-1,0)))
            P.append(ringP('cuf'+k,el+(wr-el)*.60,u,.050,.105,.008,cloth('8e2638','4a1424',seed=sd_,extra=lambda c,col: mix(col,H(GOLD),((np.abs(np.abs(c.S[:,1]-.5)-.42)<.035)|diamonds(6,.5,.26)(c))*.92)),flare=.020,seg=22)); P.append(ruffP('lace'+k,el+(wr-el)*.90,aim((0,0,0),u),.031,.062,10,.010,cloth(*BONE,seed=4,weave=0),droop=-.012,k=4,nt=2)); F.fore(k,sk.p,(.030,.0225))
    P+=F.P; F.P=[]; hands(F,sk,None if old else '2a1820',P,.060); return P

def beard(P,w,S,rg,HC,big,rings):
    for k in range(17):
        a=(k-8)/8*1.45; x=np.sin(a)*.60; y=-.46-.46*np.cos(a); z=-.66-.12*np.cos(a); L=.52*big*(1-.30*abs(a)/1.45)*rg.uniform(.9,1.1); P.append(lock('hbd%d'%k,[w.w(p) for p in((x,y+.06,z+.14),(x*1.06,y-.10,z-.04),(x*.98,y-.14,z-.04-L*.55),(x*.72,y-.08,z-.04-L))],.150*S,strands(*HC,k+3),.55,up=(np.sin(a),-np.cos(a),0),seg=6,sub=4,prof=((0,.4),(.2,1),(.6,.85),(1,.06))))
    for m in(-1,1):
        for k in range(3): x0=.02+.05*k; P.append(lock('hbdm%d%d'%(m,k),[w.w(p) for p in((m*x0,-1.03+.04*k,-.53),(m*(x0+.14),-1.0+.05*k,-.60),(m*(x0+.26),-.88+.05*k,-.72),(m*(x0+.32),-.80+.04*k,-.90))],.085*S,strands(*HC,k),.5,up=(0,-1,.2),seg=6,sub=3))
        for j in range(rings):
            xx=.20+.20*j; e=1.56+.22*(rings>1)-.16*j; P.append(tubeP('hbdb%d%d'%(m,j),[w.w((m*xx,-.96+.10*j,-1.06)),w.w((m*(xx+.01),-1.00+.10*j,-1.30)),w.w((m*(xx-.01),-.98+.10*j,-e))],[.022,.019,.010],strands(*HC,9),7,4))
            for q in range(1 if rings==1 else 2): P.append(ringP('hbdr%d%d%d'%(m,j,q),w.w((m*(xx+.005),-.99+.10*j,-1.40+.20*q+(.10 if rings==1 else 0)-.10*0)),(0,0,1),.020,.020,.005,BR(2),seg=9))
def bare(F,J,S1,S2,ink,tat=lambda c,col: col):
    """his chest and both arms as one skin, so nothing opens at the shoulder when he lifts them"""
    n,pl=F.n,F.pl; bod=F.bod; sh,el,wr=J['shL'],J['elL'],J['wrL']; u=u_(el-sh); x0=sh[0]-.03; x1=wr[0]
    def f(p):
        m=np.stack([np.abs(p[:,0]),p[:,1],p[:,2]],1); t=np.maximum(bod(p)-.002,np.maximum((p-n)[:,2]-.02,-(p-pl)[:,2]+.01))
        a=chain(m,[sh+u*.03,sh+u*.13,el-u*.02,el+u*.050,el+(wr-el)*.62,wr+u*.004],[.068,.069,.049,.054,.043,.030],.02); a=su(a,ell(m,sh+u*.030+A([0,0,.006]),(.082,.070,.070)),.03); a=su(a,ell(m,sh+u*.125+A([0,-.012,.012]),(.075,.050,.050)),.03)
        return su(t,a,.045)
    def col(c,cl):
        k=c.P-pl; cl=tat(c,mix(cl,H('5a3422'),sst(.62,.80,fbm(k*A([90,90,26]),1.,2,3))*sst(.12,.02,np.abs(k[:,0]))*sst(.20,.30,k[:,2])*(k[:,1]<0)*.5)); t=(np.abs(c.P[:,0])-x0)/(x1-x0); q=type('q',(),{})(); q.S=np.stack([np.arctan2(c.P[:,1]-sh[1],c.P[:,2]-sh[2])/(2*np.pi)+.5,t],1); return mix(cl,ink(q,cl),(t>.16)*1.)
    F.add('bare',f,A([-x1-.02,-.24,pl[2]-.02]),A([x1+.02,.22,n[2]+.10]),.0056,paint(S1,S2,.62,extra=col,ao=.62),4200)
def INK(old): return lambda c,col: mix(col,H('3e5a5a' if old else '2e6460'),(sst(.012,.004,np.abs(np.abs((c.S[:,1]-.30)*.52+.012*np.sin(c.S[:,0]*6.283*4))-.018)) if old else np.clip(sst(.012,.004,np.abs(np.abs((c.S[:,1]-.30)*.52+.012*np.sin(c.S[:,0]*6.283*4))-.018))+sst(.010,.003,np.abs(np.abs((c.S[:,1]-.44)*.52+.016*np.sin(c.S[:,0]*6.283*3))-.012))+sst(.010,.003,np.abs((c.S[:,1]-.20)*.52+.012*np.sin(c.S[:,0]*6.283*5))),0,1))*(.45 if old==1 else .75 if old==2 else .85))
def barbarian(look):
    old=look==1; people.Head=aged(look-2); J=trig_('barbarian'); F=Fig(J); n,pl=F.n,F.pl; P=[]; S1,S2='c28a66','8a5040'; sk=Sk(S1,S2); hc=J['head']+A([0,-.036,.128]); HC=('6a4226','2a140c','b4824e') if old else ('6a4632','2c1812','c8b098'); T1,T2='6c6a4e','8a5a4a'
    f,Q,w=people.barbarian_head(hc); P+=Q; rg=np.random.default_rng(4); beard(P,w,f.S,rg,HC,.80 if old else 1.25,0 if old else 2)
    bod=F.torso((.182,.132),(.150,.120),(.146,.118),sl=.064,zc=.70); neck(F,.064,sk.p,1.)
    tat=lambda c,col: col if old else mix(col,H('2e6460'),((np.abs(np.abs(c.P[:,0])-.075-.020*np.sin((c.P[:,2]-pl[2])*60))<.0045)|(np.abs(np.abs(c.P[:,0])-.052-.020*np.sin((c.P[:,2]-pl[2])*60))<.0030))*(c.N[:,1]<0)*(c.P[:,2]>pl[2]+.20)*.8)
    bare(F,J,S1,S2,INK(1 if old else 0),tat); P+=F.P; F.P=[]
    if old:
        sd=nz(A([[-.62,0,.78]]))[0]; F.add('strap',lambda p: (lambda k: np.maximum(np.abs(bod(p)-.012)-.006,np.maximum(np.abs(k[:,0]*sd[2]+(k[:,2]-.235)*sd[0])-.030,np.maximum((p-n)[:,2]-.020,-k[:,2]))))(p-pl),pl-A([.28,.24,.02]),n+A([.28,.22,.05]),.0052,cloth('6a5c44','3a3024',seed=5,extra=lambda c,col: grime(c,patch(c,col,-.030,pl[2]+.225,.024,.022,T1),1.,.6)),800); P+=F.P; F.P=[]
        ropebelt(P,pl,.182,.156,.046,.04,(.19,.14))
        P.append(skirtP('skrt',pl+A([0,0,.040]),-np.pi*.985,np.pi*.985,[(0,.156),(.2,.180),(1,.222)],.36,cloth('6a5a44','362e24',seed=3,extra=lambda c,col: wetcol(.44,.9)(c,grime(c,patch(c,patch(c,col,-.100,pl[2]-.13,.040,.046,T1,tilt=.2),.105,pl[2]-.17,.036,.036,T2,tilt=-.2),.7,.9))),n=10,amp=.022,seed=8,ns=60,nt=9,sharp=.9,hem=lambda a: .20*np.abs(np.sin(a*3.7))*np.abs(np.sin(a*1.9+1))+.07*np.sin(a*19)))
        cp=skirtP('clk',n+A([.0,.020,.034]),2.02,2*np.pi-2.02,[(0,.090),(.14,.150),(.36,.212),(1,.240)],lambda a: .20+.18*(1-np.cos(a))/2,leath('6a5440',seed=6),n=6,amp=.016,seed=7,sq=1.02,ns=44,nt=9,hem=lambda a: .24*np.sin(a*7)+.12*np.sin(a*15+1),fs=.15,thick=.012); P.append(cp); P.append(tubeP('b:spine_03#tie',[n+A([-.105,-.062,.012]),n+A([-.03,-.146,-.050]),n+A([.05,-.146,-.048]),n+A([.110,-.060,.014])],[.0075]*4,ROPE(),6,4))
    else:
        PL=('7a2636','3c1220')
        F.add('vest',lambda p: (lambda k: np.maximum(np.maximum(np.abs(bod(p)-.019)-.011,np.maximum(-k[:,2]-.02,(p-n)[:,2]+.02)),np.where(k[:,1]<0,(.070+.10*sst(.10,.36,k[:,2])-np.abs(k[:,0]))*.8,-1)))(p-pl),pl-A([.28,.24,.04]),n+A([.28,.22,.02]),.0054,leath('4a2e24',seed=6),1300); P+=F.P; F.P=[]
        F.belt('belt',.052,.0,.042,leath('3a2018',seed=2),.036,.010,bod,tris=700); P+=F.P; F.P=[]; d0=pl+A([0,-.182,.054])      # a belt plate the size of a hand: the sun going into the marsh
        P.append(ringP('b:pelvis#pr',d0,(0,-1,.04),.066,.016,.012,BR(2),seg=26)); P.append(ell_2('b:pelvis#pd',d0+A([0,-.002,0]),(.062,.014,.062),lambda c: (lambda x,z: (lambda q: dict(c=mix(mix(H('8a5a30'),H('d8a860'),((np.abs(np.sin(np.arctan2(x,z)*6))<.35)&(q>.42))|(q<.34)),H('4a2e1a'),(z<-.012)*(.5+.5*np.sin(z*600))),r=.40,m=.6,e=0.))(np.sqrt(x*x+z*z)/.062))(c.P[:,0]-d0[0],c.P[:,2]-d0[2])))
        for i,a in enumerate((-1.25,-.85,.85,1.25)): P.append(ringP('b:pelvis#bs%d'%i,pl+A([np.sin(a)*.196,-np.cos(a)*.166,.052]),(np.sin(a),-np.cos(a),0),.026,.012,.010,BR(i),seg=8))
        plaid=lambda c,col: (lambda u,v: mix(mix(mix(col,H('2c4a48'),((np.abs(u)<.16)*.55+(np.abs(v)<.16)*.55)),H(GOLD),((np.abs(np.abs(u)-.30)<.035)|(np.abs(np.abs(v)-.30)<.035))*.8),H(GOLD),(np.abs(c.S[:,1]-.955)<.014)*.95))((c.S[:,0]*13)%1-.5,(c.S[:,1]*4)%1-.5)
        P.append(skirtP('skrt',pl+A([0,0,.030]),-np.pi*.985,np.pi*.985,[(0,.160),(.2,.190),(1,.262)],.46,cloth(*PL,seed=3,extra=lambda c,col: wetcol(.30,.6)(c,plaid(c,col))),n=12,amp=.020,seed=8,ns=40,nt=8,sharp=.9))
        P.append(leafP('ropebf',[pl+A([0,-.196,.0]),pl+A([0,-.232,-.18]),pl+A([0,-.262,-.42])],.070,leath('4a2e24',seed=4) if 0 else cloth('5a3628','2e1a14',seed=4,weave=0,extra=lambda c,col: mix(col,H(GOLD),((np.abs(np.abs(c.S[:,0]-.5)-.43)<.022)|(np.abs(np.abs(c.S[:,0]-.5)/.30+np.abs(c.S[:,1]-.62)/.17-1)<.09)|(np.abs(np.abs(c.S[:,0]-.5)/.15+np.abs(c.S[:,1]-.62)/.085-1)<.14)|(np.abs(c.S[:,1]-.955)<.012))*.92)),nt=8,ns=6,cup=.12,prof=((0,.8),(.6,1),(.92,1),(1,.7)),thick=.006))
        P.append(skirtP('clk',n+A([.0,.020,.040]),1.15,2*np.pi-1.15,[(0,.110),(.06,.215),(.15,.290),(.5,.350),(1,.440)],1.02,cloth('46542f','2a3420',seed=6,weave=0,extra=lambda c,col: mix(wetcol(.14,.8)(c,mix(col,H('5c6a3a'),sst(.35,.75,fbm(c.P*A([1,1,.35]),30,3,5))*.5)),H('5a4030'),(c.S[:,2]<0)*1.)),n=8,amp=.026,seed=7,sq=1.02,ns=36,nt=11,sharp=.6,thick=.013,hem=lambda a: .03*np.sin(a*9)+.03*np.sin(a*17+1)))
        ck=P[-1]
        for i in range(48):
            t=.10+.86*((i*.6180)%1); a=1.22+(2*np.pi-2.44)*(((i*.7549)%1)+rg.uniform(-.012,.012)); q=ck.f(A([(a-1.15)/(2*np.pi-2.30)]),A([t]))[0]; d=A([np.sin(a),-np.cos(a),.0]); L=rg.uniform(.13,.21)*(1. if t<.85 else .6); p=leafP('clk%d'%i,[q+d*.006+A([0,0,.02]),q+d*.030+A([0,0,-L*.4]),q+d*.016+A([rg.uniform(-.02,.02),0,-L])],rg.uniform(.021,.031),cloth(*[('66743c','36442a'),('7d8246','464e2c'),('4e6038','2a3822'),('8a8248','504e2e')][i%4],seed=i,weave=0),up=d,nt=3,ns=2,cup=.5,prof=((0,.5),(.4,1),(1,.05))); P.append(p)
        for i in range(54):         # a pale fur collar over the lot
            a=.55+(2*np.pi-1.10)*(i+.5)/54+rg.uniform(-.04,.04); d=A([np.sin(a),-np.cos(a),0]); r0=.092+.062*np.abs(np.sin(a))+.034*(i%3); o_=n+d*r0+A([0,.012,.062-.026*(i%3)]); L=rg.uniform(.075,.115); P.append(leafP('shawlf%d'%i,[o_,o_+d*.050+A([0,0,-L*.25]),o_+d*.062+A([rg.uniform(-.01,.01),0,-L])],.044,cloth(*[('c8b89a','7a6a54'),('b0a084','6a5a46'),('d8ccb4','8a7a62')][i%3],seed=i,weave=0,extra=lambda c,col: mix(col*(.80+.35*(.5+.5*np.sin(c.S[:,0]*34)))[:,None],np.minimum(col*1.3,1),sst(.6,1.,c.S[:,1])*.5)),up=d+A([0,0,.4]),nt=4,ns=2,cup=.4,prof=((0,.8),(.4,1),(.8,.6),(1,.06))))
        for m in(-1,1): P.append(ringP('b:clavicle_%s#pn'%('l' if m>0 else 'r'),n+A([m*.105,-.172,-.030]),(m*.35,-1,.2),.034,.014,.009,BR(6),seg=16))
        P.append(tubeP('b:spine_03#chn',[n+A([-.100,-.182,-.036]),n+A([0,-.196,-.082]),n+A([.100,-.182,-.036])],[.0095]*3,metal('b98a4a','6a4a28',.42,.6,.5,3,extra=lambda c,o: dict(c=o['c']*(.55+.6*(np.sin(c.S[:,1]*110)>-.2))[:,None],r=o['r'],m=o['m'])),7,8))
    legs(P,J,lambda s: cloth('54493c' if old else '3c3430','2e2822' if old else '1e1a1a',seed=s,extra=(lambda c,col: grime(c,col,.6,.8)) if old else None),r=(.074,.092,.078,.070,.056)); wr_=lambda a_,b_: paint(a_,b_,.95,extra=lambda c,col: mix(mix(col,col*.45,sst(.36,.5,np.abs(((c.P[:,2]+c.P[:,1]*.45+.25*c.P[:,0])/.026)%1-.5))),H('4a4634'),sst(.12,.0,c.P[:,2])*.7))
    if old: boots(F,P,wr_('8f8570','5e5548'),None,'3a2a20',size=1.10,cuff=.46,strap=(.30,),sc='6a5438',bk=None)
    else:
        boots(F,P,leath('4a2e24',seed=11,grad=(.0,.20,'3a4030')),None,'2a1c16',size=1.18,cuff=.72,strap=(.42,.62),sc='2e1a14',bk=BR(1),fold=(paint('c8b89a','7a6a54',.95,extra=lambda c,col: col*(.75+.4*fbm(c.P*A([1,1,.3]),90,2,3))[:,None]),.086))
        for k in 'RL': kn=J['kn'+k]; P.append(dome('b:calf_%s#kc'%k.lower(),kn+A([0,-.060,.004]),(0,-1,.12),.066,.040,POL(7),14,.007,5))
    for k,sd_,sh,el,wr,m,u,t in limbs(J):
        if old: rags(P,'wrp'+k,el+(wr-el)*.45,el+(wr-el)*.98,.050,.036,k=6,seed=sd_)
        else:
            P.append(ringP('cuf'+k,el+(wr-el)*.62,u,.048,.150,.008,POL(12+sd_,.90),flare=.012,seg=18))
            for j in(.40,.62,.84): P.append(ringP('b:lowerarm%s#rb%d'%(t,int(j*100)),el+(wr-el)*j,u,.058+.004*j,.013,.006,BR(4),seg=11))
            P.append(ringP('b:upperarm%s#ar'%t,sh+u*.165,u,.066,.024,.007,BR(5),seg=18))
    hands(F,sk,None,P,.05); [setattr(p,'tris',dict(bare=3900,neck=750,hair_mass=1200,bootR=950,bootL=950)[p.name]) for p in P if not old and p.name in('bare','neck','hair_mass','bootR','bootL')]; return P

def bard(look):
    old=look==1; people.Head=aged(look-2); J=trig_('bard'); F=Fig(J); n,pl=F.n,F.pl; P=[]; sk=Sk(BSK['skin'],BSK['skin2']); hc=J['head']+A([0,-.036,.125]); T1,T2='6c6a4e','8a6a4a'
    f,Q,cap=people.bard_head(hc); P+=Q; hat=bard_.beret(cap); DB=('6e5a5e','3e3034') if old else ('7a2036','3a0e1e'); BK=('5a4a4c','322628') if old else ('4e2a4a','221022')
    if old:
        P+=[p for p in hat if not p.name.startswith(('hplm','hpin','hband'))]; h_=P[-1]; h_.col=cloth('5e5050','342a2a',seed=3,extra=lambda c,col: grime(c,col,1.7,.7))
        o=cap.w((.04,.10,.92)); s=cap.S; T=cap.R@ry(.24)@rx(-.10); v=lambda x,y,z: o+(A([x,y,z])*s)@T.T; P.append(leafP('hplmx',[v(.78,-.66,-.04),v(1.0,-.36,.36),v(1.24,-.10,.46),v(1.42,.02,.16)],.015,cloth('8a8480','544e4c',weave=0),up=T@A([.7,-.3,.6]),nt=7,ns=2,cup=.35,prof=((0,.2),(.3,1),(.7,.7),(1,.1)),thick=.003))      # one bent feather
    else:
        P+=[p for p in hat if not p.name.startswith('hplm')]; h_=next(p for p in P if p.name=='hat'); h_.col=paint('5e1a30','2a0a16',.92,extra=lambda c,col: mix(col,np.minimum(col*1.7+.02,1),sst(.3,.9,1-np.abs(c.N[:,1]))*.12),ao=.95); hb=next(p for p in P if p.name=='hband'); hb.col=cloth('2a1428','140814',seed=4,extra=lambda c,col: mix(col,H(GOLD),((np.abs(np.abs(c.S[:,1]-.5)-.38)<.07)|(np.abs(np.abs((c.S[:,0]*22)%1-.5)-np.abs(c.S[:,1]-.5)*1.1)<.08))*.95))
        o=cap.w((.04,.10,.92)); s=cap.S; T=cap.R@ry(.24)@rx(-.10); v=lambda x,y,z: o+(A([x,y,z])*s)@T.T
        for k_,(L,a,w_,cl) in enumerate(((3.1,.0,.034,('ece4da','a89a9c')),(2.6,.32,.032,('c0924e','6a4a28')),(2.1,.62,.028,('8e2638','4a1424')),(2.7,-.30,.030,('5a80a0','2a3c50')))): P.append(leafP('hplm%d'%k_,[v(.78,-.66,-.04),v(1.02+.1*a,-.30,.50+a*.2),v(1.12+.2*a,.45*L/2.5,1.02+.3*a),v(1.0+.5*a,.45+L*.42,.92+.25*a),v(.86+.7*a,.45+L*.62,.45+.2*a)],w_,cloth(*cl,k_,weave=0,extra=lambda c,col: mix(mix(col,np.minimum(col*1.4+.05,1),(np.abs(c.S[:,0]-.5)<.05)*.8),col*.62,sst(.32,.5,np.abs(((c.S[:,1]+.20*np.abs(c.S[:,0]-.5))/.035)%1-.5))*.5*(np.abs(c.S[:,0]-.5)>.06))),up=T@A([.7,-.3,.6]),nt=12,ns=2,cup=.35,prof=((0,.10),(.12,.55),(.45,1),(.8,.8),(1,.08)),thick=.003))
        P.append(ringP('hoop2',cap.w((.86,-.02,-.36))-A([0,0,.010]),(1,0,0),.013,.004,.003,BR(5),seg=12)); P[-1].name='b:Head#hp'
    bod=F.torso((.132,.098),(.110,.090),(.114,.096),sl=.044,zc=.70); neck(F,.050,sk.p,1.,trap=old)
    def vc(c,col):
        k=c.P-pl; x=bod.x(k); z=k[:,2]
        if old: col=patch(c,patch(c,col,.040,pl[2]+.150,.028,.032,T1),-.056,pl[2]+.255,.026,.026,T2,tilt=-.2); return grime(c,mix(col,H('2a1c1c'),(np.abs(x)<.0035)*(c.N[:,1]<-.2)*.9),.9,.6)
        q=np.maximum(np.abs(((x+z)/.040)%1-.5),np.abs(((x-z)/.040)%1-.5)); col=mix(col,H(GOLD),(q>.462)*.85); return mix(col,H('2a0a14'),(np.abs(x)<.0035)*(c.N[:,1]<-.2)*.9)
    F.add('vest',lambda p: np.maximum(bod(p)-.010,np.maximum((p-n)[:,2]+(.012 if not old else .004),-(p-pl)[:,2]-.030+.35*np.abs((p-pl)[:,0]))),pl-A([.2,.18,.12]),n+A([.2,.16,.03]),.0044,paint(*DB,.72 if not old else .92,extra=vc,ao=.9),1300)
    for i in range(3 if old else 6):
        z=(.10,.162,.286)[i] if old else .095+.054*i; c=F.front(0,z,o=.013); F.bx('btn%d'%i,lambda p,c=c: ell(p,c,(.0085,.006,.0085)),(c,),.013,.0024,paint('8a7a60','4a4030') if old else BR(i),44)
    fr=lambda z: .058+.060*sst(.10,.40,z)
    def bc(c,col): k=c.P-pl; q=np.where(k[:,1]<0,np.abs(bod.x(k))-fr(k[:,2]),9); return mix(col,H(GOLD),((np.abs(q-.012)<.0045)|(np.abs(q-.032-.007*np.sin(k[:,2]*130))<.0032))*.95) if not old else grime(c,patch(c,col,.090,pl[2]+.215,.024,.034,T2,tilt=.2),.9,.6)
    def cb(p): k=p-pl; return np.maximum(np.maximum(np.abs(bod(p)-.024)-.0060,np.maximum(-(k[:,2]+.010),(p-n)[:,2]+.004)),np.where(k[:,1]<0,(fr(k[:,2])-np.abs(bod.x(k)))*.8,-1))
    F.add('bodice',cb,pl-A([.24,.22,.03]),n+A([.24,.20,.03]),.0044,cloth(*BK,seed=3,extra=bc),1900); P+=F.P; F.P=[]
    def tl(c,col):
        if old: return mix(wetcol(.44,.9)(c,grime(c,patch(c,patch(c,col,-.150,pl[2]-.15,.036,.040,T1,tilt=.2),.140,pl[2]-.11,.030,.034,T2),.7,.8)),H('3a2e2e'),(c.S[:,2]<0)*1.)
        s_,t=c.S[:,0],c.S[:,1]; u=(s_*13)%1-.5; nt_=((u/.16)**2+((t-.80)/.030)**2<1)|((np.abs(u-.135)<.030)&(t<.80)&(t>.67))|((np.abs(u-.20+.5*(t-.70))<.035)&(np.abs(t-.70)<.030)); st=np.min([np.abs(t-q) for q in(.72,.76,.80,.84,.88)],0)<.0032; return mix(edge(c,mix(wetcol(.14,.6)(c,col),H(GOLD),(nt_|st|(np.abs(t-.955)<.008))*.92),.008),H('7a2036'),(c.S[:,2]<0)*1.)      # a stave along the hem, and a tune on it
    P.append(skirtP('tails',pl+A([0,0,.030]),.58,2*np.pi-.58,[(0,.132),(.06,.160),(.22,.182),(.55,.220),(1,.250 if old else .290)],(lambda a: .34+.08*(1-np.cos(a))/2) if old else (lambda a: .50+.14*(1-np.cos(a))/2),cloth(*BK,seed=3,extra=tl),n=8,amp=.022,seed=4,ns=48 if old else 38,nt=12 if old else 9,sharp=.8,hem=(lambda a: .18*np.abs(np.sin(a*3.7))*np.abs(np.sin(a*1.9+1))+.05*np.sin(a*19)) if old else None))
    if old: ropebelt(P,pl,.150,.134,.046,-.03)
    else: F.belt('belt',.045,.0,.021,leath('3a2020',seed=2),.034,.006,bod,tris=460); F.buck('bk',F.front(0.,.045,o=.042),np.eye(3),BR(1),.030,.027,.0060); F.pouch('pch',pl+A([-.140,-.050,.000]),-.95,(.034,.022,.038),leath('6a2a34',seed=7),BR(4))
    sd=nz(A([[.62,0,.78]]))[0]; F.add('strap',lambda p: (lambda k: np.maximum(np.abs(bod(p)-.036)-.0045,np.maximum(np.abs(k[:,0]*sd[2]+(k[:,2]-.235)*sd[0])-(.011 if old else .018),(p-n)[:,2]-.045)))(p-pl),pl-A([.22,.20,.06]),n+A([.20,.18,.05]),.0040,ROPEC if old else leath('5a1c2a',seed=5),620); P+=F.P; F.P=[]
    legs(P,J,lambda s: cloth('5a5048' if old else '2c2430','332c28' if old else '16101a',seed=s,ao=.9,extra=(lambda c,col,s=s: grime(c,patch(c,col,J['hip'+'RL'[s-1]][0]*1.06,J['knR'][2]+(.02 if s==1 else .10),.032,.038,T2 if s==1 else T1),.5,.7)) if old else None))
    if old: boots(F,P,leath('54402f',seed=11,grad=(.0,.34,'3a4030')),None,cuff=.42,size=.97,strap=(),bk=None); [rags(P,'shin'+k,J['kn'+k]+(J['an'+k]-J['kn'+k])*.40,J['kn'+k]+(J['an'+k]-J['kn'+k])*.76,.062,.059,('9a8c72','5e5444'),6,4,.9) for k in 'RL']
    else: boots(F,P,leath('3a1c22',seed=11,grad=(.0,.18,'3a4030')),None,size=1.02,cuff=.72,strap=(.34,.56),fold=(leath('c0924e',seed=13),.074),bk=BR(1))
    for k,sd_,sh,el,wr,m,u,t in limbs(J):
        if old:
            P.append(armP('slv'+k,[sh-A([m*.030,0,-.004]),sh+u*.03,sh+u*.12,el,el+(wr-el)*.50],[.050,.058,.054,.047,.046],cloth(*BK,seed=sd_,extra=lambda c,col,m=m: grime(c,patch(c,col,m*.30,J['shR'][2]-.002,.026,.026,T2 if m<0 else T1),1.3,.6)),wr=((.55,4,.006,.09),),seg=16,nt=20,seed=sd_,up=(0,-1,0))); F.bx('arm'+k,lambda p,a=el+(wr-el)*.40,b=wr: cone(p,a,b,.032,.0215),(el,wr),.04,.0036,sk.p,220); rags(P,'wrp'+k,el+(wr-el)*.60,el+(wr-el)*.97,.036,.030,k=5,seed=sd_)
        else:
            sl=lambda c,col: mix(col,H(GOLD),sst(.10,.16,np.cos(c.S[:,0]*2*np.pi*7)-.58)*sst(.08,.14,c.S[:,1])*sst(.94,.88,c.S[:,1])*.95)
            P.append(armP('puff'+k,[sh-A([m*.034,0,-.004]),sh+u*.020,sh+u*.085,sh+u*.150,sh+u*.170],[.054,.080,.094,.072,.046],cloth(*DB,seed=sd_,extra=sl),seg=28,nt=11,seed=sd_,up=(0,-1,0),flute=lambda th,t: .0070*np.cos(th*7)*np.sin(np.pi*np.clip(t,0,1)))); P.append(ringP('pbnd'+k,sh+u*.170,u,.049,.018,.008,BR(3),seg=16))
            P.append(armP('slv'+k,[sh+u*.165,el-u*.03,el+u*.03,el+(wr-el)*.62],[.046,.047,.046,.045],cloth(*BK,seed=sd_+1,extra=lambda c,col: mix(col,H(GOLD),(np.abs(np.abs(((c.S[:,1]*7)%1)-.5)-np.abs(((c.S[:,0]*4)%1)-.5))<.06)*.75)),wr=((.42,4,.0045,.085),),seg=18,nt=22,seed=sd_,up=(0,-1,0)))
            P.append(ringP('cuf'+k,el+(wr-el)*.64,u,.052,.080,.007,cloth(*DB,seed=sd_,extra=lambda c,col: mix(col,H(GOLD),((np.abs(np.abs(c.S[:,1]-.5)-.40)<.045)|diamonds(7,.5,.24)(c))*.92)),flare=.022,seg=24)); P.append(ruffP('lace'+k,el+(wr-el)*.90,aim((0,0,0),u),.031,.066,11,.011,cloth(*BONE,seed=4,weave=0),droop=-.012,k=4,nt=2)); F.bx('arm'+k,lambda p,a=el+(wr-el)*.55,b=wr: cone(p,a,b,.028,.0200),(el,wr),.03,.0040,paint('4a1e28',None,.6),140)
    P+=F.P; F.P=[]; hands(F,sk,None if old else '4a1e28',P,.052)
    if old: P.append(armP('scarf0',[n+A([np.sin(a)*(.072),-np.cos(a)*.070-.004,.026-.016*np.cos(a)]) for a in np.linspace(0,2*np.pi,12)],[.021]*12,cloth('6c6a4e','3a3828',seed=8,extra=lambda c,col: grime(c,col,1.4,.6)),wr=((.5,10,.005,.08),),seg=8,nt=26,seed=2)); P+=reedcape(n,J,1,rows=((.084,.090,10,.0),(.096,.105,12,.050)),span=(-.42,3.0))
    else:
        for j,(rr,dz) in enumerate(((.128,.030),(.114,.052))): P.append(ruffP('ruff%d'%j,n+A([.0,-.010,dz]),aim((0,0,0),u_(A([.0,-.28,1.]))),.052,rr,16,.0125,cloth(*BONE,seed=9+j,weave=0,extra=lambda c,col: mix(col,H(GOLD),sst(.93,.96,c.S[:,1])*.85)),droop=.006,k=4,gap=.0))
        P.append(cloak(n,('2c4a58','142430'),'7a2036',lambda c,col: edge(c,mix(col,H(GOLD),((np.abs(c.S[:,1]-.955)<.007)|(np.abs(c.S[:,1]-.90)<.0035)|diamonds(17,.80,.055)(c))*.92)),L=.98,open_=1.42))
    return P
ROPEC=paint('a88c62','6a5438',.95,extra=lambda c,col: col*(.70+.45*(.5+.5*np.sin((c.P[:,0]+c.P[:,2])*330)))[:,None])
_t=looks.trig_
def trig_(n):
    if n!='bard': return _t(n)
    J=bard_.trig(); J['head']=J['head']+A([0,-.003,-.011]); return J
def today(fn,who,r,s1,s2):
    def g(): people.Head=_Head; bard_.neck=neck2; bard_.trig=(lambda t=bard_.trig: (lambda: (lambda J: (J.__setitem__('head',J['head']+A([0,-.003,-.011])),J)[1])(t())))() if who=='bard' else bard_.trig; P=fn(); J=trig_('rogue' if who=='rogue' else 'barbarian') if who!='bard' else bard_.trig(); return reneck(P,J,r,Sk(s1,s2).p,1.,trap=who=='barbarian')
    return g
def barbarian2():
    """today's outfit, with the moss cape hung behind him from two pins, so his arms and the axe are clear"""
    P=[p for p in today(party.barbarian,'barbarian',.064,'c28a66','8a5040')() if not p.name.startswith(('shawl','reed','b:spine_03#pin','chest','slv'))]; J=trig_('barbarian'); n=J['neck']; F=Fig(J); bod=F.torso((.182,.132),(.150,.120),(.146,.118),sl=.064,zc=.70); pl=F.pl; bare(F,J,'c28a66','8a5040',INK(2))
    P=[p for p in P if p.name!='vest']; F.add('vest',lambda p: (lambda k: np.maximum(np.maximum(np.abs(bod(p)-.019)-.011,np.maximum(-k[:,2]-.02,(p-n)[:,2]+.02)),np.where(k[:,1]<0,(.075+.10*sst(.10,.36,k[:,2])-np.abs(k[:,0]))*.8,-1)))(p-pl),pl-A([.28,.24,.04]),n+A([.28,.22,.02]),.0054,leath('5a4030',seed=6),1300)      # stands clear of the skin
    P+=F.P; rg=np.random.default_rng(9)
    ck=skirtP('clk',n+A([.0,.034,.034]),1.66,2*np.pi-1.66,[(0,.108),(.07,.182),(.18,.226),(.6,.290),(1,.350)],.78,cloth('4a5a34','2a3420',seed=6,weave=0,extra=lambda c,col: mix(mix(col,H('66763e'),sst(.35,.75,fbm(c.P*A([1,1,.35]),30,3,5))*.5),H('5a4030'),(c.S[:,2]<0)*1.)),n=6,amp=.018,seed=7,sq=1.02,ns=48,nt=16,sharp=.6,thick=.012,hem=lambda a: .06*np.sin(a*9)+.05*np.sin(a*17+1)); P.append(ck)
    for i in range(62):
        t=.12+.80*((i*.6180)%1); a=1.76+(2*np.pi-3.52)*((i*.7549)%1); q=ck.f(A([(a-1.66)/(2*np.pi-3.32)]),A([t]))[0]; d=A([np.sin(a),-np.cos(a),.0]); L=rg.uniform(.10,.16); P.append(leafP('clk%d'%i,[q+d*.005+A([0,0,.02]),q+d*.022+A([0,0,-L*.4]),q+d*.012+A([0,0,-L])],rg.uniform(.015,.024),cloth(*[('66743c','36442a'),('7d8246','464e2c'),('4e6038','2a3822')][i%3],seed=i,weave=0),up=d,nt=3,ns=2,cup=.5,prof=((0,.5),(.4,1),(1,.05))))
    for m in(-1,1): P.append(ell_2('b:clavicle_%s#pn'%('l' if m>0 else 'r'),n+A([m*.112,-.128,-.004]),(.026,.014,.026),BRASS(6))); P.append(tubeP('b:clavicle_%s#st'%('l' if m>0 else 'r'),[n+A([m*.112,-.122,-.002]),n+A([m*.136,-.040,.046]),n+A([m*.120,.050,.046])],[.017,.018,.018],leath('4a3626',seed=3),7,4,.55,up=(0,0,1)))
    P.append(tubeP('b:spine_03#crd',[n+A([-.106,-.138,-.012]),n+A([0,-.168,-.062]),n+A([.106,-.138,-.012])],[.0075]*3,ROPE(),6,5)); return P
LOOKS=dict(rogue1=lambda: rogue(1),rogue2=today(party.rogue,'rogue',.050,'b98458','74452f'),rogue3=lambda: rogue(3),barbarian1=lambda: barbarian(1),barbarian2=barbarian2,barbarian3=lambda: barbarian(3),bard1=lambda: bard(1),bard2=today(bard_.bard,'bard',.050,BSK['skin'],BSK['skin2']),bard3=lambda: bard(3))
