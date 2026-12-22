"""What you see of yourself in first person: a gloved hand, a sleeve, and the thing it holds. Grip at the origin, shaft up +Z, pieces face -Y (toward you).
python3 held.py <name> <res>"""
from cellar import *
import places
AX=u_((-.10,.02,1.)); HS,HP=HV
def blade(name,z0,z1,w,d,col,tip=.16,curve=0.,cx=0.,seg=6,single=False):
    """lens-shaped blade along the grip line, w half width, d half thickness"""
    R=aim((0,0,0),AX,(0,1,0)); X=u_(np.cross((0,1,0),AX)); Y=np.cross(AX,X); pr=A([(1,0),(.34,1),(-.34,1),(-1,0),(-.34,-1),(.34,-1),(1,0)]) if not single else A([(1,0),(-.2,.9),(-1,1),(-1,-1),(-.2,-.9),(1,0)]); pe=np.append(0,np.cumsum(ln(np.diff(pr*A([w,d]),axis=0)))); pe/=pe[-1]; Lb=z1-z0
    def f(s,t):
        s=s%1.; x=np.interp(s,pe,pr[:,0]); y=np.interp(s,pe,pr[:,1]); k=np.interp(t,[0,.055,.075,1-tip,1-tip*.35,1],[.84,.84,1,.86,.55,.0]); kd=np.interp(t,[0,.06,1-tip,1],[1.25,1.,.8,.1]); z=z0+Lb*t; return AX*z[:,None]+X*(cx+x*w*k+curve*(t**2))[:,None]+Y*(y*d*kd)[:,None]
    def paintb(c):        # a dark fuller down the middle, a bright ground edge, a plain square shoulder by the guard
        o=col(c); x=np.abs(np.interp(c.S[:,0]%1.,pe,pr[:,0])); t=c.S[:,1]; cl=mix(o['c'],o['c']*.52,sst(.24,.14,np.abs(x-.02))*sst(.72,.62,t)*sst(.05,.08,t)*(0 if single else 1)); cl=mix(cl,np.minimum(cl*1.45+.05,1),sst(.70,.92,x)*sst(.06,.09,t)*.7); return dict(o,c=mix(cl,cl*.62,sst(.075,.060,t)))
    n=len(pe)-1; ts=A([0,.055,.075,.30,.55,1-tip,1-tip*.35,1]); p=SP(name,f,0,0,paintb,closed=True,ss=pe,ts=ts); p.whole=True; p.ns=n; p.nt=len(ts)-1; q,N=p.PN(A([.12]),A([.5])); c=AX*(z0+Lb*.5)+X*cx; p.flip=1 if ((q-c)*N).sum()>0 else -1; return p
def steel(seed=0,rust=.5):
    g=metal('8e9298','4a4c56',.36,.75,.6,seed)
    def f(c):
        o=g(c); q=c.P; r=sst(.56,.72,fbm(q*A([3,3,1]),9,4,seed))*rust; col=mix(o['c'],H('6a4430'),r*.7); e=sst(.0,.35,np.clip(c.cv,0,3)/3) if hasattr(c,'cv') else 0; nick=sst(.70,.74,fbm(q,46,2,seed+5))*.35; return dict(c=mix(col,H('c9ccd0'),nick),r=np.clip(o['r']+r*.3,0,1),m=o['m']*(1-r*.6),e=0.)
    return f
