class_name Mats
## Shared PBR materials and model loading. Blender models name their material slots; colours are applied here.
static var _c := {}
static var _m := {}
const TOON := preload("res://shaders/anime.gdshader")
const LINE := preload("res://shaders/outline.gdshader")
const ENERGY := preload("res://shaders/energy.gdshader")
const WHITE := Color(.80, .82, .85)

static func pbr(k: String, c: Color, rough: float, metallic: float) -> StandardMaterial3D:
	if _c.has(k): return _c[k]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metallic
	_c[k] = m
	return m

## Tiled surface (bevel_box lays UVs out in metres) from a CC0 texture set.
static func surf(t: String, c: Color, scale: float, rough := 1.0, metallic := 0.0, bump := 1.0) -> StandardMaterial3D:
	var k := "s%s%s%.3f%.2f" % [t, c.to_html(), scale, rough]
	if _c.has(k): return _c[k]
	var m := pbr(k, c, rough, metallic)
	m.albedo_texture = load("res://assets/textures/%s_Color.jpg" % t)
	m.normal_enabled = true
	m.normal_scale = bump
	m.normal_texture = load("res://assets/textures/%s_NormalGL.jpg" % t)
	m.roughness_texture = load("res://assets/textures/%s_Roughness.jpg" % t)
	m.metallic_specular = .3
	m.uv1_scale = Vector3.ONE * scale
	return m

static func slot(n: String, accent: Color, paint: Color) -> Material:
	match n:
		"paint": return pbr("p" + paint.to_html(), paint, .36, .05)
		"accent": return pbr("a" + accent.to_html(), accent.lerp(Color(.35, .35, .35), .12), .38, .1)
		"metal": return pbr("metal", Color(.17, .18, .20), .42, .75)
		"steel": return pbr("steel", Color(.62, .64, .67), .28, .9)
		"rubber": return pbr("rubber", Color(.045, .047, .052), .85, 0)
		"dark": return pbr("dark", Color(.05, .055, .065), .5, .3)
		"glass": return glass(Color(.55, .75, .85, .22))
		"screen":
			var m := pbr("screen", Color(.02, .05, .08), .15, 0)
			m.emission_enabled = true
			m.emission = Color(.12, .42, .7)
			m.emission_energy_multiplier = .8
			return m
	return glow(accent, 1.7)

static func glass(c: Color) -> StandardMaterial3D:
	var m := pbr("gl" + c.to_html(), c, .06, .1)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

static func mesh(n: String) -> Mesh:
	if not _m.has(n):
		var s: Node = load("res://assets/models/%s.glb" % n).instantiate()
		_m[n] = (s.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		s.free()
	return _m[n]

static func model(parent: Node, n: String, pos := Vector3.ZERO, accent := Color(1, .45, .08), paint := WHITE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh(n)
	for i in mi.mesh.get_surface_count():
		mi.set_surface_override_material(i, slot(mi.mesh.surface_get_material(i).resource_name, accent, paint))
	mi.position = pos
	parent.add_child(mi)
	return mi

static func glow(c: Color, e := 2.0) -> StandardMaterial3D:
	var k := "g%s%.1f" % [c.to_html(), e]
	if _c.has(k): return _c[k]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(c.r * e, c.g * e, c.b * e).lerp(Color(e, e, e), .12)
	_c[k] = m
	return m

static func energy(c: Color, power := 1.6, hex := false, soft := 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = ENERGY
	m.set_shader_parameter("tint", c)
	m.set_shader_parameter("power", power)
	m.set_shader_parameter("hex", 1.0 if hex else 0.0)
	m.set_shader_parameter("soft", soft)
	return m

static func box(parent: Node, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = bevel_box(size, minf(.05, minf(size.x, minf(size.y, size.z)) * .25))
	m.material_override = mat
	m.position = pos
	parent.add_child(m)
	return m

## Box with chamfered edges, so large structures catch light along their corners.
static func bevel_box(s: Vector3, b: float) -> ArrayMesh:
	var k := "b%s%.3f" % [s, b]
	if _m.has(k): return _m[k]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := s * .5
	var v := func(sg: Vector3, ax: int) -> Vector3: # corner vertex lying on the face of axis ax
		var p := Vector3(sg.x * (h.x - b), sg.y * (h.y - b), sg.z * (h.z - b))
		p[ax] = sg[ax] * h[ax]
		return p
	var quad := func(pts: Array):
		var n: Vector3 = (pts[2] - pts[0]).cross(pts[1] - pts[0]).normalized()
		var c := Vector3.ZERO
		for p in pts: c += p
		if n.dot(c) < 0: pts.reverse(); n = -n
		for i in range(1, pts.size() - 1):
			for q in [pts[0], pts[i], pts[i + 1]]: st.set_normal(n); st.set_uv(Vector2(q.x, q.z) if absf(n.y) > .7 else (Vector2(q.z, -q.y) if absf(n.x) > .7 else Vector2(q.x, -q.y))); st.add_vertex(q)
	for ax in 3:
		var u := (ax + 1) % 3; var w := (ax + 2) % 3
		for sg in [-1, 1]:
			var f := []
			for q in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
				var c := Vector3.ZERO; c[ax] = sg; c[u] = q[0]; c[w] = q[1]
				f.append(v.call(c, ax))
			quad.call(f)
		for q in [[-1, -1], [1, -1], [1, 1], [-1, 1]]: # edges parallel to ax, between faces u and w
			var c0 := Vector3.ZERO; c0[ax] = -1; c0[u] = q[0]; c0[w] = q[1]
			var c1 := c0; c1[ax] = 1
			quad.call([v.call(c0, u), v.call(c1, u), v.call(c1, w), v.call(c0, w)])
	for x in [-1, 1]:
		for y in [-1, 1]:
			for z in [-1, 1]: quad.call([v.call(Vector3(x, y, z), 0), v.call(Vector3(x, y, z), 1), v.call(Vector3(x, y, z), 2)])
	st.generate_tangents()
	_m[k] = st.commit()
	return _m[k]
