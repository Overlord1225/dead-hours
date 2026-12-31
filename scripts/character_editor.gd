extends HBoxContainer
## Character editor: the person stays in view on the left, the choices are on the right and jobs flip one at a
## time. Used by the main menu and by the in-game creation screen. Emits `changed` after every edit; get_data()
## returns a valid dictionary.

signal changed

const UI := preload("res://scripts/ui.gd")
const CharData := preload("res://scripts/character_data.gd")
const ModelScript := preload("res://scripts/character_model.gd")
const SkillsData := preload("res://scripts/skills.gd")

var data: Dictionary = CharData.defaults()
var _model
var _preview_root: Node3D
var _job_name: Label
var _job_text: Label
var _job_buff: Label
var _job_debuff: Label
var _styles := {}  # data key -> [label, style names, word after the name]
var _pages: Array[VBoxContainer] = []  # head, face, top, bottoms, shoes, body: one is shown


## top and bottom go above and below the person, header above the choices.
func setup(initial: Dictionary, header: Control = null, top: Control = null, bottom: Control = null) -> void:
	data = CharData.sanitize(initial)
	add_theme_constant_override("separation", 32)
	var left := UI.vbox(8)
	left.custom_minimum_size = Vector2(400, 0)
	add_child(left)
	if top:
		left.add_child(top)
	_build_preview(left)
	if bottom:
		left.add_child(bottom)

	var right := UI.vbox(8)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(right)
	if header:
		right.add_child(header)
	var first := UI.hbox(16)
	right.add_child(first)
	var body := UI.Segmented.new()
	body.setup(["Male", "Female"], maxi(0, CharData.GENDERS.find(data["gender"])), 72)
	body.custom_minimum_size = Vector2(240, 0)
	body.picked.connect(func(i): _choose("gender", CharData.GENDERS[i]))
	first.add_child(body)
	var tabs := UI.Segmented.new()
	tabs.setup(["Head", "Face", "Top", "Bottoms", "Shoes", "Body"], 0, 72)
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.picked.connect(_show_page)
	first.add_child(tabs)
	var holder := UI.vbox(0)
	holder.custom_minimum_size = Vector2(0, 290)  # as tall as the tallest page (Head), so nothing moves between pages
	right.add_child(holder)
	for i in 6:
		var page := UI.vbox(8)
		holder.add_child(page)
		_pages.append(page)
	_style_row(_pages[0], "hair_style", CharData.HAIR_STYLES, CharData.HAIR_STYLE_LABELS, " hair")
	_swatch_row(_pages[0], "Skin", "skin", CharData.SKIN_TONES)
	_swatch_row(_pages[0], "Hair", "hair_color", CharData.HAIR_COLORS)
	_style_row(_pages[1], "beard", CharData.BEARDS, CharData.BEARD_LABELS)
	_swatch_row(_pages[1], "Colour", "beard_color", CharData.HAIR_COLORS)
	_style_row(_pages[2], "top_style", CharData.TOP_STYLES, CharData.TOP_STYLE_LABELS)
	_swatch_row(_pages[2], "Colour", "top", CharData.TOP_COLORS)
	_style_row(_pages[3], "legs_style", CharData.LEG_STYLES, CharData.LEG_STYLE_LABELS)
	_swatch_row(_pages[3], "Colour", "legs", CharData.LEG_COLORS)
	_style_row(_pages[4], "shoes", CharData.SHOE_STYLES, CharData.SHOE_STYLE_LABELS)
	_swatch_row(_pages[4], "Colour", "shoe_color", CharData.SHOE_COLORS)
	var shape := UI.Segmented.new()
	shape.setup(["Slim", "Average", "Heavy"], maxi(0, CharData.BUILDS.find(data["build"])), 72)
	shape.picked.connect(func(i): _choose("build", CharData.BUILDS[i]))
	_pages[5].add_child(shape)
	_style_row(_pages[5], "hat", ["none", "salakot", "cap", "beanie"], CharData.HAT_LABELS)
	for extra in [["glasses", ["No glasses", "Glasses"], CharData.GLASSES], ["towel", ["No face towel", "Face towel"], CharData.TOWELS]]:
		var two := UI.Segmented.new()
		two.setup(extra[1], maxi(0, extra[2].find(data[extra[0]])), 72)
		two.picked.connect(func(i): _choose(extra[0], extra[2][i]))
		_pages[5].add_child(two)
	_show_page(0)

	var card := UI.card(UI.GLASS)
	card.custom_minimum_size = Vector2(0, 190)
	var words := UI.vbox(2)
	card.add_child(words)
	_job_name = UI.label("", 34, UI.BONE, true)
	words.add_child(_job_name)
	_job_text = UI.wrapped("", 24)
	words.add_child(_job_text)
	_job_buff = UI.wrapped("", 24, UI.BONE)
	words.add_child(_job_buff)
	_job_debuff = UI.wrapped("", 24, UI.HOT)
	words.add_child(_job_debuff)
	right.add_child(_flipper(card, func(step): _flip("profession", CharData.PROFESSIONS.keys(), step), 190))
	_refresh()


