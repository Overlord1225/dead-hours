extends VBoxContainer
## Character editor: preview, gender, hair, colours, profession. Used by the main menu and by the
## in-game creation screen. Emits `changed` after every edit; get_data() returns a valid dictionary.

signal changed

const CharData := preload("res://scripts/character_data.gd")
const ModelScript := preload("res://scripts/character_model.gd")
const SkillsData := preload("res://scripts/skills.gd")

var data: Dictionary = CharData.defaults()
var _model
var _preview_root: Node3D
var _pick_row: Control
var _buttons := {}  # "group:value" -> Button, to keep toggle state in sync with data


func setup(initial: Dictionary) -> void:
	data = CharData.sanitize(initial)
	add_theme_constant_override("separation", 10)
	_build_preview()
	_choice_row("Body", "gender", CharData.GENDERS, {"male": "Male", "female": "Female"})
	_choice_row("Hair style", "hair_style", CharData.HAIR_STYLES, CharData.HAIR_STYLE_LABELS)
	_swatch_row("Hair colour", "hair_color", CharData.HAIR_COLORS)
	_swatch_row("Skin tone", "skin", CharData.SKIN_TONES)
	_swatch_row("Top", "top", CharData.TOP_COLORS)
	_swatch_row("Trousers", "legs", CharData.LEG_COLORS)
	add_child(_label("Profession", 26))
	var group := ButtonGroup.new()
	for id in CharData.PROFESSIONS:
		var p: Dictionary = CharData.PROFESSIONS[id]
		var skill_text := "" if p.get("pick", false) else " (%s 1)" % SkillsData.LABELS[p["skill"]]
		var b := _button("%s%s: %s" % [p["name"], skill_text, p["desc"]], 60, 22)
		b.toggle_mode = true
		b.button_group = group
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD
		b.button_pressed = data["profession"] == id
		b.pressed.connect(_choose.bind("profession", id))
		add_child(b)
	_pick_row = VBoxContainer.new()
	_pick_row.add_child(_label("Skill that starts at level 1", 22))
	add_child(_pick_row)
	var pick_group := ButtonGroup.new()
	var hb := HBoxContainer.new()
	for sk in SkillsData.NAMES:
		var pb := _button(SkillsData.LABELS[sk], 56, 20)
		pb.toggle_mode = true
		pb.button_group = pick_group
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.button_pressed = data["pick"] == sk
		pb.pressed.connect(_choose.bind("pick", sk))
		hb.add_child(pb)
	_pick_row.add_child(hb)
	_refresh()


func get_data() -> Dictionary:
	return CharData.sanitize(data)


func _label(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	return l


func _button(text: String, h: float, size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, h)
	b.add_theme_font_size_override("font_size", size)
	return b


func _build_preview() -> void:
	var holder := CenterContainer.new()
	add_child(holder)
	var box := SubViewportContainer.new()
	box.stretch = true
	box.custom_minimum_size = Vector2(240, 300)
	holder.add_child(box)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.size = Vector2i(240, 300)
	vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	box.add_child(vp)
	_preview_root = Node3D.new()
	vp.add_child(_preview_root)
	_model = ModelScript.new()
	_preview_root.add_child(_model)
	_model.setup(Color(data["top"]), Color(data["legs"]))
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


func _choice_row(title: String, key: String, values: Array, labels: Dictionary) -> void:
	add_child(_label(title, 24))
	var row := HBoxContainer.new()
	var group := ButtonGroup.new()
	for v in values:
		var b := _button(str(labels.get(v, v)), 60, 22)
		b.toggle_mode = true
		b.button_group = group
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.button_pressed = data[key] == v
		b.pressed.connect(_choose.bind(key, v))
		_buttons["%s:%s" % [key, v]] = b
		row.add_child(b)
	add_child(row)


func _swatch_row(title: String, key: String, colors: Array) -> void:
	add_child(_label(title, 24))
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	var group := ButtonGroup.new()
	for c in colors:
		var b := Button.new()
		b.custom_minimum_size = Vector2(64, 64)
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = data[key] == c
		for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(c)
			sb.set_corner_radius_all(8)
			sb.set_border_width_all(6 if state.contains("pressed") else 2)
			sb.border_color = Color.WHITE if state.contains("pressed") else Color(0, 0, 0, 0.5)
			b.add_theme_stylebox_override(state, sb)
		b.pressed.connect(_choose.bind(key, c))
		row.add_child(b)
	add_child(row)


func _choose(key: String, value: String) -> void:
	data[key] = value
	_refresh()
	changed.emit()


func _refresh() -> void:
	var d := get_data()
	_model.set_outfit(Color(d["top"]), Color(d["legs"]))
	_model.apply_look(d["gender"], d["hair_style"], Color(d["hair_color"]), Color(d["skin"]))
	_pick_row.visible = CharData.PROFESSIONS[d["profession"]].get("pick", false)
