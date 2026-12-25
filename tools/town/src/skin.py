"""python3 skin.py bard|ragged: joints and vertex weights for the game's skeleton (bone names and rest turns come from the game's own heroes)"""
import sys,json; from bard import *
if sys.argv[1] in("guest","footman"): from drown import *
if sys.argv[1].rstrip("123") in("knight","mage","rogue","barbarian"): from party import trig_
n=sys.argv[1]; PFX='lo_' if float(os.environ.get('LOWF',0)) else ''; J=trig_(n.rstrip('123')) if n.rstrip('123') in('knight','mage','rogue','barbarian') else trig(); d=np.load(core.OUT+PFX+'bd_'+n+'_skin.npz'); V=d['V']; names=d['names'][d['part']]
pl,nk=J['pel'],J['neck']; B={'root':A([0,0,0.]),'pelvis':pl-A([0,0,.005]),'spine_01':pl+A([0,0,.105]),'spine_02':pl+A([0,0,.215]),'spine_03':pl+A([0,0,.325]),'neck_01':nk+A([0,.004,.0]),'Head':nk+A([0,-.010,.060])}; FG=('index','middle','ring','pinky'); HL=1.0; HJ={}
for k,s in(('L','_l'),('R','_r')):
    m=1 if k=='L' else -1; wr=J['wr'+k]; B['clavicle'+s]=nk+A([m*.022,-.02,-.035]); B['upperarm'+s]=J['sh'+k]; B['lowerarm'+s]=J['el'+k]; B['hand'+s]=wr; B['thigh'+s]=J['hip'+k]; B['calf'+s]=J['kn'+k]; B['foot'+s]=J['an'+k]; B['ball'+s]=A([J['an'+k][0],J['an'+k][1]-.105,.024])
    R=np.stack([A([0,-1.,0]),A([0,0,1.]),A([m*1.,0,0])],1); HJ[s]=(wr,R)          # hand space: x toward the thumb, y back of the hand, z along the fingers
    for i,f in enumerate(FG):
        b0=A([(1.5-i)*.0195,0,.080-.004*abs(i-1.2)]); q=1-.09*abs(i-1.3)
        for j,l in enumerate((0,.034,.058)): B['%s_%02d%s'%(f,j+1,s)]=wr+R@(b0+A([0,0,l*q]))
    t0=A([.030,-.006,.028]); a,b=.62,.42; t1=t0+A([np.sin(a),-.35*b,np.cos(a)])*.034; 
    for j,q in enumerate((t0,t1,t1+u_([np.sin(a*.72),-.9*b,np.cos(a*.72)])*.014)): B['thumb_%02d%s'%(j+1,s)]=wr+R@q
ORD=list(B); ID={b:i for i,b in enumerate(ORD)}; W=np.zeros((len(V),len(ORD)))
S=lambda a,b,x: sst(a,b,x)
def put(m,**w):
    for b,v in w.items(): W[m,ID[b]]+=v if np.ndim(v)==0 else v[m]
z=V[:,2]; x=V[:,0]; ax=np.abs(x); L=x>0; hz=pl[2]
def torso(m,arms=0.):
    q=[S(pl[2]+c-.045,pl[2]+c+.045,z) for c in(.070,.170,.280)]; w=[1-q[0],q[0]*(1-q[1]),q[1]*(1-q[2]),q[2]*q[1]]; tot=sum(w); a=S(.110,.205,ax)*S(pl[2]+.30,pl[2]+.38,z)*arms; put(m,**{b:v/tot*(1-a) for b,v in zip(('pelvis','spine_01','spine_02','spine_03'),w)}); put(m&L,upperarm_l=a*.7,clavicle_l=a*.3); put(m&~L,upperarm_r=a*.7,clavicle_r=a*.3)
def hand(m,s):
    wr,R=HJ['_'+s]; q=(V-wr)@R; n_=np.nonzero(m)[0]; q=q[n_]; hd=S(-.022,.014,q[:,2]); W[n_,ID['lowerarm_'+s]]+=1-hd
    tj=[(B['thumb_%02d_%s'%(j,s)]-wr)@R for j in(1,2,3)]; end=tj[2]+(tj[2]-tj[1])*1.1; dt=chain(q,tj+[end],[.0]*4,.001); fd=np.stack([np.abs(q[:,0]-((1.5-i)*.0195+(1.5-i)*.07*np.clip(q[:,2]-.08,0,1))) for i in range(4)],1); fi=fd.argmin(1); dfg=np.where(q[:,2]>.070,fd.min(1),.05+(.070-q[:,2])); th=S(.004,-.004,dt-dfg-.002)*S(.012,.024,q[:,0]); th*=S(.018,.045,q[:,2])
    pr=((q-tj[0])@u_(end-tj[0])); a1=S(-.010,.012,pr); a2=S(.026,.040,pr); a3=S(.042,.054,pr)
    for j,w in enumerate((a1*(1-a2),a2*(1-a3),a3)): W[n_,ID['thumb_%02d_%s'%(j+1,s)]]+=hd*th*w
    W[n_,ID['hand_'+s]]+=hd*th*(1-a1)
    k=1-.09*np.abs(fi-1.3); b0=.080-.004*np.abs(fi-1.2); r=(q[:,2]-b0)/k; b1,b2,b3=S(-.009,.007,r),S(.027,.041,r),S(.052,.064,r)
    for i,f in enumerate(FG):
        on=fi==i
        for j,w in enumerate((b1*(1-b2),b2*(1-b3),b3)): W[n_,ID['%s_%02d_%s'%(f,j+1,s)]]+=hd*(1-th)*w*on
    W[n_,ID['hand_'+s]]+=hd*(1-th)*(1-b1)
