class_name Fighter
extends CharacterBody3D
## Movement state machine, health/SP and hit reactions. Weapons live in Combat, abilities in Skills.

enum S { NORMAL, DODGE, STUN, KNOCK, DOWN, ANCHOR, BOUND, DEAD }

# --- movement tuning (metres, seconds) ---
const RUN := 1100 * DB.U            # 6.5 m/s
const SPRINT := RUN * 1.5
const SIDE := 0.95
const BACK := 0.90
const GROUND_ACCEL := 95.0         # (est)
const GROUND_FRICTION := 42.0      # (est) bleeds speed above the current cap; bunny hopping avoids it
const AIR_ACCEL := 40.0            # (est)
const AIR_DRAG := 2.2              # (est)
const GRAVITY := 7500 * DB.U
const FALL_MAX := 7500 * DB.U
const JUMP_V := 2700 * DB.U        # 2.9 m high, 0.72 s in the air
const LAND_RATE := 0.6             # speed after touching down, unless you jump again at once
const LAND_TIME := 0.3
const DODGE_V := 2250 * DB.U
const DODGE_DECEL := 4500 * DB.U
const DODGE_CORE := 0.225          # after this, jump, sprint, skills and attacks cancel the rest
const DODGE_TIME := DODGE_CORE + 0.375
const WALL_UP := 3125 * DB.U
const WALL_WAIT := 0.2             # feet plant on the wall before the kick
const WALL_OUT := 8.6              # (est)
const WALL_REACH := 0.95
const COYOTE := 0.10
const BUFFER := 0.13
const EYE := 1.5

var idx := 0
var pname := ""
var is_player := false
var brain                          # PlayerController or BotBrain; needs think(dt)
var cmd := Cmd.new()
var combat: Combat
var skills: Skills
var rig: Rig

var hp := DB.HP
var sp := DB.SP
var state := S.NORMAL
var state_t := 0.0
var yaw := 0.0
var pitch := 0.0
var invuln := 0.0
var kills := 0
var assists := 0
var deaths := 0
var points := 0
var respawn_t := 0.0
var sprinting := false
var flying := false
var anchor_ready := false
var guard := false
var metal := false
var shield_on := false
var cloak := 0.0                   # 0 visible .. 1 invisible
var coyote := 0.0
var jump_buf := 0.0
var wall_cd := 0.0
var dodge_dir := Vector3.ZERO
var dodge_side := 0.0
var anchor_to := Vector3.ZERO
var land_t := 0.0
var land_slow := 0.0
var slow_t := 0.0                  # movement halved while > 0
var wall_wait := 0.0
var wall_n := Vector3.ZERO
var push_dir := Vector3.ZERO
var push_v := 0.0
var push_a := 0.0
var push_t := 0.0
var last_hit_by: Fighter
var damagers := {}                 # Fighter -> time of last hit, for assists
var was_floor := true
var fall_v := 0.0
var regen_block := 0.0
var shape: CollisionShape3D

signal hurt(amount: float, from: Fighter)
signal dealt(amount: float, crit: bool, to: Node3D, killed: bool)

func setup(i: int, player: bool) -> void:
	idx = i
	is_player = player
	pname = DB.CAST[i].name
	name = "Fighter%d" % i
	collision_layer = 2
	collision_mask = 1 | 4 | 8
	floor_max_angle = deg_to_rad(50)
	floor_snap_length = 0.35
	shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.38
	cap.height = 1.75
	shape.shape = cap
	shape.position.y = 0.875
	add_child(shape)
	rig = Rig.new()
	add_child(rig)
	rig.build(self, DB.CAST[i])
	combat = Combat.new()
	combat.f = self
	add_child(combat)
	skills = Skills.new()
	skills.f = self
	add_child(skills)

