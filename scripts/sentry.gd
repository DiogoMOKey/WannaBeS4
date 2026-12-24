class_name Sentry
extends StaticBody3D
var own: Fighter
var d: Dictionary
var hp := 110.0
var life := 25.0
var cd := 0.0
var face := Vector3.FORWARD
var head: Node3D
var tgt: Fighter

func place(o: Fighter, p: Vector3, data: Dictionary) -> void:
	own = o; d = data
	hp = d.hp; life = d.life; cd = d.build
	face = o.fwd()
	rotation.y = o.yaw
	collision_layer = 8
	collision_mask = 0
	global_position = p
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(150, 240, 150) * DB.U
	c.shape = b
	c.position.y = 120 * DB.U
	add_child(c)
	var ac: Color = DB.CAST[o.idx].accent
	var body := Node3D.new()
	body.scale = Vector3.ONE * 1.35
	add_child(body)
	Mats.model(body, "sentry_base", Vector3.ZERO, ac)
	head = Node3D.new()
	head.position.y = .74
	body.add_child(head)
	Mats.model(head, "sentry_head", Vector3.ZERO, ac)
	reset_physics_interpolation()
	Fx.ring(p, ac, 1.4, .4)

func _physics_process(dt: float) -> void:
	life -= dt
	cd -= dt
	if life <= 0 or not is_instance_valid(own):
		take_obj_hit(999, null)
		return
	if cd > 0: return
	var best: float = d.reach
	tgt = null
	var from := global_position + Vector3(0, 1.05, 0)
	for o in Game.inst.fighters:
		if o == own or not o.alive() or o.cloak > .6: continue
		var v: Vector3 = o.chest() - from
		var dd := v.length()
		if rad_to_deg(face.angle_to(Vector3(v.x, 0, v.z))) > d.arc * .5 or absf(rad_to_deg(asin(v.y / dd))) > d.arc_v * .5: continue
		if dd < best and get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, o.chest(), 1 | 4 | 8, [get_rid()])).is_empty():
			best = dd
			tgt = o
	if tgt == null:
		cd = .15
		return
	head.look_at(tgt.chest())
	head.scale = Vector3.ONE
	cd = d.every
	if randf() < .72: tgt.take_hit(d.power * DB.POWER, own, {ranged = true, pos = from})
	Fx.tracer(from, tgt.chest() + Vector3(randf() - .5, randf() - .5, randf() - .5) * .5, d.col, .05)
	Sfx.at("hmg", from, 1.5, -8)

func take_obj_hit(dmg: float, by: Fighter, _obj := -1.0) -> void:
	if by == own and by != null: return
	hp -= dmg
	if hp <= 0 and not is_queued_for_deletion():
		Fx.explosion(global_position + Vector3(0, .5, 0), Color(.6, 1, .3), 1.4)
		queue_free()
