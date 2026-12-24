class_name Hud
extends CanvasLayer
## In-match HUD, loadout / pause menu and results. Drawn with Controls so it scales with the window.
var root: Control
var ink: HudDraw
var menu: Control
var menu_title: Label
var start_b: Button
var tip: Label
var results: Control
var res_list: VBoxContainer
var picks: Array = []
var btns := {}
var sk_btns := {}
var slot_sel := 0
var slot_b: Array[Button] = []
var dirty := false
var bold: Font = load("res://assets/fonts/ChakraPetch-Bold.ttf")
var med: Font = load("res://assets/fonts/ChakraPetch-Medium.ttf")
const BG := Color(.07, .09, .12, .93)
const CY := Color(.35, .68, 1.0)
const PK := Color(1.0, .52, .16)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	ink = HudDraw.new()
	ink.h = self
	ink.set_anchors_preset(Control.PRESET_FULL_RECT)
	ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(ink)
	_build_menu()
	_build_results()

func style(c: Color, border := Color.TRANSPARENT, skew := .0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.border_color = border
	s.set_border_width_all(2 if border.a > 0 else 0)
	s.skew = Vector2(skew, 0)
	s.set_content_margin_all(10)
	return s

func label(t: String, size: int, c: Color, parent: Node, f: Font = null) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", f if f else bold)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	parent.add_child(l)
	return l

func button(t: String, c: Color, parent: Node, cb: Callable, size := 20) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", bold)
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_stylebox_override("normal", style(Color(.14, .17, .22, .95), Color(c, .35)))
	b.add_theme_stylebox_override("hover", style(Color(.22, .27, .35, 1), c))
	b.add_theme_stylebox_override("pressed", style(Color(c, .9), c))
	b.add_theme_color_override("font_pressed_color", Color(.04, .05, .07))
	b.add_theme_color_override("font_hover_pressed_color", Color(.04, .05, .07))
	b.pressed.connect(func(): Sfx.ui("ui"); cb.call())
	parent.add_child(b)
	return b

func _panel(w: float, h: float) -> Array:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style(BG, Color(CY, .5)))
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.custom_minimum_size = Vector2(w, h)
	p.offset_left = -w / 2; p.offset_right = w / 2; p.offset_top = -h / 2; p.offset_bottom = h / 2
	root.add_child(p)
	var m := MarginContainer.new()
	for s in ["left", "right", "top", "bottom"]: m.add_theme_constant_override("margin_" + s, 18)
	p.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	m.add_child(v)
	return [p, v]

func _build_menu() -> void:
	var a := _panel(1120, 800)
	menu = a[0]
	var v: VBoxContainer = a[1]
	menu_title = label("VOLTLINE", 60, CY, v)
	label("FREE-FOR-ALL  ·  KASUMI TERMINAL  ·  1 vs 1 vs 1 vs 1 vs 1", 18, Color(.8, .8, 1), v, med)
	label("WEAPONS   pick a slot, then a weapon", 20, PK, v)
	var sl := HBoxContainer.new()
	sl.add_theme_constant_override("separation", 10)
	v.add_child(sl)
	for i in 3:
		var b := button("", CY, sl, func(): slot_sel = i; _refresh())
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot_b.append(b)
	var g := GridContainer.new()
	g.columns = 5
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	v.add_child(g)
	for id in DB.WEAPON_ORDER:
		var b := button(DB.WEAPONS[id].name, DB.WEAPONS[id].col, g, func(): _pick(id), 17)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.toggle_mode = true
		b.mouse_entered.connect(func(): tip.text = DB.WEAPONS[id].name + ":  " + DB.WEAPONS[id].tip)
		btns[id] = b
	label("ABILITY   one at a time; changes apply immediately", 20, PK, v)
	var sg := HBoxContainer.new()
	sg.add_theme_constant_override("separation", 8)
	v.add_child(sg)
	for id in DB.SKILL_ORDER:
		var b := button(DB.SKILLS[id].name, DB.SKILLS[id].col, sg, func(): _skill(id), 17)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.toggle_mode = true
		b.mouse_entered.connect(func(): tip.text = DB.SKILLS[id].name + ":  " + DB.SKILLS[id].tip)
		sk_btns[id] = b
	tip = label("Hover anything for details", 18, Color(1, .95, .7), v, med)
	tip.custom_minimum_size.y = 28
	label("WASD move    W,W sprint (works in the air)    SPACE jump    A or D + SPACE dodge\nSPACE beside a wall = wall kick (hold W into the wall to climb)    SHIFT ability    LMB / RMB attacks\n1 2 3 / wheel weapons    R reload    G next ability    B loadout    TAB scores    M music    F11 fullscreen    ESC pause", 16, Color(.82, .84, 1), v, med)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.size_flags_vertical = Control.SIZE_SHRINK_END | Control.SIZE_EXPAND
	v.add_child(h)
	start_b = button("START MATCH", CY, h, _go, 30)
	start_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button("QUIT", PK, h, func(): get_tree().quit(), 30)
	menu.visible = false