func chest() -> Vector3: return global_position + Vector3(0, 1.05, 0)
func eye() -> Vector3: return global_position + Vector3(0, EYE, 0)
func fwd() -> Vector3: return Vector3(-sin(yaw), 0, -cos(yaw))
func alive() -> bool: return state != S.DEAD
func can_act() -> bool: return state in [S.NORMAL, S.DODGE, S.ANCHOR, S.BOUND] # a snared fighter can still fight

func spawn_at(p: Vector3, y: float) -> void:
	global_position = p
	velocity = Vector3.ZERO
	yaw = y
	cmd.clear()
	cmd.yaw = y
	hp = DB.HP
	sp = DB.SP
	state = S.NORMAL
	state_t = 0.0
	invuln = 3.0
	damagers.clear()
	last_hit_by = null
	jump_buf = 0.0
	slow_t = 0.0; land_slow = 0.0; wall_wait = 0.0; push_t = 0.0
	shape.set_deferred("disabled", false)
	combat.reset()
	skills.reset()
	rig.visible = true
	rig.on_spawn()
	reset_physics_interpolation()
	if brain: brain.on_spawn()
	Fx.ring(p + Vector3(0, .1, 0), DB.CAST[idx].accent, 2.2, .6)
	Fx.pillar(p, DB.CAST[idx].accent)
	Sfx.at("spawn", p)

func _physics_process(dt: float) -> void:
	if not Game.inst.running():
		return
	if state == S.DEAD:
		respawn_t -= dt
		if brain: brain.think_dead(dt)
		if respawn_t <= 0.0:
			Game.inst.respawn(self)
		return
	brain.think(dt)
	yaw = cmd.yaw
	pitch = cmd.pitch
	state_t += dt
	invuln = maxf(0, invuln - dt)
	wall_cd = maxf(0, wall_cd - dt)
	land_t = maxf(0, land_t - dt)
	regen_block = maxf(0, regen_block - dt)
	land_slow = maxf(0, land_slow - dt)
	slow_t = maxf(0, slow_t - dt)
	jump_buf = BUFFER if cmd.jump else maxf(0, jump_buf - dt)
	coyote = COYOTE if is_on_floor() else maxf(0, coyote - dt)

	skills.tick(dt)
	combat.tick(dt)
	match state:
		S.NORMAL: _normal(dt)
		S.DODGE: _dodge(dt)
		S.STUN, S.BOUND: _helpless(dt)
		S.KNOCK: _knock(dt)
		S.DOWN: _down(dt)
		S.ANCHOR: _anchor(dt)

	if push_t > 0:
		push_t -= dt
		push_v = maxf(0, push_v - push_a * dt)
		move_and_collide(push_dir * push_v * dt)
	var pre := velocity
	fall_v = minf(0.0, velocity.y) if not is_on_floor() else fall_v
	move_and_slide()
	if state == S.KNOCK: _check_slam(pre)
	elif state == S.ANCHOR and get_slide_collision_count() > 0 and state_t > 0.12: _end_anchor(true)
	if is_on_floor() and not was_floor: _on_land()
	was_floor = is_on_floor()

	var busy := sprinting or skills.active or anchor_ready or regen_block > 0
	if not busy: sp = minf(DB.SP, sp + DB.SP_REGEN * dt)
	if global_position.y < Arena.KILL_Y: die(null, "fall")
	if state != S.DEAD: rig.tick()

func _wish() -> Vector3:
	var w := Basis(Vector3.UP, yaw) * Vector3(cmd.move.x, 0, cmd.move.y)
	return w.normalized() if w.length() > 0.1 else Vector3.ZERO

