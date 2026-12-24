"""Original hard-surface models: weapons, character gear and station props.
Authored in Godot space (x right, y up, -z forward). blender -b -P hardsurface.py -- <output folder>"""
import bpy, bmesh, sys, math
from mathutils import Matrix, Vector, Euler
OUT = sys.argv[sys.argv.index('--') + 1]
PAL = {'paint': (.82, .84, .87), 'accent': (.9, .4, .1), 'metal': (.13, .14, .16), 'steel': (.55, .57, .6), 'rubber': (.04, .04, .045), 'glow': (.3, .9, 1), 'glass': (.25, .4, .5), 'dark': (.07, .075, .09), 'screen': (.1, .3, .5)}
TO_B = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))

class Model:
    def __init__(s, name): s.name = name; s.bm = bmesh.new(); s.mats = []
    def _add(s, bm, mat, pos=(0, 0, 0), rot=(0, 0, 0), bev=0., seg=2):
        if bev > 0:
            bm.normal_update()
            ed = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > .6]
            bmesh.ops.bevel(bm, geom=ed, offset=bev, segments=seg, profile=.6, affect='EDGES', clamp_overlap=True)
        bm.transform(Matrix.Translation(pos) @ Euler([math.radians(a) for a in rot]).to_matrix().to_4x4())
        if mat not in s.mats: s.mats.append(mat)
        for f in bm.faces: f.material_index = s.mats.index(mat); f.smooth = True
        me = bpy.data.meshes.new('t'); bm.to_mesh(me); bm.free(); s.bm.from_mesh(me); bpy.data.meshes.remove(me)
    def box(s, size, pos, mat='paint', bev=.006, rot=(0, 0, 0), seg=2):
        bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1); bm.transform(Matrix.Diagonal((*size, 1)))
        s._add(bm, mat, pos, rot, min(bev, min(size) * .45), seg)
    def cyl(s, r, l, pos, mat='metal', axis='z', r2=None, n=20, bev=.003, rot=None):
        bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=n, radius1=r, radius2=r if r2 is None else r2, depth=l)
        # cone axis is z; r is the back (+z) end once oriented along -z
        base = {'z': (180, 0, 0), 'y': (-90, 0, 0), 'x': (0, 90, 0)}[axis]
        bm.transform(Euler([math.radians(a) for a in base]).to_matrix().to_4x4())
        s._add(bm, mat, pos, rot or (0, 0, 0), min(bev, r * .4, l * .4))
    def tube(s, r, ri, l, pos, mat='metal', n=20, axis='z'):
        bm = bmesh.new(); rings = []
        for rad, z in ((ri, -l / 2), (r, -l / 2), (r, l / 2), (ri, l / 2)):
            rings.append([bm.verts.new((math.cos(i * math.tau / n) * rad, math.sin(i * math.tau / n) * rad, z)) for i in range(n)])
        for k in range(4):
            a, b = rings[k], rings[(k + 1) % 4]
            for i in range(n): bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        s._add(bm, mat, pos, {'z': (0, 0, 0), 'y': (90, 0, 0), 'x': (0, 90, 0)}[axis], .002, 1)
    def poly(s, pts, w, mat='paint', x=0., bev=.006, seg=2, pos=(0, 0, 0), rot=(0, 0, 0)):
        """Side profile: pts are (z, y), extruded across x."""
        bm = bmesh.new()
        a = [bm.verts.new((-w / 2, y, z)) for z, y in pts]; b = [bm.verts.new((w / 2, y, z)) for z, y in pts]
        n = len(pts); bm.faces.new(a); bm.faces.new(b[::-1])
        for i in range(n): bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        s._add(bm, mat, (pos[0] + x, pos[1], pos[2]), rot, min(bev, w * .45), seg)
    def both(s, fn):
        for k in (-1, 1): fn(k)
    def rail(s, z0, z1, y, w=.022):
        s.box((w, .008, abs(z1 - z0)), (0, y, (z0 + z1) / 2), 'metal', .002)
        n = int(abs(z1 - z0) / .02)
        for i in range(n): s.box((w + .006, .007, .010), (0, y + .006, min(z0, z1) + .01 + i * .02), 'metal', .0015, seg=1)
    def grip(s, z=0., y=0., mat='rubber', lean=14):
        s.poly([(-.022, .05), (.026, .05), (.032, -.03), (.040, -.075), (-.004, -.082), (-.016, -.02)], .034, mat, bev=.009, seg=3, pos=(0, y, z))
        for i in range(4): s.box((.037, .004, .030), (0, y - .005 - i * .016, z + .010 + i * .003), 'metal', .001, (lean, 0, 0), 1)
        s.poly([(-.085, .032), (-.020, .032), (-.020, .025), (-.034, .004), (-.072, .004), (-.085, .018)], .012, 'metal', bev=.003, pos=(0, y, z))
        s.poly([(-.070, .026), (-.030, .026), (-.040, .011), (-.066, .011)], .0125, 'dark', bev=.001, pos=(0, y, z))
        s.box((.007, .022, .007), (0, y + .020, z - .040), 'steel', .002, (-18, 0, 0))
    def bolts(s, pts, x, r=.005):
        for z, y in pts:
            for k in (-1, 1): s.cyl(r, .004, (x * k, y, z), 'steel', 'x', n=6, bev=.001)
    def vents(s, z0, n, step, y, x, h=.022, l=.010, mat='dark', rot=20):
        for i in range(n):
            for k in (-1, 1): s.box((.004, h, l), (x * k, y, z0 + i * step), mat, .001, (rot, 0, 0), 1)
    def save(s):
        me = bpy.data.meshes.new(s.name); s.bm.transform(TO_B); s.bm.to_mesh(me); s.bm.free()
        me.set_sharp_from_angle(angle=math.radians(38))
        for m in s.mats:
            mt = bpy.data.materials.get(m) or bpy.data.materials.new(m); mt.use_nodes = True
            mt.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (*PAL[m], 1); me.materials.append(mt)
        o = bpy.data.objects.new(s.name, me); bpy.context.collection.objects.link(o)
        bpy.ops.object.select_all(action='DESELECT'); o.select_set(True)
        bpy.ops.export_scene.gltf(filepath=f'{OUT}/{s.name}.glb', export_format='GLB', use_selection=True, export_animations=False, export_texcoords=False)
        print('MODEL', s.name, len(me.polygons)); o.select_set(False)

