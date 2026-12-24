from core import *
def rig(leg=(.44,.42),ank=.075,hipw=.09,tor=.50,sh=.18,arm=(.29,.26),neck=.10,lean=(0,0),RA=((-.25,-.1,-1),(-.1,-.4,-1)),LA=((.25,-.1,-1),(.1,-.4,-1)),RL=((-.08,-.1,-1),(-.02,.1,-1)),LL=((.08,-.1,-1),(.02,.1,-1)),RH=None,LH=None,shy=0.,shz=0.):
    u=lambda v: A(v,float)/np.linalg.norm(v); J={}
    dr=u(RL[0])*leg[0]+u(RL[1])*leg[1]; dl=u(LL[0])*leg[0]+u(LL[1])*leg[1]; z=ank+max(-dr[2],-dl[2]); pel=A([0,0,z]); J['pel']=pel
    ax=u([lean[0],-lean[1],1]); J['ax']=ax; J['neck']=pel+ax*tor; J['chest']=pel+ax*tor*.62; J['head']=J['neck']+u([lean[0]*.5,-lean[1]*1.2-.15,1])*neck
    for s,k,a,l,h in ((-1,'R',RA,RL,RH),(1,'L',LA,LL,LH)):
        J['hip'+k]=pel+A([s*hipw,0,-.01]); J['kn'+k]=J['hip'+k]+u(l[0])*leg[0]; J['an'+k]=J['kn'+k]+u(l[1])*leg[1]
        J['sh'+k]=J['neck']-ax*.055+A([s*sh,s*shy,s*shz]); J['el'+k]=J['sh'+k]+u(a[0])*arm[0]; J['wr'+k]=J['el'+k]+u(a[1])*arm[1]; J['hd'+k]=u(h) if h is not None else u(a[1])
    return J
def skull(q,jaw=.0,k=1.,eye=1.,teeth=True):
    """q in skull space: centre of the braincase, faces -Y, real size (about .23 tall)."""
    m=A([1,1,1.]); ax=np.abs(q[:,0]); s=np.stack([ax,q[:,1],q[:,2]],1)
    d=ell(q,(0,.018,.030),(.074,.094,.079)); d=su(d,ell(q,(0,-.045,.035),(.058,.042,.045)),.03)
    d=su(d,chain(s,[(0,-.083,.012),(.030,-.084,.017),(.056,-.060,.010),(.064,-.035,.0)],[.010,.0115,.010,.007],.012),.014)
    d=su(d,chain(s,[(.020,-.078,-.036),(.046,-.070,-.032),(.064,-.045,-.026),(.070,-.005,-.022)],[.013,.0125,.0085,.006],.012),.013)
    d=su(d,ell(q,(0,-.058,-.045),(.034,.032,.034)),.018)
    d=su(d,cone(q,(0,-.080,.004),(0,-.094,-.014),.009,.006),.008)
    d=ss(d,ell(s,(.031*eye,-.092,-.008),(.0205*eye,.036,.0185*eye),rz(.12)@ry(-.22)),.007)
    d=ss(d,ell(s,(.0075,-.100,-.033),(.0085,.026,.0155),ry(.25)),.005); d=ss(d,ell(s,(.090,-.032,.004),(.021,.036,.034)),.02)
    d=ss(d,ell(s,(.050,-.050,-.062),(.018,.030,.020)),.012)
    if teeth: d=np.minimum(d,tooth(q,-.0745,.0115,.0355))
    R=rx(jaw); j=(q-A([0,.0,-.045]))@R.T.T+A([0,.0,-.045]); js=np.stack([np.abs(j[:,0]),j[:,1],j[:,2]],1)
    e=chain(js,[(0,-.080,-.118),(.022,-.076,-.117),(.050,-.030,-.100),(.058,-.002,-.080),(.060,.000,-.035)],[.0125,.0125,.0115,.012,.007],.012)
    e=su(e,ell(j,(0,-.068,-.100),(.028,.018,.016)),.01)
    if teeth: e=np.minimum(e,tooth(j,-.0915,.0095,.033))
    return np.minimum(d,e)
def tooth(q,z,h,R,n=5):
    y=q[:,1]+.055; a=np.arctan2(q[:,0],-y*1.0); st=.30; i=np.clip(np.round(a/st-.5)+.5,-n+.5,n-.5); c=i*st; px,py=np.sin(c)*R,-np.cos(c)*R*1.12
    u=(q[:,0]-px)*np.cos(c)+(y-py)*np.sin(c); v=-(q[:,0]-px)*np.sin(c)+(y-py)*np.cos(c); w=.0046-.0004*np.abs(i)
    r=.0025; qx,qy,qz=np.abs(u)-w+r,np.abs(v)-.0045+r,np.abs(q[:,2]-z)-h+r; return np.sqrt(np.maximum(qx,0)**2+np.maximum(qy,0)**2+np.maximum(qz,0)**2)+np.minimum(np.maximum(np.maximum(qx,qy),qz),0)-r
