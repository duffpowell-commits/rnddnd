"""The two drowned: a guest and a footman who never left the ball. Bones on the game's own skeleton. python3 drown.py guest|footman <res>"""
from bard import *
import anat
BN=('d2c4a2','7a6a52'); MOSS=('5f7040','36452c')
def bonecol(seed=0,wet=.30):
    def ex(c,col):
        g=fbm(c.P,26,4,seed); col=mix(col,H('8a7656'),sst(.46,.66,fbm(c.P,7,3,seed+2))*.55); col=mix(col,H('4c4034'),sst(.0035,.0008,np.abs(fbm(c.P,13,3,seed+5)-.5))*.55); col=col*(.84+.30*g)[:,None]; w=sst(wet+.28,wet-.12,c.P[:,2]+.10*(fbm(c.P,6,3,4)-.5)); col=mix(col,col*.55+H('4d5a34')*.24,w); return mix(col,H('66783e'),sst(.60,.70,fbm(c.P,5,3,seed+8))*.45)
    return paint(*BN,.72,extra=ex,ao=1.,edge=.35)
def long(name,bone,a,b,r,seed=0,k=1.7,k2=1.6,bow=(0,0,0),seg=8):
    """one limb bone, knuckled at both ends"""
    a,b=A(a,float),A(b,float); m=(a+b)/2+A(bow); return tubeP('b:%s#%s'%(bone,name),[a-(b-a)*.02,a+(b-a)*.03,a+(b-a)*.13,m,b-(b-a)*.13,b-(b-a)*.03,b+(b-a)*.02],[r*.5,r*k,r*1.05,r*.80,r*1.0,r*k2,r*.5],bonecol(seed),seg,2,.88)
def skullP(hc,s=1.30,jaw=.16,eye='4fc070',seed=0):
    q=lambda p:(p-hc)/s
    def col(c):
        k=q(c.P); o=bonecol(seed,-9.)(c); x=np.abs(k[:,0]); z=k[:,2]; e=np.sqrt(((x-.031)/.0220)**2+((z+.008-.25*(x-.031))/.0195)**2); in_=(e<1.02)&(k[:,1]<-.02); n=(np.sqrt(((x-.0075)/.0090)**2+((z+.034)/.0160)**2)<1)&(k[:,1]<-.03); t=((np.abs(z+.0745)<.0125)|(np.abs(z+.0915)<.0105))&(x<.040)&(k[:,1]<-.050); cl=o['c']; cl=mix(cl,H('6e5c46'),sst(1.45,1.0,e)*(k[:,1]<-.03)*.65); cl=mix(cl,H('e0d4b4')*(.75+.35*fbm(c.P,60,2,3))[:,None],t*.75); cl=mix(cl,H('100c10'),(in_|n)*1.); r=np.sqrt((x-.031)**2+(z+.006)**2); em=sst(.0085,.0025,r)*in_; cl=mix(cl,H(eye),em); return dict(c=cl,r=np.where(in_|n,1.,o['r']),m=0.,e=em*.50)
    return Part('b:Head#skull',lambda p: anat.skull(q(p),jaw=jaw,eye=1.12)*s,hc-A([.13,.17,.21])*s/1.,hc+A([.13,.16,.15])*s,.0034,col,2300,None,.0011,.006,dens=1.8)
