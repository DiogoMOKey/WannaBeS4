extends Node
## Run with:  godot --headless --fixed-fps 60 --path . -- --test=mech        (movement, weapon and skill checks)
##            godot --headless --fixed-fps 60 --path . -- --test=sim --allbots --time=150
##            godot --path . -- --test=input                            (real key and mouse events; needs a window)
##            godot --path . -- --test=shots --allbots --out=<folder>
var g: Game
var fails := 0
var checks := 0

class Puppet extends RefCounted:
	var next := {}
	var keep := {}
	var f: Fighter
	func on_spawn() -> void: pass
	func think_dead(_d: float) -> void: pass
	func think(_d: float) -> void:
		var y := f.cmd.yaw
		f.cmd.clear()
		f.cmd.yaw = y
		f.cmd.aim_point = f.eye() + f.fwd() * 20
		for k in keep: f.cmd.set(k, keep[k])
		for k in next: f.cmd.set(k, next[k])
		next = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	g = Game.inst
	match g.args.test:
		"mech": _mech.call_deferred()
		"sim": _sim()
		"shots": _shots()
		"input": _input_test.call_deferred()
		"perf": _perf.call_deferred()

func ok(n: String, cond: bool, info := "") -> void:
	checks += 1
	if not cond: fails += 1
	print(("PASS  " if cond else "FAIL  ") + n + "  " + info)

func wait(t: float) -> void:
	for i in int(t * 60): await get_tree().physics_frame

