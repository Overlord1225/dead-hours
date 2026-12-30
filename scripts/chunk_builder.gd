extends RefCounted
## Builds the nodes of one map chunk from its plan (see map_data.gd). Created by world.gd, which owns
## the shared materials, scripts and door state.

const BreakIn := preload("res://scripts/break_in.gd")
const MAP := preload("res://scripts/map_data.gd")
const GEOM := preload("res://scripts/building_geometry.gd")
const GROUND_COLORS := [Color(0.16, 0.2, 0.15), Color(0.14, 0.18, 0.13)]
const ROOF_OVERHANG := 0.4  # m past the outer walls
const SLAB_T := 0.4  # an upper floor, its top at floor * GEOM.STOREY
const SLAB_COLOR := Color(0.3, 0.25, 0.2)
const FENCE_H := 1.2  # free standing walls: mesh and collision
const FENCE_COLOR := Color(0.45, 0.47, 0.42)
const POST := Vector3(0.4, 1.6, 0.4)  # at each end of a gate; only drawn
const SOIL_COLOR := Color(0.22, 0.14, 0.08)
const ROAD_COLOR := Color(0.12, 0.12, 0.13)
const WATER_COLOR := Color(0.1, 0.25, 0.4)
const STEPS := 10  # per flight

var world: Node
var _ground_mat: StandardMaterial3D
var _cube: Array  # the mesh arrays of a 1 m cube, scaled into every merged box


func _init(w_: Node) -> void:
	world = w_


## Returns the chunk node. Fills `solid` (ground cells blocked for pathing), `weighted` (ground cells to avoid),
## `rects` (indoor areas), `stairs` (plan flights that touch this chunk) and `upper`
## ({floor: {open: [Rect2i] floor area, solid: [Vector2i], weighted: [Vector2i]}} for the floors above the ground).
func build(c: Vector2i, plan: Dictionary, solid: Array, weighted: Array, rects: Array, stairs: Array,
		upper: Dictionary) -> Node3D:
	var chunk := Node3D.new()
	chunk.name = "Chunk_%d_%d" % [c.x, c.y]
	_build_ground(chunk, c)
	# Soil, roads, water and free standing walls are many: each kind is one mesh (and one body) per chunk.
	_add_boxes(chunk, "Soil", _slabs(plan["soil"], 0.015), world._mat(SOIL_COLOR))  # under the roads
	_add_boxes(chunk, "Roads", _slabs(plan["roads"], 0.02), world._mat(ROAD_COLOR))
	_build_water(chunk, plan["water"], solid)
	var storeys: Array = []
	var view: Array = []  # the walls and doors that can fade (world.gd)
	for b in plan["buildings"]:
		_build_building(chunk, c, b, solid, weighted, rects, stairs, upper, storeys, view)
	chunk.set_meta("view", view)
	_build_walls(chunk, plan["walls"], solid)
	_add_boxes(chunk, "Posts", plan["posts"].map(func(p): return AABB(Vector3(p.x - POST.x * 0.5, 0.0, p.y - POST.z * 0.5), POST)),
		world._mat(FENCE_COLOR))
	var cids: Array = []
	for ct in plan["containers"]:
		var f: int = ct["floor"]
		if f == 0:
			_build_container(chunk, ct, solid)
		else:
			_build_container(_storey_at(storeys, f, ct["pos"], chunk), ct, _upper_of(upper, f)["solid"])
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


## Water: a flat blue slab per rect plus an invisible wall box so nobody walks in (swimming is out of scope).
func _build_water(chunk: Node3D, water: Array, solid: Array) -> void:
	if water.is_empty():
		return
	_add_boxes(chunk, "Water", _slabs(water, 0.04), world._mat(WATER_COLOR))
	var walls: Array = []
	for r in water:
		walls.append(AABB(Vector3(r.position.x, 0.0, r.position.y), Vector3(r.size.x, 3.0, r.size.y)))
		for x in range(r.position.x, r.end.x):
			for z in range(r.position.y, r.end.y):
				solid.append(Vector2i(x, z))
	_add_body(chunk, "WaterBody", walls)


## The free standing walls of a chunk are fences: lower than the walls of buildings, as one mesh and one body.
func _build_walls(chunk: Node3D, walls: Array, solid: Array) -> void:
	var boxes: Array = []
	for w in walls:
		var size := _wall_size(w[0], w[1])
		if size == Vector3.ZERO:
			continue
		var mid: Vector2 = Vector2(w[0] + w[1]) * 0.5
		size.y = FENCE_H
		boxes.append(AABB(Vector3(mid.x, FENCE_H * 0.5, mid.y) - size * 0.5, size))
		solid.append_array(GEOM.segment_cells(w[0], w[1]))
	if boxes.is_empty():
		return
	_add_boxes(chunk, "Walls", boxes, world._mat(FENCE_COLOR))
	_add_body(chunk, "WallBody", boxes).add_to_group("barriers")


