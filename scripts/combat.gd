class_name Combat
extends Node
## Three-slot weapon handling: melee combos, bursts, charge shots, shells and the sentry.

var f: Fighter
var loadout: Array = ["plasma", "smg", "rail"]
var pending: Array = []            # applied on the next respawn
var slot := 0
var mags := [0, 0, 0]
var reserves := [-1, -1, -1]       # -1 = unlimited
var cd := 0.0
var swap_t := 0.0
var reload_t := 0.0
var reload_len := 1.0
var atk := ""                      # current melee attack id
var atk_t := 0.0
var atk_i := 0
var combo_i := 0
var combo_t := 0.0
var queued := false
var hold_t := 0.0
var alt_queued := false
var lag := 0.0                     # wait before the next melee attack
var fire_slow := 0.0
var burst_n := 0                   # bullets of the current burst already fired
var burst_t := -1.0
var landed_t := -1.0               # time since a plunge touched down
var dash_dir := Vector3.ZERO
var dash_hit := false
var charge := 0.0
var spin := 0.0
var zoom := false
var recoil := 0.0
var sentry: Node3D

func w() -> Dictionary: return DB.WEAPONS[loadout[slot]]
func wid() -> String: return loadout[slot]
func heavy() -> bool: return w().get("heavy", false)
func plunging() -> bool: return atk != "" and DB.ATTACKS[atk].has("float_t") and landed_t < 0
func attacking() -> bool: return atk != ""
func sprint_ok() -> bool: return atk == "" and charge <= 0 and not zoom

func move_factor() -> float:
	var m: float = w().move
	if atk != "": m *= DB.ATTACKS[atk].get("move", 1.0) * float(w().amove)
	elif fire_slow > 0 or charge > 0 or spin > 0: m = w().amove
	if f.guard: m *= 0.45
	if zoom: m *= 0.5
	return m

func reset() -> void:
	if not pending.is_empty():
		loadout = pending.duplicate()
		pending = []
	for i in 3:
		var d: Dictionary = DB.WEAPONS[loadout[i]]
		mags[i] = d.get("mag", 0)
		reserves[i] = d.get("reserve", -1)
	cancel_attack()
	cd = 0; lag = 0; burst_t = -1; fire_slow = 0; charge = 0; spin = 0; reload_t = 0; zoom = false
	slot = clampi(slot, 0, 2)
	f.rig.set_weapon(wid())

func on_death() -> void:
	cancel_attack()
	zoom = false
	f.guard = false
	charge = 0

func cancel_attack() -> void:
	atk = ""
	queued = false
	alt_queued = false
	burst_t = -1
	landed_t = -1
	f.rig.trail(false)

func cancel_plunge() -> void:
	if plunging(): cancel_attack()

func select(s: int) -> void:
	if s < 0 or s > 2 or s == slot or atk != "": return
	slot = s
	swap_t = 0.2
	reload_t = 0
	charge = 0
	spin = 0
	burst_t = -1
	zoom = false
	f.guard = false
	combo_i = 0
	f.rig.set_weapon(wid())
	Sfx.at("switch", f.global_position)

func tick(dt: float) -> void:
	cd = maxf(0, cd - dt)
	swap_t = maxf(0, swap_t - dt)
	combo_t = maxf(0, combo_t - dt)
	lag = maxf(0, lag - dt)
	fire_slow = maxf(0, fire_slow - dt)
	recoil = move_toward(recoil, 0, dt * 9)
	hold_t = hold_t + dt if f.cmd.fire_down else 0.0
	if f.cmd.slot >= 0: select(f.cmd.slot)
	if atk != "":
		_advance(dt)
		return
	if not f.can_act() or f.metal or f.flying and w().kind == "sentry":
		f.guard = false
		return
	if swap_t > 0 or f.skills.busy_hands(): return
	var d := w()
	if d.kind == "melee":
		_melee_input(d)
		return
	zoom = d.has("zoom") and f.cmd.alt_down and not f.sprinting
	if dry(0) and dry(1) and dry(2): reserves[slot] = d.get("reserve", -1) # an all-gun kit never locks up
	_reload(dt, d)
	match d.kind:
		"gun": _gun(dt, d)
		"rail", "cannon": _charged(dt, d)
		"sentry": _sentry(d)

