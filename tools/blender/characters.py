"""Turns CC0 VRoid sample characters into game-ready combat outfits.
blender -b -P characters.py -- <folder with .vrm copies named .glb> <output folder>"""
import bpy, bmesh, sys, json, struct, os
SRC, OUT = sys.argv[sys.argv.index('--') + 1:][:2]
CAST = {  # output: (source, outfit)
    'azur': ('HairSample_Male', 'street'), 'rin': ('HairSample_Female', 'tunic'), 'volk': ('Sakurada_Fumiriya', 'street'),
    'mochi': ('Darkness_Shibu', 'tunic'), 'kestrel': ('Vita', 'suit')}
CANON = [('FaceMouth', 'Mouth'), ('EyeWhite', 'EyeWhite'), ('FaceEyeline', 'Eyeline'), ('FaceEyelash', 'Eyelash'), ('FaceBrow', 'Brow'), ('EyeIris', 'Iris'),
         ('EyeHighlight', 'EyeHighlight'), ('EyeExtra', 'EyeExtra'), ('Face_00_SKIN', 'Face'), ('Body', 'Skin'), ('Tops', 'Top'), ('Bottoms', 'Bottom'),
         ('Shoes', 'Shoes'), ('AccessoryNeck', 'Neck'), ('HairBack', 'Hair'), ('HAIR', 'Hair')]

def blink_index(path):
    b = open(path, 'rb').read(); n = struct.unpack('<I', b[12:16])[0]; j = json.loads(b[20:20 + n])
    for g in j['extensions']['VRM']['blendShapeMaster']['blendShapeGroups']:
        if g.get('presetName') == 'blink' and g['binds']: return g['binds'][0]['index']
    return None

for out, (src, outfit) in CAST.items():
    path = f'{SRC}/{src}.glb'
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
    bone = lambda n: arm.data.bones[n].head_local
    hip, knee, foot, hand = bone('J_Bip_C_Hips').z, bone('J_Bip_R_LowerLeg').z, bone('J_Bip_R_Foot').z, abs(bone('J_Bip_R_Hand').x)
    elbow = abs(bone('J_Bip_R_LowerArm').x)
    meshes = [o for o in bpy.data.objects if o.type == 'MESH' and len(o.data.polygons) > 100]
    for o in [o for o in bpy.data.objects if o.type == 'MESH' and o not in meshes]: bpy.data.objects.remove(o)
    for m in bpy.data.materials:
        base = m.name.split('.')[0]
        for k, v in CANON:
            if k in base:
                m.name = v if v not in bpy.data.materials else v + '_' + base[-2:]
                break
    for o in meshes:
        me = o.data
        if me.shape_keys:
            bi = blink_index(path); keys = me.shape_keys.key_blocks
            keep = keys[bi + 1].name if bi is not None else None
            for k in list(keys)[1:]:
                if k.name != keep: o.shape_key_remove(k)
            if keep: me.shape_keys.key_blocks[keep].name = 'Blink'
        if o.name.startswith('Hair'):
            o.modifiers.new('d', 'DECIMATE').ratio = min(1, 8500 / len(me.polygons))
            o.modifiers.move(len(o.modifiers) - 1, 0)
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier='d')
        if o.name.startswith('Body'):
            slot = {m.name.split('_')[0]: i for i, m in enumerate(me.materials)}
            for n in ('Leggings', 'Boots', 'Gloves'):
                me.materials.append(bpy.data.materials.new(n)); slot[n] = len(me.materials) - 1
            bm = bmesh.new(); bm.from_mesh(me); bm.normal_update()
            if outfit == 'tunic':  # dress becomes a cropped combat tunic with fitted cuffs
                top = [f for f in bm.faces if f.material_index == slot['Top']]
                geo = top + list({e for f in top for e in f.edges}) + list({v for f in top for v in f.verts})
                bmesh.ops.bisect_plane(bm, geom=geo, plane_co=(0, 0, hip - .13), plane_no=(0, 0, 1), dist=1e-5)
                bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index == slot['Top'] and f.calc_center_median().z < hip - .13], context='FACES')
            if outfit != 'suit':  # drop skin hidden under clothing so it cannot poke through when limbs bend
                sh = bone('J_Bip_R_UpperArm').z; sleeve = elbow - .09 if out == 'volk' else hand - .115
                def hidden(c): return hip + .07 < c.z < sh + .16 and abs(c.x) < sleeve and not (abs(c.x) < .085 and c.z > sh + .005)
                bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index == slot['Skin'] and hidden(f.calc_center_median())], context='FACES')
            push = {}
            for f in bm.faces:
                c = f.calc_center_median()
                if f.material_index != slot['Skin']: continue
                if outfit == 'tunic' and c.z < hip + .06 and abs(c.x) < .3:
                    f.material_index = slot['Leggings']; t = .006
                    if c.z < knee - .09: f.material_index = slot['Boots']; t = .013
                elif outfit == 'suit' and c.z < hip + .02 and c.z > knee and abs(c.x) < .3: f.material_index = slot['Leggings']; t = .004
                elif abs(c.x) > hand - .07 and abs(c.x) < hand + .085: f.material_index = slot['Gloves']; t = .0035
                elif abs(c.x) >= hand + .085 and out in ('volk', 'kestrel'): f.material_index = slot['Gloves']; t = .002
                else: continue
                for v in f.verts: push[v] = max(push.get(v, 0), t)
            for v, t in push.items(): v.co += v.normal * t
            bm.to_mesh(me); bm.free()
    for im in bpy.data.images:
        if im.size[0] == 0: continue
        s = 1024 if any(k in im.name for k in ('Face', 'Tops', 'Body', 'HAIR', 'Hair')) else 512
        if im.size[0] > s: im.scale(s, s * im.size[1] // im.size[0])
    for m in bpy.data.materials:  # keep only base colour maps
        if not m.use_nodes: continue
        p = next((n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'), None)
        if p:
            for i in ('Normal', 'Emission Color', 'Roughness', 'Metallic'):
                for l in list(p.inputs[i].links): m.node_tree.links.remove(l)
    bpy.ops.export_scene.gltf(filepath=f'{OUT}/{out}.glb', export_format='GLB', export_animations=False, export_morph_normal=False, export_extras=False)
    print('MADE', out, sum(len(o.data.polygons) for o in meshes), os.path.getsize(f'{OUT}/{out}.glb') // 1024, 'KB', {m.name for o in meshes for m in o.data.materials})