bpy.ops.wm.read_factory_settings(use_empty=True)

# ------------------------------------------------------------------ weapons (grip at the origin)
m = Model('w_plasma')
m.cyl(.015, .20, (0, 0, .03), 'rubber', n=14)
for i in range(7): m.cyl(.0172, .008, (0, 0, -.045 + i * .024), 'metal', n=14)
m.poly([(.125, .016), (.165, .024), (.18, 0), (.165, -.024), (.125, -.016)], .030, 'paint')
m.cyl(.008, .034, (0, 0, .15), 'glow', 'x', n=12)
m.poly([(-.065, .026), (-.10, .085), (-.145, .098), (-.15, .040), (-.21, .034), (-.21, -.034), (-.15, -.040), (-.135, -.080), (-.10, -.064), (-.065, -.026)], .038, 'paint', bev=.008)
m.poly([(-.085, .018), (-.19, .022), (-.19, -.022), (-.085, -.018)], .046, 'metal')
m.box((.050, .010, .07), (0, 0, -.135), 'glow', .003)
m.bolts([(-.105, .052), (-.105, -.046)], .020)
m.poly([(-.20, .024), (-1.02, .021), (-1.13, -.018), (-.20, -.024)], .013, 'steel', bev=.004)                       # spine
m.poly([(-.21, -.020), (-1.10, -.017), (-1.20, -.034), (-1.02, -.056), (-.24, -.050)], .010, 'glow', bev=.004)      # plasma edge
m.poly([(-.21, .021), (-.98, .019), (-1.0, .034), (-.70, .046), (-.24, .044)], .009, 'paint', bev=.003)
for i in range(5): m.box((.016, .010, .05), (0, .012, -.32 - i * .13), 'metal', .002)
m.save()

m = Model('w_counter')
m.cyl(.016, .22, (0, 0, .04), 'rubber', n=14)
for i in range(8): m.cyl(.0182, .008, (0, 0, -.045 + i * .024), 'metal', n=14)
m.cyl(.026, .04, (0, 0, .165), 'steel', r2=.018); m.cyl(.012, .044, (0, 0, .170), 'glow')
m.poly([(-.07, .03), (-.075, .13), (-.12, .15), (-.20, .11), (-.20, -.11), (-.12, -.15), (-.075, -.13), (-.07, -.03)], .046, 'paint', bev=.012)
m.poly([(-.095, .09), (-.13, .115), (-.175, .09), (-.175, -.09), (-.13, -.115), (-.095, -.09)], .054, 'accent', bev=.006)
m.cyl(.034, .062, (0, 0, -.14), 'metal', 'x'); m.cyl(.022, .068, (0, 0, -.14), 'glow', 'x')
m.poly([(-.19, .085), (-.90, .072), (-1.12, -.02), (-.95, -.078), (-.19, -.085)], .018, 'steel', bev=.007, seg=2)   # broad blade
m.poly([(-.22, .045), (-.80, .036), (-.86, 0), (-.80, -.036), (-.22, -.045)], .026, 'metal', bev=.005)
m.poly([(-.25, .012), (-.78, .010), (-.78, -.010), (-.25, -.012)], .030, 'glow', bev=.003)
m.poly([(-.20, -.080), (-.95, -.074), (-1.10, -.022), (-1.13, -.030), (-.97, -.094), (-.20, -.100)], .007, 'glow', bev=.002)
for i in range(4): m.box((.028, .050, .012), (0, 0, -.30 - i * .14), 'paint', .003)
m.save()

m = Model('w_bat')
m.cyl(.0155, .30, (0, 0, .0), 'rubber', n=16)
for i in range(11): m.cyl(.0172, .007, (0, 0, -.13 + i * .025), 'metal', n=16)
m.cyl(.028, .022, (0, 0, .16), 'steel', n=20, bev=.006)
m.cyl(.018, .12, (0, 0, -.21), 'steel', r2=.030); m.cyl(.038, .03, (0, 0, -.275), 'accent', bev=.006)
m.cyl(.036, .56, (0, 0, -.56), 'paint', r2=.056, n=24, bev=.008)
for i in range(4): m.tube(.050 + i * .0045, .03, .022, (0, 0, -.36 - i * .135), 'metal', 24)
for a in range(6):
    t = a * math.tau / 6; m.box((.010, .010, .36), (math.cos(t) * .048, math.sin(t) * .048, -.60), 'glow', .003, (0, 0, math.degrees(t)))
m.cyl(.060, .05, (0, 0, -.86), 'accent', r2=.054, n=24, bev=.010); m.cyl(.040, .018, (0, 0, -.892), 'metal', n=24); m.cyl(.022, .024, (0, 0, -.896), 'glow', n=16)
for a in range(6):
    t = (a + .5) * math.tau / 6; m.box((.016, .024, .10), (math.cos(t) * .060, math.sin(t) * .060, -.80), 'steel', .004, (0, 0, math.degrees(t)))