def bones(J,seed=0,arms=True,legs=True,rib=True):
    """everything below the skull"""
    P=[]; n,pl=J['neck'],J['pel']; B=joints(J)
    if rib:
        JJ=dict(pel=pl,neck=n+A([0,.012,.0]),head=J['head'],ax=nz(n-pl)); lo,hi=n+A([-.20,-.18,-.40]),n+A([.20,.17,.04])
        P.append(Part('b:spine_03#ribs',lambda p: np.maximum(anat.ribs(p,JJ,w=.140,dp=.098,r=.0092,n=8,bot=.30,top=.02),-(p[:,2]-(n[2]-.235))),lo,hi,.0040,bonecol(seed),2300)); P.append(Part('b:spine_02#ribl',lambda p: np.maximum(anat.ribs(p,JJ,w=.140,dp=.098,r=.0092,n=8,bot=.30,top=.02),(p[:,2]-(n[2]-.235))),lo,hi,.0040,bonecol(seed),700))
    sp=lambda p: anat.spine(p,dict(pel=pl,head=J['head']+A([0,-.01,.05])),r=.0215,n=15); cut=[(pl[2]-.03,pl[2]+.10,'spine_01'),(pl[2]+.10,pl[2]+.24,'spine_02'),(pl[2]+.24,n[2]-.02,'spine_03'),(n[2]-.02,J['head'][2]+.06,'neck_01')]
    for i,(a,b,bn) in enumerate(cut): P.append(Part('b:%s#sp'%bn,lambda p,a=a,b=b: np.maximum(sp(p),np.maximum(a-p[:,2],p[:,2]-b)),A([-.07,-.05,a-.005]),A([.07,.14,b+.005]),.0044,bonecol(seed+1),260))
    P.append(Part('b:pelvis#pv',lambda p: anat.pelvis(p,dict(pel=pl+A([0,0,.015])),w=.125,r=.0155),pl-A([.16,.11,.13]),pl+A([.16,.12,.15]),.0042,bonecol(seed+2),620))
    for s,K in((1,'L'),(-1,'R')):
        t='_l' if s>0 else '_r'; sh,el,wr=J['sh'+K],J['el'+K],J['wr'+K]; h,kn,an=J['hip'+K],J['kn'+K],J['an'+K]
        P.append(tubeP('b:clavicle%s#cl'%t,[n+A([s*.018,-.085,-.045]),n+A([s*.075,-.090,-.020]),sh+A([-s*.01,-.010,.012])],[.010,.0085,.012],bonecol(seed+3),7,3)); P.append(tubeP('b:clavicle%s#sc'%t,[sh+A([-s*.005,.02,.0]),sh+A([-s*.055,.080,-.03]),sh+A([-s*.075,.088,-.14])],[.012,.034,.008],bonecol(seed+3),8,3,.35,up=(1,0,0)))
        if arms: P.append(long('hu','upperarm'+t,sh,el,.0150,seed+4)); P.append(long('ra','lowerarm'+t,el+A([0,-.012,.004]),wr+A([0,-.013,0]),.0094,seed+5,1.7,1.6)); P.append(long('ul','lowerarm'+t,el+A([0,.013,-.002]),wr+A([0,.012,0]),.0100,seed+6,1.8,1.5))
        P+=hbones(B,t,seed+7)
        if legs: P.append(long('fe','thigh'+t,h+A([s*.012,0,0]),kn,.0190,seed+8,1.55,1.9,(s*.012,-.008,0))); P.append(long('ti','calf'+t,kn+A([-s*.008,-.004,0]),an+A([-s*.006,-.006,.012]),.0150,seed+9,2.0,1.6)); P.append(long('fi','calf'+t,kn+A([s*.022,.010,-.02]),an+A([s*.018,.006,.006]),.0075,seed+9,1.6,1.8)); P.append(Part('b:calf%s#pt'%t,lambda p,kn=kn: ell(p,kn+A([0,-.036,.006]),(.021,.012,.024)),kn-.07,kn+.05,.0048,bonecol(seed+9),70)); P.append(Part('b:foot%s#ft'%t,lambda p,an=an: np.maximum(anat.foot(p,an,0.,.0088,1.02),an[1]-.100-p[:,1]),A([an[0]-.07,an[1]-.105,-.002]),A([an[0]+.07,an[1]+.10,an[2]+.05]),.0044,bonecol(seed+10),420)); P.append(Part('b:ball%s#to'%t,lambda p,an=an: np.maximum(anat.foot(p,an,0.,.0088,1.02),p[:,1]-(an[1]-.100)),A([an[0]-.07,an[1]-.19,-.002]),A([an[0]+.07,an[1]-.095,.06]),.0038,bonecol(seed+10),300))
    return P
