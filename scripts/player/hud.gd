extends CanvasLayer
## Mobile HUD: survival bars, floating left joystick, right-side touch look,
## action buttons (jump, run, duck, use, swing, craft) and the crafting menu.

var player = null
var crafting = null
var time_ctl = null

var root: Control
var touch_layer: Control
var bars: Dictionary = {}
var info_label: Label
var hint_label: Label
var toast_label: Label
var damage_overlay: ColorRect
var panel_root: CenterContainer
var panel_inv: Label
var recipe_rows: Dictionary = {}
var equip_buttons: Dictionary = {}

var buttons: Dictionary = {}
var btn_down: Dictionary = {}
var button_touch: Dictionary = {}
var joy_index: int = -1
var look_index: int = -1
var joy_center: Vector2 = Vector2.ZERO
var joy_thumb: Vector2 = Vector2.ZERO
var joy_idle: Vector2 = Vector2(200.0, 500.0)
var joy_radius: float = 100.0
var toast_time: float = 0.0
var flash: float = 0.0
var last_health: float = 100.0


func _ready() -> void:
	root = $Root
	touch_layer = Control.new()
	touch_layer.name = "TouchLayer"
	root.add_child(touch_layer)
	touch_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	touch_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	touch_layer.draw.connect(_on_touch_draw)

	damage_overlay = ColorRect.new()
	damage_overlay.name = "DamageOverlay"
	damage_overlay.color = Color(0.7, 0.0, 0.0, 0.0)
	damage_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(damage_overlay)
	damage_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_build_bars()
	info_label = _make_label(20, HORIZONTAL_ALIGNMENT_CENTER)
	hint_label = _make_label(20, HORIZONTAL_ALIGNMENT_CENTER)
	toast_label = _make_label(26, HORIZONTAL_ALIGNMENT_CENTER)
	toast_label.modulate.a = 0.0
	get_viewport().size_changed.connect(_layout)
	_layout()


func setup(p, c, t) -> void:
	player = p
	crafting = c
	time_ctl = t
	crafting.message.connect(show_message)
	crafting.inventory_changed.connect(_refresh_panel)
	_build_panel()
	_refresh_panel()


func show_message(text) -> void:
	toast_label.text = str(text)
	toast_time = 2.8


# ------------------------------------------------------------ building UI

func _make_label(font_size: int, align: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	l.add_theme_constant_override("outline_size", 6)
	l.horizontal_alignment = align as HorizontalAlignment
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(l)
	return l


func _build_bars() -> void:
	var box := VBoxContainer.new()
	box.name = "Bars"
	box.position = Vector2(16.0, 14.0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 6)
	root.add_child(box)
	var defs: Array = [
		["Health", Color(0.85, 0.15, 0.15)],
		["Hunger", Color(0.9, 0.55, 0.1)],
		["Thirst", Color(0.2, 0.55, 0.95)],
		["Stamina", Color(0.95, 0.85, 0.2)],
	]
	for d in defs:
		var def: Array = d
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var lbl := Label.new()
		lbl.text = str(def[0])
		lbl.custom_minimum_size = Vector2(84.0, 0.0)
		lbl.add_theme_font_size_override("font_size", 18)
		lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
		lbl.add_theme_constant_override("outline_size", 5)
		row.add_child(lbl)
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(190.0, 16.0)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.max_value = 100.0
		bar.value = 100.0
		bar.show_percentage = false
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var fill := StyleBoxFlat.new()
		fill.bg_color = def[1]
		fill.set_corner_radius_all(4)
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.0, 0.0, 0.0, 0.5)
		bg.set_corner_radius_all(4)
		bar.add_theme_stylebox_override("fill", fill)
		bar.add_theme_stylebox_override("background", bg)
		row.add_child(bar)
		box.add_child(row)
		bars[str(def[0])] = bar


func _make_button(text: String, min_size: Vector2) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 22)
	return b


