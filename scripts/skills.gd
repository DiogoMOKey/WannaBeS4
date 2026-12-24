class_name Skills
extends Node
## One equipped ability, driven by the skill key (press / hold / release) and paid for in SP.
var f: Fighter
var id := "anchor"
var active := false
var active_t := 0.0
var wall: Breakable
var board: MeshInstance3D
var barrier: MeshInstance3D
var anchor_wait := 0.0             # start-up after release
var rope: MeshInstance3D

func _ready() -> void:
	board = Mats.box(f, Vector3(.42, .05, 1.1), Vector3(0, -.02, 0), Mats.slot("accent", DB.SKILLS.anchor.col, Mats.WHITE))
	board.visible = false
	barrier = MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 1.25; s.height = 2.5; s.radial_segments = 24; s.rings = 12
	barrier.mesh = s
	barrier.scale = Vector3(1, 1, .45)
	barrier.material_override = Mats.energy(DB.SKILLS.shield.col, 1.2, true)
	barrier.visible = false
	f.add_child(barrier)

func reset() -> void:
	stop()
	f.anchor_ready = false
	anchor_wait = 0
	f.cloak = 0

func equip(n: String) -> void:
	if n == id: return
	reset()
	id = n

func d() -> Dictionary: return DB.SKILLS[id]
func busy_hands() -> bool: return f.anchor_ready or f.shield_on

func interrupt() -> void:
	stop()
	f.anchor_ready = false
	anchor_wait = 0
	anchor_done()

func stop() -> void:
	active = false
	f.flying = false
	f.shield_on = false
	f.metal = false
	if barrier: barrier.visible = false
	if board: board.visible = false

func tick(dt: float) -> void:
	var c := f.cmd
	if active: active_t += dt
	if id != "invis" or not active: f.cloak = move_toward(f.cloak, 0, dt * 5)
	if anchor_wait > 0:
		anchor_wait -= dt
		if anchor_wait <= 0: _fire_anchor()
	if f.anchor_ready or f.state == Fighter.S.ANCHOR:
		board.visible = true
		board.rotation.y = f.yaw
		if f.state == Fighter.S.ANCHOR: Fx.puff(f.global_position, DB.SKILLS.anchor.col)
	else: board.visible = false
	if not f.can_act() or f.combat.plunging(): return
	if f.state == Fighter.S.BOUND and id in ["fly", "anchor"]: return # rooted
	match id:
		"fly", "shield", "metal", "invis": _hold(c, dt)
		"anchor": _anchor(c)
		"block": if c.skill and f.spend(d().start): _block()
		"bind": if c.skill and f.sp >= d().start: _bind()

func _hold(c: Cmd, dt: float) -> void:
	if not active:
		if not c.skill or f.combat.attacking() or not f.spend(d().start): return
		active = true
		active_t = 0
		if f.state == Fighter.S.DODGE: f.state = Fighter.S.NORMAL
		match id:
			"fly":
				f.wall_wait = 0
				Sfx.at("fly", f.global_position)
				Fx.ring(f.global_position, DB.SKILLS.fly.col, 1.6, .4)
			"metal": Sfx.at("guard", f.global_position, .5)
			_: Sfx.at("skill", f.global_position)
	if active_t >= d().get("delay", 0.0): f.sp -= float(d().drain) * dt
	if not c.skill_down or f.sp <= 0:
		f.sp = maxf(f.sp, 0)
		stop()
		return
	f.flying = id == "fly"
	f.shield_on = id == "shield"
	f.metal = id == "metal"
	if f.metal: f.hp = minf(DB.HP, f.hp + float(d().heal) * dt)
	if id == "invis":
		var spd := Vector2(f.velocity.x, f.velocity.z).length()
		var want := .97 if spd < 1 else (.85 if spd < 9 else .7)
		f.cloak = move_toward(f.cloak, want, dt / float(d().fade))
	barrier.visible = f.shield_on
	if f.shield_on:
		barrier.position = Vector3(0, 1.0, 0) + f.fwd() * .75
		barrier.rotation.y = f.yaw