def joints(J):
    """the finger joints exactly where skin.py puts the skeleton's"""
    B={}
    for k,s in(('L','_l'),('R','_r')):
        m=1 if k=='L' else -1; wr=J['wr'+k]; R=np.stack([A([0,-1.,0]),A([0,0,1.]),A([m*1.,0,0])],1); B['R'+s]=R; B['w'+s]=wr
        for i,f in enumerate(('index','middle','ring','pinky')):
            b0=A([(1.5-i)*.0195,0,.080-.004*abs(i-1.2)]); q=1-.09*abs(i-1.3); B[f+s]=[wr+R@(b0+A([0,0,l*q])) for l in(0,.034,.058,.080)]
        t0=A([.030,-.006,.028]); a,b=.62,.42; t1=t0+A([np.sin(a),-.35*b,np.cos(a)])*.034; t2=t1+u_([np.sin(a*.72),-.9*b,np.cos(a*.72)])*.014; B['thumb'+s]=[wr+R@x for x in(t0,t1,t2,t2+u_([np.sin(a*.72),-.9*b,np.cos(a*.72)])*.026)]
    return B
def hbones(B,t,seed):
    P=[]; wr,R=B['w'+t],B['R'+t]; co=bonecol(seed)
    P.append(Part('b:hand%s#cp'%t,lambda p: np.min([ell(p,wr+R@A([x,0,z]),(.0125,)*3) for x,z in((-.014,.010),(.002,.008),(.017,.011),(-.008,.025),(.010,.026))],0),wr-.05,wr+.05,.0040,co,200))
    for f in('index','middle','ring','pinky','thumb'):
        J_=B[f+t]
        if f!='thumb': P.append(tubeP('b:hand%s#%s'%(t,f),[wr+R@A([(J_[0]-wr)@R[:,0]*.55,0,.024]),(wr+J_[0])/2+R@A([0,.003,.012]),J_[0]],[.0075,.0056,.0085],co,6,2))
        for j in range(3): a,b=J_[j],J_[j+1]; r=.0074-.0010*j; P.append(tubeP('b:%s_%02d%s#p'%(f,j+1,t),[a,a+(b-a)*.5,b],[r*1.18,r*.72,r*(1.12 if j<2 else .35)],co,6,2))
    return P
def wrack(name,o,L,n,seed,spread=.05,out=(0,-1,0)):
    """strings of marsh weed"""
    rg=np.random.default_rng(seed); return [leafP('%s%d'%(name,i),[A(o)+A([x:=rg.uniform(-spread,spread),0,0]),A(o)+A(out)*.012+A([x*1.1,0,-L*.5*(k:=rg.uniform(.6,1.1))]),A(o)+A(out)*.006+A([x*1.2+rg.uniform(-.02,.02),0,-L*k])],rg.uniform(.006,.012),cloth(*MOSS,seed=i,weave=0),up=out,nt=4,ns=1,cup=.3) for i in range(n)]
def rename(P,to): 
    for i,p in enumerate(P): p.name='b:%s#%s%d'%(to,p.name,i)
    return P
def headmask(hc,side=1):
    """half of a porcelain mask, broken on a jagged line"""
    P=halfmask(hc+A([.002,-.030,-.002]),rz(.0)@ry(.10*side),.138,'mk','e2d8cc'); keep=[]
    for p in P:
        if isinstance(p,SP):
            if side<0: continue
            keep.append(p); continue
        f=p.f; p.f=lambda q,f=f: np.maximum(f(q),-(side*(q[:,0]-hc[0])-(.012*np.sin(q[:,2]*95)+.007*np.sin(q[:,2]*230+1)-.012*side*0)))*.9; keep.append(p)
    return keep
