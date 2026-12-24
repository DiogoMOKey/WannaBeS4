class_name Rig
extends Node3D
## Drives a skinned anime character from fighter state. Poses are procedural: joint eulers (degrees) go through a small
## FK chain in a "limbs hanging down" space, then onto the real skeleton. +X swings a limb forward; spine -X leans forward.
var f: Fighter
var cur := {}                      # joint -> current euler degrees
var skel: Skeleton3D
var sc := 1.0
var off := {}                      # joint -> offset from its parent, in metres
var q := {}                        # joint -> rotation in rig space
var pos := {}                      # joint -> position in rig space
var drive := []                    # [bone, joint, base, parent-side, self-side, ancestor joint, ancestor base]
var hip_bone := -1
var hip_inv := Transform3D()
var ankle := .1
var pivot_y := .95
var mats: Array[ShaderMaterial] = []
var meshes: Array[GeometryInstance3D] = []
var face_m: MeshInstance3D
var gear: Array = []               # [node, joint, offset]
var wnode: Node3D
var flash := 0.0
var ph := 0.0
var atk := ""
var atk_t := 0.0
var atk_len := 1.0
var kick_n := ""
var kick_t := 9.0
var recoil_t := 0.0
var wings: Array[Node3D] = []
var back: Node3D
var trail_on := false
var trail_m: MeshInstance3D
var trail_pts: Array = []
var trail_mat: ShaderMaterial
var t_all := 0.0
var step_i := 0
var last_cloak := 0.0
var was_metal := false
var blink_t := 2.0
const JOINTS := ["pivot", "hips", "spine", "chest", "neck", "head", "armR", "foreR", "handR", "armL", "foreL", "handL", "legR", "shinR", "footR", "legL", "shinL", "footL"]
const PARENT := {hips = "pivot", spine = "hips", chest = "spine", neck = "chest", head = "neck", armR = "chest", foreR = "armR", handR = "foreR", armL = "chest", foreL = "armL", handL = "foreL",
	legR = "hips", shinR = "legR", footR = "shinR", legL = "hips", shinL = "legL", footL = "shinL"}
const BONES := {hips = "J_Bip_C_Hips", spine = "J_Bip_C_Spine", chest = "J_Bip_C_Chest", neck = "J_Bip_C_Neck", head = "J_Bip_C_Head",
	armR = "J_Bip_R_UpperArm", foreR = "J_Bip_R_LowerArm", handR = "J_Bip_R_Hand", armL = "J_Bip_L_UpperArm", foreL = "J_Bip_L_LowerArm", handL = "J_Bip_L_Hand",
	legR = "J_Bip_R_UpperLeg", shinR = "J_Bip_R_LowerLeg", footR = "J_Bip_R_Foot", legL = "J_Bip_L_UpperLeg", shinL = "J_Bip_L_LowerLeg", footL = "J_Bip_L_Foot"}
const HEAD_Y := 1.47               # every character is scaled to the same head height, so hitboxes are fair

func _base(j: String) -> Quaternion: # T-pose arm -> hanging arm
	if j in ["armR", "foreR", "handR"]: return Quaternion(Vector3.BACK, -PI / 2)
	if j in ["armL", "foreL", "handL"]: return Quaternion(Vector3.BACK, PI / 2)
	return Quaternion.IDENTITY

func build(fi: Fighter, c: Dictionary) -> void:
	f = fi
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	var s: Node3D = load("res://assets/characters/%s.glb" % c.model).instantiate()
	add_child(s)
	skel = s.find_children("*", "Skeleton3D", true, false)[0]
	var rest := func(j: String) -> Vector3: return skel.get_bone_global_rest(skel.find_bone(BONES[j])).origin
	sc = HEAD_Y / rest.call("head").y
	s.scale = Vector3.ONE * sc
	for j in JOINTS:
		cur[j] = Vector3.ZERO
		q[j] = Quaternion.IDENTITY
		pos[j] = Vector3.ZERO
		if j in ["pivot", "hips"]: off[j] = Vector3.ZERO
		else: off[j] = (rest.call(j) - rest.call(PARENT[j])) * sc
	for j in ["foreR", "handR", "foreL", "handL"]: off[j] = Vector3(0, -off[j].length(), 0)
	pivot_y = rest.call("hips").y * sc
	ankle = rest.call("footR").y * sc + .012
	_map_bones()
	_materials(s, c)
	_springs()
	_gear(c)
	_wings()
	trail_m = MeshInstance3D.new()
	trail_m.mesh = ImmediateMesh.new()
	trail_mat = Mats.energy(c.accent, 1.5)
	trail_m.top_level = true
	trail_m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(trail_m)

