"""The buttons, papers and seals of the interface, made in code: no bought, downloaded or generated art (docs/TOWN_KIT.md, "The interface").
Stitched cloth, a paper letter and sealing wax with a lamp behind it (Duff's pick, Jan 1 2027: "Mix 2 and 3").
pip: bpy pillow numpy.   python3 tools/town/src/ui_pieces.py a /tmp/ui 24 && python3 tools/town/src/ui_pieces.py b /tmp/ui 24
                         python3 tools/town/src/ui_pieces.py cut /tmp/ui          writes assets/ui/rnddnd_ui_*_v1.webp
Two screen pixels of a 2340 x 1080 phone to one canvas unit. scripts/ui_piece.gd knows each piece's margins. Seams are not in the
pictures: ui_piece.gd sews them, so a wide button gets more stitches, not longer ones. Every run comes out the same."""
import sys, math, random, os
PAD=26                                  # room for the soft shade round a piece; ui_piece.gd draws that much past the edge
# name: (sheet, x, y, wide, high)
CUT={'sheet':('a',60,60,1200,700),'paper':('a',1340,60,700,380),'cloth':('a',60,840,520,180),'tag':('a',660,840,520,146),'tail':('a',1260,840,380,146),
     'ribbon':('a',2140,60,190,520),
     'pane':('b',60,60,184,184),'seal':('b',320,50,330,350),'seal_out':('b',730,50,330,350),'bar':('b',60,470,700,160),'row':('b',840,470,620,160),
     'window':('b',1140,40,272,382),'knob':('b',60,300,92,92),'thread':('b',1540,80,44,14),'thread_out':('b',1540,160,44,14)}
