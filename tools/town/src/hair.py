"""hair with body: one combed mass that covers the scalp and closes the hairline, then broad curved locks laid over it. rags: same cut, unkempt."""
from mk import *
HL=pc([0,16,32,46,62,76,92,106,122,180],[.70,.71,.80,.62,.22,.0,-.04,-.45,-.86,-.96])
def _az(q): return np.degrees(np.arctan2(q[:,0],-(q[:,1]-.12)))
def shell(q):
    d=ell(q,(0,.15,.31),(1.015,1.10,1.035)); z=q[:,2]; r=np.interp(z,[-1.1,-.8,-.4,.1,.4],[.74,.84,.97,1.02,.98]); cy=np.interp(z,[-1.1,-.6,.2],[.22,.20,.16]); e=np.sqrt((q[:,0]/r)**2+((q[:,1]-cy)/(r*1.05))**2); d2=np.maximum((e-1)*r*.9,np.maximum(z-.40,-1.02-z)); return su(d,d2,.10)
def flow(q,px=.10,mess=0.):
    """one number per strand: constant along the comb direction. front hair is combed from the parting back over the ears, the rest falls from the crown"""
    a=np.abs(_az(q)); z=q[:,2]; m=np.where(q[:,0]>px,1.,-1.); top=np.arctan2(q[:,1]-.12,np.maximum(np.abs(q[:,0]-px),.02)+.55*np.clip(.9-z,0,2)); fall=np.radians(a); k=sst(.15,.75,z); f=fall*1.6*(1-k)+top*1.9*k; return f+m*.7+.10*np.sin(z*6+m)+mess*.25*(fbm(q,2.2,2,5)-.5)
def massP(f,col,mess=0.,px=.10):
    R=f.R; S=f.S
    def g(p,fine=True):
        q=f.q(p); d=shell(q); hl=HL(np.abs(_az(q)))+.045*np.sin(_az(q)*.21+1)+.02*np.sin(_az(q)*.9); cut=(hl-q[:,2])*.72; w=flow(q,px,mess); amp=sst(.02,.30,-cut)*(1-.75*np.exp(-((np.abs(_az(q))-66)/22)**2)*sst(.9,.5,q[:,2])); d=d-(.034*np.cos(w*13)+.010*np.cos(w*29+1.3)*sst(-.3,-.05,-np.abs(q[:,2]-.3)+.1))*amp; part=np.exp(-((q[:,0]-px-.03*np.sin(q[:,1]*5))/.030)**2)*sst(.75,1.0,q[:,2])*sst(.45,-.1,q[:,1]); d=d+.055*part; return si(d,cut,.10)*S*.70
    B,Rt,T=[H(x) for x in col]
    def paintf(c):
        q=f.q(c.P); w=flow(q,px,mess); s=.5+.5*np.cos(w*13); s2=.5+.5*np.cos(w*60+3*np.sin(w*5)); s3=.5+.5*np.cos(w*135+2*np.sin(w*11)); col=mix(Rt,B,.25+.6*s); grey=sst(.58,.80,.5+.5*np.sin(w*9.3+2.))*.55+.55*np.exp(-((np.abs(_az(q))-68)/20)**2)*sst(.9,.4,q[:,2]); col=mix(col,T,np.clip(grey,0,.8)*(.35+.65*s2)); col=col*(.80+.22*s2+.16*s3)[:,None]; sheen=np.exp(-((q[:,2]-.80)/.16)**2)*(.3+.7*s)*.30; col=mix(col,np.minimum(B*2.3+.10,1),sheen); k=np.clip(1-c.ao,0,1)**1.1*.8; col=mix(col,col*SH['sh']*1.5+SH['sh']*.06,k); return dict(c=col,r=.55)
    return Part('hair_mass',g,f.c-S*A([1.45,1.45,1.5]),f.c+S*A([1.45,1.6,1.6]),.0030,paintf,1500)
