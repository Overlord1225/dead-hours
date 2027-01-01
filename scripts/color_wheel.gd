extends Control
## A colour wheel: hue around, strength out from the middle. Brightness is `value`, set by a slider beside it.
## A finger works it as the mouse does (the engine makes mouse events of touches).

signal picked

const UI := preload("res://scripts/ui.gd")
const SIZE_PX := 256  # of the drawn picture
const KNOB := 14.0
const LIT := 0.6  # the wheel is never drawn darker, and a touch on it brightens a colour at least this far

static var _picture: ImageTexture

var hue := 0.0
var strength := 0.0
var value := 1.0:
	set(v):
		value = v
		queue_redraw()
var _held := false


func _ready() -> void:
	resized.connect(queue_redraw)


## Shows `c` on the wheel. Nothing is emitted.
func set_color(c: Color) -> void:
	hue = c.h
	strength = c.s
	value = c.v


func color() -> Color:
	return Color.from_hsv(hue, strength, value)


func _radius() -> float:
	return minf(size.x, size.y) * 0.5 - KNOB


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		var near: bool = e.position.distance_to(size * 0.5) <= _radius() + KNOB
		_held = e.pressed and near
		if _held:
			_take(e.position)
		accept_event()
	elif e is InputEventMouseMotion and _held:
		_take(e.position)  # a finger that slides off the edge stays at the strongest colour
		accept_event()


func _take(at: Vector2) -> void:
	var off := at - size * 0.5
	value = maxf(value, LIT)  # else a finger on a near-black colour would seem to do nothing
	hue = fposmod(off.angle() / TAU, 1.0)
	strength = clampf(off.length() / _radius(), 0.0, 1.0)
	queue_redraw()
	picked.emit()


static func _wheel_picture() -> ImageTexture:
	if _picture == null:
		var img := Image.create(SIZE_PX, SIZE_PX, false, Image.FORMAT_RGBA8)
		var half := SIZE_PX * 0.5
		for y in SIZE_PX:
			for x in SIZE_PX:
				var off := Vector2(x + 0.5 - half, y + 0.5 - half)
				var r := off.length()
				if r <= half:
					var c := Color.from_hsv(fposmod(off.angle() / TAU, 1.0), minf(r / (half - 1.0), 1.0), 1.0)
					c.a = clampf(half - r, 0.0, 1.0)  # a smooth edge
					img.set_pixel(x, y, c)
		_picture = ImageTexture.create_from_image(img)
	return _picture


func _draw() -> void:
	var mid := size * 0.5
	var r := _radius()
	# dimming the whole picture is the same as lowering the brightness
	var light := maxf(value, LIT)
	draw_texture_rect(_wheel_picture(), Rect2(mid - Vector2.ONE * r, Vector2.ONE * r * 2.0), false, Color(light, light, light))
	draw_arc(mid, r + 2.0, 0.0, TAU, 96, UI.BONE, 3.0, true)
	var at := mid + Vector2.from_angle(hue * TAU) * strength * r
	draw_circle(at, KNOB, color())
	draw_arc(at, KNOB, 0.0, TAU, 32, UI.INK, 6.0, true)
	draw_arc(at, KNOB, 0.0, TAU, 32, UI.BONE, 2.5, true)
