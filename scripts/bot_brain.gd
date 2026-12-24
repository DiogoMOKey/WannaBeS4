class_name BotBrain
extends RefCounted
## Drives a Fighter through the same Cmd the player uses: choose target, choose weapon, path or strafe, aim with error.
var f: Fighter
var c: Cmd
var skill := .6                    # 0..1 aim and reactions
var tgt: Fighter
var los := false
var seen_t := 0.0
var think_t := 0.0
var path: PackedInt64Array = []
var pi := 0
var repath := 0.0
var strafe := 1.0
var strafe_t := 0.0
var err := Vector3.ZERO
var err_goal := Vector3.ZERO
var err_t := 0.0
var fire_t := 0.0
var hold := 0.0
var jump_t := 0.0
var stuck_t := 0.0
var last_p := Vector3.ZERO
var skill_hold := 0.0
var skill_cd := 3.0
var anchor_at := Vector3.ZERO
var weapon_t := 0.0
var goal := Vector3.ZERO
var alerted := 0.0
var pulse := false
var fav := 0                       # weapon slot this bot currently feels like using
var fav_t := 0.0

func _init(fi: Fighter, s: float) -> void:
	f = fi
	c = f.cmd
	skill = s
	f.hurt.connect(_on_hurt)

func on_spawn() -> void:
	fav_t = 0; tgt = null; path = []; skill_hold = 0; hold = 0; skill_cd = randf_range(1, 4)
	last_p = f.global_position
	c.pitch = 0

func think_dead(_dt: float) -> void: pass

func _on_hurt(_a: float, from: Fighter) -> void:
	alerted = 1.2
	if from and from != f and from.alive() and randf() < .6: tgt = from
	if f.state == Fighter.S.NORMAL and f.is_on_floor() and f.sp > 40 and randf() < .22 + skill * .25: _dodge()

func _dodge() -> void:
	strafe = -strafe if _void(strafe) else strafe
	if _void(strafe): return
	c.move = Vector2(strafe, 0)
	c.jump = true
	dodge_now = true
var dodge_now := false

func _void(side: float) -> bool: return not _ground(f.global_position + Basis(Vector3.UP, c.yaw) * Vector3(side * 5, 0, 0))

func _ground(p: Vector3) -> bool:
	return not f.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 1, 0), p + Vector3(0, -7, 0), 1 | 4)).is_empty()

func _sees(o: Fighter) -> bool:
	if o.cloak > .7 and f.global_position.distance_to(o.global_position) > 5: return false
	var q := PhysicsRayQueryParameters3D.create(f.eye(), o.chest(), 1 | 4 | 8)
	return f.get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func think(dt: float) -> void:
	var was_dodge := dodge_now
	dodge_now = false
	var mv := c.move
	c.clear()
	think_t -= dt; repath -= dt; strafe_t -= dt; err_t -= dt; fire_t -= dt; jump_t -= dt; skill_cd -= dt; weapon_t -= dt; alerted -= dt
	hold = maxf(0, hold - dt); skill_hold = maxf(0, skill_hold - dt)
	if f.state == Fighter.S.STUN: # break out when we can afford it
		if f.sp >= DB.COST_STUN_BREAK and f.state_t > .7 - skill * .4:
			c.move = Vector2(strafe, 0); c.jump = true
		return
	if think_t <= 0:
		think_t = .22
		_pick()
	if tgt and not tgt.alive(): tgt = null
	seen_t = seen_t + dt if tgt and los else 0.0
	_aim(dt)
	_weapon()
	_move(dt)
	if was_dodge and f.is_on_floor():
		c.move = mv; c.jump = true
	_attack()
	_skill()
	_unstick(dt)

func _pick() -> void:
	var best := 1e9
	var nt: Fighter = null
	for o in Game.inst.fighters:
		if o == f or not o.alive(): continue
		var s := f.global_position.distance_to(o.global_position) + absf(o.global_position.y - f.global_position.y) * .8
		if not _sees(o): s += 18
		if o == tgt: s -= 6
		if o.invuln > .4: s += 25
		s += o.hp * .06
		if s < best:
			best = s
			nt = o
	if nt != tgt:
		seen_t = 0
		repath = 0
	tgt = nt
	los = tgt != null and _sees(tgt)