func _build_panel() -> void:
	panel_root = CenterContainer.new()
	panel_root.name = "CraftPanelRoot"
	panel_root.visible = false
	root.add_child(panel_root)
	panel_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.08, 0.1, 0.95)
	sb.set_corner_radius_all(14)
	sb.set_content_margin_all(18.0)
	panel.add_theme_stylebox_override("panel", sb)
	panel.custom_minimum_size = Vector2(640.0, 0.0)
	panel_root.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)

	var title := Label.new()
	title.text = "CRAFTING & INVENTORY"
	title.add_theme_font_size_override("font_size", 26)
	vb.add_child(title)
	panel_inv = Label.new()
	panel_inv.add_theme_font_size_override("font_size", 20)
	vb.add_child(panel_inv)

	var recipes: Dictionary = crafting.get_recipes()
	for id in recipes.keys():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var lbl := Label.new()
		lbl.text = crafting.cost_text(id)
		lbl.add_theme_font_size_override("font_size", 21)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(lbl)
		var btn: Button = _make_button("Craft", Vector2(130.0, 52.0))
		btn.pressed.connect(_on_craft_pressed.bind(id))
		row.add_child(btn)
		vb.add_child(row)
		recipe_rows[id] = {"label": lbl, "button": btn}

	var eq_title := Label.new()
	eq_title.text = "Equip:"
	eq_title.add_theme_font_size_override("font_size", 20)
	vb.add_child(eq_title)
	var eq_row := HBoxContainer.new()
	eq_row.add_theme_constant_override("separation", 10)
	for tid in ["fists", "stone_axe", "stone_pickaxe"]:
		var eb: Button = _make_button(str(crafting.TOOL_NAMES[tid]), Vector2(0.0, 52.0))
		eb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		eb.pressed.connect(_on_equip_pressed.bind(tid))
		eq_row.add_child(eb)
		equip_buttons[tid] = eb
	vb.add_child(eq_row)

	var close: Button = _make_button("Close", Vector2(0.0, 56.0))
	close.pressed.connect(close_panel)
	vb.add_child(close)


func _on_craft_pressed(id) -> void:
	crafting.craft(str(id))


func _on_equip_pressed(tid) -> void:
	crafting.equip(str(tid))


func _refresh_panel() -> void:
	if panel_inv == null:
		return
	panel_inv.text = crafting.get_items_text()
	for id in recipe_rows.keys():
		var row: Dictionary = recipe_rows[id]
		var lbl: Label = row["label"]
		var ok: bool = crafting.can_afford(str(id))
		lbl.modulate = Color(1, 1, 1, 1) if ok else Color(1.0, 0.55, 0.5, 1.0)
	for tid in equip_buttons.keys():
		var b: Button = equip_buttons[tid]
		b.disabled = not crafting.owns(str(tid))


func open_panel() -> void:
	_reset_touches()
	_refresh_panel()
	panel_root.visible = true


func close_panel() -> void:
	panel_root.visible = false


func _reset_touches() -> void:
	joy_index = -1
	look_index = -1
	button_touch.clear()
	btn_down.clear()
	if player != null:
		player.move_input = Vector2.ZERO
		player.wants_sprint = false


# ------------------------------------------------------------ layout

func _layout() -> void:
	var sz: Vector2 = get_viewport().get_visible_rect().size
	var u: float = minf(sz.x, sz.y) * 0.105
	joy_radius = u * 1.3
	joy_idle = Vector2(u * 2.6, sz.y - u * 2.6)
	buttons = {
		"attack": {"c": Vector2(sz.x - u * 2.2, sz.y - u * 2.3), "r": u * 1.05, "t": "SWING"},
		"jump": {"c": Vector2(sz.x - u * 4.6, sz.y - u * 1.5), "r": u * 0.8, "t": "JUMP"},
		"interact": {"c": Vector2(sz.x - u * 4.3, sz.y - u * 3.6), "r": u * 0.8, "t": "USE"},
		"sprint": {"c": Vector2(sz.x - u * 1.5, sz.y - u * 4.6), "r": u * 0.8, "t": "RUN"},
		"crouch": {"c": Vector2(sz.x - u * 6.6, sz.y - u * 1.3), "r": u * 0.62, "t": "DUCK"},
		"craft": {"c": Vector2(sz.x - u * 1.0, u * 1.0), "r": u * 0.8, "t": "CRAFT"},
	}
	info_label.position = Vector2(sz.x * 0.5 - 300.0, 8.0)
	info_label.size = Vector2(600.0, 60.0)
	hint_label.position = Vector2(sz.x * 0.5 - 250.0, sz.y * 0.5 + 28.0)
	hint_label.size = Vector2(500.0, 30.0)
	toast_label.position = Vector2(sz.x * 0.5 - 350.0, sz.y * 0.66)
	toast_label.size = Vector2(700.0, 40.0)


# ------------------------------------------------------------ drawing

