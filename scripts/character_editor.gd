extends HBoxContainer
## The character creation screen: the person stays in view on the left, the choices are on the right in three
## tabs (profession, body and hair, clothes). Hair, beard, clothes and hats take any colour from a wheel that
## opens over the choices. Emits `changed` after every edit; get_data() returns a valid dictionary.

signal changed
signal start_pressed
signal back_pressed

const UI := preload("res://scripts/ui.gd")
const CharData := preload("res://scripts/character_data.gd")
const ModelScript := preload("res://scripts/character_model.gd")
const SkillsData := preload("res://scripts/skills.gd")
const ColorWheel := preload("res://scripts/color_wheel.gd")
const TABS := ["Profession", "Body and hair", "Clothes"]
## What "Random look" shuffles, beside the colours. The body, the build and the profession stay as chosen.
const RANDOM_STYLES := {"hair_style": CharData.HAIR_STYLES, "top_style": CharData.TOP_STYLES,
	"legs_style": CharData.LEG_STYLES, "shoes": CharData.SHOE_STYLES, "hat": CharData.HATS}

var data: Dictionary = CharData.defaults()
var name_edit: LineEdit
var _model
var _preview_root: Node3D
var _camera: Camera3D
var _close_up := false  # the head fills the preview
var _turn_t := 0.0
var _tabs: UI.Segmented
var _pages: Array[VBoxContainer] = []
var _styles := {}  # data key -> [label, style names]
var _color_buttons := {}  # data key -> the button that opens the wheel
var _shape_picks := {}  # data key -> [Segmented, values]
var _job_buttons := {}
var _job_name: Label
var _job_text: Label
var _job_buff: Label
var _job_debuff: Label
var _job_line: Label
var _next: Button
var _picker: Control  # the wheel's card, over the choices
var _picker_title: Label
var _picker_key := ""
var _wheel
var _bright: HSlider
var _presets: HBoxContainer


func setup(initial: Dictionary, player_name := "") -> void:
	data = CharData.sanitize(initial)
	add_theme_constant_override("separation", 32)
	_build_left(player_name)

	var right := Control.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(right)
	var col := UI.vbox(12)
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	right.add_child(col)
	_tabs = UI.Segmented.new()
	_tabs.setup(TABS, 0, 76)
	_tabs.picked.connect(show_tab)
	col.add_child(_tabs)
	var holder := UI.vbox(0)
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(holder)
	for i in TABS.size():
		var page := UI.vbox(8)
		holder.add_child(page)
		_pages.append(page)
	_build_profession(_pages[0])
	_build_body(_pages[1])
	_build_clothes(_pages[2])

	var bottom := UI.hbox(16)
	col.add_child(bottom)
	_job_line = UI.label("", 28, UI.DIM)
	_job_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_job_line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bottom.add_child(_job_line)
	_next = UI.button("Next", 340, 88, "Primary", "", 36)
	_next.pressed.connect(_go_on)
	bottom.add_child(_next)

	_build_picker(right)
	_refresh()
	show_tab(0)


func get_data() -> Dictionary:
	return CharData.sanitize(data)


func show_tab(at: int) -> void:
	_tabs.selected = at
	for i in _pages.size():
		_pages[i].visible = i == at
	_next.text = "Start surviving" if at == TABS.size() - 1 else "Next"
	_picker.visible = false
	_look_at(at == 1)


func _go_on() -> void:
	if _tabs.selected == TABS.size() - 1:
		start_pressed.emit()
	else:
		show_tab(_tabs.selected + 1)


# ---------------------------------------------------------------- building

func _build_left(player_name: String) -> void:
	var left := UI.vbox(8)
	left.custom_minimum_size = Vector2(368, 0)
	add_child(left)
	var head := UI.hbox(16)
	left.add_child(head)
	var back := UI.button("Back", 180, 76, "", "back", 30)
	back.pressed.connect(func(): back_pressed.emit())
	head.add_child(back)
	var title := UI.label("New survivor", 30, UI.TEXT, true)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(title)
	name_edit = LineEdit.new()
	name_edit.text = player_name
	name_edit.placeholder_text = "Your name"
	name_edit.max_length = 14
	name_edit.custom_minimum_size = Vector2(0, 72)
	name_edit.add_theme_font_size_override("font_size", 32)
	left.add_child(name_edit)
	_build_preview(left)
	var random := UI.button("Random look", 0, 80, "", "", 30)
	random.pressed.connect(random_look)
	left.add_child(random)