func _dist() -> float: return f.global_position.distance_to(tgt.global_position) if tgt else 99.0

func _aim(dt: float) -> void:
	var w := f.combat.w()
	if err_t <= 0:
		err_t = randf_range(.18, .45)
		var m := (1.25 - skill) * clampf(_dist() * .055, .15, 1.5) * (.6 if seen_t > 1.2 else 1.1)
		err_goal = Vector3(randfn(0, m), randfn(0, m * .6), randfn(0, m))
	err = err.lerp(err_goal, minf(1, 7 * dt))
	var look: Vector3
	if skill_hold > 0 and anchor_at != Vector3.ZERO: look = anchor_at
	elif tgt and los:
		look = tgt.chest() + err
		if w.kind == "cannon": look.y -= .8 # feet: the blast does the rest
	elif path.size() > 0 and pi < path.size(): look = Game.inst.nav.pos(path[mini(pi + 1, path.size() - 1)]) + Vector3(0, 1.4, 0)
	else: look = f.eye() + f.fwd() * 5
	var d := look - f.eye()
	if d.length() < .1: return
	var ty := atan2(-d.x, -d.z)
	var tp := asin(clampf(d.normalized().y, -.98, .98))
	var turn := (7.0 + 7.0 * skill) * dt
	c.yaw = f.yaw + clampf(wrapf(ty - f.yaw, -PI, PI), -turn, turn)
	c.pitch = move_toward(f.pitch, tp, turn)
	var dir := Basis(Vector3.UP, c.yaw) * Basis(Vector3.RIGHT, c.pitch) * Vector3.FORWARD
	c.aim_point = f.eye() + dir * maxf(d.length(), 2.0)

func _weapon() -> void:
	if weapon_t > 0 or f.combat.attacking(): return
	weapon_t = randf_range(.8, 1.7)
	if Game.inst.clock > fav_t:
		fav_t = Game.inst.clock + randf_range(7, 16)
		fav = [0, 0, 1, 2, 2].pick_random()
	var dd := _dist() if los else 14.0
	var best := -1e9
	var bi := f.combat.slot
	for i in 3:
		var w: Dictionary = DB.WEAPONS[f.combat.loadout[i]]
		var s := -absf(dd - w.range_hint) * (1.0 if w.range_hint > dd else 1.3)
		if w.kind == "melee": s = 5.0 - dd * .9 if dd < 8 else -30.0
		elif f.combat.dry(i): s -= 60
		elif f.combat.mags[i] <= 0: s -= 12
		if w.kind == "sentry": s = 6.0 if f.combat.mags[i] > 0 and not is_instance_valid(f.combat.sentry) and los and dd < 14 and f.is_on_floor() else -40.0
		if i == f.combat.slot: s += 2.5
		if i == fav: s += 24.0 if w.kind == "melee" and dd < 16 else 7.0
		s += randf_range(-1.5, 1.5)
		if s > best:
			best = s
			bi = i
	if bi != f.combat.slot: c.slot = bi

func _to_local(d: Vector3) -> Vector2:
	d.y = 0
	var l := Basis(Vector3.UP, -c.yaw) * d.normalized()
	return Vector2(l.x, l.z)

func _move(dt: float) -> void:
	var melee: bool = f.combat.w().kind == "melee"
	var p := f.global_position
	if not f.is_on_floor() and not f.flying and not _ground(p) and _airborne_save(): return
	var close: bool = tgt != null and los and _dist() < (2.8 if melee else f.combat.w().range_hint * 1.25) and absf(tgt.global_position.y - p.y) < (2.0 if melee else 9.0)
	if close:
		path = []
		if strafe_t <= 0:
			strafe_t = randf_range(.45, 1.3)
			strafe = -strafe if randf() < .6 else strafe
		var rng: float = f.combat.w().range_hint
		var fwd := 0.0
		if melee: fwd = -1.0 if _dist() > 1.7 else 0.0
		elif _dist() > rng: fwd = -.8
		elif _dist() < rng * .55: fwd = .8
		c.move = Vector2(strafe, fwd)
		var world := Basis(Vector3.UP, c.yaw) * Vector3(c.move.x, 0, c.move.y).normalized()
		if f.is_on_floor() and not _ground(p + world * 1.8):
			strafe = -strafe
			c.move = Vector2(strafe, 0)
			world = Basis(Vector3.UP, c.yaw) * Vector3(strafe, 0, 0)
			if not _ground(p + world * 1.8): c.move = Vector2.ZERO
		if jump_t <= 0:
			jump_t = randf_range(.5, 1.7)
			if f.is_on_floor():
				if _ground(p + world * 5):
					c.jump = true
					if absf(fwd) < .1 and f.sp < 45: c.move.y = -.4 # keep it a jump, not a dodge
			elif f.sp > 50 and f.find_wall() != Vector3.ZERO: c.jump = true
		return
	_follow(dt)

