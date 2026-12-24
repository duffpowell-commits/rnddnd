"""room pieces: every function returns Parts, placed at c with a yaw"""
from kit3 import *
def at(f,c,yaw=0.,tilt=None): R=rz(yaw)@(tilt if tilt is not None else np.eye(3)); c=A(c,float); return (lambda p: f((p-c)@R))
def pt(name,f,c,ext,res,col,tris,yaw=0.,tilt=None,disp=None,**k):
    """ext: half sizes (x,y,z lo, z hi)"""
    ex,ey,z0,z1=ext; R=rz(yaw)@(tilt if tilt is not None else np.eye(3)); cs=A([R@A([a,b,z]) for a in(-ex,ex) for b in(-ey,ey) for z in(z0,z1)])+A(c,float); return Part(name,at(f,c,yaw,tilt),cs.min(0)-.01,cs.max(0)+.01,res,col,tris,disp,**k)
def wood(base='7a5232',ax=2,seed=0,b2=None,r=.9,ao=.85,grad=None):
    b=H(base)
    def ex(c,col): q=c.P.copy(); q[:,ax]*=.07; q=q+.02*fbm(c.P,6,2,seed+2)[:,None]; g=fbm(q,48,4,seed); kn=sst(.012,.0,np.abs(fbm(q,16,2,seed+7)-.5)); col=mix(b*.66,np.minimum(b*1.25,1),sst(.25,.75,g)); return mix(col,b*.42,kn*.55)
    return paint(base,b2,r,0,.10,6,.6,ao,grad,seed,ex)
def beam(name,a,b,w,d,col,seed=0,tris=160):      # hand-hewn timber
    a,b=A(a,float),A(b,float); R=aim(a,b,(0,1,0) if abs(u_(b-a)[1])<.9 else (0,0,1)); L=np.linalg.norm(b-a); m=(a+b)/2; f=lambda p: (lambda q: box(q+.010*(np.stack([fbm(p,3.5,2,seed),fbm(p,3.5,2,seed+1),q[:,0]*0+.5],1)-.5),(0,0,0),(w,d,L/2),.010))((p-m)@R); lo,hi=bbox(max(w,d)+.03,a,b); return Part(name,f,lo,hi,max(.007,min(w,d)*.28),col,tris)
def slab(name,hgt,W,H0,H1,col,tris,res=.012,disp=None,depth=.10,cve=.014): return Part(name,lambda p: np.maximum((-hgt(p[:,0],p[:,2])-p[:,1])*.7,p[:,1]-.06),(-W/2,-depth-.05,H0),(W/2,.09,H1),res,col,tris,disp,.0025,cve)
def ground(name,hgt,W,col,tris,res=.012,disp=None): return Part(name,lambda p: np.maximum((p[:,2]-hgt(p[:,0],p[:,1]))*.7,-p[:,2]-.10),(-W/2,-W/2,-.12),(W/2,W/2,.08),res,col,tris,disp,.0025,.014)
def flameP(name,c,h=.10,w=.030,col=('ffd98a','ff9f3a','e0601e'),e=.62,wob=.012):
    c=A(c,float); f=lambda p: (lambda q: (np.sqrt((q[:,0]-wob*np.sin(q[:,2]/h*4))**2+q[:,1]**2)-w*np.interp(q[:,2]/h,[0,.12,.32,.6,.85,1.],[.25,.75,1.,.62,.25,0]))*.7)(p-c)
    def cl(cc): q=cc.P-c; a=np.sqrt((q[:,0]-wob*np.sin(q[:,2]/h*4))**2)/w+q[:,2]/h*.8; k=mix(np.tile(H(col[0]),(cc.n,1)),H(col[1]),sst(.35,.75,a)); return dict(c=mix(k,H(col[2]),sst(.85,1.25,a)),r=1.,e=e)
    return Part(name,f,c-A([w*1.8,w*1.8,.01]),c+A([w*1.8,w*1.8,h+.01]),max(.0025,w*.12),cl,260)
