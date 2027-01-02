extends Node
## Autoload "Settings": player options saved in user://settings.cfg. Creates the Music and SFX audio
## buses at startup (so it must be listed before Sfx in the autoload order) and applies options live.

signal changed
signal device_changed  # the player went from the touch screen to the keyboard and mouse, or back

const PATH := "user://settings.cfg"
const VIEW_RADII := [1, 2, 3]  # chunk radius loaded around the player for near / medium / far
const BUTTON_LAYOUT := 2  # raise when the default button places change: moved ones are then put back, once
## Keyboard and mouse actions, for the rebinding page: [group, [[id, name, [key, other key]], ...]]. A code is a
## physical keycode, or minus a mouse button. 0 is no key. Escape is not among them: it always pauses and goes back.
const ACTIONS := [
	["Moving", [["up", "Move up, gas", [KEY_W, KEY_UP]], ["down", "Move down, brake", [KEY_S, KEY_DOWN]],
		["left", "Move or steer left", [KEY_A, KEY_LEFT]], ["right", "Move or steer right", [KEY_D, KEY_RIGHT]],
		["run", "Run", [KEY_SHIFT, 0]], ["sneak", "Sneak", [KEY_C, 0]]]],
	["Fighting", [["aim", "Take aim", [-MOUSE_BUTTON_RIGHT, 0]], ["attack", "Attack", [-MOUSE_BUTTON_LEFT, 0]],
		["shove", "Shove", [KEY_SPACE, 0]], ["reload", "Reload", [KEY_R, 0]], ["weapon", "Last weapon, hold for all", [KEY_Q, 0]],
		["weapon1", "Fists", [KEY_1, 0]], ["weapon2", "Weapon 2", [KEY_2, 0]], ["weapon3", "Weapon 3", [KEY_3, 0]],
		["weapon4", "Weapon 4", [KEY_4, 0]], ["weapon5", "Weapon 5", [KEY_5, 0]],
		["weapon6", "Weapon 6", [KEY_6, 0]], ["flashlight", "Flashlight", [KEY_F, 0]]]],
	["Things and screens", [["use", "Use, search, get out", [KEY_E, 0]], ["bag", "Bag", [KEY_TAB, KEY_I]],
		["chat", "Chat", [KEY_ENTER, KEY_KP_ENTER]], ["map", "Map", [KEY_M, 0]], ["controls", "Controls list", [KEY_F1, 0]]]],
	["View", [["zoom_in", "Zoom in", [-MOUSE_BUTTON_WHEEL_UP, 0]], ["zoom_out", "Zoom out", [-MOUSE_BUTTON_WHEEL_DOWN, 0]],
		["turn", "Turn the view (hold and drag)", [-MOUSE_BUTTON_MIDDLE, 0]]]],
	["Driving", [["horn", "Horn", [KEY_H, 0]], ["lights", "Lights", [KEY_L, 0]]]],
]
const MOUSE_NAMES := {MOUSE_BUTTON_LEFT: "Left click", MOUSE_BUTTON_RIGHT: "Right click", MOUSE_BUTTON_MIDDLE: "Middle button",
	MOUSE_BUTTON_WHEEL_UP: "Wheel up", MOUSE_BUTTON_WHEEL_DOWN: "Wheel down", MOUSE_BUTTON_WHEEL_LEFT: "Wheel left",
	MOUSE_BUTTON_WHEEL_RIGHT: "Wheel right", MOUSE_BUTTON_XBUTTON1: "Mouse 4", MOUSE_BUTTON_XBUTTON2: "Mouse 5"}
const WHEEL_MS := 60  # a notch of the wheel counts as held this long
## dB added to a bus on top of its slider, so that full volume is louder than the recordings alone.
const BUS_BOOST := {"Master": 2.0, "SFX": 2.0}
const AFTER_TOUCH := 800  # ms: a mouse event this soon after a finger may be the phone's own echo of it