func _on_touch_draw() -> void:
	var sz: Vector2 = get_viewport().get_visible_rect().size
	var font: Font = ThemeDB.fallback_font
	# crosshair
	var c: Vector2 = sz * 0.5
	touch_layer.draw_line(c + Vector2(-9, 0), c + Vector2(9, 0), Color(1, 1, 1, 0.8), 2.0)
	touch_layer.draw_line(c + Vector2(0, -9), c + Vector2(0, 9), Color(1, 1, 1, 0.8), 2.0)
	# buttons
	for id in buttons.keys():
		var b: Dictionary = buttons[id]
		var bc: Vector2 = b["c"]
		var br: float = b["r"]
		var down: bool = bool(btn_down.get(id, false))
		touch_layer.draw_circle(bc, br, Color(1, 1, 1, 0.38 if down else 0.16))
		touch_layer.draw_arc(bc, br, 0.0, TAU, 40, Color(1, 1, 1, 0.55), 2.0)
		var txt: String = b["t"]
		var fs: int = 18
		var tw: Vector2 = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		touch_layer.draw_string(font, bc + Vector2(-tw.x * 0.5, fs * 0.35), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.9))
	# joystick
	if joy_index != -1:
		touch_layer.draw_circle(joy_center, joy_radius, Color(1, 1, 1, 0.14))
		touch_layer.draw_arc(joy_center, joy_radius, 0.0, TAU, 48, Color(1, 1, 1, 0.5), 2.0)
		touch_layer.draw_circle(joy_thumb, joy_radius * 0.42, Color(1, 1, 1, 0.45))
	else:
		touch_layer.draw_circle(joy_idle, joy_radius, Color(1, 1, 1, 0.07))
		touch_layer.draw_arc(joy_idle, joy_radius, 0.0, TAU, 48, Color(1, 1, 1, 0.25), 2.0)
		touch_layer.draw_circle(joy_idle, joy_radius * 0.42, Color(1, 1, 1, 0.18))


# ------------------------------------------------------------ touch input

func _input(event: InputEvent) -> void:
	if player == null or panel_root == null or panel_root.visible:
		return
	if event is InputEventScreenTouch:
		var t: InputEventScreenTouch = event as InputEventScreenTouch
		if t.pressed:
			_touch_down(t.index, t.position)
		else:
			_touch_up(t.index)
	elif event is InputEventScreenDrag:
		var d: InputEventScreenDrag = event as InputEventScreenDrag
		_touch_drag(d.index, d.position, d.relative)


func _touch_down(idx: int, pos: Vector2) -> void:
	for id in buttons.keys():
		var b: Dictionary = buttons[id]
		var bc: Vector2 = b["c"]
		var br: float = b["r"]
		if pos.distance_to(bc) <= br * 1.2:
			button_touch[idx] = id
			btn_down[id] = true
			_button_pressed(str(id))
			return
	var sz: Vector2 = get_viewport().get_visible_rect().size
	if pos.x < sz.x * 0.45:
		if joy_index == -1:
			joy_index = idx
			joy_center = pos
			joy_thumb = pos
	elif look_index == -1:
		look_index = idx


func _touch_up(idx: int) -> void:
	if idx == joy_index:
		joy_index = -1
		player.move_input = Vector2.ZERO
	elif idx == look_index:
		look_index = -1
	elif button_touch.has(idx):
		var id = button_touch[idx]
		btn_down[id] = false
		button_touch.erase(idx)
		if str(id) == "sprint":
			player.wants_sprint = false


func _touch_drag(idx: int, pos: Vector2, rel: Vector2) -> void:
	if idx == joy_index:
		var v: Vector2 = pos - joy_center
		joy_thumb = joy_center + v.limit_length(joy_radius)
		var n: Vector2 = (v / joy_radius).limit_length(1.0)
		if n.length() < 0.12:
			n = Vector2.ZERO
		player.move_input = n
	elif idx == look_index:
		player.look_delta += rel


func _button_pressed(id: String) -> void:
	match id:
		"attack":
			player.request_attack()
		"jump":
			player.wants_jump = true
		"interact":
			player.request_interact()
		"sprint":
			player.wants_sprint = true
		"crouch":
			player.toggle_crouch()
		"craft":
			open_panel()


# ------------------------------------------------------------ per-frame

func _process(delta: float) -> void:
	if player == null:
		return
	var s = player.stats
	var health: float = s.health
	(bars["Health"] as ProgressBar).value = health
	(bars["Hunger"] as ProgressBar).value = s.hunger
	(bars["Thirst"] as ProgressBar).value = s.thirst
	(bars["Stamina"] as ProgressBar).value = s.stamina

	info_label.text = time_ctl.get_status_text() + "\n" + crafting.get_items_text()
	hint_label.text = player.target_name

	if toast_time > 0.0:
		toast_time -= delta
	toast_label.modulate.a = clampf(toast_time, 0.0, 1.0)

	if health < last_health - 0.01:
		flash = minf(0.5, flash + (last_health - health) * 0.02)
	last_health = health
	flash = maxf(0.0, flash - delta * 0.8)
	var low: float = 0.0
	if health < 35.0:
		low = (1.0 - health / 35.0) * 0.35
	var alpha: float = maxf(flash, low)
	if bool(s.dead):
		alpha = 0.8
	damage_overlay.color = Color(0.7, 0.0, 0.0, alpha)

	touch_layer.queue_redraw()
