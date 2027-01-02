"""Shared table, lights, materials and render settings for the add-on artwork.
Run a scene with: blender -b --factory-startup -P pack.py -- logo|feature [percent] [samples]"""
import bpy, bmesh, math, random, sys
from mathutils import Vector, Matrix, noise
args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
MODE = args[0] if args else 'logo'
PCT = int(args[1]) if len(args) > 1 else 50
SPP = int(args[2]) if len(args) > 2 else 64
OUT = bpy.path.abspath('//') or ''
D, C = bpy.data, bpy.context

def reset():
    for o in list(D.objects): D.objects.remove(o)
    for m in list(D.meshes): D.meshes.remove(m)

def obj(name, me, mat=None, smooth=True):
    o = D.objects.new(name, me); C.collection.objects.link(o)
    if mat: me.materials.append(mat)
    if smooth and hasattr(me, 'polygons'): me.polygons.foreach_set('use_smooth', [True] * len(me.polygons))
    return o

def mesh(name, v, f, mat=None, smooth=True):
    me = D.meshes.new(name); me.from_pydata(v, [], f); me.validate(); me.update()
    return obj(name, me, mat, smooth)

def lathe(name, prof, mat, n=96, ripple=None):
    v, f, m = [], [], len(prof)
    for i in range(n):
        a = 2 * math.pi * i / n
        for r, z in prof: v.append((r * math.cos(a), r * math.sin(a), z))
    for i in range(n):
        for j in range(m - 1):
            a, b = i * m + j, ((i + 1) % n) * m + j
            f.append((a, b, b + 1, a + 1))
    return mesh(name, v, f, mat)

def tube(name, pts, r, mat, res=6, closed=False, r_fn=None):
    cu = D.curves.new(name, 'CURVE'); cu.dimensions = '3D'; cu.bevel_depth = r; cu.bevel_resolution = res; cu.use_fill_caps = True
    s = cu.splines.new('POLY'); s.points.add(len(pts) - 1); s.use_cyclic_u = closed
    for i, p in enumerate(pts):
        s.points[i].co = (*p, 1)
        if r_fn: s.points[i].radius = r_fn(i / (len(pts) - 1))
    s.use_smooth = True
    return obj(name, cu, mat, False)

def text(name, body, size, depth, bevel, mat, font):
    cu = D.curves.new(name, 'FONT'); cu.body = body; cu.size = size; cu.extrude = depth; cu.bevel_depth = bevel; cu.bevel_resolution = 5
    cu.align_x = 'CENTER'; cu.align_y = 'CENTER'; cu.font = D.fonts.load(font); cu.resolution_u = 24
    return obj(name, cu, mat, False)

def bevel(o, w, seg=3):
    m = o.modifiers.new('bevel', 'BEVEL'); m.width = w; m.segments = seg; m.limit_method = 'ANGLE'; m.harden_normals = False
    return o

def box(name, size, loc, mat, bev=0.01, rot=(0, 0, 0)):
    me = D.meshes.new(name); bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1)
    bmesh.ops.scale(bm, vec=size, verts=bm.verts); bm.to_mesh(me); bm.free()
    o = obj(name, me, mat); o.location = loc; o.rotation_euler = rot; bevel(o, bev); return o