var master := 1.0
var music := 0.7
var sfx := 1.0
var shadows := false
var low_graphics := false  # for a weak phone: fewer lights and drops, no shadows, a softer picture
var view_distance := 1  # index into VIEW_RADII
var render_scale := 1.0
var joystick_size := 1.0
var left_handed := false
var lock_stick := false  # the move stick stays in its place
var drive_swapped := false  # driving: gas and brake on the right, steering on the left
var chat_enabled := true
var button_size := 1.0
var always_needs := true  # food, water and rest on screen all the time, not only when low
var less_motion := false  # the pictures behind the menus hold still
var blood := 1  # in fighting: 0 off, 1 reduced, 2 full (fx.gd)
var view_yaw := PI / 4.0  # rad, where the camera was last turned to (player.gd)
var view_size := 11.0  # m, how far the camera was last zoomed (player.gd)
var button_pos := {}  # button name -> [from the right edge, from the bottom], where moved (touch_controls.gd)
var stick_pos := []  # the move stick: [from its side's edge, from the bottom], [] where it starts
var chat_rect := []  # the chat on a touch screen: [x, y, width, height], [] where it starts
var binds := {}  # action -> [code, other code] (ACTIONS)
var capturing := false  # the rebinding page is waiting for a key: Escape is its own
var _mouse_held := {}  # real mouse buttons that are down
var _wheel_at := {}  # wheel button -> ms of its last notch
var last_map := "suburb"  # shown behind the main menu
var played_map := ""  # the map last played, "" before the first game: its card is tagged
var stick_shown := false  # the moving hand has taught the stick
var attack_shown := false
var touch := true  # the device last used, not saved: true for the touch screen, false for keyboard and mouse
var _touched_at := -AFTER_TOUCH
## A PC: no touch buttons. A headless run (the tests) is not one, whatever it runs on.
var desktop := OS.has_feature("pc") and DisplayServer.get_name() != "headless"


## The phone keyboard covers the lower screen: the whole 2D picture moves up until the text box being typed in shows
## above it, and back down when it closes.
func _process(_delta: float) -> void:
	var root := get_tree().root
	var focus := root.gui_get_focus_owner()
	var lift := 0.0
	if (focus is LineEdit or focus is TextEdit) and DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		var height := root.get_visible_rect().size.y
		var keyboard := DisplayServer.virtual_keyboard_get_height() * height / maxf(1.0, DisplayServer.window_get_size().y)
		lift = keyboard_lift(focus.get_global_rect(), height, keyboard)
	if root.global_canvas_transform.origin.y != -lift:
		root.global_canvas_transform = Transform2D(0.0, Vector2(0.0, -lift))


## How far up the picture goes for `box` to clear a keyboard of height `keyboard`, never taking its top off screen.
static func keyboard_lift(box: Rect2, height: float, keyboard: float) -> float:
	if keyboard <= 0.0:
		return 0.0
	return clampf(box.end.y + 12.0 - (height - keyboard), 0.0, maxf(0.0, box.position.y))


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # text boxes are typed in while the game is paused too
	reset_binds()
	_setup_buses()
	load_settings()
	apply()
	# A headless run (the tests) has no screen to ask: it starts as a phone does.
	touch = not desktop and (OS.has_feature("mobile") or DisplayServer.is_touchscreen_available() or DisplayServer.get_name() == "headless")
	get_tree().root.window_input.connect(watch_input)  # sees everything, before anything takes it


## Follows which device is in use. The mouse Godot makes of a finger does not count, nor does typing a name.
func watch_input(e: InputEvent) -> void:
	if e.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if e is InputEventMouseButton:
		_track_mouse(e)
	if e is InputEventScreenTouch or e is InputEventScreenDrag:
		_touched_at = Time.get_ticks_msec()
		_use_touch(true)
	elif e is InputEventKey:
		var focus := get_viewport().gui_get_focus_owner()
		if e.pressed and not e.echo and not (focus is LineEdit or focus is TextEdit) \
				and (e.keycode == KEY_ESCAPE or is_bound(e.physical_keycode if e.physical_keycode != 0 else e.keycode)):
			_use_touch(false)
	elif Time.get_ticks_msec() - _touched_at >= AFTER_TOUCH:
		if e is InputEventMouseButton and e.pressed or e is InputEventMouseMotion and e.relative.length() >= 3.0:
			_use_touch(false)


## Which mouse buttons are down, for down().
func _track_mouse(e: InputEventMouseButton) -> void:
	if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
		_wheel_at[e.button_index] = Time.get_ticks_msec()
	elif e.pressed:
		_mouse_held[e.button_index] = true
	else:
		_mouse_held.erase(e.button_index)


func _use_touch(on: bool) -> void:
	on = on and not desktop
	if on != touch:
		touch = on
		device_changed.emit()


