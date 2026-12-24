# 1. GRIM AND REAL: anatomical proportions, worn iron, real bone, one warm torch
from anat import *
BONE,BDK,GRIME=hexc('b3a284'),hexc('6a5236'),hexc('2c2118')
def bone(c):
    n=fbm(c.P,22,4,1); s=fbm(c.P*A([1,1,.25]),60,3,5); col=mix(BONE*.8,BONE*1.12,n); col=mix(col,BDK,sst(.45,.72,fbm(c.P,9,4,8))*.75); col=mix(col,GRIME,np.clip(1-c.ao*1.25,0,1)**1.1*.95); col=col*(.86+.25*s)[:,None]; col=mix(col,BONE*1.25,np.clip(c.cv*.45,0,.55))
    return dict(c=col,r=.62-.12*n)
bh=lambda p: .0011*fbm(p,45,4,3)+.0016*fbm(p,140,2,9)-.0016*(sst(.05,.0,np.abs(fbm(p,16,3,21)-.5)))
def iron(base='6b6a69',rust=.5,seed=0):
    B=hexc(base)
    def f(c):
        r=sst(.62-rust*.35,.80-rust*.3,fbm(c.P,13,5,seed+2)*.75+(1-c.ao)*.45); col=mix(B*.7,B*1.05,fbm(c.P,40,3,seed)); rc=mix(hexc('4a2412'),hexc('8a4a22'),fbm(c.P,55,3,seed+7)); col=mix(col,rc,r); e=np.clip(c.cv*.8,0,1)*(1-r*.6); col=mix(col,hexc('b9b6ae'),e*.7); col=mix(col,hexc('15100c'),np.clip(1-c.ao*1.3,0,1)*.8)
        return dict(c=col,r=np.clip(.36+.42*r+.12*fbm(c.P,70,2,3)-e*.1,0,1),m=np.clip(.92-r*.9,0,1))
    return f
ih=lambda p: .0010*fbm(p,30,4,2)+.0007*fbm(p,150,2,4)-.0022*sst(.62,.72,fbm(p,11,2,31))
def cloth(a,b,wv=900.,dirt=.6,seed=0,stripe=None):
    a,b=hexc(a),hexc(b)
    def f(c):
        n=fbm(c.P,10,4,seed+3); col=mix(a,b,n); w=.5+.25*np.sin(c.P[:,0]*wv)+.25*np.sin(c.P[:,2]*wv); col=col*(.84+.22*w)[:,None]; col=mix(col,hexc('241a12'),sst(.45,.75,fbm(c.P,6,4,seed+9)+(1-c.ao)*.35)*dirt)
        if stripe is not None: col=stripe(c,col)
        return dict(c=col*(1+.25*np.clip(c.cv,-1,1))[:,None],r=.92)
    return f
def folds(sd=0,a=.006,f=14): return lambda p: a*fbm(p*A([1.6,1.6,.28]),f,3,sd)+.0008*np.sin(p[:,0]*900)*np.sin(p[:,2]*900)*.5
def mailh(s=.0105,h=.0016):
    def f(p):
        an=np.arctan2(p[:,0],-p[:,1]); u=an*.16/s; v=p[:,2]/(s*.78); r=np.floor(v); u=u+.5*(r%2); fu=u-np.floor(u)-.5; fv=v-r-.5; d=np.sqrt(fu**2+fv**2); return h*sst(.24,.05,np.abs(d-.36))
    return f
def mailc(c):
    s=.0105; an=np.arctan2(c.P[:,0],-c.P[:,1]); u=an*.16/s; v=c.P[:,2]/(s*.78); r=np.floor(v); u=u+.5*(r%2); fu=u-np.floor(u)-.5; fv=v-r-.5; d=np.abs(np.sqrt(fu**2+fv**2)-.36); k=sst(.26,.08,d); ru=sst(.5,.75,fbm(c.P,12,4,4)); col=mix(hexc('17130f'),mix(hexc('7d7a74'),hexc('6e4022'),ru),k); return dict(c=col*(.5+.5*c.ao)[:,None],r=.45+.3*ru,m=k*(1-ru)*.85)
def leather(a='4a2f1c',seed=0):
    a=hexc(a)
    def f(c): n=fbm(c.P,30,4,seed); col=mix(a*.6,a*1.25,n); col=mix(col,a*2.0+.05,np.clip(c.cv*.5,0,.5)); return dict(c=col*(.45+.55*c.ao)[:,None],r=.58)
    return f
lh=lambda p: .0012*fbm(p,60,4,6)
def wood(a='5a4028',ax=2,seed=0):
    a=hexc(a)
    def f(c):
        q=c.P.copy(); q[:,ax]*=.06; g=fbm(q,70,4,seed); col=mix(a*.45,a*1.35,g); col=mix(col,hexc('181008'),np.clip(1-c.ao*1.2,0,1)); return dict(c=col*(.8+.4*fbm(c.P,5,2,seed+4))[:,None]*(1+.3*np.clip(c.cv,-1,1))[:,None],r=.8)
    return f
def woodh(ax=2,h=.003,seed=0):
    def f(p): q=p.copy(); q[:,ax]*=.06; return h*fbm(q,70,4,seed)
    return f