# ---------------------------------------------------------------- melee

func _melee_input(d: Dictionary) -> void:
	var c := f.cmd
	var airborne := not f.is_on_floor() and f.coyote <= 0
	f.guard = d.alt == "guard" and c.alt_down
	if lag > 0: return
	if c.fire:
		f.guard = false
		if airborne and not f.flying: _start(d.air)
		else:
			if combo_t <= 0: combo_i = 0
			_start(d.combo[combo_i % d.combo.size()])
			combo_i += 1
	elif f.guard and c.fire_down and hold_t > .05: _start(d.strong)
	elif c.alt and d.alt != "guard":
		_start(d.alt)

## A blocked melee hit is answered at once.
func riposte() -> void:
	if atk == "" and w().get("alt", "") == "guard": _start(w().strong)

func _start(id: String) -> void:
	if f.state == Fighter.S.DODGE: f.state = Fighter.S.NORMAL
	f.guard = false
	f.sprinting = false
	atk = id
	atk_t = 0
	atk_i = 0
	queued = false
	alt_queued = false
	landed_t = -1
	dash_hit = false
	var a: Dictionary = DB.ATTACKS[id]
	if a.has("dash"):
		dash_dir = f.fwd()
		if not f.is_on_floor() and f.cmd.aim_point != Vector3.ZERO: dash_dir = (f.cmd.aim_point - f.eye()).normalized()
		dash_dir.y = clampf(dash_dir.y, -.5, .35)
		dash_dir = dash_dir.normalized()
		Sfx.at("dash_slash", f.global_position)
	else: Sfx.at("slash", f.global_position, randf_range(.9, 1.15) * (.75 if wid() == "bat" else 1.0))
	f.rig.play(a.anim, minf(a.dur, .8 if a.anim == "upper" else .65))
	f.rig.trail(true)
	if f.skills.id in ["shield", "invis"]: f.skills.stop()

func _advance(dt: float) -> void:
	var a: Dictionary = DB.ATTACKS[atk]
	var d := w()
	atk_t += dt
	if f.cmd.fire: queued = true
	if f.cmd.alt and atk_t > .08: alt_queued = true
	if a.has("plunge"):
		if landed_t < 0 and f.is_on_floor() and atk_t > .05:
			landed_t = 0
			_slam(a)
		if landed_t >= 0:
			landed_t += dt
			if landed_t >= a.recover: _finish(a)
		elif atk_t > 2.5: _finish(a)
		return
	while atk_i < a.hits.size() and atk_t >= a.hits[atk_i].at:
		if _strike(a.hits[atk_i], a) and a.has("dash"): dash_hit = true
		atk_i += 1
	# A combo step can flow into the next one shortly after its last hit.
	var ready: bool = atk_i >= a.hits.size() and atk_t >= a.hits[-1].at + .15
	if ready and not a.has("dash"):
		if a.has("next") and (queued or alt_queued):
			_finish(a)
			_start(a.next)
			return
		if d.combo.has(atk):
			if d.strong != "" and hold_t > .3: # keep holding = strong attack
				_finish(a)
				_start(d.strong)
				return
			if queued and combo_i % d.combo.size() != 0 or queued and wid() == "plasma":
				_finish(a)
				_start(d.combo[combo_i % d.combo.size()])
				combo_i += 1
				return
	if atk_t >= a.dur: _finish(a)

func _finish(a: Dictionary) -> void:
	atk = ""
	landed_t = -1
	combo_t = .4
	lag = a.get("lag", 0.0)
	f.rig.trail(false)