## The wording for the device in use.
func words(for_touch: String, for_keys: String) -> String:
	return for_touch if touch else for_keys


# ---------------------------------------------------------------- keys

func reset_binds() -> void:
	for group: Array in ACTIONS:
		for a: Array in group[1]:
			binds[a[0]] = (a[2] as Array).duplicate()


func is_bound(code: int) -> bool:
	return code != 0 and binds.values().any(func(b: Array): return code in b)


## True while a key or mouse button of `action` is down. A finger's mouse never counts: only what watch_input saw.
## Input is asked too, so that a release that never reached us (focus lost) leaves nothing held.
func down(action: String, mouse_too := true) -> bool:
	for code: int in binds[action]:
		if code > 0:
			if Input.is_physical_key_pressed(code):
				return true
		elif code < 0 and mouse_too:
			if Time.get_ticks_msec() - int(_wheel_at.get(-code, -WHEEL_MS)) < WHEEL_MS:
				return true
			if _mouse_held.has(-code) and Input.is_mouse_button_pressed(-code):
				return true
	return false


## True if `e` is a press of one of `action`'s keys or buttons.
func pressed_by(e: InputEvent, action: String) -> bool:
	var code := code_of(e)  # 0 for a finger, which an action's empty second slot must not match
	return code != 0 and e.is_pressed() and not e.is_echo() and code in binds[action]


## The code of a key or mouse button event, 0 for anything else.
static func code_of(e: InputEvent) -> int:
	if e is InputEventKey:
		return e.physical_keycode if e.physical_keycode != 0 else e.keycode
	if e is InputEventMouseButton:
		return -e.button_index
	return 0


static func code_name(code: int) -> String:
	if code == 0:
		return "-"
	if code < 0:
		return MOUSE_NAMES.get(-code, "Mouse %d" % -code)
	var local := DisplayServer.keyboard_get_keycode_from_physical(code) if OS.has_feature("pc") and DisplayServer.get_name() != "headless" else code  # a phone has no layout to ask
	return OS.get_keycode_string(local if local != 0 else code)


## What to call `action`'s key in a hint: its first, or the other one if the first is empty.
func key_name(action: String) -> String:
	var b: Array = binds[action]
	return code_name(b[0] if b[0] != 0 else b[1])


## Gives `action` the key `code` in `slot` (0 or 1). A key already in use swaps with the old one. Returns why not, or "".
func bind(action: String, slot: int, code: int) -> String:
	if code == KEY_ESCAPE or code == 0:
		return "That key cannot be used"
	var old: int = binds[action][slot]
	for other: String in binds:
		var j: int = (binds[other] as Array).find(code)
		if j == -1:
			continue
		if old == 0 and other != action and binds[other][1 - j] == 0:
			return "%s is the only key for something else" % code_name(code)
		binds[other][j] = old
		break
	binds[action][slot] = code
	apply()
	return ""


func _setup_buses() -> void:
	for bus_name in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")
	# The boost must not make loud moments crackle.
	AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())


func load_radius() -> int:
	return VIEW_RADII[clampi(view_distance, 0, VIEW_RADII.size() - 1)]


