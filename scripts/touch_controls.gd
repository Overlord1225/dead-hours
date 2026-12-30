extends Control
## On-screen controls: floating move stick on the left half; ATTACK, SPRINT (hold), CROUCH (toggle) and
## USE buttons on the right half. ATTACK is an aim stick: hold it and drag to aim, and the player attacks by
## itself. A tap, or a finger held still, does nothing. RELOAD shows while a gun is in hand.

const BASE_RADIUS := 90.0
const DRAG_PIXELS := 24.0  # a thumb this near to where it went down is not aiming
const AIM_TRAVEL := 130.0  # pixels of drag for full reach: ATTACK is this far from the screen edges
const INTERACT_R := 55.0
const ATTACK_R := 75.0
const ATTACK_SLACK := 15.0  # a thumb this far outside the ATTACK circle still counts
const BTN_R := 48.0
const PINCH_TOGETHER := 250  # ms: a finger on the stick side and a second one this soon after are a pinch

var move_vector := Vector2.ZERO
var aim_vector := Vector2.ZERO  # screen axes, length 0..1, zero while not aiming
var sprint_held := false
var vehicle_mode := false  # driving: the RUN and SNEAK buttons become HORN and LIGHTS
var lights_on := false
var crouch_on := false  # shown highlighted; the player owns the real state
var gun_mode := false:  # a gun is in hand: the RELOAD button shows
	set(v):
		if v != gun_mode:
			gun_mode = v
			queue_redraw()
var reload_part := 0.0:  # how far a reload is, drawn around RELOAD
	set(v):
		if v != reload_part:
			reload_part = v
			queue_redraw()

## Set false while a full-screen UI is open. blocked: screen Rect2s (HUD buttons) that ignore touches here.
var enabled := true:
	set(v):
		enabled = v
		if not v:
			_reset()  # a finger held through a menu must not go on aiming afterwards
var blocked: Array = []

var _stick_id := -1
var _origin := Vector2.ZERO
var _pos := Vector2.ZERO
var _aim_id := -1
var _aim_origin := Vector2.ZERO
var _aim_pos := Vector2.ZERO
var _sprint_id := -1
var _free := {}  # finger id -> position, for fingers on no control: two of them pinch
var _stick_at := 0  # ms, when the stick finger went down
var _zoom := 1.0
var _interact_flag := false
var use_label := "USE"  # shown on the USE button: the action for what is in reach
var use_active := false  # something is in reach
var _crouch_flag := false
var _horn_flag := false
var _lights_flag := false
var _reload_flag := false


## True while a finger is on ATTACK and dragged.
var aiming: bool:
	get:
		return _aim_id != -1 and aim_vector != Vector2.ZERO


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


## Between ATTACK and USE, below both.
func _reload_pos() -> Vector2:
	var s := get_viewport_rect().size
	return Vector2(_mx(s.x - 310), s.y - 90)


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


## True once per RELOAD tap.
func take_reload() -> bool:
	var f := _reload_flag
	_reload_flag = false
	return f


## How much further out to look, from the pinching since the last call (below 1: closer).
func take_zoom() -> float:
	var f := _zoom
	_zoom = 1.0
	return f


## A finger on no control. Returns true if it is part of a pinch, which then keeps it from the move stick.
func _pinch_down(id: int, at: Vector2, on_stick_side: bool) -> bool:
	if _free.size() >= 2:
		return false
	# A stick finger that has not moved yet and only just landed was the first finger of a pinch.
	if _free.is_empty() and _stick_id != -1 and Time.get_ticks_msec() - _stick_at < PINCH_TOGETHER \
			and _pos.distance_to(_origin) < DRAG_PIXELS:
		_free[_stick_id] = _pos
		_stick_id = -1
		move_vector = Vector2.ZERO
	if on_stick_side and _stick_id == -1 and _free.is_empty():
		return false
	_free[id] = at
	return true


