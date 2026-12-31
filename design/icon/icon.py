import bpy,math,sys
from mathutils import Vector
which,res,spp,out=sys.argv[1],int(sys.argv[2]),int(sys.argv[3]),sys.argv[4]
bpy.ops.wm.read_factory_settings(use_empty=True)
S=bpy.context.scene; C=S.collection.objects
def lin(h):
    v=[int(h[i:i+2],16)/255 for i in(1,3,5)]; return tuple(x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4 for x in v)+(1,)
class N:
    def __init__(s,name,rough=.8,**k):
        s.m=bpy.data.materials.new(name)
        try: s.m.use_nodes=True
        except Exception: pass
        s.t=s.m.node_tree; s.b=next(n for n in s.t.nodes if n.type=='BSDF_PRINCIPLED'); s.b.inputs['Roughness'].default_value=rough
        for a,v in k.items(): s.b.inputs[a.replace('_',' ')].default_value=v
    def n(s,t,**k):
        x=s.t.nodes.new(t)
        for a,v in k.items(): setattr(x,a,v)
        return x
    def l(s,a,b): s.t.links.new(a,b)
    def math(s,op,a,b=None):
        x=s.n('ShaderNodeMath',operation=op)
        for i,v in enumerate((a,b)):
            if v is None: continue
            if isinstance(v,(int,float)): x.inputs[i].default_value=v
            else: s.l(v,x.inputs[i])
        return x.outputs[0]
    def ramp(s,fac,cols):
        r=s.n('ShaderNodeValToRGB'); e=r.color_ramp.elements
        e[0].position,e[0].color=cols[0]; e[1].position,e[1].color=cols[-1]
        for p,c in cols[1:-1]: e.new(p).color=c
        s.l(fac,r.inputs[0]); return r.outputs[0]
    def bump(s,h,strength,dist):
        b=s.n('ShaderNodeBump'); b.inputs['Strength'].default_value=strength; b.inputs['Distance'].default_value=dist
        s.l(h,b.inputs['Height']); s.l(b.outputs[0],s.b.inputs['Normal'])
    def noise(s,scale,detail=4,vec=None):
        x=s.n('ShaderNodeTexNoise'); x.inputs['Scale'].default_value=scale; x.inputs['Detail'].default_value=detail
        s.l(vec or s.obj(),x.inputs['Vector']); return next(o for o in x.outputs if o.name in('Fac','Factor'))
    def obj(s): return s.n('ShaderNodeTexCoord').outputs['Object']
def mul(c,k): return tuple(x*k for x in c[:3])+(1,)
def cloth(col,f=46):
    m=N('cloth',.95); c=lin(col); sp=m.n('ShaderNodeSeparateXYZ')
    # 糸の太さのむら
    v=m.n('ShaderNodeVectorMath',operation='ADD'); m.l(m.obj(),v.inputs[0]); nn=m.n('ShaderNodeTexNoise'); nn.inputs['Scale'].default_value=9; m.l(m.obj(),nn.inputs['Vector'])
    sc=m.n('ShaderNodeVectorMath',operation='SCALE'); sc.inputs['Scale'].default_value=.018; m.l(nn.outputs[1],sc.inputs[0]); m.l(sc.outputs[0],v.inputs[1]); m.l(v.outputs[0],sp.inputs[0])
    u=m.math('MULTIPLY',sp.outputs[0],f); w=m.math('MULTIPLY',sp.outputs[1],f)
    su=m.math('SINE',m.math('MULTIPLY',m.math('FRACT',u),math.pi)); sw=m.math('SINE',m.math('MULTIPLY',m.math('FRACT',w),math.pi))
    ch=m.math('MODULO',m.math('ABSOLUTE',m.math('ADD',m.math('FLOOR',u),m.math('FLOOR',w))),2)
    h=m.math('ADD',m.math('MULTIPLY',su,ch),m.math('MULTIPLY',sw,m.math('SUBTRACT',1,ch)))
    fib=m.noise(150,3)
    m.l(m.ramp(m.math('ADD',m.math('MULTIPLY',h,.65),m.math('MULTIPLY',fib,.35)),[(.1,mul(c,.45)),(.55,c),(1,mul(c,1.35))]),m.b.inputs['Base Color'])
    m.bump(h,.8,.012); m.b.inputs['Sheen Weight'].default_value=.15; return m.m
def paper(col):
    m=N('paper',.9); c=lin(col); a=m.noise(260,6); m.l(m.ramp(a,[(.3,mul(c,.9)),(.7,mul(c,1.06))]),m.b.inputs['Base Color']); m.bump(m.noise(120,8),.25,.006); return m.m
