extends RefCounted
## Builds the nodes of one map chunk from its plan (see map_data.gd). Created by world.gd, which owns
## the shared materials, scripts and door state.

const BreakIn := preload("res://scripts/break_in.gd")
const Windows := preload("res://scripts/windows.gd")
const HighValue := preload("res://scripts/high_value.gd")
const Street := preload("res://scripts/street.gd")
const MAP := preload("res://scripts/map_data.gd")
const GEOM := preload("res://scripts/building_geometry.gd")
const Exterior := preload("res://scripts/exterior.gd")
const Ground := preload("res://scripts/ground.gd")
const MapEdge := preload("res://scripts/map_edge.gd")
const Grit := preload("res://scripts/grit.gd")
const HouseState := preload("res://scripts/house_state.gd")
const Mountain := preload("res://scripts/mountain.gd")
const OpenDecor := preload("res://scripts/open_decor.gd")
const WreckTrunk := preload("res://scripts/wreck_trunk.gd")
const STONE := Color("#9a917f")  # the ground floor of an ancestral house
const SLAB_T := 0.4  # an upper floor, its top at floor * GEOM.STOREY
const SLAB_COLOR := Color(0.3, 0.25, 0.2)  # stairs, and under floors with no room type
const FENCE_H := 1.2  # free standing walls: mesh and collision
const FENCE_T := 0.26  # the drawn thickness of a fence, under the WALL_T of a house wall
const FENCE_COLOR := Color(0.45, 0.47, 0.42)
const POST := Vector3(0.4, 1.6, 0.4)  # at each end of a gate; only drawn
const STEPS := 10  # per flight
const CONTAINERS_AT_ONCE := 12  # in one job
const HOME_KINDS := ["house", "shack", "rowhouse", "apartment", "farm"]
# finish: [colour, tile size in m (x, z), how far each row is shifted, how strong the stains are]
const FINISHES := {
	"living": [Color("#8a5f4a"), Vector2(0.5, 0.5), 0.0, 0.0],
	"planks": [Color("#7d6348"), Vector2(1.4, 0.2), 0.37, 0.0],
	"kitchen": [Color("#a39a86"), Vector2(0.4, 0.4), 0.0, 0.0],
	"bedroom": [Color("#6f7c86"), Vector2(0.6, 0.6), 0.0, 0.0],
	"bathroom": [Color("#b4c0c2"), Vector2(0.2, 0.2), 0.0, 0.0],
	"garage": [Color("#6c6b68"), Vector2.ZERO, 0.0, 1.0],
	"storage": [Color("#6c6b68"), Vector2.ZERO, 0.0, 1.0],
	# the living rooms of homes (house_state.gd)
	"terracotta": [Color("#a8503c"), Vector2(0.5, 0.5), 0.0, 0.0],
	"checker": [Color("#c9c2ae"), Vector2(0.6, 0.6), 0.0, 0.0],
	"bamboo": [Color("#b89a5c"), Vector2(2.4, 0.11), 0.43, 0.0],
	"narra": [Color("#6b452c"), Vector2(1.8, 0.24), 0.31, 0.0],
	"groundsheet": [Color("#4d5138"), Vector2.ZERO, 0.0, 1.0],  # in a tent
}
static var _floors := {}  # finish or colour -> ShaderMaterial

var world: Node
var _cube: Array  # the mesh arrays of a 1 m cube, scaled into every merged box
var _fed := {}  # ids of the homes that have their supper on a table already
var _ahead := {}  # chunk -> what draw_ahead() made of it on a worker thread, null while that runs. Guarded by _mutex
var _mutex := Mutex.new()


func _init(w_: Node) -> void:
	world = w_
	Windows.barred.clear()
	BreakIn.spared.clear()
	BreakIn.secured.clear()
	Ground.concrete = GameState.map_name in ["city", "suburb"] or world.map.theme == "mountain"
	Ground._plain = null  # made again with this map's roads


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for c in _ahead:
			_free_labels(_ahead[c])


## Starts to read and draw chunk `c` on a worker thread, unless that was done. ready() tells when begin() can have it.
func prepare(c: Vector2i) -> void:
	_mutex.lock()
	var known := _ahead.has(c)
	if not known:
		_ahead[c] = null
	_mutex.unlock()
	if known:
		return
	var map: RefCounted = world.map  # the world may be gone before the worker is done
	WorkerThreadPool.add_task(func():
		var made := draw_ahead(c, map.plan(c), map)
		_mutex.lock()
		var wanted: bool = _ahead.has(c) and _ahead[c] == null
		if wanted:
			_ahead[c] = made
		_mutex.unlock()
		if not wanted:
			_free_labels(made))