m.save()

m = Model('w_smg')
m.grip()
m.poly([(.10, .055), (.10, .105), (.06, .122), (-.20, .122), (-.245, .100), (-.245, .058), (-.10, .046), (.04, .044)], .050, 'paint', bev=.010, seg=3)
m.poly([(.05, .075), (.05, .100), (-.13, .100), (-.15, .075)], .055, 'metal', bev=.004)
m.poly([(-.085, .050), (-.135, .050), (-.150, -.115), (-.105, -.125)], .028, 'metal', bev=.006)                    # magazine
for i in range(5): m.box((.031, .004, .036), (0, .015 - i * .024, -.112 - i * .003), 'dark', .001, (6, 0, 0), 1)
m.poly([(-.15, .052), (-.205, .052), (-.225, -.035), (-.185, -.045)], .030, 'rubber', bev=.008)                      # foregrip
m.cyl(.015, .11, (0, .084, -.29), 'metal'); m.tube(.022, .010, .075, (0, .084, -.355), 'dark'); m.tube(.0235, .010, .008, (0, .084, -.33), 'steel')
m.rail(.05, -.20, .126); m.box((.030, .032, .055), (0, .152, -.03), 'metal', .006); m.cyl(.011, .058, (0, .154, -.03), 'glass')
m.poly([(.10, .100), (.10, .066), (.215, .060), (.235, .030), (.245, .030), (.245, .112), (.225, .112)], .020, 'metal', bev=.005)   # stock
m.box((.054, .008, .20), (0, .062, -.09), 'glow', .002); m.vents(-.215, 3, .022, .088, .0255); m.bolts([(.075, .085), (-.175, .108)], .026)
m.box((.012, .010, .030), (.030, .108, -.02), 'steel', .002)
m.save()

m = Model('w_revolver')
m.grip(.01, 0, 'accent')
m.poly([(.060, .050), (.052, .112), (.02, .128), (-.07, .128), (-.085, .112), (-.085, .040), (-.02, .034)], .036, 'paint', bev=.008)
m.poly([(.050, .108), (.085, .135), (.098, .128), (.070, .092)], .012, 'steel', bev=.003)                             # hammer
m.cyl(.040, .085, (0, .082, -.115), 'steel', n=28, bev=.005)
for a in range(7):
    t = a * math.tau / 7; m.cyl(.0095, .088, (math.cos(t) * .026, .082 + math.sin(t) * .026, -.115), 'dark', n=10); m.box((.012, .006, .055), (math.cos(t + .45) * .040, .082 + math.sin(t + .45) * .040, -.125), 'metal', .002, (0, 0, math.degrees(t + .45) + 90))
m.poly([(-.155, .046), (-.155, .150), (-.18, .156), (-.40, .150), (-.415, .135), (-.415, .062), (-.38, .048)], .038, 'paint', bev=.009, seg=3)
for k in (-1, 1):
    for y in (.082, .124): m.tube(.0125, .0075, .05, (.0 + .0 * k, y, -.428), 'dark')
m.poly([(-.17, .150), (-.40, .146), (-.40, .158), (-.17, .164)], .020, 'metal', bev=.003); m.box((.005, .014, .012), (0, .168, -.385), 'glow', .001)
m.vents(-.35, 6, .030, .100, .0195, .034, .012); m.box((.041, .008, .17), (0, .058, -.27), 'glow', .002); m.bolts([(-.165, .066), (-.395, .072), (.03, .070)], .019)
m.box((.040, .026, .028), (0, .139, -.05), 'metal', .005)
m.save()

m = Model('w_semi')
m.grip()
m.poly([(.09, .046), (.10, .100), (.07, .118), (-.26, .118), (-.29, .100), (-.29, .052), (-.06, .044)], .046, 'paint', bev=.009, seg=3)
m.poly([(.09, .108), (.09, .070), (.20, .056), (.32, .010), (.345, .010), (.345, .118), (.31, .122)], .034, 'paint', bev=.008)
m.poly([(.14, .092), (.14, .078), (.27, .052), (.29, .092)], .040, 'dark', bev=.004); m.box((.040, .118, .018), (0, .064, .352), 'rubber', .006)
m.poly([(-.10, .048), (-.155, .048), (-.185, -.085), (-.130, -.098)], .026, 'metal', bev=.006); m.box((.030, .012, .062), (0, -.092, -.158), 'accent', .004, (13, 0, 0))
m.poly([(-.28, .054), (-.28, .112), (-.58, .104), (-.60, .092), (-.60, .066), (-.56, .056)], .040, 'metal', bev=.007)
m.vents(-.56, 9, .030, .083, .0205, .026, .011); m.cyl(.0105, .30, (0, .084, -.72), 'steel'); m.tube(.018, .008, .085, (0, .084, -.885), 'dark')
for i in range(3): m.box((.040, .006, .010), (0, .084, -.862 - i * .022), 'steel', .001)
m.rail(.05, -.27, .122); m.cyl(.021, .17, (0, .172, -.08), 'metal', n=22); m.cyl(.021, .055, (0, .172, -.19), 'metal', r2=.029, n=22); m.cyl(.0255, .006, (0, .172, -.217), 'glass', n=22); m.cyl(.0225, .03, (0, .172, .012), 'rubber', n=22)
for z in (-.035, -.125): m.box((.028, .030, .020), (0, .140, z), 'metal', .004); m.tube(.0245, .020, .018, (0, .172, z), 'steel', 22)
m.cyl(.010, .020, (0, .198, -.08), 'steel', 'y'); m.box((.050, .008, .22), (0, .064, -.14), 'glow', .002); m.bolts([(.07, .075), (-.265, .098), (.125, .098)], .0235)
m.poly([(-.42, .056), (-.44, .056), (-.50, -.05), (-.48, -.055)], .010, 'metal', x=.018, bev=.003); m.poly([(-.42, .056), (-.44, .056), (-.50, -.05), (-.48, -.055)], .010, 'metal', x=-.018, bev=.003)
m.save()

