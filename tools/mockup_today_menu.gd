extends "res://tools/mockup_today.gd"
## Mock-up sheet 1: save slots on the Solo screen, the main menu, and the detection eye.
## Usage: godot --path . --script res://tools/mockup_today_menu.gd    (needs a window)

const SHOT := Vector2i(1600, 720)


func build() -> void:
	begin("1. MENU, SAVE SLOTS, DETECTION EYE", "Drawn over the real menu and controls. Slots, eye and dialog are new.")
	load("res://scripts/menu.gd").save_root = "user://screenshot_saves/none"
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 20)
	page.add_child(grid)
	await _menu(grid, "maps", 0, false, "A. Used slot chosen: Continue works")
	await _menu(grid, "maps", 2, false, "B. Empty slot chosen: Continue is greyed out")
	await _menu(grid, "maps", 1, false, "C. Old version chosen: cannot continue, only start new")
	await _menu(grid, "maps", 0, true, "D. X, or New on a used slot, asks first")
	heading("MAIN MENU AND EYE")
	var low := GridContainer.new()
	low.columns = 2
	low.add_theme_constant_override("h_separation", 20)
	page.add_child(low)
	await _menu(low, "main", -1, false, "E. Main menu: already has no Continue in 0.23.1")
	var eyes: HBoxContainer = UI.hbox(14)
	var col: VBoxContainer = UI.vbox(4)
	low.add_child(col)
	col.add_child(eyes)
	for e in [[0.25, "Noticing"], [0.6, "Suspicious"], [1.0, "Seen"]]:
		var vp := _controls(e[0])
		var one: VBoxContainer = UI.vbox(2)
		var pic := TextureRect.new()
		pic.texture = vp.get_texture()
		one.add_child(pic)
		one.add_child(UI.label(e[1], 30, UI.YELLOW))
		eyes.add_child(one)
	col.add_child(UI.label("F. Eye above the sneak button. Hidden while nobody notices you.", 28))
	await finish("1_menu_saves_eye.png")


func _menu(into: Container, screen: String, pick: int, ask: bool, caption: String) -> void:
	var vp := SubViewport.new()
	vp.size = SHOT
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var menu: Control = load("res://scripts/menu.gd").new()
	vp.add_child(menu)
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu._pick_map("solo", "suburb")
	menu._show(screen)
	menu._status_card.visible = false
	if screen == "maps":
		_slots(menu, pick)
	if ask:
		_ask(menu)
	for i in 3:
		await process_frame
	var one: VBoxContainer = UI.vbox(2)
	var pic := TextureRect.new()
	pic.texture = vp.get_texture()
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.custom_minimum_size = Vector2(1170, 526)
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	one.add_child(pic)
	one.add_child(UI.label(caption, 30, UI.TEXT))
	into.add_child(one)


func _slots(menu: Control, pick: int) -> void:
	var s: Control = menu._screens["maps"]
	menu._credit.visible = false
	var col: VBoxContainer = UI.vbox(12)
	col.position = Vector2(620, 150)
	s.add_child(col)
	var data := [["Day 12, Juan", "Normal, played 6 h 40 min"], ["Old version", "0.22.0, day 5, Maria. Cannot be continued"], ["Empty", "Start a new game here"]]
	for i in 3:
		var on := i == pick
		var row: HBoxContainer = UI.hbox(12)
		col.add_child(row)
		var card: PanelContainer = UI.card(UI.PAN, 20, "yellow" if on else ("steel" if i != 2 else "black"))
		card.custom_minimum_size = Vector2(932 if i == 2 else 804, 118)
		row.add_child(card)
		var line: HBoxContainer = UI.hbox(24)
		card.add_child(line)
		var ink: Color = UI.INK if on else (UI.TEXT if i == 0 else UI.DIM)
		var n: Label = UI.label(str(i + 1), 56, ink, true)
		n.custom_minimum_size.x = 50
		line.add_child(n)
		var text: VBoxContainer = UI.vbox(0)
		text.alignment = BoxContainer.ALIGNMENT_CENTER
		line.add_child(text)
		text.add_child(UI.label(data[i][0], 36, ink if on or i != 1 else UI.HOT, true))
		text.add_child(UI.label(data[i][1], 27, ink))
		if i != 2:
			row.add_child(UI.button("", 116, 118, "", "x"))
	menu._solo_continue.visible = true
	menu._solo_continue.text = "Continue (day 12)" if pick == 0 else "Continue"
	menu._solo_continue.disabled = pick != 0
	if pick != 0:
		menu._solo_continue.modulate = Color(0.55, 0.55, 0.55, 0.75)
	menu._solo_go.text = "New" if pick != 2 else "Start"