func ready(c: Vector2i) -> bool:
	_mutex.lock()
	var done: bool = _ahead.get(c) != null
	_mutex.unlock()
	return done


## Throws away what was prepared for chunks that are not in `wanted` any more.
func forget_all_but(wanted: Array) -> void:
	_mutex.lock()
	for c in _ahead.keys():
		if not wanted.has(c):
			_free_labels(_ahead[c])
			_ahead.erase(c)
	_mutex.unlock()


static func _free_labels(made: Variant) -> void:
	if made != null:
		for label: Node3D in made["street"]["labels"]:  # the words and the tents
			label.free()


## The slow part of a chunk that needs no scene: the masks of its ground and the shapes of its trees, yards, wrecks and
## street. Reads only the plan and the map, so that any thread may call it.
static func draw_ahead(c: Vector2i, plan: Dictionary, map: RefCounted) -> Dictionary:
	var area := Rect2(Vector2(c * MAP.CHUNK), Vector2(MAP.CHUNK, MAP.CHUNK))
	var layers := {"roads": [], "soil": [], "water": [], "trails": [], "tracks": [], "paddy": [], "forest": []}
	for x in range(-1, 2):
		for z in range(-1, 2):
			var cell := c + Vector2i(x, z)
			var near: Dictionary = map.ground_rects(cell)
			for key in ["roads", "soil", "water", "trails", "tracks", "paddy"]:
				layers[key].append_array(near[key])
			if near["forest"] > 0:
				layers["forest"].append([Rect2i(cell * MAP.CHUNK, Vector2i(MAP.CHUNK, MAP.CHUNK)), near["forest"]])
	# All the yard things of a chunk are one mesh, and all its trees another, which opens up over the player's building.
	var trees := Exterior.Shape.new()
	var outdoors := Exterior.Shape.new()
	var props := Exterior.yards(outdoors, plan, area)
	var zone_things: Dictionary = HighValue.build(outdoors, map.high_value, area)
	props.append_array(zone_things["solids"])
	for t in plan["trees"]:
		Exterior.tree(trees, t, plan["forest"] if plan["theme"] == "mountain" else -1)
	props.append_array(Exterior.ruin(outdoors, plan, area, props))
	var beyond: Array = []
	for off in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
		beyond.append_array(map.ground_rects(c + off)["roads"].map(func(r): return Rect2(r)))
	var here: String = map.zone_at((c.x + 0.5) * MAP.CHUNK, (c.y + 0.5) * MAP.CHUNK).get("id", "")
	var entrances: Array = [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN].filter(func(e):
		return map.zone_at((c.x + 0.5 + e.x) * MAP.CHUNK, (c.y + 0.5 + e.y) * MAP.CHUNK).get("id", "") != here)
	var things := Exterior.Shape.new()
	var street: Dictionary = Street.build(things, plan, area, props, beyond, entrances)
	props.append_array(street["solids"])
	street["labels"].append_array(zone_things["labels"])
	return {"masks": Ground.masks(c * MAP.CHUNK, MAP.CHUNK, layers), "trees": trees, "outdoors": outdoors, "things": things,
		"props": props, "street": street}


## Returns the chunk node. Fills `solid` (ground cells blocked for pathing), `weighted` (ground cells to avoid),
## `rects` (indoor areas), `stairs` (plan flights that touch this chunk) and `upper`
## ({floor: {open: [Rect2i] floor area, solid: [Vector2i], weighted: [Vector2i]}} for the floors above the ground).
func build(c: Vector2i, plan: Dictionary, solid: Array, weighted: Array, rects: Array, stairs: Array,
		upper: Dictionary) -> Node3D:
	var work := begin(c, plan, solid, weighted, rects, stairs, upper)
	for job: Callable in work["jobs"]:
		job.call()
	return work["chunk"]


