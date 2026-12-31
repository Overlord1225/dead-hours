extends Node
## Autoload "Settings": player options saved in user://settings.cfg. Creates the Music and SFX audio
## buses at startup (so it must be listed before Sfx in the autoload order) and applies options live.

signal changed

const PATH := "user://settings.cfg"
const VIEW_RADII := [1, 2, 3]  # chunk radius loaded around the player for near / medium / far
const BUTTON_LAYOUT := 2  # raise when the default button places change: moved ones are then put back, once

var master := 1.0
var music := 0.7
var sfx := 1.0
var shadows := false
var view_distance := 1  # index into VIEW_RADII
var render_scale := 1.0
var joystick_size := 1.0
var left_handed := false
var lock_stick := false  # the move stick stays in its place
var lock_zoom := false  # pinching does not zoom
var drive_swapped := false  # driving: gas and brake on the right, steering on the left
var chat_enabled := true
var button_size := 1.0
var always_needs := false  # food, water and rest on screen all the time, not only when low
var less_motion := false  # the pictures behind the menus hold still
var blood := 1  # in fighting: 0 off, 1 reduced, 2 full (fx.gd)
var view_yaw := PI / 4.0  # rad, where the camera was last turned to (player.gd)
var button_pos := {}  # button name -> [from the right edge, from the bottom], where moved (touch_controls.gd)
var last_map := "town"  # shown behind the main menu
var stick_shown := false  # the moving hand has taught the stick
var attack_shown := false


func _ready() -> void:
	_setup_buses()
	load_settings()
	apply()


func _setup_buses() -> void:
	for bus_name in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")


func load_radius() -> int:
	return VIEW_RADII[clampi(view_distance, 0, VIEW_RADII.size() - 1)]


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	master = clampf(float(cfg.get_value("audio", "master", master)), 0.0, 1.0)
	music = clampf(float(cfg.get_value("audio", "music", music)), 0.0, 1.0)
	sfx = clampf(float(cfg.get_value("audio", "sfx", sfx)), 0.0, 1.0)
	shadows = bool(cfg.get_value("graphics", "shadows", shadows))
	view_distance = clampi(int(cfg.get_value("graphics", "view_distance", view_distance)), 0, VIEW_RADII.size() - 1)
	render_scale = clampf(float(cfg.get_value("graphics", "render_scale", render_scale)), 0.5, 1.0)
	joystick_size = clampf(float(cfg.get_value("controls", "joystick_size", joystick_size)), 0.7, 1.5)
	left_handed = bool(cfg.get_value("controls", "left_handed", left_handed))
	chat_enabled = bool(cfg.get_value("game", "chat_enabled", chat_enabled))
	blood = clampi(int(cfg.get_value("game", "blood", blood)), 0, 2)
	button_size = clampf(float(cfg.get_value("controls", "button_size", button_size)), 0.8, 1.3)
	always_needs = bool(cfg.get_value("controls", "always_needs", always_needs))
	less_motion = bool(cfg.get_value("graphics", "less_motion", less_motion))
	button_pos = cfg.get_value("controls", "button_pos", {})
	if int(cfg.get_value("controls", "layout", 1)) < BUTTON_LAYOUT:
		button_pos = {}
	lock_stick = bool(cfg.get_value("controls", "lock_stick", lock_stick))
	lock_zoom = bool(cfg.get_value("controls", "lock_zoom", lock_zoom))
	drive_swapped = bool(cfg.get_value("controls", "drive_swapped", drive_swapped))
	last_map = str(cfg.get_value("game", "last_map", last_map))
	stick_shown = bool(cfg.get_value("controls", "stick_shown", stick_shown))
	attack_shown = bool(cfg.get_value("controls", "attack_shown", attack_shown))
	view_yaw = wrapf(float(cfg.get_value("controls", "view_yaw", view_yaw)), -PI, PI)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master", master)
	cfg.set_value("audio", "music", music)
	cfg.set_value("audio", "sfx", sfx)
	cfg.set_value("graphics", "shadows", shadows)
	cfg.set_value("graphics", "view_distance", view_distance)
	cfg.set_value("graphics", "render_scale", render_scale)
	cfg.set_value("controls", "joystick_size", joystick_size)
	cfg.set_value("controls", "left_handed", left_handed)
	cfg.set_value("game", "chat_enabled", chat_enabled)
	cfg.set_value("game", "blood", blood)
	cfg.set_value("controls", "button_size", button_size)
	cfg.set_value("controls", "always_needs", always_needs)
	cfg.set_value("graphics", "less_motion", less_motion)
	cfg.set_value("controls", "button_pos", button_pos)
	cfg.set_value("controls", "layout", BUTTON_LAYOUT)
	cfg.set_value("controls", "lock_stick", lock_stick)
	cfg.set_value("controls", "lock_zoom", lock_zoom)
	cfg.set_value("controls", "drive_swapped", drive_swapped)
	cfg.set_value("game", "last_map", last_map)
	cfg.set_value("controls", "stick_shown", stick_shown)
	cfg.set_value("controls", "attack_shown", attack_shown)
	cfg.set_value("controls", "view_yaw", view_yaw)
	cfg.save(PATH)


## Push the current values to the engine, tell listeners, and persist.
func apply() -> void:
	_set_bus("Master", master)
	_set_bus("Music", music)
	_set_bus("SFX", sfx)
	get_tree().root.scaling_3d_scale = render_scale
	changed.emit()
	save_settings()


func _set_bus(bus_name: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	AudioServer.set_bus_mute(idx, linear <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.001)))
