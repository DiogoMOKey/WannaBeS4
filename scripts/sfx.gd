class_name Sfx
extends Node3D
## Positional one-shot pool plus the looping soundtrack.
static var inst: Sfx
var pool: Array[AudioStreamPlayer3D] = []
var ui_p: AudioStreamPlayer
var mus: AudioStreamPlayer
var lib := {}
var i := 0
const NAMES := ["slash", "dash_slash", "melee_hit", "bullet_hit", "crit", "smg", "revolver", "semi", "hmg", "rail", "charge", "cannon", "explosion", "jump", "walljump", "dodge", "land", "step", "fly", "anchor", "skill", "guard", "reload", "switch", "ui", "death", "kill", "spawn", "count", "go", "glass"]

func _init() -> void: inst = self

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n in NAMES: lib[n] = load("res://assets/audio/%s.wav" % n)
	for k in 28:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 9
		p.max_distance = 70
		p.panning_strength = .7
		add_child(p)
		pool.append(p)
	ui_p = AudioStreamPlayer.new()
	ui_p.max_polyphony = 6
	add_child(ui_p)
	mus = AudioStreamPlayer.new()
	var s: AudioStreamWAV = load("res://assets/audio/music.wav")
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = int(s.get_length() * s.mix_rate)
	mus.stream = s
	mus.volume_db = -13
	add_child(mus)
	if DisplayServer.get_name() != "headless": mus.play()

static func at(n: String, p: Vector3, pitch := 1.0, db := 0.0) -> void:
	if inst == null: return
	var a := inst.pool[inst.i]
	inst.i = (inst.i + 1) % inst.pool.size()
	a.stream = inst.lib[n]
	a.position = p
	a.pitch_scale = pitch
	a.volume_db = db
	a.play()

static func ui(n: String, pitch := 1.0, db := -4.0) -> void:
	inst.ui_p.stream = inst.lib[n]
	inst.ui_p.pitch_scale = pitch
	inst.ui_p.volume_db = db
	inst.ui_p.play()