def sword(c,d,face,L=.86,w=.026,hl=.10,g=.10,seed=0,rust=.6,nick=.004):
    """c = grip centre, d = blade direction"""
    R=aim(c,A(c)+nz(A(d,float)),face); t=lambda p:(p-A(c))@R
    def bl(p):
        q=t(p); z=q[:,2]-hl; W=w*(1-.35*np.clip(z/L,0,1))*np.clip((L-z)/.10,0,1)**.7+.0005; W=W-nick*sst(.55,.75,vnoise(np.ascontiguousarray(np.stack([z*30+seed,np.sign(q[:,0])*3,z*0],1)),seed)); e=np.abs(q[:,0])/np.maximum(W,1e-4); th=.0042*(1-e**1.6*.9)-.0014*(np.abs(q[:,0])<.006)*(z<L*.6); return np.maximum(np.maximum(np.abs(q[:,0])-W,np.abs(q[:,1])-np.maximum(th,.0006))*.6,np.maximum(-z,z-L))
    gd=lambda p: (lambda q: chain(q,[(-g,0,hl+.012),(-g*.5,0,hl-.002),(0,0,hl-.004),(g*.5,0,hl-.002),(g,0,hl+.012)],[.0085,.0065,.009,.0065,.0085],.01))(t(p))
    gp=lambda p: (lambda q: cone(q,(0,0,-hl*.8),(0,0,hl-.01),.0125,.0145)+.0012*np.sin(q[:,2]*420+np.arctan2(q[:,1],q[:,0])))(t(p))
    pm=lambda p: (lambda q: ell(q,(0,0,-hl*.8-.022),(.026,.014,.026)))(t(p))
    C_=A(c); D=nz(A(d,float)); tip=C_+D*(hl+L); lo=np.minimum(C_,tip)-.14; hi=np.maximum(C_,tip)+.14; I=iron('77746d',rust,seed)
    a=C_+D*hl; b1=np.minimum(a,tip)-.04; b2=np.maximum(a,tip)+.04
    return [Part('blade',bl,b1,b2,.0022,I,500,ih),Part('guard',gd,C_-.16,C_+.16,.003,I,220,ih),Part('gripw',gp,C_-.14,C_+.14,.0025,leather('3a2316'),160),Part('pommel',pm,C_-.17,C_+.17,.003,I,140,ih)]
