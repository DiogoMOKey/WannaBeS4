extends SceneTree
## Renders every model for inspection: godot --path . -s tests/model_review.gd -- <output folder>
var out := ""
func _init() -> void: go.call_deferred()
func go() -> void:
	out = OS.get_cmdline_user_args()[0]
	root.size = Vector2i(1600, 900)
	var w := Node3D.new(); root.add_child(w)
	Arena.lighting(w)
	var cam := Camera3D.new(); w.add_child(cam); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.make_current()
	Mats.box(w, Vector3(60, 30, .1), Vector3(0, 0, -8), Mats.pbr("bg", Color(.42, .46, .52), 1, 0))
	var h := Node3D.new(); w.add_child(h)
	var i := 0
	for id in DB.WEAPON_ORDER: # side view, muzzle to the right
		var n := Rig.make_weapon(id); h.add_child(n)
		n.rotation_degrees = Vector3(0, -90, 0); n.position = Vector3((i % 3) * 1.45 - 2.0, 1.15 - (i / 3) * .62, 0)
		var n2 := Rig.make_weapon(id); h.add_child(n2)
		i += 1
		n2.queue_free()
	cam.position = Vector3(-.1, .3, 5); cam.size = 2.6
	await snap("m_weapons")
	h.queue_free(); h = Node3D.new(); w.add_child(h)
	i = 0
	for n in ["p_bench", "p_vending", "p_lamp", "p_pad", "p_rail", "p_unit", "p_truss", "p_board", "p_panel", "p_panel_vent", "p_pillar_trim", "sentry_base", "sentry_head", "g_pack", "g_boot", "g_headset", "g_gauntlet", "g_knee"]:
		var m := Mats.model(h, n); var ab := m.mesh.get_aabb(); var k := 1.5 / ab.get_longest_axis_size()
		m.scale = Vector3.ONE * k; m.rotation_degrees = Vector3(18, 35, 0)
		m.position = Vector3((i % 6) * 2.0 - 5.0, 2.0 - (i / 6) * 2.0, 0) - m.basis * ab.get_center(); i += 1
	cam.position = Vector3(0, 0, 6); cam.size = 6.4
	await snap("m_props")
	h.queue_free(); quit()
func snap(n: String) -> void:
	for k in 5: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/" + n + ".png")