W,H=2400,1080
if sys.argv[1]!='cut':
    import bpy
    from mathutils import Vector
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc=bpy.context.scene; C=bpy.context.collection
    def lin(h):
        v=[int(h[i:i+2],16)/255 for i in (0,2,4)]
        return tuple(c/12.92 if c<=.04045 else ((c+.055)/1.055)**2.4 for c in v)+(1,)
    def bw(v): return (v,v,v,1)
    SEED=[0.0]
    class N:
        def __init__(s,name):
            s.m=bpy.data.materials.new(name); s.m.use_nodes=True; s.t=s.m.node_tree; s.t.nodes.clear()
            s.out=s.n('ShaderNodeOutputMaterial'); s.p=s.n('ShaderNodeBsdfPrincipled'); s.l(s.p.outputs[0],s.out.inputs[0]); s.p.inputs['Specular IOR Level'].default_value=.25
        def n(s,k,**kw):
            o=s.t.nodes.new(k)
            for a,b in kw.items():
                if a.startswith('i_'): o.inputs[a[2:].replace('_',' ')].default_value=b
                else: setattr(o,a,b)
            return o
        def l(s,a,b): s.t.links.new(a,b)
        def ramp(s,fac,stops):
            r=s.n('ShaderNodeValToRGB'); e=r.color_ramp.elements
            while len(e)<len(stops): e.new(.5)
            for x,(p,c) in zip(e,stops): x.position=p; x.color=c if not isinstance(c,str) else lin(c)
            s.l(fac,r.inputs[0]); return r.outputs[0]
        def mix(s,f,a,b):
            m=s.n('ShaderNodeMix',data_type='RGBA')
            for i,v in ((0,f),(6,a),(7,b)):
                if hasattr(v,'links'): s.l(v,m.inputs[i])
                else: m.inputs[i].default_value=v
            return m.outputs[2]
        def math(s,op,a,b,c=None):
            m=s.n('ShaderNodeMath',operation=op)
            for i,v in enumerate((a,b,c)):
                if v is None: continue
                if hasattr(v,'links'): s.l(v,m.inputs[i])
                else: m.inputs[i].default_value=v
            return m.outputs[0]
        def pos(s,scale=(1,1,1)):
            g=s.n('ShaderNodeNewGeometry'); mp=s.n('ShaderNodeMapping'); mp.inputs['Scale'].default_value=scale; s.l(g.outputs['Position'],mp.inputs[0]); return mp.outputs[0]
        def noise(s,scale,detail=4.,rough=.55):
            n=s.n('ShaderNodeTexNoise',i_Scale=float(scale),i_Detail=detail,i_Roughness=rough); s.l(s.pos(),n.inputs['Vector']); return n.outputs[0]
        def bump(s,h,strength=.4,dist=.03):
            b=s.n('ShaderNodeBump',i_Strength=strength,i_Distance=dist); s.l(h,b.inputs['Height']); s.l(b.outputs[0],s.p.inputs['Normal'])
        def ridge(s): return s.n('ShaderNodeNewGeometry').outputs['Pointiness']
    def plain(name,stops,scale=3,rough=.75,bump=.3,spec=.25,edge=None):
        t=N(name); n=t.noise(scale,5.,.6); col=t.ramp(n,stops)
        if edge: col=t.mix(t.ramp(t.ridge(),[(.505,bw(0)),(.57,bw(.7))]),col,lin(edge))
        t.l(col,t.p.inputs['Base Color']); t.p.inputs['Roughness'].default_value=rough; t.p.inputs['Specular IOR Level'].default_value=spec; t.bump(n,bump,.03); return t.m
    def cloth(name,a,b,c):
        t=N(name); n=t.noise(1.1,4.,.6); w=[]
        for d in 'XY':
            v=t.n('ShaderNodeTexWave',i_Scale=9.,i_Distortion=.6,bands_direction=d); t.l(t.pos(),v.inputs['Vector']); w.append(v.outputs['Fac'])
        k=t.math('MULTIPLY',*w); col=t.mix(t.ramp(k,[(0,bw(.35)),(.6,bw(0))]),t.ramp(n,[(.18,a),(.5,b),(.8,c)]),lin(a))
        t.l(col,t.p.inputs['Base Color']); t.p.inputs['Roughness'].default_value=.95; t.p.inputs['Sheen Weight'].default_value=.35; t.bump(k,.25,.02); return t.m
    def lit(name,stops,box,power,base,rough=.4,spec=.4,nz=.3,bump=.18,at=(.5,.5),far=1.0):
        """something with the lamp behind it: light soaks through where it is thin. Hot in the middle of `box`, cool at its rim."""
        x,y,w,h=box; t=N(name); g=t.n('ShaderNodeNewGeometry'); sub=t.n('ShaderNodeVectorMath',operation='SUBTRACT'); t.l(g.outputs['Position'],sub.inputs[0]); sub.inputs[1].default_value=((x+w*at[0])/100,-(y+h*at[1])/100,0)
        mp=t.n('ShaderNodeMapping'); mp.inputs['Scale'].default_value=(200/w/far,200/h/far,0); t.l(sub.outputs[0],mp.inputs[0])
        ln=t.n('ShaderNodeVectorMath',operation='LENGTH'); t.l(mp.outputs[0],ln.inputs[0]); n=t.noise(1.1,4.,.55)
        d=t.math('ADD',ln.outputs['Value'],t.math('MULTIPLY_ADD',n,nz,-nz/2))
        t.l(t.ramp(d,stops),t.p.inputs['Emission Color']); t.p.inputs['Emission Strength'].default_value=power
        t.l(t.ramp(n,base),t.p.inputs['Base Color']); t.p.inputs['Roughness'].default_value=rough; t.p.inputs['Specular IOR Level'].default_value=spec; t.bump(n,bump,.03); return t.m
    def smooth(p,n=3):
        for _ in range(n):
            q=[]
            for i in range(len(p)):
                a,b=p[i],p[(i+1)%len(p)]; q+=[(a[0]*.75+b[0]*.25,a[1]*.75+b[1]*.25),(a[0]*.25+b[0]*.75,a[1]*.25+b[1]*.75)]
            p=q
        return p
    def dense(p,step):
        q=[]
        for i in range(len(p)):
            a,b=p[i],p[(i+1)%len(p)]; k=max(1,int(math.dist(a,b)/step)); q+=[(a[0]+(b[0]-a[0])*j/k,a[1]+(b[1]-a[1])*j/k) for j in range(k)]
        return q
    def rrect(x0,y0,x1,y1,r,seg=8):
        return [(cx+r*math.cos(math.radians(a0+90*i/seg)),cy+r*math.sin(math.radians(a0+90*i/seg))) for cx,cy,a0 in ((x1-r,y1-r,0),(x0+r,y1-r,90),(x0+r,y0+r,180),(x1-r,y0+r,270)) for i in range(seg+1)]
    def ring(cx,cy,r,seg=72,lobes=()):
        return [(cx+rr*math.cos(a),cy+rr*math.sin(a)) for a in (2*math.pi*i/seg for i in range(seg)) for rr in (r+sum(m*math.sin(k*a+ph) for k,m,ph in lobes),)]
    def slab(pts,depth,bevel,mat,z=0,holes=(),voxel=.02,lump=0,lumpscale=.9,smoothn=3):
        """a solid cut from an outline"""
        xs=[p[0] for p in pts]; ys=[p[1] for p in pts]; cx,cy=(min(xs)+max(xs))/2,(min(ys)+max(ys))/2
        cu=bpy.data.curves.new('s','CURVE'); cu.dimensions='2D'; cu.fill_mode='BOTH'; cu.extrude=max(depth/2-bevel,.001); cu.bevel_depth=bevel; cu.bevel_resolution=3; cu.offset=-bevel
        for r in (pts,*holes):
            sp=cu.splines.new('POLY'); sp.points.add(len(r)-1); sp.use_cyclic_u=True
            for p,(x,y) in zip(sp.points,r): p.co=((x-cx)/100,-(y-cy)/100,0,1)
        o=bpy.data.objects.new('s',cu); C.objects.link(o); bpy.context.view_layer.update()
        me=bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get())); bpy.data.objects.remove(o)
        o=bpy.data.objects.new('s',me); C.objects.link(o); o.location=(cx/100,-cy/100,z+depth/2)
        r=o.modifiers.new('r','REMESH'); r.mode='VOXEL'; r.voxel_size=voxel
        if lump:
            tx=bpy.data.textures.new('c','CLOUDS'); tx.noise_scale=lumpscale; tx.noise_depth=2
            d=o.modifiers.new('d','DISPLACE'); d.texture=tx; d.strength=lump; d.mid_level=.5; d.texture_coords='GLOBAL'
        sm=o.modifiers.new('s','SMOOTH'); sm.factor=.5; sm.iterations=smoothn
        bpy.context.view_layer.update(); m2=bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get())); o.modifiers.clear(); o.data=m2
        for f in m2.polygons: f.use_smooth=True
        m2.materials.clear(); m2.materials.append(mat); return o
    def tube(pts,r,mat,z=.1):
        cu=bpy.data.curves.new('t','CURVE'); cu.dimensions='3D'; cu.bevel_depth=r/100; cu.bevel_resolution=4; cu.use_fill_caps=True
        sp=cu.splines.new('NURBS'); sp.points.add(len(pts)-1); sp.order_u=min(3,len(pts)); sp.use_endpoint_u=True; sp.resolution_u=8
        for p,q in zip(sp.points,pts): p.co=(q[0]/100,-q[1]/100,z+(q[2] if len(q)>2 else 0),1)
        o=bpy.data.objects.new('t',cu); C.objects.link(o); cu.materials.append(mat)
    R=random.Random(9)
    PLUM=cloth('plum','2f1a30','57304a','6f4260'); WINE=cloth('wine','4a1424','7c2230','93303c')
    WAX=plain('wax',[(.3,'6a1222'),(.55,'96202c'),(.75,'b03238')],1.1,.38,.18,.5,'d25a50'); COLD=plain('cold',[(.3,'35101c'),(.55,'4e1724'),(.75,'60212c')],1.1,.45,.18,.4,'86444a')
    IRON=plain('iron',[(.3,'1d1724'),(.55,'39323d'),(.8,'5c5152')],5,.55,.5,.5,'8d7f76')
    WAXB=[(.3,'5c1420'),(.6,'84202a')]; PAPB=[(.2,'c0aa84'),(.5,'cfbc96'),(.8,'d8c8a4')]; THB=[(.3,'b9a684'),(.6,'e4d6b8')]
    GLOW=[(.0,'ffe2a0'),(.38,'ffbe62'),(.66,'f08236'),(.90,'a8301f'),(1.0,'5a1018')]
    def waxlit(n,b,far=1.06): return lit(n,GLOW,b,.92,WAXB,far=far)
    def thread(x,y,w,h,m): tube([(x+3,y+h/2,-.02),(x+w/2,y+h/2,.03),(x+w-3,y+h/2,-.02)],4.6,m,.06)
    def cut(pts,mat,d=.1,z=0): slab(smooth([(x+R.uniform(-1.3,1.3),y+R.uniform(-1.3,1.3)) for x,y in dense(pts,26)],1),d,.035,mat,z,voxel=.018,lump=.05,smoothn=2)
    def leaf(b,mat,amp):
        x,y,w,h=b; slab(smooth([(px+R.uniform(-amp,amp),py+R.uniform(-amp,amp)) for px,py in dense([(x+4,y+4),(x+w-4,y+4),(x+w-4,y+h-4),(x+4,y+h-4)],16)],1),.045,.01,mat,0,voxel=.017,lump=.05,lumpscale=1.3,smoothn=1)
    def seal(b,lamp,z=.08):
        x,y,w,h=b; cx,cy,r=x+w/2,y+160,154; body=waxlit('seal',(cx-165,cy-150,330,330)) if lamp else COLD; rim=WAX if lamp else COLD
        for s in (-1,1): cut([(cx+s*126,cy),(cx+s*46,cy),(cx+s*66,y+h-6),(cx+s*102,y+h-34),(cx+s*150,y+h-12)],WINE if lamp else PLUM,.1,-.05)
        lob=((3,5,.6),(5,6,1.9),(8,3.4,.2))
        slab(ring(cx,cy,r,90,lob),.3,.12,body,z,voxel=.022,lump=.04,lumpscale=.8)
        slab(ring(cx,cy,r*.94,90,[(a,m*.5,p) for a,m,p in lob]),.16,.07,rim,z+.2,holes=[ring(cx,cy,r*.83,90)])
        e=lit('edge',[(0,'d97a34'),(1,'8e2c1c')],b,.8,WAXB) if lamp else plain('dull',[(.3,'6a2630'),(.7,'7c3038')],1.1,.5)
        hx=[(cx+r*.76*math.sin(math.radians(60*i)),cy-r*.76*math.cos(math.radians(60*i))) for i in range(6)]
        for i in range(6): tube([hx[i],hx[(i+1)%6]],r*.018,e,z+.285)
        for a in (0,1,5): tube([hx[a],(cx,cy-r*.42)],r*.016,e,z+.283)
    def box(n): return CUT[n][1:]
    if sys.argv[1]=='a':
        for n,amp,p in (('sheet',4,.34),('paper',3.2,.40)):
            leaf(box(n),lit(n,[(.0,'ffb860'),(.45,'b8713a'),(1.0,'000000')],box(n),p,PAPB,.92,.1,.25,.1,(.72,1.15),1.5),amp)
        x,y,w,h=box('cloth'); cut([(x+4,y+4),(x+w-4,y+4),(x+w-4,y+h-4),(x+4,y+h-4)],PLUM)
        x,y,w,h=box('tag'); cut([(x+4,y+4),(x+w-42,y+4),(x+w-4,y+h/2),(x+w-42,y+h-4),(x+4,y+h-4)],PLUM)
        x,y,w,h=box('tail'); cut([(x+4,y+4),(x+w-4,y+4),(x+w-4,y+h-4),(x+4,y+h-4),(x+42,y+h/2)],PLUM)
        x,y,w,h=box('ribbon'); cut([(x+4,y-30),(x+w-4,y-30),(x+w-4,y+h-4),(x+w/2,y+h-52),(x+4,y+h-4)],PLUM)
    else:
        THLIT=lit('thlit',[(0,'ffc878'),(1,'ffb45c')],(0,0,9999,9999),.75,THB); THOUT=plain('thout',THB,9,.9)
        x,y,w,h=box('pane'); cx,cy,r=x+w/2,y+h/2,w/2-4
        slab(ring(cx,cy,r),.24,.10,PLUM,0,lump=.03); slab(ring(cx,cy,r*.74),.1,.03,IRON,.19,holes=[ring(cx,cy,r*.66)],voxel=.014,smoothn=2)
        slab(ring(cx,cy,r*.70),.08,.02,lit('glass',[(.1,'6b8c86'),(.5,'3a6063'),(1,'1a343b')],box('pane'),.85,[(.3,'1a1014'),(.6,'1a1014')],.22,.5,.5,.3,(.5,.6)),.17,smoothn=2)
        for i in range(24):
            a=2*math.pi*i/24; p=[(cx+r*.87*math.cos(a+k),cy+r*.87*math.sin(a+k),q) for k,q in ((-.075,-.02),(0,.025),(.075,-.02))]; tube(p,2.4,THLIT,.245)
        seal(box('seal'),True); seal(box('seal_out'),False)
        x,y,w,h=box('bar'); blob=smooth([(px+R.uniform(-5,5),py+R.uniform(-5,5)) for px,py in dense(rrect(x+6,y+6,x+w-6,y+h-6,54),60)],3)
        slab(blob,.28,.12,WAX,0,voxel=.022,lump=.05); slab(rrect(x+26,y+26,x+w-26,y+h-26,38),.14,.04,waxlit('bar',(x+10,y-20,w-20,h+40)),.25,voxel=.022,lump=.03,smoothn=2)
        slab(rrect(x+12,y+12,x+w-12,y+h-12,50),.24,.08,WAX,.2,holes=[rrect(x+34,y+34,x+w-34,y+h-34,32)])
        x,y,w,h=box('row'); cut([(x+4,y+4),(x+w-4,y+4),(x+w-4,y+h-4),(x+4,y+h-4)],lit('row',[(0,'ffd184'),(.5,'f09a48'),(1,'8a3a1e')],(x-40,y-60,w+80,h+120),.8,WAXB,.9,.1))
        x,y,w,h=box('window')
        def arch(i,rise,seg=18):
            a,b,c,d=x+i,y+(i*1.35),x+w-i,y+h-i; m=(a+c)/2
            return [(a,d)]+[(a+(m-a)*k/seg,b+rise*(1-math.sin(k/seg*math.pi/2)**.9)) for k in range(seg)]+[(m,b)]+[(m+(c-m)*k/seg,b+rise*(1-math.cos(k/seg*math.pi/2)**.9)) for k in range(1,seg+1)]+[(c,d)]
        slab(arch(0,96),.2,.06,IRON,.05,holes=[arch(16,84)],voxel=.016,lump=.02,smoothn=2)
        x,y,w,h=box('knob'); cx,cy=x+w/2,y+h/2
        slab(ring(cx,cy,42,60,((3,1.6,.6),(5,1.8,1.9))),.24,.10,WAX,0,lump=.02); slab(ring(cx,cy,31,48),.12,.05,waxlit('knob',(x+4,y+4,w-8,h-8)),.17,smoothn=2)
        thread(*box('thread'),THLIT); thread(*box('thread_out'),THOUT)
    def sun(e,c,a,d):
        l=bpy.data.lights.new('l','SUN'); l.energy=e; l.color=lin(c)[:3]; l.angle=a; o=bpy.data.objects.new('l',l); C.objects.link(o); o.rotation_euler=Vector(d).to_track_quat('Z','Y').to_euler()
    sun(3.0,'ffd2a0',.12,(-.62,.78,1.0)); sun(.9,'5f9aa0',.3,(.8,-.7,.6))         # the town's own two lights: warm from the upper left, cool from below
    sc.world=bpy.data.worlds.new('w'); sc.world.use_nodes=True; b=sc.world.node_tree.nodes['Background']; b.inputs[0].default_value=lin('4a3a52'); b.inputs[1].default_value=.45
    cam=bpy.data.cameras.new('c'); cam.type='ORTHO'; cam.ortho_scale=W/100; co=bpy.data.objects.new('c',cam); C.objects.link(co); co.location=(W/200,-H/200,20); sc.camera=co
    sc.render.engine='CYCLES'; sc.cycles.samples=int(sys.argv[3]); sc.cycles.use_denoising=True; sc.cycles.max_bounces=3; sc.cycles.seed=1
    sc.render.film_transparent=True; sc.view_settings.view_transform='Standard'; sc.render.resolution_x=W; sc.render.resolution_y=H
    sc.render.filepath='%s/%s.png'%(sys.argv[2],sys.argv[1]); sc.render.image_settings.file_format='PNG'; sc.render.image_settings.color_mode='RGBA'
    bpy.ops.render.render(write_still=True)