## The boxes of flat slabs on the ground, one per rect, `height` thick.
static func _slabs(rects: Array, height: float) -> Array:
	return rects.map(func(r): return AABB(Vector3(r.position.x, 0.0, r.position.y), Vector3(r.size.x, height, r.size.y)))


## One mesh made of `boxes` (AABB, world meters), in one material.
func _add_boxes(parent: Node3D, node_name: String, boxes: Array, mat: Material) -> void:
	if boxes.is_empty():
		return
	if _cube.is_empty():
		_cube = BoxMesh.new().get_mesh_arrays()
	var unit: PackedVector3Array = _cube[Mesh.ARRAY_VERTEX]
	var unit_normals: PackedVector3Array = _cube[Mesh.ARRAY_NORMAL]
	var unit_indices: PackedInt32Array = _cube[Mesh.ARRAY_INDEX]
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for box in boxes:
		var first := verts.size()
		var mid: Vector3 = box.get_center()
		var size: Vector3 = box.size
		for v in unit:
			verts.append(mid + v * size)
		normals.append_array(unit_normals)
		for i in unit_indices:
			indices.append(first + i)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var m := MeshInstance3D.new()
	m.name = node_name
	m.mesh = mesh
	m.material_override = mat
	parent.add_child(m)


## One static body with a box shape for each of `boxes` (AABB, world meters).
func _add_body(parent: Node3D, node_name: String, boxes: Array) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	for box in boxes:
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = box.size
		col.shape = shape
		col.position = box.get_center()
		body.add_child(col)
	parent.add_child(body)
	return body


## A flat box over `r`, from height y to y + height.
func _add_box(parent: Node3D, r: Rect2, y: float, height: float, color: Color) -> void:
	var m := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(r.size.x, height, r.size.y)
	m.mesh = box
	m.material_override = world._mat(color)
	m.position = Vector3(r.position.x + r.size.x * 0.5, y + height * 0.5, r.position.y + r.size.y * 0.5)
	parent.add_child(m)


func _add_floor(parent: Node3D, r: Rect2i, color: Color, y: float = 0.0) -> void:
	_add_box(parent, Rect2(r), y, 0.06, color)


## Straight wall from integer point a to b (horizontal or vertical), standing at height y. Marks its grid cells solid.
func _seg(parent: Node3D, a: Vector2i, b: Vector2i, solid: Array, y: float = 0.0) -> Node3D:
	var size := _wall_size(a, b)
	if size == Vector3.ZERO:
		return null
	var w = world.WALL_SCRIPT.new()
	w.size = size
	var mid := Vector2(a + b) * 0.5
	w.position = Vector3(mid.x, y + world.WALL_H * 0.5, mid.y)
	parent.add_child(w)
	solid.append_array(GEOM.segment_cells(a, b))
	return w


## Lists a wall or door of a building on floor `f` in `view`; `size` is its box before any turn.
func _viewed(view: Array, node: Node3D, size: Vector3, f: int, full: Rect2i) -> void:
	if node == null:
		return
	var flat := Vector2(size.x, size.z)
	if not is_zero_approx(node.rotation.y):
		flat = Vector2(size.z, size.x)
	view.append({"node": node, "rect": Rect2(Vector2(node.position.x, node.position.z) - flat * 0.5, flat),
		"floor": f, "full": Rect2(full)})


## The size of the box of a wall from a to b, zero if it has no length.
func _wall_size(a: Vector2i, b: Vector2i) -> Vector3:
	var length := maxi(absi(b.x - a.x), absi(b.y - a.y))
	if length <= 0:
		return Vector3.ZERO
	if a.y == b.y:
		return Vector3(length + world.WALL_T, world.WALL_H, world.WALL_T)
	return Vector3(world.WALL_T, world.WALL_H, length + world.WALL_T)


