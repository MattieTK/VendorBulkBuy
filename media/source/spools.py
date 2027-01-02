import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib import *
HERE = os.path.dirname(os.path.abspath(__file__))
reset(); random.seed(2)
coin_m = metal('coin', (1., .50, .09), .14, .34, .1)
R0, RT, HT, TOP = .20, .46, .46, .60      # core, thread radius, half height of the thread, half height of the spool
def spool(col, loc, yaw, seed, full=1., tilt=(0, 0)):
    e = D.objects.new('spool', None); C.collection.objects.link(e); e.location = loc; e.rotation_euler = (*tilt, yaw); rnd = random.Random(seed)
    k = rnd.uniform(.85, 1.15); w = wood('w%d' % seed, tuple(x * k for x in (.16, .065, .020)), tuple(x * k for x in (.50, .25, .095)), 0, 1.1, (.28, .5))
    for s in (-1, 1):
        prof = [(0, TOP), (.10, TOP), (.115, TOP - .03), (.115, TOP - .16), (.13, TOP), (.47, TOP), (.525, TOP - .012), (.55, TOP - .04), (.555, TOP - .075), (.54, TOP - .105), (.49, TOP - .125), (.40, TOP - .15), (.2, TOP - .16)]
        o = lathe('flange', [(r, z * s) for r, z in prof], w, 96); o.parent = e; o.data.transform(Matrix.Translation((seed * 3., 0, 0))); o.location.x = -seed * 3.
        bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(o.data); bm.free(); bevel(o, .008, 2)
    hole = lathe('hole', [(0, TOP - .1), (.114, TOP - .1)], flat('dark', (.01, .006, .003), .9), 32); hole.parent = e
    core = lathe('core', [(RT * full - .03, -HT), (RT * full - .03, HT)], flat('core', tuple(c * .3 for c in col), .9)); core.parent = e
    m = M('thread%d' % seed); tw = m.n('ShaderNodeTexWave', wave_type='BANDS', bands_direction='DIAGONAL'); tw.inputs['Scale'].default_value = 26; m.l(m.co, tw.inputs[0])
    m.col(m.ramp(m.noise(4, 5), [(.3, tuple(c * .62 for c in col)), (.7, col)])).set(Roughness=.42, Sheen_Weight=.6, Sheen_Roughness=.35, Specular_IOR_Level=.6, Anisotropic=.5); m.bump([(tw.outputs[0], .35, .01), (m.noise(90, 3), .3, .006)])
    turns = 21; r = HT / turns; n = 72; pts = []; wob = [rnd.uniform(-1, 1) for _ in range(turns + 2)]
    for i in range(turns * n + 1):
        t = i / n; a = 2 * math.pi * t; j = int(t); f = t - j; d = wob[j] * (1 - f) + wob[j + 1] * f
        rad = RT * full + .006 * d + .012 * math.sin(math.pi * t / turns); pts.append((rad * math.cos(a), rad * math.sin(a), -HT + r + (2 * HT - 2 * r) * t / turns + .005 * d))
    tube('wind', pts, r * 1.10, m.m, 4).parent = e
    for q in range(3):  # a few loose crossing wraps
        z0 = rnd.uniform(-.3, .2); ph = rnd.uniform(0, 6); sl = rnd.choice((-1, 1)) * rnd.uniform(.08, .16); rr = RT * full + r * 1.35
        tube('cross', [(rr * math.cos(ph + 2 * math.pi * i / 90), rr * math.sin(ph + 2 * math.pi * i / 90), z0 + sl * math.sin(2 * math.pi * i / 90)) for i in range(90)], r * .85, m.m, 4, True).parent = e
    return e, m.m, pts
TEAL, RED, GOLD, VIO, CREAM, GRN = (.012, .26, .34), (.46, .018, .022), (.70, .33, .025), (.17, .035, .36), (.66, .56, .38), (.035, .24, .055)
S = 1.155; Z = TOP
spool(TEAL, (-S, 0, Z), .3, 1); e, tm, pts = spool(RED, (0, -.05, Z), 1.2, 2); spool(GOLD, (S, 0, Z), 2.1, 3)
spool(VIO, (-S / 2, .02, 3 * Z), .9, 4); spool(CREAM, (S / 2, -.02, 3 * Z), 2.6, 5)
spool(TEAL, (0, 0, 5 * Z), 1.7, 6)
# the loose end of the red thread, across the table
tail = [(.46 * math.cos(a), -.05 + .46 * math.sin(a), .30) for a in (-1.9, -1.8, -1.7)]
for i in range(70):
    t = i / 69; tail.append((-.06 + 1.55 * t - .25 * math.sin(t * 5), -.52 - .25 * math.sin(t * 1.6) - .55 * t - .20 * math.sin(t * 7.5), max(.022, .30 * (1 - t * 4) ** 3 if t < .25 else .022)))
tube('tail', tail, .021, tm, 5)
# gold coins
def coin(loc, rot):
    prof = [(0, .020), (.15, .020), (.155, .030), (.165, .030), (.17, .020), (.205, .020), (.212, .034), (.235, .034), (.245, .024), (.245, -.024), (.235, -.034), (.212, -.034), (.205, -.02), (0, -.02)]
    o = lathe('coin', prof, coin_m, 72); o.location = loc; o.rotation_euler = rot
    s = text('stamp', 'G', .2, .006, .005, coin_m, 'C:/Windows/Fonts/georgiab.ttf'); s.parent = o; s.location = (0, 0, .024)
def stack(x, y, n, seed):
    rnd = random.Random(seed)
    for i in range(n): coin((x + rnd.uniform(-.025, .025), y + rnd.uniform(-.025, .025), .034 + i * .068), (0, 0, rnd.uniform(0, 6)))
stack(-1.36, -1.06, 5, 1); stack(-.82, -1.34, 3, 2); stack(1.52, -.98, 4, 3); coin((-1.72, -1.52, .034), (0, 0, .4)); coin((-.30, -1.52, .034), (0, 0, 1.9)); coin((1.06, -1.50, .034), (0, 0, .2)); coin((-1.03, -.98, .25), (math.radians(66), 0, .5)); coin((1.94, -1.34, .034), (0, 0, 1.1))
table(0.)
backdrop((.095, .036, .010), (.007, .003, .002)); bokeh([(1., .42, .10), (1., .60, .24), (1., .28, .06)], 46, 9)
light('AREA', (-5.2, -4.4, 6.8), (0, 0, 1.6), 600, (1., .84, .64), 1.4); light('AREA', (5.2, 2.6, 4.6), (0, 0, 1.8), 620, (.42, .68, 1.), 1.3); light('AREA', (-4.6, 3.4, 4.2), (0, 0, 2), 420, (1., .62, .30), 1.2)
light('AREA', (1.5, -7, 1.2), (0, 0, 1.5), 40, (1., .86, .7), 3)
if MODE == 'logo':
    camera((-1.5, -9.6, 3.9), (.02, -.25, 1.64), 73, (0, -.5, 1.8), .9); render(HERE + '/out/spools_logo.png', 1024, 1024, env=.14, exposure=.2)
else:
    camera((-1.2, -12.2, 3.5), (2.05, 0, 1.72), 50, (0, -.5, 1.8), .9); render(HERE + '/out/spools_feature.png', 2560, 1440, env=.14, exposure=.15)
