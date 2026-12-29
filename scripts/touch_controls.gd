extends Control
## On-screen controls: floating move stick on the left half; ATTACK, SPRINT (hold), CROUCH (toggle) and
## USE buttons on the right half. A tap on ATTACK fires or swings once in the facing direction and holding
## it repeats. Dragging from it turns it into an aim stick, which fires at its outer ring.

const BASE_RADIUS := 90.0
const FIRE_AT := 0.8  # aim stick deflection (0..1) that pulls the trigger
const AIM_DEADZONE := 0.15
const TAP_SECONDS := 0.25
const TAP_PIXELS := 24.0
const INTERACT_R := 55.0
const ATTACK_R := 75.0
const ATTACK_SLACK := 15.0  # a thumb this far outside the ATTACK circle still counts
const BTN_R := 48.0

var move_vector := Vector2.ZERO
var aim_vector := Vector2.ZERO  # screen axes, length 0..1
var sprint_held := false
var vehicle_mode := false  # driving: the RUN and SNEAK buttons become HORN and LIGHTS
var lights_on := false
var crouch_on := false  # shown highlighted; the player owns the real state

## Set false while a full-screen UI is open. blocked: screen Rect2s (HUD buttons) that ignore touches here.
var enabled := true
var blocked: Array = []

var _stick_id := -1
var _origin := Vector2.ZERO
var _pos := Vector2.ZERO
var _aim_id := -1
var _aim_origin := Vector2.ZERO
var _aim_pos := Vector2.ZERO
var _aim_held := 0.0  # s the aim finger has been down
var _aim_moved := false  # dragged: from here on it is an aim stick
var _sprint_id := -1
var _interact_flag := false
var use_label := "USE"  # shown on the USE button: the action for what is in reach
var use_active := false  # something is in reach
var _crouch_flag := false
var _horn_flag := false
var _lights_flag := false
var _tap_flag := false


## True while the aim finger is down and pushed past the dead zone.
var aiming: bool:
	get:
		return _aim_id != -1 and aim_vector.length() > AIM_DEADZONE

## True while ATTACK is held still, or the aim stick is held at the trigger ring.
var fire_held: bool:
	get:
		if _aim_id == -1:
			return false
		return aim_vector.length() >= FIRE_AT if _aim_moved else _aim_held >= TAP_SECONDS


func _radius() -> float:
	return BASE_RADIUS * Settings.joystick_size


## Mirrors an x position for the left-handed layout.
func _mx(x: float) -> float:
	return get_viewport_rect().size.x - x if Settings.left_handed else x


func _attack_pos() -> Vector2:
	var s := get_viewport_rect().size
	return Vector2(_mx(s.x - 130), s.y - 130)


## Well away from ATTACK: a thumb going for one must not land on the other.
func _interact_pos() -> Vector2:
	var s := get_viewport_rect().size
	return Vector2(_mx(s.x - 360), s.y - 230)


func _sprint_pos() -> Vector2:
	var s := get_viewport_rect().size
	return Vector2(_mx(s.x - 70), s.y - 300)


func _crouch_pos() -> Vector2:
	var s := get_viewport_rect().size
	return Vector2(_mx(s.x - 190), s.y - 300)


func set_use(label: String) -> void:
	var active := label != ""
	if label == "":
		label = "USE"
	if label != use_label or active != use_active:
		use_label = label
		use_active = active
		queue_redraw()


## True once per interact tap.
func take_interact() -> bool:
	var f := _interact_flag
	_interact_flag = false
	return f


## True once per crouch tap.
func take_crouch() -> bool:
	var f := _crouch_flag
	_crouch_flag = false
	return f


## True once per HORN tap (while driving).
func take_horn() -> bool:
	var f := _horn_flag
	_horn_flag = false
	return f


## True once per LIGHTS tap (while driving).
func take_lights() -> bool:
	var f := _lights_flag
	_lights_flag = false
	return f


## True once per quick tap on ATTACK (a single shot or swing forward).
func take_tap() -> bool:
	var f := _tap_flag
	_tap_flag = false
	return f


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _reset() -> void:
	_stick_id = -1
	_aim_id = -1
	_sprint_id = -1
	move_vector = Vector2.ZERO
	aim_vector = Vector2.ZERO
	sprint_held = false
	queue_redraw()


func _process(delta: float) -> void:
	if _aim_id != -1:
		_aim_held += delta