## Lunges, dives and plunges take over the body. Returns true while they do.
func drives_motion(dt: float) -> bool:
	if atk == "": return false
	var a: Dictionary = DB.ATTACKS[atk]
	if a.has("dash"):
		if atk_t < a.dash_time:
			f.velocity = dash_dir * a.dash
			if dash_hit or _foe_ahead(): f.velocity *= .12 # stops on contact so the later stabs land
			return true
		f.velocity.x = move_toward(f.velocity.x, 0, 70 * dt)
		f.velocity.z = move_toward(f.velocity.z, 0, 70 * dt)
		f._gravity(dt)
		f._try_jump(f._wish())
		return true
	if not a.has("float_t"): return false
	if landed_t >= 0:
		f.velocity = f.velocity.move_toward(Vector3(0, -2, 0), 120 * dt)
		return true
	if f.jump_buf > 0 and f.find_wall() != Vector3.ZERO:
		f._try_jump(f._wish()) # wall-kick out of the dive
		if atk == "": return true
	if atk_t < a.float_t: # hang in the air for the wind-up
		f.velocity = f.velocity.move_toward(Vector3(f.velocity.x * .8, 0, f.velocity.z * .8), 90 * dt)
		return true
	if a.has("plunge"):
		f.velocity = Vector3(move_toward(f.velocity.x, 0, 6 * dt), -float(a.plunge) * DB.U, move_toward(f.velocity.z, 0, 6 * dt))
		return true
	if atk_t < a.dive[2]:
		f.velocity = f.fwd() * (0.0 if _foe_ahead(4.0) else float(a.dive[0]) * DB.U) + Vector3(0, -float(a.dive[1]) * DB.U, 0)
		return true
	f.velocity = f.velocity.move_toward(Vector3(0, f.velocity.y, 0), 160 * dt)
	f._gravity(dt)
	return true

func _foe_ahead(tall := 1.5) -> bool:
	for o in Game.inst.fighters:
		if o == f or not o.alive() or o.invuln > 0: continue
		var p := _local(o)
		if p.z > -.3 and p.z < 1.25 and absf(p.x) < .8 and absf(p.y) < tall: return true
	return false

## Target feet in the attacker's frame: x right, y up, z forward.
func _local(o: Fighter) -> Vector3:
	var v := Basis(Vector3.UP, -f.yaw) * (o.global_position - f.global_position)
	return Vector3(v.x, v.y, -v.z)

func _clear_line(to: Vector3, ignore: Array = []) -> bool:
	var q := PhysicsRayQueryParameters3D.create(f.chest(), to, 1 | 8)
	q.exclude = ignore
	return f.get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _in_shape(p: Vector3, s: Array) -> bool:
	var u := DB.U
	var half: float = (s[4] if s[0] != "cyl" else s[4]) * u * .5
	var y: float = s[2] * u
	if p.y > y + half or p.y + DB.BODY_H < y - half: return false
	var z: float = p.z - s[1] * u
	match s[0]:
		"box": return absf(p.x) < s[3] * u * .5 + DB.BODY_R and z > -DB.BODY_R and z < s[5] * u + DB.BODY_R
		"cyl": return Vector2(p.x, z).length() < s[3] * u + DB.BODY_R
		"fan":
			var v := Vector2(p.x, z)
			if v.length() > s[3] * u + DB.BODY_R: return false
			return v.length() < .5 or rad_to_deg(absf(atan2(v.x, v.y))) < s[5] * .5
	return false

func _on_line(p: Vector3, l: Array) -> bool:
	var y: float = l[1] * DB.U
	return absf(p.x) < DB.BODY_R and p.y < y and p.y + DB.BODY_H > y and p.z > l[0] * DB.U - DB.BODY_R and p.z < (l[0] + l[2]) * DB.U + DB.BODY_R

