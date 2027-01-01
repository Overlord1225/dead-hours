extends Node
## Dragging a thing from the bag to the container beside it, or back. A finger that moves sideways off a square picks
## it up; moving up or down still scrolls the list (drag_scroll.gd). A square takes part when it has the meta "drag":
## the Callable run when it is let go over the other list.

const DEADZONE := 20.0  # pixels a finger may wander and still be a tap
const GHOST := 104
const ABOVE := Vector2(0.5, 1.15)  # the ghost sits over the finger, not under it
const UI := preload("res://scripts/ui.gd")

var _lists: Array = []  # the two boxes of squares, each inside a DragScroll
var _holder: Control  # the ghost is drawn in it
var _finger := -1  # the touch followed, -2 the mouse, -1 none
var _from := Vector2.ZERO
var _cell: Button
var _side := 0
var _ghost: TextureRect


func setup(bag: Control, container: Control, holder: Control) -> void:
	_lists = [bag, container]
	_holder = holder


## True while something is held.
func carrying() -> bool:
	return _ghost != null


func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			_press(e.index, e.position)
		elif e.index == _finger:
			_release(e.position)
	elif e is InputEventScreenDrag and e.index == _finger:
		_move(e.position)
	elif e is InputEventMouseButton and e.device != InputEvent.DEVICE_ID_EMULATION and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_press(-2, e.position)
		elif _finger == -2:
			_release(e.position)
	elif e is InputEventMouseMotion and e.device != InputEvent.DEVICE_ID_EMULATION and _finger == -2:
		_move(e.position)


func _scroll_of(side: int) -> ScrollContainer:
	return _lists[side].get_parent() as ScrollContainer


func _press(finger: int, at: Vector2) -> void:
	if _finger != -1:
		return
	for side in 2:
		var scroll := _scroll_of(side)
		if not scroll.is_visible_in_tree() or not scroll.get_global_rect().has_point(at):
			continue
		for b: Button in _lists[side].find_children("*", "Button", true, false):
			if b.has_meta("drag") and not b.is_queued_for_deletion() and b.get_global_rect().has_point(at):
				_finger = finger
				_from = at
				_cell = b
				_side = side
				return


func _move(at: Vector2) -> void:
	if _ghost == null:
		var moved := at - _from
		if absf(moved.y) > DEADZONE and absf(moved.y) >= absf(moved.x):
			_drop_it()  # a scroll
			return
		if absf(moved.x) <= DEADZONE or not is_instance_valid(_cell):
			return
		_pick_up()
	_ghost.global_position = at - ABOVE * GHOST
	var other: Control = _lists[1 - _side]  # the list it would land in lights up
	other.modulate = Color(1.35, 1.35, 1.1) if _scroll_of(1 - _side).get_global_rect().has_point(at) else Color.WHITE


func _pick_up() -> void:
	_ghost = UI.icon_rect(UI.item_icon(str(_cell.get_meta("item")), GHOST), UI.item_tint(str(_cell.get_meta("item")), UI.YELLOW))
	_ghost.size = Vector2(GHOST, GHOST)
	_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_holder.add_child(_ghost)
	_cell.modulate.a = 0.3  # it has left its square
	for side in 2:
		var scroll := _scroll_of(side)
		scroll.release()
		scroll.propagate_notification(Control.NOTIFICATION_SCROLL_BEGIN)  # lets go of the button under the finger


func _release(at: Vector2) -> void:
	var other := _scroll_of(1 - _side) if _finger != -1 else null
	var act: Callable = Callable()
	if _ghost != null and is_instance_valid(_cell) and other.get_global_rect().has_point(at):
		act = _cell.get_meta("drag")
	_drop_it()
	if act.is_valid():
		act.call()


func _drop_it() -> void:
	if is_instance_valid(_cell):
		_cell.modulate.a = 1.0
	for list: Control in _lists:
		list.modulate = Color.WHITE
	_finger = -1
	_cell = null
	if _ghost != null:
		_ghost.queue_free()
		_ghost = null
