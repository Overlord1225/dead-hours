extends RefCounted
## Builds the nodes of one map chunk from its plan (see map_data.gd). Created by world.gd, which owns
## the shared materials, scripts and door state.

const MAP := preload("res://scripts/map_data.gd")
const GEOM := preload("res://scripts/building_geometry.gd")
const GROUND_COLORS := [Color(0.16, 0.2, 0.15), Color(0.14, 0.18, 0.13)]
const ROOF_OVERHANG := 0.4  # m past the outer walls

var world: Node
var _ground_mat: StandardMaterial3D


func _init(w_: Node) -> void:
	world = w_


## Returns the chunk node. Fills `solid` (cells blocked for pathing), `weighted` (cells to avoid) and `rects`.
func build(c: Vector2i, plan: Dictionary, solid: Array, weighted: Array, rects: Array) -> Node3D:
	var chunk := Node3D.new()
	chunk.name = "Chunk_%d_%d" % [c.x, c.y]
	_build_ground(chunk, c)
	for r in plan["roads"]:
		_build_road(chunk, r)
	for wr in plan["water"]:
		_build_water(chunk, wr, solid)
	for b in plan["buildings"]:
		_build_building(chunk, b, solid, weighted, rects)
	var cids: Array = []
	for ct in plan["containers"]:
		_build_container(chunk, ct, solid)
		cids.append(ct["id"])
	chunk.set_meta("container_ids", cids)
	for t in plan["trees"]:
		_build_tree(chunk, t, solid)
	return chunk


func _build_ground(chunk: Node3D, c: Vector2i) -> void:
	if _ground_mat == null:
		var img := Image.create(2, 2, false, Image.FORMAT_RGB8)
		img.set_pixel(0, 0, GROUND_COLORS[0])
		img.set_pixel(1, 1, GROUND_COLORS[0])
		img.set_pixel(1, 0, GROUND_COLORS[1])
		img.set_pixel(0, 1, GROUND_COLORS[1])
		_ground_mat = StandardMaterial3D.new()
		_ground_mat.albedo_texture = ImageTexture.create_from_image(img)
		_ground_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		_ground_mat.uv1_scale = Vector3(16, 16, 1)  # 2 m per repeat on a 32 m chunk
	var plane := PlaneMesh.new()
	plane.size = Vector2(MAP.CHUNK, MAP.CHUNK)
	var m := MeshInstance3D.new()
	m.mesh = plane
	m.material_override = _ground_mat
	m.position = Vector3((c.x + 0.5) * MAP.CHUNK, 0.0, (c.y + 0.5) * MAP.CHUNK)
	chunk.add_child(m)


func _build_road(chunk: Node3D, r: Rect2i) -> void:
	var m := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(r.size.x, 0.02, r.size.y)
	m.mesh = box
	m.material_override = world._mat(Color(0.12, 0.12, 0.13))
	m.position = Vector3(r.position.x + r.size.x * 0.5, 0.01, r.position.y + r.size.y * 0.5)
	chunk.add_child(m)


## Water: a flat blue slab plus an invisible wall box so nobody walks in (swimming is out of scope).
func _build_water(chunk: Node3D, r: Rect2i, solid: Array) -> void:
	var m := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(r.size.x, 0.04, r.size.y)
	m.mesh = box
	m.material_override = world._mat(Color(0.1, 0.25, 0.4))
	var mid := Vector3(r.position.x + r.size.x * 0.5, 0.02, r.position.y + r.size.y * 0.5)
	m.position = mid
	chunk.add_child(m)
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(r.size.x, 3.0, r.size.y)
	col.shape = shape
	body.position = Vector3(mid.x, 1.5, mid.z)
	body.add_child(col)
	chunk.add_child(body)
	for x in range(r.position.x, r.end.x):
		for z in range(r.position.y, r.end.y):
			solid.append(Vector2i(x, z))


func _add_floor(chunk: Node3D, r: Rect2i, color: Color) -> void:
	var m := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(r.size.x, 0.06, r.size.y)
	m.mesh = box
	m.material_override = world._mat(color)
	m.position = Vector3(r.position.x + r.size.x * 0.5, 0.03, r.position.y + r.size.y * 0.5)
	chunk.add_child(m)


## Straight wall from integer point a to b (horizontal or vertical). Marks its grid cells solid.
func _seg(chunk: Node3D, a: Vector2i, b: Vector2i, solid: Array) -> void:
	var length := maxi(absi(b.x - a.x), absi(b.y - a.y))
	if length <= 0:
		return
	var horizontal := a.y == b.y
	var w = world.WALL_SCRIPT.new()
	if horizontal:
		w.size = Vector3(length + world.WALL_T, world.WALL_H, world.WALL_T)
	else:
		w.size = Vector3(world.WALL_T, world.WALL_H, length + world.WALL_T)
	var mid := Vector2(a + b) * 0.5
	w.position = Vector3(mid.x, world.WALL_H * 0.5, mid.y)
	chunk.add_child(w)
	if horizontal:
		for x in range(mini(a.x, b.x), maxi(a.x, b.x)):
			solid.append(Vector2i(x, a.y))
	else:
		for z in range(mini(a.y, b.y), maxi(a.y, b.y)):
			solid.append(Vector2i(a.x, z))


