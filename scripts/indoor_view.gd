extends Node3D
## What the local player sees while indoors, client side and drawing only. The room they are in and the rooms
## through open doors stay lit; the other rooms of the building are dimmed, and so is everything outside it
## except the ground along sight lines through open outer doors. Nobody is drawn where the player cannot see.

const SHADER := preload("res://scripts/indoor_dark.gdshader")
const GEOM := preload("res://scripts/building_geometry.gd")
const Windows := preload("res://scripts/windows.gd")
const Exterior := preload("res://scripts/exterior.gd")
const WALL_T := 0.3
const WALL_H := 2.4
const STOREY := 2.8
const DIM_ALPHA := 0.6
const PEEK_ALPHA := DIM_ALPHA  # over the rooms a window does not show
const DARK_FADE := 0.2  # s
const SIGHT_BINS := 256
const SIGHT_RANGE := 25.0  # m
const SIGHT_EVERY := 0.1  # s
const SIGHT_EYE := 1.4  # m above the floor
const MAX_RAYS := 128  # per update
const MAX_LIT := 32  # rooms, as many as the shader takes
const MAX_DARK := 64
const MAX_DOORS := 8  # open outer doors, as many as the shader takes

var _bins := PackedFloat32Array()
var _mat: ShaderMaterial
var _plane: MeshInstance3D
var _texture: ImageTexture
var _building := Rect2()
var _floor := 0
var _eye := Vector2.ZERO
var _reach_rect := Rect2()  # the building and the ends of the sight lines
var _lit: Array[Rect2] = []  # rooms in sight now
var _dark: Array[Rect2] = []  # rooms of this floor that are not
var _timer := 0.0
var _amount := 0.0
var _peek := {}  # the window looked through from outside (world.window_near), empty when not peeking
var _peeked := Rect2()  # its building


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


## Starts looking through `window` from outside, or stops if already at it.
func toggle_peek(window: Dictionary) -> void:
	_peek = {} if _peek.get("id", "") == window["id"] else window
	_peeked = Rect2()
	_timer = 0.0
	if _peek.is_empty():
		_amount = 0.0  # the roof is back at once: no darkness may be left on it


func is_peeking() -> bool:
	return not _peek.is_empty()


## The building looked into from outside, empty when not doing that.
func peeked_building() -> Rect2:
	return _peeked


## `building` is the footprint around the player, empty outdoors.
func update(delta: float, player: Node3D, building: Rect2, floor_no: int) -> void:
	var inside := player != null and building.has_area()
	if not _peek.is_empty() and (inside or player == null or player.dead or player.in_car
			or player.position.distance_to(_peek["at"]) > Windows.PEEK_KEEP):
		_peek = {}
		_peeked = Rect2()
		_amount = 0.0
	_amount = move_toward(_amount, 1.0 if inside or not _peek.is_empty() else 0.0, delta / DARK_FADE)
	if not _peek.is_empty():
		_show_peek(player)
	elif inside:
		if building != _building or floor_no != _floor:
			_timer = 0.0
		_building = building
		_floor = floor_no
		_timer -= delta
		if _timer <= 0.0:
			_timer = SIGHT_EVERY
			_look(player)
		var grown := building.grow(WALL_T * 0.5)
		for mat in [_mat, Exterior.tree_material()]:
			mat.set_shader_parameter("lit", _vec(grown))
			mat.set_shader_parameter("lift", floor_no * STOREY + WALL_H)
			mat.set_shader_parameter("toward", GEOM.toward(player.cam_yaw))
	else:
		if _building.has_area():
			Exterior.tree_material().set_shader_parameter("lit", Vector4())
		_building = Rect2()
		_lit.clear()
		_dark.clear()
	_mat.set_shader_parameter("outside_open", 0.0 if _peek.is_empty() else 1.0)
	_plane.visible = _amount > 0.0
	if player != null:
		_plane.position = Vector3(player.position.x, 0.0, player.position.z)
	_mat.set_shader_parameter("amount", _amount * (DIM_ALPHA if _peek.is_empty() else PEEK_ALPHA))


## The room behind the window, and nothing else of that building: the street stays as it is.
func _show_peek(player: Node3D) -> void:
	var world := get_tree().current_scene
	_mat.set_shader_parameter("open_door_count", 0)
	var out: Vector2 = _peek["out"]
	var behind: Vector3 = _peek["at"] - Vector3(out.x, 0.0, out.y) * 0.6
	_peeked = world.building_at(behind)
	var room: Rect2 = world._room_at(Vector2(behind.x, behind.z), 0)
	_lit.clear()
	_dark.clear()
	var whole: Dictionary = world.building_plan(behind)
	for r in whole.get("rooms", []):
		(_lit if Rect2(r["rect"]).has_point(Vector2(behind.x, behind.z)) else _dark).append(Rect2(r["rect"]))
	if _lit.is_empty() and room.has_area():
		_lit.append(room)
	_eye = Vector2(behind.x, behind.z)
	_reach_rect = _peeked
	_tell_rooms(0)
	_bins.fill(0.0)
	_texture.update(_image())
	_mat.set_shader_parameter("eye", _eye)
	_mat.set_shader_parameter("lit", Vector4())
	_mat.set_shader_parameter("lift", WALL_H)
	_mat.set_shader_parameter("toward", GEOM.toward(player.cam_yaw))