def strands(base,root,tip,seed,hi=.42):
    B,Rt,T=H(base),H(root),H(tip); rg=np.random.default_rng(seed); k=rg.uniform(.92,1.10); ph=rg.uniform(0,6.28,4)
    def f(c):
        a,t=c.S[:,0]*2*np.pi,c.S[:,1]; w=a+.35*np.sin(t*4+ph[0]); g=.5+.5*np.sin(w*4+ph[1]); g2=.5+.5*np.sin(w*11+ph[2]+.8*np.sin(t*5)); g3=.5+.5*np.sin(w*23+ph[3]); col=mix(Rt,B,sst(-.05,.34,t)); wh=sst(.72,.95,.5+.5*np.sin(w*7+ph[0]*3)); col=mix(col,T,wh*.42*sst(.05,.3,t)); col=mix(col,B*1.25,sst(.55,1.,t)*.5); col=col*(k*(.58+.26*g+.26*g2+.16*g3))[:,None]
        top=sst(.05,.75,c.N[:,2]*.7-c.N[:,1]*.45)*np.exp(-((t-.36)/.16)**2)*(.15+.85*g2*g); col=mix(col,np.minimum(B*2.2+.14,1),top*hi); q=np.clip(1-c.ao,0,1)**1.1*.80; return dict(c=mix(col,col*SH['sh']*1.5+SH['sh']*.08,q),r=.62)
    return f
def at(az,th,o,f,z=None):
    """point on the mass, o outside it"""
    a=np.radians(az); t=np.radians(min(th,90)); d=A([np.sin(a)*np.sin(t),-np.cos(a)*np.sin(t),np.cos(t)]); p=A([0,.15,.31])+d*A([1.015,1.10,1.035]); n=nz((d/A([1.015,1.10,1.035]))[None])[0]
    if th>90: h=(th-90)/60*1.35; k=np.interp(h,[0,.5,1.35],[1,.96,.80]); p=A([p[0]*k,.15+(p[1]-.15)*k,p[2]-h])
    return p+n*o,n