func _ask(menu: Control) -> void:
	menu.add_child(UI.shade(Color(0.05, 0.05, 0.04, 0.7)))
	var card: PanelContainer = UI.card(UI.PAN, 40)
	card.position = Vector2(420, 190)
	card.custom_minimum_size = Vector2(760, 320)
	menu.add_child(card)
	var col: VBoxContainer = UI.vbox(18)
	card.add_child(col)
	col.add_child(UI.label("Delete slot 1?", 48, UI.TEXT, true))
	col.add_child(UI.wrapped("Day 12, Juan. This world is lost for good.", 32, UI.TEXT))
	var row: HBoxContainer = UI.hbox(20)
	col.add_child(row)
	row.add_child(UI.button("Keep", 320, 92))
	row.add_child(UI.button("Delete", 320, 92, "Primary"))


## The lower right corner of the real controls, with the eye.
func _controls(level: float) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = Vector2i(380, 526)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var pic := TextureRect.new()
	pic.texture = load("res://assets/ui/strip-suburb.webp")
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.position = Vector2(-500, -100)
	pic.size = Vector2(720.0 * pic.texture.get_width() / pic.texture.get_height(), 720)
	vp.add_child(pic)
	var c = load("res://scripts/touch_controls.gd").new()
	vp.add_child(c)
	c.set_process(false)
	c.set_process_input(false)
	c.set_anchors_preset(Control.PRESET_TOP_LEFT)
	c.size = Vector2(1600, 720)
	c.position = Vector2(-1220, -194)
	c.visible = false  # its own buttons need the whole screen; the corner is drawn below with its functions
	var d := Control.new()
	d.size = vp.size
	vp.add_child(d)
	d.draw.connect(func(): _corner(d, level))
	return vp


func _plate(d: Control, at: Vector2, side: float, paint: String, line: Color, form := "") -> void:
	d.draw_style_box(UI.plate(paint, line, 0, true, form), Rect2(at - Vector2.ONE * side * 0.5, Vector2.ONE * side))


func _pic(d: Control, tex: Texture2D, at: Vector2, side: float, color: Color) -> void:
	d.draw_texture_rect(tex, Rect2(at - Vector2.ONE * side * 0.5, Vector2.ONE * side), false, color)


## Places and sizes as in touch_controls.gd BUTTONS.
func _corner(d: Control, level: float) -> void:
	var from := Vector2(380, 526)
	var atk := from - Vector2(130, 130)
	_plate(d, atk, 172, "red", UI.BONE, "octagon")
	_pic(d, UI.item_icon("bat", 128), atk, 86, UI.BONE)
	var sneak := from - Vector2(130, 335)
	_plate(d, sneak, 100, "yellow", UI.INK)
	_pic(d, UI.icon("sneak", 96), sneak, 54, UI.INK)
	var weapon := from - Vector2(275, 275)
	_plate(d, weapon, 111, "white", UI.INK)
	_pic(d, UI.item_icon("bat", 128), weapon, 63, UI.INK)
	# the eye: an outline that fills from below
	var at := sneak - Vector2(0, 104)
	var half := Vector2(52, 29)
	var eye := PackedVector2Array()
	for i in 24:
		var x := cos(TAU * i / 24.0)
		eye.append(at + Vector2(x * half.x, signf(sin(TAU * i / 24.0)) * half.y * (1.0 - x * x)))
	var big := PackedVector2Array()
	for p in eye:
		big.append(at + (p - at) * 1.2)
	d.draw_colored_polygon(big, Color(UI.INK, 0.85))
	var color: Color = UI.BONE if level < 0.4 else (UI.YELLOW if level < 0.9 else Color("#c1262d"))
	var top := at.y + half.y - 2.0 * half.y * level
	for part in Geometry2D.intersect_polygons(eye, PackedVector2Array([Vector2(0, top), Vector2(400, top), Vector2(400, 600), Vector2(0, 600)])):
		d.draw_colored_polygon(part, color)
	eye.append(eye[0])
	d.draw_polyline(eye, color, 4.0, true)
	d.draw_circle(at, 13, UI.INK)
	d.draw_circle(at, 13, color, false, 3.0, true)