def skeleton():
    J=rig(leg=(.43,.41),sh=.175,arm=(.30,.265),lean=(.03,.16),neck=.11,RA=((-.45,-.35,-.85),(.12,-.90,.10)),LA=((.55,-.45,-.75),(-.22,-.88,.32)),RL=((-.16,-.42,-1),(-.05,.36,-1)),LL=((.14,.10,-1),(.06,.40,-1)))
    HR=rz(.10)@rx(.16)@ry(-.10); hc=J['head']+A([0,-.045,.085]); q=lambda p:(p-hc)@HR
    P=[Part('skull',lambda p: skull(q(p),jaw=.10)+.0006,hc-.17,hc+.16,.0022,bone,2600,bh,.0011,.006)]
    lo,hi=J['neck']+A([-.21,-.22,-.45]),J['neck']+A([.21,.2,.05])
    P.append(Part('ribs',lambda p: ribs(p,J),lo,hi,.0032,bone,3200,bh)); P.append(Part('spine',lambda p: spine(p,J),J['pel']-.13,J['head']+A([.1,.12,.06]),.0035,bone,900,bh)); P.append(Part('pelvis',lambda p: pelvis(p,J),J['pel']-.18,J['pel']+.18,.0032,bone,800,bh))
    for s,k in ((-1,'R'),(1,'L')):
        sh,el,wr,hd=J['sh'+k],J['el'+k],J['wr'+k],J['hd'+k]
        cl=lambda p,sh=sh,s=s: np.minimum(chain(p,[J['neck']+A([s*.012,-.085,-.055]),J['neck']+A([s*.08,-.095,-.030]),sh+A([-s*.01,-.01,.03])],[.0085,.007,.009],.01),chain(p,[sh+A([0,.0,.02]),sh+A([-s*.05,.075,.01]),sh+A([-s*.08,.10,-.12])],[.012,.012,.005],.015))
        P.append(Part('clav'+k,cl,np.minimum(sh,J['neck'])-.18,np.maximum(sh,J['neck'])+.16,.0032,bone,420,bh))
        x=nz(np.cross(wr-el,[0,0,1.])); f=lambda p,sh=sh,el=el,wr=wr,x=x: np.minimum(lbone(p,sh,el,.0135,1.9,1.7),np.minimum(lbone(p,el+x*.012,wr+x*.013,.0085,1.7,1.7),lbone(p,el-x*.012,wr-x*.012,.0095,1.6,1.8)))
        P.append(Part('arm'+k,f,np.minimum(np.minimum(sh,el),wr)-.05,np.maximum(np.maximum(sh,el),wr)+.05,.0032,bone,700,bh))
        h,kn,an=J['hip'+k],J['kn'+k],J['an'+k]; f=lambda p,h=h,kn=kn,an=an: np.minimum(np.minimum(lbone(p,h,kn,.0165,1.8,1.9),ell(p,kn+A([0,-.03,.0]),(.018,.012,.020))),np.minimum(lbone(p,kn-A([0,0,.02]),an,.0145,1.8,1.4),cone(p,kn+A([s*.028,.012,-.04]),an+A([s*.02,.01,0]),.0065,.0075)))
        P.append(Part('leg'+k,f,np.minimum(np.minimum(h,kn),an)-.06,np.maximum(np.maximum(h,kn),an)+.06,.004,bone,900,bh)); P.append(Part('foot'+k,lambda p,an=an,s=s: foot(p,an,-s*.25),A([an[0]-.12,an[1]-.22,-.01]),an+A([.12,.12,.05]),.0035,bone,650,bh))
    P.append(Part('handL',lambda p: bhand(p,J['wrL'],J['hdL'],(.15,-.3,1),1,curl=(.32,.55,.45)),J['wrL']-.19,J['wrL']+.19,.0024,bone,1600,bh))
    gc=J['wrR']+J['hdR']*.075; ax=nz(A([-.52,-.30,.80])); P.append(Part('handR',lambda p: grip(p,gc,ax,J['hdR'],.0085,1.05,1,.013),gc-.11,gc+.11,.0024,bone,1300,bh)); P+=sword(gc,ax,(0,-1,.0),L=.78,seed=3,rust=.95)
    # rotted mail over one shoulder and a rag at the hips
    ax_=J['ax']; R=aim(J['pel'],J['neck'])
    def cloak(p):
        q=(p-J['neck'])@R; a=np.arctan2(q[:,0],q[:,1]); r=ln(q[:,:2]*A([1,1.15])); z=q[:,2]; t=np.clip(-z,0,2); rr=.085+.120*sst(0,.14,t)+.05*t+(.022*np.sin(a*7+t*2)+.012*np.sin(a*15-t*5))*sst(.05,.5,t); d=np.abs(r-rr)-.004; hem=.62+.42*fbm(np.stack([a*1.7,a*0,a*0],1),2,3,14)-.10*np.abs(np.sin(a*6)); d=np.maximum(d,z-.012); d=np.maximum(d,-(z+hem)); op=np.abs(a)-(1.95-.55*sst(.12,.45,t)+.25*(fbm(p,7,3,3)-.5)); hol=.030-.11*np.abs(fbm(p,5,3,41)-.36)*1-.0; return np.maximum(np.maximum(d,op*.16),np.where(t>.2,hol*.5-.004,-1))*.7
    P.append(Part('cloak',cloak,J['neck']-A([.36,.34,1.15]),J['neck']+A([.36,.46,.04]),.007,cloth('4a3b33','241d1a',dirt=.8,seed=4),2600,folds(6,.007,10)))
    def rag(p):
        q=p-J['pel']; a=np.arctan2(q[:,0],-q[:,1]); r=ln(q[:,:2]*A([1,1.25])); rr=.114+.10*np.clip(-q[:,2]-.0,0,1)*.6+.012*np.sin(a*9+q[:,2]*7)*np.clip(-q[:,2]*5,.2,1); d=np.abs(r-rr)-.0035; L=.20+.24*fbm(np.stack([a*1.6,a*0,a*0],1),2,3,4)+.05*np.abs(np.sin(a*8)); return np.maximum(np.maximum(d,q[:,2]-.055),-(q[:,2]+L))*.75
    P.append(Part('rag',rag,J['pel']-A([.3,.3,.5]),J['pel']+A([.3,.3,.09]),.005,cloth('4b3a2a','2b221b',dirt=.7),1300,folds(2)))
    P.append(Part('belt',lambda p: (lambda q: np.maximum(np.abs(np.abs(ln(q[:,:2]*A([1,1.25]))-.120)-.0)-.006,np.abs(q[:,2]-.04-.1*q[:,0])-.020))(p-J['pel']),J['pel']-.2,J['pel']+.2,.0035,leather('3b2517'),420,lh))
    return P
def human_face(q,age=1.):
    """face in head space, centre of the skull, faces -Y"""
    s=np.stack([np.abs(q[:,0]),q[:,1],q[:,2]],1); d=ell(q,(0,.016,.030),(.077,.097,.086)); d=su(d,ell(q,(0,-.030,-.050),(.057,.060,.070)),.035); d=su(d,ell(q,(0,-.066,-.098),(.026,.024,.022)),.022)          # skull, jaw, chin
    d=su(d,chain(s,[(0,-.084,.014),(.026,-.086,.020),(.050,-.068,.014)],[.012,.0125,.010],.012),.012)          # brow
    d=su(d,ell(s,(.042,-.062,-.032),(.024,.022,.020)),.018)          # cheek
    d=ss(d,ell(s,(.031,-.094,-.004),(.019,.0185,.0125)),.012)
    d=su(d,ell(s,(.031,-.0725,-.003),(.0155,.0155,.0145)),.003)          # lids over the ball
    d=ss(d,ell(s,(.0315,-.092,-.0045),(.0125,.012,.0040),ry(.10)),.0012)          # eye opening
    d=su(d,chain(q,[(0,-.088,.006),(0,-.103,-.016),(0,-.114,-.034)],[.0085,.0095,.0118],.01),.009); d=su(d,ell(s,(.0125,-.099,-.036),(.0085,.0105,.0080)),.006); d=ss(d,ell(s,(.0065,-.106,-.044),(.0040,.0060,.004)),.002)
    d=ss(d,chain(s,[(.016,-.096,-.030),(.027,-.088,-.046),(.031,-.078,-.062)],[.0030,.0026,.0018],.005)-0,.010)          # nasolabial
    d=su(d,chain(s,[(0,-.094,-.0615),(.012,-.091,-.0610),(.023,-.082,-.0645)],[.0062,.0055,.0025],.004),.005); d=su(d,chain(s,[(0,-.092,-.0735),(.012,-.088,-.0725),(.021,-.080,-.067)],[.0070,.0060,.0025],.004),.005)
    d=ss(d,chain(s,[(0,-.101,-.0672),(.012,-.097,-.0666),(.0245,-.086,-.0665)],[.0016,.0016,.0012],.003),.0016)
    d=ss(d,ell(s,(.066,-.048,-.060),(.018,.026,.026)),.02)
    return d
