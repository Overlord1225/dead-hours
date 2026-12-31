extends Node3D
## What the local player sees of a building, client side and drawing only. Indoors: the room they are in and the
## rooms through open doors; rooms seen before stay dim, the rest is black, and so is everything outside the
## building, except what a window peek shows. Peeking from outside shows the room behind the window.

const SHADER := preload("res://scripts/indoor_dark.gdshader")
const GEOM := preload("res://scripts/building_geometry.gd")
const Exterior := preload("res://scripts/exterior.gd")
const WALL_T := 0.3
const WALL_H := 2.4
const STOREY := 2.8
const DARK_FADE := 0.2  # s
const DIM_ALPHA := 0.65  # over a room seen before
const SIGHT_BINS := 256
const SIGHT_RANGE := 14.0  # m out of a window
const SIGHT_CONE := 1.3  # rad to either side of straight out
const SIGHT_EVERY := 0.1  # s
const SIGHT_EYE := 1.4  # m above the floor
const PEEK_KEEP := 1.5  # m: stepping this far from the window ends the peek
const BOX_LIT := 16  # rooms in sight that the boxes make way for
# The box over a room out of sight. Where it would cover a room in sight, walls and all, it is not drawn: an opaque
# wall between the two is then what hides part of that room.
const BOX_CODE := """
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;

uniform vec4 open_rooms[16];  // min x, min z, max x, max z
uniform int open_count = 0;
uniform float base = 0.0;  // height of the floor
uniform float top = 2.4;
uniform vec2 toward = vec2(1.0);  // GEOM.toward

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Along the view, away from the camera, `t` metres down.
	vec2 way = mix(toward, vec2(0.0001), lessThan(abs(toward), vec2(0.0001)));
	for (int i = 0; i < open_count; i++) {
		vec2 a = (at.xz - open_rooms[i].xy) / way;
		vec2 b = (at.xz - open_rooms[i].zw) / way;
		float lo = max(max(min(a.x, b.x), min(a.y, b.y)), max(at.y - base - top, 0.0));
		float hi = min(min(max(a.x, b.x), max(a.y, b.y)), at.y - base);
		if (lo < hi) {
			discard;
		}
	}
	ALBEDO = vec3(0.0);
	// ALPHA
}
"""

var _bins := PackedFloat32Array()
var _mat: ShaderMaterial
var _plane: MeshInstance3D
var _texture: ImageTexture
var _building := Rect2()  # the one the player is in
var _target := Rect2()  # the one whose rooms are hidden: that one, or the one peeked into from outside
var _floor := 0
var _eye := Vector2.ZERO
var _timer := 0.0
var _amount := 0.0
var _peek := {}  # {at: Vector3, out: Vector2, floor: int}, empty when not peeking
var _lit: Array[Rect2] = []  # rooms in sight now
var _seen := {}  # [building, floor, room] -> true once it was in sight from inside
var _boxes: Array[MeshInstance3D] = []  # one over every room that is not in sight
var _cube: BoxMesh
var _black: ShaderMaterial
var _dim: ShaderMaterial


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
	_cube = BoxMesh.new()
	_black = _shade(1.0)
	_dim = _shade(DIM_ALPHA)


static func _shade(alpha: float) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = BOX_CODE if alpha >= 1.0 else BOX_CODE.replace("// ALPHA", "ALPHA = %s;" % alpha)
	var mat := ShaderMaterial.new()
	mat.shader = shader
	return mat


## A door changed: look again at once.
func dirty() -> void:
	_timer = 0.0


## Starts looking through `window` ({at, out, floor}, see world.window_near), or stops if already at it.
func toggle_peek(window: Dictionary) -> void:
	_peek = {} if not _peek.is_empty() and _peek["at"].distance_to(window["at"]) < 0.1 else window
	_timer = 0.0


func is_peeking() -> bool:
	return not _peek.is_empty()


## The building looked into from outside, empty when not doing that.
func peeked_building() -> Rect2:
	return Rect2() if _building.has_area() or _peek.is_empty() else _target


## `building` is the footprint around the player, empty outdoors.
func update(delta: float, player: Node3D, building: Rect2, floor_no: int) -> void:
	if not _peek.is_empty() and (player == null or player.dead or player.in_car or floor_no != _peek["floor"] \
			or player.position.distance_to(_peek["at"]) > PEEK_KEEP):
		_peek = {}
		_timer = 0.0
	var inside := player != null and building.has_area()
	_amount = move_toward(_amount, 1.0 if inside else 0.0, delta / DARK_FADE)
	if building != _building or floor_no != _floor:
		_timer = 0.0
		if not inside:
			Exterior.tree_material().set_shader_parameter("lit", Vector4())
			_amount = 0.0
	_building = building
	_floor = floor_no
	if player != null:  # the view may be turning
		for mat in [_black, _dim]:
			mat.set_shader_parameter("toward", GEOM.toward(player.cam_yaw))
	_timer -= delta
	if _timer <= 0.0:
		_timer = SIGHT_EVERY
		_look(player)
	if inside:
		var grown := building.grow(WALL_T * 0.5)
		for mat in [_mat, Exterior.tree_material()]:
			mat.set_shader_parameter("lit", Vector4(grown.position.x, grown.position.y, grown.end.x, grown.end.y))
			mat.set_shader_parameter("lift", floor_no * STOREY + WALL_H)
			mat.set_shader_parameter("toward", GEOM.toward(player.cam_yaw))
	_plane.visible = _amount > 0.0
	if player != null:
		_plane.position = Vector3(player.position.x, 0.0, player.position.z)
	_mat.set_shader_parameter("amount", _amount)


