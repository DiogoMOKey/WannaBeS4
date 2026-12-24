class_name HudDraw
extends Control
## Immediate-mode HUD painting: bars, crosshair, damage numbers, kill feed, scoreboard.
var h: Hud
var nums: Array = []
var feed: Array = []
var marks: Array = []
var hit_t := 0.0
var hit_crit := false
var kill_t := 0.0
var hurt_t := 0.0
var ban := ""
var ban_c := Color.WHITE
var ban_t := 0.0
var toast_s := ""
var toast_t := 0.0
var hp_lag := 100.0

func reset() -> void:
	nums.clear(); feed.clear(); marks.clear()
	ban_t = 0; toast_t = 0

func banner(t: String, c: Color) -> void: ban = t; ban_c = c; ban_t = 1.3
func toast(t: String) -> void: toast_s = t; toast_t = 2.5

func hit(a: float, crit: bool, to: Node3D, killed: bool) -> void:
	hit_t = .18; hit_crit = crit
	nums.append({p = to.global_position + Vector3(randf_range(-.3, .3), 2.0, 0), v = roundi(a), c = crit, t = .9})
	if killed: kill_t = .5

func hurt(a: float, from: Fighter) -> void:
	hurt_t = minf(1, hurt_t + .25 + a * .01)
	if from: marks.append({f = from, t = 1.1})

func feed_add(v: Fighter, by: Fighter, how: String) -> void:
	feed.push_front({v = v, by = by, how = how, t = 5.0})
	if feed.size() > 5: feed.pop_back()
	if by and by.is_player and by != v: banner("ELIMINATED  " + v.pname.to_upper(), Color(1, .85, .25))

func _process(dt: float) -> void:
	hit_t -= dt; kill_t -= dt; ban_t -= dt; toast_t -= dt
	hurt_t = maxf(0, hurt_t - dt * 1.7)
	for l in [nums, feed, marks]:
		for i in range(l.size() - 1, -1, -1):
			l[i].t -= dt
			if l[i].t <= 0: l.remove_at(i)
	if Game.inst.player: hp_lag = move_toward(maxf(hp_lag, Game.inst.player.hp), Game.inst.player.hp, dt * 45)
	queue_redraw()

