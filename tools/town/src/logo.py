"""The title logo, made in code: no bought, downloaded or generated art (docs/TOWN_KIT.md, "The logo").
Letters: the game's own Cinzel at its blackest, hewn from old wood, painted bone, mossy at the foot. The ? is the torch's flame.
pip: bpy fonttools pillow.   python3 tools/town/src/logo.py /tmp/logo.png          a quick look, about 5 seconds
                             python3 tools/town/src/logo.py /tmp/logo.png 2000 72 assets/ui/rnddnd_ui_title_v1.webp   the real one"""
import bpy, sys, math, random
from mathutils import Vector
OUT=sys.argv[1]; W=int(sys.argv[2]) if len(sys.argv)>2 else 800; SPP=int(sys.argv[3]) if len(sys.argv)>3 else 24
import os, tempfile
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
FONT=os.path.join(tempfile.mkdtemp(),'cinzel900.ttf')
_f=TTFont(os.path.join(os.path.dirname(os.path.abspath(__file__)),'../../../assets/fonts/rnddnd_font_cinzel_v1.ttf')); instantiateVariableFont(_f,{'wght':900},inplace=True); _f.save(FONT)
random.seed(7)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene; C=bpy.context.collection
def lin(h):
    v=[int(h[i:i+2],16)/255 for i in (0,2,4)]
    return tuple(c/12.92 if c<=.04045 else ((c+.055)/1.055)**2.4 for c in v)+(1,)
class N:
    def __init__(s,m): m.use_nodes=True; s.t=m.node_tree; s.t.nodes.clear()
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
        for x,(p,c) in zip(e,stops): x.position=p; x.color=c if len(c)==4 else (*c,1)
        s.l(fac,r.inputs[0]); return r.outputs[0]
    def mix(s,f,a,b,mode='MIX'):
        m=s.n('ShaderNodeMix',data_type='RGBA',blend_type=mode)
        for i,v in ((0,f),(6,a),(7,b)):
            if hasattr(v,'links'): s.l(v,m.inputs[i])
            else: m.inputs[i].default_value=v
        return m.outputs[2]
def bw(v): return (v,v,v,1)
def letter_mat():
    m=bpy.data.materials.new('letter'); t=N(m)
    out=t.n('ShaderNodeOutputMaterial'); p=t.n('ShaderNodeBsdfPrincipled',i_Roughness=.82); t.l(p.outputs[0],out.inputs[0])
    g=t.n('ShaderNodeNewGeometry'); pos=g.outputs['Position']
    sep=t.n('ShaderNodeSeparateXYZ'); t.l(pos,sep.inputs[0])
    big=t.n('ShaderNodeTexNoise',i_Scale=2.2,i_Detail=3.); t.l(pos,big.inputs['Vector'])
    mp=t.n('ShaderNodeMapping'); mp.inputs['Scale'].default_value=(1.2,6,9); t.l(pos,mp.inputs[0])
    gr=t.n('ShaderNodeTexNoise',i_Scale=3.4,i_Detail=6.,i_Roughness=.65); t.l(mp.outputs[0],gr.inputs['Vector'])
    bone=t.ramp(big.outputs[0],[(.3,lin('d3bd99')),(.5,lin('ecdcc0')),(.7,lin('f7efdf'))])
    bone=t.mix(t.ramp(gr.outputs[0],[(.36,bw(.55)),(.47,bw(0))]),bone,lin('8e7560'))
    wood=t.ramp(gr.outputs[0],[(.3,lin('2f1a30')),(.5,lin('5a3a34')),(.72,lin('7d5740'))])
    # paint survives on the flat front, worn off the edges and down the sides
    nrm=t.n('ShaderNodeSeparateXYZ'); t.l(g.outputs['Normal'],nrm.inputs[0])
    neg=t.n('ShaderNodeMath',operation='MULTIPLY'); neg.inputs[1].default_value=-1; t.l(nrm.outputs[1],neg.inputs[0])
    wear=t.n('ShaderNodeMath',operation='ADD'); t.l(neg.outputs[0],wear.inputs[0])
    chip=t.n('ShaderNodeTexNoise',i_Scale=7.,i_Detail=5.); t.l(pos,chip.inputs['Vector'])
    cs=t.n('ShaderNodeMath',operation='MULTIPLY_ADD'); cs.inputs[1].default_value=.9; cs.inputs[2].default_value=-.45; t.l(chip.outputs[0],cs.inputs[0]); t.l(cs.outputs[0],wear.inputs[1])
    paint=t.ramp(wear.outputs[0],[(.70,bw(0)),(.80,bw(1))])
    col=t.mix(paint,wood,bone)
    # damp foot of each line: a waterline, then moss
    at=t.n('ShaderNodeAttribute',attribute_name='foot')
    mn=t.n('ShaderNodeMath',operation='MULTIPLY_ADD'); mn.inputs[1].default_value=.5; mn.inputs[2].default_value=-.25; t.l(chip.outputs[0],mn.inputs[0])
    hh=t.n('ShaderNodeMath',operation='ADD'); t.l(at.outputs['Fac'],hh.inputs[0]); t.l(mn.outputs[0],hh.inputs[1])
    col=t.mix(t.ramp(hh.outputs[0],[(.05,bw(.7)),(.36,bw(0))]),col,lin('6d6a4a'))
    col=t.mix(t.ramp(hh.outputs[0],[(.0,bw(.95)),(.12,bw(0))]),col,lin('47592f'))
    t.l(col,p.inputs['Base Color'])
    b=t.n('ShaderNodeBump',i_Strength=.45,i_Distance=.03); t.l(gr.outputs[0],b.inputs['Height']); t.l(b.outputs[0],p.inputs['Normal'])
    return m