# materials -----------------------------------------------------------------
class M:
    def __init__(s, name):
        s.m = D.materials.new(name); s.m.use_nodes = True; s.nt = s.m.node_tree
        s.b = next(n for n in s.nt.nodes if n.type == 'BSDF_PRINCIPLED')
        s.co = s.n('ShaderNodeTexCoord').outputs['Object']
    def n(s, t, **kw):
        x = s.nt.nodes.new(t)
        for k, v in kw.items(): setattr(x, k, v)
        return x
    def l(s, a, b): s.nt.links.new(a, b)
    def set(s, **kw):
        for k, v in kw.items():
            i = s.b.inputs[k.replace('_', ' ')]; i.default_value = (*v, 1) if isinstance(v, tuple) and len(v) == 3 and i.type == 'RGBA' else v
        return s
    def noise(s, scale, detail=6, rough=.6, stretch=None, dist=0):
        t = s.n('ShaderNodeTexNoise'); t.inputs['Scale'].default_value = scale; t.inputs['Detail'].default_value = detail
        t.inputs['Roughness'].default_value = rough; t.inputs['Distortion'].default_value = dist
        co = s.co
        if stretch:
            mp = s.n('ShaderNodeMapping'); mp.inputs['Scale'].default_value = stretch; s.l(co, mp.inputs['Vector']); co = mp.outputs[0]
        s.l(co, t.inputs['Vector']); return t.outputs[0]
    def voronoi(s, scale, feature='DISTANCE_TO_EDGE'):
        t = s.n('ShaderNodeTexVoronoi', feature=feature); t.inputs['Scale'].default_value = scale; s.l(s.co, t.inputs['Vector']); return t.outputs[0]
    def ramp(s, fac, stops):
        r = s.n('ShaderNodeValToRGB'); e = r.color_ramp.elements
        while len(e) < len(stops): e.new(.5)
        for x, (p, c) in zip(e, stops): x.position = p; x.color = (*c, 1) if isinstance(c, tuple) else (c, c, c, 1)
        s.l(fac, r.inputs[0]); return r.outputs[0]
    def mix(s, fac, a, b, blend='MIX'):
        x = s.n('ShaderNodeMix', data_type='RGBA', blend_type=blend)
        for sock, v in ((x.inputs[0], fac), (x.inputs[6], a), (x.inputs[7], b)):
            if hasattr(v, 'links'): s.l(v, sock)
            else: sock.default_value = (*v, 1) if isinstance(v, tuple) else v
        return x.outputs[2]
    def wear(s):  # bright on convex edges
        g = s.n('ShaderNodeNewGeometry'); return s.ramp(g.outputs['Pointiness'], [(.5, 0.), (.56, 1.)])
    def bump(s, pairs):
        last = None
        for h, strength, dist in pairs:
            b = s.n('ShaderNodeBump'); b.inputs['Strength'].default_value = strength; b.inputs['Distance'].default_value = dist
            s.l(h, b.inputs['Height'])
            if last: s.l(last, b.inputs['Normal'])
            last = b.outputs[0]
        s.l(last, s.b.inputs['Normal']); return s
    def col(s, c): s.l(c, s.b.inputs['Base Color']); return s
    def rough(s, r): s.l(r, s.b.inputs['Roughness']); return s

def leather(name, dark, light, scale=1.):
    m = M(name); blot = m.noise(2.2 * scale, 8, .65)
    c = m.ramp(blot, [(.3, dark), (.7, light)])
    c = m.mix(m.wear(), c, tuple(min(1, x * 2.1 + .03) for x in light))
    m.col(c).rough(m.ramp(m.noise(7 * scale), [(.3, .36), (.75, .62)]))
    m.set(Specular_IOR_Level=.5, Coat_Weight=.12, Coat_Roughness=.35)
    m.bump([(blot, .25, .05), (m.voronoi(46 * scale), .35, .008), (m.noise(120 * scale, 3), .15, .004)])
    return m.m

def metal(name, color, lo=.16, hi=.42, dent=.12):
    m = M(name); n = m.noise(6, 8, .7)
    m.set(Metallic=1.); m.col(m.mix(m.ramp(n, [(.35, .75), (.65, 0.)]), color, tuple(x * .55 for x in color)))
    m.rough(m.ramp(m.noise(18, 6, .7), [(.3, lo), (.75, hi)])); m.bump([(m.noise(9, 4), dent, .02)]); return m.m

def wood(name, dark, light, axis=0, scale=1., rough=(.35, .6)):
    m = M(name); st = [9, 9, 9]; st[axis] = .7; st = tuple(x * scale for x in st)
    g = m.noise(1.6, 10, .62, st, 1.2); fine = m.noise(9, 6, .7, st)
    c = m.ramp(g, [(.28, dark), (.52, tuple((a + b) / 2 for a, b in zip(dark, light))), (.75, light)])
    c = m.mix(m.ramp(fine, [(.35, .55), (.55, 0.)]), c, tuple(x * .4 for x in dark))
    m.col(c).rough(m.ramp(g, [(.3, rough[1]), (.7, rough[0])])); m.bump([(g, .3, .02), (fine, .3, .006)]); return m.m

def flat(name, color, rough=.5, **kw): return M(name).set(Base_Color=color, Roughness=rough, **kw).m

def glow(name, color, strength):
    return M(name).set(Base_Color=(0., 0., 0.), Emission_Color=color, Emission_Strength=strength).m