func _pinch_drag(id: int, at: Vector2) -> void:
	var before := _pinch_span()
	_free[id] = at
	var after := _pinch_span()
	if before > DRAG_PIXELS and after > DRAG_PIXELS:
		_zoom *= before / after


func _pinch_span() -> float:
	var p: Array = _free.values()
	return p[0].distance_to(p[1]) if p.size() == 2 else 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _reset() -> void:
	_stick_id = -1
	_aim_id = -1
	_sprint_id = -1
	_free.clear()
	move_vector = Vector2.ZERO
	aim_vector = Vector2.ZERO
	sprint_held = false
	queue_redraw()


func _input(e: InputEvent) -> void:
	if not enabled:
		if _stick_id != -1 or _aim_id != -1 or _sprint_id != -1 or not _free.is_empty():
			_reset()
		return
	var half := get_viewport_rect().size.x * 0.5
	if e is InputEventScreenTouch:
		var on_stick_side: bool = (e.position.x < half) != Settings.left_handed
		if e.pressed:
			for r in blocked:
				if r.has_point(e.position):
					return
			if on_stick_side and _stick_id == -1 and not _pinch_down(e.index, e.position, true):
				_stick_id = e.index
				_stick_at = Time.get_ticks_msec()
				_origin = e.position
				_pos = e.position
			elif not on_stick_side and e.position.distance_to(_interact_pos()) < INTERACT_R:
				_interact_flag = true
			elif not on_stick_side and gun_mode and not vehicle_mode and e.position.distance_to(_reload_pos()) < BTN_R:
				_reload_flag = true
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
			elif not _free.has(e.index) and _stick_id != e.index:
				_pinch_down(e.index, e.position, on_stick_side)
		else:
			_free.erase(e.index)
			if e.index == _stick_id:
				_stick_id = -1
				move_vector = Vector2.ZERO
			elif e.index == _aim_id:
				_aim_id = -1
				aim_vector = Vector2.ZERO
			elif e.index == _sprint_id:
				_sprint_id = -1
				sprint_held = false
		queue_redraw()
	elif e is InputEventScreenDrag:
		if _free.has(e.index):
			_pinch_drag(e.index, e.position)
		elif e.index == _stick_id:
			_pos = e.position
			move_vector = ((_pos - _origin) / _radius()).limit_length(1.0)
		elif e.index == _aim_id:
			_aim_pos = e.position
			var off := _aim_pos - _aim_origin
			var pixels := off.length()
			# A finger that only wobbles on the button is not aiming.
			aim_vector = Vector2.ZERO if pixels <= DRAG_PIXELS \
				else off / pixels * clampf((pixels - DRAG_PIXELS) / (AIM_TRAVEL - DRAG_PIXELS), 0.05, 1.0)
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
	if gun_mode and not vehicle_mode:
		_button(_reload_pos(), BTN_R, "RELOAD", reload_part > 0.0, Color(0.85, 0.85, 0.9))
		if reload_part > 0.0:
			draw_arc(_reload_pos(), BTN_R + 4.0, -PI * 0.5, -PI * 0.5 + TAU * reload_part, 48, Color(1, 1, 1, 0.9), 5.0)
	if not vehicle_mode:
		if aiming:
			draw_circle(_aim_origin, AIM_TRAVEL, Color(1, 0.3, 0.3, 0.12))
		_button(_attack_pos(), ATTACK_R, "ATTACK", _aim_id != -1, Color(1, 0.25, 0.2))
		draw_arc(_attack_pos(), ATTACK_R, 0.0, TAU, 48, Color(1, 0.45, 0.4, 0.9), 3.0)
		if aiming:
			var knob := _aim_origin + (_aim_pos - _aim_origin).limit_length(AIM_TRAVEL)
			draw_circle(knob, 36.0 * Settings.joystick_size, Color(1, 0.4, 0.4, 0.6))