def on(z,x=0.,y=0.): X=u_(np.cross((0,1,0),AX)); Y=np.cross(AX,X); return AX*z+X*x+Y*y
def ring(name,z,r,h,col,seg=12,th=.004,fl=0.): return ringP(name,on(z),AX,r,h,th,col,flare=fl,seg=seg)
def collar(z,w,d,col,h=.012): X=u_(np.cross((0,1,0),AX)); Y=np.cross(AX,X); R=np.stack([X,Y,AX],1); c=AX*z; return Part('clr',lambda p: box((p-c)@R,(0,0,0),(w,d,h),.0022),c-.05,c+.05,.0022,col,120)      # the metal that seats the blade in the guard
def grip_(z0,z1,r=.0135,col='3a241c',seed=0): return tubeP('grp',[on(z0),on((z0+z1)/2),on(z1)],[r,r*1.08,r],leath(col,seed=seed),8,4)
def sleeve(glove,glove2,cuff,slv,lace=True,wide=1.,bare=False):
    a,b=A([.040,-.080,-.060]),A([.120,-.340,-.250]); ax=u_(b-a); P=[Part('fist',lambda p: su(grip(p,A([0,0,0]),(-.10,.02,1.),HP,.0140,1.12,HS,.0210),chain(p,[np.append(A(HP[:2])*.030,-.006),(.044,-.080,-.062)],[.024,.028],.02),.016),(-.10,-.14,-.12),(.12,.10,.11),.0026,paint(glove,glove2,.66,extra=lambda c,col: col*(.8+.4*fbm(c.P,30,3,2))[:,None]),1900,dens=1.3)]
    if lace: P.append(ruffP('lace',a+ax*.055,aim((0,0,0),-ax),.034,.072,11,.012,cloth(*BONE,seed=4),droop=.0,k=5,nt=2))
    if cuff: P.append(ringP('cuf',a+ax*.120,-ax,.060*wide,.095,.009,cuff,flare=.020*wide,seg=22))
    if bare: P.append(tubeP('farm',[a+ax*.0,a+ax*.10,a+ax*.24,a+ax*.44],[.030,.034,.046,.052],paint(glove,glove2,.62),14,4))
    else: P.append(armP('slv',[a+ax*.02,a+ax*.12,a+ax*.26,a+ax*.46],[.036,.056*wide,.064*wide,.072*wide],slv,wr=((.5,4,.006,.18),),seg=18,nt=12,up=(0,-1,0)))
    return P
def sword():
    P=[blade('bl',.046,.86,.027,.0055,steel(1)),collar(.053,.0215,.0085,BRASS(2),.008),grip_(-.095,.035)]; X=u_(np.cross((0,1,0),AX))
    P+=[Part('gb%d'%m,lambda p,m=m: ell(p,on(.040,m*.107)-AX*.012,(.0135,.0125,.0135)),on(.040,m*.107)-AX*.012-.02,on(.040,m*.107)-AX*.012+.02,.0032,BRASS(3+m),90) for m in(-1,1)]
    P+=[tubeP('gd',[on(.040,-.105,.0)-AX*.012,on(.044,-.05),on(.046,0),on(.044,.05),on(.040,.105)-AX*.012],[.011,.0085,.012,.0085,.011],BRASS(2),8,3),Part('pom',lambda p: ell(p,on(-.112),(.021,.017,.021)),on(-.112)-.03,on(-.112)+.03,.004,BRASS(3),150)]
    return P+sleeve('4a3024','2e1e18',metal('7a7e86','44464e',.46,.6,.6,2),cloth(*WINE,seed=3),False,1.05)
def rapier():
    P=[blade('bl',.040,.92,.013,.0048,steel(4,.15),tip=.12),collar(.048,.0125,.0075,BRASS(2),.010),grip_(-.085,.030,.0115,'4a1424')]
    P+=[Part('gb',lambda p: ell(p,on(.036,-.10),(.0105,.0105,.0105)),on(.036,-.10)-.015,on(.036,-.10)+.015,.0028,BRASS(3),70),tubeP('gd',[on(.036,-.10),on(.036,0),on(.036,.10)],[.0075,.0065,.0075],BRASS(2),7,3),tubeP('kn',[on(.036,.095),on(-.02,.082,-.01),on(-.085,.030,-.004),on(-.098,0)],[.0055,.005,.005,.006],BRASS(4),6,4)]+[tubeP('rg%d'%m,[on(.036+.0*np.cos(a),.040*np.cos(a),m*.040*np.sin(a)) for a in np.linspace(0,np.pi,9)],[.0052]*9,BRASS(5),6,1) for m in(-1,1)]+[Part('pom',lambda p: ell(p,on(-.103),(.017,.017,.020)),on(-.103)-.03,on(-.103)+.03,.0036,BRASS(3),140)]
    return P+sleeve('35241f','1e1614',cloth(*WINE,seed=2,extra=lambda c,col: mix(col,H('a07c44'),(np.abs(np.abs(c.S[:,1]-.5)-.40)<.035)*.9)),cloth(*PLUM,seed=3))