## One hit window: the wide shape and the centre line are tested separately and their damage adds up.
func _strike(h: Dictionary, a: Dictionary) -> bool:
	var any := false
	var base: float = w().power * DB.POWER
	for o in Game.inst.fighters:
		if o == f or not o.alive(): continue
		var p := _local(o)
		var wide: bool = h.has("shape") and _in_shape(p, h.shape)
		var mid: bool = h.has("line") and _on_line(p, h.line)
		if not (wide or mid) or not _clear_line(o.chest()): continue
		var crit: bool = mid or h.get("gold", false)
		var opt := {melee = true, crit = crit, unblockable = a.get("unblockable", false)}
		var dir: Vector3 = o.global_position - f.global_position
		dir.y = 0
		dir = dir.normalized() if dir.length() > .1 else f.fwd()
		if wide:
			if h.has("blow"): opt.knock = dir * float(h.blow[0]) * DB.U + Vector3(0, float(h.blow[1]) * DB.U, 0)
			if h.has("stun"): opt.stun = lerpf(h.stun[0], h.stun[1], clampf(Vector2(p.x, p.z).length() / (h.shape[5] * DB.U), 0, 1))
			for k in ["push", "hold", "flinch"]: if h.has(k): opt[k] = h[k]
		var dmg: float = base * ((h.get("dmg", 0.0) if wide else 0.0) + (h.get("crit", 0.0) if mid else 0.0))
		if dmg <= 0: continue
		any = true
		if o.take_hit(dmg, f, opt) > 0:
			Fx.slash_hit(o.chest(), w().col, crit)
			Sfx.at("crit" if crit else "melee_hit", o.global_position)
			Game.inst.shake(f, .12)
			Game.inst.shake(o, .25)
		if atk == "": return any # a guard turned the hit around
	if h.has("shape"): any = _strike_objects(h, base) or any
	return any

func _strike_objects(h: Dictionary, base: float) -> bool:
	var s: Array = h.shape
	var u := DB.U
	var sh := BoxShape3D.new()
	var deep: float = s[5] * u if s[0] == "box" else s[3] * u * (1.0 if s[0] == "fan" else 2.0)
	sh.size = Vector3(s[3] * u * (1.0 if s[0] == "box" else 2.0), maxf(.3, s[4] * u), deep)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.transform = Transform3D(Basis(Vector3.UP, f.yaw), f.global_position + f.fwd() * (s[1] * u + (deep * .5 if s[0] != "cyl" else 0.0)) + Vector3(0, s[2] * u, 0))
	q.collision_mask = 4 | 8
	var any := false
	for r in f.get_world_3d().direct_space_state.intersect_shape(q, 8):
		if r.collider.has_method("take_obj_hit"):
			r.collider.take_obj_hit(base * float(h.get("dmg", 0.0)), f, h.get("obj", -1))
			any = true
			Sfx.at("melee_hit", f.global_position, 1.3)
	return any

func _slam(a: Dictionary) -> void:
	var h: Dictionary = a.hits[0]
	var c: Vector3 = f.global_position + Vector3(0, .1, 0) + f.fwd() * h.shape[5] * DB.U * .4
	Fx.ring(c, w().col, h.shape[5] * DB.U * .6, .45)
	Fx.burst(c, w().col, 16, 7.0)
	Sfx.at("explosion", c, 1.6, -6)
	Game.inst.shake(f, .3)
	_strike(h, a)

# ---------------------------------------------------------------- ranged

func _reload(dt: float, d: Dictionary) -> void:
	var full: int = d.mag
	if reload_t > 0:
		reload_t -= dt
		if reload_t <= 0:
			if d.has("shell"):
				_load(1)
				if mags[slot] < full and reserves[slot] != 0: _begin_reload(d.shell)
			else: _load(full - mags[slot])
		return
	if (f.cmd.reload and mags[slot] < full or mags[slot] <= 0) and reserves[slot] != 0 and cd <= .05 and burst_t < 0:
		_begin_reload(d.get("shell", d.get("reload", 1.0)))
		charge = 0