def beard(q):
    s=np.abs(q[:,0]); z=q[:,2]; m=sst(.006,-.004,seg2(s,z,[(0,-.050),(.018,-.054),(.030,-.075)],[.0045,.006,.007])); j=sst(-.083,-.092,z+.0*s)*1.0; j=np.maximum(j,sst(.030,.040,s)*sst(-.045,-.062,z)); j=np.maximum(j,sst(.006,.0,np.sqrt(s**2+((z+.083)*1.0)**2)-.006)); return np.clip(np.maximum(m,j),0,1)*sst(-.02,-.05,q[:,1]+.0)
def skin(q0):
    def f(c):
        q=q0(c.P); s=np.abs(q[:,0]); col=mix(hexc('c79a7a'),hexc('a87456'),fbm(c.P,26,4,3)); red=np.exp(-(((s-.042)/.026)**2+((q[:,2]+.030)/.022)**2))+np.exp(-((s/.016)**2+((q[:,2]+.032)/.016)**2)); col=mix(col,hexc('a04c38'),np.clip(red,0,1)*.42)
        lip=sst(.004,-.002,np.abs(q[:,2]+.0675)-.0095)*sst(.026,.018,s)*(q[:,1]<-.07); col=mix(col,hexc('83493c'),lip*.65); st=sst(-.048,-.075,q[:,2])*.5+sst(.05,.075,s)*sst(.0,-.05,q[:,2])*.4; col=mix(col,hexc('4a3d36'),np.clip(st*(1-lip),0,1)*(.45+.6*fbm(c.P,260,2,4))); ew=np.exp(-(((s-.031)/.019)**2+((q[:,2]+.010)/.013)**2)); col=mix(col,hexc('4a2a22'),ew*.55); col=mix(col,hexc('3a2a20'),sst(.55,.8,fbm(c.P,14,4,12))*.5)
        bd=beard(q)*sst(.30,.55,fbm(q*A([1,1,.22]),420,2,4)*.6+beard(q)*.5); col=mix(col,mix(hexc('2c211b'),hexc('75685c'),sst(.45,.75,fbm(q*A([1,1,.2]),300,2,8))),bd*.92)
        br=seg2(s,q[:,2],[(.012,.0135),(.028,.0195),(.048,.0135)],[.0028,.0034,.0012]); col=mix(col,hexc('2c211b'),sst(.0022,-.001,br+.0016*fbm(q*A([1,1,.6]),500,2,3))*(q[:,1]<-.05)*.9)
        sc=seg2(q[:,0],q[:,2],[(.052,.012),(.045,-.012),(.049,-.040)])*(1.); col=mix(col,hexc('c48c78'),sst(.0028,.0008,sc)*(q[:,1]<0)*.8)
        return dict(c=col*(.55+.45*c.ao)[:,None],r=.55)
    return f
def eyeb(q0,iris='6d7f86'):
    def f(c):
        q=q0(c.P); s=np.abs(q[:,0])-.0312; r=np.sqrt(s**2+(q[:,2]+.0042)**2); col=mix(hexc('b5a798'),hexc('8a6a5c'),sst(.007,.012,np.abs(s))); col=mix(col,hexc(iris),sst(.0062,.0052,r)); col=mix(col,hexc('1a1c1e'),sst(.0005,.0,np.abs(r-.0058)-.0004)); col=mix(col,hexc('050505'),sst(.0028,.0022,r)); col=col*sst(.0045,-.004,q[:,2]+.0010)[:,None]*.75+col*.25; g=sst(.0014,.0008,np.sqrt((s-.002*np.sign(q[:,0]))**2+(q[:,2]+.002)**2)); return dict(c=mix(col,[1,1,1],g),r=.12,e=g*.5)
    return f
