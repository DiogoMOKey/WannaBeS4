class_name Nav
extends RefCounted
## Waypoint graph sampled from the arena's collision geometry. Edges are walks, jumps or drops.
var astar := AStar3D.new()
var grid := {}
var jump_edges := {}               # Vector2i(a, b) -> true
var space: PhysicsDirectSpaceState3D
const STEP := 2.4
const MASK := 1 | 4

func _ray(a: Vector3, b: Vector3) -> Dictionary: return space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, MASK))

func build(world: World3D) -> void:
	space = world.direct_space_state
	var sh := SphereShape3D.new()
	sh.radius = .4
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.collision_mask = MASK
	for ix in range(-13, 14):
		for iz in range(-15, 16):
			var y := 27.0
			var ids := []
			while y > -8:
				var r := _ray(Vector3(ix * STEP, y, iz * STEP), Vector3(ix * STEP, -8, iz * STEP))
				if not r: break
				y = r.position.y - .7
				if r.normal.y < .7: continue
				q.transform.origin = r.position + Vector3(0, 1.0, 0)
				if not space.intersect_shape(q, 1).is_empty(): continue
				if _ray(r.position + Vector3(0, .1, 0), r.position + Vector3(0, 1.8, 0)): continue
				var id := astar.get_point_count()
				astar.add_point(id, r.position)
				ids.append(id)
			grid[Vector2i(ix, iz)] = ids
	var edge := {}
	for c in grid:
		for a in grid[c]:
			var pa := astar.get_point_position(a)
			var n := 0
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					if dx == 0 and dz == 0: continue
					for b in grid.get(c + Vector2i(dx, dz), []):
						if _walk(pa, astar.get_point_position(b)):
							astar.connect_points(a, b, false)
							n += 1
			if n < 8: edge[a] = c
	for a in edge:
		var c: Vector2i = edge[a]
		var pa := astar.get_point_position(a)
		for dx in range(-3, 4):
			for dz in range(-3, 4):
				for b in grid.get(c + Vector2i(dx, dz), []):
					if a == b or astar.are_points_connected(a, b, false): continue
					if _jump(pa, astar.get_point_position(b)):
						astar.connect_points(a, b, false)
						jump_edges[Vector2i(a, b)] = true

func _walk(a: Vector3, b: Vector3) -> bool:
	if absf(a.y - b.y) > 2.6: return false
	if _ray(a + Vector3(0, .7, 0), b + Vector3(0, .7, 0)) or _ray(a + Vector3(0, 1.5, 0), b + Vector3(0, 1.5, 0)): return false
	for k in [.25, .5, .75]:
		var m := a.lerp(b, k)
		var r := _ray(m + Vector3(0, .6, 0), m + Vector3(0, -.6, 0))
		if not r: return false
	return true

func _jump(a: Vector3, b: Vector3) -> bool:
	var dy := b.y - a.y
	var d := Vector2(a.x - b.x, a.z - b.z).length()
	if dy > 2.4 or dy < -12 or d > (7.4 if dy < -2 else 6.4) or d < .5: return false
	if dy > .5 and d > 5.2: return false
	var top := maxf(a.y, b.y) + 1.9
	var a2 := Vector3(a.x, top, a.z)
	var b2 := Vector3(b.x, top, b.z)
	return not (_ray(a + Vector3(0, .5, 0), a2) or _ray(a2, b2) or _ray(b2, b + Vector3(0, .4, 0)) or _ray(a2 - Vector3(0, .9, 0), b2 - Vector3(0, .9, 0)))

func nearest(p: Vector3) -> int: return astar.get_closest_point(p)
func pos(i: int) -> Vector3: return astar.get_point_position(i)
func path(a: Vector3, b: Vector3) -> PackedInt64Array: return astar.get_id_path(nearest(a), nearest(b), true)
func is_jump(a: int, b: int) -> bool: return jump_edges.has(Vector2i(a, b))