func _build_preview(parent: Control) -> void:
	var box := SubViewportContainer.new()
	box.stretch = true
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.custom_minimum_size = Vector2(280, 320)
	parent.add_child(box)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	box.add_child(vp)
	_preview_root = Node3D.new()
	vp.add_child(_preview_root)
	_model = ModelScript.new()
	_preview_root.add_child(_model)
	_model.setup(Color(data["top"]), Color(data["legs"]))
	_model.set_process(false)  # a still figure, turned by hand
	_model.whole()
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(_camera)
	_look_at(false)
	var light := DirectionalLight3D.new()
	light.rotation = Vector3(-0.7, 0.5, 0)
	vp.add_child(light)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	vp.add_child(env)


## The whole person, or the head and shoulders when hair, beard, hat or glasses are being chosen.
func _look_at(close: bool) -> void:
	_close_up = close
	_camera.size = 0.9 if close else 2.3
	_camera.position = Vector3(0, 1.62 if close else 1.0, 4.0)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_turn_t += delta
	# close up the face stays towards the viewer
	_preview_root.rotation.y = sin(_turn_t * 0.8) * 0.7 if _close_up else _preview_root.rotation.y + delta * 0.8


func _build_profession(page: VBoxContainer) -> void:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	page.add_child(grid)
	for id: String in CharData.PROFESSIONS:
		var b := UI.button(CharData.PROFESSIONS[id]["name"], 0, 88, "", "", 26)
		b.toggle_mode = true
		b.clip_text = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_choose.bind("profession", id))
		grid.add_child(b)
		_job_buttons[id] = b
	var card := UI.card(UI.GLASS, 20)
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var words := UI.vbox(8)
	card.add_child(words)
	_job_name = UI.label("", 34, UI.BONE, true)
	words.add_child(_job_name)
	_job_text = UI.wrapped("", 24)
	words.add_child(_job_text)
	_job_buff = UI.wrapped("", 24, UI.BONE)
	words.add_child(_job_buff)
	_job_debuff = UI.wrapped("", 24, UI.HOT)
	words.add_child(_job_debuff)
	page.add_child(card)


func _build_body(page: VBoxContainer) -> void:
	_shape_row(page, "Body", "gender", ["Male", "Female"], CharData.GENDERS)
	_shape_row(page, "Build", "build", ["Slim", "Average", "Heavy"], CharData.BUILDS)
	var skin := _row(page, "Skin")
	var group := ButtonGroup.new()
	for c in CharData.SKIN_TONES:
		var b := _swatch(c, 60)
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = data["skin"] == c
		b.pressed.connect(_choose.bind("skin", c))
		skin.add_child(b)
	var hair := _row(page, "Hair")
	_flipper(hair, "hair_style", CharData.HAIR_STYLES, CharData.HAIR_STYLE_LABELS)
	_color_button(hair, "hair_color", "Hair colour")
	var beard := _row(page, "Beard")
	_flipper(beard, "beard", CharData.BEARDS, CharData.BEARD_LABELS)
	_color_button(beard, "beard_color", "Beard colour")


