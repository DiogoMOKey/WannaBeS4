class_name Game
extends Node3D
## Free-for-all match flow: menu, countdown, scoring, respawns, results.
static var inst: Game
enum M { MENU, COUNT, PLAY, OVER }
const RESPAWN := 7.0               # seconds, as documented for the original team deathmatch
const MATCH_LEN := 300.0
const KILL_PTS := 2
const ASSIST_PTS := 1
var mode := M.MENU
var clock := 0.0
var left := MATCH_LEN
var count := 3.0
var has_match := false
var fighters: Array[Fighter] = []
var player: Fighter
var pc: PlayerController
var world: Node3D
var arena: Arena
var nav: Nav
var hud: Hud
var menu_cam: Camera3D
var args := {}

func _init() -> void: inst = self

func running() -> bool: return mode == M.PLAY

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	PlayerController.bind_keys()
	arena = Arena.new()
	add_child(arena)
	arena.build()
	world = Node3D.new()
	add_child(world)
	add_child(Fx.new())
	add_child(Sfx.new())
	menu_cam = Camera3D.new()
	menu_cam.far = 260
	menu_cam.fov = 60
	menu_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(menu_cam)
	menu_cam.make_current()
	hud = Hud.new()
	add_child(hud)
	await get_tree().physics_frame
	await get_tree().physics_frame
	nav = Nav.new()
	nav.build(get_world_3d())
	_make_fighters()
	hud.show_menu()
	if args.has("test"):
		var t: Node = load("res://tests/autotest.gd").new()
		add_child(t)

func _make_fighters() -> void:
	var sets := [["plasma", "smg", "rail"], ["plasma", "smg", "cannon"], ["bat", "revolver", "hmg"], ["counter", "semi", "sentry"], ["counter", "revolver", "rail"]]
	var sk := ["anchor", "fly", "metal", "shield", "anchor"]
	var lv := [0.0, .72, .5, .45, .85]
	for i in 5:
		var f := Fighter.new()
		add_child(f)
		f.setup(i, i == 0)
		f.combat.loadout = sets[i]
		f.skills.id = sk[i]
		f.rig.set_weapon(sets[i][0])
		if i == 0 and not args.has("allbots"):
			pc = PlayerController.new(f)
			add_child(pc)
			f.brain = pc
			f.dealt.connect(hud.on_dealt)
			f.hurt.connect(hud.on_hurt)
		else: f.brain = BotBrain.new(f, lv[i] if i else .6)
		f.visible = false
		fighters.append(f)
	player = fighters[0]
	menu_cam.make_current()

func start_match() -> void:
	for ch in world.get_children(): ch.queue_free()
	for f in fighters:
		f.kills = 0; f.assists = 0; f.deaths = 0; f.points = 0
		f.visible = true
		f.combat.pending = []
		if not f.is_player: _vary(f)
	var sp := arena.spawns.duplicate()
	sp.shuffle()
	for i in 5: fighters[i].spawn_at(sp[i], _face(sp[i]))
	left = float(args.get("time", MATCH_LEN))
	clock = 0
	count = 3.0
	has_match = true
	mode = M.COUNT
	if pc:
		pc.cam.make_current()
		if DisplayServer.get_name() != "headless": Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hud.on_start()

## Bots reshuffle part of their kit so every match sees different weapons and skills.
func _vary(f: Fighter) -> void:
	var melee := ["plasma", "counter", "bat"]
	var mid := ["smg", "revolver", "semi"]
	var big := ["hmg", "rail", "cannon", "sentry"]
	var l := [melee.pick_random(), mid.pick_random(), big.pick_random()]
	if f.alive(): f.combat.loadout = l
	else: f.combat.pending = l
	f.skills.equip(DB.SKILL_ORDER.pick_random())

func _face(p: Vector3) -> float: return atan2(p.x, p.z)

func _physics_process(dt: float) -> void:
	if mode == M.COUNT:
		var b := ceili(count)
		count -= dt
		if ceili(count) != b and count > 0: Sfx.ui("count")
		if count <= 0:
			mode = M.PLAY
			Sfx.ui("go")
			hud.banner("GO!", Color(1, .9, .3))
	elif mode == M.PLAY:
		clock += dt
		var was := left
		left -= dt
		if left < 10 and ceili(left) != ceili(was): Sfx.ui("count")
		if left <= 0: _end()

func _process(_dt: float) -> void:
	if mode == M.MENU:
		var t := Time.get_ticks_msec() * .00006
		menu_cam.position = Vector3(sin(t) * 25, 11 + sin(t * 2.3) * 3, cos(t) * 28)
		menu_cam.look_at(Vector3(0, 5, 0))
	if Input.is_action_just_pressed("full"):
		var w := get_window()
		w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
	if Input.is_action_just_pressed("music"): Sfx.inst.mus.stream_paused = not Sfx.inst.mus.stream_paused

func _end() -> void:
	left = 0
	mode = M.OVER
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.ui("go", .7)
	hud.show_results()

func ranking() -> Array:
	var r := fighters.duplicate()
	r.sort_custom(func(a, b): return a.points > b.points if a.points != b.points else (a.kills > b.kills if a.kills != b.kills else a.deaths < b.deaths))
	return r

func respawn(f: Fighter) -> void:
	var best := arena.spawns[0]
	var bd := -1.0
	for s in arena.spawns:
		var m := 99.0
		for o in fighters:
			if o != f and o.alive(): m = minf(m, o.global_position.distance_to(s))
		m += randf() * 8
		if m > bd:
			bd = m
			best = s
	if not f.is_player and randf() < .3: _vary(f)
	f.spawn_at(best, _face(best))

func on_kill(v: Fighter, by: Fighter, how: String) -> void:
	v.deaths += 1
	if by and by != v:
		by.kills += 1
		by.points += KILL_PTS
		if by.is_player: Sfx.ui("kill")
	for a in v.damagers:
		if a != by and is_instance_valid(a) and v.damagers[a] > clock - 10.0:
			a.assists += 1
			a.points += ASSIST_PTS
	if v == player and pc: pc.kill_cam = by if by != v else null
	hud.on_kill(v, by, how)

func shake(f: Fighter, a: float) -> void: if pc and f == player: pc.shake = minf(1.0, pc.shake + a)
func kick(f: Fighter, a: float) -> void: if pc and f == player: pc.punch += a