func _follow(_dt: float) -> void:
	var nav: Nav = Game.inst.nav
	var p := f.global_position
	if repath <= 0 and f.is_on_floor():
		repath = randf_range(.9, 1.5)
		var to = tgt.global_position if tgt else Game.inst.arena.spawns.pick_random()
		path = nav.path(p, to)
		pi = 0
		if path.size() > 1 and p.distance_to(nav.pos(path[1])) < nav.pos(path[0]).distance_to(nav.pos(path[1])) and not nav.is_jump(path[0], path[1]): pi = 1
	if pi >= path.size():
		c.move = Vector2(0, -1) if tgt and _ground(p + f.fwd() * 2) else Vector2.ZERO
		return
	var q := nav.pos(path[pi])
	var flat := Vector2(q.x - p.x, q.z - p.z).length()
	if flat < .85 and absf(q.y - p.y) < 1.6:
		pi += 1
		if pi >= path.size(): return
		q = nav.pos(path[pi])
		flat = Vector2(q.x - p.x, q.z - p.z).length()
	c.move = _to_local(q - p)
	var jumping: bool = pi > 0 and nav.is_jump(path[pi - 1], path[pi])
	if jumping:
		if f.is_on_floor() and flat > 1.2:
			c.jump = q.y > p.y - 1.0 or flat > 4.5
			if absf(c.move.x) > .5 and absf(c.move.y) < .3: c.move.y = -.35 if c.move.y <= 0 else .35
		elif not f.is_on_floor() and q.y > p.y + .4 and f.velocity.y < 1 and f.find_wall() != Vector3.ZERO: c.jump = true
		c.sprint = flat > 3.6 and f.sp > 8
	else:
		var run_far: bool = path.size() - pi > 3 and f.sp > 45
		c.sprint = run_far or (f.sprinting and f.sp > 20)
		if run_far and f.is_on_floor() and jump_t <= 0 and _ground(p + (q - p).normalized() * 6): # bunny hop on long runs
			jump_t = randf_range(.8, 2.2)
			c.jump = c.move.y < -.4
	if c.sprint and c.move.y > -.1: c.sprint = false

## Over the pit: steer for the nearest walkable node and spend whatever mobility is left.
func _airborne_save() -> bool:
	var nav: Nav = Game.inst.nav
	var p := f.global_position
	if path.size() > 0 and pi < path.size() and nav.pos(path[pi]).y < p.y + 1.5 and f.velocity.y > -14:
		return false
	var q := nav.pos(nav.nearest(p + Vector3(0, 1, 0)))
	c.move = _to_local(q - p)
	if f.velocity.y < 0:
		if f.find_wall() != Vector3.ZERO: c.jump = true
		elif c.move.y < -.2: c.sprint = f.sp > 5
		if q.y > p.y and f.skills.id == "fly" and f.sp > 22: skill_hold = maxf(skill_hold, 1.0)
		if f.skills.id == "fly" and f.skills.active: c.jump_held = q.y > p.y - 1
		if f.skills.id == "anchor" and f.sp >= 35 and skill_hold <= 0 and q.y > p.y:
			skill_hold = .05
			anchor_at = q + Vector3(0, .3, 0)
	return true