def wood():
    m=N('wood',.5); mp=m.n('ShaderNodeMapping'); mp.inputs['Scale'].default_value=(1,.06,.06); mp.inputs['Rotation'].default_value=(.04,.03,.05); m.l(m.obj(),mp.inputs[0])
    w=m.n('ShaderNodeTexWave',bands_direction='X'); w.inputs['Scale'].default_value=2.6; w.inputs['Distortion'].default_value=2.2; w.inputs['Detail'].default_value=4; w.inputs['Detail Scale'].default_value=1.6
    m.l(mp.outputs[0],w.inputs['Vector']); mp2=m.n('ShaderNodeMapping'); mp2.inputs['Scale'].default_value=(70,2.5,2.5); m.l(m.obj(),mp2.inputs[0]); g=m.noise(1,6,mp2.outputs[0])
    f=m.math('ADD',m.math('MULTIPLY',w.outputs[1],.6),m.math('MULTIPLY',g,.4))
    m.l(m.ramp(f,[(.15,lin('#C58A4E')),(.5,lin('#E0B078')),(.9,lin('#EFCB99'))]),m.b.inputs['Base Color']); m.bump(g,.25,.006); return m.m
def curve(pts_list,z,th,mat,bev=.006):
    cu=bpy.data.curves.new('c','CURVE'); cu.dimensions='2D'; cu.fill_mode='BOTH'; cu.extrude=th/2; cu.bevel_depth=bev; cu.bevel_resolution=3
    for pts in pts_list:
        s=cu.splines.new('POLY'); s.points.add(len(pts)-1); s.use_cyclic_u=True
        for p,q in zip(s.points,pts): p.co=(q[0],q[1],0,1)
    o=bpy.data.objects.new('c',cu); o.location.z=z; cu.materials.append(mat); C.link(o); return o
circ=lambda x,y,r,n=256:[(x+r*math.cos(2*math.pi*i/n),y+r*math.sin(2*math.pi*i/n)) for i in range(n)]
sq=lambda a,b=None:[(-a,-(b or a)),(a,-(b or a)),(a,b or a),(-a,b or a)]
def crescent(x,y,r,d,n=160):
    # 右へ d ずらした円で欠けさせた三日月
    r2=r*.86; a=math.acos((d*d+r*r-r2*r2)/(2*d*r)); b=math.acos((d*d+r2*r2-r*r)/(2*d*r2))
    p=[(x+r*math.cos(t),y+r*math.sin(t)) for t in [a+(2*math.pi-2*a)*i/n for i in range(n+1)]]
    q=[(x+d+r2*math.cos(t),y+r2*math.sin(t)) for t in [math.pi+b-0 -(2*b)*i/n for i in range(n+1)]]
    q=[(x+d+r2*math.cos(t),y+r2*math.sin(t)) for t in [2*math.pi-(math.pi-b)-(2*b)*i/n for i in range(n+1)]] if False else q
    return p+[(x+d+r2*math.cos(t),y+r2*math.sin(t)) for t in [(2*math.pi-(math.pi-b)) + (-(2*b))*i/n for i in range(1,n)]]
def light(loc,size,e,col=(1,1,1)):
    l=bpy.data.lights.new('l','AREA'); l.size=size; l.energy=e; l.color=col; o=bpy.data.objects.new('l',l); o.location=loc; o.rotation_euler=(-Vector(loc)).to_track_quat('-Z','Y').to_euler(); C.link(o)
def cam(loc,tgt,ortho=None,lens=70):
    c=bpy.data.cameras.new('c'); o=bpy.data.objects.new('c',c); o.location=loc; o.rotation_euler=(Vector(tgt)-Vector(loc)).to_track_quat('-Z','Y').to_euler(); C.link(o); S.camera=o
    if ortho: c.type='ORTHO'; c.ortho_scale=ortho
    else: c.lens=lens
def slab(sx,sy,sz,z,bev,mat,x=0,y=0,rot=0):
    bpy.ops.mesh.primitive_cube_add(size=1,location=(x,y,z),rotation=(0,0,rot)); o=bpy.context.object; o.scale=(sx,sy,sz); bpy.ops.object.transform_apply(location=False,rotation=False)
    b=o.modifiers.new('b','BEVEL'); b.width=bev; b.segments=8; o.data.materials.append(mat); bpy.ops.object.shade_smooth(); return o
