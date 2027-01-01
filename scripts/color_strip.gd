extends Control
## The colour strip: a row of coloured boxes with an outlined frame in the middle, always in sight. The player
## slides the row, and the box that lands in the frame is the colour. A tap on another box slides it in.
## A finger works it as the mouse does (the engine makes mouse events of touches).

signal picked(color: String)

const UI := preload("res://scripts/ui.gd")
const BOX := 52.0  # pixels: side of a colour box
const STEP := 60.0  # from one box to the next
const HEIGHT := 68.0  # as a row of the editor
const SLID := 10.0  # pixels a finger moves before a tap counts as a slide

var colors: Array = []  # left to right, as "#rrggbb"
var index := 0  # the box in the frame
var scroll := 0.0  # where the row is, in boxes: `index` once it has settled
var disabled := false:  # nothing to colour: dimmed, and a finger does nothing
	set(v):
		disabled = v
		_held = false
		queue_redraw()
var _held := false
var _slid := false
var _from_x := 0.0
var _from_scroll := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(STEP * 3.0, HEIGHT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP


## `now` is the colour worn: the nearest box is framed, and nothing is picked until the row is slid.
## A finger on the row keeps its place.
func show_color(choices: Array, now: String) -> void:
	colors = choices
	if not _held:
		index = nearest(choices, Color(now))
		scroll = index
	queue_redraw()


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


## The middle of the outlined frame, in the strip's own pixels.
func frame_middle() -> Vector2:
	return size * 0.5


## Brings box `i` to the frame, and picks it if it is not there already.
func _choose(i: int) -> void:
	i = clampi(i, 0, colors.size() - 1)
	if i != index:
		index = i
		picked.emit(colors[i])
	queue_redraw()


func _gui_input(e: InputEvent) -> void:
	if disabled:
		return
	var button := e as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed:
			_held = true
			_slid = false
			_from_x = button.position.x
			_from_scroll = scroll
		elif _held:
			_held = false
			if not _slid:
				var at := roundi((button.position.x - frame_middle().x) / STEP)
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
	var mid := frame_middle()
	var shade := 0.3 if disabled else 1.0
	draw_rect(Rect2(Vector2.ZERO, size), UI.INK)
	var inside := Rect2(Vector2.ZERO, size).grow(-4.0)
	for i in colors.size():
		var box := Rect2(mid + Vector2((i - scroll) * STEP - BOX * 0.5, -BOX * 0.5), Vector2(BOX, BOX))
		var shown := box.intersection(inside)  # the ones at the sides are cut, so the row reads as going on
		if shown.size.x > 0.0:
			draw_rect(shown, Color(colors[i], shade))
			draw_rect(shown, Color(UI.BONE, 0.45 * shade), false, 2.0)
	var frame := Rect2(mid - Vector2(BOX, BOX) * 0.5, Vector2(BOX, BOX)).grow(5.0)
	draw_rect(frame.grow(3.0), UI.INK, false, 2.0)
	draw_rect(frame, Color(UI.YELLOW, shade), false, 5.0)
