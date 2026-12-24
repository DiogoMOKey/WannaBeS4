class_name Blast
## Explosion with distance falloff. The owner takes half splash (est).
static func at(own: Fighter, p: Vector3, dmg: float, radius: float, k: float, d: Dictionary) -> void:
	Fx.explosion(p, d.col, radius)
	Sfx.at("explosion", p)
	var space := own.get_world_3d().direct_space_state
	for o in Game.inst.fighters:
		if not o.alive(): continue
		var c: Vector3 = o.chest()
		# nearest point of the body, so a shot at the feet counts as close
		var near := Vector3(c.x, clampf(p.y, o.global_position.y, o.global_position.y + DB.BODY_H), c.z)
		var dist := maxf(0, p.distance_to(near) - DB.BODY_R)
		if dist > radius or space.intersect_ray(PhysicsRayQueryParameters3D.create(p, c, 1)): continue
		var v := dmg * lerpf(1.0, d.edge, clampf((dist - .3) / maxf(.1, radius - .3), 0, 1)) * (.5 if o == own else 1.0)
		o.take_hit(v, own, {ranged = true, pos = p, push = [lerpf(.1, .2, k), 5000 * DB.U, 10000 * DB.U]})
		Game.inst.shake(o, .4)
	var sh := SphereShape3D.new()
	sh.radius = radius
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.transform.origin = p
	q.collision_mask = 4 | 8
	for r in space.intersect_shape(q, 12):
		if r.collider.has_method("take_obj_hit"): r.collider.take_obj_hit(dmg * .8, own, d.obj_full if k >= 1 else d.obj)