func _map_bones() -> void:
	var of := {}
	for j in BONES: of[skel.find_bone(BONES[j])] = j
	hip_bone = skel.find_bone(BONES.hips)
	var hp := skel.get_bone_parent(hip_bone)
	if hp >= 0: hip_inv = skel.get_bone_global_rest(hp).affine_inverse()
	for b in skel.get_bone_count():
		if not of.has(b): continue
		var p := skel.get_bone_parent(b)
		var anc := p
		while anc >= 0 and not of.has(anc): anc = skel.get_bone_parent(anc)
		var rp := skel.get_bone_global_rest(p).basis.get_rotation_quaternion() if p >= 0 else Quaternion.IDENTITY
		var j: String = of[b]
		var aj: String = of[anc] if anc >= 0 else ""
		drive.append([b, j, _base(j), rp.inverse(), skel.get_bone_global_rest(b).basis.get_rotation_quaternion(), aj, _base(aj)])
	# relaxed fists: enough to wrap a grip
	for side in ["R", "L"]:
		var sg := -1.0 if side == "R" else 1.0
		for fg in ["Index", "Middle", "Ring", "Little", "Thumb"]:
			for k in [1, 2, 3]:
				var b := skel.find_bone("J_Bip_%s_%s%d" % [side, fg, k])
				if b < 0: continue
				var rp := skel.get_bone_global_rest(skel.get_bone_parent(b)).basis.get_rotation_quaternion()
				var rb := skel.get_bone_global_rest(b).basis.get_rotation_quaternion()
				var bend := Quaternion(Vector3.BACK, sg * deg_to_rad(66 if fg != "Index" else 52)) if fg != "Thumb" else Quaternion(Vector3.UP, -sg * deg_to_rad(18)) * Quaternion(Vector3.BACK, sg * deg_to_rad(16))
				skel.set_bone_pose_rotation(b, rp.inverse() * bend * rb)

func _materials(s: Node, c: Dictionary) -> void:
	for mi: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
		meshes.append(mi)
		if mi.mesh.get_blend_shape_count() > 0: face_m = mi
		for i in mi.mesh.get_surface_count():
			var src: Material = mi.mesh.surface_get_material(i)
			var n: String = src.resource_name.split("_")[0]
			var m := ShaderMaterial.new()
			m.shader = Mats.TOON
			var paint: Array = c.paint.get(n, [])
			if src is BaseMaterial3D and src.albedo_texture: m.set_shader_parameter("tex", src.albedo_texture)
			if src is BaseMaterial3D: m.set_shader_parameter("base", src.albedo_color)
			if n == "Hair" and c.has("hair_base"): m.set_shader_parameter("base", c.hair_base)
			if paint.size() > 0:
				m.set_shader_parameter("tint", paint[0])
				m.set_shader_parameter("recolor", paint[1])
				m.set_shader_parameter("gain", paint[2])
			var on_face := n in ["Face", "Mouth", "EyeWhite", "Eyeline", "Eyelash", "Brow", "Iris", "EyeHighlight", "EyeExtra"]
			m.set_shader_parameter("face", 1.0 if on_face else 0.0)
			if n == "Hair": m.set_shader_parameter("sheen", 1.0)
			if n in ["EyeExtra"]: m.set_shader_parameter("cut", .95)
			if n in ["Hair", "Top", "Bottom", "Skin", "Leggings", "Boots", "Gloves", "Shoes"]:
				var o := ShaderMaterial.new()
				o.shader = Mats.LINE
				if src is BaseMaterial3D and src.albedo_texture: o.set_shader_parameter("tex", src.albedo_texture)
				m.next_pass = o
			mats.append(m)
			mi.set_surface_override_material(i, m)