def candle(c,h=.10,r=.018,name='cd',seed=0,wax='e8dcc0'):
    c=A(c,float); f=lambda p: (lambda q: np.min([cyl(q,(0,0,0),(0,0,h),r,.004)]+[cone(q,(np.cos(a)*r,np.sin(a)*r,h-.002),(np.cos(a)*r*1.12,np.sin(a)*r*1.12,h*(1-l)),.0045,.0062) for a,l in((.4+seed,.4),(2.2+seed,.7),(3.9+seed,.3),(5.2+seed,.55))],0))(p-c)
    return [Part(name,f,c-A([r*1.8,r*1.8,.0]),c+A([r*1.8,r*1.8,h+.01]),.0032,lambda cc: dict(c=mix(H(wax)*.8,np.minimum(H(wax)*1.1,1),sst(0,h,cc.P[:,2]-c[2])),r=.6,e=.35*sst(h*.4,h,cc.P[:,2]-c[2])),300),flameP(name+'f',c+A([0,0,h+.004]),.055,.012)]
def lantern(c,s=1.,name='ln',frame='4a4038',glow='ffc466',yaw=0.,hook=.10):
    c=A(c,float); w,h=.055*s,.085*s; fr=lambda q: np.min([box(q,(0,0,-h-.008*s),(w*1.12,w*1.12,.012*s),.005),box(q,(0,0,h+.006*s),(w*1.12,w*1.12,.010*s),.005),(lambda k: np.maximum(np.abs(k[:,0])+np.abs(k[:,1])*0,np.abs(k[:,1]))-np.interp(k[:,2],[h+.012*s,h+.060*s],[w*1.05,.014*s]))(q)*.7+np.where((q[:,2]<h+.012*s)|(q[:,2]>h+.060*s),.02,0),tor(q,(0,0,h+.080*s),.024*s,.005*s,1)]+[box(q,(a*w,b*w,0),(.006*s,.006*s,h),.002) for a in(-1,1) for b in(-1,1)]+[box(q,(0,b*w,0),(w,.003*s,.004*s),.001) for b in(-1,1)]+[box(q,(a*w,0,0),(.003*s,w,.004*s),.001) for a in(-1,1)],0)
    return [pt(name,fr,c,(w*1.4,w*1.4,-h-.03*s,h+.115*s),.0040*s,metal(frame),900,yaw),pt(name+'g',lambda q: box(q,(0,0,0),(w*.93,w*.93,h*.97),.004),c,(w,w,-h,h),.008*s,lambda cc: (lambda q: (lambda d: dict(c=mix(mix(H('fff0c0'),H(glow),sst(.12,.62,d)),H(glow)*A([.80,.52,.36]),sst(.55,1.35,d)),r=.4,e=.34*(1-.55*sst(.4,1.3,d))))(np.sqrt((np.minimum(np.abs(q[:,0]),np.abs(q[:,1]))/(w*.80))**2+((q[:,2]+.03*s)/(h*.95))**2)))((cc.P-c)),60,yaw)]
def barrel(c,h=.62,r=.23,col='8a5a34',hoop='5a5650',name='br',yaw=0.):
    R=lambda z: r*(.82+.20*np.sin(np.clip(z/h,0,1)*np.pi)); n=14; f=lambda q: (lambda a,rr: np.maximum(np.maximum((rr-R(q[:,2])+.006*sst(.84,1.,np.abs(((a/(2*np.pi)*n)%1)-.5)*2))*.9,np.maximum(-q[:,2],q[:,2]-h)),-np.maximum(rr-R(h)+.024,h-.035-q[:,2])))(np.arctan2(q[:,1],q[:,0]),ln(q[:,:2]))
    P=[pt(name,f,c,(r*1.1,r*1.1,0,h),.0062,wood(col,2,3),1300,yaw)]
    for i,z in enumerate((.10,.34,.68,.90)): P.append(pt(name+'h%d'%i,lambda q,z=z*h: np.maximum(np.abs(ln(q[:,:2])-R(q[:,2])-.003)-.005,np.abs(q[:,2]-z)-.017),c,(r*1.1,r*1.1,z*h-.03,z*h+.03),.0070,metal(hoop),260,yaw))
    return P
def crate(c,s=(.22,.18,.17),col='9a7048',name='cr',yaw=0.):
    a,b,h=s; f=lambda q: np.min([box(q,(0,0,h),(a*.96,b*.96,h*.96),.004)]+[box(q,(0,y*b,z),(a,.012,h*.29),.006) for y in(-1,1) for z in(h*.32,h,h*1.68)]+[box(q,(x*a,0,z),(.012,b,h*.29),.006) for x in(-1,1) for z in(h*.32,h,h*1.68)]+[box(q,(x*a*.90,y*(b+.012),h),(.024,.010,h),.005) for x in(-1,1) for y in(-1,1)],0); return [pt(name,f,c,(a+.03,b+.03,0,2*h),.0075,wood(col,0,5),900,yaw)]
