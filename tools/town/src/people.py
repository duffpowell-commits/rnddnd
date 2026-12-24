"""Grown-up heads. Built on bone: brow ridge, cheek arch, jaw corner, nose bridge and wings, lids that wrap a real eyeball.
Same head units and drawn eye and lip outlines as mk.Face, so masks, hats and brows still fit. Each hero gets their own numbers.
python3 people.py knight|rogue <res> bakes a head on its own for a close look."""
from bard import *
import bard
from hair import strands
def bl(x,a,b): return np.exp(-(x/a)**2-(b)**2)
class Head(Face):
    def __init__(s,c,S,R=None,**k):
        o=dict(ex=.325,ez=-.015,ew=.300,hu=(.066,.066),hl=(.046,.046),tilt=(.006,.006),ir=.098,pup=.036,lashw=.013,wing=.0,white='d9cec2',lash='2a1a18',look=(0,-.006),
            skull=(.80,.97,.81),temple=.06,full=.0,brow_r=(.050,.068,.058,.040),brow_y=.0,brow_z=.0,cheek_x=.0,cheek_r=1.,cheek_z=0.,hollow=.0,jx=.60,jz=-.70,jr=.115,jy=.02,chinw=.10,chiny=-.80,chinz=-1.02,chinh=.115,cleft=0.,
            br=.066,hump=.0,bend=0.,tipy=-1.10,tipz=-.375,tipr=.082,ala=.128,alar=1.,mzl=.27,mzy=-.635,
            mx=(-.200,.205),mz=(-.700,-.702,-.698,-.700,-.698),lu=.034,ll=.050,creases=(),fit=(1.,1.),nlf=.5,stub=0.,stubc='3a2e2c',freckle=0.,grime=0.,scars=(),ruddy=.5,hl_=None,scalpc=None,browpaint=1.)
        o.update(k); s.K=A([o['fit'][0],1.,o['fit'][1]]); super().__init__(c,S,R,**o)
        s.shade=o.get('shade',1.0)
    # fit = (wider, longer): the whole head, hair and brows with it, so two people never share one oval
    def q(s,p): return ((p-s.c)@s.R)/s.S/s.K
    def w(s,v): return s.c+s.R@(A(v,float)*s.K*s.S)
    def sdf_(s,p): return super().sdf_(p)*min(1.,s.K.min())
    def nose_(s,q,m):
        """a wedge from the bridge to the tip: ridge line in profile, side planes that widen toward the cheeks, wings and nostrils"""
        z=q[:,2]; hy=s.hump; tz,ty=s.tipz,s.tipy; yr=pc([tz-.14,tz-.03,tz+.06,-.17,-.02,.10,.22,.34],[ty+.05,ty,ty+.022,(ty+.022)*.50-.86*.50-hy,-.872-hy*.55,-.838,-.80,-.72])(np.clip(z,tz-.14,.34))
        xc=s.bend*np.exp(-((z+.13)/.13)**2); x=q[:,0]-xc; hw=np.interp(z,[tz,-.16,-.02,.12,.3],[s.br*.95,s.br*.92,s.br*.74,s.br*.80,s.br*1.6]); k=np.interp(z,[tz,-.10,.10],[1.75,1.70,1.35]); g=np.sqrt(np.maximum(np.abs(x)-hw*.45,0)**2+(.055)**2)-.055; d=(yr+k*g-q[:,1])/np.sqrt(1+k*k)
        d=np.maximum(d,q[:,1]+.35); d=si(d,np.abs(x)-.155,.10); fl=tz-.095+.16*np.clip(-q[:,1]-.98,0,1)*1.0; d=si(d,(fl-z)*.9,.07); d=np.maximum(d,z-.33)
        a=s.alar; d=su(d,ell(q,(s.bend*.3,ty+.075,tz-.012),(s.tipr*1.15,s.tipr*1.05,s.tipr)),.06); d=su(d,ell(m,(s.ala,ty+.185,tz-.038),(.052*a,.100*a,.064*a)),.045)
        d=ss(d,chain(m,[(s.ala*.80,ty+.075,tz+.055),(s.ala*1.02,ty+.085,tz+.005),(s.ala*.86,ty+.075,tz-.050)],[.004,.010,.004],.02),.040)     # the dent between tip and wing
        return ss(d,ell(m,(.066,ty+.150,tz-.108),(.036,.066,.036)),.020)
    def base(s,q):
        m=np.stack([np.abs(q[:,0]),q[:,1],q[:,2]],1); sk=s.skull; bump=lambda c,r: np.exp(-(((m-A(c))/A(r))**2).sum(1))
        d=ell(q,(0,.14,.36),sk); d=su(d,ell(q,(0,-.29,.42),(sk[0]*.76,.580,.50)),.18)                       # brain case, forehead
        d=su(d,ell(q,(0,-.20,-.28),(sk[0]-.155,.640,.66)),.20); d=su(d,ell(q,(0,-.16,-.66),(s.jx-.05,.56,.42)),.20)     # middle of the face, floor of the mouth
        d=d+s.temple*bump((sk[0]-.10,-.52,.26),(.20,.34,.24))
        cx=s.cheek_x; cz=s.cheek_z; r=s.cheek_r
        d=su(d,chain(m,[(.33,-.655,-.29+cz),(.485+cx,-.555,-.215+cz),(.655+cx,-.25,-.12+cz),(sk[0]-.06,.06,-.08)],[.110*r,.125*r,.090*r,.055],.10),.22)
        d=su(d,chain(m,[(sk[0]-.10,.10,-.25),(s.jx,s.jy,s.jz),(s.jx*.62,-.44+min(0,s.chiny+.78)*.5,-.965+(s.chinz+1.)*.75),(.02,s.chiny+.13,s.chinz)],[.105,s.jr,s.jr*.95,s.jr],.12),.25)
        if s.hollow: d=d+s.hollow*bump((.60,-.52,-.52),(.20,.34,.24))
        d=d-s.full*bump((.50,-.62,-.42),(.24,.40,.22))
        d=su(d,ell(q,(0,s.chiny+.05,s.chinz+.03),(s.chinw+.120,.110,s.chinh+.03)),.30); d=su(d,ell(m,(s.chinw,s.chiny+.03,s.chinz-.02),(.070,.070,s.chinh*.6)),.22)
        if s.cleft: d=ss(d,ell(q,(0,s.chiny-.105,s.chinz),(.012,.030,.05)),s.cleft)
        d=su(d,ell(q,(0,s.mzy,-.675),(s.mzl,.258,.235)),.18)
        d=ss(d,ell(q,(0,-.985,-.868),(.17,.070,.045)),.12)                                                  # crease over the chin
        by,bz=s.brow_y,s.brow_z
        d=su(d,chain(m,[(.04,-.815-by,.140+bz),(.29,-.820-by,.190+bz),(.51,-.67-by*.6,.160+bz),(.655,-.46,.05+bz)],list(s.brow_r),.08),.15)
        d=ss(d,ell(m,(.16,-1.04,s.ez+.02),(.080,.20,.11)),.09); d=ss(d,ell(m,(s.ex+.015,-1.035,s.ez-.005),(.225,.262,.140)),.15)          # sockets
        d=su(d,s.nose_(q,m),.085)
        d=ss(d,chain(m,[(s.ala+.060,s.tipy+.215,s.tipz+.050),(s.ala+.066,s.tipy+.255,s.tipz-.045)],[.006,.010],.02),.035)     # groove round the wing
        d=ss(d,ell(q,(0,-.990,-.560),(.022,.11,.060)),.040)
        if s.nlf: d=ss(d,chain(m,[(s.ala+.085,-.885,-.43),(.270,-.835,-.565),(.305,-.760,-.720)],[.006,.018,.004],.02),.075*s.nlf)
        Bc=A([s.ex,s.by_,s.ez]); lid=ln(m-Bc)-(s.er+.026); d=su(d,lid,.045)                                  # lids wrap the ball
        for pts,ws,dp in s.creases:
            e=seg2(m[:,0],q[:,2],pts,None); w=np.interp(np.clip((m[:,0]-pts[0][0])/(pts[-1][0]-pts[0][0]+1e-9),0,1),[0,.5,1],[.3,1,.2]); d=d+dp*w*np.exp(-(e/ws)**2)*(q[:,1]<-.2)
        if s.sdf is not None: d=s.sdf(s,q,m,d)
        return d
    er=.215; by_=-.555
    def skin_(s,c):
        q=s.q(c.P); m=np.abs(q[:,0]); z=q[:,2]; y=q[:,1]; fr=sst(-.10,-.45,y); g2=lambda x,zz,a,b: np.exp(-(((m-x)/a)**2+((z-zz)/b)**2)); B,Sh=H(s.skin),H(s.skin2); col=np.tile(B,(c.n,1)); R_=H(s.blush)
        tn=fbm(q,3.1,4,11); fine=fbm(q,46.,2,5); mot=fbm(q,11.,3,21)
        col=mix(col,Sh,np.clip(.20+.55*(tn-.5)+.28*(mot-.5)+sst(-.80,-1.16,z)*.38+sst(.52,.84,m)*.34*fr+(1-fr)*.18,0,.8)); col=mix(col,B*A([1.05,1.03,.96])+.02,g2(0,.50,.42,.26)*fr*.45)
        rd=(g2(.42,-.33,.21,.15)*.42+g2(0,s.tipz,.15,.10)*(y<-.85)*.62+g2(0,.0,.05,.16)*.0+g2(0,-1.00,.18,.10)*.22)*fr+(m>.80)*(np.abs(z+.1)<.35)*.40; col=mix(col,R_,np.clip(rd*(.55+.9*mot)*2*s.ruddy,0,.75))
        col=mix(col,Sh*A([.86,.84,.92]),np.clip(g2(s.ex-.05,s.ez-.115,.17,.050)*.50+g2(s.ex,s.ez+.085,.20,.050)*.42+g2(.125,s.ez+.03,.045,.09)*.42+g2(.07,s.tipz-.10,.05,.030)*.75*(y<-.85)+g2(0,-.815,.15,.030)*.40,0,1)*fr)
        col=col*(1-.09+.18*fine)[:,None]; d1,_,i_=wor(q,30.,4); col=mix(col,Sh*.80,sst(.16,.05,d1)*fr*.16)
        if s.freckle: d1,_,i_=wor(np.stack([q[:,0],y*.4,z],1),15.,5); col=mix(col,Sh*.80,sst(.27,.12,d1)*(i_>.35)*np.clip(g2(.36,-.25,.30,.14)+g2(0,-.20,.14,.14)+.35*g2(.2,.5,.5,.25),0,1)*s.freckle*fr)
        for pts,ws,dp in s.creases: e=seg2(m,z,pts,None); col=mix(col,Sh*.62,np.exp(-(e/(ws*1.1))**2)*(y<-.2)*min(1,dp/.010)*.55)
        if s.nlf: col=mix(col,Sh*.70,sst(.030,.0,seg2(m,z,[(s.ala+.080,-.42),(.275,-.575),(.300,-.70)],None))*.42*s.nlf*fr)
        if s.stub:
            jw=np.clip(np.maximum(sst(-.76,-.90,z)*fr,np.maximum(sst(.33,.46,m)*sst(-.40,-.66,z+.0*m),sst(.60,.74,m)*sst(-.02,-.25,z)*sst(-.60,-.35,y)))*sst(.22,-.05,y),0,1); jw=np.maximum(jw,np.exp(-((z+.585-.10*m)/.050)**2)*sst(.27,.20,m)*fr*.9); dots=(fbm(q,105.,2,3)>.53); col=mix(col,H(s.stubc)*A([1,1.02,1.12]),jw*(.24+.42*dots)*s.stub)
        for pts,ws,al in s.scars: e=seg2(q[:,0],z,pts,ws); col=mix(col,Sh*.78,sst(.030,.004,e)*(y<-.2)*al*.55); col=mix(col,B*A([1.10,1.02,.98])+.05,sst(.008,-.004,e)*(y<-.2)*al)
        t,h,u,l,out=s.mouth(q); inl=(out<.004)&(y<-.3); ul=sst(-.010,.010,u-h)*(h>=0); lw=sst(-.012,.012,l+h)*(h<0); L_=H(s.lip); lt=(.72+.56*fbm(q*A([5,1,1]),22.,2,8))[:,None]; col=mix(col,L_*.78*lt,ul*inl*.80); col=mix(col,L_*1.06*lt,lw*inl*.62); col=mix(col,np.minimum(L_*1.4+.05,1),lw*inl*np.exp(-(((-h/np.maximum(l,1e-3))-.42)/.22)**2)*np.exp(-((t-.5)/.25)**2)*.20)
        wd=.0065*np.sin(np.pi*np.clip(t*1.04-.02,0,1))**.35+.001; col=mix(col,H(s.lipd),sst(wd+.008,wd-.002,np.abs(h))*(np.abs(t-.5)<.52)*(y<-.3)*.92)
        e,i,hh=s.eye2(q); X=m; f_=(y<-.3); col=mix(col,Sh*.58,np.exp(-((e-.066)/.012)**2)*sst(.02,.06,hh)*.62*f_); col=mix(col,Sh*A([.80,.70,.74]),np.exp(-((e-.040)/.020)**2)*sst(-.02,-.05,hh)*.50*f_)
        wg=np.interp(X,[s.ex-s.ew/2,s.ex,s.ex+s.ew/2],[.45,.95,1.25]); col=mix(col,H(s.lash),sst(s.lashw*wg+.010,s.lashw*wg-.003,e)*sst(-.012,.018,hh)*f_*.94); col=mix(col,H('9c6258')*.85,sst(.014,.002,e)*(hh<=.01)*.70*f_); col=mix(col,H(s.lash)*1.5,np.exp(-((e-.012)/.006)**2)*(hh<=.0)*sst(s.ex-.05,s.ex+.10,X)*.55*f_)
        if s.wing: 
            for k,sg in enumerate((-1,1)): U=s.E[k][1]; o=U[-1]; g_=seg2(q[:,0]*sg,z,[U[-4],o,o+A([s.wing,s.wing*.4])],[s.lashw,s.lashw*.8,.001]); col=mix(col,H(s.lash),sst(.006,-.004,g_)*(y<-.2))
        cor=np.exp(-(((X-(s.ex-s.ew/2))/.022)**2+((z-s.ez+.010)/.020)**2))*(e<.01); col=mix(col,H('a8584e'),cor*.7)
        if s.browpaint:           # the soft edge of the brow is painted, hair by hair
            for i,sg in enumerate((-1,1)):
                pts=[(x,zz+s.browlift[i]+s.browa[i]*(x-.36)) for x,zz in cr(s.browp,np.linspace(0,1,9))]; k=q[:,0]*sg; e_=seg2(k,z,pts,np.interp(np.linspace(0,1,9),[0,.3,.7,1],[.020,.040,.030,.006])); hr=.5+.5*np.sin((k*1.0-z*.75)*190+4*fbm(q,9.,2,3)); col=mix(col,H(s.brow),sst(.022,-.020,e_+.022*hr)*(y<-.2)*(k>0)*s.browpaint*.85)
        if s.hl_ is not None:
            h_=s.hl_(q)+.055*(fbm(np.stack([q[:,0]*30,y*6,z*6],1),1.,2,6)-.5); ear=(m>s.skull[0]-.02)&(np.abs(z+.10)<.26)&(np.abs(y-.12)<.22); st_=(.62+.7*fbm(np.stack([q[:,0]*46,y*7,z*7],1),1.,3,4))[:,None]; col=mix(col,H(s.scalpc)*st_,sst(-.050,.030,h_)*(1-ear)*.92)
        if s.grime: col=mix(col,H('4e3c30'),np.clip(sst(.56,.74,fbm(q,4.2,4,7))*s.grime*(y<0),0,1))
        if s.extra is not None: col=s.extra(s,c,q,col)
        oily=.70-.08*g2(0,.45,.3,.2)*fr-.12*g2(0,s.tipz,.10,.10)*(y<-.9)-.16*inl*sst(.004,-.01,h)
        return paint('ffffff',extra=lambda c_,_: dict(c=col,r=oily),r=.6,ao=.62*s.shade,edge=.10,nz_=.04)(c)
    def balls(s,glow=0.,slit=1.,dens=2.6):
        r=s.er; yb=s.by_; bz=s.ez
        def f(p): q=s.q(p); return np.maximum(np.minimum(ln(q-A([-s.ex,yb,bz]))-r,ln(q-A([s.ex,yb,bz]))-r),np.minimum(s.eye2(q)[0],.3)-.020)*s.S*.9
        def col(c):
            q=s.q(c.P); sg=np.sign(q[:,0]); X=np.abs(q[:,0]); lx,lz=s.look; x=q[:,0]-sg*(s.ex-.004)-lx; z=q[:,2]-s.ez-lz-.008; r_=np.sqrt(x*x+z*z); e,i,hh=s.eye2(q); col=mix(H(s.white),H('8f6f70'),sst(.06,.17,np.abs(q[:,0]-sg*s.ex))*.55); a,b=H(s.iris2),H(s.iris); an=np.arctan2(z,x); fib=.5+.5*np.sin(an*19+3*np.sin(an*5)+9*r_/s.ir); ic=mix(a,b,sst(.08,-.08,z)*.60+.35*fib); ic=mix(ic,np.minimum(b*1.35+.05,1),np.exp(-(((z+.050)/.030)**2+(x/.060)**2))*.6); ic=mix(ic,a*.30,sst(s.ir*.74,s.ir*.98,r_)); col=mix(col,ic,sst(s.ir+.008,s.ir-.006,r_)); col=mix(col,H('07050a'),sst(s.pup+.008,s.pup-.006,r_))
            U=[np.interp(X,s.E[k][1][:,0],s.E[k][1][:,1]) for k in(0,1)]; up=np.clip(np.where(sg>0,U[1],U[0])-q[:,2],0,1); col=col*(1-.66*np.exp(-up/.034))[:,None]; g=sst(.017,.010,np.sqrt((x+.034)**2+(z-.030)**2))
            return dict(c=mix(col,A([.95,.93,.9]),g*.9),r=.22,e=np.maximum(g*.30,glow*sst(s.ir+.01,s.ir-.03,r_)))
        L=A([s.w((x,y,zz)) for x in(-s.ex-r-.05,s.ex+r+.05) for y in(yb-r-.05,yb+.05) for zz in(bz-r-.05,bz+r+.05)]); return Part('eyes',f,L.min(0),L.max(0),.0020,col,560,dens=dens)
    def part(s,tris=6600,res=.0017,dens=3.0): p=super().part(tris,res,dens); p.pull=float(os.environ.get('PULL',.004)); return p     # paint near the lips must not slip into the mouth