func _build_clothes(page: VBoxContainer) -> void:
	for r in [["Top", "top_style", CharData.TOP_STYLES, CharData.TOP_STYLE_LABELS, "top"],
			["Bottoms", "legs_style", CharData.LEG_STYLES, CharData.LEG_STYLE_LABELS, "legs"],
			["Shoes", "shoes", CharData.SHOE_STYLES, CharData.SHOE_STYLE_LABELS, "shoe_color"],
			["Hat", "hat", CharData.HATS, CharData.HAT_LABELS, "hat_color"],
			["Glasses", "glasses", CharData.GLASSES, CharData.GLASSES_LABELS, ""]]:
		var row := _row(page, r[0])
		_flipper(row, r[1], r[2], r[3])
		if r[4] != "":
			_color_button(row, r[4], str(r[0]) + " colour")
		else:
			var gap := Control.new()  # so that the arrows line up with the rows above
			gap.custom_minimum_size.x = 120
			row.add_child(gap)
	_shape_row(page, "Towel", "towel", ["No face towel", "Face towel"], CharData.TOWELS)


## A named row, for the caller to fill.
func _row(page: VBoxContainer, title: String) -> HBoxContainer:
	var row := UI.hbox(10)
	row.custom_minimum_size = Vector2(0, 68)
	var l := UI.label(title, 28)
	l.custom_minimum_size = Vector2(116, 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	page.add_child(row)
	return row


func _shape_row(page: VBoxContainer, title: String, key: String, names: Array, values: Array) -> void:
	var pick := UI.Segmented.new()
	pick.setup(names, maxi(0, values.find(data[key])), 68)
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.picked.connect(func(i): _choose(key, values[i]))
	_row(page, title).add_child(pick)
	_shape_picks[key] = [pick, values]


## < name >: styles, one at a time.
func _flipper(row: HBoxContainer, key: String, values: Array, labels: Dictionary) -> void:
	var l := UI.label("", 26)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	for step in [-1, 1]:
		var b := UI.button("", 76, 68, "Glass", "back" if step < 0 else "next")
		b.pressed.connect(func(): _choose(key, values[posmod(values.find(data[key]) + step, values.size())]))
		row.add_child(b)
		if step < 0:
			row.add_child(l)
	_styles[key] = [l, labels]


func _swatch(c: String, side: float) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(side, side)
	_paint(b, Color(c))
	return b


func _paint(b: Button, c: Color) -> void:
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		var chosen: bool = state.contains("pressed")
		var s := UI.box(c, int(b.custom_minimum_size.y / 2), 0, 5 if chosen else 3, UI.YELLOW if chosen else UI.BONE)
		if state == "focus":
			s.draw_center = false
			s.set_border_width_all(0)
		elif state == "disabled":
			s.bg_color = Color(UI.INK, 0.5)
			s.border_color = Color(UI.BONE, 0.25)
		b.add_theme_stylebox_override(state, s)


func _color_button(row: HBoxContainer, key: String, title: String) -> void:
	var b := _swatch("#000000", 68)
	b.custom_minimum_size.x = 120
	b.name = key
	b.tooltip_text = title
	b.pressed.connect(open_picker.bind(key, title))
	row.add_child(b)
	_color_buttons[key] = b


func _build_picker(parent: Control) -> void:
	_picker = UI.card(UI.GLASS, 20)
	_picker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_picker.offset_top = 88  # below the tabs
	_picker.visible = false
	parent.add_child(_picker)
	var col := UI.vbox(12)
	_picker.add_child(col)
	var head := UI.hbox(16)
	col.add_child(head)
	_picker_title = UI.label("", 34, UI.BONE, true)
	_picker_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_picker_title)
	var done := UI.button("Done", 200, 72, "Primary")
	done.pressed.connect(func(): _picker.visible = false)
	head.add_child(done)

	var middle := UI.hbox(24)
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(middle)
	_wheel = ColorWheel.new()
	_wheel.custom_minimum_size = Vector2(340, 340)
	_wheel.picked.connect(_from_wheel)
	middle.add_child(_wheel)
	var side := UI.vbox(12)
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	middle.add_child(side)
	side.add_child(UI.label("Brightness", 28))
	_bright = HSlider.new()
	_bright.min_value = 0.08  # never quite black: the folds would be lost
	_bright.max_value = 1.0
	_bright.step = 0.01
	_bright.custom_minimum_size = Vector2(0, 64)
	_bright.value_changed.connect(func(v: float):
		_wheel.value = v
		_from_wheel())
	side.add_child(_bright)
	side.add_child(UI.label("Common colours", 28))
	_presets = UI.hbox(8)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 10)
	flow.add_theme_constant_override("v_separation", 10)
	side.add_child(flow)
	_presets.set_meta("flow", flow)