func _normal(dt: float) -> void:
	var wish := _wish()
	if metal: wish = Vector3.ZERO
	var heavy: bool = combat.heavy()
	# Sprint is a forward dash; it can also be started in mid-air to recover momentum.
	var can_sprint: bool = cmd.sprint and cmd.move.y < -0.1 and sp > 1.0 and not heavy and not guard and not metal and not flying and combat.sprint_ok()
	if can_sprint and not sprinting:
		if not is_on_floor(): # air dash kick
			var h := Vector3(velocity.x, 0, velocity.z)
			var along := h.dot(wish)
			if along < SPRINT * .85: velocity += wish * minf(SPRINT * .85 - along, 7.0)
			Fx.burst(chest(), DB.CAST[idx].accent, 6, 3.0)
	sprinting = can_sprint
	if sprinting: sp = maxf(0, sp - DB.COST_SPRINT * dt)

	if wall_wait > 0:
		wall_wait -= dt
		velocity = velocity.move_toward(Vector3.ZERO, 160 * dt)
		if wall_wait <= 0: _wall_launch(wish)
		return
	if flying:
		_fly(dt, wish)
		return
	if combat.drives_motion(dt): # dash-stab or plunge own the velocity
		return

	var cap: float = (SPRINT if sprinting else RUN) * combat.move_factor()
	if cmd.crouch and is_on_floor() and not sprinting: cap *= 0.5
	if cmd.move.y > .3: cap *= BACK
	elif absf(cmd.move.x) > .5 and absf(cmd.move.y) < .3: cap *= SIDE
	if land_slow > 0 and is_on_floor(): cap *= LAND_RATE
	if slow_t > 0: cap *= .5
	var h := Vector3(velocity.x, 0, velocity.z)
	if is_on_floor() and jump_buf <= 0:
		if h.length() > cap + 0.1: # carried momentum bleeds off, steerable
			var sp_now := maxf(cap, h.length() - GROUND_FRICTION * dt)
			h = h.move_toward(wish * sp_now, GROUND_ACCEL * dt)
		else:
			h = h.move_toward(wish * cap, GROUND_ACCEL * dt)
	elif not is_on_floor():
		var lim := maxf(h.length() - AIR_DRAG * dt, cap)
		h = (h + wish * AIR_ACCEL * dt).limit_length(lim)
	velocity.x = h.x
	velocity.z = h.z
	if not is_on_floor(): _gravity(dt)
	if metal: return
	_try_jump(wish)

func _gravity(dt: float) -> void:
	velocity.y = maxf(velocity.y - GRAVITY * dt, -FALL_MAX)

func _try_jump(wish: Vector3) -> void:
	if jump_buf <= 0: return
	if is_on_floor() or coyote > 0:
		# Pure A/D + Space is the dodge; anything with W or S is a jump.
		if absf(cmd.move.x) > .5 and absf(cmd.move.y) < .3 and state != S.DODGE and not combat.heavy() and is_on_floor():
			if sp >= DB.COST_DODGE:
				_start_dodge(signf(cmd.move.x))
				return
		_jump()
	elif anchor_ready:
		skills.board_jump()
		jump_buf = 0
	elif wall_cd <= 0:
		var n := find_wall()
		if n != Vector3.ZERO and spend(DB.COST_WALLJUMP): _wall_jump(n, wish)

func _jump() -> void:
	velocity.y = JUMP_V 
	jump_buf = 0
	coyote = 0
	wall_cd = 0.12
	land_slow = 0
	rig.kick("jump")
	Sfx.at("jump", global_position)

func find_wall() -> Vector3:
	var space := get_world_3d().direct_space_state
	var best := Vector3.ZERO
	var bd := 99.0
	for h in [0.35, 1.0]:
		for i in 8:
			var a := yaw + i * PI / 4
			var from := global_position + Vector3(0, h, 0)
			var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(sin(a), 0, cos(a)) * WALL_REACH, 1 | 4 | 8)
			var r := space.intersect_ray(q)
			if r and absf(r.normal.y) < 0.35:
				var d := from.distance_to(r.position)
				if d < bd:
					bd = d
					best = Vector3(r.normal.x, 0, r.normal.z).normalized()
	return best

## The kick starts with a short plant on the wall; the direction held at launch decides where it goes.
func _wall_jump(n: Vector3, _wish_dir: Vector3) -> void:
	wall_n = n
	wall_wait = WALL_WAIT
	wall_cd = WALL_WAIT + .2
	jump_buf = 0
	wall_h = Vector3(velocity.x, 0, velocity.z)
	combat.cancel_plunge()
	Fx.burst(global_position - n * .3 + Vector3(0, .4, 0), Color(1, 1, 1), 8, 4.0)