def arm(m,s):
    sh,el,wr=B['upperarm_'+s],B['lowerarm_'+s],B['hand_'+s]; sg=1 if s=='l' else -1; q=x*sg; c=(1-S(sh[0]*sg-.045,sh[0]*sg+.045,q)); f=S(el[0]*sg-.035,el[0]*sg+.035,q); hd=S(wr[0]*sg-.018,wr[0]*sg+.022,q); cl=S(.05,.13,q)*.7; put(m,**{'spine_03':c*(1-cl),'clavicle_'+s:c*cl,'upperarm_'+s:np.maximum(1-c-f,0),'lowerarm_'+s:f*(1-hd),'hand_'+s:f*hd})
def leg(m,s):
    h,k,a=B['thigh_'+s],B['calf_'+s],B['foot_'+s]; hp=S(h[2]-.03,h[2]+.07,z)*.8; lo=1-S(k[2]-.045,k[2]+.045,z); ft=(1-S(a[2]-.012,a[2]+.040,z)); to=ft*S(-a[1]+.075,-a[1]+.115,-V[:,1]); put(m,**{'pelvis':hp,'thigh_'+s:np.clip(1-hp-lo,0,1),'calf_'+s:lo*(1-ft),'foot_'+s:ft-to,'ball_'+s:to})
P=lambda *p: np.array([any(str(q).startswith(k) for k in p) for q in d['names']])[d['part']]
done=np.zeros(len(V),bool)
def grp(m): global done; m=m&~done; done|=m; return m
for q_ in {str(x) for x in d['names'] if str(x).startswith('b:')}: b_=q_[2:].split('#')[0]; put(grp(np.isin(names,[q_])),**{b_:1.})
m=grp(P('bare'))       # chest and arms in one skin: the trunk's weights run into the arm's across the shoulder
if m.any():
    torso(m); T0=W[m].copy(); W[m]=0; arm(m&L,'l'); arm(m&~L,'r'); T1=W[m].copy(); k=(S(.06,.17,ax)*S(nk[2]-.21,nk[2]-.11,z))[m][:,None]; W[m]=T0*(1-k)+T1*k
put(grp(P('face','eyes','brow','hair','hbd','hat','hband','hpin','hplm','hoop','cap')),Head=1.)
m=grp(P('neck')); t=S(nk[2]-.005,nk[2]+.045,z); put(m,Head=t*.6,neck_01=t*.4+(1-t)*.35,spine_03=(1-t)*.65)
m=grp(P('ruff','cowl','scarf')); put(m,spine_03=.70,neck_01=.30)
for s,K in(('l','L'),('r','R')):
    hand(grp(np.isin(names,['hand'+K])),s)
    put(grp(np.isin(names,[p+K for p in('cuf','lace')])),**{'lowerarm_'+s:1.}); arm(grp(np.isin(names,[p+K for p in('puff','pbnd','slv','cuf','lace','arm')])|P('wrp'+K)),s); leg(grp(np.isin(names,[p+K for p in('leg','boot','sole','shin','roll')])|P('cuff'+K,'bs'+K,'bb'+K)),s)
m=grp(P('tails','skrt','ropeb','ropec','sash')); t=S(hz+.0,hz-.30,z)*.88; sd=S(-.09,.09,x); put(m,pelvis=1-t,thigh_l=t*sd,thigh_r=t*(1-sd))
m=grp(P('belt','bk','pch','rope')); put(m,pelvis=.75,spine_01=.25)
m=grp(P('clk')); t=S(nk[2]-.12,pl[2]-.05,z); put(m,spine_03=1-t*.85,pelvis=t*.85)
m=grp(P('reed','rcord','shawl')); a=S(.13,.30,ax)*.62; put(m,spine_03=1-a); put(m&L,upperarm_l=a); put(m&~L,upperarm_r=a)
torso(grp(np.ones(len(V),bool)),1.)
W/=np.maximum(W.sum(1),1e-9)[:,None]; o=np.argsort(-W,1)[:,:4]; w4=np.take_along_axis(W,o,1); w4/=w4.sum(1)[:,None]; assert np.isfinite(w4).all() and (w4.sum(1)>.99).all()
T=d['T']; tan=np.stack([T[:,0],T[:,2],-T[:,1],d['w']],1).astype('f4'); open(core.OUT+PFX+'bd_'+n+'.skn','wb').write(tan.tobytes()+o.astype('i4').tobytes()+w4.astype('f4').tobytes())
json.dump({b:[float(B[b][0]),float(B[b][2]),float(-B[b][1])] for b in ORD},open(core.OUT+PFX+'bd_'+n+'_joints.json','w')); print(n,len(V),'verts skinned')