## Each door gap is 2 m wide, centered on the door's pos.
func _build_building(chunk: Node3D, b: Dictionary, solid: Array, weighted: Array,
		rects: Array) -> void:
	var r: Rect2i = b["rect"]
	for room in b["rooms"]:
		_add_floor(chunk, room["rect"], world.ROOM_COLORS.get(room["type"], Color(0.3, 0.25, 0.2)))
	for seg in GEOM.wall_segments(b):
		_seg(chunk, seg[0], seg[1], solid)

	for door in b["doors"]:
		var d = world.DOOR_SCRIPT.new()
		d.id = door["id"]
		d.position = Vector3(door["pos"].x, 0.0, door["pos"].y)
		if door["side"] in ["w", "e"]:
			d.rotation.y = PI * 0.5
		chunk.add_child(d)
		d.apply_state(world.door_state.get(d.id, false), world.door_barricade.get(d.id, 0), true)
		weighted.append_array(GEOM.door_cells(door))

	# A wall-only piece of a large building has no floor here: no roof, light or indoor area.
	if r.has_area():
		_build_roof(chunk, r, b["full"], rects)


## Roof (hidden while the local player is inside) and an interior light (on when powered and dark). `r` is the
## floor area in this chunk and `full` the whole building; they differ only for a piece of a large building.
func _build_roof(chunk: Node3D, r: Rect2i, full: Rect2i, rects: Array) -> void:
	rects.append(Rect2(r))
	# The roof overhangs the outer walls only, so the roofs of neighboring pieces meet without overlapping.
	var lo := Vector2(r.position)
	var hi := Vector2(r.end)
	if r.position.x == full.position.x:
		lo.x -= ROOF_OVERHANG
	if r.position.y == full.position.y:
		lo.y -= ROOF_OVERHANG
	if r.end.x == full.end.x:
		hi.x += ROOF_OVERHANG
	if r.end.y == full.end.y:
		hi.y += ROOF_OVERHANG
	var mid := (lo + hi) * 0.5
	var roof := MeshInstance3D.new()
	var rbox := BoxMesh.new()
	rbox.size = Vector3(hi.x - lo.x, 0.2, hi.y - lo.y)
	roof.mesh = rbox
	roof.material_override = world._mat(Color(0.28, 0.2, 0.18))
	roof.position = Vector3(mid.x, world.WALL_H + 0.1, mid.y)
	roof.set_meta("rect", Rect2(full).grow(0.3))  # inside any piece hides the roofs of all of them
	roof.add_to_group("roofs")
	chunk.add_child(roof)

	var light := OmniLight3D.new()
	light.position = Vector3(r.position.x + r.size.x * 0.5, 2.0, r.position.y + r.size.y * 0.5)
	light.omni_range = maxf(r.size.x, r.size.y) * 0.9
	light.light_energy = 1.3
	light.light_color = Color(1.0, 0.9, 0.7)
	light.visible = false
	light.add_to_group("bldg_lights")
	chunk.add_child(light)


func _build_container(chunk: Node3D, ct: Dictionary, solid: Array) -> void:
	var node = world.CONTAINER_SCRIPT.new()
	node.id = ct["id"]
	node.kind = ct["kind"]
	node.table = ct["table"]
	var p: Vector2 = ct["pos"]
	world.container_meta[ct["id"]] = {"kind": ct["kind"], "table": ct["table"], "tags": ct.get("tags", []), "pos": p}
	node.position = Vector3(p.x, 0.0, p.y)
	chunk.add_child(node)
	solid.append(Vector2i(floori(p.x), floori(p.y)))


func _build_tree(chunk: Node3D, p: Vector2, solid: Array) -> void:
	var body := StaticBody3D.new()
	body.position = Vector3(p.x, 0.0, p.y)
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.3
	shape.height = 2.0
	col.shape = shape
	col.position.y = 1.0
	body.add_child(col)
	var trunk := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.15
	tm.bottom_radius = 0.22
	tm.height = 1.4
	tm.radial_segments = 6
	trunk.mesh = tm
	trunk.material_override = world._mat(Color(0.35, 0.24, 0.14))
	trunk.position.y = 0.7
	body.add_child(trunk)
	var leaves := MeshInstance3D.new()
	var lm := CylinderMesh.new()
	lm.top_radius = 0.0
	lm.bottom_radius = 1.0
	lm.height = 2.4
	lm.radial_segments = 6
	leaves.mesh = lm
	leaves.material_override = world._mat(Color(0.12, 0.3, 0.14))
	leaves.position.y = 2.4
	body.add_child(leaves)
	chunk.add_child(body)
	solid.append(Vector2i(floori(p.x), floori(p.y)))