## True if someone at `pos` is in sight.
func sees(pos: Vector3) -> bool:
	if _peeked.has_area() and _peeked.has_point(Vector2(pos.x, pos.z)):
		return GEOM.floor_of(pos.y) == 0 and _in(_lit, Vector2(pos.x, pos.z))
	if not _building.has_area():
		return true
	var p := Vector2(pos.x, pos.z)
	if _building.has_point(p):
		# Another floor is hidden by its slab, or by the roof and storeys.
		if GEOM.floor_of(pos.y) != _floor:
			return true
		return _in(_lit, p) or not _in(_dark, p)
	if _floor != 0 or pos.y > STOREY * 0.5:
		return false
	var d := p - _eye
	return d.length() <= _bins[_bin(d.angle())]


## Bounds of the lit ground: the building and the ends of the sight lines.
func lit_rect() -> Rect2:
	return _reach_rect


static func _in(rooms: Array[Rect2], p: Vector2) -> bool:
	return rooms.any(func(r): return r.grow(WALL_T * 0.5).has_point(p))


static func _vec(r: Rect2) -> Vector4:
	return Vector4(r.position.x, r.position.y, r.end.x, r.end.y)


static func _bin(angle: float) -> int:
	return posmod(floori(angle / TAU * SIGHT_BINS), SIGHT_BINS)


func _image() -> Image:
	return Image.create_from_data(SIGHT_BINS, 1, false, Image.FORMAT_RF, _bins.to_byte_array())


func _look(player: Node3D) -> void:
	_bins.fill(0.0)
	_eye = Vector2(player.position.x, player.position.z)
	_reach_rect = _building
	_find_rooms(player)
	var near := PackedVector3Array()
	if _floor == 0:  # upstairs there is no view out
		var doors: Array = get_tree().get_nodes_in_group("doors").filter(func(d): return d.open and _outer(d.global_position))
		doors.sort_custom(func(a, b): return a.global_position.distance_squared_to(player.position) \
			< b.global_position.distance_squared_to(player.position))
		for door in doors:
			var at := Vector2(door.global_position.x, door.global_position.z)
			if near.size() < MAX_DOORS and _in(_lit, at):
				near.append(Vector3(at.x, at.y, 1.0 - smoothstep(3.0, 7.0, at.distance_to(_eye))))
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
				_reach_rect = _reach_rect.expand(_eye + dir * _bins[i])
	_mat.set_shader_parameter("open_door_count", near.size())
	near.resize(MAX_DOORS)
	_mat.set_shader_parameter("open_doors", near)
	_texture.update(_image())
	_mat.set_shader_parameter("eye", _eye)


## Sorts the rooms of the player's floor into those in sight and the others, and tells the shader.
func _find_rooms(player: Node3D) -> void:
	_lit.clear()
	_dark.clear()
	var world := get_tree().current_scene
	var whole: Dictionary = world.building_plan(player.position)
	if not whole.is_empty():
		var rooms: Array = whole["rooms"] if _floor == 0 else []
		var segments: Array = GEOM.wall_segments(whole) if _floor == 0 else []
		for u in whole["upper"]:
			if u["floor"] == _floor:
				rooms = u["rooms"]
				segments = u["segments"]
		var shut: Array = whole["room_doors"].filter(func(d): return d["floor"] == _floor and not world.door_info(d["id"])["open"])
		var here: Array = rooms.filter(func(r): return Rect2(r["rect"]).grow(WALL_T * 0.5).has_point(_eye))
		if not here.is_empty():  # between rooms nothing is dimmed
			for room in rooms:
				var rect: Rect2i = room["rect"]
				if here.any(func(h): return h == room or _open_between(h["rect"], rect, segments, shut)):
					_lit.append(Rect2(rect))
				else:
					_dark.append(Rect2(rect))
	_tell_rooms(_floor)


## Hands the lit and the dark rooms to the shader.
func _tell_rooms(floor_no: int) -> void:
	# The nearest first, should a building have more rooms than the shader takes.
	_dark.sort_custom(func(a, b): return a.get_center().distance_squared_to(_eye) < b.get_center().distance_squared_to(_eye))
	for list in [["lit_rooms", "lit_count", _lit, MAX_LIT], ["dark_rooms", "dark_count", _dark, MAX_DARK]]:
		var out := PackedVector4Array()
		for r: Rect2 in list[2].slice(0, list[3]):
			out.append(_vec(r.grow(WALL_T * 0.5)))
		_mat.set_shader_parameter(list[1], out.size())
		out.resize(list[3])
		_mat.set_shader_parameter(list[0], out)
	_mat.set_shader_parameter("base", floor_no * STOREY)


## True if rooms `a` and `b` share a metre of edge with neither a wall nor a shut door on it.
static func _open_between(a: Rect2i, b: Rect2i, segments: Array, shut: Array) -> bool:
	for axis in 2:  # the axis the shared edge is across
		var along := 1 - axis
		var line := -2147483648
		if a.end[axis] == b.position[axis]:
			line = a.end[axis]
		elif b.end[axis] == a.position[axis]:
			line = a.position[axis]
		else:
			continue
		for k in range(maxi(a.position[along], b.position[along]), mini(a.end[along], b.end[along])):
			if segments.any(func(s): return s[0][axis] == line and s[1][axis] == line \
					and mini(s[0][along], s[1][along]) <= k and maxi(s[0][along], s[1][along]) > k):
				continue
			# A door on a line across x runs along z: axis "v".
			if shut.any(func(d): return (d["axis"] == "v") == (axis == 0) and d["pos"][axis] == line \
					and d["pos"][along] - 1 <= k and k < d["pos"][along] + 1):
				continue
			return true
	return false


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