## Hair, hood and hem sway with the engine's spring-bone solver.
func _springs() -> void:
	var chains := []
	for b in skel.get_bone_count():
		var n := skel.get_bone_name(b)
		var pn := skel.get_bone_name(skel.get_bone_parent(b)) if skel.get_bone_parent(b) >= 0 else ""
		var hair := n.begins_with("HairJoint") and not pn.begins_with("HairJoint")
		var cloth := (n.contains("_Skirt") and not pn.contains("_Skirt")) or (n.contains("Hood") and not pn.contains("Hood"))
		if not (hair or cloth): continue
		var e := b
		while skel.get_bone_children(e).size() > 0: e = skel.get_bone_children(e)[0]
		if e != b: chains.append([n, skel.get_bone_name(e), hair])
	if chains.is_empty(): return
	var sim := SpringBoneSimulator3D.new()
	skel.add_child(sim)
	sim.setting_count = chains.size()
	for i in chains.size():
		sim.set_root_bone_name(i, chains[i][0])
		sim.set_end_bone_name(i, chains[i][1])
		sim.set_stiffness(i, 1.6 if chains[i][2] else 2.6)
		sim.set_drag(i, .45)
		sim.set_gravity(i, .35)

func _gear(c: Dictionary) -> void:
	var a: Color = c.accent; var p: Color = c.armor
	var add := func(n: String, j: String, o: Vector3, sz: Vector3, mirror := false):
		var m := Mats.model(self, n, Vector3.ZERO, a, p)
		m.top_level = true
		m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		if mirror: sz.x = -sz.x
		gear.append([m, j, Transform3D(Basis.from_scale(sz), o)])
		meshes.append(m)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return m
	back = add.call("g_pack", "chest", Vector3(0, .07, .085 + c.get("bulk", 0.0)), Vector3.ONE * .82)
	for s in ["R", "L"]:
		add.call("g_gauntlet", "fore" + s, Vector3(0, -.02, 0), Vector3(.86, .84, .86) * c.get("cuff", 1.0), s == "L")
		add.call("g_knee", "shin" + s, Vector3(0, .01, 0), Vector3(.80, .95, .80) * c.get("leg", 1.0))
		add.call("g_boot", "foot" + s, Vector3(0, ankle * 0.0, .0), Vector3(.90, ankle / .118, .98))
	add.call("g_shoulder", "armR", Vector3(0, -.045, 0), Vector3.ONE * c.get("cuff", 1.0) * 1.02)
	if c.get("belt", 0.0) > 0: add.call("g_belt", "hips", Vector3(0, c.get("belt_y", .06), 0), Vector3(.158, .16, .128) * c.belt)
	if c.gear == "headset": add.call("g_headset", "head", Vector3(0, .085, .005), Vector3(1.06, 1.18, 1.1))

func _wings() -> void:
	for s in [-1, 1]:
		var w := Node3D.new()
		w.position = Vector3(.09 * s, .06, .06)
		back.add_child(w)
		wings.append(w)
		for i in 4:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var l := 1.25 - i * .2
			var a := deg_to_rad(30 - i * 22)
			var d := Vector3(cos(a) * s, sin(a), .25)
			var up := Vector3(-sin(a) * s, cos(a), 0) * .075
			for v in [Vector3.ZERO, d * l * .55 + up, d * l, Vector3.ZERO, d * l, d * l * .55 - up]:
				st.set_uv(Vector2(.5, .5)); st.set_normal(Vector3.BACK); st.add_vertex(v)
			var m := MeshInstance3D.new()
			m.mesh = st.commit()
			m.material_override = Mats.energy(Color(.6, .85, 1), .9)
			w.add_child(m)
		w.visible = false

# ------------------------------------------------------------- weapons

const TIP := {plasma = -1.2, counter = -1.12, bat = -.9, smg = -.40, revolver = -.46, semi = -.93, hmg = -.87, rail = -1.18, cannon = -.62, sentry = -.26}
## where the left hand holds each two-handed gun
const HOLD := {smg = Vector3(0, .0, -.19), revolver = Vector3(-.01, -.03, .01), semi = Vector3(0, .05, -.40), hmg = Vector3(-.02, .19, -.02), rail = Vector3(0, -.01, -.11), cannon = Vector3(0, -.06, -.35), sentry = Vector3(-.03, .0, .03)}

func set_weapon(id: String) -> void:
	if wnode:
		meshes.erase(wnode)
		wnode.free()
	wnode = make_weapon(id)
	wnode.top_level = true
	wnode.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(wnode)
	meshes.append(wnode)
	trail_mat.set_shader_parameter("tint", DB.WEAPONS[id].col)
	trail_pts.clear()
	last_cloak = -1
	_place(global_transform)

