extends Node3D
## 3D world. Streams a seeded procedural town in chunks around all players, runs day/night light, weather,
## power and water, and holds host-authoritative world state (doors, containers, ground items, built
## objects, vehicles).
##
## Pattern for shared state: a client asks the host with an any_peer RPC, the host validates and updates
## its dictionary, then broadcasts the result with an authority RPC. Late joiners get a full copy in
## _receive_world. Units are meters; ground is the XZ plane.

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const ZOMBIE_SCENE := preload("res://scenes/zombie.tscn")
const WORLD_GEN := preload("res://scripts/world_gen.gd")
const WALL_SCRIPT := preload("res://scripts/wall.gd")
const DOOR_SCRIPT := preload("res://scripts/door.gd")
const CONTAINER_SCRIPT := preload("res://scripts/container.gd")
const GROUND_SCRIPT := preload("res://scripts/ground_item.gd")
const BUILT_SCRIPT := preload("res://scripts/built_object.gd")
const VEHICLE_SCRIPT := preload("res://scripts/vehicle.gd")

const WALL_T := 0.3
const WALL_H := 2.4
const DOOR_HP := 6
const WALL_HP := 20
const BARREL_HP := 8
const GENERATOR_HP := 12
const BARREL_MAX := 10.0
const GENERATOR_MAX_FUEL := 20.0
const GENERATOR_RANGE := 22.0
const AUTOSAVE_SECONDS := 60.0
const SPAWN_POINT := Vector3(3, 0, 3)

const ROOM_COLORS := {
	"kitchen": Color(0.45, 0.42, 0.38), "bedroom": Color(0.38, 0.3, 0.3), "living": Color(0.34, 0.28, 0.2),
	"bathroom": Color(0.4, 0.46, 0.5), "garage": Color(0.28, 0.28, 0.3), "store": Color(0.4, 0.4, 0.34),
}

@onready var entities: Node3D = $Entities

var chunks_root: Node3D
var dynamic_root: Node3D  # ground items, built objects, vehicles

# Shared world state. Host is authoritative; clients hold copies of doors/ground/built/vehicles.
var door_state := {}  # door id -> bool open
var door_barricade := {}  # door id -> int barricade hp
var door_hp := {}  # door id -> int (host only)
var container_state := {}  # container id -> Array of stacks (host only)
var ground := {}  # gid -> {id, count, dur, pos: Vector3}
var built := {}  # bid -> {type, pos: Vector3, rot: float, hp: int, extra: Dictionary}
var vehicle_state := {}  # vehicle id -> {pos: Vector3, rot: float, fuel: float, driver: int}
var saved_players := {}  # uid -> JSON-safe character data (host only)
var pending_restore: Dictionary = {}
var astar: AStarGrid2D  # host only

var _ready_peers := {}  # server: peer id -> true once that client's world scene is loaded
var _world_ready := false
var _chunks := {}  # Vector2i -> Node3D
var _ground_nodes := {}
var _built_nodes := {}
var _vehicle_nodes := {}
var _mat_cache := {}
var _next_id := 1
var _zombie_counter := 0
var _spawn_timer := 3.0
var _chunk_timer := 0.0
var _fx_timer := 0.0
var _tick_timer := 5.0
var _autosave_timer := AUTOSAVE_SECONDS
var _over_timer := 2.0
var _game_over_sent := false
var _sun: DirectionalLight3D
var _env: Environment
var _rain: CPUParticles3D


func _ready() -> void:
	chunks_root = Node3D.new()
	chunks_root.name = "Chunks"
	add_child(chunks_root)
	dynamic_root = Node3D.new()
	dynamic_root.name = "Dynamic"
	add_child(dynamic_root)

	_build_environment()
	_build_ground()
	Settings.changed.connect(_apply_settings)

	# Players and zombies are spawned by explicit messages (not MultiplayerSpawner): a client only gets
	# them once its world scene exists, however slow its connection or scene load was.
	if multiplayer.is_server():
		entities.child_exiting_tree.connect(_on_entity_exiting)

	multiplayer.server_disconnected.connect(_on_server_disconnected)
	if multiplayer.is_server():
		_init_host()
	else:
		_client_ready.rpc_id(1, Net.player_uid)


func _init_host() -> void:
	var data: Dictionary = Net.pending_load
	Net.pending_load = {}
	if data.is_empty():
		GameState.start_new(randi() % 900000 + 100000)
	else:
		_load_save(data)
	_init_vehicles()
	_setup_astar()
	_world_ready = true
	if not Net.dedicated:
		var mine: Dictionary = saved_players.get(Net.player_uid, {})
		if not mine.is_empty() and not mine.get("dead", false):
			pending_restore = mine
	multiplayer.peer_disconnected.connect(_remove_player)
	for gid in ground:
		_make_ground_node(gid)
	for bid in built:
		_make_built_node(bid)
	for vid in vehicle_state:
		_make_vehicle(vid)
	if not Net.dedicated:
		_spawn_player(1)


# ---------------------------------------------------------------- environment, weather

func _build_environment() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.5, 0.55, 0.6)
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = Settings.shadows  # costly on phones, so off by default; see Settings
	add_child(_sun)

	_rain = CPUParticles3D.new()
	_rain.amount = 350
	_rain.lifetime = 1.0
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(12, 0.2, 12)
	_rain.direction = Vector3(0, -1, 0)
	_rain.spread = 2.0
	_rain.initial_velocity_min = 16.0
	_rain.initial_velocity_max = 20.0
	_rain.gravity = Vector3.ZERO
	_rain.local_coords = false
	var drop := BoxMesh.new()
	drop.size = Vector3(0.02, 0.5, 0.02)
	var dmat := StandardMaterial3D.new()
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.albedo_color = Color(0.7, 0.8, 1.0, 0.45)
	drop.material = dmat
	_rain.mesh = drop
	_rain.emitting = false
	add_child(_rain)
	_update_lighting()