m = Model('w_hmg')
m.grip(.02, .01)
m.poly([(.20, .02), (.22, .10), (.17, .150), (-.20, .150), (-.25, .110), (-.25, .010), (-.18, -.030), (.02, -.020), (.10, .015)], .130, 'paint', bev=.018, seg=3)
m.poly([(.15, .055), (.15, .115), (-.16, .115), (-.18, .055)], .142, 'metal', bev=.006); m.box((.146, .010, .26), (0, .085, -.02), 'glow', .003)
m.cyl(.085, .13, (.0, -.075, -.10), 'metal', 'x', n=28, bev=.010); m.cyl(.060, .145, (0, -.075, -.10), 'accent', 'x', n=28, bev=.006); m.cyl(.020, .155, (0, -.075, -.10), 'steel', 'x', n=6)
m.cyl(.078, .05, (0, .060, -.275), 'metal', n=28, bev=.008); m.cyl(.060, .03, (0, .060, -.312), 'steel', n=28)
for a in range(6):
    t = a * math.tau / 6; m.tube(.0165, .0095, .56, (math.cos(t) * .042, .060 + math.sin(t) * .042, -.58), 'metal', 12)
for z, r in ((-.45, .066), (-.66, .066), (-.835, .068)): m.cyl(r, .020, (0, .060, z), 'steel' if z > -.8 else 'dark', n=28, bev=.004)
m.cyl(.012, .52, (0, .060, -.58), 'dark')
m.poly([(-.12, .148), (-.10, .205), (.06, .205), (.08, .148), (.055, .148), (.042, .185), (-.085, .185), (-.098, .148)], .024, 'rubber', bev=.007)   # carry handle
m.poly([(.20, .100), (.20, .035), (.30, .020), (.32, .020), (.32, .120), (.30, .120)], .060, 'metal', bev=.010); m.vents(-.23, 5, .026, .030, .0655, .05, .011); m.bolts([(.17, .125), (-.19, .130), (-.19, -.005), (.05, .005)], .066, .007)
m.save()

m = Model('w_rail')
m.grip()
m.poly([(.16, .040), (.18, .105), (.14, .130), (-.22, .130), (-.28, .108), (-.28, .044), (-.04, .036)], .064, 'paint', bev=.012, seg=3)
m.poly([(.14, .115), (.14, .058), (.24, .044), (.36, -.005), (.385, -.005), (.385, .120), (.35, .128)], .042, 'paint', bev=.010); m.poly([(.19, .098), (.20, .070), (.31, .032), (.33, .098)], .048, 'dark', bev=.004); m.box((.050, .130, .020), (0, .058, .392), 'rubber', .007)
for y, h in ((.118, .030), (.044, .030)):                                                                               # twin accelerator rails
    m.poly([(-.24, y - h / 2), (-.24, y + h / 2), (-1.12, y + h / 2 - .006), (-1.18, y), (-1.12, y - h / 2)], .044, 'paint' if y > .1 else 'metal', bev=.006)
    m.box((.030, .006, .84), (0, y + (-.017 if y > .1 else .017), -.68), 'steel', .001)
m.cyl(.0095, .86, (0, .081, -.69), 'glow', n=14)
for i in range(6): m.poly([(-.36 - i * .15, .148), (-.40 - i * .15, .148), (-.41 - i * .15, .014), (-.35 - i * .15, .014)], .058, 'metal', bev=.006); m.box((.062, .012, .022), (0, .081, -.38 - i * .15), 'accent', .003)
m.poly([(-.06, .040), (-.15, .040), (-.16, -.045), (-.055, -.055)], .044, 'metal', bev=.008); m.box((.048, .010, .06), (0, -.010, -.105), 'glow', .002)
m.rail(.06, -.20, .134); m.cyl(.026, .22, (0, .190, -.05), 'metal', n=24); m.cyl(.026, .07, (0, .190, -.19), 'metal', r2=.037, n=24); m.cyl(.033, .006, (0, .190, -.226), 'glass', n=24); m.cyl(.028, .035, (0, .190, .07), 'rubber', n=24)
for z in (.01, -.11): m.box((.032, .032, .024), (0, .155, z), 'metal', .005)
m.cyl(.012, .03, (.030, .190, -.05), 'steel', 'x'); m.vents(.0, 5, .024, .095, .0325, .034, .010); m.bolts([(.145, .110), (-.255, .095), (-.255, .058)], .0325, .006)
m.save()

m = Model('w_cannon')
m.grip(.02, .0)
m.cyl(.082, .62, (0, .070, -.16), 'paint', n=32, bev=.012); m.cyl(.088, .16, (0, .070, .10), 'metal', n=32, bev=.010); m.cyl(.082, .07, (0, .070, .215), 'dark', r2=.092, n=32); m.tube(.098, .070, .12, (0, .070, -.50), 'accent', 32); m.tube(.086, .062, .05, (0, .070, -.58), 'metal', 32)
m.cyl(.063, .02, (0, .070, -.545), 'dark', n=32); m.tube(.068, .056, .012, (0, .070, -.602), 'glow', 32)
m.cyl(.075, .12, (0, -.035, -.20), 'metal', n=30, bev=.010)
for a in range(5):
    t = a * math.tau / 5 + .3; m.cyl(.021, .126, (math.cos(t) * .044, -.035 + math.sin(t) * .044, -.20), 'accent', n=14); m.cyl(.010, .130, (math.cos(t) * .044, -.035 + math.sin(t) * .044, -.20), 'steel', n=6)