## The same in parts, so that world.gd can spread a chunk over frames: {chunk, jobs: [Callable]}. The chunk is whole,
## and its arrays filled, when every job has run in order. Takes what prepare() made, else makes it now.
func begin(c: Vector2i, plan: Dictionary, solid: Array, weighted: Array, rects: Array, stairs: Array,
		upper: Dictionary) -> Dictionary:
	_mutex.lock()
	var made: Variant = _ahead.get(c)
	if made != null:
		_ahead.erase(c)
	_mutex.unlock()
	if made == null:
		made = draw_ahead(c, plan, world.map)
	var chunk := Node3D.new()
	chunk.name = "Chunk_%d_%d" % [c.x, c.y]
	var storeys: Array = []
	var view: Array = []  # the walls and doors that can fade (world.gd)
	var cids: Array = []
	chunk.set_meta("view", view)
	chunk.set_meta("container_ids", cids)
	var jobs: Array = [_build_ground.bind(chunk, c, made["masks"]),
		# Water and free standing walls are many: each kind is one mesh (and one body) per chunk.
		_build_water.bind(chunk, plan["water"], solid)]
	for b in plan["buildings"]:
		jobs.append(_build_building.bind(chunk, c, b, solid, weighted, rects, stairs, upper, storeys, view))
	jobs.append(_build_fences.bind(chunk, plan, solid))
	for i in range(0, plan["containers"].size(), CONTAINERS_AT_ONCE):
		jobs.append(_build_containers.bind(chunk, plan, plan["containers"].slice(i, i + CONTAINERS_AT_ONCE), solid, upper,
			storeys, cids))
	jobs.append(_build_growth.bind(chunk, c, plan, solid, made))
	jobs.append(_build_props.bind(chunk, made["props"], solid))
	jobs.append(_build_street.bind(chunk, c, solid, cids, made))
	for label: Node3D in made["street"]["labels"]:  # the words and the tents
		chunk.add_child(label)
	return {"chunk": chunk, "jobs": jobs}


func _build_fences(chunk: Node3D, plan: Dictionary, solid: Array) -> void:
	_build_walls(chunk, plan["walls"], plan["buildings"], solid)
	_add_boxes(chunk, "Posts", plan["posts"].map(func(p): return AABB(Vector3(p.x - POST.x * 0.5, 0.0, p.y - POST.z * 0.5), POST)),
		world._mat(FENCE_COLOR))


func _build_containers(chunk: Node3D, plan: Dictionary, some: Array, solid: Array, upper: Dictionary, storeys: Array,
		cids: Array) -> void:
	for ct in some:
		var f: int = ct["floor"]
		if f == 0:
			_build_container(chunk, ct, solid, plan["buildings"])
		else:
			_build_container(_storey_at(storeys, f, ct["pos"], chunk), ct, _upper_of(upper, f)["solid"], plan["buildings"])
		cids.append(ct["id"])


## Trees, and what the mountains add.
func _build_growth(chunk: Node3D, c: Vector2i, plan: Dictionary, solid: Array, made: Dictionary) -> void:
	_build_trees(chunk, plan["trees"], solid)
	Mountain.build(chunk, plan, Rect2(Vector2(c * MAP.CHUNK), Vector2(MAP.CHUNK, MAP.CHUNK)), solid, made["outdoors"])
	chunk.add_child(made["trees"].node("Trees", Exterior.tree_material()))
	chunk.add_child(made["outdoors"].node("Outdoors"))


func _build_street(chunk: Node3D, c: Vector2i, solid: Array, cids: Array, made: Dictionary) -> void:
	for p in made["props"]:
		if p.get("wreck", false):  # its trunk can be searched
			chunk.add_child(WreckTrunk.make(p))
	var things: Exterior.Shape = made["things"]
	if not things.verts.is_empty():
		chunk.add_child(things.node("Street", Grit.street_material()))
	var street: Dictionary = made["street"]
	var glow: MeshInstance3D = Street.glow(street["lamps"])
	if glow != null:
		chunk.add_child(glow)
	for cart in street["carts"]:
		_build_cart(chunk, cart, solid, cids)
	MapEdge.build(chunk, world.map, c)