func _update_lighting() -> void:
	var dl := GameState.daylight()
	var bad := GameState.weather != "clear"
	if bad:
		dl *= 0.75
	_sun.light_energy = lerpf(0.05, 0.95, dl)
	_sun.rotation_degrees = Vector3(lerpf(-20.0, -58.0, dl), 35.0, 0.0)
	_env.ambient_light_energy = lerpf(0.2, 0.7, dl)
	_env.ambient_light_color = Color(0.35, 0.4, 0.6).lerp(Color(0.65, 0.68, 0.75), dl)
	_env.background_color = Color(0.02, 0.03, 0.06).lerp(Color(0.35, 0.5, 0.65), dl)
	_env.fog_density = 0.05 if GameState.weather == "fog" else (0.015 if GameState.weather == "rain" else 0.003)
	_env.fog_light_color = Color(0.1, 0.12, 0.16).lerp(Color(0.6, 0.65, 0.7), dl)


func _apply_settings() -> void:
	_sun.shadow_enabled = Settings.shadows


func _build_ground() -> void:
	# 2x2 checker texture, repeated, so camera motion is visible.
	var img := Image.create(2, 2, false, Image.FORMAT_RGB8)
	var a := Color(0.16, 0.2, 0.15)
	var b := Color(0.14, 0.18, 0.13)
	img.set_pixel(0, 0, a)
	img.set_pixel(1, 1, a)
	img.set_pixel(1, 0, b)
	img.set_pixel(0, 1, b)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.uv1_scale = Vector3(200, 200, 1)
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	var ground_mesh := MeshInstance3D.new()
	ground_mesh.mesh = plane
	ground_mesh.material_override = mat
	add_child(ground_mesh)