W=bpy.data.worlds.new('w'); S.world=W; W.use_nodes=True; bg=next(n for n in W.node_tree.nodes if n.type=='BACKGROUND'); bg.inputs[0].default_value=(.85,.9,1,1); bg.inputs[1].default_value=.35
if which=='P':
    cols=['#1F6B4C','#2F5DB8','#C23F52','#F5A623']; z=0
    for i,c in enumerate(cols):
        r=.80-.115*i; x=-.02+.075*i; y=-.0+.03*i
        curve([sq(1.6),circ(x,y,r)],z,.05,cloth(c,62) if i==0 else paper(c)); z-=.105
    pm=paper('#FFF6DC'); curve([sq(1.6)],z,.05,pm)
    pb=next(n for n in pm.node_tree.nodes if n.type=='BSDF_PRINCIPLED'); pb.inputs['Emission Color'].default_value=lin('#FFE9B0'); pb.inputs['Emission Strength'].default_value=.10
    light((-2.2,2.6,4.2),1.1,265,(1,.95,.87)); light((2,-2,5),4,70,(.9,.93,1)); cam((0,0,6),(0,0,0),2.0)
if which in 'GH':
    cols={'G':['#FFFFFF','#16276B','#2C54D6','#6FA0FF'],'H':['#FF5A3C','#E23A2E','#B3202E','#7A1230']}[which]; z=0
    for i,c in enumerate(cols):
        r=.80-.125*i; k=math.radians(28); d=.105*i
        curve([sq(1.6),circ(-.0+d*math.cos(k)-.02,d*math.sin(k)-.01,r)],z,.06,paper(c),.008); z-=.12
    pm=paper('#FFD23F' if which=='G' else '#FFE9C2'); curve([sq(1.6)],z,.05,pm)
    pb=next(n for n in pm.node_tree.nodes if n.type=='BSDF_PRINCIPLED'); pb.inputs['Emission Color'].default_value=lin('#FFC93A' if which=='G' else '#FFDDA6'); pb.inputs['Emission Strength'].default_value=.22
    light((-2.2,2.6,4.2),1.3,235,(1,.97,.93)); light((2,-2,5),4,95,(.94,.96,1)); cam((0,0,6),(0,0,0),2.0)
if which=='F':
    c=cloth('#1D3473',56); slab(2.3,2.7,.3,-.15,.05,c,x=.42); slab(.62,2.7,.34,-.15,.09,c,x=-1.02)
    fm=N('foil',.3,Metallic=1.0,Base_Color=lin('#FFD98A')); fm.bump(fm.noise(38,5),.12,.01)
    # 満ちかけの月(左が少し欠けている)
    R=.6; X=.17; q=[(X+R*math.cos(t),R*math.sin(t)) for t in [-math.pi/2+math.pi*i/120 for i in range(121)]]+[(X-R*.55*math.sin(math.pi*i/120),R*math.cos(math.pi*i/120)) for i in range(1,120)]
    curve([q],-.004,.012,fm.m,.004)
    curve([circ(X,0,R+.012),circ(X,0,R-.012)],-.004,.012,fm.m,.003)
    slab(6,6,.1,-.4,.01,paper('#101d40')); light((-2.4,2.6,2.8),1.4,230,(1,.95,.88)); light((1.2,2.4,5.2),2.2,120,(1,.93,.82)); light((0,-3,3),3,25); cam((0,-.9,6),(0,0,0),2.0)
if which=='W':
    slab(30,30,.1,-.05,.01,cloth('#2F5DB8',16)); w=wood(); slab(1.5,1.5,1.5,.75,.13,w)
    t=bpy.data.curves.new('t','FONT'); t.body='1'; t.font=bpy.data.fonts.load('/usr/share/fonts/opentype/noto/NotoSerifCJK-Bold.ttc'); t.size=2.15; t.extrude=.004; t.offset=.02
    to=bpy.data.objects.new('t',t); t.materials.append(N('paint',.45,Base_Color=lin('#C2352F')).m); C.link(to); to.rotation_euler=(math.pi/2,0,0); bpy.context.view_layer.update()
    bb=[Vector(v) for v in to.bound_box]; mx=sum(v.x for v in bb)/8; my=sum(v.y for v in bb)/8; to.location=(-mx,-.752,.75-my)
    light((-3,-2.6,4.4),1.3,300,(1,.94,.85)); light((3.5,-3,2),3,80,(.85,.9,1)); cam((1.35,-5.4,3.5),(.03,0,.70),None,98)
S.render.engine='CYCLES'; S.cycles.samples=spp; S.cycles.use_denoising=True; S.render.resolution_x=S.render.resolution_y=res; S.view_settings.view_transform='Standard'
S.render.image_settings.file_format='PNG'; S.render.image_settings.color_mode='RGB'; S.render.filepath=out; bpy.ops.render.render(write_still=True)