func _anchor(c: Cmd) -> void:
	if f.state == Fighter.S.ANCHOR: return
	if c.skill and not f.anchor_ready and anchor_wait <= 0 and f.spend(d().start):
		f.anchor_ready = true
		f.combat.cancel_attack()
		if not f.is_on_floor(): f.velocity.y = maxf(f.velocity.y, 1.5) # the board catches you
		Sfx.at("switch", f.global_position, .6)
	if f.anchor_ready and not c.skill_down:
		f.anchor_ready = false
		anchor_wait = d().wait

## Hopping off the readied board: the anchor "double jump". It uses the anchor up.
func board_jump() -> void:
	f.anchor_ready = false
	f.velocity.y = Fighter.JUMP_V
	f.rig.kick("jump")
	Fx.ring(f.global_position, DB.SKILLS.anchor.col, 1.4, .35)
	Sfx.at("walljump", f.global_position, .85)

func _fire_anchor() -> void:
	if not f.can_act() or f.state == Fighter.S.BOUND: return
	var reach: float = DB.SKILLS.anchor.reach
	var dir := (f.cmd.aim_point - f.chest()).normalized()
	var r := f.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(f.chest(), f.chest() + dir * reach, 1 | 4))
	Sfx.at("anchor", f.global_position)
	if not r: # nothing to hook
		Fx.tracer(f.chest(), f.chest() + dir * reach, DB.SKILLS.anchor.col, .06)
		return
	Fx.ring(r.position, DB.SKILLS.anchor.col, 1.2, .4, r.normal)
	f.start_anchor(r.position + r.normal * .6)
	if rope: rope.queue_free()
	rope = MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = .025; m.bottom_radius = .025; m.height = 1.0; m.radial_segments = 5
	rope.mesh = m
	rope.material_override = Mats.glow(DB.SKILLS.anchor.col, 3.0)
	rope.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	Game.inst.world.add_child(rope)

func _process(_dt: float) -> void:
	if rope and f.state == Fighter.S.ANCHOR:
		Fx.stretch(rope, f.get_global_transform_interpolated().origin + Vector3(0, 1.1, 0), f.anchor_to)

func anchor_done() -> void:
	if rope:
		rope.queue_free()
		rope = null

func _block() -> void:
	if is_instance_valid(wall): wall._break()
	wall = Breakable.new()
	wall.rebuild = -1
	wall.life = d().life
	wall.max_hp = d().hp; wall.hp = wall.max_hp
	Game.inst.world.add_child(wall)
	var air := not f.is_on_floor()
	wall.make(Vector3(3.2, .3, 3.2) if air else Vector3(3.4, 2.7, .35), Mats.energy(DB.SKILLS.block.col, .9, true), DB.SKILLS.block.col, 8)
	wall.global_position = f.global_position + (Vector3(0, -.35, 0) if air else f.fwd() * 1.7 + Vector3(0, 1.35, 0))
	wall.rotation.y = f.yaw
	wall.reset_physics_interpolation()
	if air: f.velocity.y = maxf(f.velocity.y, 0)
	Fx.ring(wall.global_position, DB.SKILLS.block.col, 2.2, .4)
	Sfx.at("skill", f.global_position)

func _bind() -> void:
	var dir := (f.cmd.aim_point - f.eye()).normalized()
	var best: Fighter = null
	var ba := deg_to_rad(9)
	for o in Game.inst.fighters:
		if o == f or not o.alive() or o.invuln > 0: continue
		var v: Vector3 = o.chest() - f.eye()
		if v.length() < d().reach and dir.angle_to(v) < ba and f.combat._clear_line(o.chest()):
			ba = dir.angle_to(v)
			best = o
	f.spend(d().start)
	Sfx.at("skill", f.global_position, .7)
	Fx.tracer(f.chest(), best.chest() if best else f.eye() + dir * float(d().reach), DB.SKILLS.bind.col, .12)
	if best:
		best.bind(d().time)
		best.last_hit_by = f
		best.damagers[f] = Game.inst.clock
		for i in 3: Fx.ring(best.global_position + Vector3(0, .4 + i * .5, 0), DB.SKILLS.bind.col, 1.0, 3.0)