# ---------------------------------------------------------------- hair that sits on this skull
def hairline(front,peak=.0,temple=.62,side=-.12,nape=-.60,burn=72.):
    """signed height over the hairline (>0 = hair). angles go from the brow (0) to the nape (180)"""
    f=pc([0,14,30,46,60,burn,84,98,112,140,180],[front-peak,front,front+.03,temple+.06,temple-.16,side,side+.02,.16,-.22,nape+.06,nape])
    return lambda q: q[:,2]-f(np.degrees(np.arctan2(np.abs(q[:,0]),-(q[:,1]-.12))))
def onhead(f,az,th,o):
    """the point o above the skin, th degrees down from the crown, az degrees round from the brow"""
    a,t=np.radians(az),np.radians(th); d=A([np.sin(a)*np.sin(t),-np.cos(a)*np.sin(t),np.cos(t)]); r=np.linspace(.3,1.6,260); p=A([0,.14,.30])+d*r[:,None]; v=f.base(p); i=len(r)-1-np.argmax(v[::-1]<0); return p[i]+d*o
def hairmass(f,hl,thick,comb,col,tris=1700,amp=.022,n1=11,n2=27,soft=.09,part=None):
    B,Rt,T=[H(x) for x in col]
    def g(p): q=f.q(p); h=hl(q); w=comb(q); t_=thick(q)*sst(-.02,.16,h); d=f.base(q)-t_-(amp*np.cos(w*n1)+amp*.35*np.cos(w*n2+1))*sst(-.30,.25,q[:,2])*sst(.0,.2,h); return si(d,-h*.62-.004,soft*.35)*f.S*.68
    def pf(c): q=f.q(c.P); w=comb(q); h=hl(q); s1=.5+.5*np.cos(w*n1); s2=.5+.5*np.cos(w*n2*2.2+3*np.sin(w*5)); s3=.5+.5*np.cos(w*n2*5+2*np.sin(w*11)); cl=mix(Rt,B,.28+.6*s1); gr=np.clip(np.exp(-((np.degrees(np.arctan2(np.abs(q[:,0]),-(q[:,1]-.12)))-66)/20)**2)*sst(.75,.25,q[:,2])*.75+sst(.84,.98,.5+.5*np.sin(w*7.3+2))*.35,0,.85); cl=mix(cl,T,gr*(.3+.7*s2)); cl=cl*(.76+.24*s2+.20*s3)[:,None]; sh=np.exp(-((q[:,2]-.86)/.20)**2)*(.3+.7*s1)*.26; cl=mix(cl,np.minimum(B*2.2+.10,1),sh); k=np.clip(1-c.ao,0,1)**1.1*.8; return dict(c=mix(cl,cl*SH['sh']*1.5+SH['sh']*.06,k),r=.56)
    return Part('hair_mass',g,f.c-f.S*A([1.4,1.4,1.4]),f.c+f.S*A([1.4,1.7,1.6]),.0028,pf,tris,dens=1.2)