## True if someone at `pos` is in sight.
func sees(pos: Vector3) -> bool:
	if not _target.has_area():
		return true
	var p := Vector2(pos.x, pos.z)
	if _target.has_point(p):
		# Another floor is hidden by its slab, or by the roof and storeys.
		return GEOM.floor_of(pos.y) != _floor or _lit.any(func(r): return r.grow(WALL_T * 0.5).has_point(p))
	if not _building.has_area():
		return true  # peeking in from outside: the street is in plain sight
	var d := p - _eye
	return not _peek.is_empty() and d.length() <= _bins[_bin(d.angle())]


## True if `pos` is in a room seen before: what lies there stays where it was last seen.
func remembers(pos: Vector3) -> bool:
	var p := Vector2(pos.x, pos.z)
	return _seen.keys().any(func(k): return k[1] == GEOM.floor_of(pos.y) and Rect2(k[2]).has_point(p))


## The rooms in sight now.
func lit_rooms() -> Array[Rect2]:
	return _lit


static func _bin(angle: float) -> int:
	return posmod(floori(angle / TAU * SIGHT_BINS), SIGHT_BINS)


func _image() -> Image:
	return Image.create_from_data(SIGHT_BINS, 1, false, Image.FORMAT_RF, _bins.to_byte_array())


func _look(player: Node3D) -> void:
	_bins.fill(0.0)
	_lit.clear()
	_target = _building
	var world := get_tree().current_scene
	var at := Vector2.ZERO  # a point of the room looked from, or into
	var whole := {}
	if player != null and _building.has_area():
		at = Vector2(player.position.x, player.position.z)
		whole = world.building_plan(player.position)
	elif player != null and not _peek.is_empty():
		at = Vector2(_peek["at"].x, _peek["at"].z) - _peek["out"] * 0.6
		var spot := Vector3(at.x, _peek["at"].y, at.y)
		_target = world.building_at(spot)
		whole = world.building_plan(spot)
	var used := 0
	if not whole.is_empty():
		used = _hide_rooms(world, whole, at)
	for i in range(used, _boxes.size()):
		_boxes[i].visible = false
	if used > 0:
		var rooms: Array[Vector4] = []
		for r in _lit.slice(0, BOX_LIT):
			var g: Rect2 = r.grow(WALL_T * 0.5)
			rooms.append(Vector4(g.position.x, g.position.y, g.end.x, g.end.y))
		for mat in [_black, _dim]:
			mat.set_shader_parameter("open_count", rooms.size())
			mat.set_shader_parameter("open_rooms", rooms)
			mat.set_shader_parameter("base", _floor * STOREY)
	if _building.has_area() and not _peek.is_empty():
		_look_out(player)
	_texture.update(_image())
	_mat.set_shader_parameter("eye", _eye)


## Puts a box over every room of this floor that is not in sight. Returns how many boxes are in use.
func _hide_rooms(world: Node, whole: Dictionary, at: Vector2) -> int:
	var rooms: Array = whole["rooms"] if _floor == 0 else []
	var segments: Array = GEOM.wall_segments(whole) if _floor == 0 else []
	for u in whole["upper"]:
		if u["floor"] == _floor:
			rooms = u["rooms"]
			segments = u["segments"]
	var shut: Array = whole["room_doors"].filter(func(d): return d["floor"] == _floor and not world.door_info(d["id"])["open"])
	var here: Array = rooms.filter(func(r): return Rect2(r["rect"]).grow(WALL_T * 0.5).has_point(at))
	if here.is_empty():
		return 0  # between rooms: nothing is hidden
	var inside := _building.has_area()
	var full := Rect2(whole["full"])
	var hidden: Array[Rect2i] = []
	for room in rooms:
		var rect: Rect2i = room["rect"]
		if here.any(func(h): return h == room or inside and _open_between(h["rect"], rect, segments, shut)):
			_lit.append(Rect2(rect))
			if inside:
				_seen[[full, _floor, Rect2(rect)]] = true
		else:
			hidden.append(rect)
	var used := 0
	for rect in hidden:
		var key := [full, _floor, Rect2(rect)]
		if used == _boxes.size():
			var box := MeshInstance3D.new()
			box.mesh = _cube
			box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(box)
			_boxes.append(box)
		# Seen from inside, the outer walls of a hidden room go with it; from outside they stay as they are.
		var lo := Vector2(rect.position)
		var hi := Vector2(rect.end)
		if inside:
			var out := WALL_T * 0.5 + 0.02
			lo -= Vector2(out if lo.x == full.position.x else 0.0, out if lo.y == full.position.y else 0.0)
			hi += Vector2(out if hi.x == full.end.x else 0.0, out if hi.y == full.end.y else 0.0)
		var node := _boxes[used]
		node.material_override = _dim if inside and _seen.has(key) else _black
		node.scale = Vector3(hi.x - lo.x, WALL_H + 0.04, hi.y - lo.y)
		node.position = Vector3((lo.x + hi.x) * 0.5, _floor * STOREY + (WALL_H + 0.04) * 0.5, (lo.y + hi.y) * 0.5)
		node.visible = true
		used += 1
	return used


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


## Sight lines out of the window peeked through.
func _look_out(player: Node3D) -> void:
	var out: Vector2 = _peek["out"]
	_eye = Vector2(_peek["at"].x, _peek["at"].z) + out * 0.3
	var space := get_world_3d().direct_space_state
	var from := Vector3(_eye.x, player.position.y + SIGHT_EYE, _eye.y)
	for i in SIGHT_BINS:
		var dir := Vector2.from_angle((i + 0.5) * TAU / SIGHT_BINS)
		if absf(dir.angle_to(out)) <= SIGHT_CONE:
			_bins[i] = _reach(space, from, Vector3(dir.x, 0.0, dir.y))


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