static func make_weapon(id: String) -> Node3D:
	var h := Node3D.new()
	var n := Mats.model(h, "w_" + id, Vector3.ZERO, DB.WEAPONS[id].col, Color(.80, .82, .85) if id != "bat" else Color(.26, .28, .32))
	h.remove_child(n)
	h.free()
	n.set_meta("tip", TIP[id])
	n.set_meta("id", id)
	return n

func muzzle_pos() -> Vector3: return wnode.global_transform * Vector3(0, .08, wnode.get_meta("tip"))

# ------------------------------------------------------------- animation

## Attack clips: pose A (wind-up) sweeps to pose B between t0 and t1 (fractions of the clip).
const CLIPS := {
	"slash_r": {t0 = .12, t1 = .5, a = {spine = Vector3(0, -45, 0), armR = Vector3(100, -80, 0), foreR = Vector3(35, 0, 0), handR = Vector3(-50, 0, 0), armL = Vector3(40, 0, -30)}, b = {spine = Vector3(-12, 45, 0), armR = Vector3(75, 70, 0), foreR = Vector3(10, 0, 0), handR = Vector3(-60, 0, 0), armL = Vector3(-40, 0, -40)}},
	"slash_l": {t0 = .12, t1 = .5, a = {spine = Vector3(0, 50, 0), armR = Vector3(120, 70, 0), foreR = Vector3(40, 0, 0), handR = Vector3(-50, 0, 0), armL = Vector3(-30, 0, -40)}, b = {spine = Vector3(-10, -45, 0), armR = Vector3(70, -75, 0), foreR = Vector3(5, 0, 0), handR = Vector3(-60, 0, 0), armL = Vector3(30, 0, -40)}},
	"heavy": {t0 = .28, t1 = .5, a = {spine = Vector3(18, -35, 0), armR = Vector3(185, -20, 0), foreR = Vector3(60, 0, 0), handR = Vector3(-20, 0, 0), armL = Vector3(150, 20, 0), foreL = Vector3(70, 0, 0)}, b = {spine = Vector3(-38, 25, 0), armR = Vector3(45, 20, 0), foreR = Vector3(5, 0, 0), handR = Vector3(-55, 0, 0), armL = Vector3(40, -20, 0), foreL = Vector3(20, 0, 0)}},
	"upper": {t0 = .2, t1 = .45, a = {spine = Vector3(-30, -40, 0), armR = Vector3(-30, -30, 20), foreR = Vector3(20, 0, 0), handR = Vector3(-50, 0, 0)}, b = {spine = Vector3(16, 30, 0), armR = Vector3(170, 20, 0), foreR = Vector3(10, 0, 0), handR = Vector3(-60, 0, 0), armL = Vector3(-30, 0, -40)}},
	"stab": {t0 = .02, t1 = .14, a = {spine = Vector3(-20, -30, 0), armR = Vector3(40, -30, 0), foreR = Vector3(80, 0, 0), handR = Vector3(-60, 0, 0)}, b = {spine = Vector3(-48, 30, 0), armR = Vector3(118, 0, 0), foreR = Vector3(5, 0, 0), handR = Vector3(-72, 0, 0), armL = Vector3(-60, 0, -30), legR = Vector3(-50, 0, 0), shinR = Vector3(-35, 0, 0), legL = Vector3(45, 0, 0), shinL = Vector3(-40, 0, 0)}},
	"plunge": {t0 = .1, t1 = .35, a = {spine = Vector3(20, 0, 0), armR = Vector3(190, 0, 0), foreR = Vector3(50, 0, 0), handR = Vector3(-20, 0, 0), armL = Vector3(170, 0, 0), foreL = Vector3(50, 0, 0)}, b = {spine = Vector3(-35, 0, 0), armR = Vector3(60, 15, 0), foreR = Vector3(15, 0, 0), handR = Vector3(-85, 0, 0), armL = Vector3(55, -15, 0), foreL = Vector3(20, 0, 0), legR = Vector3(70, 0, 0), shinR = Vector3(-110, 0, 0), legL = Vector3(20, 0, 0), shinL = Vector3(-90, 0, 0)}},
	"spin": {t0 = .05, t1 = .3, spin = true, a = {armR = Vector3(80, -60, 0), handR = Vector3(-60, 0, 0)}, b = {spine = Vector3(-14, 0, 0), armR = Vector3(88, -30, 0), foreR = Vector3(5, 0, 0), handR = Vector3(-70, 0, 0), armL = Vector3(60, 0, -80)}},
	"bat": {t0 = .28, t1 = .52, a = {spine = Vector3(0, -65, 0), armR = Vector3(95, -60, 0), foreR = Vector3(70, 0, 0), handR = Vector3(0, 0, 0), armL = Vector3(90, -70, 0), foreL = Vector3(50, 0, 0)}, b = {spine = Vector3(-8, 75, 0), armR = Vector3(88, 40, 0), foreR = Vector3(5, 0, 0), handR = Vector3(-60, 0, 0), armL = Vector3(85, 60, 0), foreL = Vector3(20, 0, 0), hips = Vector3(0, 30, 0)}},
}