func _load(n: int) -> void:
	if reserves[slot] >= 0:
		n = mini(n, reserves[slot])
		reserves[slot] -= n
	mags[slot] += n

func dry(i: int) -> bool: return DB.WEAPONS[loadout[i]].kind != "melee" and mags[i] <= 0 and reserves[i] == 0

func _begin_reload(t: float) -> void:
	reload_t = t
	reload_len = t
	Sfx.at("reload", f.global_position)

func _want(auto: bool) -> bool: return f.cmd.fire_down if auto else f.cmd.fire

func _aim_dir() -> Vector3:
	var v := f.cmd.aim_point - f.eye()
	return v.normalized() if v.length() > .3 else f.fwd()

## off: sideways and upward offset per metre of travel.
func _spread(dir: Vector3, off: Vector2) -> Vector3:
	var right := dir.cross(Vector3.UP).normalized()
	return (dir + right * off.x + right.cross(dir) * off.y).normalized()

func _gun(dt: float, d: Dictionary) -> void:
	if d.has("spin"):
		spin = move_toward(spin, 1.0 if f.cmd.fire_down and mags[slot] > 0 and reload_t <= 0 else 0.0, dt / d.spin)
		if spin < 1.0: return
	if burst_t < 0:
		if cd > 0 or reload_t > 0 or mags[slot] <= 0 or not _want(d.auto): return
		cd = d.step * d.burst
		burst_n = 0
		burst_t = .05 if d.burst > 1 else 0.0
	burst_t -= dt
	if burst_t > 0: return
	# next bullet of the burst, or every pellet of a scatter shot
	mags[slot] -= 1
	var pats: Array = d.pattern if d.get("pellets", false) or d.burst == 1 else [d.pattern[burst_n]]
	var hits := {}
	var dir := _aim_dir()
	for o in pats:
		var off: Vector2 = o
		if d.has("jitter"): off += Vector2.from_angle(randf() * TAU) * sqrt(randf()) * d.jitter
		_ray(dir, off, d.power * DB.POWER, d, .06, hits)
	_flush(hits, d)
	Sfx.at(d.sfx, f.global_position, randf_range(.95, 1.05))
	_fired(d, d.kick * (1.0 if d.burst == 1 else .5))
	burst_n += 1
	burst_t = d.step if burst_n < d.burst and mags[slot] > 0 else -1.0

func _fired(d: Dictionary, k: float) -> void:
	fire_slow = maxf(d.step, .15) + .05
	f.regen_block = maxf(f.regen_block, .1)
	recoil = minf(recoil + k * .5, 2.5)
	if f.skills.id == "invis": f.skills.stop()
	Fx.muzzle(f.rig.muzzle_pos(), d.col, .9 if d.kick > 1 else .5)
	Game.inst.kick(f, k)
	f.rig.recoil()

## First thing a bullet meets. Fighters are tested against their body volumes, not their movement capsule.
static func trace(me: Fighter, from: Vector3, dir: Vector3, reach: float, skip := []) -> Dictionary:
	var r := me.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * reach, 1 | 4 | 8))
	var out := {d = reach, pos = from + dir * reach, normal = -dir, who = null, head = false, obj = null}
	if r:
		out.d = from.distance_to(r.position)
		out.pos = r.position; out.normal = r.normal; out.obj = r.collider
	for o in Game.inst.fighters:
		if o == me or not o.alive() or o in skip: continue
		var h := o.hurt_ray(from, dir, out.d)
		if h[0] >= 0 and h[0] < out.d: out = {d = h[0], pos = from + dir * h[0], normal = -dir, who = o, head = h[1], obj = null}
	return out