func _mat(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	if not _mat_cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		_mat_cache[key] = m
	return _mat_cache[key]


# ---------------------------------------------------------------- queries used by players and appliances

func is_indoors(pos: Vector3) -> bool:
	var p := Vector2(pos.x, pos.z)
	for chunk in _chunks.values():
		for r in chunk.get_meta("rects"):
			if r.has_point(p):
				return true
	return false


## Heat (degrees C) from campfires near pos.
func fire_heat(pos: Vector3) -> float:
	for f in get_tree().get_nodes_in_group("fires"):
		if f.global_position.distance_to(pos) < 5.0:
			return 12.0
	return 0.0


## True if the grid is up or a running generator is close enough.
func building_powered(pos: Vector3) -> bool:
	if GameState.grid_power():
		return true
	for bid in built:
		var b: Dictionary = built[bid]
		if b["type"] == "generator" and b["extra"].get("on", false):
			if Vector2(b["pos"].x - pos.x, b["pos"].z - pos.z).length() < GENERATOR_RANGE:
				return true
	return false


# ---------------------------------------------------------------- chunk streaming

func _update_chunks() -> void:
	var needed := {}
	var radius: int = Settings.load_radius()
	for p in get_tree().get_nodes_in_group("players"):
		var pc: Vector2i = WORLD_GEN.cell_of(p.position)
		for dx in range(-radius, radius + 1):
			for dz in range(-radius, radius + 1):
				var c := pc + Vector2i(dx, dz)
				if c.x < WORLD_GEN.TOWN_MIN - 1 or c.x > WORLD_GEN.TOWN_MAX + 1:
					continue
				if c.y < WORLD_GEN.TOWN_MIN - 1 or c.y > WORLD_GEN.TOWN_MAX + 1:
					continue
				needed[c] = true
	var loads := 0
	for c in needed:
		if not _chunks.has(c) and loads < 2:
			_load_chunk(c)
			loads += 1
	for c in _chunks.keys():
		if not needed.has(c):
			_unload_chunk(c)


func _load_chunk(c: Vector2i) -> void:
	var plan: Dictionary = WORLD_GEN.plan(GameState.world_seed, c)
	var chunk := Node3D.new()
	chunk.name = "Chunk_%d_%d" % [c.x, c.y]
	chunks_root.add_child(chunk)
	var solid: Array = []
	var weighted: Array = []
	var rects: Array = []
	if plan["road"]:
		_build_roads(chunk, c)
	for b in plan["buildings"]:
		_build_building(chunk, c, b, solid, weighted, rects)
	for ct in plan["containers"]:
		_build_container(chunk, ct, solid)
	for t in plan["trees"]:
		_build_tree(chunk, t, solid)
	chunk.set_meta("solid", solid)
	chunk.set_meta("weighted", weighted)
	chunk.set_meta("rects", rects)
	_set_cells(solid, true)
	_set_weights(weighted, 4.0)
	_chunks[c] = chunk


func _unload_chunk(c: Vector2i) -> void:
	var chunk: Node3D = _chunks[c]
	_set_cells(chunk.get_meta("solid"), false)
	_set_weights(chunk.get_meta("weighted"), 1.0)
	chunk.queue_free()
	_chunks.erase(c)


func _build_roads(chunk: Node3D, c: Vector2i) -> void:
	var ox := c.x * WORLD_GEN.CELL
	var oz := c.y * WORLD_GEN.CELL
	var cell := float(WORLD_GEN.CELL)
	var road := float(WORLD_GEN.ROAD)
	var asphalt := _mat(Color(0.12, 0.12, 0.13))
	var h := MeshInstance3D.new()
	var hbox := BoxMesh.new()
	hbox.size = Vector3(cell, 0.02, road)
	h.mesh = hbox
	h.material_override = asphalt
	h.position = Vector3(ox + cell * 0.5, 0.01, oz + road * 0.5)
	chunk.add_child(h)
	var v := MeshInstance3D.new()
	var vbox := BoxMesh.new()
	vbox.size = Vector3(road, 0.02, cell)
	v.mesh = vbox
	v.material_override = asphalt
	v.position = Vector3(ox + road * 0.5, 0.01, oz + cell * 0.5)
	chunk.add_child(v)


func _add_floor(chunk: Node3D, r: Rect2i, color: Color) -> void:
	var m := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(r.size.x, 0.06, r.size.y)
	m.mesh = box
	m.material_override = _mat(color)
	m.position = Vector3(r.position.x + r.size.x * 0.5, 0.03, r.position.y + r.size.y * 0.5)
	chunk.add_child(m)


## Straight wall from integer point a to b (horizontal or vertical). Marks its grid cells solid.
func _seg(chunk: Node3D, a: Vector2i, b: Vector2i, solid: Array) -> void:
	var length := maxi(absi(b.x - a.x), absi(b.y - a.y))
	if length <= 0:
		return
	var horizontal := a.y == b.y
	var w := WALL_SCRIPT.new()
	if horizontal:
		w.size = Vector3(length + WALL_T, WALL_H, WALL_T)
	else:
		w.size = Vector3(WALL_T, WALL_H, length + WALL_T)
	var mid := Vector2(a + b) * 0.5
	w.position = Vector3(mid.x, WALL_H * 0.5, mid.y)
	chunk.add_child(w)
	if horizontal:
		for x in range(mini(a.x, b.x), maxi(a.x, b.x)):
			solid.append(Vector2i(x, a.y))
	else:
		for z in range(mini(a.y, b.y), maxi(a.y, b.y)):
			solid.append(Vector2i(a.x, z))


## Door gap is 2 m wide, centered on x = door_x in the +z wall.
func _build_building(chunk: Node3D, c: Vector2i, b: Dictionary, solid: Array, weighted: Array,
		rects: Array) -> void:
	var r: Rect2i = b["rect"]
	var x0 := r.position.x
	var z0 := r.position.y
	var x1 := r.end.x
	var z1 := r.end.y
	var dx: int = b["door_x"]
	for room in b["rooms"]:
		_add_floor(chunk, room["rect"], ROOM_COLORS.get(room["type"], Color(0.3, 0.25, 0.2)))
	_seg(chunk, Vector2i(x0, z0), Vector2i(x1, z0), solid)
	_seg(chunk, Vector2i(x0, z0), Vector2i(x0, z1), solid)
	_seg(chunk, Vector2i(x1, z0), Vector2i(x1, z1), solid)
	_seg(chunk, Vector2i(x0, z1), Vector2i(dx - 1, z1), solid)
	_seg(chunk, Vector2i(dx + 1, z1), Vector2i(x1, z1), solid)
	var part: Dictionary = b["partition"]
	if not part.is_empty():
		var px: int = part["x"]
		var gz: int = part["gap_z"]
		_seg(chunk, Vector2i(px, z0), Vector2i(px, gz), solid)
		_seg(chunk, Vector2i(px, gz + 2), Vector2i(px, z1), solid)

	var d := DOOR_SCRIPT.new()
	d.id = "d_%d_%d" % [c.x, c.y]
	d.position = Vector3(dx, 0.0, z1)
	chunk.add_child(d)
	d.apply_state(door_state.get(d.id, false), door_barricade.get(d.id, 0), true)
	weighted.append(Vector2i(dx - 1, z1))
	weighted.append(Vector2i(dx, z1))

	# Roof (hidden while the local player is inside) and an interior light (on when powered and dark).
	var area := Rect2(x0, z0, r.size.x, r.size.y)
	rects.append(area)
	var roof := MeshInstance3D.new()
	var rbox := BoxMesh.new()
	rbox.size = Vector3(r.size.x + 0.8, 0.2, r.size.y + 0.8)
	roof.mesh = rbox
	roof.material_override = _mat(Color(0.28, 0.2, 0.18))
	roof.position = Vector3(x0 + r.size.x * 0.5, WALL_H + 0.1, z0 + r.size.y * 0.5)
	roof.set_meta("rect", area.grow(0.3))
	roof.add_to_group("roofs")
	chunk.add_child(roof)

	var light := OmniLight3D.new()
	light.position = Vector3(x0 + r.size.x * 0.5, 2.0, z0 + r.size.y * 0.5)
	light.omni_range = maxf(r.size.x, r.size.y) * 0.9
	light.light_energy = 1.3
	light.light_color = Color(1.0, 0.9, 0.7)
	light.visible = false
	light.add_to_group("bldg_lights")
	chunk.add_child(light)


func _build_container(chunk: Node3D, ct: Dictionary, solid: Array) -> void:
	var node := CONTAINER_SCRIPT.new()
	node.id = ct["id"]
	node.kind = ct["kind"]
	node.table = ct["table"]
	var p: Vector2 = ct["pos"]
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
	trunk.material_override = _mat(Color(0.35, 0.24, 0.14))
	trunk.position.y = 0.7
	body.add_child(trunk)
	var leaves := MeshInstance3D.new()
	var lm := CylinderMesh.new()
	lm.top_radius = 0.0
	lm.bottom_radius = 1.0
	lm.height = 2.4
	lm.radial_segments = 6
	leaves.mesh = lm
	leaves.material_override = _mat(Color(0.12, 0.3, 0.14))
	leaves.position.y = 2.4
	body.add_child(leaves)
	chunk.add_child(body)
	solid.append(Vector2i(floori(p.x), floori(p.y)))


func _update_roofs() -> void:
	var lp := local_player()
	var inside := Vector2.INF
	if lp:
		inside = Vector2(lp.position.x, lp.position.z)
	for roof in get_tree().get_nodes_in_group("roofs"):
		var r: Rect2 = roof.get_meta("rect")
		roof.visible = lp == null or not r.has_point(inside)


func _update_building_lights() -> void:
	var dark := GameState.daylight() < 0.55 or GameState.weather == "rain"
	for l in get_tree().get_nodes_in_group("bldg_lights"):
		l.visible = dark and building_powered(l.global_position)


# ---------------------------------------------------------------- zombie path grid (host only)

func _setup_astar() -> void:
	astar = AStarGrid2D.new()
	var lo := WORLD_GEN.TOWN_MIN * WORLD_GEN.CELL - 24
	var span := (WORLD_GEN.TOWN_MAX - WORLD_GEN.TOWN_MIN + 1) * WORLD_GEN.CELL + 48
	astar.region = Rect2i(lo, lo, span, span)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.update()


func _set_cells(cells: Array, solid: bool) -> void:
	if astar == null:
		return
	for c in cells:
		if astar.is_in_boundsv(c):
			astar.set_point_solid(c, solid)


func _set_weights(cells: Array, weight: float) -> void:
	if astar == null:
		return
	for c in cells:
		if astar.is_in_boundsv(c):
			astar.set_point_weight_scale(c, weight)


## Waypoints (cell centers) from `from` to `to`, excluding the start. Empty = no path, walk straight.
func find_path(from: Vector3, to: Vector3) -> Array:
	if astar == null:
		return []
	var a := Vector2i(floori(from.x), floori(from.z))
	var b := Vector2i(floori(to.x), floori(to.z))
	if not astar.is_in_boundsv(a) or not astar.is_in_boundsv(b):
		return []
	if astar.is_point_solid(a):
		var found := false
		for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if astar.is_in_boundsv(a + off) and not astar.is_point_solid(a + off):
				a += off
				found = true
				break
		if not found:
			return []
	var ids: Array[Vector2i] = astar.get_id_path(a, b, true)
	var out: Array = []
	for i in range(1, ids.size()):
		out.append(Vector3(ids[i].x + 0.5, 0.0, ids[i].y + 0.5))
	return out


# ---------------------------------------------------------------- join / spawn

func _sender() -> int:
	var id := multiplayer.get_remote_sender_id()
	return 1 if id == 0 else id


@rpc("any_peer", "reliable")
func _client_ready(uid: String) -> void:
	if not multiplayer.is_server():
		return
	var id := _sender()
	if not Net.is_verified(id):
		return
	Net.peer_uids[id] = uid
	_receive_world.rpc_id(id, GameState.world_seed, GameState.day, GameState.time,
		door_state, door_barricade, ground, built, vehicle_state)
	var saved: Dictionary = saved_players.get(uid, {})
	if not saved.is_empty() and not saved.get("dead", false):
		_restore_player.rpc_id(id, saved)
	for e in entities.get_children():
		_spawn_entity.rpc_id(id, str(e.get_meta("kind", "zombie")), str(e.name), e.position)
	_ready_peers[id] = true
	_spawn_player(id)


@rpc("authority", "reliable")
func _receive_world(wseed: int, day: int, time: float, doors: Dictionary, bars: Dictionary,
		gnd: Dictionary, blt: Dictionary, veh: Dictionary) -> void:
	GameState.start_new(wseed)
	GameState.day = day
	GameState.time = time
	door_state = doors
	door_barricade = bars
	ground = gnd
	built = blt
	vehicle_state = veh
	for gid in ground:
		_make_ground_node(gid)
	for bid in built:
		_make_built_node(bid)
	for vid in vehicle_state:
		_make_vehicle(vid)
	_world_ready = true


@rpc("authority", "reliable")
func _restore_player(data: Dictionary) -> void:
	pending_restore = data


func take_pending_restore() -> Dictionary:
	var d := pending_restore
	pending_restore = {}
	return d


func _spawn_player(id: int) -> void:
	var p := PLAYER_SCENE.instantiate()
	p.name = str(id)
	p.position = SPAWN_POINT + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
	p.set_meta("kind", "player")
	entities.add_child(p, true)
	_announce_entity(p, "player")


## Server: tell every ready client to create this entity.
func _announce_entity(node: Node3D, kind: String) -> void:
	for peer in _ready_peers:
		_spawn_entity.rpc_id(peer, kind, str(node.name), node.position)


func _on_entity_exiting(node: Node) -> void:
	if not multiplayer.has_multiplayer_peer():
		return
	for peer in _ready_peers:
		_despawn_entity.rpc_id(peer, str(node.name))


@rpc("authority", "reliable")
func _spawn_entity(kind: String, ename: String, pos: Vector3) -> void:
	if entities.has_node(ename):
		return
	var n: Node3D = (PLAYER_SCENE if kind == "player" else ZOMBIE_SCENE).instantiate()
	n.name = ename
	n.position = pos
	entities.add_child(n)


@rpc("authority", "reliable")
func _despawn_entity(ename: String) -> void:
	var n := entities.get_node_or_null(ename)
	if n:
		n.queue_free()


func _remove_player(id: int) -> void:
	_ready_peers.erase(id)
	for vid in vehicle_state:
		if int(vehicle_state[vid]["driver"]) == id and _vehicle_nodes.has(vid):
			var v: Node3D = _vehicle_nodes[vid]
			_apply_exit.rpc(vid, v.position, v.rotation.y, v.fuel)
	var p := entities.get_node_or_null(str(id))
	if p:
		p.queue_free()


func local_player() -> Node:
	return get_tree().get_first_node_in_group("local_player")


func spawn_pos() -> Vector3:
	return SPAWN_POINT + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))