func play(clip: String, dur: float) -> void:
	atk = clip; atk_t = 0; atk_len = dur
func recoil() -> void: recoil_t = 1.0
func kick(n: String) -> void: kick_n = n; kick_t = 0
func trail(on: bool) -> void: trail_on = on
func on_spawn() -> void:
	atk = ""; kick_t = 9; flash = 0

## Called on the physics tick: only what gameplay needs.
func tick() -> void: rotation.y = f.yaw

func animate(dt: float) -> void:
	t_all += dt; atk_t += dt; kick_t += dt
	recoil_t = maxf(0, recoil_t - dt * 7)
	var p := {}
	for j in JOINTS: p[j] = Vector3.ZERO
	var hy := .95
	var lv := Basis(Vector3.UP, -f.yaw) * f.velocity
	var spd := Vector2(lv.x, lv.z).length()
	var rate := 16.0
	var melee: bool = f.combat.w().kind == "melee"
	var floor_ := f.is_on_floor()
	var pt := rad_to_deg(f.pitch)
	# base layer
	if floor_ and spd > .6:
		ph += spd * dt * 1.25
		var s := sin(ph); var c := cos(ph)
		var amp := clampf(spd / 8.0, .35, 1.25)
		var back := -1.0 if lv.z > .5 else 1.0
		var tw := clampf(rad_to_deg(atan2(-lv.x, absf(lv.z) + .01)) * back, -55, 55)
		p.hips = Vector3(0, tw, 0)
		p.legR = Vector3(s * 58 * amp * back, 0, 0)
		p.legL = Vector3(-s * 58 * amp * back, 0, 0)
		p.shinR = Vector3(-(28 + 58 * maxf(0, -c * back)) * amp, 0, 0)
		p.shinL = Vector3(-(28 + 58 * maxf(0, c * back)) * amp, 0, 0)
		hy = .92 + absf(c) * .06 * amp
		p.spine = Vector3(-10 * back * amp, -tw * .85, 0)
		p.armR = Vector3(-s * 45 * amp, 0, 14); p.armL = Vector3(s * 45 * amp, 0, -14)
		p.foreR = Vector3(70, 0, 0); p.foreL = Vector3(70, 0, 0)
		var st := int(ph / PI)
		if st != step_i:
			step_i = st
			Sfx.at("step", f.global_position, randf_range(.9, 1.1), -4)
			if f.sprinting: Fx.puff(f.global_position + Vector3(0, .1, 0), Color(.8, .85, 1))
		if f.sprinting: # arms-back sprint
			p.spine = Vector3(-34, -tw * .8, 0)
			p.armR = Vector3(-48, 0, 24); p.armL = Vector3(-48, 0, -24)
			p.foreR = Vector3(12, 0, 0); p.foreL = Vector3(12, 0, 0)
			p.neck = Vector3(24, 0, 0)
	elif floor_:
		var b := sin(t_all * 2.4)
		hy = .92 + b * .008
		p.spine = Vector3(-4 + b * 1.5, -12, 0)
		p.legR = Vector3(-8, -14, 8); p.legL = Vector3(16, 10, -7); p.shinR = Vector3(-10, 0, 0); p.shinL = Vector3(-18, 0, 0)
		p.armR = Vector3(18, 0, 16 + b); p.armL = Vector3(10, 0, -18 - b); p.foreR = Vector3(40, 0, 0); p.foreL = Vector3(35, 0, 0)
		p.neck = Vector3(2, 10, 0)
		if f.cmd.crouch:
			hy = .62
			p.legR = Vector3(55, -10, 6); p.legL = Vector3(85, 8, -6); p.shinR = Vector3(-115, 0, 0); p.shinL = Vector3(-105, 0, 0); p.spine.x = -18
	else:
		var up := f.velocity.y > 1.5
		p.spine = Vector3(-14 if up else -4, 0, clampf(-lv.x * 1.5, -18, 18))
		p.legR = Vector3(62, 0, 0) if up else Vector3(28, 0, 6); p.shinR = Vector3(-88, 0, 0) if up else Vector3(-48, 0, 0)
		p.legL = Vector3(-18, 0, 0) if up else Vector3(-12, 0, -6); p.shinL = Vector3(-40, 0, 0) if up else Vector3(-60, 0, 0)
		p.armR = Vector3(30, 0, 55) if up else Vector3(20, 0, 85); p.armL = Vector3(-20, 0, -50) if up else Vector3(10, 0, -85)
		p.foreR = Vector3(35, 0, 0); p.foreL = Vector3(35, 0, 0)
		if f.sprinting:
			p.spine.x = -48; p.armR = Vector3(-50, 0, 28); p.armL = Vector3(-50, 0, -28); p.neck = Vector3(32, 0, 0)
			p.legR = Vector3(-10, 0, 4); p.legL = Vector3(30, 0, -4)
	if f.land_t > 0 and floor_: hy -= f.land_t * 1.6
	# aiming layer
	if not melee and not (f.sprinting and recoil_t <= 0) and f.can_act():
		var big: bool = f.combat.wid() in ["hmg", "cannon", "sentry"]
		var tw: float = p.hips.y
		p.spine = Vector3(clampf(pt * .35, -25, 25) - 3, -tw - 18, 0)
		p.neck = Vector3(pt * .4, 18, 0)
		p.armR = Vector3((48.0 if big else 74.0) + pt * .65 + recoil_t * 14, 12, 0)
		p.foreR = Vector3(42 if big else 16, 0, 0)
		p.handR = Vector3(0, 0, 0) if not big else Vector3(0, 0, 0)
		p.armL = Vector3((50.0 if big else 78.0) + pt * .65 + recoil_t * 10, -48, 0)
		p.foreL = Vector3(38, 0, 0)
	elif melee: p.neck += Vector3(pt * .4, 0, 0)
	# special states
	var spin_x := 0.0; var spin_y := 0.0; var spin_z := 0.0
	if f.guard:
		p.spine = Vector3(-10, 28, 0); p.armR = Vector3(82, 45, 0); p.foreR = Vector3(55, 0, 0); p.handR = Vector3(10, 0, 70); p.armL = Vector3(70, -20, 0); p.foreL = Vector3(60, 0, 0)
	if f.shield_on: p.armL = Vector3(95, 0, 0); p.foreL = Vector3(5, 0, 0)
	if f.flying:
		p.spine.x = -30 if lv.z < -3 else -4; p.legR = Vector3(-18, 0, 5); p.legL = Vector3(-30, 0, -5); p.shinR = Vector3(-20, 0, 0); p.shinL = Vector3(-35, 0, 0)
	if f.state == Fighter.S.ANCHOR or f.anchor_ready:
		hy = .78; p.hips = Vector3(0, -60, 0); p.spine = Vector3(-12, 50, 0)
		p.legR = Vector3(30, 0, 22); p.legL = Vector3(30, 0, -22); p.shinR = Vector3(-45, 0, 0); p.shinL = Vector3(-45, 0, 0)
		p.armL = Vector3(95, 0, -20); p.foreL = Vector3(5, 0, 0); p.armR = Vector3(0, 0, 70)
	match f.state:
		Fighter.S.DODGE: # aerial cartwheel
			var k := clampf(f.state_t / .4, 0, 1)
			spin_z = -f.dodge_side * 360.0 * smoothstep(0, 1, k)
			p.armR = Vector3(0, 0, 150); p.armL = Vector3(0, 0, -150); p.legR = Vector3(20, 0, 35); p.legL = Vector3(20, 0, -35); p.shinR = Vector3(-30, 0, 0); p.shinL = Vector3(-30, 0, 0)
			rate = 30
		Fighter.S.STUN:
			p.spine = Vector3(-28, sin(t_all * 9) * 8, sin(t_all * 7) * 9); p.neck = Vector3(-28, 0, sin(t_all * 8) * 14)
			p.armR = Vector3(12, 0, 8); p.armL = Vector3(12, 0, -8); p.legR = Vector3(22, -8, 6); p.legL = Vector3(22, 8, -6); p.shinR = Vector3(-40, 0, 0); p.shinL = Vector3(-40, 0, 0); hy = .86
			if f.state == Fighter.S.STUN and int(t_all * 60) % 9 == 0: Fx.puff(f.global_position + Vector3(sin(t_all * 6) * .35, 1.95, cos(t_all * 6) * .35), Color(1, .9, .2))
		Fighter.S.KNOCK:
			spin_x = 75; p.armR = Vector3(120, 0, 40); p.armL = Vector3(120, 0, -40); p.legR = Vector3(50, 0, 10); p.legL = Vector3(30, 0, -10); rate = 22
		Fighter.S.DOWN:
			var k := smoothstep(.3, .55, f.state_t)
			spin_x = 88 * (1 - k); hy = lerpf(.2, .92, k); p.armR = Vector3(20, 0, 70); p.armL = Vector3(20, 0, -70); rate = 25
	if kick_n == "wall" and kick_t < .42:
		var k := kick_t / .42
		spin_x = 360.0 * smoothstep(0, 1, k)
		p.legR = Vector3(95, 0, 0); p.shinR = Vector3(-110, 0, 0); p.legL = Vector3(80, 0, 0); p.shinL = Vector3(-120, 0, 0); p.spine.x = -40; rate = 30
	# attack layer
	if atk != "" and atk_t < atk_len + .08:
		var cl: Dictionary = CLIPS[atk]
		var k := smoothstep(cl.t0, cl.t1, atk_t / atk_len)
		for j in cl.b: p[j] = (cl.a.get(j, cl.b[j]) as Vector3).lerp(cl.b[j], k)
		if cl.get("spin", false): spin_y = 360.0 * smoothstep(.05, .95, atk_t / atk_len) * (1 if atk_len < .55 else 1)
		rate = 34
	else: atk = ""
	# blend
	p.chest = p.spine * .5; p.spine = p.spine * .5
	p.head = p.neck * .5; p.neck = p.neck * .5
	var grounded: bool = floor_ and not f.flying and f.state in [Fighter.S.NORMAL, Fighter.S.STUN, Fighter.S.BOUND]
	for s in ["R", "L"]: # soles stay level while standing, toes trail in the air
		var flat: float = -(p["leg" + s].x + p["shin" + s].x + p.hips.x)
		p["foot" + s] = Vector3(clampf(flat, -50, 40) * (1.0 if spd < 1 else .75) if grounded else -28.0, 0, 0)
	var a := 1.0 - exp(-rate * dt)
	for j in JOINTS:
		if j != "pivot": cur[j] = (cur[j] as Vector3).lerp(p[j], a)
	cur.pivot = Vector3(lerpf(cur.pivot.x, spin_x, a) if f.state in [Fighter.S.KNOCK, Fighter.S.DOWN] else spin_x, spin_y, spin_z)
	_solve(grounded, hy, a, absf(cos(ph)) * .05 * clampf(spd / 8, 0, 1.3) if spd > 5 else 0.0)
	if not melee and wnode and HOLD.has(wnode.get_meta("id")) and f.can_act() and not (f.sprinting and recoil_t <= 0) and f.state != Fighter.S.DODGE and not f.anchor_ready and f.state != Fighter.S.ANCHOR: _left_hand(_weapon_xf() * (HOLD[wnode.get_meta("id")] as Vector3))
	elif atk in ["heavy", "bat", "plunge"] and wnode: _left_hand(_weapon_xf() * Vector3(0, 0, .10))
	_apply()
	for i in 2:
		wings[i].visible = f.flying
		wings[i].rotation_degrees.z = (1 if i else -1) * sin(t_all * 9) * 10
	_look(dt)