## Each door gap is 2 m wide, centered on the door's pos.
func _build_building(chunk: Node3D, c: Vector2i, b: Dictionary, solid: Array, weighted: Array,
		rects: Array, stairs: Array, upper: Dictionary, storeys: Array, view: Array) -> void:
	var r: Rect2i = b["rect"]
	for room in b["rooms"]:
		_add_floor(chunk, room["rect"], world.ROOM_COLORS.get(room["type"], Color(0.3, 0.25, 0.2)))
	for seg in GEOM.wall_segments(b):
		var w := _seg(chunk, seg[0], seg[1], solid)
		if w != null:
			_viewed(view, w, w.size, 0, b["full"])

	for door in b["doors"]:
		var d := _build_door(chunk, door["id"], door["pos"], 0.0, door["side"] in ["w", "e"])
		_viewed(view, d, d.SIZE, 0, b["full"])
		weighted.append_array(GEOM.door_cells(door))

	var own := {}  # floor -> this building's storey node
	for u in b["upper"]:
		var f: int = u["floor"]
		if r.has_area() or not u["segments"].is_empty() or b["room_doors"].any(func(d): return d["floor"] == f):
			own[f] = _build_storey(chunk, b, u, upper, view)
			storeys.append(own[f])

	for door in b["room_doors"]:
		var f: int = door["floor"]
		var turned: bool = door["axis"] == "v"
		var d := _build_door(own.get(f, chunk), door["id"], door["pos"], f * GEOM.STOREY, turned)
		_viewed(view, d, d.SIZE, f, b["full"])
		var cells := GEOM.door_cells({"pos": door["pos"], "side": "w" if turned else "s"})
		(weighted if f == 0 else _upper_of(upper, f)["weighted"]).append_array(cells)

	var area := Rect2(Vector2(c * MAP.CHUNK), Vector2(MAP.CHUNK, MAP.CHUNK))
	for s in b["stairs"]:
		stairs.append(s.merged({"full": b["full"]}))  # path finding needs to know whose flight it is
		_build_steps(own.get(int(s["floor"]), chunk), s, area)

	# A wall-only piece of a large building has no floor here: no roof, light or indoor area.
	if r.has_area():
		_build_roof(chunk, r, b["full"], (b["storeys"] - 1) * GEOM.STOREY, rects)


func _build_door(parent: Node3D, id: String, pos: Vector2i, y: float, turned: bool) -> Node3D:
	var d = world.DOOR_SCRIPT.new()
	d.id = id
	d.position = Vector3(pos.x, y, pos.y)
	if turned:
		d.rotation.y = PI * 0.5
	parent.add_child(d)
	var info := BreakIn.door(world.door_state, world.door_barricade, GameState.world_seed, id)
	d.apply_state(info["open"], info["barricade"], true, info["locked"])
	return d


func _upper_of(upper: Dictionary, f: int) -> Dictionary:
	if not upper.has(f):
		upper[f] = {"open": [], "solid": [], "weighted": []}
	return upper[f]


## One upper storey of a building (piece): walls, floor slab and light under one node, which world.gd hides
## while the local player is in the building below it.
func _build_storey(chunk: Node3D, b: Dictionary, u: Dictionary, upper: Dictionary, view: Array) -> Node3D:
	var f: int = u["floor"]
	var y := f * GEOM.STOREY
	var r: Rect2i = b["rect"]
	var node := Node3D.new()
	node.name = "Storey_%s_%d" % [b["id"], f]
	node.set_meta("floor", f)
	node.set_meta("rect", Rect2(b["full"]).grow(0.3))
	node.add_to_group("storeys")
	chunk.add_child(node)
	var info := _upper_of(upper, f)
	for seg in u["segments"]:
		var w := _seg(node, seg[0], seg[1], info["solid"], y)
		if w != null:
			_viewed(view, w, w.size, f, b["full"])
	if r.has_area():
		info["open"].append(r)
		var holes: Array = b["stairs"].filter(func(s): return s["floor"] == f - 1).map(func(s): return s["rect"])
		for part in GEOM.slab_rects(r, holes):
			# Out to the outer face of the walls, else a groove shows round the storey.
			_add_box(node, _overhang(part, b["full"], world.WALL_T * 0.5), y - SLAB_T, SLAB_T, SLAB_COLOR)
		# The same strip under the wall beside a flight that lies on an outer wall.
		var full: Rect2i = b["full"]
		var t: float = world.WALL_T * 0.5
		for hole: Rect2i in holes:
			var a := Rect2(hole.intersection(r))
			if not a.has_area():
				continue
			var strips: Array = []
			if a.position.x == full.position.x:
				strips.append(Rect2(a.position.x - t, a.position.y, t, a.size.y))
			if a.end.x == full.end.x:
				strips.append(Rect2(a.end.x, a.position.y, t, a.size.y))
			if a.position.y == full.position.y:
				strips.append(Rect2(a.position.x, a.position.y - t, a.size.x, t))
			if a.end.y == full.end.y:
				strips.append(Rect2(a.position.x, a.end.y, a.size.x, t))
			for strip in strips:
				_add_box(node, strip, y - SLAB_T, SLAB_T, SLAB_COLOR)
		for room in u["rooms"]:
			for part in GEOM.slab_rects(room["rect"], holes):
				_add_floor(node, part, world.ROOM_COLORS.get(room["type"], SLAB_COLOR), y)
		_add_light(node, r, y)
	return node