func _mech() -> void:
	g.start_match()
	var pp: Array[Puppet] = []
	for f in g.fighters:
		var p := Puppet.new()
		p.f = f
		f.brain = p
		pp.append(p)
	g.count = 0.01
	await wait(.2)
	var a := g.fighters[0]
	var b := g.fighters[1]
	for i in range(2, 5): g.fighters[i].global_position = Vector3(-29, .1, -8 + i * 4)
	var A := pp[0]; var B := pp[1]
	var put := func(f: Fighter, p: Vector3, y: float):
		pp[f.idx].keep = {}
		if not f.alive(): f.spawn_at(p, y)
		f.global_position = p; f.velocity = Vector3.ZERO; f.cmd.yaw = y; f.yaw = y; f.sp = 100; f.hp = 100; f.invuln = 0
		f.state = Fighter.S.NORMAL; f.combat.cancel_attack(); f.skills.reset(); f.combat.cd = 0; f.combat.lag = 0; f.cloak = 0; f.slow_t = 0; f.push_t = 0; f.wall_wait = 0; f.land_slow = 0
	var kit := func(f: Fighter, w: String): f.combat.loadout = [w, "smg", "semi"]; f.combat.slot = 0; f.combat.reset()
	var far := Vector3(-14, .1, 30)
	# --- movement
	put.call(b, far, 0); put.call(a, Vector3(19.3, .05, 24), 0)
	A.keep = {move = Vector2(0, -1)}
	await wait(.5)
	ok("run speed", absf(-a.velocity.z - Fighter.RUN * a.combat.move_factor()) < .4, "%.1f" % -a.velocity.z)
	A.keep.sprint = true
	await wait(.5)
	ok("sprint faster and drains SP", absf(-a.velocity.z - Fighter.SPRINT * a.combat.move_factor()) < .5 and a.sp < 99, "%.1f sp %.0f" % [-a.velocity.z, a.sp])
	A.next = {jump = true}
	var y0 := a.global_position.y; var top := 0.0
	for i in 50: await get_tree().physics_frame; top = maxf(top, a.global_position.y - y0)
	ok("jump height", absf(top - 2.88) < .25, "%.2f m" % top)
	put.call(a, Vector3(19.3, .05, 20), 0); await wait(.15)
	A.next = {move = Vector2(1, 0), jump = true}
	var x0 := a.global_position.x
	await wait(.1); ok("dodge state, 20 SP", a.state == Fighter.S.DODGE and a.sp < 82, "sp %.0f" % a.sp)
	await wait(.45); ok("dodge distance", absf(a.global_position.x - x0 - 3.33) < .5, "%.1f m" % (a.global_position.x - x0))
	put.call(a, Vector3(31.2, .05, 3), -PI / 2); await wait(.1) # facing the +X wall
	A.next = {jump = true}; await wait(.35)
	var sp0 := a.sp; A.next = {jump = true}; await wait(.1); var planted := a.wall_wait > 0; await wait(.14)
	ok("wall kick plants, then pushes off, 20 SP", planted and a.velocity.x < -5 and a.velocity.y > 13 and sp0 - a.sp > 15, "v %s sp %.0f>%.0f" % [a.velocity, sp0, a.sp])
	put.call(a, Vector3(31.2, 6.05, 20), -PI / 2); await wait(.1)
	A.keep = {move = Vector2(0, -1)}; A.next = {jump = true}; top = 0
	for k in 5:
		await wait(.42); A.next = {jump = true}; top = maxf(top, a.global_position.y)
	ok("wall climb by chained kicks", top > 11.5, "reached y=%.1f" % top)
	# --- skills
	put.call(a, Vector3(14, .05, 8), 0); a.skills.equip("fly"); await wait(.1)
	A.keep = {skill_down = true, jump_held = true}; A.next = {skill = true}; await wait(1.2)
	ok("fly climbs and drains", a.flying and a.global_position.y > 4 and absf(a.sp - 74) < 2, "y %.1f sp %.0f" % [a.global_position.y, a.sp])
	put.call(a, Vector3(28, .05, 26), 0); a.skills.equip("anchor"); await wait(.1)
	put.call(a, Vector3(18.5, .05, 24), 0); await wait(.05)
	A.keep = {skill_down = true, aim_point = Vector3(14.8, 9.5, 20.3)}; A.next = {skill = true}; await wait(.2)
	ok("anchor readied, 35 SP", a.anchor_ready and a.sp < 67, "sp %.0f" % a.sp)
	A.keep = {aim_point = Vector3(14.8, 9.5, 20.3)}; top = 0
	for i in 70: await get_tree().physics_frame; top = maxf(top, a.global_position.y)
	ok("anchor pulls to target", top > 7, "y %.1f" % top)
	put.call(a, Vector3(19.3, .05, 22), 0); await wait(.05); A.next = {jump = true}; await wait(.4)
	A.keep = {skill_down = true}; A.next = {skill = true}; await wait(.05); A.next = {jump = true}; await wait(.05)
	ok("anchor board double jump", a.velocity.y > 10, "vy %.1f" % a.velocity.y)
	for q in [["shield", {ranged = true}, 0.0], ["metal", {ranged = true}, 4.0]]:
		put.call(a, Vector3(19.3, .05, 20), 0); put.call(b, Vector3(19.3, .05, 12), PI); a.skills.equip(q[0])
		A.keep = {skill_down = true}; A.next = {skill = true}; await wait(.15)
		var d: float = a.take_hit(20, b, q[1])
		ok(q[0] + " mitigates", absf(d - q[2]) < .1 and (q[0] != "metal" or absf(b.hp - 97) < .1), "20 -> %.0f, attacker hp %.1f" % [d, b.hp])
	put.call(a, Vector3(19.3, .05, 20), 0); put.call(b, far, 0); a.skills.equip("block"); A.next = {skill = true}; await wait(.2)
	ok("block wall", is_instance_valid(a.skills.wall)); if is_instance_valid(a.skills.wall): a.skills.wall.queue_free()
	await wait(.05)
	put.call(a, Vector3(19.3, .05, 20), 0); put.call(b, Vector3(19.3, .05, 10), 0); a.skills.equip("bind"); A.next = {skill = true}; await wait(.1)
	ok("bind snares", b.state == Fighter.S.BOUND)
	await wait(2.7); var still_bound := b.state == Fighter.S.BOUND; await wait(.4); ok("bind lasts 3 s", still_bound and b.state == Fighter.S.NORMAL)
	put.call(a, Vector3(19.3, .05, 20), 0); a.skills.equip("invis"); A.keep = {skill_down = true}; A.next = {skill = true}; await wait(1.1)
	ok("invisible", a.cloak > .9, "%.2f" % a.cloak)
	# --- weapons
	for w in DB.WEAPON_ORDER:
		var d: Dictionary = DB.WEAPONS[w]
		var ml: bool = d.kind == "melee"
		kit.call(a, w); put.call(a, Vector3(19.3, .05, 20), 0); put.call(b, Vector3(19.3, .05, 18.2 if ml else 11.0), PI)
		if w in ["smg", "revolver"]: put.call(b, Vector3(19.3, .05, 16), PI)
		if w == "sentry": put.call(b, Vector3(19.3, .05, 9), PI)
		var tot := [0.0]
		var cb := func(x, _f): tot[0] += x
		b.hurt.connect(cb)
		A.keep = {aim_point = b.chest()}; await wait(.1)
		A.next = {fire = true, fire_down = true}
		if w == "hmg": A.keep.fire_down = true; await wait(2.2); A.keep.fire_down = false
		if w == "rail": A.keep.fire_down = true; await wait(3.1); A.keep.erase("fire_down")
		if w == "cannon": A.keep.fire_down = true; await wait(2.1); A.keep.erase("fire_down")
		await wait(3.2 if w == "sentry" else (1.0 if ml else .7))
		var want: Array = {plasma = [34, 34], counter = [45, 60], bat = [68, 68], smg = [56, 70], revolver = [40, 75], semi = [42, 54], hmg = [22, 400], rail = [100, 120], cannon = [70, 90], sentry = [11, 60]}[w]
		ok("%s hits for %d-%d" % [d.name, want[0], want[1]], tot[0] >= want[0] - .5 and tot[0] <= want[1] + .5, "%.1f damage" % tot[0])
		if ml:
			put.call(a, Vector3(19.3, .05, 20), 0); put.call(b, Vector3(19.3, .05, 18.2), PI); tot[0] = 0.0
			A.next = {alt = true, fire = true} if d.alt != "guard" else {fire = true}
			if d.alt != "guard": A.next = {alt = true}
			A.keep = {fire_down = d.strong != ""} if d.alt == "guard" else {}
			await wait(1.4); ok("%s secondary/strong" % d.name, tot[0] > 0, "%.0f damage" % tot[0])
			put.call(b, Vector3(19.3, .05, 18.2), PI); put.call(a, Vector3(19.3, 2.6, 19.4), 0); a.combat.lag = 0; tot[0] = 0.0
			await wait(.05); a.coyote = 0; A.next = {fire = true}; await wait(.75)
			ok("%s air attack" % d.name, tot[0] > 0, "%.0f damage, victim state %d" % [tot[0], b.state])
			if w == "plasma":
				b.sp = 100; B.next = {move = Vector2(1, 0), jump = true}; await wait(.05)
				ok("stun break by dodge, 90 SP", b.state == Fighter.S.DODGE and b.sp < 12, "sp %.0f" % b.sp)
		b.hurt.disconnect(cb)
	if is_instance_valid(a.combat.sentry): a.combat.sentry.queue_free()
	kit.call(b, "counter"); put.call(a, Vector3(19.3, .05, 20), 0); kit.call(a, "plasma"); put.call(b, Vector3(19.3, .05, 18.4), PI); a.combat.lag = 0; b.combat.lag = 0
	B.keep = {alt_down = true}; await wait(.1); A.next = {fire = true}; await wait(.25)
	ok("counter guard stuns attacker", a.state == Fighter.S.STUN and b.hp == 100)
	await wait(.4); ok("guard answers with a riposte", a.hp <= 55.5, "hp %.0f" % a.hp)
	put.call(b, Vector3(30, .05, 3), 0); b.last_hit_by = a; b.damagers[a] = g.clock; b.knock(Vector3(15, 3, 0)); await wait(.4)
	ok("wall slam +16", absf(b.hp - 84) < .1, "hp %.0f" % b.hp)
	# --- body volumes: rays from the front at set heights and offsets
	put.call(b, Vector3(19.3, .05, 11), PI); put.call(a, Vector3(19.3, .05, 20), 0); await wait(.4)
	var hy: float = (b.rig.global_transform * b.rig.pos.head).y + .1
	var probe := func(x: float, y: float) -> Array: return b.hurt_ray(Vector3(19.3 + x, y, 20), Vector3.FORWARD, 30)
	var head: Array = [-1, false]
	for x in range(-3, 4): if probe.call((b.rig.global_transform * b.rig.pos.head).x - 19.3 + x * .05, hy)[1]: head = [1, true]
	ok("head volume", head[1])
	ok("torso is not a headshot", probe.call(0, 1.05)[0] > 0 and not probe.call(0, 1.05)[1])
	ok("shots past the body miss", probe.call(.75, .9)[0] < 0 and probe.call(0, 2.1)[0] < 0)
	# --- rules
	var k0 := a.kills
	put.call(b, Vector3(5, -8, -26), 0); b.last_hit_by = a; b.damagers[a] = g.clock; b.global_position = Vector3(4.8, -9, 24.5); await wait(1.0)
	ok("fall is a kill for the last attacker", not b.alive() and a.kills == k0 + 1 and a.points == a.kills * 2)
	await wait(7.1); ok("respawn after 7 s, protected", b.alive() and b.invuln > 2)
	g.left = .05; await wait(.2); ok("match ends on the timer", g.mode == Game.M.OVER)
	print("RESULT %d/%d passed" % [checks - fails, checks])
	get_tree().quit(1 if fails else 0)

