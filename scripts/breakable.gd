class_name Breakable
extends StaticBody3D
## Glass bridge sections and Block walls. Bridge sections rebuild; skill walls expire.
var hp := 90.0
var max_hp := 90.0
var rebuild := 20.0                # < 0: destroyed for good
var life := -1.0
var down_t := 0.0
var size := Vector3.ONE
var mesh: MeshInstance3D
var col: CollisionShape3D
var tint := Color.WHITE

func make(sz: Vector3, mat: Material, color: Color, layer := 4) -> void:
	size = sz; tint = color
	collision_layer = layer
	collision_mask = 0
	mesh = Mats.box(self, sz, Vector3.ZERO, mat)
	col = CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = sz
	col.shape = b
	add_child(col)

func _physics_process(dt: float) -> void:
	if life > 0:
		life -= dt
		if life <= 0: _break()
	if down_t > 0:
		down_t -= dt
		if down_t <= 0:
			hp = max_hp
			mesh.visible = true
			mesh.transparency = 0
			col.disabled = false
			Fx.burst(global_position, tint, 10, 3.0)

## obj: fixed damage each attack does to scenery. Skill walls take the real damage instead.
func take_obj_hit(dmg: float, _by: Fighter, obj := -1.0) -> void:
	if down_t > 0: return
	hp -= obj if obj >= 0 and rebuild >= 0 else dmg
	mesh.transparency = clampf(1.0 - hp / max_hp, 0, 1) * .5
	if hp <= 0: _break()

func _break() -> void:
	if is_queued_for_deletion(): return
	Fx.shatter(global_position, size, tint)
	Sfx.at("glass", global_position)
	if rebuild < 0:
		queue_free()
		return
	down_t = rebuild
	mesh.visible = false
	col.set_deferred("disabled", true)