def guest():
    J=trig(); n,pl=J['neck'],J['pel']; hc=J['head']+A([0,-.030,.118]); P=[skullP(hc)]+bones(J); P+=rename(headmask(hc),'Head')
    P.append(ruffP('ruff',n+A([.0,-.004,.030]),aim((0,0,0),u_(A([.10,-.22,1.]))),.050,.118,14,.0125,cloth('b8ac94','6e6656',seed=9,weave=0,extra=lambda c,col: mix(mix(col,H('7c2230')*.8,sst(.90,.95,c.S[:,1])*.6),H('4d5a34'),sst(.55,.66,fbm(c.P,9,3,3))*.6)),droop=.030,k=5,gap=.62,nt=2))
    red=cloth('a02a22','4e1216',seed=3,extra=lambda c,col: mix(col,col*.5+H('4d5a34')*.12,sst(.6,1.,c.S[:,1])*.6)); rc=n+A([0,.002,-.012])
    P.append(armP('scarf0',[rc+A([np.sin(a)*(.098+.01*np.cos(a*3)),-np.cos(a)*.098-.004,.016*np.sin(a*2)-.012*np.cos(a)]) for a in np.linspace(0,2*np.pi,13)],[.030]*13,red,wr=((.5,14,.006,.06),),seg=9,nt=34,seed=2))
    for i,(x,L_,w_) in enumerate(((-.030,.40,.050),(.020,.29,.044))): P.append(leafP('scarf%d'%(i+1),[rc+A([x,-.115,.0]),rc+A([x*1.6,-.150,-L_*.35]),rc+A([x*2.2,-.140,-L_*.75]),rc+A([x*2.6,-.150,-L_])],w_,red,up=(0,-1,.0),nt=9,ns=3,cup=.25,prof=((0,.55),(.3,.9),(.9,1.),(1,.72)),thick=.007))
    P.append(ell_('scarfk',rc+A([-.006,-.118,.002]),(.034,.026,.030),red))
    rh=lambda a: -.10+.30*np.abs(np.sin(a*3.3+1))+.16*np.sin(a*9+2)+.10*np.sin(a*17); P.append(skirtP('skrt',pl+A([0,0,.055]),-np.pi*.98,np.pi*.98,[(0,.118),(.2,.150),(1,.205)],.34,cloth(*PLUM,seed=3,extra=lambda c,col: mix(mix(col,H('8a7a50'),(np.abs(c.S[:,1]-.90)<.025)*.5),col*.5+H('4d5a34')*.14,sst(.45,.95,c.S[:,1]+.2*(fbm(c.P,9,3,3)-.5))*.9)),n=8,amp=.022,seed=2,ns=40,nt=7,hem=rh,sharp=.6))
    P.append(tubeP('ropeb',[pl+A([np.sin(a)*.126,-np.cos(a)*.108,.050+.005*np.sin(a*3)]) for a in np.linspace(0,2*np.pi,13)],[.013]*13,cloth(*WINE,seed=2),7,2))
    P+=rename(wrack('wk',n+A([-.10,-.10,-.03]),.26,5,3),'spine_03')+rename(wrack('wr',J['wrR']+A([.03,0,-.01]),.22,5,5,.03),'lowerarm_r')+rename(wrack('wh',hc+A([.05,-.02,.10]),.30,6,8,.05,(.7,.7,0)),'Head'); return P
