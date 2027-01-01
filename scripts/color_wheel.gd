extends Control
## The colour wheel: a ring of square swatches, worked as the WEAPON wheel is (touch_controls.gd): hold a colour button, slide to a slice
## and let go; or tap the button and then tap a colour. A press off the wheel closes it. A finger works it as
## the mouse does (the engine makes mouse events of touches). Only the direction from the middle counts, as on
## the WEAPON wheel, so a thumb has much more to hit than the swatch itself.

signal picked(color: String)

const UI := preload("res://scripts/ui.gd")
const SLID := 30.0  # pixels from where it was pressed before letting go counts as a pick
const SWATCH := 56.0  # the side of a square, where there is room
const HUB := 0.45  # share of the radius: nearer the middle than this is no colour

var colors: Array = []  # around the ring from the top, as "#rrggbb"
var current := ""  # the colour worn now, outlined; it may be one the wheel does not have
var title := ""
var _over := ""  # the colour under the finger
var _from := Vector2.ZERO  # where the opening press was
var _opening := false  # that press has not been let go yet
var _pressed := false  # a later press on the wheel
var _plate: StyleBox = UI.plate("white", UI.INK, 0, true, "octagon")


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP


## `at` is where the finger is, on the screen.
func open(new_title: String, choices: Array, now: String, at: Vector2) -> void:
	title = new_title
	colors = choices
	current = now.to_lower()
	_over = ""
	_from = at
	_opening = true
	_pressed = false
	visible = true
	queue_redraw()


func close() -> void:
	visible = false


func _middle() -> Vector2:
	return Vector2(size.x * 0.5, size.y * 0.5 + 22.0)  # under the title


func _radius() -> float:
	return minf(size.x * 0.5 - 8.0, size.y * 0.5 - 30.0)


## The distance from the middle to the swatches.
func _ring() -> float:
	return _radius() - SWATCH * 0.75


## Where the middle of swatch `i` is, in the wheel's own pixels.
func slice_at(i: int) -> Vector2:
	return _middle() + Vector2.UP.rotated(TAU * i / colors.size()) * _ring()


## The colour a finger at `at` stands for, "" off the ring.
func color_at(at: Vector2) -> String:
	var off := at - _middle()
	var share := off.length() / _radius()
	if share < HUB or share > 1.12:  # a finger a little past the rim still counts
		return ""
	return colors[posmod(roundi((off.angle() + PI * 0.5) / TAU * colors.size()), colors.size())]


func _input(e: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var mouse := e as InputEventMouse
	if mouse == null:
		return
	var at: Vector2 = get_global_transform_with_canvas().affine_inverse() * mouse.position
	if mouse is InputEventMouseMotion:
		_over = color_at(at)
		queue_redraw()
		return
	var button := mouse as InputEventMouseButton
	if button.button_index != MOUSE_BUTTON_LEFT:
		return
	if _opening:
		# the press that opened it: its release goes on to the button, which holds the mouse
		if not button.pressed:
			_opening = false
			if mouse.position.distance_to(_from) > SLID:
				_release(at)
		return
	get_viewport().set_input_as_handled()  # nothing under the wheel answers while it is open
	if button.pressed:
		_pressed = true
		_over = color_at(at)
		queue_redraw()
	elif _pressed:
		_pressed = false
		_release(at)


## Picks the colour let go over; anywhere else, the wheel just closes.
func _release(at: Vector2) -> void:
	var c := color_at(at)
	close()
	if c != "":
		picked.emit(c)


## One square, turned to face the middle.
func _swatch(i: int, side: float, fill: Color, edge: Color, width: float) -> void:
	draw_set_transform(slice_at(i), TAU * i / colors.size())
	var r := Rect2(-Vector2.ONE * side * 0.5, Vector2.ONE * side)
	draw_rect(r.grow(width), UI.INK)
	draw_rect(r.grow(width - 2.0), edge)
	draw_rect(r, fill)
	draw_set_transform(Vector2.ZERO, 0.0)


func _draw() -> void:
	var mid := _middle()
	var r := _radius()
	draw_circle(mid, r + 8.0, Color(UI.INK, 0.94))
	draw_arc(mid, r + 5.0, 0.0, TAU, 96, UI.YELLOW, 6.0, true)
	var side := minf(SWATCH, TAU * _ring() / colors.size() - 8.0)
	for i in colors.size():
		var worn: bool = colors[i] == current
		_swatch(i, side, Color(colors[i]), UI.BONE if worn else UI.INK, 6.0 if worn else 3.0)
	# the one under the finger stands out, as the weapon wheel's yellow sign does
	var over := colors.find(_over)
	if over >= 0:
		_swatch(over, side * 1.5, Color(_over), UI.YELLOW, 8.0)
	var hub := r * HUB - 12.0
	draw_style_box(_plate, Rect2(mid - Vector2.ONE * hub, Vector2.ONE * hub * 2.0))
	var shown := _over if _over != "" else current
	if shown != "":
		draw_rect(Rect2(mid - Vector2.ONE * hub * 0.45, Vector2.ONE * hub * 0.9).grow(5.0), UI.INK)
		draw_rect(Rect2(mid - Vector2.ONE * hub * 0.45, Vector2.ONE * hub * 0.9), Color(shown))
	var f := UI.font(true)
	var w := f.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
	draw_style_box(UI.box(UI.INK, 8, 0, 3, UI.YELLOW), Rect2(mid.x - w * 0.5 - 18.0, mid.y - r - 50.0, w + 36.0, 44.0))
	draw_string(f, Vector2(mid.x - w * 0.5, mid.y - r - 18.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, UI.TEXT)