def lbone(p,a,b,r,k=1.6,k2=1.6):          # shaft with knuckle ends
    a,b=A(a),A(b); u=(b-a)/np.linalg.norm(b-a); s=np.cross(u,[0,1,.2]); s/=np.linalg.norm(s); d=chain(p,[a,a+(b-a)*.2,a+(b-a)*.8,b],[r*1.15,r*.85,r*.8,r*1.1],r)
    for c,kk in ((a,k),(b,k2)): d=su(d,ell(p,c+s*r*.7,(r*kk*.8,)*3),r); d=su(d,ell(p,c-s*r*.7,(r*kk*.8,)*3),r)
    return d
def ribs(p,J,w=.135,dp=.095,n=8,r=.0075,top=.05,bot=.33,drop=.055,cut=6):
    ax=J['ax']; R=aim(J['pel'],J['neck']); L=np.linalg.norm(J['neck']-J['pel']); q=(p-J['neck'])@R; q=np.stack([np.abs(q[:,0]),q[:,1],q[:,2]],1)   # x side, y back(+)/front(-)
    d=None
    for i in range(n):
        t=i/(n-1); z=-top-(bot-top)*t*.88; W=w*(.62+.38*np.sin(min(1,t*1.35+.28)*np.pi/2))*(1-.10*max(0,t-.75)*4*.6); D=dp*(.75+.25*min(1,t*2)); short=1 if i<cut else .72-.10*(i-cut)
        pts=[]
        for a in np.linspace(.12,np.pi*short,14): pts.append((W*np.sin(a),D*np.cos(a)-.005,z-drop*(1-np.cos(a))*.5-(0.02*max(0,-np.cos(a)))))
        if i<cut: pts[-1]=(.012,-D*.98,z-drop*.95)
        e=chain(q,pts,[r*1.15]+[r]*12+[r*.8],r*.6); d=e if d is None else np.minimum(d,e)
    st=chain(q,[(0,-dp*.80,-top-.03),(0,-dp*1.0,-top-.10),(0,-dp*1.03,-top-.21)],[r*1.9,r*1.7,r*1.3],.01); d=su(d,st,.008); return d
def spine(p,J,r=.019,n=16,cur=.02):
    a,b=J['pel'],J['head']; R=aim(a,b); d=None; L=np.linalg.norm(b-a)
    for i in range(n+1):
        t=i/n; c=a+(b-a)*t+R[:,1]*(.045+cur*np.sin(t*np.pi*2))*(1-t**4); e=np.minimum(ell(p,c,(r,r,L/n*.40),R),cone(p,c,c+R[:,1]*.030-R[:,2]*.008,r*.45,r*.2)); e=np.minimum(e,fcone(p,c-R[:,0]*r*1.5,c+R[:,0]*r*1.5,r*.3,r*.3)); d=e if d is None else np.minimum(d,e)
    return d
def pelvis(p,J,w=.115,r=.012):
    q=p-J['pel']; q=np.stack([np.abs(q[:,0]),q[:,1],q[:,2]],1); d=ell(q,(w*.62,.018,.045),(w*.52,.016,.058),ry(.45)@rx(.25)@rz(-.5)); d=ss(d,ell(q,(w*.55,-.012,.05),(w*.36,.018,.04)),.012)
    d=su(d,chain(q,[(w*.75,.0,-.005),(w*.45,-.045,-.028),(0,-.055,-.03)],[r*1.3,r,r*1.1],.01),.012); d=su(d,chain(q,[(w*.75,0,-.01),(w*.5,-.0,-.065),(w*.40,-.04,-.04)],[r*1.1,r*1.2,r*.8],.01),.01); return su(d,fcone(q,(0,.05,.06),(0,.055,-.05),.038,.012,(1,.45,1)),.012)