LM=letter_mat()
def simple(name,stops,scale=6,rough=.8,stretch=(1,1,1),bump=.4):
    m=bpy.data.materials.new(name); t=N(m)
    out=t.n('ShaderNodeOutputMaterial'); p=t.n('ShaderNodeBsdfPrincipled',i_Roughness=rough); t.l(p.outputs[0],out.inputs[0])
    tc=t.n('ShaderNodeTexCoord'); mp=t.n('ShaderNodeMapping'); mp.inputs['Scale'].default_value=stretch; t.l(tc.outputs['Object'],mp.inputs[0])
    n=t.n('ShaderNodeTexNoise',i_Scale=float(scale),i_Detail=5.); t.l(mp.outputs[0],n.inputs['Vector'])
    t.l(t.ramp(n.outputs[0],stops),p.inputs['Base Color'])
    b=t.n('ShaderNodeBump',i_Strength=bump,i_Distance=.03); t.l(n.outputs[0],b.inputs['Height']); t.l(b.outputs[0],p.inputs['Normal'])
    return m
def flame_mat(stops):
    m=bpy.data.materials.new('flame'); t=N(m)
    out=t.n('ShaderNodeOutputMaterial'); e=t.n('ShaderNodeEmission',i_Strength=1.0); t.l(e.outputs[0],out.inputs[0])
    lw=t.n('ShaderNodeLayerWeight',i_Blend=.66)
    g=t.n('ShaderNodeNewGeometry'); n=t.n('ShaderNodeTexNoise',i_Scale=2.6,i_Detail=2.); t.l(g.outputs['Position'],n.inputs['Vector'])
    ad=t.n('ShaderNodeMath',operation='MULTIPLY_ADD'); ad.inputs[1].default_value=.55; ad.inputs[2].default_value=-.27; t.l(n.outputs[0],ad.inputs[0])
    s=t.n('ShaderNodeMath',operation='ADD'); t.l(lw.outputs['Facing'],s.inputs[0]); t.l(ad.outputs[0],s.inputs[1])
    t.l(t.ramp(s.outputs[0],stops),e.inputs[0])
    return m