def hero():
    J=rig(leg=(.445,.425),sh=.215,shz=.0,arm=(.30,.265),lean=(0,.03),neck=.115,tor=.52,RA=((-.42,-.18,-1),(.30,-.80,-.22)),LA=((.42,.02,-1),(.05,-.52,-.80)),RL=((-.17,-.10,-1),(-.10,.06,-1)),LL=((.17,-.02,-1),(.12,.10,-1)))
    HR=rz(-.12)@rx(.06); hc=J['head']+A([0,-.03,.098]); q=lambda p:(p-hc)@HR; P=[]
    P.append(Part('face',lambda p: human_face(q(p))-.0045*beard(q(p)),hc-A([.09,.14,.14]),hc+A([.09,.0,.06]),.0016,skin(q),3400,lambda p:.0006*fbm(p,190,3,2)+.0007*fbm(p,70,2,5)+.0030*beard(q(p))*fbm(q(p)*A([1,1,.2]),380,2,4),.0009,.005,dens=2.2))
    P.append(Part('eyes',lambda p: (lambda k: np.minimum(ln(k-A([.0312,-.0735,-.0042])),ln(k+A([.0312,.0735,.0042])))-.0136)(q(p)),hc-A([.06,.10,.03]),hc+A([.06,-.04,.03]),.0016,eyeb(q),260,None,.001,dens=2.))
    def coif(p):
        k=q(p); b=su(ell(k,(0,.02,.02),(.095,.112,.10)),ell(k,(0,-.012,-.065),(.080,.090,.085)),.04); b=su(b,cone(p,J['head'],J['neck']+A([0,.0,-.01]),.092,.110),.05); s=ell(p,J['neck']+A([0,.005,-.045]),(.262,.155,.088)); b=su(b,s,.05); b=b+.004*fbm(p*A([1,1,.4]),16,2,3); o=ell(k,(0,-.105,-.022),(.066,.066,.078)); return ss(b,o,.006)
    P.append(Part('coif',coif,J['neck']-A([.27,.18,.16]),hc+A([.27,.17,.12]),.0042,mailc,2600,mailh(),.0008))
    def hat(p):
        k=q(p)@rx(-.13); r=ln(k[:,:2]*A([1.08,1])); z=k[:,2]-.050; dome=ell(k,(0,.012,.040),(.112,.126,.108)); d=np.abs(dome)-.003; d=np.maximum(d,-z); br=np.maximum(np.abs(z+.020+(r-.12)*.36)-.0030,np.maximum(r-.178,.112-r)); d=su(d,br,.008); d=su(d,np.maximum(np.abs(np.abs(k[:,0])-.0)-.006,np.abs(dome)-.007)+0*z+np.where(z<0,.05,0),.004); rv=np.min([ln(k-A([np.sin(a)*.116/1.08,  .012-np.cos(a)*.124,.062]))-.0058 for a in np.linspace(0,2*np.pi,17)[:-1]],0); return np.minimum(d,rv)
    P.append(Part('hat',hat,hc-A([.23,.23,.10]),hc+A([.23,.24,.17]),.0032,iron('6f7276',.42,5),2300,lambda p: ih(p)+.0030*fbm(p,13,2,17)))
    ax=J['ax']; R=aim(J['pel'],J['neck'])
    def torso(p):
        k=(p-J['pel']); b=su(ell(k,(0,.0,.355),(.190,.128,.200)),ell(k,(0,.0,.12),(.160,.115,.18)),.08); sk=ln(k[:,:2]*A([1,1.18])); hem=np.maximum(sk-(.165+.22*np.clip(-k[:,2]+.02,0,1)+.010*np.sin(np.arctan2(k[:,0],-k[:,1])*11)*np.clip(-k[:,2]*4,0,1)),np.maximum(k[:,2]-.08,-k[:,2]-.36)); return su(b,hem*.8,.04)
    quil=lambda p: (lambda a,r: -.004*sst(.17,.0,np.abs(((a*7)%1)-.5)*1.0)*0-.0045*(np.abs(np.sin(a*13))<.16))(np.arctan2(p[:,0],-p[:,1]),0)
    P.append(Part('gambeson',torso,J['pel']-A([.32,.3,.38]),J['pel']+A([.32,.3,.60]),.0052,cloth('6a5b45','4b4032',dirt=.6,seed=3),2200,lambda p: folds(5,.004)(p)+quil(p)))
    def tab(p):
        k=p-J['pel']; b=torso(p)-.012; d=np.abs(b)-.003; w=.115+.03*np.clip(-k[:,2],0,1); e=np.abs(k[:,0])-w; hem=-(k[:,2]+.38-.10*fbm(np.stack([k[:,0]*3,k[:,1]*0,k[:,1]*0],1),6,3,5)); return np.maximum(np.maximum(np.maximum(d,e),hem),k[:,2]-.46)*.85
    def halves(c,col): x=c.P[:,0]; b=mix(hexc('b0a184'),hexc('7d6f56'),fbm(c.P,8,4,2)); m=sst(-.002,.002,x); col=mix(col,b*(.8+.2*np.sin(c.P[:,2]*900))[:,None],m); z=c.P[:,2]-J['pel'][2]-.30; r=np.sqrt(x**2+z**2); sun=np.minimum(np.abs(r-.070)-.009,np.maximum(np.abs(x)-.008,np.abs(z)-.070)); sun=np.minimum(sun,np.maximum(np.abs(z)-.008,np.abs(x)-.070)); k=sst(.0015,-.0015,sun)*(c.P[:,1]<J['pel'][1])*(fbm(c.P,60,3,7)>.30); return mix(col,mix(hexc('b0a184')*.9,hexc('6a1f18'),m),k); 
    P.append(Part('tabard',tab,J['pel']-A([.2,.3,.42]),J['pel']+A([.2,.3,.50]),.005,cloth('6a1f18','42140f',dirt=.55,seed=6,stripe=halves),1800,folds(9,.006,12)))
    P.append(Part('belt',lambda p: (lambda b,k: np.maximum(np.abs(b-.020)-.006,np.abs(k[:,2]-.055)-.022))(torso(p),p-J['pel']),J['pel']-A([.25,.22,.0]),J['pel']+A([.25,.22,.12]),.004,leather('4a2d18',3),600,lh)); bk=J['pel']+A([.0,-.162,.055]); P.append(Part('buckle',lambda p: np.maximum(np.abs(box(p,bk,(.026,.007,.028),.006))-.0045,np.abs(p[:,1]-bk[1])-.008),bk-.05,bk+.05,.002,iron('8c7a4c',.3,8),240,ih))
    pu=J['pel']+A([.150,-.095,-.035]); P.append(Part('pouch',lambda p: su(box(p,pu,(.045,.030,.050),.02),box(p,pu+A([0,-.008,.028]),(.047,.030,.024),.012),.004),pu-.09,pu+.09,.0035,leather('5b3a20',5),420,lh))
    for s,k in ((-1,'R'),(1,'L')):
        sh,el,wr=J['sh'+k],J['el'+k],J['wr'+k]; f=lambda p,sh=sh,el=el,wr=wr: su(cone(p,sh+A([0,0,.012]),el,.080,.053),cone(p,el,wr,.052,.036),.02); lo=np.minimum(np.minimum(sh,el),wr)-.08; hi=np.maximum(np.maximum(sh,el),wr)+.08
        P.append(Part('sleeve'+k,f,lo,hi,.0045,cloth('6a5b45','4b4032',dirt=.6,seed=3),900,lambda p,sh=sh,el=el: folds(8,.004)(p)-.004*(np.abs(np.sin(np.arctan2(p[:,1]-sh[1],p[:,0]-sh[0])*4.5))<.12)))
        a,b=el+(wr-el)*.18,wr+(wr-el)*.05; br=lambda p,a=a,b=b: np.maximum(cone(p,a,b,.058,.044),-cone(p,a-.0,b,.052,.038)*1.0)*1.0; P.append(Part('bracer'+k,br,np.minimum(a,b)-.08,np.maximum(a,b)+.08,.0036,iron('6a6a6c',.5,11),620,lambda p: ih(p)+.002*fbm(p,16,2,3)))
        h,kn,an=J['hip'+k],J['kn'+k],J['an'+k]; f=lambda p,h=h,kn=kn,an=an: su(cone(p,h,kn,.082,.060),chain(p,[kn,kn+(an-kn)*.35+A([0,.012,0]),an],[.058,.060,.044],.02),.02); P.append(Part('leg'+k,f,np.minimum(np.minimum(h,kn),an)-.1,np.maximum(np.maximum(h,kn),an)+.1,.0055,cloth('3a342c','28231e',dirt=.6,seed=9),800,folds(14,.005)))
        an0=A([an[0],an[1],0]); Rf=rz(-s*.28)
        def boot(p,an0=an0,Rf=Rf,an=an,kn=kn): g=(p-an0)@Rf.T.T; d=su(ell(g,(0,-.06,.030),(.046,.125,.052)),cone(p,an,an+(kn-an)*.62,.054,.068),.04); d=np.maximum(d,-g[:,2]+.004); cu=an+(kn-an)*.62; return np.maximum(d,(p-cu)@nz(kn-an))
        P.append(Part('boot'+k,boot,A([an[0]-.16,an[1]-.24,-.01]),np.maximum(an,kn)+A([.12,.14,-.05]),.0045,leather('3d2716',7),950,lambda p: lh(p)+.004*fbm(p*A([.5,.5,2]),18,2,4)))
        kp=kn+A([0,-.045,0]); P.append(Part('knee'+k,lambda p,kp=kp: np.abs(su(ell(p,kp,(.064,.045,.070)),ell(p,kp+A([0,-.012,.0]),(.016,.045,.072)),.01))-.003+np.where(p[:,1]>kp[1]+.02,(p[:,1]-kp[1]-.02),0),kp-.1,kp+.1,.004,iron('6a6a6c',.5,13),420,ih))
    gc=J['wrR']+J['hdR']*.085; gx=nz(A([-.10,-.42,.90])); P.append(Part('gloveR',lambda p: su(grip(p,gc,gx,J['hdR'],.0145,1.12,1,.015),cone(p,J['wrR'],J['wrR']+J['hdR']*.03,.032,.030),.015),gc-.13,gc+.13,.003,leather('4b301c',9),1500,lh)); P+=sword(gc,gx,(0,-1,0),L=.88,w=.028,seed=7,rust=.25,nick=.0015)
    # heater shield on the left arm
    sc=J['elL']+(J['wrL']-J['elL'])*.6+A([.055,-.075,.02]); SR=rz(.55)@rx(.10)
    def sh2(p): k=(p-sc)@SR; x,z=k[:,0],k[:,2]; pts=[(-.21,.27),(.21,.27),(.205,.02),(.15,-.16),(0,-.34),(-.15,-.16),(-.205,.02)]; return poly2(x,z,pts),k[:,1]+x**2*1.6*-1+.05,k
    def shf(p): d2,y,k=sh2(p); return extr(d2,y,.010,.004)*.85
    def shc(c):
        d2,y,k=sh2(c.P); x,z=k[:,0],k[:,2]; g=wood('6b4a2c',2,4)(c)['c']; m=sst(-.002,.002,x*(1 if True else 1)); col=mix(hexc('6a1f18'),hexc('a59672'),m); r=np.sqrt(x**2+(z-.03)**2); e=np.minimum(np.abs(r-.095)-.011,np.minimum(np.maximum(np.abs(x)-.010,np.abs(z-.03)-.095),np.maximum(np.abs(z-.03)-.010,np.abs(x)-.095))); col=mix(col,mix(hexc('a59672'),hexc('5a1a14'),m),sst(.002,-.002,e)); w=sst(.50,.58,fbm(c.P,16,5,3)+.3*np.clip(c.cv,0,1)); scr=np.min([np.abs((x-a)*np.cos(t)+(z-b)*np.sin(t))+np.where(np.abs(-(x-a)*np.sin(t)+(z-b)*np.cos(t))>l,.1,0) for a,b,t,l in ((-.05,.12,.5,.11),(.07,-.05,-.7,.09),(.03,.16,1.2,.07),(-.09,-.06,.2,.06))],0); w=np.maximum(w,sst(.004,.0015,scr)); col=mix(col,g,w); col=mix(col,hexc('1c130c'),sst(.6,.8,fbm(c.P,7,4,9))*.6); rim=sst(-.018,-.016,d2); I=iron('66645f',.6,21)(c); return dict(c=mix(col*(.5+.5*c.ao)[:,None],I['c'],rim),r=np.where(rim>.5,I['r'],.7),m=I['m']*rim)
    P.append(Part('shield',shf,sc-.42,sc+.42,.0045,shc,900,lambda p: .0015*fbm(p,40,3,3)+.004*sst(-.019,-.015,sh2(p)[0])))
    return P