func _input(e: InputEvent) -> void:
	if not enabled:
		if _stick_id != -1 or _aim_id != -1 or _sprint_id != -1:
			_reset()
		return
	var half := get_viewport_rect().size.x * 0.5
	if e is InputEventScreenTouch:
		var on_stick_side: bool = (e.position.x < half) != Settings.left_handed
		if e.pressed:
			for r in blocked:
				if r.has_point(e.position):
					return
			if on_stick_side and _stick_id == -1:
				_stick_id = e.index
				_origin = e.position
				_pos = e.position
			elif not on_stick_side and e.position.distance_to(_interact_pos()) < INTERACT_R:
				_interact_flag = true
			elif not on_stick_side and e.position.distance_to(_crouch_pos()) < BTN_R:
				if vehicle_mode:
					_lights_flag = true
				else:
					_crouch_flag = true
			elif not on_stick_side and e.position.distance_to(_sprint_pos()) < BTN_R:
				if vehicle_mode:
					_horn_flag = true
				elif _sprint_id == -1:
					_sprint_id = e.index
					sprint_held = true
			elif not on_stick_side and _aim_id == -1 and not vehicle_mode \
					and e.position.distance_to(_attack_pos()) < ATTACK_R + ATTACK_SLACK:
				_aim_id = e.index
				_aim_origin = e.position
				_aim_pos = e.position
				_aim_held = 0.0
				_aim_moved = false
		else:
			if e.index == _stick_id:
				_stick_id = -1
				move_vector = Vector2.ZERO
			elif e.index == _aim_id:
				if _aim_held < TAP_SECONDS and not _aim_moved:
					_tap_flag = true
				_aim_id = -1
				aim_vector = Vector2.ZERO
			elif e.index == _sprint_id:
				_sprint_id = -1
				sprint_held = false
		queue_redraw()
	elif e is InputEventScreenDrag:
		if e.index == _stick_id:
			_pos = e.position
			move_vector = ((_pos - _origin) / _radius()).limit_length(1.0)
		elif e.index == _aim_id:
			_aim_pos = e.position
			if _aim_pos.distance_to(_aim_origin) > TAP_PIXELS:
				_aim_moved = true
			# A finger that only wobbles on the button is not aiming.
			aim_vector = ((_aim_pos - _aim_origin) / _radius()).limit_length(1.0) if _aim_moved else Vector2.ZERO
		queue_redraw()


func _button(center: Vector2, radius: float, text: String, on: bool, color: Color) -> void:
	draw_circle(center, radius, Color(color, 0.55 if on else 0.28))
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	draw_string(font, center + Vector2(-w * 0.5, 7), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18)


func _draw() -> void:
	_button(_interact_pos(), INTERACT_R, use_label, use_active, Color(0.3, 0.8, 1))
	if vehicle_mode:
		_button(_sprint_pos(), BTN_R, "HORN", true, Color(1, 0.8, 0.2))
		_button(_crouch_pos(), BTN_R, "LIGHTS", lights_on, Color(0.9, 0.9, 0.5))
	else:
		_button(_sprint_pos(), BTN_R, "RUN", sprint_held, Color(1, 0.8, 0.2))
		_button(_crouch_pos(), BTN_R, "SNEAK", crouch_on, Color(0.5, 0.9, 0.5))
	if _stick_id != -1:
		draw_circle(_origin, _radius(), Color(1, 1, 1, 0.15))
		draw_circle(_origin + (_pos - _origin).limit_length(_radius()), 36.0 * Settings.joystick_size, Color(1, 1, 1, 0.45))
	if not vehicle_mode:
		if _aim_id != -1 and _aim_moved:
			draw_circle(_aim_origin, _radius(), Color(1, 0.3, 0.3, 0.12))
			draw_arc(_aim_origin, _radius() * FIRE_AT, 0.0, TAU, 40, Color(1, 0.3, 0.3, 0.5), 3.0)
		_button(_attack_pos(), ATTACK_R, "ATTACK", _aim_id != -1, Color(1, 0.25, 0.2))
		draw_arc(_attack_pos(), ATTACK_R, 0.0, TAU, 48, Color(1, 0.45, 0.4, 0.9), 3.0)
		if _aim_id != -1 and _aim_moved:
			var knob := _aim_origin + (_aim_pos - _aim_origin).limit_length(_radius())
			draw_circle(knob, 36.0 * Settings.joystick_size, Color(1, 0.4, 0.4, 0.7 if fire_held else 0.45))