func text(s: String, p: Vector2, sz: int, c: Color, al := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	draw_string_outline(h.bold, p, s, al, w, sz, 7, Color(.03, .04, .06, c.a * .9))
	draw_string(h.bold, p, s, al, w, sz, c)

func quad(p: Vector2, s: Vector2, c: Color, sk := 7.0) -> void:
	if s.x < 1: return
	draw_colored_polygon(PackedVector2Array([p + Vector2(sk, 0), p + Vector2(s.x + sk, 0), p + s, p + Vector2(0, s.y)]), c)

func bar(p: Vector2, s: Vector2, k: float, c: Color, lag := 0.0) -> void:
	quad(p - Vector2(3, 3), s + Vector2(6, 6), Color(.05, .065, .09, .85))
	if lag > k: quad(p, Vector2(s.x * lag, s.y), Color(1, .9, .9, .8))
	quad(p, Vector2(s.x * clampf(k, 0, 1), s.y), c)

func _draw() -> void:
	var g := Game.inst
	if not g.has_match or g.mode == Game.M.MENU or h.results.visible or g.pc == null: return
	var f := g.player
	var S := size
	var ctr := S * .5
	var cam := g.pc.cam
	# world-space tags
	for o in g.fighters:
		if o == f or not o.alive() or o.cloak > .5: continue
		var wp: Vector3 = o.get_global_transform_interpolated().origin + Vector3(0, 2.15, 0)
		if cam.is_position_behind(wp): continue
		var d := cam.global_position.distance_to(wp)
		if d > 45 or not f.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, wp, 1)).is_empty(): continue
		var sp := cam.unproject_position(wp)
		text(o.pname, sp - Vector2(60, 8), 15, DB.CAST[o.idx].accent.lightened(.3), HORIZONTAL_ALIGNMENT_CENTER, 120)
		bar(sp - Vector2(28, 3), Vector2(56, 5), o.hp / DB.HP, Color(1, .3, .45), 0)
	for n in nums:
		if cam.is_position_behind(n.p): continue
		var sp := cam.unproject_position(n.p) - Vector2(40, (1 - n.t) * 60)
		text(str(n.v), sp, 34 if n.c else 24, Color(1, .8, .15, minf(1, n.t * 3)) if n.c else Color(1, 1, 1, minf(1, n.t * 3)), HORIZONTAL_ALIGNMENT_CENTER, 80)
	if f.alive(): _crosshair(ctr, f)
	for m in marks:
		if not is_instance_valid(m.f): continue
		var v: Vector3 = m.f.global_position - f.global_position
		var a := wrapf(atan2(-v.x, -v.z) - g.pc.yaw, -PI, PI)
		var dir := Vector2(-sin(a), -cos(a))
		var p := ctr + dir * 120
		var t := dir.orthogonal()
		draw_colored_polygon(PackedVector2Array([p + dir * 20, p + t * 22, p - t * 22]), Color(1, .2, .35, minf(1, m.t)))
	if hurt_t > 0 or (f.alive() and f.hp < 30):
		var al := maxf(hurt_t, .35 if f.alive() and f.hp < 30 else 0.0) * .4
		for i in 5:
			var w := 16.0
			draw_rect(Rect2(Vector2(i * w, i * w), S - Vector2(i, i) * w * 2), Color(1, .1, .3, al * (1 - i * .2)), false, w)
	# vitals
	var b := Vector2(38, S.y - 92)
	bar(b, Vector2(330, 24), f.hp / DB.HP, Color(.3, 1, .6) if f.hp > 35 else Color(1, .3, .35), hp_lag / DB.HP)
	text("HP  %d" % ceili(maxf(f.hp, 0)), b + Vector2(22, 20), 20, Color.WHITE)
	bar(b + Vector2(-10, 36), Vector2(290, 16), f.sp / DB.SP, h.CY)
	text("SP  %d" % int(f.sp), b + Vector2(12, 50), 16, Color.WHITE)
	var sk: Dictionary = DB.SKILLS[f.skills.id]
	quad(b + Vector2(0, -44), Vector2(190, 30), Color(sk.col, .9) if f.skills.active or f.anchor_ready else Color(.07, .09, .12, .85))
	text("⇧ " + sk.name.to_upper(), b + Vector2(22, -22), 19, Color.WHITE)
	# weapons
	for i in 3:
		var w: Dictionary = DB.WEAPONS[f.combat.loadout[i]]
		var on := i == f.combat.slot
		var p := Vector2(S.x - (330 if on else 280), S.y - 152 + i * 42)
		quad(p, Vector2(300 if on else 250, 34), Color(w.col, .85) if on else Color(.07, .09, .12, .8))
		text("%d  %s" % [i + 1, w.name], p + Vector2(22, 24), 19 if on else 16, Color.WHITE)
		if w.kind != "melee":
			var am := "%d" % f.combat.mags[i]
			if f.combat.reserves[i] >= 0: am += "/%d" % f.combat.reserves[i]
			text(am, p + Vector2(190 if on else 150, 25), 22 if on else 16, Color(1, .4, .4) if f.combat.mags[i] == 0 else Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 88)
	# clock and standings
	var secs := ceili(g.left)
	quad(Vector2(ctr.x - 80, 14), Vector2(150, 44), Color(.07, .09, .12, .88))
	text("%d:%02d" % [secs / 60, secs % 60], Vector2(ctr.x - 80, 48), 34, Color(1, .35, .45) if secs <= 10 else Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 166)
	var r := g.ranking()
	for i in 5:
		var o: Fighter = r[i]
		var p := Vector2(24, 22 + i * 32)
		quad(p, Vector2(196, 27), Color(DB.CAST[o.idx].accent, .8) if o == f else Color(.07, .09, .12, .75), 10)
		text("%d  %s" % [i + 1, o.pname], p + Vector2(16, 20), 17, Color.WHITE if o.alive() else Color(.6, .6, .7))
		text(str(o.points), p + Vector2(120, 20), 18, Color(1, .92, .5), HORIZONTAL_ALIGNMENT_RIGHT, 68)
	for i in feed.size():
		var e: Dictionary = feed[i]
		var a := minf(1, e.t)
		var s: String = (e.by.pname + "  ▸  " + e.v.pname) if e.by and e.by != e.v else (e.v.pname + "  fell" if e.how == "fall" else e.v.pname + "  self-KO")
		text(s, Vector2(S.x - 430, 44 + i * 27), 18, Color(1, .9, .35, a) if (e.by == f or e.v == f) else Color(1, 1, 1, a), HORIZONTAL_ALIGNMENT_RIGHT, 400)
	# messages
	if g.mode == Game.M.COUNT: text(str(ceili(g.count)), Vector2(0, ctr.y - 70), 130, Color(1, .92, .3), HORIZONTAL_ALIGNMENT_CENTER, S.x)
	if ban_t > 0: text(ban, Vector2(0, ctr.y - 150 - ban_t * 12), 44, Color(ban_c, minf(1, ban_t * 2)), HORIZONTAL_ALIGNMENT_CENTER, S.x)
	if toast_t > 0: text(toast_s, Vector2(0, S.y - 180), 22, Color(1, 1, 1, minf(1, toast_t)), HORIZONTAL_ALIGNMENT_CENTER, S.x)
	if not f.alive():
		text("ELIMINATED" + (" BY " + g.pc.kill_cam.pname.to_upper() if g.pc.kill_cam else ""), Vector2(0, ctr.y - 40), 50, h.PK, HORIZONTAL_ALIGNMENT_CENTER, S.x)
		text("Respawn in %.1f    ·    B to change loadout" % maxf(0, f.respawn_t), Vector2(0, ctr.y + 6), 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, S.x)
	elif f.state == Fighter.S.STUN: text("STUNNED   A/D + SPACE to break (90 SP)", Vector2(0, ctr.y + 130), 26, Color(1, .9, .3), HORIZONTAL_ALIGNMENT_CENTER, S.x)
	if Input.is_action_pressed("score"): _board(ctr, r)