@rpc("any_peer", "call_local", "unreliable")
func play_fx(sound: String, pos: Vector3) -> void:
	Sfx.play(sound, pos)


# ---------------------------------------------------------------- doors, bashing, noise

func _find_door(id: String) -> Node:
	for d in get_tree().get_nodes_in_group("doors"):
		if d.id == id:
			return d
	return null


@rpc("any_peer", "call_local", "reliable")
func request_door(id: String) -> void:
	if not multiplayer.is_server():
		return
	if door_barricade.get(id, 0) > 0:
		return
	var open_now: bool = not door_state.get(id, false)
	_apply_door.rpc(id, open_now, 0)
	var d := _find_door(id)
	if d:
		noise(d.global_position, 6.0)


@rpc("authority", "call_local", "reliable")
func _apply_door(id: String, open_now: bool, barricade: int) -> void:
	door_state[id] = open_now
	door_barricade[id] = barricade
	var d := _find_door(id)
	if d:
		d.apply_state(open_now, barricade)


@rpc("any_peer", "call_local", "reliable")
func request_barricade(id: String, hp: int) -> void:
	if multiplayer.is_server():
		_apply_door.rpc(id, false, clampi(hp, 1, 80))


## Host only. Called by zombies hitting a closed door or a built object.
func bash(target: String, dmg: int) -> void:
	if not multiplayer.is_server():
		return
	if target.begins_with("d:"):
		var id := target.substr(2)
		if door_state.get(id, false):
			return
		var bar: int = door_barricade.get(id, 0)
		if bar > 0:
			_apply_door.rpc(id, false, maxi(bar - dmg, 0))
		else:
			var hp: int = door_hp.get(id, DOOR_HP) - dmg
			if hp <= 0:
				door_hp[id] = DOOR_HP
				_apply_door.rpc(id, true, 0)
			else:
				door_hp[id] = hp
	elif target.begins_with("b:"):
		var bid := int(target.substr(2))
		if built.has(bid):
			built[bid]["hp"] = int(built[bid]["hp"]) - dmg
			if int(built[bid]["hp"]) <= 0:
				_remove_built.rpc(bid)


