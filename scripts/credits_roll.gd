extends Control
## Film credits: `roll` climbs from the bottom edge and starts over once it has left the top. A finger drags it.
## With less motion on it stands still at the top and is only dragged.

const SPEED := 60.0  # px per second

var roll: VBoxContainer
var _y := 0.0
var _held := false


func _init(content: VBoxContainer) -> void:
	roll = content
	clip_contents = true
	add_child(roll)
	visibility_changed.connect(restart)


func restart() -> void:
	_held = false
	_y = 0.0 if Settings.less_motion else size.y
	_place()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if not _held and not Settings.less_motion:
		_y -= SPEED * minf(delta, 0.05)
		if _y < -roll.size.y:
			_y = size.y
	_place()


func _place() -> void:
	roll.size = Vector2(size.x, roll.get_combined_minimum_size().y)
	roll.position = Vector2(0, roundf(_y))


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_held = e.pressed
	elif e is InputEventMouseMotion and _held:
		# never further than one end of the roll past the other end of the window
		_y = clampf(_y + e.relative.y, minf(0.0, -roll.size.y), size.y)
		if Settings.less_motion:
			_y = clampf(_y, minf(0.0, size.y - roll.size.y), 0.0)