FL=flame_mat([(.08,lin('ffb04c')),(.30,lin('fb8a30')),(.55,lin('dc5a22')),(.85,lin('8f2c1e'))]); FC=flame_mat([(.10,lin('fff3cc')),(.32,lin('ffe19a')),(.60,lin('ffbf5e')),(.85,lin('ff9a3c'))])
bfont=bpy.data.fonts.load(FONT)
def glyph(ch,size,x,z,tilt=0,sx=1,depth=.16):
    cu=bpy.data.curves.new(ch,'FONT'); cu.body=ch; cu.font=bfont; cu.size=size; cu.extrude=depth; cu.bevel_depth=.028*size; cu.bevel_resolution=2; cu.offset=0
    o=bpy.data.objects.new(ch,cu); C.objects.link(o)
    bpy.context.view_layer.update(); me=bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get())); bpy.data.objects.remove(o)
    x0=min(v.co.x for v in me.vertices); x1=max(v.co.x for v in me.vertices); y0=min(v.co.y for v in me.vertices); y1=max(v.co.y for v in me.vertices)
    for v in me.vertices: v.co=Vector(((v.co.x-x0)*sx,-v.co.z,v.co.y))
    o=bpy.data.objects.new(ch,me); C.objects.link(o)
    r=o.modifiers.new('r','REMESH'); r.mode='VOXEL'; r.voxel_size=.014*size
    tx=bpy.data.textures.new('c','CLOUDS'); tx.noise_scale=.34*size; tx.noise_depth=2
    d=o.modifiers.new('d','DISPLACE'); d.texture=tx; d.strength=.052*size; d.mid_level=-.02; d.texture_coords='GLOBAL'
    sm=o.modifiers.new('s','SMOOTH'); sm.factor=.5; sm.iterations=2
    o.location=(x,0,z); o.rotation_euler=(0,math.radians(tilt),0)
    dg=bpy.context.evaluated_depsgraph_get(); bpy.context.view_layer.update(); m2=bpy.data.meshes.new_from_object(o.evaluated_get(dg)); o.modifiers.clear(); o.data=m2
    a=m2.attributes.new('foot','FLOAT','POINT')
    for i,v in enumerate(m2.vertices): a.data[i].value=v.co.z/size
    for f in m2.polygons: f.use_smooth=True
    m2.materials.clear(); m2.materials.append(LM)
    return o,(x1-x0)*sx
KERN={'TO':-.10,'WH':-.02,'RO':-.02,'HT':-.10}
def line(txt,size,x,z,gap,wob=1.0,space=.42):
    for i,ch in enumerate(txt):
        if ch==' ': x+=space*size; continue
        o,w=glyph(ch,size,x,z+random.uniform(-.03,.03)*size*wob,random.uniform(-2.6,2.6)*wob); x+=w+(gap+KERN.get(txt[i:i+2],0))*size
    return x
REEDS=[(-.35,3.5,-.35,1),(-.15,2.7,-.65,0),(.05,3.9,.05,0),(-.45,2.2,-.45,0),(.30,3.0,.22,1),(9.85,2.3,.35,0),(9.9,2.9,.25,0),(10.0,1.7,.5,0)]
for cx in (-.15,9.85):
    for i in range(16): REEDS.append((cx+random.uniform(-.55,.55),random.uniform(.5,1.25),random.uniform(-.45,.45),0,random.uniform(.2,.8)))
S2=2.45
e2=line('TORCH',S2,0,0,.045,.8)
e1=line('WHO BROUGHT',1.13,.02,2.86,.03,.9,.24)
e3=line('THE',.80,e2*.5-1.10,2.02,.05,.8)
QX=e2+.80
# torch: handle, wrapped head, iron band
WOOD=simple('handle',[(.3,lin('2f1a30')),(.5,lin('6a4a34')),(.7,lin('8a6446'))],5,stretch=(4,4,.6))
RAG=simple('rag',[(.35,lin('4a1424')),(.5,lin('7c2230')),(.7,lin('a3505a'))],9,stretch=(1,1,4))
IRON=simple('iron',[(.3,lin('2b1c38')),(.6,lin('5c5560')),(.8,lin('8d8078'))],8,rough=.55)
def lathe(pts,mat,name,seg=40,wob=.03):
    vs=[];fs=[]
    for i,(z,r) in enumerate(pts):
        for k in range(seg):
            a=2*math.pi*k/seg; rr=r*(1+wob*math.sin(3*a+i*1.7)+wob*.6*math.sin(7*a+i))
            vs.append((rr*math.cos(a),rr*math.sin(a),z))
    for i in range(len(pts)-1):
        for k in range(seg): fs.append((i*seg+k,i*seg+(k+1)%seg,(i+1)*seg+(k+1)%seg,(i+1)*seg+k))
    fs.append(tuple(range(seg))[::-1]); fs.append(tuple((len(pts)-1)*seg+k for k in range(seg)))
    me=bpy.data.meshes.new(name); me.from_pydata(vs,[],fs); o=bpy.data.objects.new(name,me); C.objects.link(o)
    for f in me.polygons: f.use_smooth=True
    me.materials.append(mat); return o