m.poly([(-.30, .0), (-.36, .0), (-.38, -.10), (-.33, -.11)], .036, 'rubber', bev=.010)
for k in (-1, 1): m.poly([(.02, .040), (.0, .110), (-.38, .110), (-.41, .040)], .014, 'metal', x=.080 * k, bev=.005); m.box((.012, .010, .26), (.089 * k, .075, -.20), 'glow', .003)
m.poly([(.0, .145), (-.02, .195), (-.12, .195), (-.14, .145)], .034, 'metal', bev=.006); m.box((.026, .026, .006), (0, .178, -.128), 'glass', .002); m.box((.030, .030, .20), (0, .152, -.28), 'metal', .006)
m.bolts([(-.03, .056), (-.03, .096), (-.36, .056), (-.36, .096)], .089, .007)
m.save()

m = Model('w_sentry')  # folded turret carried by its handle
m.poly([(-.06, .012), (-.05, .035), (.05, .035), (.06, .012), (.045, .012), (.038, .022), (-.038, .022), (-.045, .012)], .026, 'rubber', bev=.005)
m.poly([(-.15, -.02), (-.13, .012), (.13, .012), (.15, -.02), (.15, -.16), (.12, -.19), (-.12, -.19), (-.15, -.16)], .17, 'paint', bev=.016, seg=3)
m.box((.18, .030, .20), (0, -.09, 0), 'metal', .006); m.box((.184, .010, .16), (0, -.09, 0), 'glow', .002)
for k in (-1, 1): m.cyl(.018, .30, (.045 * k, -.045, -.10), 'metal'); m.tube(.022, .012, .04, (.045 * k, -.045, -.25), 'dark')
m.bolts([(-.12, -.02), (.12, -.02), (.12, -.15), (-.12, -.15)], .086, .007)
m.save()

# ------------------------------------------------------------------ deployed sentry
m = Model('sentry_base')
for i in range(3):
    a = i * 120
    r = Matrix.Rotation(math.radians(a), 4, 'Y')
    p = lambda v: tuple(r @ Vector(v))
    m.box((.065, .055, .29), p((0, .325, .17)), 'paint', .012, (6, a, 0)); m.box((.050, .31, .055), p((0, .165, .325)), 'metal', .010, (-11, a, 0)); m.box((.065, .12, .070), p((0, .20, .318)), 'paint', .012, (-11, a, 0)); m.box((.12, .028, .15), p((0, .014, .355)), 'rubber', .006, (0, a, 0)); m.cyl(.030, .080, p((0, .310, .300)), 'steel', 'x', n=16, rot=(0, a, 0))
m.cyl(.085, .09, (0, .33, 0), 'metal', 'y', n=28, bev=.010); m.cyl(.055, .30, (0, .50, 0), 'steel', 'y', n=24); m.cyl(.105, .05, (0, .62, 0), 'paint', 'y', n=28, bev=.010); m.tube(.110, .09, .012, (0, .60, 0), 'glow', 28, 'y')
m.save()
m = Model('sentry_head')
m.poly([(.20, -.02), (.22, .07), (.15, .15), (-.12, .15), (-.22, .09), (-.22, -.03), (-.12, -.07), (.12, -.07)], .20, 'paint', bev=.020, seg=3)
for k in (-1, 1): m.box((.07, .13, .30), (.145 * k, .03, .0), 'metal', .012); m.box((.012, .012, .24), (.183 * k, .05, 0), 'glow', .003); m.cyl(.024, .34, (.145 * k, .03, -.28), 'metal'); m.tube(.031, .016, .09, (.145 * k, .03, -.44), 'dark'); m.box((.06, .10, .12), (.145 * k, .03, .19), 'accent', .010)
m.cyl(.045, .03, (0, .045, -.225), 'dark', n=26); m.cyl(.032, .036, (0, .045, -.228), 'glow', n=26); m.box((.10, .03, .16), (0, .165, .02), 'metal', .008); m.cyl(.006, .16, (.05, .24, .09), 'steel', 'y')
m.save()

# ------------------------------------------------------------------ worn gear (origin = bone)
m = Model('g_pack')  # thruster pack, behind the chest
m.poly([(.0, -.10), (.0, .12), (.05, .15), (.10, .12), (.115, .0), (.09, -.11), (.04, -.13)], .16, 'paint', bev=.018, seg=3); m.box((.10, .16, .02), (0, .01, .112), 'metal', .008); m.box((.012, .13, .024), (0, .01, .118), 'glow', .003)
for k in (-1, 1):
    m.cyl(.040, .20, (.105 * k, .0, .055), 'metal', 'y', n=24, bev=.010); m.cyl(.043, .05, (.105 * k, .06, .055), 'accent', 'y', n=24, bev=.008); m.cyl(.032, .05, (.105 * k, -.125, .055), 'steel', 'y', r2=.040, n=24); m.cyl(.026, .012, (.105 * k, -.150, .055), 'glow', 'y', n=20); m.cyl(.024, .03, (.105 * k, .112, .055), 'dark', 'y', n=20)
    m.poly([(.03, .12), (.05, .17), (.10, .20), (.085, .12)], .016, 'accent', x=.055 * k, bev=.004)