def ell_(name,c,r,col,tris=160): return Part(name,lambda p: ell(p,c,r),A(c)-A(r)*1.1,A(c)+A(r)*1.1,max(.004,min(r)*.2),col,tris)
def footman():
    J=trig(); F=Fig(J); n,pl=F.n,F.pl; hc=J['head']+A([0,-.030,.118]); P=[skullP(hc,1.30,.26,'d0862c',11)]+bones(J,20,arms=False,rib=True); LV=('5a2436','260f1c'); TR='a08850'
    # a rotting powdered wig: rolled curls over the ears, a tail behind, one side slipped
    wg=paint('b0a690','5e5a4c',.9,extra=lambda c,col: mix(col*(.72+.5*(.5+.5*np.sin(c.P[:,2]*260+6*fbm(c.P,9,2,3))))[:,None],H('4d5a34'),sst(.56,.68,fbm(c.P,8,3,5))*.7)); w0=hc+A([.010,.022,.052]); W=[]
    W.append(Part('wig',lambda p: np.maximum(ell((p-w0)@ry(.10),(0,.02,0),(.126,.146,.118))-.006*np.sin(p[:,0]*70+3*np.sin(p[:,2]*30)),-((p-w0)[:,2]*.75+(p-w0)[:,1]*.55+.062)*-1.*-1.) if False else np.maximum(ell((p-w0)@ry(.10),(0,.02,0),(.126,.146,.118))-.005*np.sin((p-w0)[:,1]*60+3*np.sin(p[:,0]*22)),-(p-w0)[:,2]*.80-(p-w0)[:,1]*.62-.030),w0-A([.15,.18,.15]),w0+A([.15,.20,.15]),.0052,wg,760))
    for s in(-1,1):
        for i,(z,r) in enumerate(((-.030,.030),(-.088,.028),(-.142,.024))): c=w0+A([s*(.128-.004*i)+.012*(-s*z*0),.028+.006*i,z-(.014 if s>0 else 0)]); W.append(tubeP('cr%d%d'%(s,i),[c+A([0,-.058,0]),c+A([s*.006,0,.002]),c+A([0,.058,0])],[r*.86,r,r*.86],wg,10,2)); 
    W.append(tubeP('qu',[w0+A([0,.150,-.05]),w0+A([.006,.185,-.15]),w0+A([-.004,.180,-.27]),w0+A([.004,.176,-.33])],[.034,.026,.020,.005],wg,8,3)); W.append(ringP('bw',w0+A([.004,.183,-.125]),(0,.1,1),.030,.022,.006,cloth('1e1a22'),seg=10)); P+=rename(W,'Head')
    bod=F.torso((.136,.104),(.120,.098),(.122,.102),sl=.048,zc=.70); ragcol=cloth(*LV,seed=3,extra=lambda c,col: mix(mix(col,H(TR),(lambda k: sst(.0065,.004,np.where(k[:,1]<0,np.abs(np.abs(bod.x(k))-.060-.010),1)))(c.P-pl)*.85),col*.5+H('4d5a34')*.16,sst(.54,.68,fbm(c.P,6,3,7))*.8)); hole=lambda p: sst(.625,.645,fbm(p,7.5,3,14))
    F.add('bodice',lambda p: (lambda k: np.maximum(np.maximum(np.abs(bod(p)-.024)-.0065,np.maximum(-(k[:,2]+.010),(p-n)[:,2]+.004)),np.maximum(np.where(k[:,1]<0,(.060-np.abs(bod.x(k)))*.8,-1),(hole(p)-.5)*.02)))(p-pl),pl-A([.24,.22,.03]),n+A([.24,.20,.03]),.0046,ragcol,1700); P+=F.P; F.P=[]
    for s in(-1,1):
        for i in range(5): z=.40-.075*i; 
        for i in range(4): c=F.front(s*.086,.10+.075*i,o=.036); P.append(ell_('btn%d%d'%(s,i),c,(.0115,.008,.0115),BRASS(i),44))
    lin=lambda c,col: (lambda m: mix(m,H('3a1a24'),(c.S[:,2]<0)*1.))(mix(mix(col,H(TR),(np.abs(np.minimum(c.S[:,0],1-c.S[:,0])-.022)<.008)*.8),col*.5+H('4d5a34')*.16,sst(.35,.95,c.S[:,1]+.25*(fbm(c.P,7,3,3)-.5))*.9)); tr=lambda a: -.03+.16*np.abs(np.sin(a*3.7+2))*np.abs(np.sin(a*1.3))+.07*np.sin(a*13)
    P.append(skirtP('tails',pl+A([0,0,.030]),.62,2*np.pi-.62,[(0,.138),(.06,.166),(.22,.190),(.55,.232),(1,.268)],lambda a: .46+.06*(1-np.cos(a))/2,cloth(*LV,seed=4,extra=lin),n=8,amp=.024,seed=4,ns=48,nt=11,sharp=.8,hem=tr))
    P.append(skirtP('jab',n+A([0,-.085,.010]),-1.1,1.1,[(0,.030),(.3,.050),(1,.042)],.20,cloth('b8ac94','6e6656',seed=6,weave=0,extra=lambda c,col: mix(col,H('4d5a34'),sst(.55,.68,fbm(c.P,9,3,3))*.6)),n=5,amp=.014,seed=6,ns=18,nt=6,hem=lambda a: .10*np.sin(a*9)))
    for k,sd_ in(('R',5),('L',8)):
        sh,el,wr=J['sh'+k],J['el'+k],J['wr'+k]; u=u_(el-sh); m=-1 if k=='R' else 1; P.append(armP('slv'+k,[sh-A([m*.030,0,-.004]),sh+u*.03,el-u*.03,el+u*.03,el+(wr-el)*.66],[.052,.060,.052,.050,.054],cloth(*LV,seed=sd_,extra=lambda c,col: mix(col,col*.5+H('4d5a34')*.16,sst(.54,.68,fbm(c.P,6,3,7))*.8)),wr=((.45,5,.007,.09),),seg=14,nt=22,seed=sd_,up=(0,-1,0)))
        P.append(ringP('cuf'+k,el+(wr-el)*.60,u,.056,.078,.008,cloth('7a6a48','3e3626',seed=sd_,extra=lambda c,col: mix(col,H(TR),(np.abs(np.abs(c.S[:,1]-.5)-.40)<.05)*.9)),flare=.016,seg=18)); P.append(ruffP('lace'+k,el+(wr-el)*.92,aim((0,0,0),u),.028,.058,9,.010,cloth('b8ac94','6e6656',seed=4,weave=0),droop=-.010,k=4,nt=2)); P.append(ell_('b:upperarm%s#ep'%('_l' if k=='L' else '_r'),sh+A([m*.004,0,.040]),(.062,.056,.018),cloth('8a7444','4a3c22',seed=2,weave=0),200)); P+=rename([leafP('fr%d'%i,[sh+A([m*.004+np.cos(a)*.058,np.sin(a)*.052,.036]),sh+A([m*.006+np.cos(a)*.066,np.sin(a)*.060,.005]),sh+A([m*.006+np.cos(a)*.064,np.sin(a)*.060,-.026])],.0075,cloth(TR,'5a4a2a',i,weave=0),up=(np.cos(a),np.sin(a),0),nt=2,ns=1) for i,a in enumerate(np.linspace(0,6.28,13)[:-1])],'upperarm_l' if k=='L' else 'upperarm_r')
    for k in('R','L'):
        kn,an=J['kn'+k],J['an'+k]; h=J['hip'+k]; P.append(armP('leg'+k,[h+A([0,0,.02]),h+(kn-h)*.5,kn+(h-kn)*.12,kn+(an-kn)*.06],[.066,.070,.058,.052],cloth('7a7058','3e3a30',seed=3,extra=lambda c,col: mix(col,col*.5+H('4d5a34')*.2,sst(.5,.66,fbm(c.P,6,3,9))*.8)),wr=((.72,5,.008,.06),),seg=14,nt=16,seed=4,up=(0,-1,0)))
    P+=rename(wrack('wk',n+A([.12,-.11,-.02]),.30,6,13),'spine_03'); return P
