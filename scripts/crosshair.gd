extends Control
## Draws the weapon crosshair on the ground while the player aims. The shapes come from the same
## numbers the shot uses, so what you see is what a shot does:
##   fist and melee: a swing fan (wide and short for blunt weapons, long and narrow for blades)
##   pistol: a circle that grows while moving and as recoil builds
##   rifle and shotgun: a long aim line with the spread cone around it

const Combat := preload("res://scripts/combat.gd")

var player


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	queue_redraw()


func _proj(p: Vector3) -> Vector2:
	return player.cam.unproject_position(p + Vector3(0, 0.05, 0))


func _line(points: PackedVector3Array, color: Color, width: float = 2.0) -> void:
	var pts := PackedVector2Array()
	for p in points:
		pts.append(_proj(p))
	draw_polyline(pts, color, width, true)


func _fill(points: PackedVector3Array, color: Color) -> void:
	var pts := PackedVector2Array()
	for p in points:
		pts.append(_proj(p))
	if pts.size() >= 3:
		draw_colored_polygon(pts, color)


func _draw() -> void:
	if player == null or player.cam == null or not player.aiming or player.dead or player.driving:
		return
	var st: Dictionary = player.weapon_stats()
	var dir: Vector3 = player.aim_dir
	var o: Vector3 = player.global_position
	var cls: String = st["class"]
	var red := Color(1.0, 0.35, 0.3)
	if not Combat.is_ranged(cls):
		var fan := Combat.fan_points(o, dir, float(st["arc"]), float(st["range"]))
		_fill(fan, Color(red, 0.16))
		_line(fan, Color(red, 0.8), 2.0)
		return
	var spread: float = player.current_spread()
	var reach: float = float(st["range"])
	if cls == "pistol":
		var dist := minf(reach, 7.0)
		var center := o + dir * dist
		var r := maxf(0.12, dist * tan(spread))
		_line(Combat.circle_points(center, r), Color(red, 0.9), 2.5)
		_line(PackedVector3Array([o + dir * 0.6, center - dir * r]), Color(red, 0.3), 1.5)
		return
	var cone := Combat.fan_points(o, dir, spread, reach)
	_fill(cone, Color(red, 0.12))
	_line(cone, Color(red, 0.6), 1.5)
	_line(PackedVector3Array([o, o + dir * reach]), Color(red, 0.9), 2.5)