m.save()
m = Model('g_gauntlet')  # forearm guard, along -y, +x outward
m.poly([(-.045, -.03), (-.05, -.10), (-.040, -.215), (.040, -.215), (.05, -.10), (.045, -.03)], .022, 'paint', x=.048, bev=.009, seg=3); m.poly([(-.022, -.05), (-.026, -.11), (-.018, -.19), (.018, -.19), (.026, -.11), (.022, -.05)], .014, 'metal', x=.060, bev=.004); m.box((.010, .10, .010), (.0675, -.12, 0), 'glow', .003)
for y in (-.06, -.18): m.tube(.050, .043, .020, (0, y, 0), 'rubber', 20, 'y')
m.save()
m = Model('g_shoulder')
m.poly([(-.062, .045), (-.045, .075), (.045, .075), (.062, .045), (.055, -.05), (.03, -.075), (-.03, -.075), (-.055, -.05)], .024, 'paint', x=.066, bev=.010, seg=3, rot=(0, 0, 6)); m.poly([(-.040, .035), (.040, .035), (.034, -.040), (-.034, -.040)], .012, 'accent', x=.081, bev=.004, rot=(0, 0, 6)); m.tube(.066, .058, .018, (0, -.045, 0), 'rubber', 22, 'y')
m.save()
m = Model('g_knee')  # shin and knee guard in front (-z)
m.poly([(-.052, .055), (-.075, .035), (-.078, -.02), (-.060, -.05), (-.045, -.04), (-.045, .045)], .082, 'paint', bev=.012, seg=3); m.box((.045, .040, .012), (0, .005, -.078), 'accent', .005); m.poly([(-.050, -.07), (-.068, -.09), (-.060, -.24), (-.046, -.26), (-.038, -.08)], .070, 'metal', bev=.010); m.box((.010, .11, .008), (0, -.165, -.066), 'glow', .002); m.tube(.064, .056, .018, (0, -.01, .004), 'rubber', 22, 'y')
m.save()
m = Model('g_boot')  # armoured sneaker, origin = ankle, sole at -y
m.poly([(.075, -.095), (.080, -.045), (.055, .03), (.050, .075), (-.045, .075), (-.055, .02), (-.120, -.020), (-.175, -.045), (-.190, -.075), (-.185, -.095)], .092, 'paint', bev=.018, seg=3); m.poly([(.085, -.118), (.085, -.090), (-.19, -.088), (-.205, -.100), (-.195, -.118)], .104, 'rubber', bev=.007); m.poly([(.03, .045), (.0, -.02), (-.06, -.035), (-.03, .045)], .100, 'metal', bev=.005); m.box((.106, .008, .12), (0, -.080, .01), 'glow', .002)
m.poly([(-.10, -.012), (-.15, -.036), (-.17, -.060), (-.12, -.055)], .070, 'accent', bev=.006); m.poly([(.062, -.03), (.088, -.02), (.088, -.07), (.075, -.08)], .060, 'accent', bev=.006); m.tube(.060, .050, .022, (0, .07, .0), 'metal', 22, 'y')
m.save()
m = Model('g_belt')
m.tube(1., .90, .20, (0, 0, 0), 'rubber', 36, 'y'); m.box((.42, .26, .16), (0, 0, -1.0), 'steel', .04); m.box((.26, .12, .18), (0, 0, -1.02), 'accent', .03)
for a in (60, 120, 240, 300, 160, 200): m.box((.34, .34, .20), (math.sin(math.radians(a)) * 1.03, -.06, -math.cos(math.radians(a)) * 1.03), 'metal', .05, (0, -a, 0))
m.save()
m = Model('g_headset')
for k in (-1, 1): m.cyl(.040, .026, (.086 * k, 0, 0), 'paint', 'x', n=28, bev=.007); m.cyl(.028, .032, (.090 * k, 0, 0), 'metal', 'x', n=26, bev=.004); m.tube(.0225, .017, .036, (.090 * k, 0, 0), 'glow', 26, 'x'); m.tube(.040, .026, .018, (.068 * k, 0, 0), 'rubber', 26, 'x')
for i in range(15):
    a = math.pi * (i + .5) / 15; m.box((.022, .018, .026), (math.cos(a) * .096, math.sin(a) * .118, 0), 'paint' if i not in (4, 10) else 'accent', .004, (0, 0, math.degrees(a) - 90))
m.cyl(.0035, .09, (-.075, -.030, -.045), 'metal', rot=(0, -20, 0), n=8); m.box((.012, .012, .020), (-.056, -.032, -.092), 'rubber', .004)
m.save()

# ------------------------------------------------------------------ station props
m = Model('p_train')   # 30 m maglev, doors at z = -10, 0, 10; collision is built in Godot
def ring(m, z, w=.16):
    for k in (-1, 1): m.poly([(z - w / 2, 0), (z - w / 2, 3.35), (z + w / 2, 3.35), (z + w / 2, 0)], .24, 'metal', x=2.1 * k, bev=.02)