func _crosshair(c: Vector2, f: Fighter) -> void:
	var w := f.combat.w()
	var gap: float = 7.0 + f.combat.recoil * 9
	var col := Color(1, 1, 1, .95)
	if w.kind == "melee":
		draw_arc(c, 15, -.6, .6, 10, col, 2.5, true)
		draw_arc(c, 15, PI - .6, PI + .6, 10, col, 2.5, true)
	else:
		for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(c + d * gap, c + d * (gap + 10), Color(.03, .04, .06, .8), 5)
			draw_line(c + d * gap, c + d * (gap + 10), col, 2.5)
	draw_circle(c, 2.2, w.col)
	if f.combat.charge > 0: draw_arc(c, 32, -PI / 2, -PI / 2 + TAU * f.combat.charge, 40, Color(1, .9, .3) if f.combat.charge >= 1 else w.col, 5, true)
	if f.combat.spin > 0 and f.combat.spin < 1: draw_arc(c, 32, -PI / 2, -PI / 2 + TAU * f.combat.spin, 40, w.col, 4, true)
	if f.combat.reload_t > 0:
		draw_arc(c, 26, 0, TAU, 40, Color(0, 0, 0, .4), 4, true)
		draw_arc(c, 26, -PI / 2, -PI / 2 + TAU * (1 - f.combat.reload_t / f.combat.reload_len), 40, Color.WHITE, 4, true)
	if hit_t > 0 or kill_t > 0:
		var k := Color(1, .25, .4) if kill_t > 0 else (Color(1, .85, .2) if hit_crit else Color.WHITE)
		var l := 18.0 if kill_t > 0 else 11.0
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]: draw_line(c + d * 9, c + d * (9 + l * .7), k, 3.5, true)

func _board(c: Vector2, r: Array) -> void:
	var p := c - Vector2(330, 170)
	draw_rect(Rect2(p, Vector2(660, 300)), Color(.05, .065, .09, .93))
	text("FREE-FOR-ALL", p + Vector2(24, 40), 28, h.CY)
	var cols := [["PTS", 300], ["KILLS", 385], ["ASSISTS", 475], ["DEATHS", 565]]
	for q in cols: text(q[0], p + Vector2(q[1], 40), 16, Color(.8, .8, 1), HORIZONTAL_ALIGNMENT_CENTER, 80)
	for i in 5:
		var o: Fighter = r[i]
		var y := 84.0 + i * 42
		if o.is_player: draw_rect(Rect2(p + Vector2(12, y - 27), Vector2(636, 36)), Color(1, 1, 1, .12))
		text("%d   %s" % [i + 1, o.pname], p + Vector2(24, y), 23, DB.CAST[o.idx].accent.lightened(.2))
		for k in 4: text(str([o.points, o.kills, o.assists, o.deaths][k]), p + Vector2(cols[k][1], y), 23, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 80)