func load_settings() -> void:
	if OS.has_feature("mobile"):
		render_scale = safe_scale(DisplayServer.screen_get_size())  # only until the player has chosen one
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	master = clampf(float(cfg.get_value("audio", "master", master)), 0.0, 1.0)
	music = clampf(float(cfg.get_value("audio", "music", music)), 0.0, 1.0)
	sfx = clampf(float(cfg.get_value("audio", "sfx", sfx)), 0.0, 1.0)
	shadows = bool(cfg.get_value("graphics", "shadows", shadows))
	low_graphics = bool(cfg.get_value("graphics", "low", low_graphics))
	view_distance = clampi(int(cfg.get_value("graphics", "view_distance", view_distance)), 0, VIEW_RADII.size() - 1)
	render_scale = clampf(float(cfg.get_value("graphics", "render_scale", render_scale)), 0.5, 1.0)
	joystick_size = clampf(float(cfg.get_value("controls", "joystick_size", joystick_size)), 0.7, 1.5)
	left_handed = bool(cfg.get_value("controls", "left_handed", left_handed))
	chat_enabled = bool(cfg.get_value("game", "chat_enabled", chat_enabled))
	blood = clampi(int(cfg.get_value("game", "blood", blood)), 0, 2)
	button_size = clampf(float(cfg.get_value("controls", "button_size", button_size)), 0.8, 1.3)
	# A file from before it was on by default holds the old "off" whether or not it was ever chosen.
	if cfg.has_section_key("controls", "needs_default"):
		always_needs = bool(cfg.get_value("controls", "always_needs", always_needs))
	less_motion = bool(cfg.get_value("graphics", "less_motion", less_motion))
	button_pos = cfg.get_value("controls", "button_pos", {})
	if int(cfg.get_value("controls", "layout", 1)) < BUTTON_LAYOUT:
		button_pos = {}
	stick_pos = cfg.get_value("controls", "stick_pos", [])
	chat_rect = cfg.get_value("controls", "chat_rect", [])
	for action: String in binds:
		var saved = cfg.get_value("keys", action) if cfg.has_section_key("keys", action) else null
		if saved is Array and saved.size() == 2:
			binds[action] = [int(saved[0]), int(saved[1])]
	lock_stick = bool(cfg.get_value("controls", "lock_stick", lock_stick))
	drive_swapped = bool(cfg.get_value("controls", "drive_swapped", drive_swapped))
	last_map = str(cfg.get_value("game", "last_map", last_map))
	if last_map == "town":  # a map that has been removed
		last_map = "suburb"
	played_map = str(cfg.get_value("game", "played_map", played_map))
	stick_shown = bool(cfg.get_value("controls", "stick_shown", stick_shown))
	attack_shown = bool(cfg.get_value("controls", "attack_shown", attack_shown))
	view_yaw = wrapf(float(cfg.get_value("controls", "view_yaw", view_yaw)), -PI, PI)
	view_size = float(cfg.get_value("controls", "view_size", view_size))


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master", master)
	cfg.set_value("audio", "music", music)
	cfg.set_value("audio", "sfx", sfx)
	cfg.set_value("graphics", "shadows", shadows)
	cfg.set_value("graphics", "low", low_graphics)
	cfg.set_value("graphics", "view_distance", view_distance)
	cfg.set_value("graphics", "render_scale", render_scale)
	cfg.set_value("controls", "joystick_size", joystick_size)
	cfg.set_value("controls", "left_handed", left_handed)
	cfg.set_value("game", "chat_enabled", chat_enabled)
	cfg.set_value("game", "blood", blood)
	cfg.set_value("controls", "button_size", button_size)
	cfg.set_value("controls", "always_needs", always_needs)
	cfg.set_value("controls", "needs_default", true)
	cfg.set_value("graphics", "less_motion", less_motion)
	cfg.set_value("controls", "button_pos", button_pos)
	cfg.set_value("controls", "layout", BUTTON_LAYOUT)
	cfg.set_value("controls", "stick_pos", stick_pos)
	cfg.set_value("controls", "chat_rect", chat_rect)
	for action: String in binds:
		cfg.set_value("keys", action, binds[action])
	cfg.set_value("controls", "lock_stick", lock_stick)
	cfg.set_value("controls", "drive_swapped", drive_swapped)
	cfg.set_value("game", "last_map", last_map)
	cfg.set_value("game", "played_map", played_map)
	cfg.set_value("controls", "stick_shown", stick_shown)
	cfg.set_value("controls", "attack_shown", attack_shown)
	cfg.set_value("controls", "view_yaw", view_yaw)
	cfg.set_value("controls", "view_size", view_size)
	cfg.save(PATH)


## The 3D resolution a phone starts with: never more than SAFE_LINES on the short side, which a weak one can draw.
const SAFE_LINES := 900.0


static func safe_scale(screen: Vector2i) -> float:
	var lines := mini(screen.x, screen.y)
	return 1.0 if lines <= 0 else clampf(snappedf(SAFE_LINES / lines, 0.05), 0.5, 1.0)


const LOW_SCALE := 0.7  # the most 3D resolution low graphics draws; the chosen value is kept


## Push the current values to the engine, tell listeners, and persist.
func apply() -> void:
	_set_bus("Master", master)
	_set_bus("Music", music)
	_set_bus("SFX", sfx)
	get_tree().root.scaling_3d_scale = minf(render_scale, LOW_SCALE) if low_graphics else render_scale
	changed.emit()
	save_settings()


func _set_bus(bus_name: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	AudioServer.set_bus_mute(idx, linear <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.001)) + BUS_BOOST.get(bus_name, 0.0))