for z in (-14.9, -11.5, -8.5, -1.5, 1.5, 8.5, 11.5, 14.9): ring(m, z)
for k in (-1, 1):
    for z, l in ((-13.2, 3.2), (-5, 6.8), (5, 6.8), (13.2, 3.2)):
        m.box((.16, 1.12, l), (2.12 * k, .60, z), 'paint', .05); m.box((.18, .16, l), (2.13 * k, .92, z), 'accent', .02); m.box((.14, .62, l), (2.12 * k, 2.92, z), 'paint', .05); m.box((.20, .05, l), (2.12 * k, 1.20, z), 'steel', .015); m.box((.20, .05, l), (2.12 * k, 2.58, z), 'steel', .015)
        n = 2 if l > 5 else 1
        for i in range(n + 1): m.box((.14, 1.35, .10), (2.10 * k, 1.88, z - l / 2 + .05 + i * (l - .1) / n), 'metal', .02)
        for i in range(int(l / .8)): m.box((.19, .035, .5), (2.13 * k, .22, z - l / 2 + .5 + i * .8), 'dark', .008)
    for z in (-10, 0, 10):
        m.box((.26, .30, 3.0), (2.10 * k, 3.05, z), 'metal', .03); m.box((.28, .16, 1.5), (2.11 * k, 3.05, z), 'screen', .01); m.box((.24, .06, 2.9), (2.10 * k, .03, z), 'steel', .01)
        for e in (-1, 1): m.box((.10, 2.75, .14), (2.02 * k, 1.45, z + e * 1.42), 'glass', .01)
    m.box((.35, .22, 30), (2.02 * k, 3.50, 0), 'paint', .09, seg=3); m.box((.03, .04, 29.6), (2.205 * k, 3.42, 0), 'glow', .008)
    m.box((.10, .10, 28), (1.35 * k, 2.55, 0), 'steel', .03)
    for i in range(22): m.box((.03, .16, .03), (1.35 * k, 2.42, -13.6 + i * 1.3), 'rubber', .008); m.tube(.05, .036, .02, (1.35 * k, 2.29, -13.6 + i * 1.3), 'accent', 12)
m.box((4.3, .16, 30), (0, 3.60, 0), 'paint', .05); m.box((3.9, .06, 30), (0, 3.36, 0), 'dark', .02)
for i in range(18): m.box((4.0, .035, .06), (0, 3.695, -14.4 + i * 1.7), 'steel', .01)
for i in range(6): m.box((2.2, .05, .30), (0, 3.31, -12.5 + i * 5), 'glow', .01)
m.box((4.1, .05, 30), (0, .015, 0), 'metal', .01)
for k in (-1, 1): m.box((4.3, 3.45, .22), (0, 1.75, 15.05 * k), 'paint', .08)
m.save()
m = Model('p_nose')   # sloped nose; tip at z = +6.4 from the car end, deck follows the ramp
m.poly([(0, 0), (0, 3.52), (.3, 3.50), (6.2, .10), (6.3, 0)], 4.2, 'paint', bev=.09, seg=3); m.poly([(.9, .35), (.9, 2.75), (4.7, .55), (4.7, .35)], 4.28, 'accent', bev=.03); m.poly([(1.1, 0), (1.1, .30), (5.7, .30), (6.0, 0)], 4.34, 'dark', bev=.03)
for k in (-1, 1): m.poly([(1.2, 3.02), (2.3, 2.40), (2.3, 2.34), (1.2, 2.96)], .5, 'glow', x=1.6 * k, bev=.01); m.box((.55, .10, .12), (1.5 * k, .30, 5.86), 'glow', .03, (-30, 0, 0))
m.save()
m = Model('p_pillar')   # 1 x 1 x 1 m footprint, unit height; scaled per use in y only
m.box((.86, 1, .86), (0, .5, 0), 'paint', .03, seg=2)
m.save()
m = Model('p_pillar_trim')
m.box((1.12, .34, 1.12), (0, .17, 0), 'metal', .03); m.box((1.02, .10, 1.02), (0, .40, 0), 'steel', .02)
for a in (0, 90, 180, 270):
    r = Matrix.Rotation(math.radians(a), 4, 'Y'); m.box((.50, .9, .03), tuple(r @ Vector((0, 1.65, .44))), 'metal', .012, (0, a, 0)); m.box((.44, .82, .02), tuple(r @ Vector((0, 1.65, .456))), 'screen', .006, (0, a, 0)); m.box((.05, 1.2, .05), tuple(r @ Vector((.40, 1.7, .40))), 'accent', .012, (0, a, 0))
m.save()
m = Model('p_bench')   # 3.2 x 1.2 x 1 cover: planter-style station barrier with seats
m.poly([(-.42, 0), (-.50, .12), (-.50, .30), (-.30, .46), (-.24, 1.12), (.24, 1.12), (.30, .46), (.50, .30), (.50, .12), (.42, 0)], 3.1, 'paint', bev=.03, seg=3)
for k in (-1, 1): m.box((2.7, .06, .28), (0, .49, .33 * k), 'accent', .02); m.box((2.9, .05, .02), (0, .20, .505 * k), 'glow', .006); m.box((1.4, .34, .02), (0, .84, .262 * k), 'screen', .005, (-6 * k, 0, 0)); m.box((.10, 1.16, 1.06), (1.55 * k, .58, 0), 'metal', .03); m.box((.05, .05, .9), (.0 + .9 * k, .56, 0), 'steel', .01)
m.box((3.2, .07, .56), (0, 1.17, 0), 'steel', .02)
m.save()
m = Model('p_vending')   # 1 wide(x) 2.4 tall 1.6 deep(z); front faces -x
m.box((.92, 2.32, 1.56), (.03, 1.2, 0), 'accent', .05, seg=3); m.box((.10, 1.36, 1.02), (-.45, 1.50, -.20), 'metal', .03); m.box((.04, 1.24, .90), (-.495, 1.50, -.20), 'glass', .01)
for r in range(4):
    m.box((.16, .025, .88), (-.40, .98 + r * .30, -.20), 'steel', .005)
    for i in range(7): m.cyl(.040, .19, (-.42, 1.09 + r * .30, -.55 + i * .118), ['paint', 'accent', 'steel', 'glow'][(r + i) % 4], 'y', n=14, bev=.012)