func _build_results() -> void:
	var a := _panel(820, 560)
	results = a[0]
	label("MATCH OVER", 52, PK, a[1])
	res_list = VBoxContainer.new()
	res_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	a[1].add_child(res_list)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	a[1].add_child(h)
	button("REMATCH", CY, h, func(): Game.inst.start_match(), 26).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button("LOADOUT", CY, h, func(): results.visible = false; show_menu(), 26).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button("QUIT", PK, h, func(): get_tree().quit(), 26)
	results.visible = false

func _pick(id: String) -> void:
	var other := picks.find(id)
	if other >= 0: picks[other] = picks[slot_sel] # swap instead of duplicating
	picks[slot_sel] = id
	slot_sel = (slot_sel + 1) % 3
	dirty = true
	_refresh()

func _skill(id: String) -> void:
	Game.inst.player.skills.equip(id)
	_refresh()

func _refresh() -> void:
	for i in 3:
		slot_b[i].text = "%d   %s" % [i + 1, DB.WEAPONS[picks[i]].name]
		slot_b[i].set_pressed_no_signal(i == slot_sel)
	for id in btns: btns[id].set_pressed_no_signal(picks.has(id))
	for id in sk_btns: sk_btns[id].set_pressed_no_signal(Game.inst.player.skills.id == id)

func show_menu() -> void:
	var g := Game.inst
	picks = (g.player.combat.pending if not g.player.combat.pending.is_empty() else g.player.combat.loadout).duplicate()
	dirty = false
	menu.visible = true
	start_b.text = "RESUME" if g.mode in [Game.M.PLAY, Game.M.COUNT] else "START MATCH"
	menu_title.text = "PAUSED" if start_b.text == "RESUME" else "VOLTLINE"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if g.mode in [Game.M.PLAY, Game.M.COUNT]: get_tree().paused = true
	_refresh()

func _go() -> void:
	var g := Game.inst
	menu.visible = false
	get_tree().paused = false
	if g.mode in [Game.M.PLAY, Game.M.COUNT]:
		if dirty:
			g.player.combat.pending = picks.duplicate()
			ink.toast("New weapons on your next respawn")
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		g.player.combat.loadout = picks.duplicate()
		g.start_match()

func on_start() -> void:
	menu.visible = false
	results.visible = false
	ink.reset()

func show_results() -> void:
	menu.visible = false
	for c in res_list.get_children(): c.queue_free()
	var r := Game.inst.ranking()
	for i in r.size():
		var f: Fighter = r[i]
		label("%d    %-10s   %3d PTS     %d kills   %d assists   %d deaths" % [i + 1, f.pname, f.points, f.kills, f.assists, f.deaths], 28 if i else 34, Color(1, .9, .3) if f.is_player else DB.CAST[f.idx].accent, res_list)
	results.visible = true

func _input(e: InputEvent) -> void:
	var g := Game.inst
	if e.is_action_pressed("loadout") or e.is_action_pressed("ui_cancel"):
		if menu.visible and g.mode in [Game.M.PLAY, Game.M.COUNT]: _go()
		elif not menu.visible and not results.visible and g.has_match: show_menu()

func _notification(w: int) -> void:
	if w == NOTIFICATION_APPLICATION_FOCUS_OUT and Game.inst and Game.inst.mode == Game.M.PLAY and Game.inst.pc and menu and not menu.visible and not Game.inst.args.has("test"): show_menu()

func on_dealt(a: float, crit: bool, to: Node3D, killed: bool) -> void: ink.hit(a, crit, to, killed)
func on_hurt(a: float, from: Fighter) -> void: ink.hurt(a, from)
func on_kill(v: Fighter, by: Fighter, how: String) -> void: ink.feed_add(v, by, how)
func banner(t: String, c: Color) -> void: ink.banner(t, c)