W0=((0,.35),(.14,.85),(.42,1),(.72,.78),(.90,.38),(1,.03))
def hair(f,hat=False,mess=0.,seed=9,base='4a3a30',root='201512',tip='a49a92',px=.10):
    rg=np.random.default_rng(seed); P=[massP(f,(base,root,tip),mess,px)]; i=0; e_=lambda k: rg.uniform(-k,k)
    def add(pts,w,grey=0.,flat=.46,sub=4,prof=W0,n=None,seg=6):
        nonlocal i; q=A([p[0] if isinstance(p,tuple) else p for p in pts]); nn=n if n is not None else (pts[len(pts)//2][1] if isinstance(pts[len(pts)//2],tuple) else nz((q[len(q)//2]-A([0,.15,.2]))[None])[0]); b=mix(H(base),H(tip),grey); hx=lambda v: '%02x%02x%02x'%tuple(int(np.clip(x,0,1)*255) for x in np.ravel(v)); L=lock('hair%d'%i,[f.w(p) for p in q],w*f.S,strands(hx(b),hx(mix(H(root),b,.25+.3*grey)),tip,i+seed),flat,up=tuple(f.R@nn),seg=seg,sub=sub,prof=prof,ridge=.26); p0=rg.uniform(0,6.28); L.disp=lambda a,t,p0=p0: (.0016*np.sin(a*2*np.pi*6+p0+1.4*np.sin(t*4))+.0010*np.sin(a*2*np.pi*13+p0*2+np.sin(t*5)))*sst(0,.08,t); P.append(L); i+=1
    G=lambda *r: at(*r,f)
    # back and sides: broad overlapping locks from the crown to the collar, tips turned out
    for lay,(n,t0,t1,o,w) in enumerate(((9,58,146,.035,.30),(8,40,124,.075,.30))):
        for k in range(n):
            az=104+152*(k+.5)/n+e_(4)+(6 if lay else 0); s=rg.choice([-1,1])*rg.uniform(5,10)*(1+mess); e=t1+e_(7+10*mess); add([G(az,t0,-.05),G(az+s*.7,t0+(e-t0)*.30,o),G(az-s*.5,t0+(e-t0)*.62,o+.035),G(az+s*.3,t0+(e-t0)*.86,o+.02+.03*mess),G(az+s*1.3,e,o+.13+e_(.05)+.08*mess)],w*rg.uniform(.88,1.12),grey=.12+.25*(rg.random()<.3))
    # front: combed from the parting, up off the brow, over the ear and down behind it
    for m in(-1,1):
        n=6; 
        for k in range(n):
            u=k/(n-1); z0=(.82+.30*u) if not hat else .80; a0=m*(10+16*u); y0=-.70+.62*u; r=A([px*(1-.6*u)+m*.03,y0,1.12+.17*u if u>.15 else 1.02]); lift=(.10-.03*u)+.03*mess
            if hat: continue
            tz=62+4*u; a1=m*(38+18*u); a2=m*(78+16*u); a3=m*(108+10*u); s=e_(4+6*mess); add([r-A([0,0,.10]),G(m*(22+22*u)+s*.4,40-8*u,lift),G(a1+m*14+s,58+2*u,lift+.01),G(a2+m*8,80,.085),G(a3+m*4+s,108,.075),G(a3+m*14-s,136+6*e_(1),.13+.10*mess+e_(.03))],(.27-.03*u)*rg.uniform(.92,1.08),grey=(.62 if k==0 else .34 if k==1 else .12),sub=4,flat=.42)
        if hat:            # under the cap: full waves from below the band, off the brow, over the ear and behind it
            for k in range(5):
                u=k/4; s=e_(3); add([G(m*(12+30*u),50,-.20),G(m*(26+26*u)+s,66,-.02),G(m*(56+18*u),82,.085),G(m*(86+12*u)+s,96,.085),G(m*(106+10*u),118,.07),G(m*(116+14*u)-s,142,.15)],.25*rg.uniform(.9,1.08),grey=(.62,.42,.2,.12,.12)[k],sub=4,flat=.44)
    for k in range(10 if hat else 14):   # thin loose strands on top break up the big shapes
        az=rg.uniform(70,290) if hat else rg.uniform(55,305); t0=rg.uniform(74,86) if hat else rg.uniform(40,70); s=e_(10)*(1+mess); e=rg.uniform(124,150); add([G(az,t0,.02),G(az+s*.6,t0+(e-t0)*.3,.115),G(az-s*.3,t0+(e-t0)*.65,.135),G(az+s,e,.16+.12*mess*rg.random())],rg.uniform(.06,.095),grey=rg.random()*.6,sub=4,flat=.5,seg=6)
    if not hat:            # what won't stay back
        for x,a,l,w in((-1,26,1.,.15),(-1,44,.80,.12),(1,30,.72,.13)) if mess>.3 else ((1,24,.7,.12),):
            y=-.93; p0=A([px+x*.02,-.60,1.10]); add([p0,A([px+x*.16,-.98,1.06]),A([px+x*(.30+a*.004),-1.10,.74]),A([px+x*(.26+a*.006),-1.04,.74-.36*l]),A([px+x*(.36+a*.006),-1.03,.74-.66*l])],w,grey=.45 if a<30 else .15,sub=4,flat=.40,n=nz(A([[x*.3,-1,.2]]))[0],prof=((0,.4),(.2,.9),(.5,1),(.8,.55),(1,.03)))
    return P
if __name__=='__main__':
    import bard as b; from concurrent.futures import ProcessPoolExecutor
    w=sys.argv[1]; F_=b.face((0,0,0),np.eye(3),grime=.6 if w=='r' else 0.); P=[F_.part(5200),F_.balls(),F_.brows((.034,.056,.044,.008),h=.052)]+b.whiskers(F_,w!='r')+(hair(F_,False,.6,21) if w=='r' else hair(F_,True,0.)+b.beret(F_)); bake2('th_'+w,P,1024,ao=.12,rays=20)