## The solid things drawn by Exterior (wrecks, yard things, rubbish): one body per chunk, and their cells blocked for
## pathing.
func _build_props(chunk: Node3D, props: Array, solid: Array) -> void:
	if props.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = "PropBody"
	for p in props:
		var size: Vector3 = p["size"]
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		col.position = Vector3(p["at"].x, size.y * 0.5, p["at"].y)
		col.rotation.y = p["yaw"]
		body.add_child(col)
		# Sample the box, a little in from its sides, closer than a cell apart.
		var along := Vector2.from_angle(-p["yaw"])
		var half := Vector2(size.x, size.z) * 0.5
		half -= half.min(Vector2(0.35, 0.35))
		var steps := Vector2i((half * 2.0 / 0.55 - Vector2(0.01, 0.01)).ceil()).max(Vector2i.ZERO)
		for i in steps.x + 1:
			for j in steps.y + 1:
				var u := lerpf(-half.x, half.x, float(i) / maxi(steps.x, 1))
				var v := lerpf(-half.y, half.y, float(j) / maxi(steps.y, 1))
				var cell := Vector2i((p["at"] + along * u + along.orthogonal() * v).floor())
				if not solid.has(cell):
					solid.append(cell)
	chunk.add_child(body)


func _build_ground(chunk: Node3D, c: Vector2i, masks: Array[Image]) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(MAP.CHUNK, MAP.CHUNK)
	var m := MeshInstance3D.new()
	m.mesh = plane
	m.material_override = Ground.painted(c * MAP.CHUNK, MAP.CHUNK, masks)
	m.position = Vector3((c.x + 0.5) * MAP.CHUNK, 0.0, (c.y + 0.5) * MAP.CHUNK)
	chunk.add_child(m)


## Water: painted on the ground (ground.gd); here an invisible wall box so nobody walks in (swimming is out of scope).
func _build_water(chunk: Node3D, water: Array, solid: Array) -> void:
	if water.is_empty():
		return
	var walls: Array = []
	for r in water:
		walls.append(AABB(Vector3(r.position.x, 0.0, r.position.y), Vector3(r.size.x, 3.0, r.size.y)))
		for x in range(r.position.x, r.end.x):
			for z in range(r.position.y, r.end.y):
				solid.append(Vector2i(x, z))
	_add_body(chunk, "WaterBody", walls).add_to_group("see_through")


## The free standing walls of a chunk are fences: lower than the walls of buildings, as one mesh and one body. The
## mesh is a little thinner than a house wall, and is not drawn where it runs along one: two faces in one place flicker.
func _build_walls(chunk: Node3D, walls: Array, buildings: Array, solid: Array) -> void:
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
	var house: Array = []
	for b in buildings:
		house.append_array(GEOM.wall_segments(b))
	var drawn: Array = GEOM.trim_segments(walls, house).map(func(w):
		var length := Vector2(w[1] - w[0]).length()
		var size := Vector3(length + FENCE_T, FENCE_H, FENCE_T) if w[0].y == w[1].y \
			else Vector3(FENCE_T, FENCE_H, length + FENCE_T)
		var mid: Vector2 = Vector2(w[0] + w[1]) * 0.5
		return AABB(Vector3(mid.x, FENCE_H * 0.5, mid.y) - size * 0.5, size))
	_add_boxes(chunk, "Walls", drawn, world._mat(FENCE_COLOR))
	_add_body(chunk, "WallBody", boxes).add_to_group("barriers")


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


## The floor of a room of type `type` in a building of kind `kind`, finished by what the room is for.
func _add_floor(parent: Node3D, r: Rect2i, type: String, kind: String, upstairs: bool, y: float = 0.0,
		full: Rect2i = Rect2i(), scheme: Dictionary = {}) -> void:
	var finish := type
	if type in ["living", "hall"]:
		if type != "hall" or kind in HOME_KINDS:
			finish = "planks" if upstairs or kind in ["shack", "shed"] else "living"
			finish = scheme.get("floor", finish)
	# A side on a chunk border inside the building is no wall: the room goes on in the next piece.
	var open := [r.position.x % MAP.CHUNK == 0 and r.position.x > full.position.x,
		r.position.y % MAP.CHUNK == 0 and r.position.y > full.position.y,
		r.end.x % MAP.CHUNK == 0 and r.end.x < full.end.x, r.end.y % MAP.CHUNK == 0 and r.end.y < full.end.y]
	var m := MeshInstance3D.new()
	m.mesh = Grit.floor_mesh(Vector2(r.size), open)
	m.material_override = _floor_mat(finish, world.ROOM_COLORS.get(type, SLAB_COLOR))
	m.position = Vector3(r.position.x + r.size.x * 0.5, y + 0.02, r.position.y + r.size.y * 0.5)
	parent.add_child(m)