def wall(W=3.0,H=2.9):
    hgt=lambda u,v: (lambda s: .026*sst(.002,.034,s[0]+.030*(fbm(np.stack([u,v,u*0],1),14,4,2)-.55))+.022*s[1]+.020*fbm(np.stack([u,v,s[1]*9],1),9,5,4)+.05*(s[1]-.5)*s[2])(stones(u,v,5,.215,.20,.46,jit=.3))
    f=lambda p:(-(p[:,1]+hgt(p[:,0],p[:,2])))*-.7*-1 if False else np.maximum(-(p[:,1]+hgt(p[:,0],p[:,2]))*.7*1,p[:,1]-.08) if False else np.maximum((-hgt(p[:,0],p[:,2])-p[:,1])*.7,p[:,1]-.06)
    def col(c):
        s=stones(c.P[:,0],c.P[:,2],5,.215,.20,.46,jit=.3); b=mix(hexc('4a453d'),hexc('38383a'),s[1]); b=b*(.75+.5*fbm(c.P,20,5,3))[:,None]; b=mix(b,hexc('6a5a44'),sst(.5,.7,fbm(c.P,4,4,7))*.4); m=sst(.55,.75,fbm(c.P,5,4,13)+.25*sst(.9,.0,c.P[:,2])); b=mix(b,hexc('39401f'),m*.6*(1-sst(1.0,1.6,c.P[:,2]))); st=sst(.6,.8,fbm(c.P*A([1,1,.12]),9,4,19)); b=mix(b,hexc('1e1a17'),st*.55); jo=sst(.02,.0,s[0]); b=mix(b,hexc('2a241d'),jo*.8); return dict(c=b*(.35+.65*c.ao)[:,None]*(1+.3*np.clip(c.cv,-1,1))[:,None],r=.93-.35*st*(1-jo))
    return [Part('wall',f,(-W/2,-.13,0),(W/2,.09,H),.009,col,9000,lambda p: .004*fbm(p,60,4,3)+.0025*fbm(p,200,2,5),.0018,.012)]
