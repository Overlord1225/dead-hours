extends HBoxContainer
## Settings, shared by the main menu and the in-game pause menu: four pages. Every change is applied at once
## and saved through the Settings autoload.

const UI := preload("res://scripts/ui.gd")
const LayoutEditor := preload("res://scripts/layout_editor.gd")
const DragScroll := preload("res://scripts/drag_scroll.gd")
const VIEW_NAMES := ["Near", "Medium", "Far"]
const BLOOD_NAMES := ["Off", "Reduced", "Full"]
const PAGES := [["Sound", "sound"], ["Graphics", "screen"], ["Controls", "pad"], ["Game", "gear"]]
const KEYS := "WASD move, mouse aims, left click fires, Shift run, C sneak, E use, R reload, Space shove, Tab bag, Q swap weapon (hold for all), wheel zoom, drag with the middle button to turn the view, Enter chat, Esc pause, H horn, L lights"

var _tabs: Array[Button] = []
var _pages: Array[Control] = []
var _page: VBoxContainer


func _ready() -> void:
	add_theme_constant_override("separation", 48)
	var rail := UI.vbox(6)
	add_child(rail)
	for i in PAGES.size():
		var b := UI.button(PAGES[i][0], 340, 84, "", PAGES[i][1], 36)
		b.toggle_mode = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(show_page.bind(i))
		rail.add_child(b)
		_tabs.append(b)

	_new_page()
	_slider("Master", Settings.master, 0.0, 1.0, func(v): Settings.master = v)
	_slider("SFX", Settings.sfx, 0.0, 1.0, func(v): Settings.sfx = v)
	_slider("Music", Settings.music, 0.0, 1.0, func(v): Settings.music = v)

	_new_page()
	_toggle("Shadows", Settings.shadows, func(on): Settings.shadows = on)
	var view := UI.Segmented.new()
	view.setup(VIEW_NAMES, Settings.view_distance, 64)
	view.picked.connect(func(i):
		Settings.view_distance = i
		Settings.apply())
	_row("View distance", view)
	_hint("How much of the map loads around you. Near is fastest.")
	_slider("3D resolution", Settings.render_scale, 0.5, 1.0, func(v): Settings.render_scale = v)
	_hint("Lower is faster and blurrier.")
	_toggle("Less motion", Settings.less_motion, func(on): Settings.less_motion = on)

	_new_page()
	_slider("Button size", Settings.button_size, 0.8, 1.3, func(v): Settings.button_size = v)
	_slider("Stick size", Settings.joystick_size, 0.7, 1.5, func(v): Settings.joystick_size = v)
	_toggle("Left-handed", Settings.left_handed, func(on): Settings.left_handed = on)
	_toggle("Lock joystick", Settings.lock_stick, func(on): Settings.lock_stick = on)
	_toggle("Swap driving sides", Settings.drive_swapped, func(on): Settings.drive_swapped = on)
	var move := UI.button("Move the buttons", 360, 84)
	move.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	move.pressed.connect(_move_buttons)
	_page.add_child(move)
	if OS.has_feature("pc"):
		var keys := UI.wrapped("Keyboard: " + KEYS, 18)
		keys.custom_minimum_size.x = 400
		_page.add_child(keys)
	# This page fits the screen: no scroll bar, and closer rows.
	(_pages.back() as ScrollContainer).vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_page.add_theme_constant_override("separation", 6)
	for row: Control in _page.get_children():
		if row is HBoxContainer:
			row.custom_minimum_size.y = 68

	_new_page()
	if get_tree().get_first_node_in_group("local_player") == null:
		_name_row()  # the name goes to the host on joining, so it is not changed in a game
	_toggle("Text chat", Settings.chat_enabled, func(on): Settings.chat_enabled = on)
	var blood := UI.Segmented.new()
	blood.setup(BLOOD_NAMES, Settings.blood, 64)
	blood.picked.connect(func(i):
		Settings.blood = i
		Settings.apply())
	_row("Blood", blood)
	_toggle("Always show needs", Settings.always_needs, func(on): Settings.always_needs = on)
	_page.add_child(UI.label("Version " + Net.GAME_VERSION, 24, UI.DIM))
	show_page(0)


func _name_row() -> void:
	var edit := LineEdit.new()
	edit.name = "PlayerName"
	edit.text = Net.player_name
	edit.placeholder_text = "Your name"
	edit.max_length = 14
	edit.custom_minimum_size = Vector2(0, 68)
	edit.add_theme_font_size_override("font_size", 32)
	edit.text_changed.connect(func(t: String):
		Net.player_name = t.strip_edges() if not t.strip_edges().is_empty() else "Survivor"
		Net.save_identity())
	_row("Your name", edit)


func show_page(i: int) -> void:
	for n in _pages.size():
		_pages[n].visible = n == i
		_tabs[n].set_pressed_no_signal(n == i)


func _move_buttons() -> void:
	var editor := LayoutEditor.new()
	var layer := CanvasLayer.new()
	layer.layer = 8  # over the HUD and the pause menu
	layer.add_child(editor)
	add_child(layer)
	editor.tree_exited.connect(layer.queue_free)


func _new_page() -> void:
	var scroll := DragScroll.new()  # a page taller than the screen scrolls
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	_page = UI.vbox(10)
	_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_page)
	_pages.append(scroll)


func _row(text: String, control: Control) -> void:
	var row := UI.hbox(20)
	row.custom_minimum_size = Vector2(0, 80)
	var l := UI.label(text, 32)
	l.custom_minimum_size = Vector2(300, 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	if control is UI.Switch:
		control.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	else:
		control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(control)
	_page.add_child(row)


func _slider(text: String, value: float, lo: float, hi: float, setter: Callable) -> void:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.05
	s.value = value
	s.custom_minimum_size = Vector2(0, 48)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var number := UI.label("%d%%" % roundi(value * 100.0), 30)
	number.custom_minimum_size = Vector2(100, 0)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	s.value_changed.connect(func(v: float):
		number.text = "%d%%" % roundi(v * 100.0)
		setter.call(v)
		Settings.apply())
	var both := UI.hbox(12)
	both.add_child(s)
	both.add_child(number)
	_row(text, both)


## One line under a row that says what it does.
func _hint(text: String) -> void:
	_page.add_child(UI.label(text, 22, UI.DIM))


func _toggle(text: String, value: bool, setter: Callable) -> void:
	var b := UI.Switch.new(value)
	b.toggled.connect(func(on: bool):
		setter.call(on)
		Settings.apply())
	_row(text, b)