## What shows how a home was left (house_state.gd), each thing where it belongs: looted, what was in a cupboard lies
## before it and a chair lies by the table; barricaded, blood before the sofa; mid-meal, supper is still on the table
## (container.gd). All of it is flat or drawn only and stops nobody.
func _leave(node: Node3D, b: Dictionary) -> void:
	if not world.map.playground.is_empty():  # the playtest world is kept clear
		return
	var state := HouseState.of(GameState.world_seed, b)
	var front: float = node.SIZES[node.kind].z * 0.5
	if state == HouseState.MID_MEAL:
		if node.kind in ["dining", "table"] and not _fed.has(b["id"]):
			_fed[b["id"]] = true
			node.left_meal = true
	elif state == HouseState.LOOTED:
		if node.kind in ["wardrobe", "cabinet", "cupboard", "shelf"]:
			_add_leaving(node, "litter", absi(node.id.hash()) % 3, Vector3(0.0, 0.0, front + 0.35))
		elif node.kind == "dining":
			var chair := _add_leaving(node, "monobloc", absi(node.id.hash()) % 3, Vector3(0.75, 0.25, front - 0.1))
			chair.rotation = Vector3(-PI * 0.5, 0.6, 0.0)
	elif state == HouseState.BARRICADED and node.kind == "sofa":
		_add_leaving(node, "blood", 0, Vector3(0.2, 0.0, front + 0.2))


