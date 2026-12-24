class_name PlayerController
extends Node3D
## Input and third-person camera. The camera ray decides the aim point, so shots go where the crosshair is.
var f: Fighter
var cam: Camera3D
var yaw := 0.0
var pitch := -.08
var sens := .0022
var last_w := -9.0
var sprint_latch := false
var shake := 0.0
var punch := 0.0
var dist := 3.7
var fov := 78.0
var time := 0.0
var tilt := 0.0
var kill_cam: Fighter
var focus := Vector3.ZERO

static func bind_keys() -> void:
	var keys := {fwd = KEY_W, back = KEY_S, left = KEY_A, right = KEY_D, jump = KEY_SPACE, crouch = KEY_CTRL, skill = KEY_SHIFT, reload = KEY_R,
		w1 = KEY_1, w2 = KEY_2, w3 = KEY_3, next_skill = KEY_G, loadout = KEY_B, score = KEY_TAB, music = KEY_M, full = KEY_F11}
	for k in keys:
		InputMap.add_action(k)
		var e := InputEventKey.new()
		e.physical_keycode = keys[k]
		InputMap.action_add_event(k, e)
	for m in [["fire", MOUSE_BUTTON_LEFT], ["alt", MOUSE_BUTTON_RIGHT], ["wup", MOUSE_BUTTON_WHEEL_UP], ["wdn", MOUSE_BUTTON_WHEEL_DOWN]]:
		InputMap.add_action(m[0])
		var e := InputEventMouseButton.new()
		e.button_index = m[1]
		InputMap.action_add_event(m[0], e)

func _init(fi: Fighter) -> void: f = fi

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam = Camera3D.new()
	cam.far = 400
	cam.near = .08
	add_child(cam)
	cam.make_current()

func on_spawn() -> void:
	yaw = f.yaw
	pitch = -.08
	sprint_latch = false
	kill_cam = null

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var s := sens * cam.fov / 78.0
		yaw = wrapf(yaw - e.relative.x * s, -PI, PI)
		pitch = clampf(pitch - e.relative.y * s, -1.45, 1.4)

func think(dt: float) -> void:
	time += dt
	var c := f.cmd
	c.clear()
	c.yaw = yaw
	c.pitch = pitch
	_aim()
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: return
	c.move = Input.get_vector("left", "right", "fwd", "back")
	c.jump = Input.is_action_just_pressed("jump")
	c.jump_held = Input.is_action_pressed("jump")
	c.crouch = Input.is_action_pressed("crouch")
	if Input.is_action_just_pressed("fwd"):
		if time - last_w < .25: sprint_latch = true
	if Input.is_action_just_released("fwd"): last_w = time # timed from release, so it also works while already running
	if not Input.is_action_pressed("fwd") or f.sp <= 1: sprint_latch = false
	c.sprint = sprint_latch
	c.fire = Input.is_action_just_pressed("fire")
	c.fire_down = Input.is_action_pressed("fire")
	c.alt = Input.is_action_just_pressed("alt")
	c.alt_down = Input.is_action_pressed("alt")
	c.reload = Input.is_action_just_pressed("reload")
	c.skill = Input.is_action_just_pressed("skill")
	c.skill_down = Input.is_action_pressed("skill")
	c.skill_up = Input.is_action_just_released("skill")
	for i in 3: if Input.is_action_just_pressed("w%d" % (i + 1)): c.slot = i
	if Input.is_action_just_pressed("wup"): c.slot = posmod(f.combat.slot - 1, 3)
	if Input.is_action_just_pressed("wdn"): c.slot = posmod(f.combat.slot + 1, 3)
	if Input.is_action_just_pressed("next_skill"):
		f.skills.equip(DB.SKILL_ORDER[(DB.SKILL_ORDER.find(f.skills.id) + 1) % DB.SKILL_ORDER.size()])
		Sfx.ui("switch")

func think_dead(dt: float) -> void: time += dt

func _aim() -> void:
	var b := Basis.from_euler(Vector3(pitch, yaw, 0))
	var from := _cam_pos(f.global_position, b, dist)
	var dir := -b.z
	# start past the player's own body so nothing behind them catches the ray
	from += dir * maxf(0.0, (f.eye() - from).dot(dir) + .3)
	f.cmd.aim_point = Combat.trace(f, from, dir, 200.0).pos

func _cam_pos(p: Vector3, b: Basis, d: float) -> Vector3:
	var pivot := p + Vector3(0, 1.62, 0)
	var space := f.get_world_3d().direct_space_state
	var side := pivot + b.x * .62 + Vector3(0, .1, 0)
	var r := space.intersect_ray(PhysicsRayQueryParameters3D.create(pivot, side + b.x * .2, 1))
	if r: side = pivot.lerp(r.position, .6)
	var to := side + b.z * d
	r = space.intersect_ray(PhysicsRayQueryParameters3D.create(side, to + b.z * .25, 1))
	if r: to = side + b.z * maxf(.3, side.distance_to(r.position) - .25)
	return to

func _process(dt: float) -> void:
	if f == null or not Game.inst.has_match: return
	shake = maxf(0, shake - dt * 1.6)
	punch = lerpf(punch, 0, minf(1, 12 * dt))
	var spd := Vector2(f.velocity.x, f.velocity.z).length()
	var want := 78.0 + clampf((spd - 6.8) * 2.2, 0, 16)
	if f.combat.zoom: want = f.combat.w().zoom
	fov = lerpf(fov, want, minf(1, 11 * dt))
	cam.fov = fov
	dist = lerpf(dist, 1.6 if f.combat.zoom else 3.7 + clampf(spd - 6.8, 0, 8) * .06, minf(1, 9 * dt))
	var b := Basis.from_euler(Vector3(pitch + punch * .012, yaw, 0))
	if not f.alive() and kill_cam and kill_cam.alive():
		var tp: Vector3 = kill_cam.get_global_transform_interpolated().origin + Vector3(0, 1.4, 0)
		focus = focus.lerp(tp, minf(1, 4 * dt))
		cam.global_position = cam.global_position.lerp(focus + Vector3(sin(time * .4) * 5, 2.2, cos(time * .4) * 5), minf(1, 3 * dt))
		if cam.global_position.distance_to(focus) > .5: cam.look_at(focus)
		return
	var p := f.get_global_transform_interpolated().origin
	focus = p
	cam.global_position = _cam_pos(p, b, dist)
	var side := f.velocity.dot(b.x)
	tilt = lerpf(tilt, clampf(-side * .0035, -.05, .05), minf(1, 7 * dt))
	var s := shake * shake * .09
	cam.global_basis = b * Basis.from_euler(Vector3(randf_range(-s, s), randf_range(-s, s), tilt))
	f.rig.visible = f.alive() and cam.global_position.distance_to(p + Vector3(0, 1.4, 0)) > (1.7 if f.combat.zoom else 1.35)