def bhand(p,w,d,up,side,r=.0062,L=1.,curl=(.35,.5,.4),spread=.12):
    """bony hand: w wrist, d pointing dir, up = back of hand normal, side=+1/-1 thumb side"""
    d=nz(A(d,float)); up=nz(A(up,float)-d*(A(up)@d)); x=np.cross(d,up)*side; o=None
    J=[np.minimum(1e9,ell(p,A(w)+d*.012+x*k*.012,(.011*L,)*3)) for k in (-1,0,1)]; o=np.minimum(np.minimum(J[0],J[1]),J[2])
    for i in range(5):
        th=i==0; f=(i-2.5)*spread if not th else -.75; base=A(w)+d*.02*L+x*((i-2.5)*.013*L*(-1) if not th else .02*L); dd=d*np.cos(f)-x*np.sin(f) if not th else d*.6+x*.75-up*.25; dd=nz(dd); ls=(.052,.036,.024,.018) if not th else (.036,.028,.022); ls=[l*L*(1-.10*abs(i-2)) if not th else l*L for l in ls]
        pt=[base]; a=0; ax=np.cross(dd,up); 
        for j,l in enumerate(ls):
            if j>0: a+=curl[min(j-1,2)]
            v=dd*np.cos(a)-up*np.sin(a); pt.append(pt[-1]+v*l)
        for j in range(len(pt)-1): e=lbone(p,pt[j],pt[j+1],r*L*(1-.12*j),1.35,1.35); o=np.minimum(o,e)
    return o
def foot(p,an,yaw=0.,r=.007,L=1.):
    q=(p-A([an[0],an[1],0]))@rz(yaw); z=an[2]; d=su(ell(q,(0,.045*L,.028),(.022,.034*L,.027)),ell(q,(0,-.005,z*.72),(.026,.036*L,.026)),.02)
    for i in range(5): x=(i-2)*.016*L; e=chain(q,[(x*.6,-.02*L,.045),(x*1.05,-.085*L,.022),(x*1.25,-(.125-.006*abs(i-1.2))*L,.012),(x*1.3,-(.158-.01*abs(i-1.2))*L,.008)],[r*1.5,r*1.2,r*1.1,r*.9],.006); d=np.minimum(d,e)
    return d
def grip(p,c,ax,palm,r=.013,L=1.,side=1,hr=.016,th=True):
    """closed fist around a handle: c centre, ax handle dir (thumb end), palm = dir from handle to knuckle back"""
    ax=nz(A(ax,float)); pl=nz(A(palm,float)-ax*(A(palm)@ax)); s=np.cross(ax,pl)*side; d=None; R=hr+r*.75
    for i in range(4):
        o=c+ax*(.030-.021*i)*L; pt=[o+(pl*np.cos(a)+s*np.sin(a))*(R+.004*(a<.3)) for a in (-.35,.55,1.6,2.7,3.6)]; e=chain(p,pt,[r*1.02,r*1.02,r*.96,r*.92,r*.82],.005); e=su(e,ell(p,c+ax*(.030-.021*i)*L+(pl*np.cos(-.30)+s*np.sin(-.30))*(R+.0075),(r*1.06,)*3),.005); d=e if d is None else su(d,e,.0022)
    b=chain(p,[c+pl*(R+.004)-s*.020+ax*.028*L,c+pl*(R+.004)-s*.020-ax*.034*L],[r*1.35,r*1.25],.01); d=su(d,b,.012)
    if th: d=np.minimum(d,chain(p,[c+pl*R*.8-s*.030+ax*.018*L,c-pl*R*.4-s*.030+ax*.040*L,c-pl*R*1.05-s*.002+ax*.036*L,c-pl*R*.7+s*.022+ax*.030*L],[r*1.45,r*1.22,r*1.10,r*.90],.008))
    return d
def stones(u,v,seed,rowh,wmin,wmax,span=8.,jit=.0,off=20.):
    """irregular courses: returns distance to nearest joint, stone id 0..1, local coords"""
    rg=np.random.default_rng(seed); rows=int(span*2/rowh)+2; hs=rowh*(1+jit*rg.uniform(-1,1,rows)); ed=np.concatenate([[0],np.cumsum(hs)]); r=np.clip(np.searchsorted(ed,v+off*0+0.0,side='right')-1,0,rows-1); dv=np.minimum(v-ed[r],ed[r+1]-v); du=np.zeros_like(u); ident=np.zeros_like(u); lu=np.zeros_like(u); wd=np.zeros_like(u)
    for k in np.unique(r):
        rr=np.random.default_rng(seed*1000+int(k)); w=rr.uniform(wmin,wmax,int(2*span/wmin)+4); e=np.cumsum(w)-span-rr.uniform(0,wmax); m=r==k; i=np.searchsorted(e,u[m]); i=np.clip(i,1,len(e)-1); du[m]=np.minimum(u[m]-e[i-1],e[i]-u[m]); ident[m]=(np.sin((i*12.9898+k*78.233+seed))*43758.5453)%1; lu[m]=(u[m]-(e[i]+e[i-1])/2); wd[m]=e[i]-e[i-1]
    return np.minimum(du,dv),ident,lu,(v-ed[r])/hs[r]-.5,du,dv