m.box((.06, .50, .24), (-.46, 1.60, .55), 'dark', .02); m.box((.07, .16, .18), (-.47, 1.72, .55), 'screen', .01); m.box((.07, .05, .16), (-.47, 1.50, .55), 'steel', .01); m.box((.10, .26, 1.0), (-.46, .50, -.20), 'dark', .02); m.box((.12, .03, .92), (-.48, .62, -.20), 'steel', .01); m.box((.94, .10, 1.50), (.03, .05, 0), 'dark', .02); m.box((.05, .10, 1.3), (-.46, 2.26, 0), 'glow', .01)
m.save()
m = Model('p_lamp')
m.poly([(-1.2, .0), (-1.1, .20), (1.1, .20), (1.2, .0), (1.1, -.16), (-1.1, -.16)], .46, 'paint', bev=.05, seg=3); m.box((.34, .05, 2.1), (0, -.18, 0), 'glow', .015)
for i in range(9): m.box((.42, .06, .03), (0, -.19, -.96 + i * .24), 'metal', .005)
for z in (-.8, .8): m.cyl(.06, .16, (0, .26, z), 'metal', 'y', n=16)
m.box((.50, .06, .5), (0, .10, 0), 'accent', .02)
m.save()
m = Model('p_pad')   # hover platform, 1 m tile footprint 4 x 4, top at y = 0
m.poly([(-1.9, 0), (-2.0, -.12), (-1.85, -.36), (-1.2, -.50), (1.2, -.50), (1.85, -.36), (2.0, -.12), (1.9, 0)], 3.7, 'paint', bev=.05, seg=3); m.box((3.3, .02, 3.3), (0, .0, 0), 'metal', .01)
for x in (-1, 1):
    m.box((.12, .12, 3.7), (1.90 * x, -.14, 0), 'accent', .03); m.box((.03, .05, 3.2), (1.965 * x, -.14, 0), 'glow', .01)
    for z in (-1, 1): m.cyl(.42, .22, (1.05 * x, -.56, 1.05 * z), 'metal', 'y', n=28, bev=.03); m.cyl(.32, .08, (1.05 * x, -.68, 1.05 * z), 'steel', 'y', n=28); m.cyl(.24, .04, (1.05 * x, -.72, 1.05 * z), 'glow', 'y', n=28)
m.save()
m = Model('p_rail')   # 2 m railing segment along z, base at y = 0
for z in (-.97, .97): m.box((.06, 1.02, .06), (0, .51, z), 'metal', .012); m.box((.14, .03, .14), (0, .015, z), 'steel', .006)
m.cyl(.028, 2.0, (0, 1.04, 0), 'steel', n=14); m.box((.018, .66, 1.80), (0, .56, 0), 'glass', .005); m.box((.03, .03, 1.86), (0, .20, 0), 'metal', .008); m.box((.03, .03, 1.86), (0, .92, 0), 'metal', .008)
m.save()
m = Model('p_unit')   # 2.2 x 1 x 1.6 roof unit
m.box((2.16, .86, 1.56), (0, .47, 0), 'paint', .05, seg=3); m.box((2.2, .10, 1.6), (0, .05, 0), 'metal', .02)
for x in (-.55, .55): m.cyl(.42, .06, (x, .93, 0), 'metal', 'y', n=30); m.cyl(.36, .03, (x, .955, 0), 'dark', 'y', n=30); m.cyl(.10, .05, (x, .965, 0), 'steel', 'y', n=16); [m.box((.70, .015, .05), (x, .972, 0), 'steel', .003, (0, a, 0)) for a in (0, 45, 90, 135)]
for k in (-1, 1): [m.box((1.5, .04, .03), (0, .24 + i * .10, .785 * k), 'dark', .006) for i in range(5)]
m.save()
m = Model('p_truss')   # 4 m roof truss along x, 1 m tall
for y in (0, 1): [m.box((4, .10, .10), (0, y, z), 'metal', .02) for z in (-.25, .25)]
for i in range(4):
    for z in (-.25, .25): m.box((.07, 1.36, .06), (-1.5 + i, .5, z), 'metal', .012, (0, 0, 42 * (1 if i % 2 else -1)))
    m.box((.06, .06, .5), (-2 + i, 0, 0), 'steel', .012); m.box((.06, .06, .5), (-2 + i, 1, 0), 'steel', .012)
m.save()
m = Model('p_board')   # departure board, 4 x 1.3, faces +z
m.box((4.0, 1.30, .16), (0, 0, 0), 'metal', .04, seg=3); m.box((3.8, 1.10, .02), (0, 0, .085), 'dark', .004); m.box((3.8, .20, .024), (0, .44, .087), 'accent', .004)
for x in (-1.4, 1.4): m.box((.07, .7, .07), (x, .98, 0), 'steel', .015)
m.save()
m = Model('p_panel')   # 4 x 4 wall panel, faces +z, origin centre
m.box((3.92, 3.92, .10), (0, 0, .03), 'paint', .035, seg=2); m.box((3.2, .06, .03), (0, -1.55, .085), 'steel', .008)
for x in (-1, 1): [m.cyl(.035, .02, (1.78 * x, 1.78 * y, .085), 'steel', n=6) for y in (-1, 1)]
m.save()
m = Model('p_panel_vent')
m.box((3.92, 3.92, .10), (0, 0, .03), 'paint', .035); m.box((2.6, 1.7, .05), (0, .5, .09), 'metal', .02)
for i in range(9): m.box((2.4, .06, .06), (0, -.18 + i * .17, .12), 'steel', .012, (28, 0, 0))
m.box((2.6, .10, .06), (0, -.75, .09), 'accent', .02); m.cyl(.06, 3.9, (-1.65, 0, .16), 'steel', 'y', n=14); m.cyl(.06, 3.9, (-1.45, 0, .16), 'metal', 'y', n=14)
for y in (-1.3, 1.3): m.box((.46, .08, .14), (-1.55, y, .13), 'metal', .015)
m.save()