## The storey node on floor f that holds `pos`, else `fallback`.
func _storey_at(storeys: Array, f: int, pos: Vector2, fallback: Node3D) -> Node3D:
	for s in storeys:
		if s.get_meta("floor") == f and s.get_meta("rect").has_point(pos):
			return s
	return fallback


## `r` grown by `by` on the sides that are outer edges of the building `full`, so the pieces of a large building
## meet without overlapping.
static func _overhang(r: Rect2i, full: Rect2i, by: float) -> Rect2:
	var lo := Vector2(r.position)
	var hi := Vector2(r.end)
	if r.position.x == full.position.x:
		lo.x -= by
	if r.position.y == full.position.y:
		lo.y -= by
	if r.end.x == full.end.x:
		hi.x += by
	if r.end.y == full.end.y:
		hi.y += by
	return Rect2(lo, hi - lo)


## A flight as solid steps, only the part inside `area` (the chunk), so two pieces do not draw it twice.
## Each step tops out at the walking height at its middle, so feet never sink or float by more than half a riser.
func _build_steps(parent: Node3D, s: Dictionary, area: Rect2) -> void:
	var r := Rect2(s["rect"])
	var dir: String = s["dir"]
	var along_z := dir in ["n", "s"]
	var run := (r.size.y if along_z else r.size.x) / STEPS
	var inset: float = world.WALL_T * 0.5  # the side walls
	for i in STEPS:
		var k := STEPS - 1 - i if dir in ["n", "w"] else i  # place along the rect, from its min corner
		var step := Rect2(r.position.x + inset, r.position.y + k * run, r.size.x - inset * 2, run) if along_z \
			else Rect2(r.position.x + k * run, r.position.y + inset, run, r.size.y - inset * 2)
		step = step.intersection(area)
		if step.has_area():
			_add_box(parent, step, int(s["floor"]) * GEOM.STOREY, (i + 0.5) * GEOM.STOREY / STEPS, SLAB_COLOR.lightened(0.15))


## Roof (hidden while the local player is inside) and the ground floor light. `r` is the floor area in this chunk
## and `full` the whole building; they differ only for a piece of a large building. `top` is the height of the top
## storey's floor.
func _build_roof(chunk: Node3D, r: Rect2i, full: Rect2i, top: float, rects: Array) -> void:
	rects.append(Rect2(r))
	var over := _overhang(r, full, ROOF_OVERHANG)
	var mid := over.get_center()
	var roof := MeshInstance3D.new()
	var rbox := BoxMesh.new()
	rbox.size = Vector3(over.size.x, 0.2, over.size.y)
	roof.mesh = rbox
	roof.material_override = world._mat(Color(0.28, 0.2, 0.18))
	roof.position = Vector3(mid.x, top + world.WALL_H + 0.1, mid.y)
	roof.set_meta("rect", Rect2(full).grow(0.3))  # inside any piece hides the roofs of all of them
	roof.add_to_group("roofs")
	chunk.add_child(roof)
	_add_light(chunk, r, 0.0)


## An interior light over `r` on the floor at height y (world.gd turns it on when powered and dark).
func _add_light(parent: Node3D, r: Rect2i, y: float) -> void:
	var light := OmniLight3D.new()
	light.position = Vector3(r.position.x + r.size.x * 0.5, y + 2.0, r.position.y + r.size.y * 0.5)
	light.omni_range = maxf(r.size.x, r.size.y) * 0.9
	light.light_energy = 1.3
	light.light_color = Color(1.0, 0.9, 0.7)
	light.visible = false
	light.add_to_group("bldg_lights")
	parent.add_child(light)


func _build_container(parent: Node3D, ct: Dictionary, solid: Array) -> void:
	var node = world.CONTAINER_SCRIPT.new()
	node.id = ct["id"]
	node.kind = ct["kind"]
	node.table = ct["table"]
	var p: Vector2 = ct["pos"]
	world.container_meta[ct["id"]] = {"kind": ct["kind"], "table": ct["table"], "tags": ct.get("tags", []), "pos": p, "floor": int(ct["floor"])}
	node.position = Vector3(p.x, int(ct["floor"]) * GEOM.STOREY, p.y)
	if int(ct.get("turn", 0)) % 2 == 1:
		node.rotation.y = PI * 0.5  # it turned with its building
	parent.add_child(node)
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