var wall_h := Vector3.ZERO          # speed carried into the plant
func _wall_launch(wish: Vector3) -> void:
	var tangent := wall_h - wall_n * wall_h.dot(wall_n)
	var h := tangent + wall_n * WALL_OUT + wish * 3.0
	if wish.dot(wall_n) < -0.55: h = tangent * 0.6 + wall_n * 3.2 # pushing into the wall: tight kick for climbing
	velocity = Vector3(h.x, WALL_UP, h.z)
	wall_wait = 0
	rig.kick("wall")
	Fx.ring(chest() - wall_n * .4, DB.CAST[idx].accent, 1.1, .3, wall_n)
	Sfx.at("walljump", global_position)

func _start_dodge(side: float) -> void:
	spend(DB.COST_DODGE)
	jump_buf = 0
	state = S.DODGE
	state_t = 0
	dodge_side = side
	dodge_dir = Basis(Vector3.UP, yaw) * Vector3(side, 0, 0)
	velocity = dodge_dir * DODGE_V + Vector3(0, 2.0, 0)
	sprinting = false
	combat.cancel_attack()
	rig.kick("dodge")
	Fx.burst(global_position + Vector3(0, .2, 0), Color(1, 1, 1), 6, 3.0)
	Sfx.at("dodge", global_position)

func _dodge(dt: float) -> void:
	var s := maxf(0, DODGE_V - DODGE_DECEL * state_t)
	velocity.x = dodge_dir.x * s
	velocity.z = dodge_dir.z * s
	_gravity(dt)
	# Cancels: jump keeps the momentum, sprint snaps forward, wall-kick chains off walls.
	if state_t > DODGE_CORE and jump_buf > 0:
		if is_on_floor() or coyote > 0:
			state = S.NORMAL
			_jump()
			return
		var n := find_wall()
		if n != Vector3.ZERO and spend(DB.COST_WALLJUMP):
			state = S.NORMAL
			_wall_jump(n, _wish())
			return
	if state_t > DODGE_CORE and cmd.sprint and cmd.move.y < -.1:
		state = S.NORMAL
		return
	if state_t >= DODGE_TIME:
		state = S.NORMAL

func _fly(dt: float, wish: Vector3) -> void:
	var d: Dictionary = DB.SKILLS.fly
	var up := 0.0
	if skills.active_t < .5: up = d.rise
	elif cmd.jump_held: up = d.climb
	elif cmd.crouch: up = -d.rise
	var t := wish * RUN * float(d.speed)
	velocity.x = move_toward(velocity.x, t.x, 30 * dt)
	velocity.z = move_toward(velocity.z, t.z, 30 * dt)
	velocity.y = move_toward(velocity.y, up, 60 * dt)
	# A wall kick still works out of flight.
	if cmd.jump and wall_cd <= 0 and not is_on_floor():
		var n := find_wall()
		if n != Vector3.ZERO and spend(DB.COST_WALLJUMP):
			skills.stop()
			_wall_jump(n, wish)

func start_anchor(to: Vector3) -> void:
	state = S.ANCHOR
	state_t = 0
	anchor_to = to
	sprinting = false
	combat.cancel_plunge()
	rig.kick("jump")

func _anchor(dt: float) -> void:
	var d := anchor_to - chest()
	velocity = velocity.lerp(d.normalized() * float(DB.SKILLS.anchor.speed), minf(1, 18 * dt))
	if cmd.jump: # bail out early and keep the speed
		_end_anchor(false)
		velocity.y = maxf(velocity.y * .5, 0) + JUMP_V * .8
		return
	if d.length() < 1.3 or state_t > 1.6: _end_anchor(true)