@rpc("any_peer", "call_local", "reliable")
func noise(pos: Vector3, radius: float) -> void:
	if not multiplayer.is_server():
		return
	for z in get_tree().get_nodes_in_group("zombies"):
		if z.position.distance_to(pos) < radius:
			z.hear(pos)


# ---------------------------------------------------------------- containers, items, water

@rpc("any_peer", "call_local", "reliable")
func open_container(cid: String, table: String) -> void:
	if not multiplayer.is_server():
		return
	if not container_state.has(cid):
		var rng := RandomNumberGenerator.new()
		rng.seed = absi(GameState.world_seed ^ cid.hash()) + 1
		var scarcity := clampf((GameState.day - 1) * 0.05, 0.0, 0.6)
		container_state[cid] = ItemDB.roll_loot(table, rng, scarcity)
	_show_container.rpc_id(_sender(), cid, container_state[cid])


@rpc("authority", "call_local", "reliable")
func _show_container(cid: String, contents: Array) -> void:
	var p := local_player()
	if p:
		p.hud.show_container(cid, contents)


@rpc("any_peer", "call_local", "reliable")
func take_from_container(cid: String, idx: int) -> void:
	if not multiplayer.is_server():
		return
	var arr: Array = container_state.get(cid, [])
	if idx < 0 or idx >= arr.size():
		return
	var s: Dictionary = arr[idx]
	arr.remove_at(idx)
	var who := _sender()
	_grant_loot.rpc_id(who, s["id"], s["count"], s["dur"])
	_show_container.rpc_id(who, cid, arr)


## Loot from a container: the survival skill gives 6% per level to find one extra of a stackable item.
@rpc("authority", "call_local", "reliable")
func _grant_loot(item_id: String, count: int, dur: int) -> void:
	var p := local_player()
	if p and int(ItemDB.info(item_id).get("stack", 1)) > 1 and randf() < 0.06 * p.skills.lvl("survival"):
		count += 1
		p.toast("Found an extra one")
	_grant(item_id, count, dur)


@rpc("authority", "call_local", "reliable")
func _grant(item_id: String, count: int, dur: int) -> void:
	var p := local_player()
	if p == null:
		return
	var added: int = p.inv.add(item_id, count, dur)
	Sfx.play("pickup")
	if added < count:
		p.toast("Too heavy, dropped some")
		request_drop.rpc_id(1, item_id, count - added, dur, p.position)
	else:
		p.toast("+%d %s" % [count, ItemDB.item_name(item_id)])


@rpc("authority", "call_local", "reliable")
func _toast(text: String) -> void:
	var p := local_player()
	if p:
		p.toast(text)


