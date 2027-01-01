extends Control
## The colour strip: a row of coloured boxes with an outlined frame in the middle. The player slides the row,
## and the box that lands in the frame is the colour. A tap on another box slides it in; a tap on the framed box,
## or off the strip, closes it. A finger works it as the mouse does (the engine makes mouse events of touches).

signal picked(color: String)

const UI := preload("res://scripts/ui.gd")
const BOX := 76.0  # pixels: side of a colour box
const STEP := 86.0  # from one box to the next
const HEIGHT := 190.0  # of the plate
const EDGE := 14.0  # between the plate's sides and the boxes
const SLID := 10.0  # pixels a finger moves before a tap counts as a slide

var colors: Array = []  # left to right, as "#rrggbb"
var index := 0  # the box in the frame
var scroll := 0.0  # where the row is, in boxes: `index` once it has settled
var title := ""
var _row_y := 0.0  # the middle of the colour button, in the strip's pixels: the plate opens there
var _held := false
var _slid := false
var _from_x := 0.0
var _from_scroll := 0.0


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP  # nothing under the strip answers while it is open


## `now` is the colour worn: the nearest box is framed, and nothing is picked until the row is slid.
func open(new_title: String, choices: Array, now: String, row_y: float) -> void:
	title = new_title
	colors = choices
	index = nearest(choices, Color(now))
	scroll = index
	_row_y = row_y
	_held = false
	visible = true
	queue_redraw()


func close() -> void:
	visible = false


static func nearest(choices: Array, to: Color) -> int:
	var best := 0
	var least := INF
	for i in choices.size():
		var c := Color(choices[i])
		var off := Vector3(c.r - to.r, c.g - to.g, c.b - to.b).length_squared()
		if off < least:
			least = off
			best = i
	return best


func plate() -> Rect2:
	var top := clampf(_row_y - HEIGHT * 0.5, 0.0, maxf(0.0, size.y - HEIGHT))
	return Rect2(0.0, top, size.x, HEIGHT)


## The middle of the outlined frame, in the strip's own pixels.
func frame_middle() -> Vector2:
	return Vector2(size.x * 0.5, plate().position.y + HEIGHT * 0.56)


## Brings box `i` to the frame, and picks it if it is not there already.
func _choose(i: int) -> void:
	i = clampi(i, 0, colors.size() - 1)
	if i != index:
		index = i
		picked.emit(colors[i])
	queue_redraw()


func _gui_input(e: InputEvent) -> void:
	var button := e as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed:
			if not plate().has_point(button.position):
				close()
				return
			_held = true
			_slid = false
			_from_x = button.position.x
			_from_scroll = scroll
		elif _held:
			_held = false
			if not _slid:
				var at := roundi((button.position.x - frame_middle().x) / STEP)
				if at == 0:
					close()
					return
				_choose(index + at)
			scroll = index
			queue_redraw()
	elif e is InputEventMouseMotion and _held:
		var dx: float = e.position.x - _from_x
		_slid = _slid or absf(dx) > SLID
		if _slid:
			scroll = clampf(_from_scroll - dx / STEP, 0.0, colors.size() - 1.0)
			_choose(roundi(scroll))


func _draw() -> void:
	var back := plate()
	var mid := frame_middle()
	draw_rect(back, UI.INK)
	draw_rect(back.grow(-2.0), UI.BONE, false, 4.0)
	var font := UI.font(true)
	draw_string(font, back.position + Vector2(0, 38), title, HORIZONTAL_ALIGNMENT_CENTER, back.size.x, 30, UI.BONE)
	var inside := Rect2(EDGE, back.position.y, size.x - EDGE * 2.0, HEIGHT)
	for i in colors.size():
		var box := Rect2(mid + Vector2((i - scroll) * STEP - BOX * 0.5, -BOX * 0.5), Vector2(BOX, BOX))
		var shown := box.intersection(inside)  # the ones at the sides are cut, so the row reads as going on
		if shown.size.x > 0.0:
			draw_rect(shown, Color(colors[i]))
			draw_rect(shown, Color(UI.BONE, 0.45), false, 2.0)
	var frame := Rect2(mid - Vector2(BOX, BOX) * 0.5, Vector2(BOX, BOX)).grow(9.0)
	draw_rect(frame.grow(4.0), UI.INK, false, 3.0)
	draw_rect(frame, UI.YELLOW, false, 6.0)
