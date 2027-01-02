extends Control
## The small faint eye beside the health and stamina bars. Hidden until a zombie starts to notice the player, it fills from
## below in white, then yellow. It turns red only when the player is seen, and fades out a moment later.
## No frame, no words, no flashing, no sound. A child of touch_controls.gd, which it takes the place from.

const UI := preload("res://scripts/ui.gd")
const RED := Color("#c1262d")
const ALPHA := 0.55  # at its strongest
const FILL_SPEED := 2.5  # of the whole eye a second
const FADE_SPEED := 2.0
const RED_SECONDS := 1.0
const HALF := Vector2(26, 15)
const AT := Vector2(400, 48)  # where it is with no HUD to stand beside

var level := 0.0  # how full it is drawn, 0..1
var alpha := 0.0
var _red_for := 0.0
var _at := AT


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Just right of the bars, which are as wide as whatever the HUD shows under them.
func spot() -> Vector2:
	var p := get_tree().get_first_node_in_group("local_player")
	if p == null or p.hud == null:
		return AT
	return Vector2(p.hud._health.get_global_rect().end.x + 14.0 + HALF.x, AT.y)


func _process(delta: float) -> void:
	var p := get_tree().get_first_node_in_group("local_player")
	step(delta, 0.0 if p == null or p.dead else float(p.notice))


## `notice` is player.notice: 0 nobody, 1 seen.
func step(delta: float, notice: float) -> void:
	var before := [level, alpha, visible, _at]
	_at = spot()
	if notice > 0.0:  # with nobody noticing it fades at the fill it had
		level = move_toward(level, notice, FILL_SPEED * delta)
	_red_for = _red_for + delta if notice >= 1.0 and level >= 1.0 else 0.0
	var wanted := ALPHA if notice > 0.0 and _red_for < RED_SECONDS else 0.0
	alpha = move_toward(alpha, wanted, FADE_SPEED * delta)
	if alpha <= 0.0 and notice <= 0.0:
		level = 0.0
	visible = not get_parent().vehicle_mode
	if before != [level, alpha, visible, _at]:
		queue_redraw()


func color() -> Color:
	if level >= 1.0:
		return RED
	return UI.BONE if level < 0.4 else UI.YELLOW


func _draw() -> void:
	if alpha <= 0.0:
		return
	var at := _at
	var eye := PackedVector2Array()
	for i in 24:
		var x := cos(TAU * i / 24.0)
		eye.append(at + Vector2(x * HALF.x, signf(sin(TAU * i / 24.0)) * HALF.y * (1.0 - x * x)))
	var paint := Color(color(), alpha)
	var top := at.y + HALF.y - 2.0 * HALF.y * level
	var below := PackedVector2Array([Vector2(at.x - HALF.x, top), Vector2(at.x + HALF.x, top),
		Vector2(at.x + HALF.x, at.y + HALF.y), Vector2(at.x - HALF.x, at.y + HALF.y)])
	if level > 0.02:
		for part in Geometry2D.intersect_polygons(eye, below):
			if part.size() > 2 and not Geometry2D.triangulate_polygon(part).is_empty():
				draw_colored_polygon(part, paint)
	eye.append(eye[0])
	draw_polyline(eye, paint, 2.0, true)
	draw_circle(at, 6.0, Color(UI.INK, alpha))
	draw_circle(at, 6.0, paint, false, 1.5, true)