@rpc("any_peer", "call_local", "reliable")
func request_water() -> void:
	if not multiplayer.is_server():
		return
	if GameState.grid_water():
		_grant.rpc_id(_sender(), "water_bottle", 1, 0)
	else:
		_toast.rpc_id(_sender(), "The taps are dry. The water supply has failed.")


@rpc("any_peer", "call_local", "reliable")
func request_drop(item_id: String, count: int, dur: int, pos: Vector3) -> void:
	if not multiplayer.is_server():
		return
	var gid := _next_id
	_next_id += 1
	_apply_ground.rpc(gid, item_id, count, dur, Vector3(pos.x, 0.0, pos.z))


@rpc("authority", "call_local", "reliable")
func _apply_ground(gid: int, item_id: String, count: int, dur: int, pos: Vector3) -> void:
	ground[gid] = {"id": item_id, "count": count, "dur": dur, "pos": pos}
	_make_ground_node(gid)


func _make_ground_node(gid: int) -> void:
	if _ground_nodes.has(gid):
		return
	var g: Dictionary = ground[gid]
	var node := GROUND_SCRIPT.new()
	node.gid = gid
	node.item_id = g["id"]
	node.count = g["count"]
	node.position = g["pos"]
	dynamic_root.add_child(node)
	_ground_nodes[gid] = node


@rpc("any_peer", "call_local", "reliable")
func request_pickup(gid: int) -> void:
	if not multiplayer.is_server() or not ground.has(gid):
		return
	var g: Dictionary = ground[gid]
	_remove_ground.rpc(gid)
	_grant.rpc_id(_sender(), g["id"], g["count"], g["dur"])


@rpc("authority", "call_local", "reliable")
func _remove_ground(gid: int) -> void:
	ground.erase(gid)
	if _ground_nodes.has(gid):
		_ground_nodes[gid].queue_free()
		_ground_nodes.erase(gid)


# ---------------------------------------------------------------- built objects

func _built_cells(type: String, pos: Vector3, rot: float) -> Array:
	var fx := floori(pos.x)
	var fz := floori(pos.z)
	if type == "crop":
		return []
	if type != "wall":
		return [Vector2i(fx, fz)]
	if absf(sin(rot)) > 0.5:  # runs along z
		return [Vector2i(fx, fz - 1), Vector2i(fx, fz), Vector2i(fx, fz + 1)]
	return [Vector2i(fx - 1, fz), Vector2i(fx, fz), Vector2i(fx + 1, fz)]