def staff():
    wd=wood('7a6248',2,5,'3e342e'); P=[tubeP('shf',[on(-.42,.012),on(-.2,-.004),on(0,0),on(.22,.010,.006),on(.42,-.012),on(.60,.010),on(.70,.045),on(.80,.040),on(.86,-.010),on(.845,-.055),on(.79,-.062)],[.018,.017,.0145,.017,.018,.021,.020,.017,.013,.009,.004],wd,9,3)]
    P+=[tubeP('br%d'%i,[on(.52+.05*i,0),on(.57+.05*i,(-1)**i*.05,-.01),on(.63+.05*i,(-1)**i*.062,.01)],[.012,.008,.003],wd,6,3) for i in range(2)]
    gl=on(.735,-.005,-.006); P.append(Part('gls',lambda p: su(ell(p,gl,(.036,.034,.046)),cone(p,gl+AX*.035,gl+AX*.072,.013,.010),.02),gl-A([.05,.05,.06]),gl+A([.05,.05,.09]),.0045,lambda c: (lambda d: dict(c=mix(mix(H('d6fff0'),H('58c8b0'),sst(.1,.75,d)),H('1e5a5c'),sst(.7,1.25,d)),r=.18,e=.70-.35*sst(.3,1.1,d)))(ln((c.P-gl)/A([.036,.2,.046]))),420)); P+=[rope('wr%d'%i,[on(z+.0035*a,np.cos(a)*.022,np.sin(a)*.022) for a in np.linspace(0,12.6,22)],.0052,i) for i,z in enumerate((.10,.44))]+[tubeP('str',[on(.80,-.02),on(.772,-.010)],[.003,.003],BRASS(1),5,1)]
    return P+sleeve('8a5a40','4e2c24',cloth(*PLUM,seed=6,extra=lambda c,col: mix(col,H('8a8a48'),(np.abs(np.abs(c.S[:,1]-.5)-.36)<.05)*.8)),cloth('4a3a52','2a2030',seed=4),False,1.35)
def axe():
    P=[tubeP('shf',[on(-.40),on(-.1,.004),on(.2,-.003),on(.52,.004),on(.70)],[.019,.0165,.0165,.019,.020],wood('6e4a30',2,8,'3a2620'),9,3)]; X=u_(np.cross((0,1,0),AX)); Y=np.cross(AX,X)
    def f(p): q=np.stack([p@X,p@Y,p@AX-.585],1); u=-q[:,0]; w=.050+.62*np.clip(u-.02,0,.3)**1.25+.0; o=np.maximum(np.maximum(np.abs(q[:,2]+.02*np.sin(u*9))-w,u-(.185-1.1*q[:,2]**2)),-.018-u); return np.maximum(o,np.abs(q[:,1])-np.interp(u,[-.02,.03,.17,.19],[.021,.019,.0045,.001]))*.7
    c=AX*.585; P.append(Part('hd',f,c+A([-.24,-.05,-.17]),c+A([.08,.05,.17]),.0042,steel(7,.8),700)); P.append(rope('wr',[on(.50+.003*a,np.cos(a)*.024,np.sin(a)*.024) for a in np.linspace(0,18.8,32)],.0056,3)); P+=[leafP('mo%d'%i,[on(.52,.01*(i-1),-.02),on(.47,.012*(i-1),-.030),on(.40-.02*i,.018*(i-1),-.026)],.011,cloth(*REED,seed=i,weave=0),nt=3) for i in range(3)]
    return P+sleeve('b98260','84503c',leath('4e3626',seed=3),None,False,1.05,bare=True)