## Fires one bullet and pools damage per target, so scattered pellets land as a single hit.
func _ray(dir: Vector3, off: Vector2, dmg: float, d: Dictionary, width: float, hits: Dictionary, full := false) -> void:
	var dr := _spread(dir, off)
	var from := f.eye()
	var skip := []
	var r := {}
	while true:
		r = trace(f, from, dr, 160.0, skip)
		var o: Fighter = r.who
		if o == null: break
		var v := dmg
		if d.has("falloff"): v *= lerpf(1.0, .5, clampf(r.d / d.falloff, 0, 1)) # (est) curve
		if r.head: v *= d.get("head", DB.HEAD)
		elif d.kind == "gun" and o.fwd().dot(dr) > .3: v *= DB.BACK
		if not hits.has(o): hits[o] = {d = 0.0, crit = false}
		hits[o].d += v
		hits[o].crit = hits[o].crit or r.head
		Fx.burst(r.pos, Color(1, .9, .5) if r.head else w().col, 4, 4.0)
		if not full or not d.has("pierce"): break
		skip.append(o)
		dmg *= d.pierce
	Fx.tracer(f.rig.muzzle_pos(), r.pos, w().col, width)
	if r.obj == null: return
	if r.obj.has_method("take_obj_hit"): r.obj.take_obj_hit(dmg, f, d.get("obj_full", d.obj) if full else d.obj)
	Fx.spark(r.pos, r.normal, w().col)

func _flush(hits: Dictionary, d: Dictionary, extra := {}) -> void:
	for t in hits:
		var h: Dictionary = hits[t]
		var opt := {ranged = true, crit = h.crit}
		if d.has("push"): opt.push = d.push
		opt.merge(extra)
		if t.take_hit(h.d, f, opt) > 0: Sfx.at("crit" if h.crit else "bullet_hit", t.global_position)

## Hold to charge, release to fire: a piercing beam or a blast at the point of impact.
func _charged(dt: float, d: Dictionary) -> void:
	if cd > 0 or mags[slot] <= 0:
		charge = 0
		return
	if f.cmd.fire_down:
		reload_t = 0 # loading single shells can be interrupted
		if charge == 0: Sfx.at("charge", f.global_position)
		charge = minf(1.0, charge + dt / d.charge)
		return
	if charge <= 0: return
	var k := charge
	var full := k >= 1.0
	charge = 0
	cd = d.step
	mags[slot] -= 1
	var dir := _aim_dir()
	var dmg: float = d.power * DB.POWER * lerpf(1.0, d.full, k)
	Sfx.at(d.sfx, f.global_position, randf_range(.95, 1.05))
	if d.kind == "rail":
		var hits := {}
		_ray(dir, Vector2.ZERO, dmg, d, lerpf(.08, .26, k), hits, full)
		_flush(hits, d, {knock = Vector3(dir.x, 0, dir.z).normalized() * 3000 * DB.U + Vector3(0, 2000 * DB.U, 0), slow = 2.5} if full else {flinch = .25})
	else:
		var r := trace(f, f.eye(), dir, 160.0)
		Fx.tracer(f.rig.muzzle_pos(), r.pos, d.col, lerpf(.12, .3, k))
		Blast.at(f, r.pos + r.normal * .15, dmg, lerpf(d.radius, d.radius_full, k), k, d)
	_fired(d, d.kick)

func _sentry(d: Dictionary) -> void:
	if cd > 0 or mags[slot] <= 0 or not f.cmd.fire: return
	var from := f.eye() + f.fwd() * 1.8
	if not _clear_line(from): return
	var r := f.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3(0, -4, 0), 1 | 4))
	if not r or r.normal.y < .7: return
	if is_instance_valid(sentry): sentry.queue_free()
	cd = d.step
	mags[slot] -= 1
	sentry = Sentry.new()
	Game.inst.world.add_child(sentry)
	sentry.place(f, r.position, d)
	Sfx.at("reload", f.global_position)