func _sim() -> void:
	var nav := g.nav
	print("nav: %d points, %d jump edges" % [nav.astar.get_point_count(), nav.jump_edges.size()])
	var unreach := []
	for s in g.arena.spawns:
		if nav.path(g.arena.spawns[0], s).is_empty() or nav.path(s, g.arena.spawns[0]).is_empty(): unreach.append(s)
	var hi := {}
	for i in nav.astar.get_point_count():
		var y := snappedf(nav.pos(i).y, .5)
		if not nav.astar.get_id_path(nav.nearest(g.arena.spawns[0]), i).is_empty(): hi[y] = hi.get(y, 0) + 1
	print("unreachable spawns: ", unreach, "\nreachable nodes by height: ", hi)
	g.start_match()
	g.count = .01
	var dmg := {}; var kills := {}; var hows := {}; var st := {}; var heights := {}
	var kicks := [0]; var skills := {}; var dodge := [0]; var still := 0; var samples := 0
	var prev := {}
	for f in g.fighters:
		f.hurt.connect(func(x, by):
			if by:
				var w: String = by.combat.wid()
				dmg[w] = dmg.get(w, 0) + x
				if f.hp <= 0: kills[w] = kills.get(w, 0) + 1)
	while g.mode != Game.M.OVER:
		await get_tree().physics_frame
		for f in g.fighters:
			if f.state != prev.get(f, -1):
				if f.state == Fighter.S.DODGE: dodge[0] += 1
				if f.state == Fighter.S.DEAD and f.global_position.y < -10: hows.fall = hows.get("fall", 0) + 1
				prev[f] = f.state
			if not f.alive(): continue
			samples += 1
			if f.rig.kick_n == "wall" and f.rig.kick_t < .017: kicks[0] += 1
			if f.skills.active_t > 0 and f.skills.active and f.skills.active_t < .017: skills[f.skills.id] = skills.get(f.skills.id, 0) + 1
			if f.velocity.length() < .3 and f.state == Fighter.S.NORMAL: still += 1
			var b := "pit" if f.global_position.y < -.5 else ("ground" if f.global_position.y < 3 else ("roof" if f.global_position.y < 5.4 else ("upper" if f.global_position.y < 9 else "top")))
			heights[b] = heights.get(b, 0) + 1
	print("damage ", dmg, "\nkills ", kills, "\nfall deaths ", hows, " wallkicks ", kicks, " dodges ", dodge, " skills ", skills)
	print("standing still %.1f%%" % (100.0 * still / samples), "  time by height ", heights)
	for f in g.ranking(): print("%-8s pts %d k %d a %d d %d  %s %s" % [f.pname, f.points, f.kills, f.assists, f.deaths, f.combat.loadout, f.skills.id])
	get_tree().quit()