TILT=math.radians(7)
root=bpy.data.objects.new('torch',None); C.objects.link(root); root.location=(QX-.08,0,.62); root.scale=(1.3,1.3,1.3); root.rotation_euler=(0,TILT,0)
parts=[lathe([(-1.15,.0),(-1.13,.085),(-.9,.11),(-.4,.105),(0,.12)],WOOD,'handle',wob=.06)]
parts+=[lathe([(-.06,.10),(-.04,.185),(.05,.195),(.07,.15)],IRON,'band')]
z=.05; rag=[(.02,.12)]
for i in range(5): rag+=[(z,.20+.035*math.sin(i*.8+.5)),(z+.045,.25+.03*math.sin(i*.8+.5)),(z+.09,.20+.03*math.sin(i*.8+.9))]; z+=.095
rag+=[(z+.02,.13),(z+.03,0)]
parts+=[lathe(rag,RAG,'rag',wob=.05)]
for o in parts: o.parent=root
# the flame is the hook of the ?
fr=bpy.data.objects.new('fire',None); C.objects.link(fr); fr.location=(QX,0,1.20); fr.scale=(1.18,1.18,1.32)
def strand(pts,name,flat=.55,core=True):
    if core: strand([(x,z,r*.56) for x,z,r in pts],name+'c',.5,False).location.y=-.22
    cu=bpy.data.curves.new(name,'CURVE'); cu.dimensions='3D'; cu.bevel_depth=1; cu.bevel_resolution=8; cu.resolution_u=20; cu.use_fill_caps=True
    sp=cu.splines.new('NURBS'); sp.points.add(len(pts)-1); sp.order_u=4; sp.use_endpoint_u=True
    for p,(x,z,r) in zip(sp.points,pts): p.co=(x,0,z,1); p.radius=r
    o=bpy.data.objects.new(name,cu); C.objects.link(o); o.scale=(1,flat,1); o.parent=fr; cu.materials.append(FL if core else FC); return o
bx=0; bz=0
strand([(bx,bz,.10),(bx,bz+.12,.20),(bx-.03,bz+.34,.19),(bx+.10,bz+.58,.21),(bx+.46,bz+.86,.25),(bx+.64,bz+1.28,.26),(bx+.50,bz+1.78,.25),(bx+.05,bz+2.02,.22),(bx-.42,bz+1.88,.17),(bx-.66,bz+1.56,.09),(bx-.60,bz+1.36,.0)],'hook')
strand([(bx+.42,bz+1.72,.18),(bx+.66,bz+1.98,.13),(bx+.66,bz+2.28,.06),(bx+.52,bz+2.46,0)],'lick1')
strand([(bx+.0,bz+1.98,.16),(bx+.06,bz+2.22,.10),(bx-.08,bz+2.42,.04),(bx-.20,bz+2.52,0)],'lick2')
strand([(bx+.62,bz+1.0,.16),(bx+.86,bz+1.18,.10),(bx+.98,bz+1.44,.04),(bx+.96,bz+1.62,0)],'lick3')
strand([(bx-.10,bz+.10,.13),(bx-.26,bz+.30,.08),(bx-.25,bz+.52,.03),(bx-.33,bz+.66,0)],'lick4')
REED=simple('reed',[(.3,lin('36452c')),(.5,lin('5f7040')),(.7,lin('8a8a48'))],3,stretch=(3,3,.5))
CAT=simple('cat',[(.3,lin('3a2018')),(.6,lin('6e3f28')),(.8,lin('8a5434'))],14)
def reed(x,h,lean,cat,y=.55):
    cu=bpy.data.curves.new('reed','CURVE'); cu.dimensions='3D'; cu.bevel_depth=1; cu.bevel_resolution=2
    sp=cu.splines.new('NURBS'); sp.points.add(3); sp.order_u=4; sp.use_endpoint_u=True
    for p,(t,r) in zip(sp.points,((0,.045),(.4,.05),(.75,.035),(1,.0 if not cat else .02))): p.co=(x+lean*t*t,y,-.35+h*t,1); p.radius=r
    o=bpy.data.objects.new('reed',cu); C.objects.link(o); cu.materials.append(REED)
    if cat:
        k=lathe([(0,0),(.02,.075),(.1,.10),(.45,.10),(.55,.07),(.58,.0)],CAT,'cat',16,.02); k.location=(x+lean*.86,y,-.35+h*.93); k.rotation_euler=(0,math.atan2(lean*1.7,h),0)