def hx(v): return '%02x%02x%02x'%tuple(int(np.clip(x,0,1)*255) for x in np.ravel(v))
def lk(f,i,pts,w,col,grey=0.,flat=.42,prof=((0,.4),(.14,.85),(.42,1),(.72,.80),(.90,.40),(1,.03)),n=None,seg=6,sub=4,tag='hair'):
    q=A(pts); mid=q[len(q)//2]; nn=n if n is not None else nz((mid-A([0,.14,.25]))[None])[0]; b=mix(H(col[0]),H(col[2]),grey); L=lock('%s%d'%(tag,i),[f.w(p) for p in q],w*f.S,strands(hx(b),hx(mix(H(col[1]),b,.25+.3*grey)),col[2],i+5),flat,up=tuple(f.R@A(nn)),seg=seg,sub=sub,prof=prof,ridge=.24); L.disp=lambda a,t: (.0015*np.sin(a*2*np.pi*6+i+1.4*np.sin(t*4))+.0009*np.sin(a*2*np.pi*13+i*2+np.sin(t*5)))*sst(0,.08,t); return L
def brows2(f,w=(.018,.034,.026,.004),h=.020,tris=520):
    p=f.brows(w,tris,h); g=p.f; p.f=lambda x: np.maximum(g(x),(np.abs(f.q(x)[:,0])-.575)*f.S*.7); return p      # where the head turns away the painted tail takes over
# ---------------------------------------------------------------- the two of them
def knight_head(hc):
    """a woman past forty who held a gate for twenty years: a short broad face, square at the jaw, a wide nose set badly twice, a heavy level brow, a mouth that stays shut until it's needed, hair scraped back and going grey"""
    hl=hairline(.74,.045,.58,-.06,-.56,70.); col=('6e3620','2c120c','a8988c')
    f=Head(hc,.114,np.eye(3),skin='c88f6e',skin2='8a5242',blush='a84a3a',lip='94483f',lipd='3a1a1a',iris='6f8050',iris2='2a3018',brow='4a2418',lash='1c100e',lashw=.019,wing=.018,
        fit=(1.07,.925),ex=.350,ew=.310,hu=(.068,.072),hl=(.048,.048),tilt=(-.004,-.002),look=(.004,-.004),brow_y=.018,brow_z=-.012,browp=[(.120,.172),(.29,.186),(.47,.180),(.65,.120)],browa=(.0,.0),browlift=(-.004,.004),
        jx=.570,jz=-.700,jr=.122,chinw=.105,chiny=-.740,chinz=-.985,chinh=.095,brow_r=(.040,.056,.048,.034),cheek_x=.045,cheek_r=1.05,cheek_z=-.010,hollow=.0,full=.045,temple=.040,br=.076,hump=.036,bend=.050,tipy=-1.045,tipz=-.360,tipr=.080,ala=.136,alar=1.05,mx=(-.255,.250),mz=(-.700,-.704,-.702,-.702,-.692),lu=.044,ll=.066,nlf=.50,freckle=.7,ruddy=.36,
        scars=[([(-.60,.30),(-.50,.12),(-.46,.05)],[.001,.004,.001],.7),([(-.44,-.13),(-.40,-.34),(-.43,-.46)],[.001,.005,.001],.75)],
        creases=[([(.505,-.005),(.59,.025),(.67,.040)],.010,.005),([(.510,-.030),(.60,-.040),(.67,-.050)],.010,.005),([(.0,.42),(.20,.440),(.38,.415)],.014,.004),([(.0,.53),(.18,.545),(.34,.52)],.014,.003),([(.20,-.125),(.32,-.150),(.45,-.115)],.014,.009)],hl_=hl,scalpc='4a2418')
    P=[f.part(7000),f.balls(),brows2(f,(.010,.026,.018,.009))]; rg=np.random.default_rng(3); e_=lambda k: rg.uniform(-k,k)
    kn=A([0,.60,1.17]); ax=nz(A([[0,.42,.90]]))[0]; e1=A([1.,0,0]); e2=np.cross(ax,e1); o_=A([0,.14,.30]); comb=lambda q: 1.35*np.arctan2((q-o_)@e1,(q-o_)@e2)+.04*np.sin((q-o_)@ax*8)      # everything runs up to the knot
    P.append(hairmass(f,hl,lambda q: .055+.030*sst(.1,.9,q[:,2]),comb,col)); i=0
    for m in(-1,1):              # scraped up and back
        for th0,az0,w,g in((42,10,.19,.10),(50,30,.19,.45),(62,48,.18,.75),(78,66,.16,.80),(98,112,.17,.25),(112,142,.18,.10),(116,168,.17,.10)):
            p0=onhead(f,m*az0,th0-3,-.045); pt=lambda t,o: (lambda v: onhead(f,np.degrees(np.arctan2(v[0],-(v[1]-.14))),np.degrees(np.arccos(np.clip((v[2]-.30)/np.linalg.norm(v-A([0,.14,.30])),-1,1))),o))(p0+(kn-A([0,.02,.10])-p0)*t+A([m*.10,.0,0])*np.sin(np.pi*t))
            P.append(lk(f,i,[p0,pt(.22,.028+.006*(i%3)),pt(.50,.045),pt(.78,.050),kn+A([m*.07,-.03,-.03])],w*1.2*rg.uniform(.95,1.08),col,g*.8,flat=.22,prof=((0,.55),(.14,.95),(.5,1),(.85,.65),(1,.40)),sub=4)); i+=1
    KR=np.stack([e1,e2,ax],1); kp=lambda x,y,z: kn+KR@A([x,y,z])
    for k in range(6):           # the knot, wound twice, one end out
        a=k*1.0472; P.append(lk(f,i,[kp(.03*np.cos(a),.03*np.sin(a),-.05),kp(.20*np.cos(a+.5),.20*np.sin(a+.5),.03),kp(.235*np.cos(a+1.6),.235*np.sin(a+1.6),.10),kp(.15*np.cos(a+2.8),.15*np.sin(a+2.8),.19),kp(0,0,.20)],.135,col,.10+.25*(k%2),flat=.62,n=ax,prof=((0,.6),(.3,1),(.7,1),(1,.5)))); i+=1
    P.append(lk(f,i,[kp(.05,.10,.12),kp(.16,.22,.22),kp(.30,.26,.18),kp(.38,.24,.02)],.075,col,.3,flat=.5,sub=3)); i+=1
    P.append(ringP('hairtie',f.w(kp(0,0,-.05)),ax,.0170,.016,.006,leath('2e1c18',seed=4),seg=12))
    for x,p in((1,[(.60,-.38,.74),(.735,-.50,.46),(.795,-.44,.12),(.790,-.36,-.22),(.735,-.34,-.52)]),(-1,[(.62,-.30,.72),(.765,-.38,.40),(.815,-.30,.06),(.790,-.24,-.24)])): P.append(lk(f,i,[(x*a,b,c) for a,b,c in p],.050,col,.35,flat=.5,sub=4,seg=5)); i+=1
    return f,P
def rogue_head(hc):
    """a man in his thirties who has not slept: a wedge of a face, wide at the cheekbones and sharp at the chin, a thin turned-up nose, one brow that never believes you, half a grin, three days of stubble, black hair pushed back from a widow's peak"""
    hl=hairline(.86,.13,.72,-.20,-.66,70.); col=('2a2224','0c080a','6a6068')
    f=Head(hc,.112,np.eye(3),skin='b98458',skin2='74452f',blush='9a4634',lip='84483e',lipd='30161a',iris='5a4a38',iris2='1c120e',brow='1c1416',lash='140c0c',skull=(.765,.97,.82),
        fit=(.965,1.015),ew=.318,hu=(.046,.060),hl=(.036,.038),tilt=(.050,.056),look=(-.030,-.004),brow_y=.022,brow_z=.004,brow_r=(.046,.064,.054,.036),browp=[(.105,.130),(.28,.196),(.45,.226),(.61,.176)],browa=(.03,.14),browlift=(-.030,.082),
        jx=.420,jz=-.690,jr=.090,chinw=.040,chiny=-.770,chinz=-1.045,chinh=.085,cleft=.03,cheek_x=.060,cheek_r=1.0,cheek_z=.055,hollow=.060,temple=.07,br=.046,hump=-.006,bend=-.006,tipy=-1.150,tipz=-.345,tipr=.054,ala=.094,alar=.85,mx=(-.180,.250),mz=(-.722,-.728,-.716,-.694,-.628),lu=.028,ll=.046,nlf=.60,stub=.85,stubc='2a2224',ruddy=.42,grime=.20,
        scars=[([(.05,-.60),(.075,-.70),(.07,-.77)],[.004,.007,.003],.8)],
        creases=[([(.505,.015),(.60,.045),(.67,.060)],.010,.006),([(.510,-.020),(.60,-.035),(.68,-.045)],.010,.006),([(.0,.47),(.20,.49),(.38,.45)],.015,.005),([(.045,.10),(.050,.19)],.009,.008),([(.19,-.115),(.31,-.150),(.45,-.115)],.015,.013),([(.33,-.62),(.350,-.72),(.335,-.82)],.014,.007)],hl_=hl,scalpc='1c1416')
    P=[f.part(),f.balls(),brows2(f,(.012,.030,.022,.009))]; rg=np.random.default_rng(8); e_=lambda k: rg.uniform(-k,k)
    comb=lambda q: np.arctan2(q[:,2]-.05,np.abs(q[:,0]-.10)+.14)*1.5*np.where(q[:,0]>.10,1,-1)+.05*np.sin(q[:,1]*6+1)
    P.append(hairmass(f,hl,lambda q: .060+.055*sst(.2,.9,q[:,2]),comb,col)); i=0
    for m in(-1,1):              # pushed back with a wet hand: broad locks over the ears and down to the collar
        for az0,th0,w,az1,th1,o in((8,38,.22,150,112,.10),(20,42,.22,136,122,.09),(33,50,.20,124,132,.08),(46,60,.18,114,140,.075),(60,72,.14,108,136,.06)):
            s=e_(4); q0=lambda t,o_: onhead(f,m*(az0+(az1-az0)*t)+s,th0+(th1-th0)*t**1.25,o_); P.append(lk(f,i,[onhead(f,m*az0,th0+4,.0),q0(.10,.10+o*.45),q0(.36,o+.02),q0(.66,o),q0(.90,o+.01),q0(1.03,o+.10)+A([0,.03,-.10])],w*rg.uniform(.94,1.1),col,.05+.3*(i%4==2),flat=.36,sub=4)); i+=1
        for k in range(3): az=128+22*k; s=e_(5); P.append(lk(f,i,[onhead(f,m*az,52,.02),onhead(f,m*az+s,84,.065),onhead(f,m*az-s,112,.07),onhead(f,m*az+s,134,.10)+A([0,.0,-.08]),onhead(f,m*az+s*2,146,.16)+A([0,.05,-.18])],.24,col,.08*k,flat=.40)); i+=1
    P.append(lk(f,i,[onhead(f,176,46,.02),onhead(f,180,84,.07),onhead(f,178,112,.08),onhead(f,182,134,.10)+A([0,.0,-.10]),onhead(f,180,146,.16)+A([0,.05,-.22])],.25,col,.1,flat=.4)); i+=1
    for p,w in(([(.12,-.70,.98),(.24,-.93,.90),(.40,-.97,.62),(.50,-.90,.34),(.515,-.84,.16)],.060),([(.14,-.70,.99),(.30,-.90,.92),(.50,-.88,.64),(.63,-.72,.36),(.66,-.62,.10)],.050)): P.append(lk(f,i,p,w,col,.1,flat=.5,sub=4,seg=5)); i+=1
    return f,P
# ---------------------------------------------------------------- the other three: same people as before, better bones
from types import SimpleNamespace
def smaller(f,k,up=.0): c=f.c+f.R@(A([0,.0,up])*f.S); S=f.S*k; return SimpleNamespace(c=c,S=S,R=f.R,w=lambda v: c+f.R@(A(v,float)*S*f.K))      # a hat made for the old skull, sized to this one
def onto(f,old,dz=-.045,low=-.98,tuck=0.):
    """moves whiskers drawn for the old face onto this one: same place, same height over the skin"""
    ys=np.linspace(-1.35,-.05,260)
    def surf(x,z): x=np.clip(x,-.56,.56); z=max(z,low); v=f.base(np.stack([np.full(260,x),ys,np.full(260,z)],1)); return ys[np.argmax(v<0)] if (v<0).any() else -.45
    def surf0(x,z): x=np.clip(x,-.56,.56); z=max(z,low+.03); v=old.base(np.stack([np.full(260,x),ys,np.full(260,z)],1)); return ys[np.argmax(v<0)] if (v<0).any() else -.45
    def w(v): x,y,z=A(v,float); return f.w((x,y-surf0(x,z)+surf(x,z+dz)+tuck*float(sst(-.76,-.86,A([z]))[0]),z+dz))      # tuck: a beard on a rounder chin sits back against it
    return SimpleNamespace(c=f.c,S=f.S,R=f.R,w=w)
def swept(f,hl,col,rows,back,seed,grey=.05,start=0,greyat=None,o_=(.10,.02),ln_=(134,146,.18)):
    """broad locks from the hairline back over the ears, then a curtain down the back. rows: (az0,th0,width,az1,th1,lift)"""
    rg=np.random.default_rng(seed); e_=lambda k: rg.uniform(-k,k); P=[]; i=start
    for m in(-1,1):
        for r_,(az0,th0,w,az1,th1,o) in enumerate(rows):
            s=e_(4); q0=lambda t,d: onhead(f,m*(az0+(az1-az0)*t)+s,th0+(th1-th0)*t**1.25,d); g=greyat[r_] if greyat else grey+.3*(i%4==2); P.append(lk(f,i,[onhead(f,m*az0,th0+4,.0),q0(.10,o_[0]+o*.45),q0(.36,o+o_[1]),q0(.66,o),q0(.90,o+.01),q0(1.03,o+.08)+A([0,.03,-.12])],w*rg.uniform(.94,1.1),col,g,flat=.36,sub=4)); i+=1
        for k in range(3): az=126+22*k; s=e_(5); P.append(lk(f,i,[onhead(f,m*az,52,.02),onhead(f,m*az+s,84,.065),onhead(f,m*az-s,112,.07),onhead(f,m*az+s,ln_[0],.10)+A([0,.0,-.08-back*.5]),onhead(f,m*az+s*2,ln_[1],ln_[2])+A([0,.05,-.18-back])],.25*rg.uniform(.95,1.1),col,grey+.12*(k%2),flat=.40)); i+=1
    P.append(lk(f,i,[onhead(f,176,46,.02),onhead(f,180,84,.07),onhead(f,178,112,.08),onhead(f,182,ln_[0],.10)+A([0,.0,-.10-back*.5]),onhead(f,180,ln_[1],ln_[2])+A([0,.05,-.22-back])],.26,col,grey,flat=.4)); return P,i+1
def bard_head(hc,neat=True):
    """the same man: forty-odd, a player of late rooms. a nose broken once, bags under green eyes, a crooked half smile, gray at the temples and in the beard"""
    hl=hairline(.80,.02,.64,-.20,-.66,70.); col=('4a3a30','1c1412','a89e96')
    k=dict(skin='c08a66',skin2='7c4636',blush='a4483a',lip='8a4c44',lipd='33181a',iris='6f8f78',iris2='20342a',brow='2c211d',lash='1c1210',
        fit=(.965,1.045),ew=.300,hu=(.062,.074),hl=(.046,.046),tilt=(-.014,-.008),look=(-.012,-.004),brow_y=.026,brow_z=.004,brow_r=(.052,.070,.060,.040),browp=[(.095,.186),(.26,.222),(.46,.206),(.63,.110)],browa=(-.04,.0),browlift=(-.006,.040),
        jx=.545,jz=-.700,jr=.112,chinw=.080,chiny=-.800,chinz=-1.000,chinh=.105,cheek_x=.012,cheek_r=1.0,cheek_z=.018,hollow=.035,full=.010,temple=.055,br=.066,hump=.040,bend=.030,tipy=-1.100,tipz=-.405,tipr=.078,ala=.124,mx=(-.205,.225),mz=(-.700,-.712,-.708,-.696,-.650),lu=.030,ll=.050,nlf=.85,stub=.85,stubc='463c38',ruddy=.40,
        creases=[([(.500,.000),(.60,.035),(.69,.050)],.011,.008),([(.505,-.028),(.61,-.038),(.70,-.050)],.011,.009),([(.500,-.055),(.59,-.095),(.66,-.135)],.010,.006),([(.0,.40),(.22,.425),(.44,.395)],.016,.008),([(.0,.52),(.20,.54),(.40,.51)],.016,.007),([(.0,.64),(.16,.655),(.30,.63)],.015,.004),([(.19,-.118),(.31,-.155),(.45,-.118)],.015,.014),([(.24,-.170),(.33,-.195),(.43,-.170)],.013,.006)],hl_=hl,scalpc='2e2420')
    f=Head(hc,.114,np.eye(3),**k); P=[f.part(),f.balls(),brows2(f,(.018,.040,.032,.010),h=.024)]; old=bard.face(hc,np.eye(3)); w=onto(f,old,tuck=.075); P+=whiskers(w,neat)
    comb=lambda q: np.arctan2(q[:,2]-.05,np.abs(q[:,0]-.08)+.14)*1.5*np.where(q[:,0]>.08,1,-1)+.07*np.sin(q[:,1]*7+1)
    P.append(hairmass(f,hl,lambda q: .060+.030*sst(.2,.9,q[:,2]),comb,col)); R_,i=swept(f,hl,col,((30,56,.20,120,134,.10),(44,62,.21,112,142,.10),(58,72,.19,106,146,.09),(72,84,.15,104,144,.08)),.06,12,.12,greyat=(.80,.85,.65,.45)); P+=R_
    return f,P,smaller(f,.925,.040)
def mage_head(hc):
    """a woman near seventy who reads tides: a long gaunt face, a hawk's nose, a chin that comes to meet it, high thin brows, eyes narrowed by a joke she isn't sharing, silver hair"""
    hl=hairline(.80,.0,.62,-.10,-.62,70.); col=('8e867e','4a423e','d8d2c8')
    k=dict(skin='875640',skin2='4a2a22',blush='8a4030',lip='743c36',lipd='2a1214',iris='a8803e',iris2='3a2410',brow='a8a098',lash='1a0e0c',white='d6c8b8',lashw=.015,wing=.008,
        fit=(.925,1.075),ew=.292,hu=(.058,.054),hl=(.026,.026),tilt=(-.022,-.018),look=(-.004,-.004),brow_y=-.006,brow_z=-.004,brow_r=(.036,.050,.044,.032),browp=[(.120,.186),(.28,.262),(.46,.264),(.63,.150)],browa=(-.02,.02),browlift=(.0,.020),
        jx=.420,jz=-.690,jr=.090,chinw=.040,chiny=-.820,chinz=-1.030,chinh=.092,cheek_x=.026,cheek_r=1.0,cheek_z=.045,hollow=.085,full=.0,temple=.060,br=.052,hump=.082,bend=.0,tipy=-1.150,tipz=-.470,tipr=.062,ala=.108,alar=1.0,mx=(-.245,.250),mz=(-.672,-.716,-.728,-.714,-.662),lu=.022,ll=.036,nlf=1.25,ruddy=.42,
        creases=[([(.500,.004),(.60,.042),(.70,.060)],.012,.010),([(.505,-.024),(.61,-.032),(.71,-.040)],.012,.011),([(.500,-.052),(.60,-.092),(.69,-.130)],.011,.009),([(.490,-.080),(.56,-.140),(.62,-.200)],.011,.006),([(.0,.36),(.22,.385),(.44,.355)],.016,.010),([(.0,.47),(.22,.49),(.44,.46)],.016,.010),([(.0,.58),(.20,.60),(.40,.57)],.016,.008),([(.19,-.112),(.31,-.150),(.45,-.112)],.015,.015),([(.23,-.165),(.33,-.196),(.45,-.165)],.014,.010),([(.330,-.60),(.365,-.74),(.345,-.85)],.024,.009),([(.45,-.52),(.475,-.63),(.460,-.72)],.026,.005),([(.055,-.640),(.060,-.600)],.007,.004),([(.115,-.640),(.125,-.600)],.007,.004)],hl_=hl,scalpc='6a625c')
    jowl=lambda s,q,m,d: d-.018*np.exp(-(((m-A([.37,-.52,-.90]))/A([.12,.20,.12]))**2).sum(1))
    f=Head(hc,.114,np.eye(3),sdf=jowl,**k); P=[f.part(6800),f.balls(),brows2(f,(.010,.024,.018,.008))]
    comb=lambda q: np.arctan2(q[:,2]-.05,np.abs(q[:,0])+.14)*1.5*np.where(q[:,0]>0,1,-1)+.05*np.sin(q[:,1]*6+1)
    P.append(hairmass(f,hl,lambda q: .060+.030*sst(.2,.9,q[:,2]),comb,col)); R_,i=swept(f,hl,col,((14,48,.21,128,122,.09),(28,52,.21,120,130,.09),(42,60,.19,112,138,.085),(58,72,.17,106,142,.08)),.0,14,.30); P+=R_
    return f,P,smaller(f,.93,.045)
def barbarian_head(hc):
    """a big man around forty who cuts peat: a slab of a head, full red cheeks, a wide nose flattened by somebody's elbow, small pale eyes creased by laughing, a full beard, hair tied up off his face"""
    hl=hairline(.80,.03,.62,-.24,-.68,70.); col=('6a4226','2a140c','a8744a')
    k=dict(skin='bd8560',skin2='7a4430',blush='aa4834',lip='8a4c42',lipd='30161a',iris='6a8494',iris2='1e2e3a',brow='4a2814',lash='1e120c',skull=(.830,.98,.82),
        fit=(1.075,.945),ex=.345,ew=.262,hu=(.054,.052),hl=(.030,.030),tilt=(-.012,-.010),look=(.006,-.004),brow_y=.040,brow_z=-.010,brow_r=(.060,.080,.068,.046),browp=[(.100,.196),(.27,.222),(.47,.196),(.65,.104)],browa=(-.03,-.03),browlift=(.0,.010),
        jx=.690,jz=-.700,jr=.150,chinw=.110,chiny=-.770,chinz=-1.030,chinh=.115,cheek_x=.030,cheek_r=1.12,cheek_z=-.020,hollow=.0,full=.075,temple=.045,br=.100,hump=.0,bend=-.050,tipy=-1.040,tipz=-.350,tipr=.108,ala=.168,alar=1.25,mx=(-.235,.235),mz=(-.672,-.706,-.712,-.704,-.664),lu=.030,ll=.050,nlf=.70,ruddy=.80,stub=.95,stubc='4a2c1a',grime=.30,freckle=.25,
        scars=[([(.30,.34),(.36,.20),(.40,.08)],[.002,.006,.002],.8)],
        creases=[([(.500,.004),(.60,.036),(.69,.050)],.011,.008),([(.505,-.026),(.61,-.036),(.70,-.046)],.011,.008),([(.0,.42),(.22,.445),(.44,.415)],.017,.008),([(.0,.54),(.20,.56),(.40,.53)],.016,.006),([(.19,-.115),(.31,-.148),(.45,-.115)],.015,.011)],hl_=hl,scalpc='3a2014')
    f=Head(hc,.120,np.eye(3),**k); P=[f.part(),f.balls(),brows2(f,(.022,.046,.036,.010),h=.028)]
    comb=lambda q: np.arctan2(q[:,2]-.05,np.abs(q[:,0])+.14)*1.5*np.where(q[:,0]>0,1,-1)+.05*np.sin(q[:,1]*6+1)
    P.append(hairmass(f,hl,lambda q: .070+.055*sst(.2,.9,q[:,2]),comb,col)); R_,i=swept(f,hl,col,((8,38,.23,150,106,.11),(20,42,.23,138,118,.11),(33,50,.22,126,130,.105),(46,60,.21,116,142,.10),(60,73,.17,108,146,.09)),.34,17,.06,ln_=(138,150,.16)); P+=R_
    for p,w in(([(.62,-.36,.74),(.78,-.46,.42),(.84,-.42,.06),(.82,-.34,-.34),(.78,-.36,-.74)],.075),([(-.62,-.32,.74),(-.80,-.40,.40),(-.86,-.34,.02),(-.83,-.28,-.42),(-.80,-.32,-.90)],.080)): P.append(lk(f,i,p,w,col,.1,flat=.5,sub=4,seg=5)); i+=1
    old=Face(hc,.118,np.eye(3),jaw=.600,jawz=-.60,cheek=.710,chin=(0,-.70,-.970),chinr=(.20,.16,.14),nl=.195,nw=.086,nup=.0,ew=.330,hu=(.100,.104),mx=(-.20,.20),mz=(-.665,-.668,-.664,-.664,-.655)); w=onto(f,old); return f,P,w
HEADS=dict(knight=knight_head,rogue=rogue_head,bard=bard_head,mage=mage_head,barbarian=barbarian_head)
if __name__=='__main__': w=sys.argv[1]; hz=float(os.environ.get('HZ',0)); f,P=HEADS[w](A([0,-.036-.009,hz]))[:2]; P=P[:1] if os.environ.get('ONLY') else P; bake2(os.environ.get('NM','hd_')+w,P,int(sys.argv[2]),ao=.12,rays=int(os.environ.get('RAYS',16)))
