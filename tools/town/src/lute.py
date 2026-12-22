"""The bard's lute, played or carried. Local frame: z runs from the tail to the pegs, -y is the face of the soundboard. Origin = where the neck meets the body."""
from hero import *
def lute(o,R,s=1.,plain=False,name='lt'):
    """plain=True: the battered first one (three strings, a cracked and patched top)"""
    o=A(o,float); W=lambda x,y,z: o+R@(A([x,y,z],float)*s); P=[]
    pr=pc([0,.06,.20,.42,.66,.84,.94,.985,1.],[.026,.052,.098,.128,.140,.122,.080,.036,.0]); LB=.36         # half width from neck joint down to the tail
    rib=lambda c,col: (lambda a: mix(mix(col,H('2a1a16') if not plain else H('4a3a2c'),(np.floor(a*9)%2)*.75),H('c8a86a') if not plain else H('2e241c'),sst(.46,.495,np.abs((a*9)%1-.5))*.7))(c.S[:,0])
    def bowl(a,t):
        t=np.clip(t,0,1); w=pr(t); th=np.pi*np.clip(a,0,1); return W0(np.cos(th)*w,.006+np.sin(th)*w*.92,-t*LB)
    W0=lambda x,y,z: o+np.stack([x,y,z],1)*s@R.T
    TS_=np.array([0,.05,.12,.2,.3,.42,.54,.66,.76,.84,.90,.94,.97,.99,1.]); b=SP(name+'bowl',bowl,20,14,paint('6a3f26' if not plain else '7a6248','3c2018' if not plain else '4a3c2e',.34 if not plain else .8,extra=rib,ao=.8),ts=TS_); q,N=b.PN(A([.5]),A([.6])); b.flip=1 if (N[0]@R)[1]>0 else -1; P.append(b)
    ROS=(0,-.150)
    def top(c,_):
        q=(c.P-o)@R/s; x,z=q[:,0],q[:,2]; r=np.sqrt(x*x+(z-ROS[1])**2); g=.5+.5*np.sin(x*420+3*np.sin(z*9)); col=mix(H('c79a5c' if not plain else 'a08a64'),H('a87842' if not plain else '80694a'),g*.5+.4*fbm(q,14,3,3)); w=pr(np.clip(-z/LB,0,1)); ed=w-np.abs(x); col=mix(col,H('2a1a16'),sst(.010,.006,ed)); col=mix(col,H('c8a86a' if not plain else '80694a'),sst(.0035,.002,np.abs(ed-.013)))
        if plain: col=mix(col,H('18100e'),sst(.043,.041,r)); ck=np.abs(x+.052+.010*np.sin(z*40)); col=mix(col,H('1c1410'),sst(.003,.001,ck)*(z<-.12)*(z>-.31)); p_=np.maximum(np.abs(x+.050)-.022,np.abs(z+.235)-.017); col=mix(col,H('6a4a34'),sst(.001,-.001,p_)); col=mix(col,H('d8cdb4'),sst(.0012,.0004,np.abs(p_+.004))*(np.sin((x+z)*900)>0)); return dict(c=col,r=.85)
        an=np.arctan2(z-ROS[1],x); lace=np.minimum(np.abs(np.sin(an*4+r*70)),np.abs(np.sin(an*4-r*70))); hole=sst(.046,.044,r); col=mix(col,mix(H('8a5c34'),H('140c0c'),sst(.16,.30,lace)),hole); col=mix(col,H('2a1a16'),sst(.004,.002,np.abs(r-.049))); return dict(c=col,r=.5)
    def tp(a,t): w=pr(np.clip(t,0,1))*1.02; return W0((a-.5)*2*w,np.full(len(a),.004),-t*LB)
    t_=SP(name+'top',tp,8,14,lambda c: (lambda u: paint('ffffff',extra=lambda a,_: u,ao=.8,edge=.1)(c))(top(c,None)),thick=.006*s,ts=TS_); q,N=t_.PN(A([.5]),A([.5]),1.); t_.flip=1 if (N[0]@R)[1]<0 else -1; P.append(t_)
    dk=paint('2e2024' if not plain else '54402e','1a1216' if not plain else '382a20',.42); P.append(tubeP(name+'nek',[W(0,.012,.02),W(0,.012,-.02),W(0,.012,.12),W(0,.010,.245)][1:],[.026*s,.020*s,.0185*s],dk,10,4,flat=.62,up=tuple(R@A([0,-1.,0]))))
    P.append(pt(name+'frb',lambda q: box(q,(0,0,0),(.0185*s,.0035*s,.155*s),.001),W(0,-.0025,.090),(.02*s,.005*s,-.16*s,.16*s),.0028,dk,60,0,R))
    for i in range(5): P.append(tubeP(name+'frt%d'%i,[W(-.019,-.0072,.215-.034*i),W(.019,-.0072,.215-.034*i)],[.0013*s]*2,paint('c8b48a',None,.6),5,1))
    pg=W(0,.012,.243); d=u_(R@A([0,.86,.50])); P.append(tubeP(name+'peg',[pg-d*.004*s,pg+d*.06*s,pg+d*.125*s],[.020*s,.017*s,.013*s],dk,8,3,flat=.55,up=tuple(R@A([0,-1.,0]))))
    n=6 if not plain else 3
    for i in range(6 if not plain else 4): m=1 if i%2 else -1; c=pg+d*(.022+.017*i)*s; P.append(tubeP(name+'pin%d'%i,[c+R@A([m*.012,0,0])*s,c+R@A([m*.036,0,0])*s,c+R@A([m*.044,0,0])*s],[.0036*s,.0044*s,.0072*s],BRASS(i) if not plain else dk,6,2,flat=.6))
    for i in range(n): x=(i-(n-1)/2)*(.0055 if not plain else .009); P.append(tubeP(name+'str%d'%i,[W(x*1.7,-.0100,-.300),W(x,-.0105,.243)],[.0009*s]*2,lambda c: dict(c=np.tile(H('d8cdb0'),(c.n,1)),r=.4),4,1))
    P.append(pt(name+'brg',lambda q: box(q,(0,0,0),(.042*s,.006*s,.007*s),.002),W(0,-.004,-.300),(.045*s,.008*s,-.01*s,.01*s),.0026,dk,60,0,R)); return P
if __name__=='__main__':
    P=lute((0,0,.45),np.eye(3))+lute((.42,0,.45),rz(.0),plain=True)+lute((-.42,0,.45),rz(np.pi-.5)); bake2('t_lute',P,1024,ao=.15)
