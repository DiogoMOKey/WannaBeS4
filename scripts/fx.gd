class_name Fx
extends Node3D
## Stylised effects. Short-lived meshes driven by tweens; particles are one MultiMesh of cubes.
static var inst: Fx
const N := 500
var mm: MultiMesh
var pp := PackedVector3Array()
var pv := PackedVector3Array()
var pl := PackedFloat32Array()
var pm := PackedFloat32Array()
var pz := PackedFloat32Array()
var head := 0
static var torus: TorusMesh
static var sphere: SphereMesh
static var beam: CylinderMesh

func _init() -> void: inst = self

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	torus = TorusMesh.new()
	torus.inner_radius = .94; torus.outer_radius = 1.0; torus.rings = 32; torus.ring_segments = 6
	sphere = SphereMesh.new()
	sphere.radial_segments = 18; sphere.rings = 9; sphere.radius = 1.0; sphere.height = 2.0
	beam = CylinderMesh.new()
	beam.top_radius = 1; beam.bottom_radius = 1; beam.height = 1; beam.radial_segments = 6; beam.rings = 1
	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var b := QuadMesh.new()
	b.size = Vector2.ONE * 1.5
	mm.mesh = b
	mm.instance_count = N
	for a in [pp, pv]: a.resize(N)
	pp.resize(N); pv.resize(N); pl.resize(N); pm.resize(N); pz.resize(N)
	for i in N:
		pl[i] = 0
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * .0001), Vector3(0, -500, 0)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(.5, .5); gt.fill_to = Vector2(1, .5)
	gt.gradient = Gradient.new()
	gt.gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, .55), Color(1, 1, 1, 0)])
	gt.gradient.offsets = PackedFloat32Array([0, .25, 1])
	m.albedo_texture = gt
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-100, -50, -100), Vector3(200, 120, 200))
	add_child(mi)

func _process(dt: float) -> void:
	for i in N:
		if pl[i] <= 0: continue
		pl[i] -= dt
		if pl[i] <= 0:
			mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * .0001), Vector3(0, -500, 0)))
			continue
		pv[i] = pv[i] * (1.0 - 2.5 * dt) + Vector3(0, -9 * dt, 0)
		pp[i] += pv[i] * dt
		var s := pz[i] * pl[i] / pm[i]
		mm.set_instance_transform(i, Transform3D(Basis(Vector3(1, 1, 0).normalized(), pl[i] * 14).scaled(Vector3.ONE * maxf(s, .001)), pp[i]))

func _emit(p: Vector3, v: Vector3, c: Color, life: float, size: float) -> void:
	pp[head] = p; pv[head] = v; pl[head] = life; pm[head] = life; pz[head] = size
	mm.set_instance_color(head, Color(c.r * 1.8 + .15, c.g * 1.8 + .15, c.b * 1.8 + .15))
	head = (head + 1) % N

static func burst(p: Vector3, c: Color, n: int, spd: float) -> void:
	for i in n:
		inst._emit(p, Vector3(randf() - .5, randf() - .25, randf() - .5).normalized() * spd * randf_range(.5, 1.4), c, randf_range(.2, .5), randf_range(.05, .13))

static func spark(p: Vector3, n: Vector3, c: Color) -> void:
	for i in 3: inst._emit(p, (n + Vector3(randf() - .5, randf() - .5, randf() - .5)) * 4.0, c, .25, .07)

static func puff(p: Vector3, c: Color) -> void:
	inst._emit(p + Vector3(randf() - .5, randf() - .5, randf() - .5) * .2, Vector3(0, .5, 0), c, .35, .16)

static func shatter(p: Vector3, size: Vector3, c: Color) -> void:
	for i in 26: inst._emit(p + (Vector3(randf(), randf(), randf()) - Vector3.ONE * .5) * size, Vector3(randf() - .5, randf() * .8, randf() - .5) * 6, c, randf_range(.5, 1.1), randf_range(.12, .32))

func _mesh(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	return m

func _fade(m: MeshInstance3D, t: float, mat: ShaderMaterial, to_scale: Vector3) -> void:
	var tw := create_tween().set_parallel()
	tw.tween_property(m, "scale", to_scale, t).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_method(func(v: float): mat.set_shader_parameter("fade", v), 1.0, 0.0, t)
	tw.chain().tween_callback(m.queue_free)

static func ring(p: Vector3, c: Color, r: float, t: float, n := Vector3.UP) -> void:
	var mat := Mats.energy(c, 1.1)
	var m := inst._mesh(torus, mat)
	m.position = p
	if absf(n.y) < .95: m.basis = Basis(Quaternion(Vector3.UP, n.normalized()))
	m.scale = Vector3.ONE * .15
	inst._fade(m, t, mat, Vector3(r, r * .5, r))

static func pillar(p: Vector3, c: Color) -> void:
	var mat := Mats.energy(c, .5)
	var m := inst._mesh(beam, mat)
	m.position = p + Vector3(0, 4, 0)
	m.scale = Vector3(.9, 8, .9)
	inst._fade(m, .7, mat, Vector3(.05, 9, .05))

static func explosion(p: Vector3, c: Color, r: float) -> void:
	for k in 2:
		var mat := Mats.energy(c.lerp(Color(1, .6, .25), .5) if k == 0 else Color(1, .9, .7), 1.6, false, 1.0)
		var m := inst._mesh(sphere, mat)
		m.position = p
		m.scale = Vector3.ONE * .2
		inst._fade(m, .35 - k * .1, mat, Vector3.ONE * r * (1.0 if k == 0 else .6))
	ring(p, c, r * 1.25, .45)
	burst(p, c, 22, 11)
	burst(p, Color(1, .85, .5), 10, 7)

static func death(p: Vector3, c: Color) -> void:
	explosion(p, c, 1.7)
	burst(p, Color(1, 1, 1), 24, 9)

static func slash_hit(p: Vector3, c: Color, crit: bool) -> void:
	for k in (3 if crit else 2):
		var mat := Mats.energy(Color(1, 1, .8) if k == 0 else c, 2.2)
		var m := inst._mesh(sphere, mat)
		m.position = p
		m.rotation = Vector3(randf() * TAU, randf() * TAU, 0)
		m.scale = Vector3(.12, .12, .2)
		inst._fade(m, .16, mat, Vector3(.03, .03, 1.9 if crit else 1.3))
	burst(p, c, 12 if crit else 7, 8)

static func muzzle(p: Vector3, c: Color, s: float) -> void:
	var mat := Mats.energy(c, 2.4)
	var m := inst._mesh(sphere, mat)
	m.position = p
	m.scale = Vector3.ONE * .06
	inst._fade(m, .07, mat, Vector3.ONE * .4 * s)

static func stretch(m: Node3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var l := maxf(d.length(), .01)
	var q := Quaternion(Vector3.UP, d / l) if absf(d.y / l) < .999 else Quaternion.IDENTITY
	m.global_transform = Transform3D(Basis(q).scaled_local(Vector3(1, l, 1)), (a + b) * .5)

static func tracer(a: Vector3, b: Vector3, c: Color, width: float) -> void:
	var mat := Mats.energy(c, 2.2)
	var m := inst._mesh(beam, mat)
	stretch(m, a, b)
	var l := m.scale.y
	m.scale = Vector3(width, l, width)
	inst._fade(m, .09 + width, mat, Vector3(.004, l, .004))
