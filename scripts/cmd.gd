class_name Cmd
## One tick of intent. The player and the bots both drive a Fighter through this, so they obey identical rules.
var move := Vector2.ZERO      # x right, y back (Godot input convention)
var yaw := 0.0
var pitch := 0.0
var aim_point := Vector3.ZERO
var jump := false             # pressed this tick
var jump_held := false
var crouch := false
var sprint := false           # wants to sprint (latched by the double-tap)
var fire := false
var fire_down := false
var alt := false
var alt_down := false
var reload := false
var slot := -1
var skill := false
var skill_down := false
var skill_up := false

func clear() -> void:
	move = Vector2.ZERO
	jump = false; jump_held = false; crouch = false; sprint = false
	fire = false; fire_down = false; alt = false; alt_down = false
	reload = false; slot = -1
	skill = false; skill_down = false; skill_up = false
