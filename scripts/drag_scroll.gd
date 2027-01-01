extends ScrollContainer
## A list that scrolls when a finger drags anywhere in it, items and buttons included. A button under the finger
## is only pressed if the finger did not move.

const DEADZONE := 20.0  # pixels a finger may wander and still be a tap

var _finger := -1
var _from := Vector2.ZERO
var _start := 0
var _dragging := false


func _init() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll_deadzone = 1000000  # the engine's own touch drag would only work on the gaps between buttons


## The finger is now carrying something else: stop following it.
func release() -> void:
	_finger = -1
	_dragging = false


func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			# The scroll bar keeps its own dragging.
			var bar := get_v_scroll_bar()
			if _finger == -1 and is_visible_in_tree() and get_global_rect().has_point(e.position) \
					and not (bar.visible and bar.get_global_rect().has_point(e.position)):
				_finger = e.index
				_from = e.position
				_start = scroll_vertical
				_dragging = false
		elif e.index == _finger:
			_finger = -1
	elif e is InputEventScreenDrag and e.index == _finger:
		var moved: float = e.position.y - _from.y
		if not _dragging and absf(moved) > DEADZONE:
			_dragging = true
			propagate_notification(Control.NOTIFICATION_SCROLL_BEGIN)  # lets go of the button under the finger
		if _dragging:
			scroll_vertical = _start - int(moved)