func _snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(g.args.out + "/" + n + ".png")

func _shots() -> void:
	await get_tree().create_timer(.6).timeout
	await _snap("0_menu")
	g.start_match(); g.count = .01
	var c := Camera3D.new()
	c.far = 260; c.fov = 70
	g.add_child(c)
	c.make_current()
	var views := [[Vector3(29, 14, 33), Vector3(0, 2, 0)], [Vector3(16, 3, 26), Vector3(4, 4, -6)], [Vector3(-10, 8.5, 20), Vector3(16, 4, -8)], [Vector3(0, 16, 26), Vector3(0, 6, -4)], [Vector3(24, 2, 18), Vector3(23, 2, -20)]]
	for i in views.size():
		c.look_at_from_position(views[i][0], views[i][1])
		await get_tree().create_timer(.25).timeout
		await _snap("1_view%d" % i)
	c.queue_free()
	if g.pc:
		g.pc.cam.make_current()
		g.player.brain = BotBrain.new(g.player, .7)
		var br = g.player.brain
		var t := 0.0; var n := 0; var next := 1.5; var frames := 0; var t0 := Time.get_ticks_msec()
		while n < 10:
			await get_tree().process_frame
			frames += 1
			g.pc.yaw = lerp_angle(g.pc.yaw, g.player.yaw, .2); g.pc.pitch = lerpf(g.pc.pitch, g.player.pitch, .2)
			t = (Time.get_ticks_msec() - t0) / 1000.0
			if t > next:
				next += 1.6
				await _snap("2_play%d" % n)
				n += 1
		print("avg fps %.0f" % (frames / t))
	# character line-up
	g.mode = Game.M.COUNT; g.count = 99
	var cc := Camera3D.new()
	g.add_child(cc); cc.fov = 32
	cc.make_current()
	for i in 5:
		var f := g.fighters[i]
		f.spawn_at(Vector3(14.5 + i * 1.3, .02, 21), PI)
		f.invuln = 0; f.combat.loadout = [["plasma", "smg", "rail"], ["cannon", "smg", "rail"], ["bat", "smg", "rail"], ["semi", "smg", "rail"], ["counter", "smg", "rail"]][i]
		f.combat.reset(); f.yaw = PI; f.velocity = Vector3.DOWN * 3; f.move_and_slide(); f.velocity = Vector3.ZERO; f.rig.tick(); f.sprinting = false; f.pitch = 0; f.rig.flash = 0
		for k in 40: f.rig.animate(.016)
	cc.look_at_from_position(Vector3(17.1, 1.4, 27.5), Vector3(17.1, .95, 21))
	g.hud.visible = false
	await get_tree().create_timer(1.0).timeout
	await _snap("3_cast")
	cc.look_at_from_position(Vector3(17.75, 1.5, 24.6), Vector3(17.75, 1.3, 21))
	await get_tree().create_timer(.2).timeout
	await _snap("3_face")
	cc.look_at_from_position(Vector3(17.1, 1.4, 14.5), Vector3(17.1, .95, 21))
	await get_tree().create_timer(.2).timeout
	await _snap("3_back")
	get_tree().quit()

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k; e.keycode = k; e.pressed = down
	Input.parse_input_event(e)