else:
    from PIL import Image,ImageFilter,ImageChops,ImageDraw
    out=os.path.join(os.path.dirname(os.path.abspath(__file__)),'../../../assets/ui/rnddnd_ui_%s_v1.webp'); sheets={k:Image.open('%s/%s.png'%(sys.argv[2],k)).convert('RGBA') for k in 'ab'}
    for n,(k,x,y,w,h) in CUT.items():
        p=2 if n.startswith('thread') else (4 if n=='knob' else PAD)
        a=sheets[k].crop((x-p,y-p if n!='ribbon' else y,x+w+p,y+h+p))
        if n in ('sheet','paper'): r,g,b,q=a.split(); a=Image.merge('RGBA',[c.point(lambda v:min(255,int(v*1.08))) for c in (r,g,b)]+[q])     # dark words need it bright
        if p==PAD:                      # a soft plum shade under it, so it stands off the room
            sh=ImageChops.offset(a.getchannel('A').filter(ImageFilter.GaussianBlur(9)),0,6).point(lambda v:int(v*.55)); d=ImageDraw.Draw(sh); d.rectangle((0,0,a.width,1 if n!='ribbon' else -1),fill=0) if n!='ribbon' else None
            b=Image.new('RGBA',a.size,(20,11,24,0)); b.putalpha(sh); b.alpha_composite(a); a=b
        a.save(out%n,quality=92,method=6); print(n,a.size)
    k=4; w,h=CUT['window'][3:]; m=Image.new('L',(w*k,h*k),0); pts=[]           # the picture behind the window, cut to its arch
    i=9; a,b,c,d=i,i*1.35,w-i,h-i; mid=(a+c)/2
    pts=[(a,d)]+[(a+(mid-a)*q/18,b+90*(1-math.sin(q/18*math.pi/2)**.9)) for q in range(18)]+[(mid,b)]+[(mid+(c-mid)*q/18,b+90*(1-math.cos(q/18*math.pi/2)**.9)) for q in range(1,19)]+[(c,d)]
    ImageDraw.Draw(m).polygon([(px*k,py*k) for px,py in pts],fill=255); m=m.resize((w,h),Image.LANCZOS); o=Image.new('RGBA',(w,h),(255,255,255,0)); o.putalpha(m); o.save(out%'window_cut',lossless=True)
    for n,draw in (('pause',None),('left',-1),('right',1)):                    # three plain signs, drawn big and shrunk
        m=Image.new('L',(96*k,96*k),0); d=ImageDraw.Draw(m); c=48*k; r=36*k
        if draw is None:
            for s in(-1,1): d.rounded_rectangle((c+s*r*.42-r*.2,c-r*.72,c+s*r*.42+r*.2,c+r*.72),r*.09,fill=255)
        else:
            bb=(c-r*.78,c-r*.60,c+r*.78,c+r*.96); d.arc(bb,200,30,fill=255,width=int(r*.34)) if draw<0 else d.arc(bb,150,340,fill=255,width=int(r*.34))
            ex,ey=c+draw*r*.72,c+r*.06; d.polygon([(ex-r*.46,ey-r*.12),(ex+r*.42,ey-r*.12),(ex-draw*r*.02,ey+r*.54)],fill=255)
        m=m.resize((96,96),Image.LANCZOS); o=Image.new('RGBA',(96,96),(255,255,255,0)); o.putalpha(m); o.save(out%('sign_'+n),lossless=True)