func _end_anchor(arrived: bool) -> void:
	state = S.NORMAL
	skills.anchor_done()
	var h := Vector3(velocity.x, 0, velocity.z)
	if arrived:
		h = h.limit_length(5)
		velocity.y = 9.5
	else:
		h = h.limit_length(SPRINT * 1.4)
	velocity.x = h.x
	velocity.z = h.z

func _helpless(dt: float) -> void:
	velocity.x = move_toward(velocity.x, 0, 40 * dt)
	velocity.z = move_toward(velocity.z, 0, 40 * dt)
	_gravity(dt)
	# Dodging out of a stun costs 90 SP.
	if state == S.STUN and cmd.jump and absf(cmd.move.x) > .5 and sp >= DB.COST_STUN_BREAK:
		sp -= DB.COST_STUN_BREAK - DB.COST_DODGE
		_start_dodge(signf(cmd.move.x))
		return
	if state_t >= stun_len: state = S.NORMAL

var stun_len := 0.0
func stun(t: float) -> void:
	if invuln > 0 or not alive() or metal: return
	_interrupt()
	state = S.STUN
	state_t = 0
	stun_len = t

func bind(t: float) -> void:
	if invuln > 0 or not alive() or metal: return
	_interrupt()
	velocity = Vector3.ZERO
	state = S.BOUND
	state_t = 0
	stun_len = t

## Rooted in place for a moment by a heavy melee hit.
func hold(t: float) -> void: stun(t)

func flinch(t: float) -> void:
	if metal: return
	slow_t = maxf(slow_t, t)
	combat.charge = 0
	sprinting = false

func shove(dir: Vector3, p: Array) -> void:
	if metal: return
	dir.y = 0
	push_dir = dir.normalized()
	push_t = p[0]; push_v = p[1]; push_a = p[2]

## Distance along the ray to the nearest body volume, or -1. Returns [distance, is_head].
func hurt_ray(from: Vector3, dir: Vector3, reach: float) -> Array:
	var best := [-1.0, false]
	if (global_position + Vector3(0, .9, 0) - from).cross(dir).length() > 1.6: return best
	var to := from + dir * reach
	var xf := rig.global_transform
	for h in DB.HURT:
		var a: Vector3 = xf * (rig.pos[h[0]] as Vector3)
		var b := a
		if h[4]:
			var up: Vector3 = xf.basis * ((rig.q[h[0]] as Quaternion) * Vector3.UP)
			b = a + up * .13
			a += up * .07
		else: b = a.lerp(xf * (rig.pos[h[1]] as Vector3), h[2])
		var c: PackedVector3Array = Geometry3D.get_closest_points_between_segments(from, to, a, b)
		var gap := c[0].distance_to(c[1])
		if gap > h[3]: continue
		var d := maxf(0, from.distance_to(c[0]) - sqrt(h[3] * h[3] - gap * gap))
		if best[0] < 0 or d < best[0]: best = [d, h[4]]
	return best

func _interrupt() -> void:
	wall_wait = 0
	combat.cancel_attack()
	combat.charge = 0
	guard = false
	skills.interrupt()
	sprinting = false

func knock(v: Vector3) -> void:
	if invuln > 0 or not alive() or metal: return
	_interrupt()
	state = S.KNOCK
	state_t = 0
	velocity = v
	global_position.y += 0.05

func _knock(dt: float) -> void:
	_gravity(dt)
	velocity.x = move_toward(velocity.x, 0, 7 * dt)
	velocity.z = move_toward(velocity.z, 0, 7 * dt)
	if state_t > 0.2 and is_on_floor():
		state = S.DOWN
		state_t = 0
	elif state_t > 2.5: state = S.NORMAL

func _check_slam(pre: Vector3) -> void:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var n := c.get_normal()
		if absf(n.y) < .4 and -pre.dot(n) > 6.5:
			Fx.ring(c.get_position(), Color(1, .9, .5), 2.0, .35, n)
			Sfx.at("melee_hit", global_position)
			var by := last_hit_by if is_instance_valid(last_hit_by) else null
			velocity = n * 2.5 + Vector3(0, 2, 0)
			state_t = 0.2
			take_hit(DB.WALL_SLAM, by, {slam = true})
			return