@rpc("any_peer", "call_local", "reliable")
func request_place(type: String, pos: Vector3, rot: float, hp_bonus: int, extra: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var hp := 1
	match type:
		"wall":
			hp = WALL_HP + clampi(hp_bonus, 0, 60)
		"barrel":
			hp = BARREL_HP
		"generator":
			hp = GENERATOR_HP
		"campfire", "crop":
			hp = 1
		_:
			return
	var bid := _next_id
	_next_id += 1
	_apply_built.rpc(bid, type, pos, rot, hp, extra)


@rpc("authority", "call_local", "reliable")
func _apply_built(bid: int, type: String, pos: Vector3, rot: float, hp: int, extra: Dictionary) -> void:
	built[bid] = {"type": type, "pos": pos, "rot": rot, "hp": hp, "extra": extra}
	_make_built_node(bid)


@rpc("authority", "call_local", "reliable")
func _apply_extra(bid: int, extra: Dictionary) -> void:
	if built.has(bid):
		built[bid]["extra"] = extra


func _make_built_node(bid: int) -> void:
	if _built_nodes.has(bid):
		return
	var b: Dictionary = built[bid]
	var node := BUILT_SCRIPT.new()
	node.bid = bid
	node.type = b["type"]
	node.rot = b["rot"]
	node.position = b["pos"]
	dynamic_root.add_child(node)
	_built_nodes[bid] = node
	_set_cells(_built_cells(b["type"], b["pos"], b["rot"]), true)


@rpc("authority", "call_local", "reliable")
func _remove_built(bid: int) -> void:
	if built.has(bid):
		var b: Dictionary = built[bid]
		_set_cells(_built_cells(b["type"], b["pos"], b["rot"]), false)
	built.erase(bid)
	if _built_nodes.has(bid):
		_built_nodes[bid].queue_free()
		_built_nodes.erase(bid)


@rpc("any_peer", "call_local", "reliable")
func request_barrel(bid: int) -> void:
	if not multiplayer.is_server() or not built.has(bid):
		return
	var e: Dictionary = built[bid]["extra"]
	var n := int(float(e.get("water", 0.0)))
	if n <= 0:
		_toast.rpc_id(_sender(), "The barrel is empty. It fills slowly, faster in rain.")
		return
	e["water"] = float(e["water"]) - n
	_apply_extra.rpc(bid, e)
	_grant.rpc_id(_sender(), "water_bottle", n, 0)


@rpc("any_peer", "call_local", "reliable")
func request_gen(bid: int, refuel: bool) -> void:
	if not multiplayer.is_server() or not built.has(bid) or built[bid]["type"] != "generator":
		return
	var e: Dictionary = built[bid]["extra"]
	if refuel:
		e["fuel"] = minf(GENERATOR_MAX_FUEL, float(e.get("fuel", 0.0)) + 10.0)
	elif float(e.get("fuel", 0.0)) > 0.0:
		e["on"] = not bool(e.get("on", false))
		if e["on"]:
			noise(built[bid]["pos"], GENERATOR_RANGE)
	else:
		_toast.rpc_id(_sender(), "The generator is out of fuel")
	_apply_extra.rpc(bid, e)


@rpc("any_peer", "call_local", "reliable")
func request_harvest(bid: int, bonus: int) -> void:
	if not multiplayer.is_server() or not built.has(bid) or built[bid]["type"] != "crop":
		return
	var g0: float = float(built[bid]["extra"].get("g0", 0.0))
	if GameState.abs_hours() - g0 < BUILT_SCRIPT.GROW_HOURS:
		return
	_remove_built.rpc(bid)
	_grant.rpc_id(_sender(), "raw_potato", 2 + clampi(bonus, 0, 4), 0)
	_grant.rpc_id(_sender(), "seed_potato", 1, 0)


## Host-only slow tick: barrels fill, generators burn fuel and make noise.
func _world_tick() -> void:
	var raining := GameState.weather == "rain"
	for bid in built.keys():
		var b: Dictionary = built[bid]
		var e: Dictionary = b["extra"]
		if b["type"] == "barrel":
			var before := int(float(e.get("water", 0.0)))
			e["water"] = minf(BARREL_MAX, float(e.get("water", 0.0)) + 0.1 + (0.5 if raining else 0.0))
			if int(float(e["water"])) != before:
				_apply_extra.rpc(bid, e)
		elif b["type"] == "generator" and e.get("on", false):
			e["fuel"] = maxf(0.0, float(e.get("fuel", 0.0)) - 0.2)
			if float(e["fuel"]) <= 0.0:
				e["on"] = false
			_apply_extra.rpc(bid, e)
			noise(b["pos"], GENERATOR_RANGE)


# ---------------------------------------------------------------- vehicles

func _init_vehicles() -> void:
	for v in WORLD_GEN.vehicles(GameState.world_seed):
		if not vehicle_state.has(v["id"]):
			vehicle_state[v["id"]] = {"pos": v["pos"], "rot": v["rot"], "fuel": v["fuel"], "driver": 0}


func _make_vehicle(vid: String) -> void:
	if _vehicle_nodes.has(vid):
		return
	var st: Dictionary = vehicle_state[vid]
	var v := VEHICLE_SCRIPT.new()
	v.name = vid  # same node path on every peer, needed for replication
	v.id = vid
	v.fuel = st["fuel"]
	v.position = st["pos"]
	v.rotation.y = st["rot"]
	dynamic_root.add_child(v)
	if int(st["driver"]) != 0:
		v.set_driver(int(st["driver"]))
	_vehicle_nodes[vid] = v


@rpc("any_peer", "call_local", "reliable")
func request_enter(vid: String) -> void:
	if not multiplayer.is_server() or not vehicle_state.has(vid):
		return
	if int(vehicle_state[vid]["driver"]) != 0:
		return
	_apply_driver.rpc(vid, _sender())


@rpc("authority", "call_local", "reliable")
func _apply_driver(vid: String, peer: int) -> void:
	if not vehicle_state.has(vid):
		return
	vehicle_state[vid]["driver"] = peer
	var v: Node3D = _vehicle_nodes.get(vid)
	if v:
		v.set_driver(peer)
		if peer == multiplayer.get_unique_id():
			var p := local_player()
			if p:
				p.enter_vehicle(v)


@rpc("any_peer", "call_local", "reliable")
func request_exit(vid: String, pos: Vector3, rot: float, fuel: float) -> void:
	if not multiplayer.is_server() or not vehicle_state.has(vid):
		return
	if int(vehicle_state[vid]["driver"]) != _sender():
		return
	_apply_exit.rpc(vid, pos, rot, fuel)


@rpc("authority", "call_local", "reliable")
func _apply_exit(vid: String, pos: Vector3, rot: float, fuel: float) -> void:
	if not vehicle_state.has(vid):
		return
	var st: Dictionary = vehicle_state[vid]
	st["pos"] = pos
	st["rot"] = rot
	st["fuel"] = fuel
	st["driver"] = 0
	var v: Node3D = _vehicle_nodes.get(vid)
	if v:
		v.set_driver(0)
		v.position = pos
		v.rotation.y = rot
		v.fuel = fuel


@rpc("any_peer", "call_local", "reliable")
func request_refuel(vid: String) -> void:
	if not multiplayer.is_server() or not vehicle_state.has(vid):
		return
	_apply_fuel.rpc(vid, minf(VEHICLE_SCRIPT.MAX_FUEL, float(vehicle_state[vid]["fuel"]) + 15.0))


@rpc("authority", "call_local", "reliable")
func _apply_fuel(vid: String, fuel: float) -> void:
	if vehicle_state.has(vid):
		vehicle_state[vid]["fuel"] = fuel
	var v: Node3D = _vehicle_nodes.get(vid)
	if v:
		v.fuel = fuel


# ---------------------------------------------------------------- player state, saving

@rpc("any_peer", "call_local", "reliable")
func report_state(uid: String, data: Dictionary) -> void:
	if multiplayer.is_server():
		saved_players[uid] = data


func _vec_to_arr(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


func _arr_to_vec(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


func _norm_stacks(arr: Array) -> Array:
	var out: Array = []
	for s in arr:
		out.append({"id": str(s["id"]), "count": int(s["count"]), "dur": int(s["dur"]), "t": float(s.get("t", 0.0))})
	return out


func _save_data() -> Dictionary:
	var g := {}
	for gid in ground:
		var e: Dictionary = ground[gid]
		g[str(gid)] = {"id": e["id"], "count": e["count"], "dur": e["dur"], "pos": _vec_to_arr(e["pos"])}
	var bl := {}
	for bid in built:
		var e: Dictionary = built[bid]
		bl[str(bid)] = {"type": e["type"], "pos": _vec_to_arr(e["pos"]), "rot": e["rot"], "hp": e["hp"],
			"extra": e["extra"]}
	var veh := {}
	for vid in vehicle_state:
		var st: Dictionary = vehicle_state[vid]
		veh[vid] = {"pos": _vec_to_arr(st["pos"]), "rot": st["rot"], "fuel": st["fuel"]}
	return {
		"version": 2, "seed": GameState.world_seed, "day": GameState.day, "time": GameState.time,
		"doors": door_state, "barricades": door_barricade, "containers": container_state,
		"ground": g, "built": bl, "vehicles": veh, "players": saved_players, "next_id": _next_id,
	}


func _load_save(data: Dictionary) -> void:
	GameState.start_new(int(data["seed"]))
	GameState.day = int(data.get("day", 1))
	GameState.time = float(data.get("time", GameState.START_TIME))
	door_state = data.get("doors", {})
	door_barricade = {}
	for k in data.get("barricades", {}):
		door_barricade[k] = int(data["barricades"][k])
	container_state = {}
	for k in data.get("containers", {}):
		container_state[k] = _norm_stacks(data["containers"][k])
	ground = {}
	for k in data.get("ground", {}):
		var e: Dictionary = data["ground"][k]
		ground[int(k)] = {"id": str(e["id"]), "count": int(e["count"]), "dur": int(e["dur"]), "pos": _arr_to_vec(e["pos"])}
	built = {}
	for k in data.get("built", {}):
		var e: Dictionary = data["built"][k]
		built[int(k)] = {"type": str(e["type"]), "pos": _arr_to_vec(e["pos"]), "rot": float(e["rot"]),
			"hp": int(e["hp"]), "extra": e.get("extra", {})}
	vehicle_state = {}
	for k in data.get("vehicles", {}):
		var e: Dictionary = data["vehicles"][k]
		vehicle_state[k] = {"pos": _arr_to_vec(e["pos"]), "rot": float(e["rot"]), "fuel": float(e["fuel"]), "driver": 0}
	saved_players = data.get("players", {})
	_next_id = int(data.get("next_id", 1))


func save_now() -> void:
	if multiplayer.is_server() and _world_ready and not _game_over_sent:
		SaveSystem.save_world(_save_data())


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		var lp := local_player()
		if lp:
			lp.hud.toggle_pause()
		return
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		var p := local_player()
		if p and not multiplayer.is_server():
			p.report_state()
		save_now()


# ---------------------------------------------------------------- game loop

func _process(delta: float) -> void:
	_update_lighting()
	if not _world_ready:
		return
	_chunk_timer -= delta
	if _chunk_timer <= 0.0:
		_chunk_timer = 0.5
		_update_chunks()
	_update_roofs()
	var lp := local_player()
	if lp:
		_rain.global_position = lp.position + Vector3(0, 10, 0)
	_rain.emitting = GameState.weather == "rain"
	_fx_timer -= delta
	if _fx_timer <= 0.0:
		_fx_timer = 1.0
		_update_building_lights()
		Sfx.set_ambience(GameState.weather == "rain", GameState.daylight())
	if not multiplayer.is_server():
		return
	_tick_timer -= delta
	if _tick_timer <= 0.0:
		_tick_timer = 5.0
		_world_tick()
	_autosave_timer -= delta
	if _autosave_timer <= 0.0:
		_autosave_timer = AUTOSAVE_SECONDS
		save_now()
	_over_timer -= delta
	if _over_timer <= 0.0:
		_over_timer = 1.0
		_check_game_over()


func _check_game_over() -> void:
	if _game_over_sent or Net.dedicated:  # a dedicated server never ends: players leave and rejoin
		return
	var players := get_tree().get_nodes_in_group("players")
	if players.is_empty():
		return
	for p in players:
		if not p.dead:
			return
	_game_over_sent = true
	SaveSystem.delete_world(GameState.world_seed)
	_game_over.rpc(GameState.day)


@rpc("authority", "call_local", "reliable")
func _game_over(days: int) -> void:
	var p := local_player()
	if p:
		p.hud.show_game_over(days)


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or not _world_ready:
		return
	_spawn_timer -= delta
	if _spawn_timer > 0.0:
		return
	_spawn_timer = 4.0
	var alive: Array = []
	for p in get_tree().get_nodes_in_group("players"):
		if not p.dead:
			alive.append(p)
	if alive.is_empty() or get_tree().get_nodes_in_group("zombies").size() >= GameState.zombie_cap():
		return
	var target: Node3D = alive.pick_random()
	var ang := randf() * TAU
	var dist := randf_range(15.0, 22.0)
	var pos := target.position + Vector3(cos(ang) * dist, 0.0, sin(ang) * dist)
	var cell := Vector2i(floori(pos.x), floori(pos.z))
	if astar and astar.is_in_boundsv(cell) and astar.is_point_solid(cell):
		return
	var z := ZOMBIE_SCENE.instantiate()
	_zombie_counter += 1
	z.name = "Z%d" % _zombie_counter
	z.position = pos
	z.set_meta("kind", "zombie")
	entities.add_child(z, true)
	_announce_entity(z, "zombie")


func _on_server_disconnected() -> void:
	Net.notice = "The host disconnected."
	_to_menu()


func leave_game() -> void:
	save_now()
	_to_menu()


func _to_menu() -> void:
	Net.leave()
	GameState.stop()
	get_tree().change_scene_to_file("res://scenes/menu.tscn")