func get_data() -> Dictionary:
	return CharData.sanitize(data)


func _show_page(at: int) -> void:
	for i in _pages.size():
		_pages[i].visible = i == at


## A named style, flipped through one at a time.
func _style_row(parent: Control, key: String, values: Array, labels: Dictionary, after := "") -> void:
	var l := UI.label("", 28)
	_styles[key] = [l, labels, after]
	parent.add_child(_flipper(l, func(step): _flip(key, values, step), 72))


## < content >
func _flipper(content: Control, turn: Callable, h: float) -> HBoxContainer:
	var row := UI.hbox(8)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for step in [-1, 1]:
		var b := UI.button("", 72, h, "Glass", "back" if step < 0 else "next")
		b.pressed.connect(turn.bind(step))
		row.add_child(b)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if content is Label:
		content.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		content.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(content)
	row.move_child(content, 1)
	return row


func _flip(key: String, values: Array, step: int) -> void:
	_choose(key, values[posmod(values.find(data[key]) + step, values.size())])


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
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.3
	cam.position = Vector3(0, 1.0, 4.0)
	vp.add_child(cam)
	var light := DirectionalLight3D.new()
	light.rotation = Vector3(-0.7, 0.5, 0)
	vp.add_child(light)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	vp.add_child(env)


func _process(delta: float) -> void:
	if _preview_root:
		_preview_root.rotation.y += delta * 0.8


func _swatch_row(parent: Control, title: String, key: String, colors: Array) -> void:
	var row := UI.hbox(10)
	var l := UI.label(title, 28)
	l.custom_minimum_size = Vector2(96, 0)
	row.add_child(l)
	var flow := HFlowContainer.new()  # wraps: there are more colours than fit in one line
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 10)
	flow.add_theme_constant_override("v_separation", 8)
	row.add_child(flow)
	var group := ButtonGroup.new()
	for c in colors:
		var b := Button.new()
		b.custom_minimum_size = Vector2(62, 62)
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = data[key] == c
		for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			var chosen: bool = state.contains("pressed")
			b.add_theme_stylebox_override(state, UI.box(Color(c), 31, 0, 5 if chosen else 1, UI.YELLOW if chosen else UI.INK))
		b.pressed.connect(_choose.bind(key, c))
		flow.add_child(b)
	parent.add_child(row)


func _choose(key: String, value: String) -> void:
	data[key] = value
	_refresh()
	changed.emit()


func _refresh() -> void:
	var d := get_data()
	_model.dress(d)
	for key in _styles:
		var row: Array = _styles[key]
		row[0].text = "Bald" if d[key] == "bald" else str(row[1][d[key]]) + row[2]
	if d["top_style"] == "duster":
		_styles["legs_style"][0].text = "Covered by the duster"
	var p: Dictionary = CharData.PROFESSIONS[d["profession"]]
	_job_name.text = p["name"]
	_job_text.text = p["desc"] if p["skill"] == "" else "%s 1. %s" % [SkillsData.LABELS[p["skill"]], p["desc"]]
	_job_buff.text = "+ " + p["buff"]
	_job_debuff.text = "- " + p["debuff"]