func _down(dt: float) -> void:
	velocity.x = move_toward(velocity.x, 0, 30 * dt)
	velocity.z = move_toward(velocity.z, 0, 30 * dt)
	_gravity(dt)
	if state_t > 0.55:
		state = S.NORMAL
		invuln = maxf(invuln, 0.45) # get-up grace, prevents endless juggles

func _on_land() -> void:
	if state == S.NORMAL and not combat.plunging():
		land_t = .16 if fall_v < -20 else .08
		land_slow = LAND_TIME
		Sfx.at("land", global_position)
		if fall_v < -26: Fx.ring(global_position + Vector3(0, .08, 0), Color(.9, .95, 1), 1.5, .3)
	fall_v = 0

func spend(c: float) -> bool:
	if sp < c: return false
	sp -= c
	return true

## o: ranged, melee, unblockable, crit, knock(Vector3), push(Array), stun, hold, flinch, slow (seconds), pos(Vector3), slam, reflect
func take_hit(dmg: float, from: Fighter, o := {}) -> float:
	if not alive() or invuln > 0 or not Game.inst.running(): return 0.0
	var src: Vector3 = o.get("pos", from.chest() if from else chest())
	var to_src := src - chest()
	to_src.y = 0
	var facing := fwd().dot(to_src.normalized()) > 0.1
	if shield_on and facing and o.get("ranged", false):
		sp = maxf(0, sp - dmg * float(DB.SKILLS.shield.per_dmg))
		Fx.burst(chest() + fwd() * .8, DB.SKILLS.shield.col, 5, 4.0)
		Sfx.at("guard", global_position)
		return 0.0
	if guard and facing and o.get("melee", false) and not o.get("unblockable", false):
		Fx.ring(chest() + fwd() * .7, Color(1, .7, .2), 1.8, .3, fwd())
		Sfx.at("guard", global_position)
		if from: from.stun(.8)
		combat.riposte()
		return 0.0
	if metal:
		if from and from != self and not o.get("reflect", false): from.take_hit(dmg * float(DB.SKILLS.metal.reflect), self, {reflect = true})
		dmg *= 1.0 - float(DB.SKILLS.metal.armour)
	if flying: sp = maxf(0, sp - dmg * .6)
	hp -= dmg
	regen_block = maxf(regen_block, .25)
	if from and from != self:
		last_hit_by = from
		damagers[from] = Game.inst.clock
	hurt.emit(dmg, from)
	rig.flash = .8
	if from and from != self: from.dealt.emit(dmg, o.get("crit", false), self, hp <= 0)
	if hp <= 0:
		die(from, "slam" if o.get("slam", false) else "hit")
		return dmg
	if o.has("push"): shove(chest() - src, o.push)
	if o.get("slow", 0.0) > 0 and not metal: slow_t = maxf(slow_t, o.slow)
	if o.get("stun", 0.0) > 0: stun(o.stun)
	elif o.get("hold", 0.0) > 0: hold(o.hold)
	elif o.has("knock"): knock(o.knock)
	elif o.get("flinch", 0.0) > 0: flinch(o.flinch)
	return dmg

func die(from: Fighter, how: String) -> void:
	if state == S.DEAD: return
	if from == null or from == self: # falls are credited to whoever sent you over
		if last_hit_by and damagers.get(last_hit_by, -99.0) > Game.inst.clock - 6.0: from = last_hit_by
	_interrupt()
	state = S.DEAD
	hp = 0
	velocity = Vector3.ZERO
	respawn_t = Game.RESPAWN
	shape.set_deferred("disabled", true)
	combat.on_death()
	Fx.death(chest(), DB.CAST[idx].accent)
	Sfx.at("death", global_position)
	rig.visible = false
	Game.inst.on_kill(self, from, how)
