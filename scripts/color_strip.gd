extends Control
## The colour strip: a row of coloured boxes with an outlined frame in the middle, always in sight. The player
## slides the row, and the box that lands in the frame is the colour. A tap on another box slides it in.
## Only whole boxes show: an odd number of them, set out evenly across the width, the row going round from the
## last colour to the first, and moving a box at a time.
## A finger works it as the mouse does (the engine makes mouse events of touches).

signal picked(color: String)

const UI := preload("res://scripts/ui.gd")
const MIN_BOX := 40.0  # pixels: the least and most a side of a colour box is, to fill the row
const MAX_BOX := 56.0
const GAP := 8.0  # between boxes, and at the sides
const HEIGHT := 68.0  # as a row of the editor
const SLID := 10.0  # pixels a finger moves before a tap counts as a slide

var colors: Array = []  # left to right, as "#rrggbb"
var index := 0  # the box in the frame
var scroll := 0.0  # where the finger has the row, in boxes, not held to the list: `index` once let go
var disabled := false:  # nothing to colour: dimmed, and a finger does nothing
	set(v):
		if v == disabled:  # set again after every edit: a finger on the row must keep its hold
			return
		disabled = v
		_held = false
		queue_redraw()
var _held := false
var _slid := false
var _from_x := 0.0
var _from_scroll := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(MIN_BOX * 5.0 + GAP * 6.0, HEIGHT)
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


## How many boxes show.
func shown() -> int:
	var n := mini(int((size.x - GAP) / (MIN_BOX + GAP)), colors.size())
	return maxi(1, n if n % 2 == 1 else n - 1)


## The side of a box.
func side() -> float:
	return minf(MAX_BOX, (size.x - GAP * (shown() + 1)) / shown())


## From one box to the next: a little over GAP apart only once the boxes are at their largest.
func step() -> float:
	return side() + (size.x - shown() * side()) / (shown() + 1)


## Where the boxes are drawn, left to right.
func boxes() -> Array:
	var out := []
	for i in shown():
		var at := frame_middle() + Vector2((i - shown() / 2) * step(), 0)
		out.append(Rect2(at - Vector2.ONE * side() * 0.5, Vector2.ONE * side()))
	return out


## Brings box `i` to the frame, and picks it if it is not there already.
func _choose(i: int) -> void:
	i = posmod(i, colors.size())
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
				var at := roundi((button.position.x - frame_middle().x) / step())
				_choose(index + at)
			scroll = index
			queue_redraw()
	elif e is InputEventMouseMotion and _held:
		var dx: float = e.position.x - _from_x
		_slid = _slid or absf(dx) > SLID
		if _slid:
			scroll = _from_scroll - dx / step()
			_choose(roundi(scroll))


func _draw() -> void:
	var shade := 0.3 if disabled else 1.0
	draw_rect(Rect2(Vector2.ZERO, size), UI.INK)
	if colors.is_empty():
		return
	var all := boxes()
	for i in all.size():
		draw_rect(all[i], Color(colors[posmod(index + i - all.size() / 2, colors.size())], shade))
		draw_rect(all[i], Color(UI.BONE, 0.45 * shade), false, 2.0)
	var frame: Rect2 = all[all.size() / 2].grow(5.0)
	draw_rect(frame.grow(3.0), UI.INK, false, 2.0)
	draw_rect(frame, Color(UI.YELLOW, shade), false, 5.0)