def knife(z1=.40): return [blade('bl',.038,z1,.021,.0052,steel(9,.3),tip=.35,curve=.022,single=True),collar(.045,.0165,.0078,IRON(4),.007),grip_(-.080,.030,.0135,'2a2024'),tubeP('gd',[on(.036,-.040),on(.034,0),on(.036,.036)],[.0085,.0100,.0085],IRON(2),8,2)]+[Part('gb%d'%m,lambda p,m=m: ell(p,on(.036,m*.039),(.0100,.0100,.0100)),on(.036,m*.039)-.015,on(.036,m*.039)+.015,.0028,IRON(3+m),70) for m in(-1,1)]+[Part('pom',lambda p: ell(p,on(-.092),(.018,.015,.014)),on(-.092)-.03,on(-.092)+.03,.0036,IRON(3),110)]+sleeve('2a2228','171216',leath('4a3438',seed=3),cloth('4a2a40','2a1628',seed=5),False,.95)
def glassy(P):
    for p in P:
        if p.name.endswith('g'): p.tris=140; p.res*=.6
    return P
def lamp_l():
    """a lantern on a short hooked rod"""
    P=[tubeP('rod',[on(-.12),on(.06),on(.22),on(.33),on(.375,.045,-.02),on(.35,.10,-.035),on(.325,.10,-.035)],[.012,.0115,.010,.009,.008,.0065,.005],IRON(2),7,3)]+[turn(p,np.eye(3),on(.325,.10,-.035)-A([0,0,.140])) for p in glassy(lantern((0,0,0),.92,'ln','4b4238','ffbe5a'))]
    return P+sleeve('4a3024','2e1e18',leath('5b3c28',seed=6),cloth('4c4642','2f2a2e',seed=7),False)
# the key's stem is too thin to hold, so its handle is wound with leather to fill the fist (Codex, Dec 22 2026)
def key_l(): return [grip_(-.062,.042,.0142,'4a3024',seed=9)]+key_('ky',on(.115),ry(np.pi)@rz(.5),.19,BRASS(3))+[Part('stm',lambda p: cone(p,on(-.02),on(.140),.006,.006),on(-.04)-.02,on(.15)+.02,.004,BRASS(3),60)]+sleeve('4a3024','2e1e18',leath('5b3c28',seed=6),cloth('4c4642','2f2a2e',seed=7),False)
PROP=dict(p_sword=lambda: sword()[:-len(sleeve('4a3024','2e1e18',None,None,False,bare=True))-1],p_rapier=lambda: [p for p in rapier() if p.name not in('fist','cuf','slv','farm','lace')],p_staff=lambda: [p for p in staff() if p.name not in('fist','cuf','slv','farm','lace')],p_axe=lambda: [p for p in axe() if p.name not in('fist','cuf','slv','farm','lace')],p_knife=lambda: [p for p in knife() if p.name not in('fist','cuf','slv','farm','lace')])
for k_,g_ in dict(p_lamp='lamp_l',p_key='key_l').items(): PROP[k_]=lambda g_=g_: [p for p in globals()[g_]() if p.name not in('fist','cuf','slv','farm','lace')]
PROP['p_blade']=lambda: [p for p in knife(.34) if p.name not in('fist','cuf','slv','farm','lace')]
PROP['p_sword']=lambda: [p for p in sword() if p.name not in('fist','cuf','slv','farm','lace')]
HELD=dict(sword=sword,rapier=rapier,staff=staff,axe=axe,knife=knife,lamp=lamp_l,key=key_l,blade=lambda: knife(.34))
if __name__=='__main__': w=sys.argv[1]; bake2('h_'+w,{**HELD,**PROP}[w](),int(sys.argv[2]),ao=.10,rays=int(os.environ.get('RAYS',64)))
