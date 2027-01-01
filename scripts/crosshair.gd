extends Control
## Draws the weapon crosshair on the ground while the player aims. The shapes come from the same
## numbers the shot uses, so what you see is what a shot does:
##   fist and melee: a swing fan (wide and short for blunt weapons, long and narrow for blades)
##   pistol: a circle that grows while moving and as recoil builds
##   rifle and shotgun: a long aim line with the spread cone around it
## A gun aimed by touch also has a ring where the crosshair is, red and on the target once it is locked.

const Combat := preload("res://scripts/combat.gd")
const UI := preload("res://scripts/ui.gd")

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


## `points` of a shape around the player, each pulled in to the first wall or shut door on its way.
func _clipped(points: PackedVector3Array) -> PackedVector3Array:
	var o: Vector3 = player.global_position
	var out := PackedVector3Array()
	for p in points:
		var to := p - o
		var dist := to.length()
		out.append(p if dist < 0.01 else o + to / dist * player.wall_reach(to / dist, dist))
	return out


func _draw() -> void:
	if player == null or player.cam == null or not player.aiming or player.dead or player.driving:
		return
	var st: Dictionary = player.weapon_stats()
	var dir: Vector3 = player.aim_dir
	var o: Vector3 = player.global_position
	var cls: String = st["class"]
	var red := UI.HOT
	var by_touch: bool = player.readying and not player.mouse_aim
	if not Combat.is_ranged(cls):
		var shade := 0.45 if by_touch and not player.on_target else 1.0  # nothing in reach
		var fan := _clipped(Combat.fan_points(o, dir, float(st["arc"]), float(st["range"])))
		fan.append(o)  # closes the outline
		_fill(fan, Color(red, 0.16 * shade))
		_line(fan, Color(red, 0.8 * shade), 2.0)
		return
	var reach: float = float(st["range"])
	if not by_touch:
		_shot_shape(cls, o, dir, reach, minf(reach, 7.0), 1.0)
		return
	var on_it: bool = is_instance_valid(player.locked)
	var at: Vector3 = player.locked.global_position if on_it else o + player.crosshair
	var to := Vector3(at.x - o.x, 0.0, at.z - o.z)
	var dist := to.length()
	_shot_shape(cls, o, dir, reach, dist, 0.5)
	var radius := 0.6 if on_it else 0.45
	var color := Color(red, 1.0) if on_it else Color(UI.BONE, 0.8)
	var width := 3.5 if on_it else 2.0
	_line(Combat.circle_points(at, radius), color, width)
	for i in 4:
		var side := Vector3(1, 0, 0).rotated(Vector3.UP, player.cam_yaw + i * PI / 2.0)  # along the screen's axes
		_line(PackedVector3Array([at + side * radius * 0.7, at + side * radius * 1.4]), color, width)
	if dist > radius:
		var line := _clipped(PackedVector3Array([o, o + to / dist * (dist - radius)]))
		_line(line, Color(red, 0.6) if on_it else Color(UI.BONE, 0.25), 2.0)


## Where a shot would go: the pistol's circle `at` m out, or the cone of a long gun.
func _shot_shape(cls: String, o: Vector3, dir: Vector3, reach: float, at: float, alpha: float) -> void:
	var red := UI.HOT
	var spread: float = player.current_spread()
	if cls in ["pistol", "smg", "flare"]:
		var dist: float = player.wall_reach(dir, at)
		var center := o + dir * dist
		var r := maxf(0.12, dist * tan(spread))
		_line(Combat.circle_points(center, r), Color(red, 0.9 * alpha), 2.5)
		_line(PackedVector3Array([o + dir * 0.6, center - dir * r]), Color(red, 0.3 * alpha), 1.5)
		return
	var cone := _clipped(Combat.fan_points(o, dir, spread, reach))
	_fill(cone, Color(red, 0.12 * alpha))
	_line(cone, Color(red, 0.6 * alpha), 1.5)
	_line(_clipped(PackedVector3Array([o, o + dir * reach])), Color(red, 0.9 * alpha), 2.5)