def floor(W=3.2):
    hgt=lambda u,v:(lambda s:.030*sst(0,.030,s[0]+.012*(fbm(np.stack([u,v,u*0],1),18,3,2)-.5))+.014*s[1]+.012*fbm(np.stack([u,v,s[1]*9],1),7,5,4)-.030)(stones(u,v,11,.52,.42,.78,jit=.18))
    f=lambda p: np.maximum((p[:,2]-hgt(p[:,0],p[:,1]))*.7,-p[:,2]-.09)
    def col(c):
        s=stones(c.P[:,0],c.P[:,1],11,.52,.42,.78,jit=.18); b=mix(hexc('57504a'),hexc('45413c'),s[1])*(.75+.5*fbm(c.P,16,5,3))[:,None]; b=mix(b,hexc('3a2c1d'),sst(.48,.72,fbm(c.P,3.5,4,7))*.6); jo=sst(.022,.0,s[0]); b=mix(b,hexc('1c160f'),jo*.85); w=sst(.56,.64,fbm(c.P,2.2,4,31)); return dict(c=b*(1-.45*w)[:,None]*(.4+.6*c.ao)[:,None],r=.9-.72*w)
    return [Part('floor',f,(-W/2,-W/2,-.10),(W/2,W/2,.05),.010,col,8000,lambda p:.003*fbm(p,60,4,3)*(1-.8*sst(.56,.64,fbm(p,2.2,4,31))),.002,.012)]