## Forward kinematics in rig space. On the ground the hips drop until the lower sole touches the floor.
func _solve(grounded: bool, hy: float, a: float, hop: float) -> void:
	q.pivot = _e(cur.pivot)
	for j in JOINTS:
		if j == "pivot": continue
		var pr: String = PARENT[j]
		q[j] = q[pr] * _e(cur[j])
		pos[j] = pos[pr] + q[pr] * (off[j] as Vector3) if j != "hips" else Vector3.ZERO
	var y := pivot_y * hy / .95
	if grounded: y = ankle - minf(pos.footR.y, pos.footL.y) + hop
	pos.pivot = Vector3(0, lerpf(pos.pivot.y, y, minf(1, a * 1.6)), 0)
	for j in JOINTS:
		if j != "pivot": pos[j] += pos.pivot

static func _e(v: Vector3) -> Quaternion: return Quaternion.from_euler(v * (PI / 180))

func _weapon_xf() -> Transform3D:
	var b := Basis(q.handR) * Basis(Vector3.RIGHT, deg_to_rad(-25.0 if f.combat.w().kind == "melee" else -90.0))
	return Transform3D(b, pos.handR + q.handR * Vector3(-.012, -.075, -.012))

## Two-bone IK so the support hand really holds the weapon.
func _left_hand(to: Vector3) -> void:
	var s: Vector3 = pos.armL
	var l1: float = off.foreL.length(); var l2: float = off.handL.length() + .06
	var d := to - s
	var l := clampf(d.length(), .12, l1 + l2 - .004)
	var n := d.normalized()
	var pole: Vector3 = (q.chest * Vector3(-.75, -1, .15))
	pole = (pole - n * pole.dot(n)).normalized()
	var ca := clampf((l1 * l1 + l * l - l2 * l2) / (2 * l1 * l), -1, 1)
	var elbow := s + n * ca * l1 + pole * sqrt(1 - ca * ca) * l1
	q.armL = _aim(elbow - s, pole)
	q.foreL = _aim(s + n * l - elbow, pole)
	q.handL = q.foreL
	pos.foreL = elbow
	pos.handL = elbow + q.foreL * (off.handL as Vector3)

