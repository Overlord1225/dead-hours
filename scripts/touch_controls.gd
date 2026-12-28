extends Control
## On-screen controls: floating joystick on the left half, attack on the right half.

const BASE_RADIUS := 90.0

var move_vector := Vector2.ZERO
var attack_held := false

## Set false while a full-screen UI is open. blocked: screen Rect2s (HUD buttons) that ignore touches here.
var enabled := true
var blocked: Array = []

var _stick_id := -1
var _origin := Vector2.ZERO
var _pos := Vector2.ZERO
var _attack_id := -1
var _interact_flag := false

const INTERACT_R := 55.0


func _radius() -> float:
	return BASE_RADIUS * Settings.joystick_size


## Mirrors an x position for the left-handed layout.
func _mx(x: float) -> float:
	return get_viewport_rect().size.x - x if Settings.left_handed else x


func _interact_pos() -> Vector2:
	var s := get_viewport_rect().size
	return Vector2(_mx(s.x - 300), s.y - 110)


## True once per interact tap.
func take_interact() -> bool:
	var f := _interact_flag
	_interact_flag = false
	return f


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _input(e: InputEvent) -> void:
	if not enabled:
		if _stick_id != -1 or _attack_id != -1:
			_stick_id = -1
			_attack_id = -1
			move_vector = Vector2.ZERO
			attack_held = false
			queue_redraw()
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
			elif not on_stick_side and _attack_id == -1:
				_attack_id = e.index
				attack_held = true
		else:
			if e.index == _stick_id:
				_stick_id = -1
				move_vector = Vector2.ZERO
			elif e.index == _attack_id:
				_attack_id = -1
				attack_held = false
		queue_redraw()
	elif e is InputEventScreenDrag and e.index == _stick_id:
		_pos = e.position
		move_vector = ((_pos - _origin) / _radius()).limit_length(1.0)
		queue_redraw()


func _draw() -> void:
	var s := get_viewport_rect().size
	var btn := Vector2(_mx(s.x - 130), s.y - 130)
	draw_circle(btn, 70, Color(1, 0.3, 0.3, 0.55 if attack_held else 0.3))
	draw_circle(_interact_pos(), INTERACT_R, Color(0.3, 0.8, 1, 0.3))
	draw_string(ThemeDB.fallback_font, _interact_pos() + Vector2(-14, 10), "USE", HORIZONTAL_ALIGNMENT_LEFT, -1, 24)
	if _stick_id != -1:
		draw_circle(_origin, _radius(), Color(1, 1, 1, 0.15))
		draw_circle(_origin + (_pos - _origin).limit_length(_radius()), 36.0 * Settings.joystick_size, Color(1, 1, 1, 0.45))
