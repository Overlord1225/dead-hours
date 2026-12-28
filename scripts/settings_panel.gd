extends VBoxContainer
## Settings rows shared by the main menu and the in-game pause menu. Every change is applied at once
## and saved through the Settings autoload.

const VIEW_NAMES := ["Near", "Medium", "Far"]


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	_header("Audio")
	_slider("Master volume", Settings.master, 0.0, 1.0, func(v): Settings.master = v)
	_slider("Music volume", Settings.music, 0.0, 1.0, func(v): Settings.music = v)
	_slider("Effects volume", Settings.sfx, 0.0, 1.0, func(v): Settings.sfx = v)
	_header("Graphics")
	_toggle("Shadows", Settings.shadows, func(on): Settings.shadows = on)
	_choice("View distance", VIEW_NAMES, Settings.view_distance, func(i): Settings.view_distance = i)
	_slider("Render scale", Settings.render_scale, 0.5, 1.0, func(v): Settings.render_scale = v)
	_header("Controls")
	_slider("Joystick size", Settings.joystick_size, 0.7, 1.5, func(v): Settings.joystick_size = v)
	_toggle("Left-handed layout", Settings.left_handed, func(on): Settings.left_handed = on)
	_header("Game")
	_toggle("Text chat", Settings.chat_enabled, func(on): Settings.chat_enabled = on)


func _header(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 30)
	l.modulate = Color(1, 0.8, 0.5)
	add_child(l)


func _row(text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, 56)
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 24)
	l.custom_minimum_size = Vector2(240, 0)
	row.add_child(l)
	add_child(row)
	return row


func _slider(text: String, value: float, lo: float, hi: float, setter: Callable) -> void:
	var row := _row(text)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.05
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.custom_minimum_size = Vector2(0, 40)
	s.value_changed.connect(func(v: float):
		setter.call(v)
		Settings.apply())
	row.add_child(s)


func _toggle(text: String, value: bool, setter: Callable) -> void:
	var row := _row(text)
	var b := CheckButton.new()
	b.button_pressed = value
	b.toggled.connect(func(on: bool):
		setter.call(on)
		Settings.apply())
	row.add_child(b)


func _choice(text: String, options: Array, selected: int, setter: Callable) -> void:
	var row := _row(text)
	var o := OptionButton.new()
	o.add_theme_font_size_override("font_size", 24)
	for n in options:
		o.add_item(n)
	o.select(selected)
	o.custom_minimum_size = Vector2(200, 50)
	o.item_selected.connect(func(i: int):
		setter.call(i)
		Settings.apply())
	row.add_child(o)