def bottle(c,h=.20,r=.034,col='3f6a4a',name='bt',e=0.): return [pt(name,lambda q: (ln(q[:,:2])-np.interp(q[:,2],[0,.01,h*.55,h*.70,h*.80,h*.95,h],[r*.9,r,r,r*.55,r*.36,r*.36,r*.42]))*.8 if False else np.maximum((ln(q[:,:2])-np.interp(q[:,2],[0,.01,h*.55,h*.70,h*.80,h*.95,h],[r*.9,r,r,r*.55,r*.36,r*.36,r*.42]))*.8,np.maximum(-q[:,2],q[:,2]-h)),c,(r*1.2,r*1.2,0,h),.0040,paint(col,None,.28,e=e),260)]
_bottle=bottle
def bottle(*a,**k): P=_bottle(*a,**k); [setattr(p,'round',float(os.environ.get('ROUND',.55))) for p in P]; return P      # keeps its shape in the light set
def book(c,s=(.070,.095,.018),col='7a2f2a',yaw=0.,name='bk'): a,b,h=s; return [pt(name,lambda q: np.minimum(np.maximum(box(q,(0,0,h),(a,b,h),.004),-box(q,(.012,0,h),(a,b*1.1,h*.72),.001)),box(q,(.004,0,h),(a*.92,b*.95,h*.74),.001)),c,(a,b,0,2*h),.0040,lambda cc: paint(col,None,.8,extra=lambda cx,cl: (lambda q: mix(cl,H('e0cfa8'),((np.abs(q[:,0]-.004)<a*.925)&(np.abs(q[:,1])<b*.955)&(np.abs(q[:,2]-h)<h*.75)&((q[:,0]>-a*.8)))*1.))((cx.P-A(c))@rz(yaw)))(cc),180,yaw)]
def sack(c,r=.15,h=.24,col='b59a6a',name='sk',seed=0): return [pt(name,lambda q: su(ell(q,(0,0,h*.44),(r,r*.9,h*.48)),su(cone(q,(0,0,h*.85),(0,0,h*1.0),r*.28,r*.22),ell(q,(0,0,h*1.10),(r*.42,r*.36,h*.10)),.02),.04)+.006*np.sin(np.arctan2(q[:,0],q[:,1])*9+q[:,2]*9)*sst(h*.4,h*.9,q[:,2]),c,(r*1.15,r*1.1,-.02,h*1.25),.0055,paint(col,None,.95,seed=seed),900,seed,None,knit(.0012,500))]
def shelf(c,w=.40,d=.10,name='sf',col='6e4a2c',yaw=0.): return [pt(name,lambda q: np.min([box(q,(0,-d,0),(w,d,.014),.005),box(q,(-w*.72,-.06,-.07),(.016,.05,.06),.006),box(q,(w*.72,-.06,-.07),(.016,.05,.06),.006)],0),c,(w,2*d,-.15,.02),.0070,wood(col,0,2),260,yaw)]
def cloth_hang(name,c,w,h,col,yaw=0.,n=5,amp=.018,seed=0,extra=None,tris=700,sag=.04): return pt(name,lambda q: np.maximum(np.maximum(np.abs(q[:,1]-amp*np.sin(q[:,0]/w*np.pi*n+q[:,2]*3)*sst(0,-h*.5,q[:,2]))-.006,np.abs(q[:,0])-w*(1+.04*np.sin(q[:,2]*9))),np.maximum(q[:,2]+sag*(1-(q[:,0]/w)**2),-q[:,2]-h+.02*np.sin(q[:,0]/w*7+seed)))*.7,c,(w*1.06,amp+.03,-h-.03,.02),.0080,paint(*col,.95,seed=seed,extra=(lambda cc,cl: extra((cc.P-A(c))@rz(yaw),cl)) if extra else None),tris,yaw)
def rock(name,c,s,col,seed=0,tris=500,extra=None): c=A(c,float); s=A(s,float); return Part(name,lambda p: ell(p,c,s)+min(s)*.55*(fbm(p,2.2/max(s),3,seed)-.5)+min(s)*.10*(fbm(p,8/max(s),3,seed+3)-.5),c-s*1.4,c+s*1.4,max(.006,min(s)*.07),paint(col,None,.95,seed=seed,extra=extra),tris)