for a in REEDS: reed(*a)
def light(kind,loc,energy,col,size=.5):
    l=bpy.data.lights.new('l',kind); l.energy=energy; l.color=lin(col)[:3]
    if kind=='AREA': l.size=size
    else: l.shadow_soft_size=size
    o=bpy.data.objects.new('l',l); C.objects.link(o); o.location=loc; return o
def aim(o,t): o.rotation_euler=(Vector(t)-o.location).to_track_quat('-Z','Y').to_euler()
light('POINT',(QX-.1,-1.6,3.0),300,'ffb060',.4)
k=light('AREA',(QX*.45,-7,4.5),460,'fff0de',4); aim(k,(QX*.45,0,1))
f=light('AREA',(-3,1.5,4.5),420,'5f9aa0',3); aim(f,(3,0,1))
u=light('AREA',(QX*.4,-4,-3.5),70,'5a3a68',4); aim(u,(QX*.4,0,1))
sc.world=bpy.data.worlds.new('w'); sc.world.use_nodes=True; sc.world.node_tree.nodes['Background'].inputs[0].default_value=lin('33303c'); sc.world.node_tree.nodes['Background'].inputs[1].default_value=.35
x0,x1=-1.05,max(e1,QX+1.35)+.25; z0,z1=-1.1,4.85
ASPECT=(z1-z0)/(x1-x0)
cam=bpy.data.cameras.new('c'); cam.type='PERSP'; cam.lens=85; cam.sensor_width=36; co=bpy.data.objects.new('c',cam); C.objects.link(co)
D=(x1-x0)*85/36; co.location=((x0+x1)/2,-D,(z0+z1)/2); co.rotation_euler=(math.pi/2,0,0); sc.camera=co
print('widths',e1,e2,QX,'aspect',ASPECT)
# ---- camera, light, render
sc.render.engine='CYCLES'; sc.cycles.samples=SPP; sc.cycles.use_denoising=True; sc.cycles.max_bounces=4
sc.render.film_transparent=True; sc.view_settings.view_transform='Standard'
sc.render.resolution_x=W; sc.render.resolution_y=int(W*ASPECT); sc.render.filepath=OUT
sc.render.image_settings.file_format='PNG'; sc.render.image_settings.color_mode='RGBA'
bpy.ops.render.render(write_still=True)
if len(sys.argv)>4:                     # crop, put a soft plum shade behind it so it reads over a lit wall, shrink
    from PIL import Image, ImageFilter
    a=Image.open(OUT).convert('RGBA'); b=a.getchannel('A').point(lambda v:255 if v>8 else 0).getbbox(); p=36
    a=a.crop((max(b[0]-p,0),max(b[1]-p,0),min(b[2]+p,a.width),min(b[3]+p,a.height)))
    sh=a.getchannel('A').filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.GaussianBlur(13)).point(lambda v:int(v*.72))
    o=Image.new('RGBA',a.size,(20,11,24,0)); o.putalpha(sh); o.alpha_composite(a)
    o.resize((1280,round(a.height*1280/a.width)),Image.LANCZOS).save(sys.argv[4],quality=92,method=6)