func click(b: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = b; e.pressed = down
	Input.parse_input_event(e)

func _input_test() -> void:
	g.hud._pick("bat"); g.hud._pick("smg"); g.hud._pick("rail"); g.hud._skill("fly")
	g.hud._go()
	for i in range(1, 5): # park the bots
		var pu := Puppet.new(); pu.f = g.fighters[i]; g.fighters[i].brain = pu
	g.count = .02
	await wait(.2)
	var p := g.player
	ok("menu starts match with chosen loadout", g.running() and p.combat.loadout == ["bat", "smg", "rail"] and p.skills.id == "fly", str(p.combat.loadout))
	p.global_position = Vector3(19.3, .05, 26); g.pc.yaw = 0
	key(KEY_W, true); await wait(.3)
	ok("W runs forward", p.velocity.z < -6, str(p.velocity))
	key(KEY_W, false); await wait(.05); key(KEY_W, true); await wait(.3)
	ok("double-tap W sprints", p.sprinting and p.velocity.z < -10, str(p.velocity))
	key(KEY_SPACE, true); await wait(.1); key(KEY_SPACE, false)
	ok("Space jumps", not p.is_on_floor() and p.velocity.y > 5)
	key(KEY_W, false); await wait(1.0)
	key(KEY_D, true); await wait(.05); key(KEY_SPACE, true); await wait(.08); key(KEY_SPACE, false); key(KEY_D, false)
	ok("D+Space dodges", p.state == Fighter.S.DODGE)
	await wait(.8)
	var y := g.pc.yaw
	var m := InputEventMouseMotion.new(); m.relative = Vector2(200, 0); Input.parse_input_event(m); await wait(.1)
	ok("mouse turns", absf(g.pc.yaw - y) > .3, "%.2f rad" % (g.pc.yaw - y))
	key(KEY_2, true); await wait(.05); key(KEY_2, false); await wait(.35)
	click(MOUSE_BUTTON_LEFT, true); await wait(.1); click(MOUSE_BUTTON_LEFT, false)
	ok("2 selects SMG, LMB fires", p.combat.wid() == "smg" and p.combat.mags[1] < 30, "mag %d" % p.combat.mags[1])
	key(KEY_SHIFT, true); await wait(.3)
	ok("Shift flies", p.flying); key(KEY_SHIFT, false); await wait(.1)
	key(KEY_G, true); await wait(.05); key(KEY_G, false)
	ok("G changes ability mid-match", p.skills.id == "anchor", p.skills.id)
	key(KEY_ESCAPE, true); key(KEY_ESCAPE, false)
	await get_tree().create_timer(.15, true).timeout
	ok("Esc pauses", get_tree().paused and g.hud.menu.visible)
	g.hud._pick("cannon")
	key(KEY_ESCAPE, true); key(KEY_ESCAPE, false)
	await get_tree().create_timer(.15, true).timeout
	ok("Esc resumes", not get_tree().paused and not g.hud.menu.visible)
	p.die(null, "hit"); await wait(7.2)
	ok("new loadout after respawn", p.alive() and p.combat.loadout.has("cannon"), str(p.combat.loadout))
	g.left = .02; await wait(.2)
	ok("results shown", g.hud.results.visible)
	g.start_match(); await wait(.1)
	ok("rematch resets", g.mode == Game.M.COUNT and p.points == 0 and not g.hud.results.visible)
	print("RESULT %d/%d passed" % [checks - fails, checks])
	get_tree().quit(1 if fails else 0)

func _perf() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	g.start_match(); g.count = .01
	g.player.brain = BotBrain.new(g.player, .7)
	var env: Environment = g.arena.find_children("*", "WorldEnvironment", true, false)[0].environment
	var sun: DirectionalLight3D = g.arena.find_children("*", "DirectionalLight3D", true, false)[0]
	var cam := Camera3D.new(); g.add_child(cam); cam.fov = 78; cam.make_current(); cam.look_at_from_position(Vector3(29, 9, 30), Vector3(0, 1, 0))
	var outlines := func(on: bool):
		for f in g.fighters: for m in f.rig.mats: if m.next_pass or m.has_meta("np"):
			if not m.has_meta("np"): m.set_meta("np", m.next_pass)
			m.next_pass = m.get_meta("np") if on else null
	var tests := {
		base = func(_o): pass,
		no_ssao = func(o): env.ssao_enabled = not o,
		no_msaa = func(o): get_viewport().msaa_3d = Viewport.MSAA_DISABLED if o else Viewport.MSAA_2X,
		no_shadow = func(o): sun.shadow_enabled = not o,
		no_glow = func(o): env.glow_enabled = not o,
		no_outline = func(o): outlines.call(not o),
		no_chars = func(o): for f in g.fighters: f.visible = not o,
		no_omni = func(o): for l in g.arena.find_children("*", "OmniLight3D", true, false): l.visible = not o,
		half_px = func(o): get_viewport().scaling_3d_scale = .5 if o else 1.0,
		base2 = func(_o): pass}
	await wait(.5)
	for n in tests:
		tests[n].call(true)
		await get_tree().create_timer(.4).timeout
		var t0 := Time.get_ticks_usec(); var k := 0
		while Time.get_ticks_usec() - t0 < 1500000: await get_tree().process_frame; k += 1
		print("%-11s %5.2f ms  draws %d  prims %dk  cpu %.2f ms" % [n, (Time.get_ticks_usec() - t0) / 1000.0 / k, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000, Performance.get_monitor(Performance.TIME_PROCESS) * 1000])
		tests[n].call(false)
	get_tree().quit()