func _attack() -> void:
	if tgt == null or tgt.invuln > .3: return
	var w := f.combat.w()
	var dd := _dist()
	if w.kind == "melee":
		if absf(tgt.global_position.y - f.global_position.y) > 2.4 and dd > 4: return
		var facing := f.fwd().dot((tgt.global_position - f.global_position).normalized())
		if w.alt == "guard" and tgt.combat.attacking() and tgt.combat.w().kind == "melee" and dd < 4 and randf() < skill * .5:
			c.alt_down = true
			hold = 0
			return
		if hold > 0: c.fire_down = true
		if w.alt == "sp1" and f.combat.attacking() and dd < 3.5: c.alt = randf() < .1 + skill * .1 # keep the spin going
		if fire_t > 0 or not los: return
		if dd < w.range_hint and facing > .4:
			c.fire = not f.combat.attacking() or randf() < .5
			c.fire_down = true
			fire_t = randf_range(.16, .34) + (1 - skill) * .25
			if randf() < .28: hold = .8
			if w.alt == "sp1" and randf() < .45: c.fire = false; c.fire_down = false; c.alt = true
		elif dd < 7.5 and w.alt == "ps_dash" and facing > .85 and randf() < .3:
			c.alt = true
			fire_t = 1.1
		elif dd < 4 and not f.is_on_floor() and f.velocity.y < 0 and tgt.is_on_floor() and randf() < .2:
			c.fire = true
			fire_t = 1.0
		return
	if not los or seen_t < .42 - skill * .27: return
	var aim := (c.aim_point - f.eye()).normalized()
	var tight := aim.angle_to(tgt.chest() - f.eye()) < deg_to_rad(4 + 40.0 / maxf(dd, 2))
	match w.kind:
		"rail", "cannon":
			if hold > .05: c.fire_down = true
			elif hold > 0: pass # released
			elif fire_t <= 0 and f.combat.mags[f.combat.slot] > 0 and tight:
				hold = randf_range(.5, 1.0) * w.charge * (1.0 if dd > 12 else .6)
				fire_t = hold + .5
				c.fire_down = true
			c.alt_down = w.kind == "rail" and dd > 24
		"sentry": c.fire = fire_t <= 0 and f.is_on_floor(); fire_t = .5 if c.fire else fire_t
		_:
			if fire_t < -1.0 - skill: fire_t = randf_range(.15, .55) # trigger discipline: short pauses
			var on: bool = tight and fire_t <= 0 and dd < w.range_hint * 3.2
			pulse = not pulse
			c.fire_down = on
			c.fire = on and pulse
			c.alt_down = w.has("zoom") and dd > 20

func _skill() -> void:
	var s := f.skills
	if skill_hold > 0:
		c.skill = not s.active and not f.anchor_ready
		c.skill_down = true
		if s.id == "fly": c.jump_held = c.jump_held or (tgt != null and tgt.global_position.y > f.global_position.y - 2)
		return
	if skill_cd > 0 or f.sp < 45 or f.state != Fighter.S.NORMAL: return
	skill_cd = .5
	if randf() < .35: return
	match s.id:
		"fly":
			if tgt and (tgt.global_position.y > f.global_position.y + 3 or _dist() > 14 or randf() < .4): skill_hold = randf_range(1.0, 2.4)
		"shield": if los and (alerted > 0 or (_dist() > 8 and f.combat.reload_t > 0)): skill_hold = randf_range(.8, 1.6)
		"metal": if alerted > 0 and f.hp < 75: skill_hold = randf_range(.6, 1.2)
		"invis": if not los or f.hp < 45: skill_hold = randf_range(1.5, 3)
		"block": if alerted > 0 and los and f.is_on_floor(): c.skill = true
		"bind": if los and _dist() < 16: c.skill = true
		"anchor":
			if tgt and tgt.is_on_floor() and _dist() > 7 and _dist() < 19 and _ground(tgt.global_position):
				var above := tgt.global_position + Vector3(randf_range(-2, 2), .2, randf_range(-2, 2))
				if los: anchor_at = above; skill_hold = .3
	if skill_hold > 0 or c.skill: skill_cd = randf_range(3.0, 7.0)

func _unstick(dt: float) -> void:
	if c.move.length() > .2 and f.state == Fighter.S.NORMAL and f.global_position.distance_to(last_p) < .03: stuck_t += dt
	else: stuck_t = maxf(0, stuck_t - dt * 2)
	last_p = f.global_position
	if stuck_t > .4:
		c.jump = true
		c.move.y = -1 if randf() < .5 else 1
		strafe = -strafe
		repath = 0
		stuck_t = 0