static func _aim(dir: Vector3, out: Vector3) -> Quaternion:
	var y := -dir.normalized()
	var x := (-out - y * y.dot(-out)).normalized()
	return Basis(x, y, x.cross(y)).get_rotation_quaternion()

func _apply() -> void:
	skel.set_bone_pose_position(hip_bone, hip_inv * (pos.pivot / sc))
	for d in drive:
		var g: Quaternion = q[d[1]] * d[2] * d[4]
		if d[5] != "": g = (q[d[5]] * d[6]).inverse() * g
		skel.set_bone_pose_rotation(d[0], d[3] * g)

## Weapon and gear are rigid, so they are placed every rendered frame from the interpolated body transform.
func _place(xf: Transform3D) -> void:
	for g in gear: g[0].global_transform = xf * Transform3D(Basis(q[g[1]]), pos[g[1]]) * g[2]
	if wnode: wnode.global_transform = xf * _weapon_xf()

func _look(dt: float) -> void:
	flash = maxf(0, flash - dt * 7)
	var blink := .35 if f.invuln > 0.5 and fmod(t_all, .24) < .12 else 0.0
	for m in mats: m.set_shader_parameter("flash", maxf(flash, blink))
	if f.metal != was_metal:
		was_metal = f.metal
		for m in mats: m.set_shader_parameter("metal", 1.0 if f.metal else 0.0)
	# The local player always keeps a ghost of themselves while cloaked.
	var ck := minf(f.cloak, .72) if f.is_player else f.cloak
	if absf(ck - last_cloak) > .01:
		last_cloak = ck
		for m in meshes: m.transparency = ck
	blink_t -= dt
	if blink_t < -.14: blink_t = randf_range(1.5, 5)
	if face_m: face_m.set_blend_shape_value(0, clampf(1.0 - absf(blink_t + .07) / .07, 0, 1) if f.state != Fighter.S.STUN else 1.0)

func _process(dt: float) -> void:
	if wnode == null or f.combat == null: return
	if f.alive(): animate(dt)
	_place(get_global_transform_interpolated())
	for g in gear: g[0].visible = is_visible_in_tree()
	wnode.visible = is_visible_in_tree()
	var im: ImmediateMesh = trail_m.mesh
	im.clear_surfaces()
	if wnode == null: return
	for q in trail_pts: q[2] -= dt * 6.5
	while not trail_pts.is_empty() and trail_pts[0][2] <= 0: trail_pts.pop_front()
	if trail_on and visible:
		var g := wnode.global_transform
		trail_pts.append([g * Vector3(0, 0, -.2), g * Vector3(0, 0, wnode.get_meta("tip") - .25), 1.0])
	if trail_pts.size() < 2: return
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, trail_mat)
	for q in trail_pts:
		im.surface_set_color(Color(1, 1, 1, q[2] * .15)); im.surface_set_normal(Vector3.UP); im.surface_add_vertex(q[0])
		im.surface_set_color(Color(1, 1, 1, q[2])); im.surface_set_normal(Vector3.UP); im.surface_add_vertex(q[1])
	im.surface_end()