def candela():
    """his club: a three-armed candlestick, grip at the origin, up +Z"""
    I=BRASS(5); P=[tubeP('st',[(0,0,-.30),(0,0,-.285),(0,0,-.255),(0,0,-.22),(0,0,-.10),(0,0,.02),(0,0,.16),(0,0,.20),(0,0,.24),(0,0,.34),(0,0,.40)],[.072,.074,.030,.016,.014,.015,.015,.034,.017,.015,.026],I,12,3)]
    for i in range(2): s=(-1)**i; P.append(tubeP('ar%d'%i,[(0,0,.21),(s*.06,0,.17),(s*.13,0,.19),(s*.145,0,.27),(s*.145,0,.31)],[.012,.012,.011,.011,.024],I,7,4))
    for i,(x,z,h) in enumerate(((0,.405,.11),(-.145,.315,.07),(.145,.315,.10))): P+=candle((x,0,z),h,.017,'cn%d'%i,seed=i)
    return P+wrack('w',(.05,0,.20),.20,4,2,.09)
if __name__=='__main__':
    w=sys.argv[1]; g=dict(guest=guest,footman=footman,candela=candela)[w]; bake2('bd_'+w,g(),int(sys.argv[2]),ao=.18,floor=0. if w!='candela' else None,skin=w!='candela',rays=int(os.environ.get('RAYS',64)))
