extends ScrollContainer
## A list that scrolls when a finger drags anywhere in it, items and buttons included. A button under the finger
## is only pressed if the finger did not move. Up and down, or sideways(); mouse_drag lets the mouse drag it too.

const DEADZONE := 20.0  # pixels a finger may wander and still be a tap
const MOUSE := -2  # the mouse, among the fingers

var mouse_drag := false  # off by default: in the bag the mouse carries items
var _side := false
var _finger := -1
var _from := Vector2.ZERO
var _start := 0
var _dragging := false


func _init() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll_deadzone = 1000000  # the engine's own touch drag would only work on the gaps between buttons


func sideways() -> void:
	_side = true
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED


## The finger is now carrying something else: stop following it.
func release() -> void:
	_finger = -1
	_dragging = false


func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			_press(e.index, e.position)
		elif e.index == _finger:
			_finger = -1
	elif e is InputEventScreenDrag and e.index == _finger:
		_move(e.position)
	elif e is InputEventMouseButton and e.device != InputEvent.DEVICE_ID_EMULATION:  # a finger's copy is not a mouse
		if mouse_drag and e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_press(MOUSE, e.position)
			elif _finger == MOUSE:
				_finger = -1
		elif _side and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] \
				and is_visible_in_tree() and get_global_rect().has_point(e.position):
			scroll_horizontal += 120 if e.button_index == MOUSE_BUTTON_WHEEL_DOWN else -120
			get_viewport().set_input_as_handled()
	elif e is InputEventMouseMotion and _finger == MOUSE:
		_move(e.position)


func _press(index: int, at: Vector2) -> void:
	# The scroll bar keeps its own dragging.
	var bar := get_v_scroll_bar()
	if _finger == -1 and is_visible_in_tree() and get_global_rect().has_point(at) \
			and not (bar.visible and bar.get_global_rect().has_point(at)):
		_finger = index
		_from = at
		_start = scroll_horizontal if _side else scroll_vertical
		_dragging = false


func _move(at: Vector2) -> void:
	var moved: float = at.x - _from.x if _side else at.y - _from.y
	if not _dragging and absf(moved) > DEADZONE:
		_dragging = true
		propagate_notification(Control.NOTIFICATION_SCROLL_BEGIN)  # lets go of the button under the finger
	if _dragging:
		if _side:
			scroll_horizontal = _start - int(moved)
		else:
			scroll_vertical = _start - int(moved)