def torch():
    I=iron('4a4744',.6,3); b=(0,-.20,.0); P=[Part('stick',lambda p: chain(p,[(0,-.085,-.34),(0,-.20,.06)],[.017,.025],.01),(-.06,-.3,-.4),(.06,-.03,.12),.003,wood('4a3320',2,2),300,woodh(2)),
     Part('bracket',lambda p: np.min([box(p,(0,-.006,-.16),(.040,.010,.13),.006),chain(p,[(0,-.01,-.09),(0,-.09,-.13),(0,-.155,-.10)],[.011,.011,.011],.01),tor(p@rx(-.33),(0,-.128,-.143),.030,.009),tor(p@rx(-.33),(0,-.150,-.015),.036,.009)],0),(-.1,-.25,-.32),(.1,.03,.1),.003,I,900,ih),
     Part('head',lambda p: ell(p,(0,-.215,.085),(.044,.044,.075))-.006*np.sin((p[:,2]+p[:,0]*.5)*150)*.5,(-.08,-.30,-.02),(.08,-.13,.18),.003,lambda c: dict(c=mix(hexc('1a120c'),hexc('ff7a20'),sst(.06,.14,c.P[:,2])*sst(.40,.62,fbm(c.P,45,3,3))),r=.95,e=sst(.06,.14,c.P[:,2])*sst(.40,.62,fbm(c.P,45,3,3))),500,lambda p:.004*fbm(p,60,3,2))]
    for a in range(4): t=a*np.pi/2+.4; P.append(Part('cage%d'%a,lambda p,t=t: chain(p,[(.030*np.cos(t),-.205+.030*np.sin(t),.0),(.060*np.cos(t),-.215+.060*np.sin(t),.07),(.052*np.cos(t),-.225+.052*np.sin(t),.145)],[.006,.006,.004],.005),(-.1,-.32,-.03),(.1,-.12,.18),.003,I,110,None))
    return P
def barrel():
    H=.78; R=lambda z: .235+.055*np.sin(np.clip(z/H,0,1)*np.pi); 
    def f(p):
        a=np.arctan2(p[:,1],p[:,0]); r=ln(p[:,:2]); n=16; s=np.abs(((a/(2*np.pi)*n)%1)-.5)*2; d=np.maximum((r-R(p[:,2])+.007*sst(.86,1.,s))*.9,np.maximum(-p[:,2],p[:,2]-H)); return np.maximum(d,-np.maximum(r-R(H)+.03,H-.05-p[:,2]))
    P=[Part('staves',f,(-.33,-.33,-.01),(.33,.33,H+.02),.005,wood('6a4a2c',2,8),1500,woodh(2,.005,8))]
    for z in (.07,.24,.55,.71): P.append(Part('hoop%.2f'%z,lambda p,z=z: np.maximum(np.abs(ln(p[:,:2])-R(p[:,2])-.003)-.0045,np.abs(p[:,2]-z)-.020),(-.33,-.33,z-.04),(.33,.33,z+.04),.006,iron('4a4744',.75,int(z*50)),420,ih))
    return P
def hand():
    # camera space piece, grip at origin, blade up (+Z), forearm toward the viewer (-Y,-Z)
    gx=A([0,.0,1.]); pl=A([.35,.85,.0]); G=leather('54361f',2); P=sword((0,0,0),gx,(-.30,-1,0),L=.80,w=.029,seed=11,rust=.3,nick=.002,hl=.085)
    P.append(Part('glove',lambda p: su(grip(p,A([0,0,0]),gx,(.5,.9,0),.0145,1.15,-1,.015),chain(p,[(.030,-.010,-.02),(.055,-.075,-.075)],[.034,.036],.02),.02),A([-.10,-.14,-.12]),A([.12,.10,.10]),.0024,G,2200,lambda p: lh(p)+.0015*fbm(p,25,2,3)))
    a,b=A([.052,-.070,-.070]),A([.150,-.330,-.270]); P.append(Part('vamb',lambda p: su(np.abs(cone(p,a,b,.046,.062))-.0035,np.abs(cone(p,a,a+(b-a)*.10,.050,.050))-.003,.004)+np.where((p-a)@nz(b-a)<0,.03,0),np.minimum(a,b)-.09,np.maximum(a,b)+.09,.0032,iron('74757a',.35,4),1300,lambda p: ih(p)+.002*fbm(p,16,2,3)))
    return P
if __name__=='__main__':
    w=sys.argv[1]; r=int(sys.argv[2]) if len(sys.argv)>2 else 1024; kw=dict(skeleton=dict(floor=0.),hero=dict(floor=0.),wall=dict(ao=.12),floor=dict(ao=.12),barrel=dict(floor=0.)).get(w,{})
    bake('s1_'+w,globals()[w](),r,**kw)