func _add_leaving(parent: Node3D, part: String, variant: int, at: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = world.CONTAINER_SCRIPT.mesh_of(part, variant)
	m.material_override = Grit.furniture_material()
	m.position = at
	parent.add_child(m)
	return m


## The posts a bahay kubo stands on: at its corners and the middles of its sides.
func _add_stilts(parent: Node3D, full: Rect2i, area: Rect2) -> void:
	var f := Rect2(full)
	var boxes: Array = []
	for x: float in [f.position.x + 0.15, f.get_center().x, f.end.x - 0.15]:
		for z: float in [f.position.y + 0.15, f.get_center().y, f.end.y - 0.15]:
			var mid := Vector2(x, z).is_equal_approx(f.get_center())
			if not mid and area.has_point(Vector2(x, z)):
				boxes.append(AABB(Vector3(x - 0.11, 0.0, z - 0.11), Vector3(0.22, GEOM.STOREY - SLAB_T, 0.22)))
	if not boxes.is_empty():
		var posts := Exterior.Shape.new()
		posts.edges = true  # worn and stained, as the furniture is
		for p: AABB in boxes:
			posts.box(Rect2(p.position.x, p.position.z, p.size.x, p.size.z), p.position.y, p.end.y, Color("#5e3a22"))
		var mesh := posts.node("Stilts")
		mesh.material_override = Grit.furniture_material()
		parent.add_child(mesh)
		_add_body(parent, "StiltBody", boxes).add_to_group("see_through")


## The posts, rails and trade things of a mountain building (scripts/open_decor.gd).
func _add_decor(parent: Node3D, b: Dictionary, area: Rect2, solid: Array) -> void:
	var made := OpenDecor.build(b, area)
	if not made["shape"].verts.is_empty():
		var mesh: MeshInstance3D = made["shape"].node("Decor")
		mesh.material_override = Grit.furniture_material()
		parent.add_child(mesh)
	if not made["boxes"].is_empty():
		_add_body(parent, "DecorBody", made["boxes"]).add_to_group("see_through")
	solid.append_array(made["cells"])


## The painted basketball court of a covered court, with a hoop at each end. Only drawn.
func _add_court(parent: Node3D, room: Rect2) -> void:
	var s := Exterior.Shape.new()
	var court := room.grow(-1.6)
	var along_x := court.size.x >= court.size.y
	var paint := Color(0.16, 0.36, 0.42)
	var white := Color(0.9, 0.9, 0.85)
	s.box(court, 0.02, 0.03, paint)
	var mid := court.get_center()
	var long := court.size.x if along_x else court.size.y
	var wide := court.size.y if along_x else court.size.x
	# A rect given as (along the court, across it) from its middle.
	var at := func(u: float, v: float, du: float, dv: float) -> Rect2:
		return Rect2(mid + (Vector2(u, v) if along_x else Vector2(v, u)), Vector2(du, dv) if along_x else Vector2(dv, du))
	for v: float in [-wide * 0.5, wide * 0.5 - 0.12]:
		s.box(at.call(-long * 0.5, v, long, 0.12), 0.03, 0.04, white)
	for u: float in [-long * 0.5, -0.06, long * 0.5 - 0.12]:
		s.box(at.call(u, -wide * 0.5, 0.12, wide), 0.03, 0.04, white)
	s.box(at.call(-1.2, -1.2, 2.4, 2.4), 0.031, 0.039, Color(0.75, 0.3, 0.2))
	for end: float in [-1.0, 1.0]:
		var back: float = end * (long * 0.5 + 0.5)
		s.box(at.call(minf(back - end * 3.6, back), -1.8, 3.6, 3.6), 0.03, 0.035, Color(0.75, 0.3, 0.2))  # the key
		s.box(at.call(back - 0.08, -0.08, 0.16, 0.16), 0.0, 2.7, Color(0.3, 0.3, 0.32))
		s.box(at.call(back - end * 0.2 - 0.05, -0.9, 0.1, 1.8), 2.3, 3.3, white)
		s.box(at.call(minf(back - end * 0.75, back - end * 0.2), -0.25, 0.55, 0.5), 2.55, 2.62, Color(0.9, 0.4, 0.1))
	parent.add_child(s.node("Court"))


## `plain` is the colour of a room with no finish of its own.
static func _floor_mat(finish: String, plain: Color) -> ShaderMaterial:
	var key: Variant = finish if FINISHES.has(finish) else plain
	if not _floors.has(key):
		var f: Array = FINISHES.get(finish, [plain, Vector2.ZERO, 0.0, 0.5])
		_floors[key] = Grit.floor_material(f[0], f[1], f[2], f[3])
	return _floors[key]


## Straight wall from integer point a to b (horizontal or vertical), standing at height y. Marks its grid cells solid.
## A wall on the outside of `b_` gets the building's colour and windows.
func _seg(parent: Node3D, a: Vector2i, b: Vector2i, solid: Array, b_: Dictionary, y: float = 0.0) -> Node3D:
	var size := _wall_size(a, b)
	if size == Vector3.ZERO:
		return null
	var w = world.WALL_SCRIPT.new()
	w.size = size
	var full: Rect2i = b_["full"]
	var outer := a.x == b.x and (a.x == full.position.x or a.x == full.end.x) \
		or a.y == b.y and (a.y == full.position.y or a.y == full.end.y)
	if outer:
		if a.x == b.x:
			w.outward = Vector2(-1 if a.x == full.position.x else 1, 0)
		else:
			w.outward = Vector2(0, -1 if a.y == full.position.y else 1)
		w.color = Exterior.wall_color(b_)
		w.windows = HouseState.has_windows(b_, size)
	var scheme := HouseState.scheme(b_)
	if not scheme.is_empty():
		w.inside = scheme["wall"]
		w.style = 1  # jalousies
	if b_.get("look", "") == "ancestral_house":
		w.style = 2 if y > 0.0 else 0  # capiz above, stone below
		if outer and y == 0.0:
			w.color = STONE
	var mid := Vector2(a + b) * 0.5
	w.position = Vector3(mid.x, y + world.WALL_H * 0.5, mid.y)
	if w.windows and HouseState.of(GameState.world_seed, b_) == HouseState.BARRICADED:
		for spot in Windows.spots(w.position, size):
			Windows.barred[Windows.id_of(spot, GEOM.floor_of(y + 0.1))] = true
	if w.windows:
		w.set_states(world.window_looks(w.position, size))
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
	if b.has("high_value"):  # before way_in and the doors, which ask what state they are in
		for d in b["doors"]:
			BreakIn.secured[BreakIn.building_of(d["id"])] = true
	var way := HouseState.way_in(GameState.world_seed, b, MAP.CHUNK, world.WALL_T, world.WALL_H)
	if way != "":  # before its walls and doors, which ask what state they are in
		BreakIn.spared[way] = true
	for room in b["rooms"]:
		if b.get("look", "") != "bahay_kubo":  # a silong has the ground for a floor
			_add_floor(chunk, room["rect"], room["type"], b["kind"], false, 0.0, b["full"], HouseState.scheme(b))
		if b.get("look", "") == "covered_court" and room["type"] == "hall" and room["rect"].get_area() > 200 and r == b["full"]:
			_add_court(chunk, Rect2(room["rect"]))
	for seg in GEOM.wall_segments(b):
		var w := _seg(chunk, seg[0], seg[1], solid, b)
		if w != null:
			_viewed(view, w, w.size, 0, b["full"])

	for door in b["doors"]:
		var d := _build_door(chunk, door["id"], door["pos"], 0.0, door["side"] in ["w", "e"], {}, door["side"])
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
		var d := _build_door(own.get(f, chunk), door["id"], door["pos"], f * GEOM.STOREY, turned, door)
		_viewed(view, d, d.SIZE, f, b["full"])
		var cells := GEOM.door_cells({"pos": door["pos"], "side": "w" if turned else "s"})
		(weighted if f == 0 else _upper_of(upper, f)["weighted"]).append_array(cells)

	var area := Rect2(Vector2(c * MAP.CHUNK), Vector2(MAP.CHUNK, MAP.CHUNK))
	if b.get("look", "") == "bahay_kubo":
		_add_stilts(chunk, b["full"], area)
	if b.get("look", "") in OpenDecor.LOOKS:
		_add_decor(chunk, b, area, solid)
	for s in b["stairs"]:
		stairs.append(s.merged({"full": b["full"]}))  # path finding needs to know whose flight it is
		_build_steps(own.get(int(s["floor"]), chunk), s, area)

	# A wall-only piece of a large building has no floor here: no roof, light or indoor area.
	if r.has_area():
		_build_roof(chunk, b, (b["storeys"] - 1) * GEOM.STOREY, rects)


## `inner` is the room door's entry, empty for an outer door, whose wall is on `side`.
func _build_door(parent: Node3D, id: String, pos: Vector2i, y: float, turned: bool, inner: Dictionary = {},
		side: String = "") -> Node3D:
	var d = world.DOOR_SCRIPT.new()
	d.id = id
	if side != "":  # an outer door swings out of the building; its own +z is south, or east once turned
		d.outward = 1.0 if side in ["s", "e"] else -1.0
	if not inner.is_empty():
		d.inner = true
		if inner["swing"] != "":  # its own +z is south, or east once turned; its own +x is east, or north
			d.outward = 1.0 if inner["swing"] == ("e" if turned else "s") else -1.0
			d.hinge = 1.0 if inner["hinge"] == ("n" if turned else "e") else -1.0
	d.position = Vector3(pos.x, y, pos.y)
	if turned:
		d.rotation.y = PI * 0.5
	parent.add_child(d)
	var info := BreakIn.door(world.door_state, world.door_barricade, GameState.world_seed, id, world.door_locks)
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
	var slab := Exterior.wall_color(b).darkened(0.3)
	for seg in u["segments"]:
		var w := _seg(node, seg[0], seg[1], info["solid"], b, y)
		if w != null:
			_viewed(view, w, w.size, f, b["full"])
	if r.has_area():
		info["open"].append(r)
		var holes: Array = b["stairs"].filter(func(s): return s["floor"] == f - 1).map(func(s): return s["rect"])
		for part in GEOM.slab_rects(r, holes):
			# Out to the outer face of the walls, else a groove shows round the storey.
			_add_box(node, _overhang(part, b["full"], world.WALL_T * 0.5), y - SLAB_T, SLAB_T, slab)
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
				_add_box(node, strip, y - SLAB_T, SLAB_T, slab)
		for room in u["rooms"]:
			for part in GEOM.slab_rects(room["rect"], holes):
				_add_floor(node, part, room["type"], b["kind"], true, y, b["full"], HouseState.scheme(b))
		_add_light(node, r, y, b["full"])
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


## Roof (hidden while the local player is inside) and the ground floor light. b["rect"] is the floor area in this
## chunk and b["full"] the whole building; they differ only for a piece of a large building. `top` is the height of
## the top storey's floor.
func _build_roof(chunk: Node3D, b: Dictionary, top: float, rects: Array) -> void:
	var r: Rect2i = b["rect"]
	rects.append(Rect2(r))
	var roof := Exterior.roof(b, r, top)
	roof.set_meta("rect", Rect2(b["full"]).grow(0.3))  # inside any piece hides the roofs of all of them
	roof.add_to_group("roofs")
	chunk.add_child(roof)
	_add_light(chunk, r, 0.0, b["full"])


## An interior light over `r` on the floor at height y (world.gd turns it on when powered and dark). `full` is the
## whole building, which tells the lights of one building from another's.
func _add_light(parent: Node3D, r: Rect2i, y: float, full: Rect2i) -> void:
	var light := OmniLight3D.new()
	light.set_meta("full", Rect2(full))
	light.position = Vector3(r.position.x + r.size.x * 0.5, y + 2.0, r.position.y + r.size.y * 0.5)
	light.omni_range = maxf(r.size.x, r.size.y) * 0.9
	light.light_energy = 1.3
	light.light_color = Color(1.0, 0.9, 0.7)
	light.visible = false
	light.add_to_group("bldg_lights")
	parent.add_child(light)


func _build_container(parent: Node3D, ct: Dictionary, solid: Array, buildings: Array) -> void:
	var node = world.CONTAINER_SCRIPT.new()
	node.id = ct["id"]
	node.kind = ct["kind"]
	node.table = ct["table"]
	node.camp = ct.get("camp", false)
	node.rug = int(ct.get("rug", 0)) != 0
	var pose: Dictionary = world.CONTAINER_SCRIPT.pose(ct)
	var slide := float(ct.get("slide", 0.0))
	if slide != 0.0:  # in a corner: what stands beside the piece goes on the other side
		var along := Vector2(slide, 0.0) if ct["back"] in ["n", "s"] else Vector2(0.0, slide)
		node.out = -signf(along.rotated(pose["yaw"]).x)
	var p: Vector2 = pose["pos"]
	node.on_outer_wall = _on_far_outer_wall(ct, pose, buildings)
	world.container_meta[ct["id"]] = {"kind": ct["kind"], "table": ct["table"], "tags": ct.get("tags", []), "stock": ct.get("stock", []), "pos": p, "floor": int(ct["floor"])}
	node.position = Vector3(p.x, int(ct["floor"]) * GEOM.STOREY, p.y)
	node.rotation.y = pose["yaw"]
	for b in buildings:
		if Rect2(b["full"]).has_point(p) and HouseState.is_home(b):
			node.home = true
			_leave(node, b)
			break
	parent.add_child(node)
	var cell := Vector2i((ct["pos"] as Vector2).floor())
	solid.append(cell)
	if Vector2i(p.floor()) != cell:  # pushed to its wall, into the next cell
		solid.append(Vector2i(p.floor()))
	# a wide piece reaches into cells beside its own: one whose middle is on it, or all but, has no room to stand
	var covered := Rect2(p - pose["size"] * 0.5, pose["size"]).grow(0.2)
	for x in range(floori(covered.position.x), ceili(covered.end.x)):
		for z in range(floori(covered.position.y), ceili(covered.end.y)):
			if covered.has_point(Vector2(x + 0.5, z + 0.5)):
				solid.append(Vector2i(x, z))


## True if a piece's back is to the north or west outer wall of its building, which is never cut down around the
## player inside.
func _on_far_outer_wall(ct: Dictionary, pose: Dictionary, buildings: Array) -> bool:
	var back: String = ct.get("back", "")
	if not back in ["n", "w"]:
		return false
	var p: Vector2 = pose["pos"]
	var axis := 1 if back == "n" else 0
	var line := floorf(p[axis] - pose["size"][axis] * 0.5)  # the wall its back is on
	return buildings.any(func(b): return Rect2(b["full"]).has_point(p) and Rect2(b["full"]).position[axis] == line)


## A fishball cart is a small container. Its shape is part of the chunk's outdoor mesh (street.gd).
func _build_cart(chunk: Node3D, cart: Dictionary, solid: Array, cids: Array) -> void:
	var p: Vector2 = cart["at"]
	var node = world.CONTAINER_SCRIPT.new()
	node.id = "cart_%d_%d" % [floori(p.x), floori(p.y)]
	node.kind = "cart"
	node.table = "cart"
	node.position = Vector3(p.x, 0.0, p.y)
	node.rotation.y = cart["yaw"]
	chunk.add_child(node)
	world.container_meta[node.id] = {"kind": "cart", "table": "cart", "tags": [], "pos": p, "floor": 0}
	cids.append(node.id)  # the same array as the chunk's "container_ids"
	solid.append(Vector2i(floori(p.x), floori(p.y)))


## All the trunks of a chunk are one body: a forest chunk holds some forty.
func _build_trees(chunk: Node3D, trees: Array, solid: Array) -> void:
	chunk.set_meta("trees", trees)  # for world.under_tree
	if trees.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = "TreeBody"
	var shape := CylinderShape3D.new()
	shape.radius = 0.3
	shape.height = 2.0
	for p: Vector2 in trees:
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position = Vector3(p.x, 1.0, p.y)
		body.add_child(col)
		solid.append(Vector2i(floori(p.x), floori(p.y)))
	chunk.add_child(body)
