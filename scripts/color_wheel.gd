extends Control
## The colour wheel: one ring of colour segments, with no panel behind it, worked as the WEAPON wheel is (touch_controls.gd): hold a colour button, slide to a slice
## and let go; or tap the button and then tap a colour. A press off the wheel closes it. A finger works it as
## the mouse does (the engine makes mouse events of touches). Only the direction from the middle counts, as on
## the WEAPON wheel, so a thumb has much more to hit than the segment itself.

signal picked(color: String)

const UI := preload("res://scripts/ui.gd")
const SLID := 30.0  # pixels from where it was pressed before letting go counts as a pick
const BAND := 0.66  # share of the radius: where the band of colours starts
const HUB := 0.45  # share of the radius: nearer the middle than this is no colour
const MAX_RADIUS := 115.0  # pixels: the owner found a ring as big as the panel too large

var button_at := Vector2.ZERO  # the middle of the colour button, in the wheel's pixels: the ring grows out of it
var grown := 1.0  # 0..1 while it grows out of the button; only the picture, a finger counts at full size
var colors: Array = []  # around the ring from the top, as "#rrggbb"
var current := ""  # the colour worn now, outlined; it may be one the wheel does not have
var title := ""
var _over := ""  # the colour under the finger
var _from := Vector2.ZERO  # where the opening press was
var _opening := false  # that press has not been let go yet
var _pressed := false  # a later press on the wheel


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
	grown = 34.0 / MAX_RADIUS  # the button's own size
	create_tween().tween_method(func(v: float):
		grown = v
		queue_redraw(), grown, 1.0, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	queue_redraw()


func close() -> void:
	visible = false


func _middle() -> Vector2:
	var r := MAX_RADIUS + 12.0
	return Vector2(clampf(button_at.x, r, size.x - r), clampf(button_at.y, r, size.y - r))


func _radius() -> float:
	return minf(minf(size.x * 0.5, size.y * 0.5) - 18.0, MAX_RADIUS)  # room for the segment under the finger


## Where the middle of segment `i` is, in the wheel's own pixels.
func slice_at(i: int) -> Vector2:
	return _middle() + Vector2.UP.rotated(TAU * i / colors.size()) * _radius() * (1.0 + BAND) * 0.5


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


## The piece of the band that is segment `i`, `grow` pixels proud of the ring inside and out.
func _segment(i: int, grow := 0.0) -> PackedVector2Array:
	var mid := -PI * 0.5 + TAU * i / colors.size()
	var half := PI / colors.size() * (1.0 + grow / 24.0)
	var points := PackedVector2Array()
	for edge in [[_radius() + grow, 1.0], [_radius() * BAND - grow, -1.0]]:
		for k in 5:
			points.append(_middle() + Vector2.from_angle(mid + half * float(edge[1]) * (k / 2.0 - 1.0)) * float(edge[0]))
	return points


func _outline(points: PackedVector2Array, color: Color, width: float) -> void:
	var loop := points.duplicate()
	loop.append(loop[0])
	draw_polyline(loop, color, width, true)


func _draw() -> void:
	var mid := _middle()
	var r := _radius()
	var hole := r * BAND
	draw_set_transform(mid * (1.0 - grown), 0.0, Vector2(grown, grown))  # about the middle
	for i in colors.size():
		draw_colored_polygon(_segment(i), Color(colors[i]))
		var edge := Vector2.from_angle(-PI * 0.5 + TAU * (i + 0.5) / colors.size())
		draw_line(mid + edge * hole, mid + edge * r, UI.INK, 2.0, true)
	draw_arc(mid, r, 0.0, TAU, 128, UI.INK, 3.0, true)
	draw_arc(mid, hole, 0.0, TAU, 128, UI.INK, 3.0, true)
	draw_arc(mid, r + 5.0, 0.0, TAU, 128, UI.YELLOW, 4.0, true)
	var worn := colors.find(current)
	if worn >= 0:
		_outline(_segment(worn), UI.BONE, 5.0)
	# the one under the finger stands out, as the weapon wheel's yellow sign does
	var over := colors.find(_over)
	if over >= 0:
		var big := _segment(over, 14.0)
		draw_colored_polygon(big, Color(_over))
		_outline(big, UI.INK, 9.0)
		_outline(big, UI.YELLOW, 5.0)
