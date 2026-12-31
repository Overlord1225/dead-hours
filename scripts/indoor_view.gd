extends Node3D
## What the local player sees while indoors: their building stays lit, the rest is darkened, and the ground
## outside shows only along sight lines through open outer doors. Client side, drawing only.

const SHADER := preload("res://scripts/indoor_dark.gdshader")
const GEOM := preload("res://scripts/building_geometry.gd")
const Exterior := preload("res://scripts/exterior.gd")
const WALL_T := 0.3
const WALL_H := 2.4
const STOREY := 2.8
const DARK_ALPHA := 0.9
const DARK_FADE := 0.2  # s
const SIGHT_BINS := 256
const SIGHT_RANGE := 25.0  # m
const SIGHT_EVERY := 0.1  # s
const SIGHT_EYE := 1.4  # m above the floor
const MAX_RAYS := 128  # per update

var _bins := PackedFloat32Array()
var _mat: ShaderMaterial
var _plane: MeshInstance3D
var _texture: ImageTexture
var _building := Rect2()
var _floor := 0
var _eye := Vector2.ZERO
var _lit := Rect2()
var _timer := 0.0
var _amount := 0.0


func _ready() -> void:
	add_to_group("indoor_view")
	_bins.resize(SIGHT_BINS)
	_texture = ImageTexture.create_from_image(_image())
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.render_priority = 100  # over everything but the local player's own name and speech
	_mat.set_shader_parameter("sight", _texture)
	_plane = MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(120.0, 120.0)
	_plane.mesh = mesh
	_plane.material_override = _mat
	_plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_plane.visible = false
	add_child(_plane)


## A door changed: look again at once.
func dirty() -> void:
	_timer = 0.0


## `building` is the footprint around the player, empty outdoors.
func update(delta: float, player: Node3D, building: Rect2, floor_no: int) -> void:
	var inside := player != null and building.has_area()
	_amount = move_toward(_amount, 1.0 if inside else 0.0, delta / DARK_FADE)
	if inside:
		if building != _building or floor_no != _floor:
			_timer = 0.0
		_building = building
		_floor = floor_no
		_timer -= delta
		if _timer <= 0.0:
			_timer = SIGHT_EVERY
			_look(player)
		var grown := building.grow(WALL_T * 0.5)
		_mat.set_shader_parameter("lit", Vector4(grown.position.x, grown.position.y, grown.end.x, grown.end.y))
		_mat.set_shader_parameter("lift", floor_no * STOREY + WALL_H)
		_mat.set_shader_parameter("toward", GEOM.toward(player.cam_yaw))
		var trees := Exterior.tree_material()
		trees.set_shader_parameter("lit", Vector4(grown.position.x, grown.position.y, grown.end.x, grown.end.y))
		trees.set_shader_parameter("lift", floor_no * STOREY + WALL_H)
		trees.set_shader_parameter("toward", GEOM.toward(player.cam_yaw))
	else:
		if _building.has_area():
			Exterior.tree_material().set_shader_parameter("lit", Vector4())
		_building = Rect2()
	_plane.visible = _amount > 0.0
	if player != null:
		_plane.position = Vector3(player.position.x, 0.0, player.position.z)
	_mat.set_shader_parameter("amount", _amount * DARK_ALPHA)


## True if `pos`, outside the player's building, is in sight through an open door.
func sees(pos: Vector3) -> bool:
	if _floor != 0 or pos.y > STOREY * 0.5:
		return false
	var d := Vector2(pos.x, pos.z) - _eye
	return d.length() <= _bins[_bin(d.angle())]


## Bounds of the lit ground: the building and the ends of the sight lines.
func lit_rect() -> Rect2:
	return _lit


static func _bin(angle: float) -> int:
	return posmod(floori(angle / TAU * SIGHT_BINS), SIGHT_BINS)


func _image() -> Image:
	return Image.create_from_data(SIGHT_BINS, 1, false, Image.FORMAT_RF, _bins.to_byte_array())


func _look(player: Node3D) -> void:
	_bins.fill(0.0)
	_eye = Vector2(player.position.x, player.position.z)
	_lit = _building
	if _floor == 0:  # upstairs there is no view out
		var doors: Array = get_tree().get_nodes_in_group("doors").filter(func(d): return d.open and _outer(d.global_position))
		doors.sort_custom(func(a, b): return a.global_position.distance_squared_to(player.position) \
			< b.global_position.distance_squared_to(player.position))
		var space := get_world_3d().direct_space_state
		var from := Vector3(_eye.x, player.position.y + SIGHT_EYE, _eye.y)
		var rays := 0
		var done := {}
		for door in doors:
			var half: Vector3 = door.global_transform.basis.x * (door.SIZE.x * 0.5)
			var a: Vector3 = door.global_position - half
			var b: Vector3 = door.global_position + half
			var a0 := (Vector2(a.x, a.z) - _eye).angle()
			var turn := wrapf((Vector2(b.x, b.z) - _eye).angle() - a0, -PI, PI)
			var first := _bin(a0 + minf(turn, 0.0))
			for k in ceili(absf(turn) / TAU * SIGHT_BINS) + 1:
				var i := (first + k) % SIGHT_BINS
				if rays >= MAX_RAYS:
					break
				if done.has(i):
					continue
				done[i] = true
				rays += 1
				var dir := Vector2.from_angle((i + 0.5) * TAU / SIGHT_BINS)
				_bins[i] = _reach(space, from, Vector3(dir.x, 0.0, dir.y))
				_lit = _lit.expand(_eye + dir * _bins[i])
	_texture.update(_image())
	_mat.set_shader_parameter("eye", _eye)


## How far sight goes from `from` along `dir`: only walls and shut doors stop it.
func _reach(space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * SIGHT_RANGE)
	var skip: Array[RID] = []
	for i in 4:
		query.exclude = skip
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		if hit["collider"].is_in_group("barriers"):
			return from.distance_to(hit["position"])
		skip.append(hit["rid"])
	return SIGHT_RANGE


## True for a ground floor door in the outer walls of the player's building.
func _outer(p: Vector3) -> bool:
	if p.y > 0.5 or not _building.grow(0.2).has_point(Vector2(p.x, p.z)):
		return false
	return not _building.grow(-0.2).has_point(Vector2(p.x, p.z))