# set -----------------------------------------------------------------------
def table(top=0., depth=7, width=44):
    random.seed(4); y = -3.2; i = 0
    while y < depth - 3:
        w = random.uniform(.62, .85); t = random.uniform(.8, 1.15)
        m = wood('plank%d' % i, tuple(x * t for x in (.035, .016, .007)), tuple(x * t for x in (.17, .078, .032)), 0, .8)
        o = box('plank', (width, w - .025, .3), (random.uniform(-1, 1), y + w / 2, top - .15 - random.uniform(0, .012)), m, .03)
        o.data.transform(Matrix.Translation((i * 7.3, i * 3.1, 0))); o.location.x -= i * 7.3; o.location.y -= i * 3.1
        y += w; i += 1

def light(kind, loc, target, power, color, size=1.):
    l = D.lights.new(kind, kind); l.energy = power; l.color = color
    if kind == 'AREA': l.size = size
    else: l.shadow_soft_size = size
    o = D.objects.new('light', l); C.collection.objects.link(o); o.location = loc
    o.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler(); return o

def bokeh(colors, n=46, seed=3, y=(7, 15), z=(.3, 7), x=10, power=5):
    random.seed(seed); mats = [glow('bokeh%d' % i, c, power) for i, c in enumerate(colors)]
    for i in range(n):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=random.uniform(.05, .12), location=(random.uniform(-x, x), random.uniform(*y), random.uniform(*z)))
        C.object.data.materials.append(random.choice(mats))

def backdrop(inner, outer, y=17):
    m = M('back'); g = m.n('ShaderNodeTexGradient', gradient_type='SPHERICAL'); mp = m.n('ShaderNodeMapping'); mp.inputs['Scale'].default_value = (.062, 1, .10)
    m.l(m.co, mp.inputs[0]); m.l(mp.outputs[0], g.inputs[0]); c = m.ramp(g.outputs[0], [(0., outer), (.9, inner)])
    m.set(Base_Color=(0., 0., 0.), Roughness=1., Emission_Strength=1.); m.l(c, m.b.inputs['Emission Color'])
    o = mesh('back', [(-30, 0, -12), (30, 0, -12), (30, 0, 18), (-30, 0, 18)], [(0, 1, 2, 3)], m.m); o.location = (0, y, 3)

def camera(loc, target, lens, focus, fstop=1.6, shift=(0, 0)):
    c = D.cameras.new('cam'); o = D.objects.new('cam', c); C.collection.objects.link(o); C.scene.camera = o
    o.location = loc; o.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    c.lens = lens; c.shift_x, c.shift_y = shift; c.dof.use_dof = True; c.dof.focus_distance = (Vector(focus) - Vector(loc)).length; c.dof.aperture_fstop = fstop

def render(path, w, h, world=(.02, .025, .035), env=.35, exposure=0.):
    s = C.scene; s.render.engine = 'CYCLES'
    p = C.preferences.addons['cycles'].preferences
    p.compute_device_type = 'OPTIX'; p.get_devices()
    for d in p.devices: d.use = d.type == 'OPTIX'
    s.cycles.device = 'GPU'; s.cycles.samples = SPP; s.cycles.use_denoising = True; s.cycles.denoiser = 'OPENIMAGEDENOISE'
    s.cycles.sample_clamp_indirect = 6; s.cycles.max_bounces = 10; s.cycles.transmission_bounces = 10
    s.render.resolution_x, s.render.resolution_y, s.render.resolution_percentage = w, h, PCT
    s.view_settings.view_transform = 'AgX'; s.view_settings.look = 'AgX - Medium High Contrast'; s.view_settings.exposure = exposure
    wd = D.worlds.new('w'); s.world = wd; wd.use_nodes = True; nt = wd.node_tree; bg = next(n for n in nt.nodes if n.type == 'BACKGROUND')
    # Reflections from a studio panorama; the camera sees the plain colour.
    e = nt.nodes.new('ShaderNodeTexEnvironment'); e.image = D.images.load(bpy.utils.resource_path('LOCAL') + '/datafiles/studiolights/world/interior.exr')
    nt.links.new(e.outputs[0], bg.inputs[0]); bg.inputs[1].default_value = env
    s.render.image_settings.file_format = 'PNG'; s.render.filepath = path; bpy.ops.render.render(write_still=True)