# ---------------------------------------------------------------- colours

func open_picker(key: String, title: String) -> void:
	_picker_key = key
	_picker_title.text = title
	var flow: HFlowContainer = _presets.get_meta("flow")
	for c in flow.get_children():
		flow.remove_child(c)
		c.queue_free()
	var common: Array = {"hair_color": CharData.HAIR_COLORS, "beard_color": CharData.HAIR_COLORS,
		"top": CharData.TOP_COLORS, "legs": CharData.LEG_COLORS, "shoe_color": CharData.SHOE_COLORS,
		"hat_color": CharData.HAT_COLORS}[key]
	for c: String in common:
		var b := _swatch(c, 56)
		b.pressed.connect(func():
			_choose(key, c)
			_show_in_picker(Color(c)))
		flow.add_child(b)
	_show_in_picker(_color_of(key))
	_picker.visible = true


func _show_in_picker(c: Color) -> void:
	_wheel.set_color(c)
	_bright.set_value_no_signal(_wheel.value)


func _from_wheel() -> void:
	_bright.set_value_no_signal(_wheel.value)  # a touch on the wheel may have brightened a dark colour
	_choose(_picker_key, "#" + _wheel.color().to_html(false))


## The colour shown for `key`; a hat not yet painted has its own.
func _color_of(key: String) -> Color:
	if str(data[key]) != "":
		return Color(str(data[key]))
	return CharData.HAT_OWN.get(data["hat"], Color.GRAY)


# ---------------------------------------------------------------- choosing

func random_look() -> void:
	for key in RANDOM_STYLES:
		data[key] = RANDOM_STYLES[key].pick_random()
	data["hair_color"] = CharData.HAIR_COLORS.pick_random()
	data["beard_color"] = data["hair_color"]
	data["beard"] = CharData.BEARDS.pick_random() if data["gender"] == "male" else "none"
	data["glasses"] = CharData.GLASSES.pick_random() if randf() < 0.3 else "none"
	data["skin"] = CharData.SKIN_TONES.pick_random()
	data["top"] = CharData.TOP_COLORS.pick_random()
	data["legs"] = CharData.LEG_COLORS.pick_random()
	data["shoe_color"] = CharData.SHOE_COLORS.pick_random()
	data["hat_color"] = ""
	_picker.visible = false
	_refresh()
	changed.emit()


func _choose(key: String, value: String) -> void:
	data[key] = value
	if key == "hat":
		data["hat_color"] = ""  # a new hat comes in its own colour
	if key in ["hair_style", "hair_color", "beard", "beard_color", "hat", "hat_color", "glasses", "skin"]:
		_look_at(true)
	elif key != "profession" and key != "gender" and key != "build":
		_look_at(false)
	_refresh()
	changed.emit()


func _refresh() -> void:
	var d := get_data()
	_model.dress(d)
	for key in _styles:
		var row: Array = _styles[key]
		row[0].text = "Bald" if d[key] == "bald" else str(row[1][d[key]])
	if d["top_style"] == "duster":
		_styles["legs_style"][0].text = "Covered by the duster"
	for key in _color_buttons:
		_paint(_color_buttons[key], _color_of(key))
	_color_buttons["hat_color"].disabled = d["hat"] == "none"
	var p: Dictionary = CharData.PROFESSIONS[d["profession"]]
	for id in _job_buttons:
		_job_buttons[id].set_pressed_no_signal(id == d["profession"])
	_job_name.text = p["name"]
	_job_text.text = p["desc"] if p["skill"] == "" else "%s 1. %s" % [SkillsData.LABELS[p["skill"]], p["desc"]]
	_job_buff.text = "+ " + p["buff"]
	_job_debuff.text = "- " + p["debuff"]
	_job_line.text = "Profession: " + p["name"]
