extends Node3D
## 3D world. Streams a seeded procedural town in chunks around all players, runs day/night light, weather,
## power and water, and holds host-authoritative world state (doors, containers, ground items, built
## objects, vehicles).
##
## Pattern for shared state: a client asks the host with an any_peer RPC, the host validates and updates
## its dictionary, then broadcasts the result with an authority RPC. Late joiners get a full copy in
## _receive_world. Units are meters; ground is the XZ plane.

signal colors_changed

const PlayerColors := preload("res://scripts/player_colors.gd")
const PLAYER_SCENE := preload("res://scenes/player.tscn")
const ZOMBIE_SCENE := preload("res://scenes/zombie.tscn")
const ZONES := preload("res://scripts/zone_spawner.gd")
const MAP := preload("res://scripts/map_data.gd")
const PLAYGROUND := preload("res://scripts/playground.gd")
const CHUNK_BUILDER := preload("res://scripts/chunk_builder.gd")
const MapEdge := preload("res://scripts/map_edge.gd")
const GEOM := preload("res://scripts/building_geometry.gd")
const INDOOR_VIEW := preload("res://scripts/indoor_view.gd")
const LOADING_SCREEN := preload("res://scripts/loading_screen.gd")
const CharacterModel := preload("res://scripts/character_model.gd")
const VehicleModel := preload("res://scripts/vehicle_model.gd")
const LOAD_BUDGET_USEC := 25000  # of chunk building per frame while loading
const SETTLE_FRAMES := 10  # drawn behind the loading screen once all is built, to hide first-use costs
const LOADING_MAX := 15.0  # s
const CharData := preload("res://scripts/character_data.gd")
const CHAT_NET := preload("res://scripts/chat_net.gd")
const GUARD := preload("res://scripts/guard.gd")
const HORDE := preload("res://scripts/horde.gd")
const Rules := preload("res://scripts/server_rules.gd")
const Senses := preload("res://scripts/senses.gd")
const Combat := preload("res://scripts/combat.gd")
const Fx := preload("res://scripts/fx.gd")
const Settle := preload("res://scripts/settle.gd")
const SaveSlots := preload("res://scripts/save_slots.gd")
const SAVED_CAR_GAP := 3.0  # m: no car of the map appears this close to a saved one
const PENALTY := preload("res://scripts/death_penalty.gd")
const ChatRules := preload("res://scripts/chat.gd")
const Recovery := preload("res://scripts/recovery.gd")
const MyWorlds := preload("res://scripts/my_worlds.gd")
const WALL_SCRIPT := preload("res://scripts/wall.gd")
const BreakIn := preload("res://scripts/break_in.gd")
const Windows := preload("res://scripts/windows.gd")
const Medicine := preload("res://scripts/medicine.gd")
const CORPSE := preload("res://scripts/corpse.gd")
const Extras := preload("res://scripts/loot_extras.gd")
const DOOR_SCRIPT := preload("res://scripts/door.gd")
const CONTAINER_SCRIPT := preload("res://scripts/container.gd")
const GROUND_SCRIPT := preload("res://scripts/ground_item.gd")
const BUILT_SCRIPT := preload("res://scripts/built_object.gd")
const VEHICLE_SCRIPT := preload("res://scripts/vehicle.gd")
const VehicleDB := preload("res://scripts/vehicle_db.gd")
const VehicleSim := preload("res://scripts/vehicle_sim.gd")
const VehicleSpawn := preload("res://scripts/vehicle_spawn.gd")

const Exterior := preload("res://scripts/exterior.gd")
const Mountain := preload("res://scripts/mountain.gd")
const LIT_BUILDINGS := 4  # lit at once: the one the player is in and the three nearest
const LIT_LIGHTS := 5  # with STREET_LIGHTS this makes the 8 that one mesh can take
const LIGHT_KEEP := 3.0  # m
const WET_DAY_REACH := 1.5  # m: in rain by day only a building the player is in, or at the door of, is lit
const LOW_LIT_LIGHTS := 2  # low graphics: at night one building, and one street light
const PEEK_RADIUS := 3.2  # m of the view around the player that trees do not cover
const TREE_SHADE := 1.4  # m from a trunk that still counts as under its leaves
const WALL_T := 0.3
const WALL_H := 2.4
const DOOR_HP := 6
const WALL_HP := 20
const BARREL_HP := 8
const GENERATOR_HP := 12
const BARREL_MAX := 10.0
const GENERATOR_MAX_FUEL := 20.0
const VEHICLE_NOISE_SECONDS := 1.0  # how often running engines make noise
const MAX_DEATH_STACKS := 200  # stacks a loot bag from a death can hold
const PUMP_SECONDS := 2.5  # s the hose is out
const BED_BLOCK_RADIUS := 1.6  # a built object this close to a bed destroys it as a spawn point
const LIGHTNING_FLASH := 0.25  # seconds a lightning flash lasts
const VEHICLE_ENTER_RANGE := 8.0  # metres from the vehicle centre to get in
const GENERATOR_RANGE := 22.0
const AUTOSAVE_SECONDS := 60.0
const REFILL_HOURS := 7 * 24.0  # game hours an emptied container stays empty, with the "refill" rule on
const REFILL_CLEAR := 100.0  # m: no refill while a player is this near

const ROOM_COLORS := {
	"kitchen": Color(0.45, 0.42, 0.38), "bedroom": Color(0.38, 0.3, 0.3), "living": Color(0.34, 0.28, 0.2),
	"bathroom": Color(0.4, 0.46, 0.5), "garage": Color(0.28, 0.28, 0.3), "store": Color(0.4, 0.4, 0.34),
	"hall": Color(0.36, 0.36, 0.34), "classroom": Color(0.38, 0.4, 0.32), "ward": Color(0.5, 0.52, 0.54),
	"office": Color(0.34, 0.32, 0.28), "cell": Color(0.26, 0.27, 0.3), "storage": Color(0.3, 0.27, 0.22),
	"nave": Color(0.42, 0.36, 0.3), "stall": Color(0.4, 0.34, 0.26),
}

@onready var entities: Node3D = $Entities

var chunks_root: Node3D
var dynamic_root: Node3D  # ground items, built objects, vehicles

# Shared world state. Host is authoritative; clients hold copies of doors/ground/built/vehicles.
var guard: Node  # who is away or newly arrived (guard.gd)
var horde: Node  # host: the hordes (horde.gd)
var door_state := {}  # door id -> bool open
var player_colors := {}  # host: uid -> index into PlayerColors.COLORS (saved)
var peer_colors := {}  # peer id -> that index, on every peer, of those in the game
var door_barricade := {}  # door id -> int barricade hp
var door_locks := {}  # door id -> bool, over what the seed says
var broken_locks := {}  # door id -> true: pried open, it can never be locked again
var window_broken := {}  # window id (windows.gd) -> bool, only for windows someone changed
var window_bars := {}  # window id -> int hp of the boards
const STREET_LIGHTS := 3
var _street_lamps: Array[OmniLight3D] = []
var door_gone := {}  # door id -> side of its doorway it fell to (-1 or +1 along its z), torn off for good
var window_gone := {}  # window id -> true, frame smashed out for good
var window_hp := {}  # window id -> blows its glass still takes from zombies (host only)
var door_hp := {}  # door id -> int (host only)
## Host only. Container id -> {items: Array of stacks, and once the container has been opened: kind, table, tags,
## pos [x, z]}. Nothing refills: a looted container stays empty (Phase 7 decision), unless the "refill" rule is on
## (_refill_containers). Then also {stock, emptied: game hour it was found empty, fills: times refilled}.
var container_state := {}
var container_meta := {}  # id -> {kind, table, tags, pos, floor} of containers in loaded chunks (set by the chunk builder)
var _empty_seen := {}  # client side: container id -> true once it was seen empty (it never refills, but a player can store in it)
var ground := {}  # gid -> {id, count, dur, pos: Vector3}
var built := {}  # bid -> {type, pos: Vector3, rot: float, hp: int, extra: Dictionary}
var corpses := {}  # cid -> {name, pos: Vector3, rot: float, born: float}
var _corpse_nodes := {}  # cid -> corpse.gd node
var key_slots := {}  # host: container id -> key item ids waiting inside it for its first opening
var stone_chunks := {}  # host: chunk -> true once its roadside stones were put down (saved)
var haunted_chunks := {}  # host: chunk -> true once the zombies waiting in its houses were put there (saved)
var opened_trunks := {}  # wreck trunks that have been opened, by anyone: their lids are no longer jammed
var _open_wait := 0.0
var _open_ids := {}  # what was shown open at the last look
var pump_state := {}  # host: pump container id -> litres left. Nothing refills a pump
var _pump_seen := {}  # client: pump id -> {litres, asked_ms}
## vehicle id -> {type, pos: Vector3, rot, fuel, hp, seats, driver, keyed, locked, flipped, touched: bool}. A vehicle
## appears here when its area is first visited. Only touched ones are saved: the others come back the same from the map.
var vehicle_state := {}
var seen_cars := {}  # vehicle id -> true once the local player came near it: drawn on the big map (saved by a host)
var keys_hidden := {}  # host: vehicle id -> true once its key was hidden (saved)
var _saved_cars := {}  # host: vehicle id -> pos, of the vehicles the save held
var _built_at := {}  # chunk -> physics frame it was finished in
var _to_settle: Array[Vector2i] = []  # host: finished chunks not yet settled
var _settled_chunks := {}  # host: chunk -> true once settled in this run
var _discovered := {}  # host: chunk -> true once its vehicles are in vehicle_state (not saved)
var _spawn_data := {}  # host: chunk -> {vehicles, containers that can hold a key}, read from its plan
var _discover_timer := 0.0
var death_rng := RandomNumberGenerator.new()  # host: only for the death penalty, so that a test can seed it
var fallen := {}  # host: uid -> name of players who died and have not come back
var starts_dead := false  # the host player continues a world it died in, which has permadeath
var saved_players := {}  # uid -> JSON-safe character data (host only)
var seen_names := {}  # host: uid -> the name they last played under, for /whitelist add
var world_id := ""  # host: names this world for the joiners' own lists, for its whole life (saved)
var rules_by_admin := false  # host: an admin command has changed a rule here (saved; for later achievements)
var recovery := {}  # host: uid -> recovery code of that character (saved; never logged)
var _recovery_tries := Recovery.new()  # host: wrong codes, to slow down guessing
var _joined := {}  # client: {id, host, port, server, map, code} of the world joined
var world_over := false  # a solo character died: the save is gone and must stay gone
var rules_file := {}  # dedicated server: the rules server.cfg set, saved so that a later edit of the file is noticed
var pending_restore: Dictionary = {}
var map  # MapData: the fixed map, same files on every peer
var _grids := {}  # host only: player id -> {chunk: Vector2i, radius: int, astar: [AStarGrid2D per floor]}, centered on that player

var _ready_peers: Dictionary = Net.ready_peers  # the same dictionary, not a copy
var _chat: Node  # the Chat child
var _color_rng := RandomNumberGenerator.new()  # host
var _world_ready := false
var _chunks := {}  # Vector2i -> Node3D
var _ground_nodes := {}
var _built_nodes := {}
var _cut := {}  # instance id -> the wall or door cut down for the local player
const CUT_COVER := 3.0  # an inner wall is cut if something this tall there would hide the player
const CUT_SLACK := 0.25  # m
const SILHOUETTE_EVERY := 0.1  # s
const SIDE_ON := 0.35  # a wall seen nearer to edge-on than this (about 15 degrees) is not cut
var _toward := Vector2.ONE  # GEOM.toward() of the local player's view
var loading := false  # the start of this world is still hidden; the local player takes no input
var _loading_screen: CanvasLayer
var _loading_t := 0.0
var _settled := 0
var _wanted_for_me := false  # _update_chunks has run with the local player in the world
var _building := Rect2()  # footprint of the building the local player is in, empty outdoors
var _indoor_view: Node3D  # none on a dedicated server
var _silhouette_timer := 0.0
var _vehicle_nodes := {}
var _vehicle_noise_timer := 0.0
var _notice_timer := 0.0
var _notice_sent := {}  # player name -> the value last sent
var _stream_timer := 0.0

## Vehicles exist as nodes only near players: made within STREAM_IN metres of anyone, freed again beyond STREAM_OUT
## once nobody sits in them. Their state (position, fuel, hp, locks) always lives in `vehicle_state`.
const STREAM_IN := 140.0
const STREAM_OUT := 190.0
const DISCOVER_RANGE := 5  # chunks around a player whose vehicles exist: more than STREAM_IN
const STARTER_REACH := 3  # chunks around a spawn point in which its starter car is looked for: 96 m and more
const KEY_REACH := 4  # chunks around a vehicle's own that can hold its key: covers VehicleDB.KEY_RADIUS_WIDE
const DISCOVER_WAITING := 8  # chunks per call that may still be waiting for plans
const DISCOVER_USEC := 4000  # main-thread time one call may spend
var _horn_at := {}  # vehicle id -> msec of its last horn blast (host)
var _mat_cache := {}
var _builder
var _next_id := 1
var _zombie_counter := 0
var _spawn_timer := 3.0
var _rng := RandomNumberGenerator.new()
var chunk_stats := {"built": 0, "total_ms": 0.0, "max_ms": 0.0}  # main-thread cost of building chunk nodes (tools/benchmark.gd)
var _chunk_timer := 0.0
var _wanted: Array = []  # chunks to load, nearest first
var _work := {}  # the chunk being built (_start_chunk), empty when none
const STREAM_BUDGET_USEC := 4000  # per frame
const GRID_BUDGET_USEC := 2000  # per frame
const WAY_SLACK := 6.0  # m a zombie goes out of its way for a window (window_way)
const WAY_REACH := 25.0
const WALLS_REACH := 4.0  # m: the longest reach asked of window_near, and the metre one may walk before they are looked up again
var _walls: Array = []  # see _walls_near
var _walls_at := Vector3.INF
var _walls_count := -1
var _warmed := 0  # zombie looks made while loading (_warm_up)
var _warm: Node3D
var _leaving: Array = []  # chunks out of reach, unloaded one a frame
var _fine := {}  # host only: [building, floor] -> the close path grid of it (_fine_path), dropped when chunks change
const FINE := 0.5  # m, a cell of the close path grid
const FINE_RADIUS := 0.32  # m, what a body takes up in it: a zombie's, less a little
const FINE_REACH := 3.0  # m round a building that its close grid covers, to get to a door
var _next_grid := {}  # the path grid being made for a player who crossed into another chunk (_sync_grids), empty when none
var _was_gone := false  # a building was opened up at the last look
var _looked := Vector2.ZERO  # _toward at the last look
var _seen_chunks := -1  # chunk_stats["built"] at the last look
var _fx_timer := 0.0
var _tick_timer := 5.0
var _autosave_timer := AUTOSAVE_SECONDS
var played := 0.0  # host: seconds this world has run, shown on its save slot
var bag_owners := {}  # host: loot bag bid -> owner uid. Never sent to clients: the uid grants admin
var beds := {}  # host: player uid -> {id, x, z, floor, sx, sz} of the bed they respawn at; sx, sz is where they stood
var _reporters := {}  # host: peer id -> the uid its reports came under
var has_bed_claim := false  # client: the host holds a bed for me
var starts := {}  # host: player uid -> Vector3 where that character first started in this world
var spawn_point := Vector3.INF  # host: where every player starts, and wakes until they have a bed (saved)
var last_bags := {}  # host: player uid -> bid of the loot bag of their last death
var my_bag := 0  # the loot bag of the local player's last death, 0 none. The minimap marks it while it stands
var _sun: DirectionalLight3D
var _env: Environment
var _rain: CPUParticles3D
var _splashes: CPUParticles3D
var _indoors := false  # the local player is under a roof
var _rain_weather := ""  # the weather the rain is set up for
var _bolt_timer := 8.0  # seconds until the next flash of lightning (storm only, drawn on every client)
var _flash := 0.0


func _ready() -> void:
	death_rng.randomize()
	_color_rng.randomize()
	chunks_root = Node3D.new()
	chunks_root.name = "Chunks"
	add_child(chunks_root)
	dynamic_root = Node3D.new()
	dynamic_root.name = "Dynamic"
	add_child(dynamic_root)

	map = MAP.load_map(GameState.map_name, GameState.map_base)
	if not map.ok():
		push_error("Map '%s' failed to load: %s" % [GameState.map_name, "; ".join(map.errors)])
		_to_menu()
		return
	_builder = CHUNK_BUILDER.new(self)
	if map.theme == "mountain":
		Mountain.wall_material()  # makes the shader global that _show_through sets
	add_child(MapEdge.walls(map.world_rect()))
	if not Net.dedicated:
		_indoor_view = INDOOR_VIEW.new()
		add_child(_indoor_view)
		loading = true
		_loading_screen = LOADING_SCREEN.show_in(self, GameState.map_name)
		Settings.last_map = GameState.map_name
		Settings.played_map = GameState.map_name
		Settings.save_settings()
	_build_environment()
	Settings.changed.connect(_apply_settings)

	# Players and zombies are spawned by explicit messages (not MultiplayerSpawner): a client only gets
	# them once its world scene exists, however slow its connection or scene load was.
	if multiplayer.is_server():
		entities.child_exiting_tree.connect(_on_entity_exiting)

	var chat := CHAT_NET.new()
	chat.name = "Chat"  # fixed name: the RPC path must match on every peer
	chat.world = self
	add_child(chat)
	_chat = chat
	Net.rejected.connect(_on_rejected)

	multiplayer.server_disconnected.connect(_on_server_disconnected)
	if not map.playground.is_empty():
		add_child(PLAYGROUND.new(self))
	guard = GUARD.new()
	guard.name = "Guard"  # fixed name: the RPC path must match on every peer
	add_child(guard)
	if multiplayer.is_server():
		horde = HORDE.new()
		add_child(horde)
		_init_host()
	else:
		_client_ready.rpc_id(1, Net.player_uid, Net.player_name, Net.recovery_code)
		Net.recovery_code = ""


func _init_host() -> void:
	var data: Dictionary = Net.pending_load
	Net.pending_load = {}
	if not data.is_empty() and str(data.get("map", "")) != GameState.map_name:
		push_warning("Save is for map '%s', this is '%s': starting a new world" % [data.get("map", "?"), GameState.map_name])
		data = {}
	if not data.is_empty() and SaveSlots.old(data):
		push_warning("Save is from an old version of the game: starting a new world")
		data = {}
	if data.is_empty():
		GameState.start_new(randi() % 900000 + 100000)
		_stock_crates()
		if not map.playground.is_empty():
			PLAYGROUND.shut_house(self)
	else:
		_load_save(data)
	if world_id.is_empty():  # a new world, or one saved before worlds had ids
		world_id = Crypto.new().generate_random_bytes(8).hex_encode()
	if Net.dedicated:  # a local host does not merge: the host screen already decided
		rules_file = Net.rules.duplicate()
		if not data.is_empty():
			Net.rules = Rules.merge(rules_file, data.get("rules", {}), data.get("rules_file", {}))
		for key in Net.rules:
			if key == "respawn" and Net.rules[key] != rules_file[key]:
				Server.log_line("Warning: respawn in the settings file is ignored. This world was created with permadeath %s, and that cannot change." % ("off" if Net.rules[key] else "on"))
			elif Net.rules[key] != rules_file[key]:
				Server.log_line("%s (changed in game; the settings file says otherwise)" % Rules.text(key, Net.rules))
	_world_ready = true
	var at := spawn_pos()  # of the host's own player
	if not Net.dedicated:
		my_bag = int(last_bags.get(Net.player_uid, 0))
		var mine: Dictionary = saved_players.get(Net.player_uid, {})
		if mine.is_empty():
			at = start_of(Net.player_uid)
		else:
			pending_restore = mine.merged({"start": _vec_to_arr(start_of(Net.player_uid))})
			if mine.has("pos"):
				at = _arr_to_vec(mine["pos"])
			if mine.get("dead", false):
				at = respawn_point(Net.player_uid)["pos"]
				starts_dead = not Net.rules["respawn"] and fallen.has(Net.player_uid)
		if not starts_dead:
			fallen.erase(Net.player_uid)
	multiplayer.peer_disconnected.connect(_remove_player)
	for gid in ground:
		_make_ground_node(gid)
	for bid in built:
		_make_built_node(bid)
	for cid in corpses:
		_make_corpse_node(cid)
	if not Net.dedicated:
		_give_color(1, Net.player_uid)
		_spawn_player(1, at)
	_discover_tick()
	_stream_vehicles()


# ---------------------------------------------------------------- environment, weather

func _build_environment() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.5, 0.55, 0.6)
	_env.adjustment_enabled = true  # drained colour: the world is dead
	_env.adjustment_saturation = 0.72
	_env.adjustment_contrast = 1.08
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = Settings.shadows and not Settings.low_graphics  # costly on phones, so off by default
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
	_build_splashes()
	_update_lighting()


func _update_lighting() -> void:
	var dl := GameState.daylight()
	var gloom: float = {"clear": 1.0, "overcast": 0.8, "rain": 0.65, "storm": 0.45}.get(GameState.weather, 1.0)
	dl *= gloom
	_sun.light_energy = lerpf(0.3, 0.75, dl)  # weak through the haze, even on a clear day; moonlight at night
	_sun.rotation_degrees = Vector3(lerpf(-20.0, -58.0, dl), 35.0, 0.0)
	_sun.light_color = Color(1.0, 0.95, 0.83).lerp(Color(1.0, 0.55, 0.35), clampf(1.0 - dl * 1.8, 0.0, 1.0) * 0.8)  # warm at dawn and dusk
	_sun.light_color = _sun.light_color.lerp(Color(0.55, 0.65, 1.0), clampf(1.0 - dl * 5.0, 0.0, 1.0))  # moonlight
	var me := local_player()
	if me:
		me.set_night_glow(1.0 - clampf(dl * 2.0, 0.0, 1.0))
	_env.ambient_light_energy = lerpf(0.7, 0.82, dl)  # night is blue and dim, never black
	_env.ambient_light_color = Color(0.4, 0.48, 0.72).lerp(Color(0.68, 0.68, 0.66), dl)
	_env.background_color = Color(0.02, 0.03, 0.05).lerp(Color(0.43, 0.43, 0.41), dl)
	_env.fog_density = {"clear": 0.006, "overcast": 0.009, "rain": 0.017, "storm": 0.027}.get(GameState.weather, 0.006)
	_env.fog_light_color = Color(0.09, 0.1, 0.13).lerp(Color(0.56, 0.54, 0.47), dl)
	if _flash > 0.0:
		var k := _flash / LIGHTNING_FLASH
		_sun.light_energy += 2.5 * k
		_env.ambient_light_energy += 1.0 * k
		_env.ambient_light_color = _env.ambient_light_color.lerp(Color(0.85, 0.9, 1.0), k)


## Storms flash now and then, and the thunder follows a moment later. Purely visual and audible, so every client rolls its own.
func _tick_lightning(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta)
	if GameState.weather != "storm":
		return
	_bolt_timer -= delta
	if _bolt_timer <= 0.0:
		_bolt_timer = randf_range(7.0, 20.0)
		_flash = LIGHTNING_FLASH
		get_tree().create_timer(randf_range(0.4, 2.5)).timeout.connect(func(): Sfx.play("thunder", Vector3.INF, -4.0))


func _apply_settings() -> void:
	_sun.shadow_enabled = Settings.shadows and not Settings.low_graphics


func _mat(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	if not _mat_cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		_mat_cache[key] = m
	return _mat_cache[key]


## True once the chunk stands and its bodies can be asked for (a physics frame has passed).
func chunk_ready(c: Vector2i) -> bool:
	return _chunks.has(c) and Engine.get_physics_frames() > int(_built_at.get(c, 0)) + 1


## Host: what the save holds that no longer fits the map is moved, once for each chunk (settle.gd).
func _settle_chunks() -> void:
	for c: Vector2i in _to_settle.duplicate():
		if chunk_ready(c):
			_to_settle.erase(c)
			_settled_chunks[c] = true
			Settle.chunk(self, c)


# ---------------------------------------------------------------- queries used by players and appliances

func is_indoors(pos: Vector3) -> bool:
	var p := Vector2(pos.x, pos.z)
	var chunk: Node3D = _chunks.get(MAP.chunk_of(pos))  # a building is cut at the chunk borders
	return chunk != null and chunk.get_meta("rects").any(func(r): return r.has_point(p))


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


## What a wheel at `pos` is on, a key of VehicleSim.GROUND: "road", "track", "trail" (concrete and steel bridges have a
## road under them, footbridges a trail), "paddy" (wet), "woodlot", "forest" or "grass" (everything else).
func ground_at(pos: Vector3) -> String:
	var plan: Dictionary = map.plan(MAP.chunk_of(pos))
	var cell := Vector2i(floori(pos.x), floori(pos.z))
	for way in [["roads", "road"], ["tracks", "track"], ["trails", "trail"]]:
		for r: Rect2i in plan[way[0]]:
			if r.has_point(cell):
				return way[1]
	for p in plan["paddy"]:
		if p[0].has_point(cell):
			return "paddy" if p[1] < 3 else "grass"
	return ["grass", "woodlot", "forest"][plan["forest"]]


## The height of the ground under `pos`: the slope on a flight, else the floor `pos` is on. Where a loaded
## building has no such floor (a save from an older map), it is the ground.
func height_at(pos: Vector3) -> float:
	var chunk: Node3D = _chunks.get(MAP.chunk_of(pos))  # its meta lists every flight that touches it
	if chunk == null:
		return GEOM.height_at([], pos)
	var h := GEOM.height_at(chunk.get_meta("stairs"), pos)
	if h > 0.0:
		var f := clampi(ceili(h / GEOM.STOREY - 0.01), 1, 2)  # on a flight: the floor it leads up to
		var floors: Dictionary = chunk.get_meta("upper")
		var p := Vector2(pos.x, pos.z)
		if not floors.get(f, {}).get("open", []).any(func(r): return Rect2(r).has_point(p)):
			return 0.0
	return h


## The flight that `pos` is on, or {}.
func flight_at(pos: Vector3) -> Dictionary:
	var chunk: Node3D = _chunks.get(MAP.chunk_of(pos))
	return {} if chunk == null else GEOM.flight_at(chunk.get_meta("stairs"), pos)


## True if the straight line between two places on floor `f`, neither on a flight, keeps clear of every flight.
func clear_of_flights(a: Vector3, b: Vector3) -> bool:
	for c in [MAP.chunk_of(a), MAP.chunk_of(b)]:
		if not _chunks.has(c):
			continue
		for s in _chunks[c].get_meta("stairs"):
			var f := GEOM.floor_of(a.y) - int(s["floor"])
			if f != 0 and f != 1:
				continue  # no walls of this flight on this floor
			var r := Rect2(s["rect"]).grow(0.45)  # a wall's half width and a body's radius, less a little
			var box := AABB(Vector3(r.position.x, -1.0, r.position.y), Vector3(r.size.x, 2.0, r.size.y))
			if box.intersects_segment(Vector3(a.x, 0.0, a.z), Vector3(b.x, 0.0, b.z)) != null:
				return false
	return true


# ---------------------------------------------------------------- chunk streaming

## Every 0.5 s: work out which chunks players need, queue loads (nearest first) and unload what is far.
## Chunks unload one ring beyond the load radius, so crossing a border does not reload anything.
func _update_chunks() -> void:
	var radius: int = Settings.load_radius()
	var wanted := {}
	var keep := {}
	var dist := {}
	for p in get_tree().get_nodes_in_group("players"):
		var pc: Vector2i = MAP.chunk_of(p.position)
		for dx in range(-radius - 1, radius + 2):
			for dz in range(-radius - 1, radius + 2):
				var c := pc + Vector2i(dx, dz)
				if not map.in_bounds(c):
					continue
				keep[c] = true
				if absi(dx) <= radius and absi(dz) <= radius:
					wanted[c] = true
					dist[c] = mini(dist.get(c, 1 << 30), dx * dx + dz * dz)
	_wanted = []
	for c in wanted:
		if not _chunks.has(c):
			_wanted.append(c)
			_builder.prepare(c)
	_builder.forget_all_but(_wanted)
	_wanted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return dist[a] < dist[b])
	_leaving = _chunks.keys().filter(func(c): return not keep.has(c))
	if multiplayer.is_server():
		_sync_grids(radius)
	if local_player() != null:
		_wanted_for_me = true


## While loading, ready chunks are built until the frame's budget is used. Loading ends once everything wanted is
## built and drawn, or after LOADING_MAX.
func _tick_loading(delta: float) -> void:
	_loading_t += delta
	if _world_ready:
		if not _wanted_for_me and local_player() != null:
			_update_chunks()
		var t0 := Time.get_ticks_usec()
		while _can_build() and Time.get_ticks_usec() - t0 < LOAD_BUDGET_USEC:
			_stream_one_chunk()
		_warm_up()
		_loading_screen.set_progress(float(_chunks.size()) / maxi(1, _chunks.size() + _wanted.size()))
		if _wanted_for_me and _wanted.is_empty():
			_settled += 1
	if (_settled > SETTLE_FRAMES and _warmed >= CharacterModel.ZOMBIE_LOOKS.size() or _loading_t >= LOADING_MAX) and _loading_screen.watched():
		loading = false
		if _warm != null:
			_warm.queue_free()
		_loading_screen.finish()


## Makes one zombie look a frame behind the loading screen, and a vehicle, and lets them be drawn: the first of each
## costs so much that the game would stand still for it. They share their meshes and materials with the real ones.
func _warm_up() -> void:
	var lp := local_player()
	var looks: int = CharacterModel.ZOMBIE_LOOKS.size()
	if lp == null or _warmed >= looks:
		return
	if _warm == null:
		_warm = Node3D.new()
		add_child(_warm)
		_warm.position = lp.position
		_warm.add_child(VehicleModel.build("sedan", Color.WHITE))
	var who := 0
	while str(who).hash() % looks != _warmed:
		who += 1
	var body := CharacterModel.new()
	_warm.add_child(body)
	body.setup_dead(str(who))
	body.set_process(false)
	_warmed += 1


func _can_build() -> bool:
	return not _wanted.is_empty() and (not _work.is_empty() or _builder.ready(_wanted[0]))


## Builds part of one chunk per call, at most STREAM_BUDGET_USEC of it (or one job, if that takes longer), and only
## one that a worker thread has prepared.
func _stream_one_chunk() -> void:
	var t0 := Time.get_ticks_usec()
	if not _work.is_empty() and not _wanted.has(_work["at"]):
		_drop_work()
	if _work.is_empty():
		if not _can_build():
			return  # nearest chunk still in the making: wait rather than load a farther one first
		_start_chunk(_wanted[0])
	var jobs: Array = _work["jobs"]
	while _work["next"] < jobs.size() and Time.get_ticks_usec() - t0 < STREAM_BUDGET_USEC:
		jobs[_work["next"]].call()
		_work["next"] += 1
	if _work["next"] >= jobs.size() and Time.get_ticks_usec() - t0 < STREAM_BUDGET_USEC:
		_wanted.erase(_work["at"])
		_finish_chunk()
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	chunk_stats["total_ms"] += ms
	chunk_stats["max_ms"] = maxf(chunk_stats["max_ms"], ms)


## The chunk is in the scene from the start, hidden, so that each job also pays for its nodes entering the tree.
func _start_chunk(c: Vector2i) -> void:
	var w := {"at": c, "next": 0, "solid": [], "weighted": [], "rects": [], "stairs": [], "upper": {}}
	w.merge(_builder.begin(c, map.plan(c), w["solid"], w["weighted"], w["rects"], w["stairs"], w["upper"]))
	w["chunk"].visible = false
	chunks_root.add_child(w["chunk"])
	_work = w


## Throws away a chunk that is no longer wanted before it is whole.
func _drop_work() -> void:
	var chunk: Node3D = _work["chunk"]
	for cid in chunk.get_meta("container_ids", []):
		container_meta.erase(cid)
	chunk.free()
	_work = {}


func _finish_chunk() -> void:
	var c: Vector2i = _work["at"]
	var chunk: Node3D = _work["chunk"]
	chunk.visible = true
	for key in ["solid", "weighted", "rects", "stairs", "upper"]:
		chunk.set_meta(key, _work[key])
	chunk.set_meta("roofs", chunk.get_children().filter(func(n): return n.is_in_group("roofs")))
	# A door may have changed while the chunk was in parts.
	for e in chunk.get_meta("view"):
		var d: Node = e["node"]
		if d.get_script() == DOOR_SCRIPT:
			var info := BreakIn.door(door_state, door_barricade, GameState.world_seed, d.id, door_locks)
			d.apply_state(info["open"], info["barricade"], true, info["locked"])
			if door_gone.has(d.id):
				d.destroy(int(door_gone[d.id]), true)
	_set_cells(_work["solid"], true)
	_set_weights(_work["weighted"], 4.0)
	_set_upper(_work["upper"], true)
	_chunks[c] = chunk
	_fine.clear()
	_built_at[c] = Engine.get_physics_frames()
	chunk_stats["built"] += 1
	if multiplayer.is_server():
		if not _settled_chunks.has(c):
			_to_settle.append(c)
		_drop_stones(c)
		_haunt(c)
	_work = {}


## Host, new world only: the crates the map brings with it, filled. They hold whatever the map puts in them, with
## room to spare, so that things can be put back.
func _stock_crates() -> void:
	for crate in map.crates:
		var items: Array = []
		for entry in PLAYGROUND.expand(crate["items"], ItemDB):
			var id := str(entry[0])
			if not ItemDB.info(id).is_empty():
				ItemDB.add_to_stacks(items, id, int(entry[1]), int(ItemDB.make_stack(id, 1)["dur"]))
		var bid := _next_id
		_next_id += 1
		built[bid] = {"type": "crate", "pos": Vector3(crate["at"].x, 0.0, crate["at"].y), "rot": 0.0, "hp": 1, "extra": {}}
		container_state["s_%d" % bid] = {"items": items, "cap": maxf(ItemDB.STORAGE_CAP["crate"], ItemDB.stacks_weight(items) * 2.0)}


## Host, once a chunk is first built: sometimes a few stones lie on the shoulder of its road.
func _drop_stones(c: Vector2i) -> void:
	if stone_chunks.has(c) or not map.playground.is_empty():  # the playtest world is kept clear
		return
	stone_chunks[c] = true
	var near: Dictionary = map.ground_rects(c)
	var water: Array = near["water"]
	var blocked: Array = _chunks[c].get_meta("solid")
	var free := func(p: Vector2) -> bool:
		return not blocked.has(Vector2i(p.floor())) and not water.any(func(r): return Rect2(r).has_point(p)) \
				and not is_indoors(Vector3(p.x, 0.0, p.y))
	var found := Extras.stones(GameState.world_seed, c, MAP.CHUNK, near["roads"], free)
	if found.is_empty():
		return
	var at: Vector2 = found["at"]
	var gid := _next_id
	_next_id += 1
	var pos := _on_floor(Vector3(at.x, 0.0, at.y))
	_apply_ground(gid, "stone", found["count"], 0, pos)
	for peer in _ready_peers:
		_apply_ground.rpc_id(peer, gid, "stone", found["count"], 0, pos)


## Host, once a chunk is first built: zombies are waiting inside some of its houses. Never in one close to a spawn
## point (the houses a new character starts at), within view of a player, or past the zombie cap.
func _haunt(c: Vector2i) -> void:
	if haunted_chunks.has(c) or not map.playground.is_empty():  # no zombies in the playtest world
		return
	haunted_chunks[c] = true
	var buildings: Array = map.plan(c)["buildings"].filter(func(b):
		var full := Rect2(b["full"])
		return not map.spawn_points.any(func(s: Vector3) -> bool:
			var p := Vector2(s.x, s.z)
			return p.distance_to(p.clamp(full.position, full.end)) < ZONES.VIEW_DIST))
	var mult := float(Rules.DIFFICULTY[Net.rules["difficulty"]]["zombies"])
	var blocked: Array = _chunks[c].get_meta("solid")
	var free := func(cell: Vector2i) -> bool: return not blocked.has(cell)
	var spots: Array = []
	for b in buildings:  # a high-value building is never empty, and holds several
		spots.append_array(ZONES.indoor_spots(GameState.world_seed, [b], c,
			(1.0 if b.has("high_value") else ZONES.INDOOR_CHANCE) * mult, free, int(b.get("indoor", 1))))
	var count := get_tree().get_nodes_in_group("zombies").size()
	var players := get_tree().get_nodes_in_group("players")
	var at: Array = buildings.filter(func(b): return b.has("high_value")) \
		.map(func(b): return Vector3(b["full"].position.x, 0.0, b["full"].position.y))
	var areas := ZONES.areas(players.map(func(p): return p.position)).size()
	var cap := mini(GameState.zombie_cap(mult) * maxi(areas, 1), GameState.ZOMBIE_LIMIT)
	cap = _zone_cap(at, cap, mult)
	for pos in spots:
		if count >= cap:
			break
		if players.any(func(p): return Vector2(p.position.x - pos.x, p.position.z - pos.z).length() < ZONES.VIEW_DIST):
			continue
		_add_zombie(pos, randf() < ZONES.LURK_SHARE)
		count += 1


func _add_zombie(pos: Vector3, lurking := false) -> Node:
	var z := ZOMBIE_SCENE.instantiate()
	_zombie_counter += 1
	z.name = "Z%d" % _zombie_counter
	z.position = pos
	z.lurking = lurking
	z.set_meta("kind", "zombie")
	entities.add_child(z, true)
	_announce_entity(z, "zombie")
	return z


func _unload_chunk(c: Vector2i) -> void:
	var chunk: Node3D = _chunks[c]
	_fine.clear()
	_set_cells(chunk.get_meta("solid"), false)
	_set_weights(chunk.get_meta("weighted"), 1.0)
	_set_upper(chunk.get_meta("upper"), false)
	for cid in chunk.get_meta("container_ids", []):
		container_meta.erase(cid)
	chunk.queue_free()
	_chunks.erase(c)
	_built_at.erase(c)
	_to_settle.erase(c)
	map.drop_plan(c)


## Indoors, the roof and the storeys above the local player go, their walls towards the camera are cut down,
## and buildings in front of what is lit are opened up in the same way. Outdoors every building stays whole.
func _update_roofs(delta: float) -> void:
	var lp := local_player()
	var here := local_floor()
	var floor_y := here * GEOM.STOREY
	_toward = GEOM.toward(lp.cam_yaw) if lp else Vector2.ONE
	_show_through(lp)
	var fresh: bool = _seen_chunks != chunk_stats["built"]  # new nodes, still as they were made
	_seen_chunks = chunk_stats["built"]
	if fresh or _looked != _toward:
		_looked = _toward
		for decor in get_tree().get_nodes_in_group("wall_decor"):  # nothing may hang over a wall that is cut down
			decor.visible = _toward.dot(decor.get_meta("out")) <= SIDE_ON
	_building = building_at(lp.position) if lp else Rect2()
	if _indoor_view != null:
		_indoor_view.update(delta, lp, _building, here)
	var gone := {}  # footprint -> true for every building opened up
	if _building.has_area():
		gone[_building] = true
		# Only what hides the player: the ends of sight lines reach far and would open the whole street.
		for roof in get_tree().get_nodes_in_group("roofs"):
			var r := _footprint(roof)
			if not gone.has(r) and _blocks(r, roof.position.y + roof.get_meta("rise") - floor_y, Vector2(lp.position.x, lp.position.z), not roof.visible):
				gone[r] = true
	if not gone.is_empty() or _was_gone:  # else every building is whole, and was
		for roof in get_tree().get_nodes_in_group("roofs"):
			roof.visible = not gone.has(_footprint(roof))
		for storey in get_tree().get_nodes_in_group("storeys"):
			var r := _footprint(storey)
			storey.visible = not gone.has(r) or r == _building and storey.get_meta("floor") <= here
	_was_gone = not gone.is_empty()
	for node in _ground_nodes.values() + _built_nodes.values():  # loot bags can lie upstairs
		node.visible = lp == null or node.position.y - lp.position.y <= GEOM.STOREY * 0.5 \
			and (_building.has_point(Vector2(node.position.x, node.position.z)) or can_see(node.position))
	_cut_walls(Vector2(lp.position.x, lp.position.z) if lp else Vector2.ZERO, here, gone)


## Trees in front of the local player thin out, and terrace walls show the face that the camera can see.
func _show_through(lp: Node3D) -> void:
	if map.theme == "mountain":
		RenderingServer.global_shader_parameter_set(&"camera_toward", _toward)
	var trees := Exterior.tree_material()
	trees.set_shader_parameter("peek", Vector4(lp.position.x, lp.position.y + 1.0, lp.position.z, PEEK_RADIUS) if lp else Vector4.ZERO)
	if lp and lp.cam:
		trees.set_shader_parameter("eye", lp.cam.global_basis.z)


## The whole footprint a roof or storey belongs to.
func _footprint(node: Node) -> Rect2:
	var r: Rect2 = node.get_meta("rect")
	r = r.grow(-0.3)
	return Rect2(r.position.round(), r.size.round())


## The footprint of the building around `pos`, empty outdoors.
func building_at(pos: Vector3) -> Rect2:
	var chunk: Node3D = _chunks.get(MAP.chunk_of(pos))
	if chunk != null:
		for roof in chunk.get_meta("roofs"):
			var r := _footprint(roof)
			if r.has_point(Vector2(pos.x, pos.z)):
				return r
	return Rect2()


## The plan of the whole building around `pos` (map_data.gd), empty outdoors.
func building_plan(pos: Vector3) -> Dictionary:
	var p := Vector2(pos.x, pos.z)
	for b in map.plan(MAP.chunk_of(pos))["buildings"]:
		if Rect2(b["full"]).has_point(p):
			return b.get("whole", b)
	return {}


## Whether the local player can see someone at `pos`: indoors, only in the rooms and places in sight.
func can_see(pos: Vector3) -> bool:
	return _indoor_view == null or _indoor_view.sees(pos)


## True if `pos` stands under the leaves of a tree, or the leaves hang between it and the camera.
func under_tree(pos: Vector3) -> bool:
	var lp := local_player()
	if lp == null or lp.cam == null:
		return false
	var to_eye: Vector3 = lp.cam.global_basis.z
	var at := Vector2(pos.x, pos.z)
	var c := MAP.chunk_of(pos)
	for x in [-1, 0, 1]:
		for z in [-1, 0, 1]:
			var chunk: Node3D = _chunks.get(c + Vector2i(x, z))
			if chunk == null:
				continue
			for t: Vector2 in chunk.get_meta("trees", []):
				var away := at.distance_to(t)
				if away > 8.0:
					continue
				if away < TREE_SHADE:
					return true
				for y: float in [1.8, 2.6, 3.4]:  # where the leaves are
					var along := (y - 1.1) / maxf(to_eye.y, 0.2)
					if (at + Vector2(to_eye.x, to_eye.z) * along).distance_to(t) < TREE_SHADE:
						return true
	return false


## True if a wall, a shut door or a roof stands between `from` and the camera. `own` is not in its own way.
func camera_hides(from: Vector3, own: Object = null) -> bool:
	var lp := local_player()
	if lp == null or lp.cam == null:
		return false
	var to: Vector3 = from + lp.cam.global_basis.z * 14.0
	var query := PhysicsRayQueryParameters3D.create(from, to)
	var skip: Array[RID] = []
	for i in 6:
		query.exclude = skip
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			break
		var body: Node3D = hit["collider"]
		if body != own and body.is_in_group("barriers") \
				and not (body.get("cut") == true and fposmod(hit["position"].y, GEOM.STOREY) > WALL_SCRIPT.CUT_H):
			return true
		skip.append(hit["rid"])
	for roof in get_tree().get_nodes_in_group("roofs"):
		if not roof.visible:
			continue
		var r := _footprint(roof)
		var box := AABB(Vector3(r.position.x, 0.0, r.position.y), Vector3(r.size.x, roof.position.y, r.size.y))
		if box.has_point(from) or box.intersects_segment(from, to) != null:
			return true
	return false


## True if a building on `rect`, `height` above the floor, stands between the camera and the player at `at`. One already
## out of the way has to get a little farther off before it comes back, so that nothing flickers at the edge.
func _blocks(rect: Rect2, height: float, at: Vector2, gone: bool) -> bool:
	return GEOM.in_view(rect.grow(CUT_SLACK) if gone else rect, at, height, _toward)


## Cuts down the walls and doors towards the camera. In the player's building that is the walls on those sides of the
## room they are in and any wall covering them, on their floor; the rest of the house stays standing. In another
## building, only the ground floor walls that hide the player.
## Only changes are applied.
func _cut_walls(at: Vector2, here: int, gone: Dictionary) -> void:
	var wanted := {}
	var room := _room_at(at, here) if _building.has_area() else Rect2()
	for rect: Rect2 in gone:
		var lo := Vector2i(((rect.position - Vector2.ONE) / MAP.CHUNK).floor())
		var hi := Vector2i(((rect.end + Vector2.ONE) / MAP.CHUNK).floor())
		for x in range(lo.x, hi.x + 1):
			for z in range(lo.y, hi.y + 1):
				var chunk: Node3D = _chunks.get(Vector2i(x, z))
				if chunk == null:
					continue
				for e in chunk.get_meta("view"):
					if e["full"] != rect:
						continue
					var id: int = e["node"].get_instance_id()
					if rect != _building:
						if e["floor"] == 0 and (not _building.has_area() or _blocks(e["rect"], WALL_H, at, _cut.has(id))):
							wanted[id] = e["node"]
						continue
					if e["floor"] != here:
						continue
					if _near_side(e["rect"], room) \
							or GEOM.in_view(Rect2(e["rect"]).grow(CUT_SLACK) if _cut.has(id) else e["rect"], at, CUT_COVER, _toward):
						wanted[id] = e["node"]
	for id in _cut.keys():
		if not wanted.has(id):
			if is_instance_valid(_cut[id]):  # its chunk may have unloaded
				_cut[id].set_cut(false)
			_cut.erase(id)
	for id in wanted:
		if not _cut.has(id):
			wanted[id].set_cut(true)
			_cut[id] = wanted[id]


## The room around `at` on floor `here`, empty if there is none. Of a large building, the part in that chunk.
func _room_at(at: Vector2, here: int) -> Rect2:
	for b in map.plan(MAP.chunk_of(Vector3(at.x, 0.0, at.y)))["buildings"]:
		var rooms: Array = b["rooms"] if here == 0 else []
		for u in b["upper"]:
			if u["floor"] == here:
				rooms = u["rooms"]
		for room in rooms:
			if Rect2(room["rect"]).has_point(at):
				return Rect2(room["rect"])
	return Rect2()


## True if the wall or door box `r` runs along a side of `room` that lies between it and the camera.
func _near_side(r: Rect2, room: Rect2) -> bool:
	var mid := r.get_center()
	var across := 0 if r.size.x < r.size.y else 1  # the axis the wall is thin along
	var along := 1 - across
	if absf(_toward[across]) <= SIDE_ON:
		return false
	var side: float = room.end[across] if _toward[across] > 0.0 else room.position[across]
	return absf(mid[across] - side) < 0.1 and minf(r.end[along], room.end[along]) - maxf(r.position[along], room.position[along]) > 0.5


## Zombies behind a building show as a silhouette, but only while both they and the local player are outdoors:
## anything else would give an interior away. Players are not among them: this only notes which of them a wall, door
## or roof hides, and they draw a line in their colour there (player.gd).
func _update_silhouettes(delta: float) -> void:
	_silhouette_timer -= delta
	if _silhouette_timer > 0.0:
		return
	_silhouette_timer = SILHOUETTE_EVERY
	var outdoors := local_player() != null and not _building.has_area()
	for p in get_tree().get_nodes_in_group("players"):
		# Legs, body and head: a yard fence that covers the legs counts.
		p.hidden_from_camera = [0.4, 1.1, 1.7].any(func(h): return camera_hides(p.position + Vector3(0.0, h, 0.0)))
		p.under_leaves = under_tree(p.position)
	for z in get_tree().get_nodes_in_group("zombies"):
		z._model.set_silhouette(outdoors and z.visible and _behind_building(z.position))


func _behind_building(pos: Vector3) -> bool:
	if building_at(pos).has_area():
		return false
	var p := Vector2(pos.x, pos.z)
	var c := MAP.chunk_of(pos)
	var steps: Array = []  # per axis: the chunk itself and the next towards the camera, or both sides if neither is
	for i in 2:
		steps.append([0, int(signf(_toward[i]))] if absf(_toward[i]) > SIDE_ON else [-1, 0, 1])
	var near: Array = []
	for x in steps[0]:
		for z in steps[1]:
			near.append(Vector2i(x, z))
	for off in near:
		var chunk: Node3D = _chunks.get(c + off)
		if chunk == null:
			continue
		for roof in chunk.get_meta("roofs"):
			if GEOM.in_view(_footprint(roof), p, roof.position.y + roof.get_meta("rise"), _toward):
				return true
	return false


## The phone renderer gives one mesh 8 real lights at most, and which ones changes as the view moves: pools of light
## would blink and be cut off. So only the building the local player is in and the nearest others are lit.
func _update_building_lights() -> void:
	var night := GameState.daylight() < 0.55
	var dark := night or GameState.is_wet_weather()
	var low: bool = Settings.low_graphics
	# Real lights are what rain costs: by day they are kept to where the player is, and low graphics has none.
	if low and not night:
		dark = false
	var most := LOW_LIT_LIGHTS if low else LIT_LIGHTS
	var most_buildings := 1 if low else LIT_BUILDINGS
	var lp := local_player()
	var ranked: Array = []  # [distance, height apart, light]
	for l in get_tree().get_nodes_in_group("bldg_lights"):
		if not (dark and building_powered(l.global_position)):
			l.visible = false
			continue
		if lp == null:
			l.visible = true
			continue
		var full: Rect2 = l.get_meta("full")
		var at := Vector2(lp.position.x, lp.position.z)
		var far := at.distance_to(at.clamp(full.position, full.end))
		if l.visible:
			far -= LIGHT_KEEP  # a lit one stays until another is clearly nearer
		if not night and far > WET_DAY_REACH:
			l.visible = false
			continue
		ranked.append([far, absf(l.global_position.y - 2.0 - lp.position.y), l])
	ranked.sort_custom(func(a, b): return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	var buildings := {}  # those lit
	var on := 0
	for e in ranked:
		var l: OmniLight3D = e[2]
		var full: Rect2 = l.get_meta("full")
		var lit: bool = on < most and (buildings.has(full) or buildings.size() < most_buildings)
		l.visible = lit
		if lit:
			buildings[full] = true
			on += 1
	_update_street_lights()


## Street lights run off the grid alone. The working ones glow; the few nearest the local player also light up what
## is under them, with STREET_LIGHTS real lights moved about, which a phone can bear.
func _update_street_lights() -> void:
	var lit := GameState.daylight() < 0.55 and GameState.grid_power()
	var heads: Array = []
	for glow in get_tree().get_nodes_in_group("street_glow"):
		glow.visible = lit
		if lit:
			heads.append_array(glow.get_meta("lamps"))
	var lp := local_player()
	if lp != null:
		heads.sort_custom(func(a, b): return a.distance_squared_to(lp.position) < b.distance_squared_to(lp.position))
	while _street_lamps.size() < STREET_LIGHTS and lit and lp != null:
		var light := OmniLight3D.new()
		light.omni_range = 7.0
		light.light_energy = 1.8
		light.light_color = Color(1.0, 0.82, 0.5)
		add_child(light)
		_street_lamps.append(light)
	for i in _street_lamps.size():
		_street_lamps[i].visible = lit and i < heads.size() and (i == 0 or not Settings.low_graphics)
		if _street_lamps[i].visible:
			_street_lamps[i].position = heads[i] + Vector3(0, -1.4, 0)


# ---------------------------------------------------------------- zombie path grid (host only)

## Pathfinding grids (host only). A grid per floor per player covers the chunks around them and is rebuilt when
## they cross into another chunk, so memory stays flat however big the map is. Upper floors are solid
## except where a loaded building has a floor. One that only moves on a chunk is made over several frames
## (_work_on_grid), and the old one serves until then.
func _sync_grids(radius: int) -> void:
	var seen := {}
	for p in get_tree().get_nodes_in_group("players"):
		var id: int = p.name.to_int()
		seen[id] = true
		var pc: Vector2i = MAP.chunk_of(p.position)
		var g: Dictionary = _grids.get(id, {})
		if not g.is_empty() and g["chunk"] == pc and g["radius"] == radius:
			continue
		var next := {"id": id, "chunk": pc, "radius": radius, "astar": [], "todo": []}
		var near: bool = not g.is_empty() and g["radius"] == radius \
			and maxi(absi(g["chunk"].x - pc.x), absi(g["chunk"].y - pc.y)) <= 1
		if near:
			if _next_grid.is_empty():  # else it is this one's turn later
				_next_grid = next
			continue
		while not _grid_step(next):
			pass
		_grids[id] = next
	for id in _grids.keys():
		if not seen.has(id):
			_grids.erase(id)


## Part of the next path grid, at most GRID_BUDGET_USEC of it. A chunk that loads or unloads meanwhile is marked in it
## too (_all_grids).
func _work_on_grid() -> void:
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < GRID_BUDGET_USEC:
		if _grid_step(_next_grid):
			if _grids.has(_next_grid["id"]):  # else that player left
				_grids[_next_grid["id"]] = _next_grid
			_next_grid = {}
			return


## Makes one floor of `g`, or once it has them all marks one chunk on them. True when nothing is left.
func _grid_step(g: Dictionary) -> bool:
	var floors: Array = g["astar"]
	if floors.size() < 3:
		var a := AStarGrid2D.new()
		var radius: int = g["radius"]
		a.region = Rect2i((g["chunk"] - Vector2i(radius, radius)) * MAP.CHUNK,
			Vector2i(radius * 2 + 1, radius * 2 + 1) * MAP.CHUNK)
		a.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		a.update()
		if not floors.is_empty():
			a.fill_solid_region(a.region, true)
		floors.append(a)
		if floors.size() == 3:
			for b in built.values():  # what players built before this grid; later ones mark themselves (_add_built)
				_mark_cells(floors[0], _built_cells(b["type"], b["pos"], b["rot"]), true)
			g["todo"] = _chunks.keys()  # from now on _all_grids has it, so later ones are not missed
		return false
	if g["todo"].is_empty():
		return true
	var chunk: Node3D = _chunks.get(g["todo"].pop_back())
	if chunk != null:
		_mark_cells(floors[0], chunk.get_meta("solid"), true)
		_mark_weights(floors[0], chunk.get_meta("weighted"), 4.0)
		var upper: Dictionary = chunk.get_meta("upper")
		for f in upper:
			_mark_floor(floors[f], upper[f], true)
	return false


## Every grid whose floors are all made, the one in the making too.
func _all_grids() -> Array:
	var out := _grids.values()
	if not _next_grid.is_empty() and _next_grid["astar"].size() == 3:
		out.append(_next_grid)
	return out


func _mark_cells(a: AStarGrid2D, cells: Array, solid: bool) -> void:
	for c in cells:
		if a.is_in_boundsv(c):
			a.set_point_solid(c, solid)


func _mark_weights(a: AStarGrid2D, cells: Array, weight: float) -> void:
	for c in cells:
		if a.is_in_boundsv(c):
			a.set_point_weight_scale(c, weight)


## One chunk's share of an upper floor (see chunk_builder). A chunk's floor and walls stay inside its own cells,
## so unloading it just makes its floor solid again.
func _mark_floor(a: AStarGrid2D, info: Dictionary, loaded: bool) -> void:
	for r in info["open"]:
		a.fill_solid_region(a.region.intersection(r), not loaded)
	if loaded:
		_mark_cells(a, info["solid"], true)
	_mark_weights(a, info["weighted"], 4.0 if loaded else 1.0)


func _set_cells(cells: Array, solid: bool) -> void:
	for g in _all_grids():
		_mark_cells(g["astar"][0], cells, solid)


func _set_weights(cells: Array, weight: float) -> void:
	for g in _all_grids():
		_mark_weights(g["astar"][0], cells, weight)


func _set_upper(upper: Dictionary, loaded: bool) -> void:
	for g in _all_grids():
		for f in upper:
			_mark_floor(g["astar"][f], upper[f], loaded)


## The floor grids that cover both cells, or an empty array.
func _grid_for(a: Vector2i, b: Vector2i) -> Array:
	for id in _grids:
		var floors: Array = _grids[id]["astar"]
		if floors[0].is_in_boundsv(a) and floors[0].is_in_boundsv(b):
			return floors
	return []


## True when a path grid covers this cell and the cell is blocked. False if unknown.
func is_solid_cell(cell: Vector2i, floor: int = 0) -> bool:
	for id in _grids:
		var g: AStarGrid2D = _grids[id]["astar"][floor]
		if g.is_in_boundsv(cell):
			return g.is_point_solid(cell)
	return false


## Waypoints (cell centers) from `from` to `to`, excluding the start. Empty = no path, walk straight.
## Floors come from the heights: between floors the path goes to a flight, crosses it and carries on.
## Waypoints are flat (y = 0).
func find_path(from: Vector3, to: Vector3) -> Array:
	var floors := _grid_for(_cell(from), _cell(to))
	if floors.is_empty():
		return []
	var pos := from
	var here := GEOM.floor_of(from.y)
	var out: Array = []
	var goal_flight := flight_at(to)

	var flight := flight_at(from)
	if not flight.is_empty():  # first leave the flight, by the end that leads to the goal
		if flight == goal_flight:
			return [Vector3(to.x, 0.0, to.z)]
		var low := int(flight["floor"])
		var goal_low := GEOM.floor_of(to.y) if goal_flight.is_empty() else int(goal_flight["floor"])
		var up := goal_low > low and _in_building(flight, to)
		pos = _flight_end(flight, up, floors)
		here = low + 1 if up else low
		out.append(pos)

	var goal_floor := GEOM.floor_of(to.y)
	for i in 4:  # at most down two flights and up two
		if not goal_flight.is_empty():
			goal_floor = int(goal_flight["floor"]) + (0 if here <= int(goal_flight["floor"]) else 1)
		# Two buildings' upper floors are only joined by way of the ground.
		var together := here == 0 or _flights().any(func(s): return _in_building(s, pos) and _in_building(s, to))
		if goal_floor == here and together:
			break
		var up := here == 0 or (goal_floor > here and together)
		var next := _best_flight(here if up else here - 1, up, pos, to)
		if next.is_empty():
			break
		if not _leg(out, floors[here], here, pos, _flight_end(next, not up, floors)):
			return out
		pos = _flight_end(next, up, floors)
		here += 1 if up else -1
		out.append(pos)

	if goal_flight.is_empty():
		out.append_array(_way_across(floors[here], here, pos, to))
	elif _leg(out, floors[here], here, pos, _flight_end(goal_flight, here > int(goal_flight["floor"]), floors)):
		out.append(Vector3(to.x, 0.0, to.z))
	return out


func _cell(pos: Vector3) -> Vector2i:
	return Vector2i(floori(pos.x), floori(pos.z))


## Where flight `s` is entered from its upper floor (`top`) or its lower one: the middle of its 3 m end, or beside
## the middle when something stands there.
func _flight_end(s: Dictionary, top: bool, floors: Array) -> Vector3:
	var a: AStarGrid2D = floors[int(s["floor"]) + (1 if top else 0)]
	var places := _end_places(s, top)
	for p in places:
		if a.is_in_boundsv(_cell(p)) and not a.is_point_solid(_cell(p)):
			return p
	return places[0]


## Where one who falls down flight `s` comes to lie: a free place at its foot, at that floor's height.
func stair_foot(s: Dictionary) -> Vector3:
	var ends := _end_places(s, false)
	var at: Vector3 = ends[0]
	for id in _grids:
		if _grids[id]["astar"][0].is_in_boundsv(_cell(at)):
			at = _flight_end(s, false, _grids[id]["astar"])
			break
	return Vector3(at.x, int(s["floor"]) * GEOM.STOREY, at.z)


## The three cell centres across one end of flight `s`, the middle one first.
func _end_places(s: Dictionary, top: bool) -> Array:
	var end: Vector2 = GEOM.stair_ends(s)["top" if top else "bottom"]
	var side := Vector2(GEOM.OUTWARD[s["dir"]]).orthogonal()
	return [0.0, 1.0, -1.0].map(func(off): return Vector3(end.x + side.x * off, 0.0, end.y + side.y * off))


## Every flight of the loaded chunks.
func _flights() -> Array:
	var out: Array = []
	for c in _chunks:
		out.append_array(_chunks[c].get_meta("stairs"))
	return out


func _in_building(flight: Dictionary, pos: Vector3) -> bool:
	return Rect2(flight["full"]).has_point(Vector2(pos.x, pos.z))


## The flight from floor `low` with the shortest walk from `from` to it and from it to `to`, or {}. It is one of
## the building being climbed into (going up) or out of (going down).
func _best_flight(low: int, up: bool, from: Vector3, to: Vector3) -> Dictionary:
	var best := {}
	var best_walk := INF
	var flat_from := Vector2(from.x, from.z)
	var flat_to := Vector2(to.x, to.z)
	for s in _flights():
		if int(s["floor"]) != low or not _in_building(s, to if up else from):
			continue
		var ends: Dictionary = GEOM.stair_ends(s)
		var walk: float = flat_from.distance_to(ends["bottom" if up else "top"]) \
			+ flat_to.distance_to(ends["top" if up else "bottom"])
		if walk < best_walk:
			best_walk = walk
			best = s
	return best


## Appends the way across one floor to the flight end `end`. False if it cannot be reached.
func _leg(out: Array, astar: AStarGrid2D, f: int, from: Vector3, end: Vector3) -> bool:
	var a := _cell(from)
	var b := _cell(end)
	var path := _way_across(astar, f, from, end)
	out.append_array(path)
	if not path.is_empty() and path[-1] == end:
		return true
	if path.is_empty() and maxi(absi(a.x - b.x), absi(a.y - b.y)) <= 1:  # already there
		out.append(end)
		return true
	return false


## Waypoints across floor `f` from `from` to `to`. Furniture and stair walls can shut a gap on the 1 m grid that a
## body gets through (a landing behind a counter), so a way that stops short of a place in a building is looked for
## again on the close grid of that building.
func _way_across(astar: AStarGrid2D, f: int, from: Vector3, to: Vector3) -> Array:
	var b := _cell(to)
	var path := _floor_path(astar, _cell(from), b)
	var last := _cell(from) if path.is_empty() else _cell(path[-1])
	if maxi(absi(last.x - b.x), absi(last.y - b.y)) <= 1:
		return path
	var close := _fine_path(f, from, to)
	return path if close.is_empty() else close


## Waypoints on the close grid of the building at `to`, ending at `to`. From inside a building `to` is not in, the
## way is to the edge of its grid nearest `to`, so that one can get back out. Empty if neither, or there is no way.
func _fine_path(f: int, from: Vector3, to: Vector3) -> Array:
	var rect := building_at(to)
	var goal := to
	var leaving := not rect.has_area() or not rect.grow(FINE_REACH).has_point(Vector2(from.x, from.z))
	if leaving:
		rect = building_at(from)
		if not rect.has_area():
			return []
		var edge := rect.grow(FINE_REACH - FINE)
		goal = Vector3(clampf(to.x, edge.position.x, edge.end.x), to.y, clampf(to.z, edge.position.y, edge.end.y))
	var key := [rect, f]
	if not _fine.has(key):
		_fine[key] = _make_fine(rect.grow(FINE_REACH), f)
	var a: AStarGrid2D = _fine[key]
	var ends: Array[Vector2i] = []
	for p: Vector3 in [from, goal]:
		var span := 4 if leaving and ends.size() == 1 else 1  # the edge may be taken by a wall next door
		var at := Vector2i((Vector2(p.x, p.z) / FINE).floor())
		var best := Vector2i.ZERO
		var near := INF
		for x in range(-span, span + 1):
			for z in range(-span, span + 1):
				var c := at + Vector2i(x, z)
				var d := ((Vector2(c) + Vector2(0.5, 0.5)) * FINE).distance_to(Vector2(p.x, p.z))
				if d < near and a.is_in_boundsv(c) and not a.is_point_solid(c):
					near = d
					best = c
		if near == INF:
			return []
		ends.append(best)
	var ids := a.get_id_path(ends[0], ends[1])
	if ids.is_empty():
		return []
	var out: Array = []
	for i in range(1, ids.size()):
		out.append(Vector3((ids[i].x + 0.5) * FINE, 0.0, (ids[i].y + 0.5) * FINE))
	if not leaving:
		out.append(Vector3(to.x, 0.0, to.z))
	return out


## Solid where a body does not fit among the walls and furniture of floor `f`. What can be bashed is left open.
func _make_fine(area: Rect2, f: int) -> AStarGrid2D:
	var a := AStarGrid2D.new()
	var low := Vector2i((area.position / FINE).floor())
	a.region = Rect2i(low, Vector2i((area.end / FINE).ceil()) - low)
	a.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	a.update()
	var shape := CapsuleShape3D.new()
	shape.radius = FINE_RADIUS
	shape.height = 1.5
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	var space := get_world_3d().direct_space_state
	for x in range(a.region.position.x, a.region.end.x):
		for z in range(a.region.position.y, a.region.end.y):
			query.transform.origin = Vector3((x + 0.5) * FINE, f * GEOM.STOREY + 1.0, (z + 0.5) * FINE)
			if space.intersect_shape(query).any(func(h): return h["collider"] is StaticBody3D and not h["collider"].has_meta("bash_id")):
				a.set_point_solid(Vector2i(x, z), true)
	return a


## Waypoints on one floor's grid, excluding the start cell.
func _floor_path(astar: AStarGrid2D, a: Vector2i, b: Vector2i) -> Array:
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
func _client_ready(uid: String, player_name: String, code: String = "") -> void:
	if not multiplayer.is_server():
		return
	var id := _sender()
	if not Net.is_verified(id):
		return
	if _chat.is_banned(uid):
		Net.reject_peer(id, "You are banned from this server.")
		return
	if not _chat.may_join(uid):
		_chat.note_refused(uid, player_name)
		Net.reject_peer(id, "This server only lets in listed players. Ask an admin to run /whitelist add <name>.")
		return
	if _uid_taken(uid, id):
		Net.reject_peer(id, "This character is already in the world. Wait a minute and join again.")
		return
	if not code.is_empty():
		var problem := recover(uid, code, _address_of(id))
		if not problem.is_empty():
			Net.reject_peer(id, problem)
			return
		player_name = str(seen_names.get(uid, player_name))  # the survivor's name comes back with them
		_take_name.rpc_id(id, player_name)  # before their body is made
	if fallen.has(uid):
		if not Net.rules["respawn"]:
			Net.reject_peer(id, "You died in this world and it has permadeath. Your character is gone for good.")
			return
		fallen.erase(uid)  # the character they are sent is dead, so it wakes up on loading
	Net.peer_uids[id] = uid
	seen_names[uid] = ChatRules.clean_name(player_name)
	_receive_world.rpc_id(id, GameState.world_seed, GameState.day, GameState.time,
		door_state, door_barricade, ground, built, vehicle_state, corpses)
	_gone_state.rpc_id(id, door_gone, window_gone)
	_window_state.rpc_id(id, window_broken, window_bars)
	_wrecks_opened.rpc_id(id, container_state.keys().filter(func(c): return str(c).begins_with("wreck_")))
	_door_lock_state.rpc_id(id, door_locks, broken_locks)
	for vid in _vehicle_nodes:
		_stream_vehicle.rpc_id(id, vid, true)
	var saved: Dictionary = saved_players.get(uid, {})
	var at := start_of(uid) if saved.is_empty() else spawn_pos()
	if saved.has("pos"):  # back where they left, not at some start first and then across the map
		at = _arr_to_vec(saved["pos"])
	if saved.get("dead", false):  # left while dead: wake up as after the Respawn button
		at = respawn_point(uid)["pos"]
	at = _apart(at, id)
	_bed_state.rpc_id(id, beds.has(uid))
	_my_bag.rpc_id(id, int(last_bags.get(uid, 0)))
	_sync_rules.rpc_id(id, Net.rules)
	if not Net.solo:
		_world_info.rpc_id(id, world_id, Net.host_name, _code_for(uid))
	if not saved.is_empty():
		_restore_player.rpc_id(id, saved.merged({"start": _vec_to_arr(start_of(uid))}))
	for e in entities.get_children():
		_spawn_entity.rpc_id(id, str(e.get_meta("kind", "zombie")), str(e.name), e.position)
	_ready_peers[id] = true
	Net.update_syncs()
	for peer in _ready_peers:  # after the entities above: clients send to each other too, and need the same order
		_share_ready_peers.rpc_id(peer, _ready_peers.keys())
	_give_color(id, uid)  # before their body: it is never seen without its colour
	_spawn_player(id, at)


func _address_of(peer: int) -> String:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	var link: ENetPacketPeer = enet.get_peer(peer) if enet and multiplayer.get_peers().has(peer) else null
	return link.get_remote_address() if link else str(peer)


## Host: the code of this player's character, made the first time it is asked for.
func _code_for(uid: String) -> String:
	if not recovery.has(uid):
		recovery[uid] = Recovery.make()
	return recovery[uid]


## Host: the device `uid` typed a recovery code. The character moves to that device; the old device id, and any
## admin or whitelist entry it has, stays as it was. A character the device already made here is not lost: it
## changes places, and keeps its own code. Returns "" on success, else why not.
func recover(uid: String, code: String, address: String) -> String:
	var now := Time.get_ticks_msec()
	if _recovery_tries.blocked(address, now):
		return "Too many wrong recovery codes. Wait 10 minutes."
	var typed := Recovery.normalize(code)
	var owners: Array = recovery.keys().filter(func(k): return recovery[k] == typed)
	if typed.is_empty() or owners.is_empty():
		_recovery_tries.wrong(address, now)
		return "That recovery code does not belong to a character in this world."
	var old := str(owners[0])
	if old == uid:
		return ""
	if _chat.is_banned(old):
		return "That character is banned from this server."
	if _uid_taken(old, 0):
		return "That character is in the world now. Wait a minute and join again."
	if fallen.has(old) and not Net.rules["respawn"]:
		return "That character died and this world has permadeath. It is gone for good."
	for table: Dictionary in [recovery, saved_players, seen_names, fallen, beds, starts, last_bags, player_colors]:
		_swap(table, old, uid)
	for bid in bag_owners:
		if bag_owners[bid] == old:
			bag_owners[bid] = uid
		elif bag_owners[bid] == uid:
			bag_owners[bid] = old
	save_now()
	return ""


func _swap(table: Dictionary, a: String, b: String) -> void:
	var at_a: Variant = table.get(a)
	var at_b: Variant = table.get(b)
	table.erase(a)
	table.erase(b)
	if at_b != null:
		table[a] = at_b
	if at_a != null:
		table[b] = at_a


## Client: the name of the character just recovered.
@rpc("authority", "reliable")
func _take_name(recovered: String) -> void:
	Net.player_name = recovered
	Net.save_identity()


## Client: which world this is and the code that gets this character back.
@rpc("authority", "reliable")
func _world_info(id: String, server: String, code: String) -> void:
	_joined = {"id": id, "host": Net.last_ip, "port": Net.last_port, "server": server, "map": GameState.map_name, "code": code}
	remember_world()


## Client: my recovery code here, "" for the host and solo.
func my_code() -> String:
	return str(_joined.get("code", ""))


## Client: writes this world into "Worlds With My Characters", once there is a character to show.
func remember_world() -> void:
	if _joined.is_empty():
		return
	var me := local_player()
	if me == null or not me.created:
		return
	var entry := _joined.duplicate()
	entry.merge({"name": str(me.display_name), "profession": str(CharData.PROFESSIONS.get(me.profession, {}).get("name", "")),
		"day": GameState.day, "alive": not me.dead, "played": Time.get_unix_time_from_system()})
	MyWorlds.record(entry)


## Host: someone else is already playing the character saved under `uid`.
func _uid_taken(uid: String, peer: int) -> bool:
	if uid == Net.player_uid and not Net.dedicated:
		return true
	for other in Net.peer_uids:
		if other != peer and str(Net.peer_uids[other]) == uid:
			return true
	return false


## Host: the colour of a player who has joined, theirs for good (player_colors.gd).
func _give_color(peer: int, uid: String) -> void:
	var others := peer_colors.duplicate()
	others.erase(peer)
	var index := PlayerColors.pick(player_colors, uid, others.values(), _color_rng)
	player_colors[uid] = index
	peer_colors[peer] = index
	_send_colors()


func _send_colors() -> void:
	for peer in _ready_peers:
		_apply_colors.rpc_id(peer, peer_colors)
	_apply_colors(peer_colors.duplicate())


## Everyone: who has which colour.
@rpc("authority", "call_local", "reliable")
func _apply_colors(table: Dictionary) -> void:
	peer_colors = table
	colors_changed.emit()


## The colour of that player, white when not known (yet).
func color_of(peer: int) -> Color:
	var index := int(peer_colors.get(peer, -1))
	return PlayerColors.COLORS[index] if index >= 0 and index < PlayerColors.COLORS.size() else Color.WHITE


## Host: changes one rule, tells everyone and saves. Permadeath is fixed for the world, so a change that would
## alter it (respawn itself, or hardcore without permadeath) does nothing.
func set_rule(key: String, value: Variant) -> void:
	if not multiplayer.is_server():
		return
	var next: Dictionary = Net.rules.duplicate()
	next[key] = value
	next = Rules.sanitize(next)
	if next["respawn"] != Net.rules["respawn"]:
		return
	Net.rules = next
	for peer in _ready_peers:
		_sync_rules.rpc_id(peer, Net.rules)
	Net.rules_changed.emit()
	save_now()


@rpc("authority", "reliable")
func _sync_rules(rules: Dictionary) -> void:
	Net.rules = Rules.sanitize(rules)
	Net.rules_changed.emit()


## Clients: which other clients have the world, so our own synchronizers may send to them.
@rpc("authority", "reliable")
func _share_ready_peers(ids: Array) -> void:
	for id in ids:
		_ready_peers[id] = true
	Net.update_syncs()


@rpc("authority", "reliable")
func _receive_world(wseed: int, day: int, time: float, doors: Dictionary, bars: Dictionary,
		gnd: Dictionary, blt: Dictionary, veh: Dictionary, bodies: Dictionary) -> void:
	GameState.start_new(wseed)
	GameState.day = day
	GameState.time = time
	door_state = doors
	door_barricade = bars
	ground = gnd
	built = blt
	vehicle_state = veh
	corpses = bodies
	for cid in corpses:
		_make_corpse_node(cid)
	for gid in ground:
		_make_ground_node(gid)
	for bid in built:
		_make_built_node(bid)
	_world_ready = true  # the host tells us which vehicles are near us (_stream_vehicle)


@rpc("authority", "reliable")
func _restore_player(data: Dictionary) -> void:
	pending_restore = data


func take_pending_restore() -> Dictionary:
	var d := pending_restore
	pending_restore = {}
	return d


func _spawn_player(id: int, pos: Vector3) -> void:
	var p := PLAYER_SCENE.instantiate()
	p.name = str(id)
	p.position = pos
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


## Host. A connection that dropped: the last report may be 10 s old, the body stands where they really were.
func _keep_place(id: int) -> void:
	# Net has forgotten the peer's id by now, so the one its reports came under is used
	var uid: String = _reporters.get(id, "")
	var p := entities.get_node_or_null(str(id))
	if p == null or p.dead or not saved_players.has(uid) or fallen.has(uid):
		return
	var at: Vector3 = p.position
	for vid in vehicle_state:
		var seat: int = (vehicle_state[vid]["seats"] as Array).find(id)
		if seat >= 0 and _vehicle_nodes.has(vid):
			var car: Node3D = _vehicle_nodes[vid]
			at = p._exit_spot(car, -1.0 if (car.stats["seat_pos"][seat] as Vector3).x <= 0.0 else 1.0)
	saved_players[uid]["pos"] = _vec_to_arr(at)


func _remove_player(id: int) -> void:
	_ready_peers.erase(id)
	_keep_place(id)
	_reporters.erase(id)
	for vid in vehicle_state:
		var seats: Array = vehicle_state[vid]["seats"]
		for i in seats.size():
			if int(seats[i]) == id:
				if i == 0 and _vehicle_nodes.has(vid):
					var v: Node3D = _vehicle_nodes[vid]
					_apply_park.rpc(vid, v.position, v.rotation.y, minf(v.fuel, float(vehicle_state[vid]["fuel"])), minf(v.hp, float(vehicle_state[vid]["hp"])))
				_apply_seat.rpc(vid, i, 0)
	var p := entities.get_node_or_null(str(id))
	if p:
		p.queue_free()
	if peer_colors.erase(id):
		_send_colors()


func local_player() -> Node:
	return get_tree().get_first_node_in_group("local_player")


## The floor the local player is on (0 without one).
func local_floor() -> int:
	var lp := local_player()
	return GEOM.floor_of(lp.position.y) if lp else 0


func spawn_pos() -> Vector3:
	return map.random_spawn() + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))


const BODY_GAP := 0.8  # m between two players set down


## `at`, or the nearest spot beside it where `peer` does not stand inside another living player, on the same side of
## the walls.
func _apart(at: Vector3, peer: int) -> Vector3:
	var others: Array = get_tree().get_nodes_in_group("players").filter(func(p):
		return str(p.name) != str(peer) and not p.dead and GEOM.same_level(p.position.y, at.y))
	var taken := func(spot: Vector3) -> bool:
		return others.any(func(p): return Vector2(p.position.x - spot.x, p.position.z - spot.z).length() < BODY_GAP)
	if not taken.call(at):
		return at
	var space := get_world_3d().direct_space_state
	for ring in [1.0, 1.7, 2.4]:
		for i in 8:
			var spot: Vector3 = at + Vector3(ring, 0.0, 0.0).rotated(Vector3.UP, TAU * i / 8.0)
			if taken.call(spot) or is_solid_cell(_cell(spot), GEOM.floor_of(at.y)):
				continue
			var ray := PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.5, 0), spot + Vector3(0, 0.5, 0))
			ray.exclude = get_tree().get_nodes_in_group("players").map(func(p): return p.get_rid())
			if space.intersect_ray(ray).is_empty():
				return spot
	return at


## Where this player's character first started in this world. A save from before this was kept has none: a
## random start is picked once and then remembered.
## It is one point for every player of the world. A save from before that takes the host's own first start, else
## any kept one, so that nobody is moved far.
func start_of(uid: String) -> Vector3:
	if spawn_point == Vector3.INF:
		spawn_point = starts.get(Net.player_uid, spawn_pos() if starts.is_empty() else starts.values()[0])
	starts[uid] = spawn_point
	return spawn_point


@rpc("any_peer", "call_local", "unreliable")
func play_fx(sound: String, pos: Vector3) -> void:
	Sfx.play(sound, pos)


## A weapon hit, to be seen: on the body standing at `feet`, `high` m up, by something flying along `dir`. Looks only:
## like play_fx it changes nothing in the game, whoever sends it.
@rpc("any_peer", "call_local", "unreliable")
func fx_hit(feet: Vector3, high: float, dir: Vector3, head: bool) -> void:
	if _worth_showing(feet, dir) and is_finite(high):
		Fx.hit(self, feet + Vector3(0, clampf(high, 0.0, 2.0), 0), dir.normalized(), head, feet.y)


## A shot into a wall, to be seen.
@rpc("any_peer", "call_local", "unreliable")
func fx_impact(at: Vector3, dir: Vector3) -> void:
	if _worth_showing(at, dir):
		Fx.impact(self, at, dir.normalized())


## Close enough to the local player to be drawn at all.
func _worth_showing(at: Vector3, dir: Vector3) -> bool:
	if Net.dedicated or not at.is_finite() or not dir.is_finite() or dir.length() < 0.01:
		return false
	var lp := local_player()
	return lp != null and lp.position.distance_to(at) < Combat.PVP_MAX_DIST


# ---------------------------------------------------------------- doors, bashing, noise

func _find_door(id: String) -> Node:
	for d in get_tree().get_nodes_in_group("doors"):
		if d.id == id:
			return d
	return null


## {open, barricade, locked, gone}
func door_info(id: String) -> Dictionary:
	if door_gone.has(id):
		return {"open": true, "barricade": 0, "locked": false, "gone": true}
	var info := BreakIn.door(door_state, door_barricade, GameState.world_seed, id, door_locks)
	info["gone"] = false
	return info


## Host. A player pried, picked, pulled planks off or struck a door ("pry", "pick", "planks", "bash").
@rpc("any_peer", "call_local", "reliable")
func request_break(id: String, how: String) -> void:
	var rough := how.ends_with(BreakIn.ROUGH)
	var bare := how.ends_with(BreakIn.BARE)
	how = how.trim_suffix(BreakIn.ROUGH).trim_suffix(BreakIn.BARE)
	if not multiplayer.is_server() or not BreakIn.NOISE.has(how):
		return
	var p := entities.get_node_or_null(str(_sender()))
	var d := _find_door(id)
	if p == null or d == null or p.dead or not GEOM.same_level(p.position.y, d.global_position.y) \
			or p.position.distance_to(d.global_position) > BreakIn.REACH + 1.0:
		return
	var info := door_info(id)
	var boarded: bool = info["barricade"] > 0
	var fits: bool = {"pry": info["locked"] and not boarded, "pick": info["locked"] and not boarded,
		"planks": boarded, "bash": info["locked"] or boarded}[how]
	if info["open"] or not fits:
		return
	noise(d.global_position, BreakIn.NOISE[how])
	match how:
		"pry":
			_apply_lock_broken.rpc(id)
			_apply_door.rpc(id, true, 0)
		"pick":
			_apply_door_lock.rpc(id, false)
		"planks":
			_apply_door.rpc(id, false, 0)
			if (rough and randf() < BreakIn.ROUGH_LOSE) or (bare and randf() < BreakIn.BARE_LOSE):
				_toast.rpc_id(_sender(), "The planks split: nothing to keep")
			else:
				_grant.rpc_id(_sender(), "plank", BreakIn.PLANKS, 0)
		"bash":
			bash("d:" + id, 1, p.position)


@rpc("any_peer", "call_local", "reliable")
func request_door(id: String) -> void:
	if not multiplayer.is_server():
		return
	var info := door_info(id)
	if info["barricade"] > 0 or info["gone"]:
		return
	if info["locked"]:  # opens by hand from inside only
		var p := entities.get_node_or_null(str(_sender()))
		if p == null or not is_indoors(p.position):
			return
	_apply_door.rpc(id, not info["open"], 0)
	var d := _find_door(id)
	if d:
		noise(d.global_position, 6.0)


@rpc("authority", "call_local", "reliable")
func _apply_door(id: String, open_now: bool, barricade: int) -> void:
	var still_locked: bool = not open_now and door_info(id)["locked"]  # boards and blows leave the lock
	door_state[id] = open_now
	door_barricade[id] = barricade
	if open_now:
		door_locks.erase(id)  # a door that was opened is not locked any more
	elif still_locked:
		door_locks[id] = true
	var d := _find_door(id)
	if d:
		d.apply_state(open_now, barricade, false, still_locked)


## Host. A player indoors turns the lock of a shut outer door.
@rpc("any_peer", "call_local", "reliable")
func request_lock(id: String, on: bool) -> void:
	if not multiplayer.is_server() or id.contains("_r"):
		return
	var p := entities.get_node_or_null(str(_sender()))
	var d := _find_door(id)
	if p == null or d == null or p.dead or door_info(id)["open"] or not is_indoors(p.position) or on and broken_locks.has(id) \
			or not GEOM.same_level(p.position.y, d.global_position.y) \
			or p.position.distance_to(d.global_position) > BreakIn.REACH + 1.0:
		return
	_apply_door_lock.rpc(id, on)


@rpc("authority", "call_local", "reliable")
func _apply_lock_broken(id: String) -> void:
	broken_locks[id] = true


@rpc("authority", "call_local", "reliable")
func _apply_door_lock(id: String, on: bool) -> void:
	door_locks[id] = on
	var d := _find_door(id)
	if d:
		var info := door_info(id)
		d.apply_state(info["open"], info["barricade"], true, on)
		Sfx.play("locked", d.global_position)


@rpc("authority", "reliable")
func _door_lock_state(locks: Dictionary, broken: Dictionary) -> void:
	door_locks = locks
	broken_locks = broken
	for d in get_tree().get_nodes_in_group("doors"):
		var info := door_info(d.id)
		d.apply_state(info["open"], info["barricade"], true, info["locked"])


@rpc("any_peer", "call_local", "reliable")
func request_barricade(id: String, hp: int) -> void:
	if not multiplayer.is_server():
		return
	var p := entities.get_node_or_null(str(_sender()))
	if door_gone.has(id) or door_info(id)["locked"] and (p == null or not is_indoors(p.position)):  # a locked door is boarded from inside
		return
	_apply_door.rpc(id, false, _built_hp(clampi(hp, 1, 80)))


## Host only. A wall or barricade's hp with its builder's profession applied.
func _built_hp(hp: int) -> int:
	var builder := entities.get_node_or_null(str(_sender()))
	return maxi(1, roundi(hp * CharData.mod(builder.profession if builder else "", "build_hp")))


## Host only. Called by zombies hitting a closed door, a window or a built object, and by a player bashing a door.
## `from` is where the one hitting stands.
func bash(target: String, dmg: int, from: Vector3 = Vector3.INF) -> void:
	if not multiplayer.is_server():
		return
	if target.begins_with("w:"):
		_bash_window(target.substr(2), dmg)
	elif target.begins_with("d:"):
		var id := target.substr(2)
		var info := door_info(id)
		if info["open"]:
			return
		var bar: int = info["barricade"]
		if bar > 0:
			_apply_door.rpc(id, false, maxi(bar - dmg, 0))
		else:
			var hp: int = door_hp.get(id, BreakIn.LOCKED_HP if info["locked"] else DOOR_HP) - dmg
			if hp <= 0:
				door_hp.erase(id)
				var d := _find_door(id)
				if d != null and randf() < BreakIn.destroy_chance:  # off its hinges, away from the blows
					var side := -1 if from.is_finite() and (d.global_transform.affine_inverse() * from).z > 0.0 else 1
					_apply_door_gone.rpc(id, side)
				else:
					_apply_door.rpc(id, true, 0)
			else:
				door_hp[id] = hp
	elif target.begins_with("b:"):
		var bid := int(target.substr(2))
		if built.has(bid):
			built[bid]["hp"] = int(built[bid]["hp"]) - dmg
			if int(built[bid]["hp"]) <= 0:
				_spill(bid)
				_remove_built.rpc(bid)


## Host: what was stored in a smashed object lies where it stood.
func _spill(bid: int) -> void:
	var cid := "s_%d" % bid
	for s in container_state.get(cid, {}).get("items", []):
		var gid := _next_id
		_next_id += 1
		_apply_ground.rpc(gid, str(s["id"]), int(s["count"]), int(s["dur"]), _on_floor(built[bid]["pos"]), float(s.get("t", 0.0)))
	container_state.erase(cid)


@rpc("any_peer", "call_local", "reliable")
func noise(pos: Vector3, radius: float) -> void:
	if not multiplayer.is_server():
		return
	var mult := float(Rules.SENSE["hearing"][Net.rules["hearing"]])
	var space := get_world_3d().direct_space_state
	var ear := Vector3(0, 1.0, 0)
	radius *= Senses.NOISE_DRAW
	for z in get_tree().get_nodes_in_group("zombies"):
		var d: float = z.position.distance_to(pos)
		if not Senses.hears(d, radius, mult, false):
			continue
		# A ray only where a wall would make the difference.
		if Senses.hears(d, radius, mult, true) or not Senses.blocked(space, pos + ear, z.position + ear, true):
			z.hear(pos)


## Host: how much the zombies have noticed each player (the most any one of them has), told to that player.
func _notice_tick() -> void:
	var top := {}
	for z in get_tree().get_nodes_in_group("zombies"):
		var seen: Dictionary = z.notices()
		for who in seen:
			top[who] = maxf(float(top.get(who, 0.0)), float(seen[who]))
	for p in get_tree().get_nodes_in_group("players"):
		var who := String(p.name)
		var v := 0.0 if p.dead else snappedf(float(top.get(who, 0.0)), 0.05)
		if is_equal_approx(v, float(_notice_sent.get(who, 0.0))):
			continue
		var id := who.to_int()
		if id == multiplayer.get_unique_id():
			p.set_notice(v)
		elif _ready_peers.has(id):
			p.set_notice.rpc_id(id, v)
		else:
			continue
		_notice_sent[who] = v


# ---------------------------------------------------------------- things open

## Shows open what any player has open (player.opened), and shuts the rest. Also what a newly built chunk brings in.
func _tick_openings(delta: float) -> void:
	_open_wait -= delta
	if _open_wait > 0.0:
		return
	_open_wait = 0.1
	var now := {}
	for p in get_tree().get_nodes_in_group("players"):
		if p.opened != "" and not p.dead:
			now[p.opened] = true
	if now.is_empty() and _open_ids.is_empty():
		return
	_open_ids = now
	for n in get_tree().get_nodes_in_group("openables"):
		n.set_open(now.has(n.open_id()))


# ---------------------------------------------------------------- windows

## {broken, barricade, placed, gone}
func window_info(id: String) -> Dictionary:
	return Windows.info(window_broken, window_bars, GameState.world_seed, id, window_gone)


## What the wall of `size` around `pos` paints for each of its windows.
func window_looks(pos: Vector3, size: Vector3) -> Array:
	var floor_no := GEOM.floor_of(pos.y - size.y * 0.5 + 0.1)
	return Windows.spots(pos, size).map(func(at): return Windows.look(window_info(Windows.id_of(at, floor_no))))


## The walls with windows that window_near may find something in: all of them are too many to go through every tick.
func _walls_near(pos: Vector3) -> Array:
	var count := get_tree().get_node_count_in_group("windowed_walls")
	if count != _walls_count or pos.distance_squared_to(_walls_at) > 1.0 or not _walls.all(is_instance_valid):
		_walls_count = count
		_walls_at = pos
		_walls = get_tree().get_nodes_in_group("windowed_walls").filter(func(w):
			return Vector2(w.position.x - pos.x, w.position.z - pos.z).length() <= w.size.x + w.size.z + WALLS_REACH)
	return _walls


## The ground floor window within `reach` of `p`, or {}: {id, at: Vector3, out: Vector2, outside: bool}.
func window_near(p: Node3D, reach: float = Windows.REACH) -> Dictionary:
	if GEOM.floor_of(p.position.y) != 0:
		return {}
	var at := Vector2(p.position.x, p.position.z)
	var facing := Vector2(sin(p.rotation.y), cos(p.rotation.y))
	var best := reach
	var out := {}
	for w in _walls_near(p.position):
		if w.global_position.y > GEOM.STOREY or Vector2(w.position.x, w.position.z).distance_to(at) > w.size.x + w.size.z + reach:
			continue
		for spot: Vector2 in Windows.spots(w.global_position, w.size):
			var d := spot.distance_to(at)
			# just in front of the pane on their side, so that only another wall is in the way
			var face: Vector2 = spot + w.outward * (0.35 if w.outward.dot(at - spot) > 0.0 else -0.35)
			if d < best and (d < 0.8 or facing.dot((spot - at).normalized()) > 0.25) \
					and (not p.has_method("_line_clear") or p._line_clear(Vector3(face.x, 0.0, face.y))):
				best = d
				out = {"id": Windows.id_of(spot, 0), "at": Vector3(spot.x, 0.0, spot.y), "out": w.outward,
					"outside": w.outward.dot(at - spot) > 0.0}
	return out


## The player within reach of the window `id`, or null.
func _at_window(id: String) -> Node3D:
	var p: Node3D = entities.get_node_or_null(str(_sender()))
	var at := Windows.pos_of(id)
	if p == null or p.dead or not at.is_finite() or p.position.distance_to(at) > BreakIn.REACH + 1.0:
		return null
	return p


## Host. A player broke the glass, struck the boards ("bash"), or pulled them off ("planks", with BreakIn.ROUGH for a
## hammer and BreakIn.BARE for bare hands).
@rpc("any_peer", "call_local", "reliable")
func request_window(id: String, how: String) -> void:
	if not multiplayer.is_server() or _at_window(id) == null:
		return
	var info := window_info(id)
	var at := Windows.pos_of(id)
	if how == "break":
		if info["broken"] or info["barricade"] > 0:
			return
		noise(at, BreakIn.NOISE["bash"])
		play_fx.rpc("glass", at)
		_apply_window.rpc(id, true, 0)
		_roll_window_gone(id)
		if randf() < Windows.CUT_CHANCE:
			_window_cut.rpc_id(_sender())
	elif how == "bash" and info["barricade"] > 0:
		noise(at, BreakIn.NOISE["bash"])
		_apply_window.rpc(id, info["broken"], int(info["barricade"]) - 1)
		if int(info["barricade"]) <= 1:
			_roll_window_gone(id)
	elif how.begins_with("planks") and info["barricade"] > 0:
		noise(at, BreakIn.NOISE["planks"])
		_apply_window.rpc(id, info["broken"], 0)
		if (how.ends_with(BreakIn.ROUGH) and randf() < BreakIn.ROUGH_LOSE) \
				or (how.ends_with(BreakIn.BARE) and randf() < BreakIn.BARE_LOSE):
			_toast.rpc_id(_sender(), "The planks split: nothing to keep")
		else:
			_grant.rpc_id(_sender(), "plank", BreakIn.PLANKS if info["placed"] else Windows.SEED_PLANKS, 0)


@rpc("any_peer", "call_local", "reliable")
func request_board_window(id: String, hp: int) -> void:
	if not multiplayer.is_server() or _at_window(id) == null:
		return
	var info := window_info(id)
	if info["barricade"] > 0 or info["gone"]:
		return
	_apply_window.rpc(id, info["broken"], _built_hp(clampi(hp, 1, 80)))


@rpc("authority", "call_local", "reliable")
func _window_cut() -> void:
	var p := local_player()
	if p != null:
		p.cut_on_glass()


@rpc("authority", "call_local", "reliable")
func _apply_window(id: String, broken: bool, barricade: int) -> void:
	if broken and not window_info(id)["broken"]:
		_shed_glass(Windows.pos_of(id))
	window_broken[id] = broken
	window_bars[id] = barricade
	_repaint_windows()


## The pane falls apart: pieces fly and stay on the floor a while.
func _shed_glass(at: Vector3) -> void:
	var glass := Color("#bfe0e6")
	Fx.spray(self, at + Vector3(0, (Windows.SILL + Windows.HEAD) * 0.5, 0), Vector3.ZERO, 1.2, 16, glass, 0.07, 8.0, 0.8)
	Fx.stain(self, at, 0.25, 12, glass.darkened(0.2))


@rpc("authority", "reliable")
func _window_state(broken: Dictionary, bars: Dictionary) -> void:
	window_broken = broken
	window_bars = bars
	_repaint_windows()


## Host: a zombie's blow on the window `id`: at its boards, or else its glass.
func _bash_window(id: String, dmg: int) -> void:
	var info := window_info(id)
	if info["barricade"] > 0:
		_apply_window.rpc(id, info["broken"], maxi(int(info["barricade"]) - dmg, 0))
		if int(info["barricade"]) <= dmg:
			_roll_window_gone(id)
	elif not info["broken"]:
		var hp: int = window_hp.get(id, BreakIn.GLASS_HP) - dmg
		if hp > 0:
			window_hp[id] = hp
			return
		window_hp.erase(id)
		play_fx.rpc("glass", Windows.pos_of(id))
		_apply_window.rpc(id, true, 0)
		_roll_window_gone(id)


## Host: the window `id` has just given way; the frame may go with it.
func _roll_window_gone(id: String) -> void:
	if randf() < BreakIn.destroy_chance:
		_apply_window_gone.rpc(id)


@rpc("authority", "call_local", "reliable")
func _apply_window_gone(id: String) -> void:
	window_gone[id] = true
	window_broken[id] = true
	window_bars[id] = 0
	_repaint_windows()
	var at := Windows.pos_of(id)
	for w in get_tree().get_nodes_in_group("windowed_walls"):
		w.burst(at)
	var mid := at + Vector3(0, (Windows.SILL + Windows.HEAD) * 0.5, 0)
	Fx.spray(self, mid, Vector3.ZERO, 1.4, 18, Color("#6b4a2c"), 0.08, 8.0, 0.9)
	Fx.puff(self, mid, Fx.DUST, 0.14, 0.7)
	Sfx.play("door", at)


@rpc("authority", "call_local", "reliable")
func _apply_door_gone(id: String, side: int) -> void:
	door_gone[id] = side
	door_state[id] = true
	door_barricade[id] = 0
	door_locks.erase(id)
	var d := _find_door(id)
	if d:
		d.apply_state(true, 0, false, false)
		d.destroy(side)


## What was torn out for good, for one who joins.
@rpc("authority", "reliable")
func _gone_state(doors: Dictionary, panes: Dictionary) -> void:
	door_gone = doors
	window_gone = panes
	for d in get_tree().get_nodes_in_group("doors"):
		if door_gone.has(d.id):
			d.apply_state(true, 0, true, false)
			d.destroy(int(door_gone[d.id]), true)
	_repaint_windows()


## A window that is a shorter way for a zombie at `pos` to `goal` than the `walk` metres by the doors, one being
## inside a building the other is not in: {id, at, near, dir, gone}, or {}. A torn out one costs nothing extra, one
## with glass or boards has to be beaten in first. One with only the glass gone is no way for the dead.
func window_way(pos: Vector3, goal: Vector3, walk: float) -> Dictionary:
	if GEOM.floor_of(pos.y) != 0:
		return {}
	var a := building_at(pos)
	var b := building_at(goal)
	if a == b:
		return {}
	var best := walk + WAY_SLACK
	var out := {}
	var flat := Vector2(pos.x, pos.z)
	var to := Vector2(goal.x, goal.z)
	var near_of := [a.grow(1.0), b.grow(1.0)]
	for w in get_tree().get_nodes_in_group("windowed_walls"):
		if w.outward == Vector2.ZERO or w.global_position.y > GEOM.STOREY:
			continue
		var middle := Vector2(w.position.x, w.position.z)
		if not (a.has_area() and near_of[0].has_point(middle) or b.has_area() and near_of[1].has_point(middle)):
			continue
		for spot: Vector2 in Windows.spots(w.global_position, w.size):
			if spot.distance_to(flat) > WAY_REACH or spot.distance_to(flat) + spot.distance_to(to) >= best:
				continue
			var id := Windows.id_of(spot, 0)
			var info := window_info(id)
			var extra := 0.0 if info["gone"] else (20.0 if info["barricade"] > 0 else 12.0)
			if info["broken"] and not info["gone"] and info["barricade"] <= 0:
				continue
			var cost := spot.distance_to(flat) + spot.distance_to(to) + extra
			if cost >= best:
				continue
			for s in [1.0, -1.0]:
				var dir: Vector2 = w.outward * s
				var near := spot - dir * 0.7
				var far := spot + dir * 0.7
				if building_at(Vector3(near.x, pos.y, near.y)) != a or building_at(Vector3(far.x, pos.y, far.y)) != b:
					continue
				if is_solid_cell(Vector2i(floori(near.x), floori(near.y))):
					continue
				best = cost
				out = {"id": id, "at": Vector3(spot.x, pos.y, spot.y), "near": Vector3(near.x, pos.y, near.y),
					"dir": Vector3(dir.x, 0.0, dir.y), "gone": info["gone"]}
	return out


## Where one climbing through the window at `at`, going `far`, lands, or Vector3.INF if there is no room.
func climb_spot(at: Vector3, far: Vector3, exclude: Array = []) -> Vector3:
	var skip: Array[RID] = []
	skip.assign(exclude)
	var along := Vector3(far.z, 0.0, far.x)
	var shape := SphereShape3D.new()
	shape.radius = 0.3
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.exclude = skip
	var space := get_world_3d().direct_space_state
	var sill: Vector3 = at + far * 0.35 + Vector3(0, 1.3, 0)  # just through the window, over low furniture
	for depth in [0.7, 1.0, 1.4, 1.8]:  # past or beside whatever stands under the window
		for side in [0.0, 0.4, -0.4, 0.9, -0.9]:
			var to: Vector3 = at + far * depth + along * side
			query.transform = Transform3D(Basis.IDENTITY, to + Vector3(0, 0.6, 0))
			if space.intersect_shape(query).any(func(h): return h["collider"] is StaticBody3D):
				continue
			var way := PhysicsRayQueryParameters3D.create(sill, to + Vector3(0, 1.3, 0), 0xFFFFFFFF, skip)
			if space.intersect_ray(way).is_empty():  # never through an inner wall
				return to
	return Vector3.INF


func _repaint_windows() -> void:
	for w in get_tree().get_nodes_in_group("windowed_walls"):
		w.set_states(window_looks(w.position, w.size))


# ---------------------------------------------------------------- corpses

## Host only. Makes room first: the oldest body goes.
func add_corpse(zombie_name: String, pos: Vector3, rot: float, crawler: bool = false) -> void:
	if not multiplayer.is_server():
		return
	while corpses.size() >= CORPSE.MAX:
		_remove_corpse.rpc(corpses.keys().reduce(func(a, b): return a if corpses[a]["born"] <= corpses[b]["born"] else b))
	_next_id += 1
	_add_corpse.rpc(_next_id - 1, {"name": zombie_name, "pos": pos, "rot": rot, "born": GameState.abs_hours(),
		"crawler": crawler})


@rpc("authority", "call_local", "reliable")
func _add_corpse(cid: int, body: Dictionary) -> void:
	corpses[cid] = body
	_make_corpse_node(cid)


@rpc("authority", "call_local", "reliable")
func _remove_corpse(cid: int) -> void:
	corpses.erase(cid)
	container_state.erase("body_%d" % cid)
	if _corpse_nodes.has(cid):
		if is_instance_valid(_corpse_nodes[cid]):
			_corpse_nodes[cid].queue_free()
		_corpse_nodes.erase(cid)


func _make_corpse_node(cid: int) -> void:
	var body: Dictionary = corpses[cid]
	var c := CORPSE.new()
	c.cid = cid
	c.zombie_name = body["name"]
	c.born = body["born"]
	c.crawler = body.get("crawler", false)
	c.position = body["pos"]
	c.rotation.y = body["rot"]
	add_child(c)
	_corpse_nodes[cid] = c


## Host. A player burned or buried a body. Inventories live on the clients: the last one reported must hold
## the tool.
@rpc("any_peer", "call_local", "reliable")
func request_dispose(cid: int, how: String) -> void:
	if not multiplayer.is_server() or not corpses.has(cid) or not CORPSE.SECONDS.has(how):
		return
	var p := entities.get_node_or_null(str(_sender()))
	var pos: Vector3 = corpses[cid]["pos"]
	if p == null or p.dead or not GEOM.same_level(p.position.y, pos.y) or p.position.distance_to(pos) > CORPSE.REACH + 1.0:
		return
	var item := "matches" if how == "burn" else "shovel"
	var held: Array = saved_players.get(_uid_of(_sender()), {}).get("inv", {}).get("stacks", [])
	if not held.any(func(s): return s["id"] == item):
		return
	if how == "burn":
		noise(pos, CORPSE.BURN_NOISE)
		_fire.rpc(pos)
	elif not can_bury(pos):
		return
	_remove_corpse.rpc(cid)


func can_bury(pos: Vector3) -> bool:
	return pos.y < 0.5 and not is_indoors(pos)


## Flames and smoke where a body burns.
@rpc("authority", "call_local", "reliable")
func _fire(pos: Vector3) -> void:
	var fire := Node3D.new()
	fire.position = pos
	fire.add_to_group("fires")
	for spec in [[Color(1.0, 0.5, 0.1), 0.18, 1.6, 0.6, true], [Color(0.25, 0.25, 0.25, 0.6), 0.35, 1.0, 3.0, false]]:
		var parts := CPUParticles3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3.ONE * float(spec[1])
		var mat := StandardMaterial3D.new()
		mat.albedo_color = spec[0]
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if spec[4]:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mesh.material = mat
		parts.mesh = mesh
		parts.amount = 16
		parts.lifetime = spec[3]
		parts.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		parts.emission_box_extents = Vector3(0.6, 0.05, 0.6)
		parts.direction = Vector3.UP
		parts.spread = 12.0
		parts.gravity = Vector3.ZERO
		parts.initial_velocity_min = spec[2] * 0.6
		parts.initial_velocity_max = spec[2]
		fire.add_child(parts)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.2)
	light.omni_range = 7.0
	light.position.y = 0.8
	fire.add_child(light)
	add_child(fire)
	get_tree().create_timer(CORPSE.FIRE_SECONDS).timeout.connect(func():
		if is_instance_valid(fire):
			fire.queue_free())


# ---------------------------------------------------------------- containers, items, water

@rpc("authority", "call_local", "reliable")
func _wrecks_opened(cids: Array) -> void:
	for cid in cids:
		opened_trunks[str(cid)] = true


@rpc("any_peer", "call_local", "reliable")
func open_container(cid: String, table: String) -> void:
	if not multiplayer.is_server():
		return
	if cid.begins_with("s_"):
		_open_storage(_sender(), cid)
		return
	if cid.begins_with("body_"):  # the pockets of a body
		var body: Dictionary = corpses.get(int(cid.substr(5)), {})
		if body.is_empty():
			return
		if not container_state.has(cid):
			container_state[cid] = {"items": Extras.body_items(ItemDB, str(body["name"]), GameState.world_seed, cid)}
		_send_container(_sender(), cid)
		return
	if cid.begins_with("wreck_") and not container_state.has(cid) and Extras.stuck(GameState.world_seed, cid):
		noise(Extras.wreck_pos(cid), BreakIn.NOISE["pry"])  # a jammed lid comes up loudly
	var meta: Dictionary = container_meta.get(cid, {})
	if not meta.is_empty():
		table = str(meta["table"])  # the host's data wins over what the client sent
	if not container_state.has(cid):
		var at := Vector3.INF
		if not meta.is_empty():
			var mp0: Vector2 = meta["pos"]
			at = Vector3(mp0.x, int(meta["floor"]) * GEOM.STOREY, mp0.y)
		var items := _fill(cid, table, meta.get("tags", []), meta.get("stock", []), at, 0)
		for kid in key_slots.get(cid, []):
			items.append(ItemDB.make_stack(str(kid), 1))  # a vehicle key hidden here
		key_slots.erase(cid)
		container_state[cid] = {"items": items}
		if cid.begins_with("wreck_"):
			_wrecks_opened.rpc([cid])
	if cid.ends_with("_trunk") and vehicle_state.has(cid.trim_suffix("_trunk")):
		vehicle_state[cid.trim_suffix("_trunk")]["touched"] = true  # its trunk is kept: so is the car, where it is
	var st: Dictionary = container_state[cid]
	if not meta.is_empty() and not st.has("pos"):
		var mp: Vector2 = meta["pos"]
		st["kind"] = meta["kind"]
		st["table"] = meta["table"]
		st["tags"] = meta["tags"]
		st["pos"] = [mp.x, mp.y]
		if not meta.get("stock", []).is_empty():
			st["stock"] = meta["stock"]
	if str(meta.get("kind", st.get("kind", ""))) in CONTAINER_SCRIPT.STORABLE:
		st["cap"] = CONTAINER_SCRIPT.FURNITURE_CAP  # also one searched before furniture could hold things
	_send_container(_sender(), cid)


## What container `cid` is filled with: a roll of its table, then what it must hold. `at` is Vector3.INF if not
## known, `fills` counts the refills so that each one rolls anew.
func _fill(cid: String, table: String, tags: Array, stock: Array, at: Vector3, fills: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(GameState.world_seed ^ (cid if fills == 0 else "%s#%d" % [cid, fills]).hash()) + 1
	var items: Array = ItemDB.roll_loot(table, rng, _scarcity(), tags)
	if at != Vector3.INF:
		Medicine.apply(map, GameState.world_seed, cid, at, items)
	for want in stock:
		ItemDB.add_to_stacks(items, str(want[0]), int(want[1]), 0)
	return items


## Host, with the "refill" rule on: a searched container of the map that has been emptied fills up again, never
## while a player is near. One that still holds something is left alone: it may be what a player stored.
func _refill_containers() -> void:
	if not Net.rules["refill"]:
		return
	var now := GameState.abs_hours()
	for cid: String in container_state:
		var st: Dictionary = container_state[cid]
		if cid.begins_with("s_") or str(st.get("table", "")) == "" or not st.has("pos"):
			continue
		if not st["items"].is_empty():
			st.erase("emptied")
			continue
		if not st.has("emptied"):
			st["emptied"] = now
		if now - float(st["emptied"]) < REFILL_HOURS or _player_within(Vector2(st["pos"][0], st["pos"][1]), REFILL_CLEAR):
			continue
		st.erase("emptied")
		st["fills"] = int(st.get("fills", 0)) + 1
		st["items"] = _fill(cid, st["table"], st.get("tags", []), st.get("stock", []),
			Vector3(st["pos"][0], 0.0, st["pos"][1]), st["fills"])
		_forget_empty.rpc(cid)


func _player_within(at: Vector2, radius: float) -> bool:
	return get_tree().get_nodes_in_group("players").any(func(p): return Vector2(p.position.x, p.position.z).distance_to(at) <= radius)


## Sends a container's contents to one player. `cap` is the carrying capacity in kg of player storage and searchable furniture, 0 otherwise.
func _send_container(who: int, cid: String) -> void:
	var st: Dictionary = container_state.get(cid, {})
	_show_container.rpc_id(who, cid, st.get("items", []), float(st.get("cap", 0.0)))


## Host: `who` has changed what is in `cid`. Everyone else who could have it open gets the new list.
func _share_container(who: int, cid: String) -> void:
	var st: Dictionary = container_state.get(cid, {})
	var peers: Array = _ready_peers.keys()
	if not Net.dedicated:
		peers.append(1)
	for peer in peers:
		if peer != who and entities.has_node(str(peer)) and _can_reach_container(peer, cid):
			_show_container.rpc_id(peer, cid, st.get("items", []), float(st.get("cap", 0.0)), true)


## `refresh`: someone else changed it. It is only redrawn if this player has it open.
@rpc("authority", "call_local", "reliable")
func _show_container(cid: String, contents: Array, cap: float, refresh := false) -> void:
	if contents.is_empty():
		_empty_seen[cid] = true
	else:
		_empty_seen.erase(cid)
	var p := local_player()
	if p and (not refresh or p.hud.is_showing(cid)):
		p.hud.show_container(cid, contents, cap, container_kind(cid), str(container_meta.get(cid, {}).get("table", "")))
		p.open_thing(cid)


## The kind of the container `cid`, "" if unknown here. Told from what every peer has, so it is not sent.
func container_kind(cid: String) -> String:
	if cid.begins_with("s_"):
		return str(built.get(int(cid.substr(2)), {}).get("type", ""))
	if cid.begins_with("body_"):
		return "body"
	if cid.begins_with("wreck_") or cid.ends_with("_trunk"):
		return "trunk"
	return str(container_meta.get(cid, {}).get("kind", ""))


@rpc("any_peer", "call_local", "reliable")
func take_from_container(cid: String, idx: int, count: int = -1, expect_id: String = "") -> void:
	if not multiplayer.is_server():
		return
	var st: Dictionary = container_state.get(cid, {})
	var arr: Array = st.get("items", [])
	var who := _sender()
	if not _can_reach_container(who, cid):
		return
	# The list may have changed since the player's screen drew it (another player took something).
	if idx < 0 or idx >= arr.size() or (expect_id != "" and str(arr[idx]["id"]) != expect_id):
		_send_container(who, cid)
		return
	var s: Dictionary = arr[idx]
	var n: int = int(s["count"]) if count <= 0 else mini(count, int(s["count"]))
	var dur: int = int(s["dur"])
	if n < int(s["count"]):
		s["count"] = int(s["count"]) - n
	else:
		arr.remove_at(idx)
	_grant_loot.rpc_id(who, s["id"], n, dur, float(s.get("t", 0.0)))
	_send_container(who, cid)
	_share_container(who, cid)
	_after_take(cid)


## A player eats, drinks or takes one out of a storage without carrying it. If someone else got it first, nothing happens.
@rpc("any_peer", "call_local", "reliable")
func use_from_container(cid: String, item_id: String, t: float) -> void:
	if not multiplayer.is_server():
		return
	var who := _sender()
	if not _can_reach_container(who, cid) or str(ItemDB.info(item_id).get("type", "")) not in ["food", "drink", "medical"]:
		return
	var arr: Array = container_state.get(cid, {}).get("items", [])
	for i in arr.size():
		var s: Dictionary = arr[i]
		if str(s["id"]) != item_id or not is_equal_approx(float(s.get("t", 0.0)), t):
			continue
		var dur := int(s["dur"])
		s["count"] = int(s["count"]) - 1
		if int(s["count"]) <= 0:
			arr.remove_at(i)
		if item_id in ["water_bottle", "dirty_water", "dirty_tap_water"]:  # the empty takes its place
			if int(s["count"]) <= 0:
				arr.insert(i, ItemDB.make_stack("water_bottle_empty", 1))
			else:
				ItemDB.add_to_stacks(arr, "water_bottle_empty", 1, 0)
		_used_from_container.rpc_id(who, item_id, dur, t)
		_show_container.rpc_id(who, cid, arr, float(container_state[cid].get("cap", 0.0)), true)  # redrawn only if open
		_share_container(who, cid)
		_after_take(cid)
		return


@rpc("authority", "call_local", "reliable")
func _used_from_container(item_id: String, dur: int, t: float) -> void:
	var p := local_player()
	if p:
		p.used_from_storage(item_id, dur, t)


## Take everything that fits in `free` kg (the player's spare carrying weight), optionally one category only.
@rpc("any_peer", "call_local", "reliable")
func take_all(cid: String, free: float, cat: String) -> void:
	if multiplayer.is_server():
		_do_take_all(_sender(), cid, free, cat)


func _do_take_all(who: int, cid: String, free: float, cat: String) -> Dictionary:
	if not _can_reach_container(who, cid):
		return {"taken": [], "left": 0}
	var st: Dictionary = container_state.get(cid, {})
	var arr: Array = st.get("items", [])
	if not ItemDB.CATEGORIES.has(cat):
		cat = ""
	var r: Dictionary = ItemDB.take_fitting(arr, clampf(free, 0.0, 200.0), cat)
	if r["taken"].is_empty():
		_toast.rpc_id(who, "Too heavy to carry anything more" if int(r["left"]) > 0 else "Nothing to take")
		return r
	_grant_many.rpc_id(who, r["taken"], int(r["left"]))
	_send_container(who, cid)
	_share_container(who, cid)
	_after_take(cid)
	return r


@rpc("authority", "call_local", "reliable")
func _grant_many(stacks: Array, left: int) -> void:
	var p := local_player()
	if p == null:
		return
	var total := 0
	var lost := 0
	for s in stacks:
		var n: int = int(s["count"])
		if int(ItemDB.info(str(s["id"])).get("stack", 1)) > 1 and randf() < 0.06 * p.skills.lvl("survival"):
			n += 1
		var added: int = p.inv.add(str(s["id"]), n, int(s["dur"]), float(s.get("t", 0.0)))
		total += added
		if added < n:
			lost += n - added
			request_drop.rpc_id(1, str(s["id"]), n - added, int(s["dur"]), p.position, float(s.get("t", 0.0)))
	Sfx.play("pickup")
	var msg := "Took %d item%s" % [total, "" if total == 1 else "s"]
	if left + lost > 0:
		msg += ". Too heavy: %d left behind" % (left + lost)
	p.toast(msg)


# --- player storage (crate, locker) and loot bags. Contents live in container_state["s_<built id>"].

func _uid_of(peer: int) -> String:
	if peer == 1 and not Net.dedicated:
		return Net.player_uid
	return str(Net.peer_uids.get(peer, ""))


## The state of a storage object's contents, created on first use. {} if there is no such object.
func _storage_state(cid: String) -> Dictionary:
	var bid := int(cid.substr(2))
	var b: Dictionary = built.get(bid, {})
	if b.is_empty():
		return {}
	var type: String = str(b["type"])
	if type == "crate" or type == "locker":
		if not container_state.has(cid):
			container_state[cid] = {"items": [], "cap": float(ItemDB.STORAGE_CAP[type])}
		return container_state[cid]
	if type == "lootbag":
		return container_state.get(cid, {})
	return {}


func _open_storage(who: int, cid: String) -> void:
	var st := _storage_state(cid)
	if st.is_empty():
		return
	var b: Dictionary = built[int(cid.substr(2))]
	if b["type"] == "lootbag":
		var e: Dictionary = b["extra"]
		var wait: float = float(e["locked_until"]) - GameState.abs_hours()
		if wait > 0.0 and str(bag_owners.get(int(cid.substr(2)), "")) != _uid_of(who):
			_toast.rpc_id(who, "This backpack belongs to someone else. It opens to everyone in %d h." % ceili(wait))
			return
	_send_container(who, cid)


## A player puts items into a crate, locker or searchable furniture. The client has already taken them out of its bag.
## What does not fit goes back to the player.
@rpc("any_peer", "call_local", "reliable")
func store_in_container(cid: String, item_id: String, count: int, dur: int, t: float = 0.0) -> void:
	if not multiplayer.is_server():
		return
	var who := _sender()
	var st: Dictionary = _storage_state(cid) if cid.begins_with("s_") else container_state.get(cid, {})
	var inf := ItemDB.info(item_id)
	if inf.is_empty() or count <= 0:
		return
	if not st.has("cap"):
		_grant.rpc_id(who, item_id, count, dur, t)  # not a storage object: give it back
		return
	var unit: float = float(inf.get("weight", 0.1))
	var room: float = float(st["cap"]) - ItemDB.stacks_weight(st["items"])
	var fit: int = count if unit <= 0.0 else clampi(int(floor(room / unit + 0.0001)), 0, count)
	if fit > 0:
		ItemDB.add_to_stacks(st["items"], item_id, fit, dur, t)
		_forget_empty.rpc(cid)
	if fit < count:
		_grant.rpc_id(who, item_id, count - fit, dur, t)
		_toast.rpc_id(who, "Full: %d left in your bag" % (count - fit))
	_send_container(who, cid)
	_share_container(who, cid)


## Something was stored: whoever saw this container empty no longer knows it is.
@rpc("authority", "call_local", "reliable")
func _forget_empty(cid: String) -> void:
	_empty_seen.erase(cid)


## A loot bag disappears once its last item is taken.
func _after_take(cid: String) -> void:
	if not cid.begins_with("s_"):
		return
	var bid := int(cid.substr(2))
	if built.has(bid) and built[bid]["type"] == "lootbag" and container_state.get(cid, {}).get("items", [1]).is_empty():
		container_state.erase(cid)
		_remove_built.rpc(bid)


## Host: drops a loot bag holding `items` (stacks) at `pos` for the player with device uid `owner`.
## Phase 8 calls this when a character dies. Returns the built id.
func spawn_loot_bag(pos: Vector3, owner: String, items: Array) -> int:
	var bid := _next_id
	_next_id += 1
	var now := GameState.abs_hours()
	var extra := {"locked_until": now + ItemDB.LOOT_BAG_OWNER_HOURS,
		"despawn": now + ItemDB.LOOT_BAG_OWNER_HOURS + ItemDB.LOOT_BAG_OPEN_HOURS}
	if player_colors.has(owner):
		extra["color"] = player_colors[owner]  # the index only: the uid never leaves the host
	container_state["s_%d" % bid] = {"items": _norm_stacks(items)}
	bag_owners[bid] = owner
	_apply_built.rpc(bid, "lootbag", _on_floor(pos), 0.0, 1, extra)
	return bid


## True if this client saw the container empty. Containers never refill, so the memory does not expire.
func is_known_empty(cid: String) -> bool:
	return _empty_seen.has(cid)


func _scarcity() -> float:
	return clampf((GameState.day - 1) * 0.02, 0.0, 0.4)


## Loot from a container: the survival skill gives 6% per level to find one extra of a stackable item.
@rpc("authority", "call_local", "reliable")
func _grant_loot(item_id: String, count: int, dur: int, t: float = 0.0) -> void:
	var p := local_player()
	if p and int(ItemDB.info(item_id).get("stack", 1)) > 1 and randf() < 0.06 * p.skills.lvl("survival"):
		count += 1
		p.toast("Found an extra one")
	_grant(item_id, count, dur, t)


@rpc("authority", "call_local", "reliable")
func _grant(item_id: String, count: int, dur: int, t: float = 0.0) -> void:
	var p := local_player()
	if p == null:
		return
	var added: int = p.inv.add(item_id, count, dur, t)
	Sfx.play("pickup")
	if added < count:
		p.toast("Too heavy, dropped some")
		request_drop.rpc_id(1, item_id, count - added, dur, p.position, t)
	else:
		p.toast("+%d %s" % [count, ItemDB.item_name(item_id)])


## Host: the same line below the clock for everyone.
func tell_all(text: String) -> void:
	for peer in _ready_peers:
		_toast.rpc_id(peer, text)
	if local_player():
		_toast(text)


@rpc("authority", "call_local", "reliable")
func _toast(text: String) -> void:
	var p := local_player()
	if p:
		p.toast(text)


@rpc("any_peer", "call_local", "reliable")
func request_water() -> void:  # tap water, drunk on the spot or into an empty bottle
	if not multiplayer.is_server():
		return
	if GameState.grid_water():
		_tap_water.rpc_id(_sender())
	else:
		_toast.rpc_id(_sender(), "The taps are dry. The water supply has failed.")


@rpc("authority", "call_local", "reliable")
func _tap_water() -> void:
	var p := local_player()
	if p:
		p.use_tap()


## `pos` dropped onto the floor nearest to it: where a dropped item or bag lies. Nothing lies on a flight, where it
## would be buried in the steps or float over them: it goes to the nearer end, beside the middle so as not to block it.
func _on_floor(pos: Vector3) -> Vector3:
	var s := flight_at(pos)
	if s.is_empty():
		return Vector3(pos.x, GEOM.floor_of(pos.y) * GEOM.STOREY, pos.z)
	var low := int(s["floor"])
	var top := pos.y > (low + 0.5) * GEOM.STOREY
	var f := low + (1 if top else 0)
	var places := _end_places(s, top)
	var at: Vector3 = places[0]
	for p in [places[1], places[2]]:
		if not is_solid_cell(_cell(p), f):
			at = p
			break
	return Vector3(at.x, f * GEOM.STOREY, at.z)


@rpc("any_peer", "call_local", "reliable")
func request_drop(item_id: String, count: int, dur: int, pos: Vector3, t: float = 0.0) -> void:
	if not multiplayer.is_server():
		return
	var gid := _next_id
	_next_id += 1
	_apply_ground.rpc(gid, item_id, count, dur, _on_floor(pos), t)


@rpc("authority", "call_local", "reliable")
func _apply_ground(gid: int, item_id: String, count: int, dur: int, pos: Vector3, t: float = 0.0) -> void:
	ground[gid] = {"id": item_id, "count": count, "dur": dur, "pos": pos, "t": t}
	_make_ground_node(gid)


func _make_ground_node(gid: int) -> void:
	if _ground_nodes.has(gid):
		return
	var g: Dictionary = ground[gid]
	var node := GROUND_SCRIPT.new()
	node.gid = gid
	node.item_id = g["id"]
	node.mods = ItemDB.mods_of(int(g["dur"]))
	node.count = g["count"]
	node.position = g["pos"]
	dynamic_root.add_child(node)
	_ground_nodes[gid] = node


@rpc("any_peer", "call_local", "reliable")
func request_pickup(gid: int) -> void:
	if not multiplayer.is_server() or not ground.has(gid):
		return
	var g: Dictionary = ground[gid]
	if not _can_reach(_sender(), g["pos"]):
		return
	_remove_ground.rpc(gid)
	_grant.rpc_id(_sender(), g["id"], g["count"], g["dur"], float(g.get("t", 0.0)))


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
	if type == "crop" or pos.y > 0.1:  # the path grid is the ground: a bag upstairs blocks nothing there
		return []
	if type != "wall":
		return [Vector2i(fx, fz)]
	if absf(sin(rot)) > 0.5:  # runs along z
		return [Vector2i(fx, fz - 1), Vector2i(fx, fz), Vector2i(fx, fz + 1)]
	return [Vector2i(fx - 1, fz), Vector2i(fx, fz), Vector2i(fx + 1, fz)]


## The ground a thing of `type` at `pos` takes up, in metres.
func _place_area(type: String, pos: Vector3, rot: float) -> Rect2:
	var size := Vector2.ONE
	if type == "wall":
		size = Vector2(1, 3) if absf(sin(rot)) > 0.5 else Vector2(3, 1)
	return Rect2(Vector2(floorf(pos.x) + 0.5, floorf(pos.z) + 0.5) - size * 0.5, size)


## True if a wall, furniture, a vehicle or a built thing already stands where this would go. People do not count.
func place_blocked(type: String, pos: Vector3, rot: float) -> bool:
	var area := _place_area(type, pos, rot).grow(-0.2)  # a wall on the cell edge reaches 0.15 into it
	for bid in built:
		var b: Dictionary = built[bid]
		if b["type"] != "lootbag" and GEOM.same_level(b["pos"].y, pos.y) and area.intersects(_place_area(b["type"], b["pos"], b["rot"])):
			return true
	var shape := BoxShape3D.new()
	shape.size = Vector3(area.size.x, 1.2, area.size.y)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform.origin = Vector3(area.get_center().x, pos.y + 0.9, area.get_center().y)
	return get_world_3d().direct_space_state.intersect_shape(query).any(func(h):
		var col: Node = h["collider"]
		return not (col.is_queued_for_deletion() or col.is_in_group("players") or col.is_in_group("zombies")))


## The item that places a thing of `type`, "" if none.
func _placing_item(type: String, extra: Dictionary) -> String:
	for id in ItemDB.ITEMS:
		var info: Dictionary = ItemDB.ITEMS[id]
		if info.get("action", "") == type or (type == "crop" and info.get("crop", "") == str(extra.get("kind", ""))):
			return id
	return ""


@rpc("any_peer", "call_local", "reliable")
func request_place(type: String, pos: Vector3, rot: float, hp_bonus: int, extra: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	if pos.y > 0.1:
		return  # building and placing are ground floor only
	var hp := 1
	match type:
		"wall":
			hp = _built_hp(WALL_HP + clampi(hp_bonus, 0, 60))
		"barrel":
			hp = BARREL_HP
		"generator":
			hp = GENERATOR_HP
		"crop":
			hp = 1
		"campfire", "crate", "locker", "workbench":
			hp = BARREL_HP
		_:
			return
	if place_blocked(type, pos, rot):  # someone else got there first: hand it back
		var item := _placing_item(type, extra)
		if item != "":
			_grant.rpc_id(_sender(), item, 1, 0)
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
	bag_owners.erase(bid)
	if built.has(bid):
		var b: Dictionary = built[bid]
		_set_cells(_built_cells(b["type"], b["pos"], b["rot"]), false)
	built.erase(bid)
	if _built_nodes.has(bid):
		_built_nodes[bid].queue_free()
		_built_nodes.erase(bid)


@rpc("any_peer", "call_local", "reliable")
func request_barrel(bid: int) -> void:
	if not multiplayer.is_server() or not built.has(bid) or not _can_reach(_sender(), built[bid]["pos"]):
		return
	var e: Dictionary = built[bid]["extra"]
	var n := int(float(e.get("water", 0.0)))
	if n <= 0:
		_toast.rpc_id(_sender(), "The barrel is empty. It fills slowly, faster in rain.")
		return
	e["water"] = float(e["water"]) - n
	_apply_extra.rpc(bid, e)
	_grant.rpc_id(_sender(), "dirty_water", n, 0)  # rain water: boil it at a fire or stove first


@rpc("any_peer", "call_local", "reliable")
func request_gen(bid: int, refuel: bool) -> void:
	if not multiplayer.is_server() or not built.has(bid) or built[bid]["type"] != "generator" \
			or not _can_reach(_sender(), built[bid]["pos"]):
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
	var rain_fill: float = {"rain": 0.5, "storm": 1.0}.get(GameState.weather, 0.0)
	for cid in corpses.keys():
		if GameState.abs_hours() - corpses[cid]["born"] >= CORPSE.GONE_HOURS:
			_remove_corpse.rpc(cid)
	for bid in built.keys():
		var b: Dictionary = built[bid]
		var e: Dictionary = b["extra"]
		if b["type"] == "lootbag":
			if GameState.abs_hours() >= float(e["despawn"]):
				container_state.erase("s_%d" % bid)
				_remove_built.rpc(bid)
		elif b["type"] == "barrel":
			var before := int(float(e.get("water", 0.0)))
			e["water"] = minf(BARREL_MAX, float(e.get("water", 0.0)) + 0.1 + rain_fill)
			if int(float(e["water"])) != before:
				_apply_extra.rpc(bid, e)
		elif b["type"] == "generator" and e.get("on", false):
			e["fuel"] = maxf(0.0, float(e.get("fuel", 0.0)) - 0.2)
			if float(e["fuel"]) <= 0.0:
				e["on"] = false
			_apply_extra.rpc(bid, e)
			noise(b["pos"], GENERATOR_RANGE)


# ---------------------------------------------------------------- vehicles

## Host: reads the chunks around the players, nearest first, and adds the vehicles that start there.
func _discover_tick() -> void:
	var todo := {}  # chunk -> squared distance to the nearest player
	for p in get_tree().get_nodes_in_group("players"):
		var pc: Vector2i = MAP.chunk_of(p.position)
		for dx in range(-DISCOVER_RANGE, DISCOVER_RANGE + 1):
			for dz in range(-DISCOVER_RANGE, DISCOVER_RANGE + 1):
				var c := pc + Vector2i(dx, dz)
				if not _discovered.has(c) and map.in_bounds(c):
					todo[c] = mini(todo.get(c, 1 << 30), dx * dx + dz * dz)
	var order := todo.keys()
	order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return todo[a] < todo[b])
	var t0 := Time.get_ticks_usec()
	var waiting := 0
	for c in order:
		if not _discover_vehicles(c):
			waiting += 1
		if waiting >= DISCOVER_WAITING or Time.get_ticks_usec() - t0 > DISCOVER_USEC:
			break


## Host: adds the vehicles that start in `chunk` and hides their keys. False while a plan it needs is still being
## read on a worker thread: call again later.
func _discover_vehicles(chunk: Vector2i) -> bool:
	if _discovered.has(chunk) or not map.in_bounds(chunk):
		return true
	var here := _spawns_of(chunk)
	if here.is_empty():
		return false
	var found: Array = here["vehicles"]
	var containers: Array = []
	if not found.is_empty():
		var waiting := false
		for dx in range(-KEY_REACH, KEY_REACH + 1):
			for dz in range(-KEY_REACH, KEY_REACH + 1):
				var c := chunk + Vector2i(dx, dz)
				if not map.in_bounds(c):
					continue
				var near := _spawns_of(c)
				if near.is_empty():
					waiting = true  # go on, so that every missing plan is asked for now
				else:
					containers.append_array(near["containers"])
		if waiting:
			return false
	var starters := {}
	if not found.is_empty() and not _find_starters(chunk, starters):
		return false
	var fresh := {}
	for v in found:
		var vid: String = v["id"]
		if vehicle_state.has(vid):
			continue  # from a save, which has its key already
		if _saved_cars.values().any(func(at: Vector3) -> bool: return at.distance_to(v["pos"]) < SAVED_CAR_GAP):
			continue  # a car of the save stands here
		var type := str(v.get("type", "sedan"))
		var full := float(VehicleDB.stats(type)["hp"])
		var hp := float(v.get("hp", full))
		var fuel := float(v["fuel"])
		if starters.has(vid):  # open, whole and fuelled
			v = v.merged({"locked": false}, true)
			hp = full
			fuel = maxf(fuel, float(VehicleDB.stats(type)["max_fuel"]) * 0.7)
		var cid := VehicleSpawn.key_container(GameState.world_seed, v, containers)
		vehicle_state[vid] = {"type": type, "seats": _new_seats(type), "hp": hp, "flipped": false,
			"keyed": cid != "", "locked": cid != "", "pos": v["pos"], "rot": v["rot"], "fuel": fuel, "driver": 0, "touched": false}
		fresh[vid] = vehicle_state[vid]
		if cid != "" and not keys_hidden.has(vid):
			_hide_key(cid, VehicleDB.key_id(type, vid))
			keys_hidden[vid] = true
	_discovered[chunk] = true
	if not fresh.is_empty():
		for peer in _ready_peers:
			_add_vehicles.rpc_id(peer, fresh)
	return true


## Puts in `out` the ids of the cars of `chunk` that are the nearest to a spawn point: every start has one that
## runs. False while a plan it needs is still being read.
func _find_starters(chunk: Vector2i, out: Dictionary) -> bool:
	var ready := true
	for spawn: Vector3 in map.spawn_points:
		var home: Vector2i = MAP.chunk_of(spawn)
		if maxi(absi(home.x - chunk.x), absi(home.y - chunk.y)) > STARTER_REACH:
			continue
		var best := ""
		var near := INF
		for dx in range(-STARTER_REACH, STARTER_REACH + 1):
			for dz in range(-STARTER_REACH, STARTER_REACH + 1):
				var c := home + Vector2i(dx, dz)
				if not map.in_bounds(c):
					continue
				var here := _spawns_of(c)
				if here.is_empty():
					ready = false
					continue
				for v in here["vehicles"]:
					var d: float = (v["pos"] as Vector3).distance_to(spawn)
					if d < near or d == near and str(v["id"]) < best:
						near = d
						best = str(v["id"])
		if best != "":
			out[best] = true
	return ready


## The vehicles and lootable containers of one chunk, {} while its plan is not read yet.
func _spawns_of(c: Vector2i) -> Dictionary:
	if _spawn_data.has(c):
		return _spawn_data[c]
	if not map.plan_ready(c):
		map.request_plan(c)
		return {}
	var plan: Dictionary = map.plan(c)
	var containers: Array = []
	for ct in plan["containers"]:
		if str(ct["table"]) != "" and str(ct["table"]) != "bed":
			containers.append({"id": ct["id"], "pos": ct["pos"]})
	_spawn_data[c] = {"vehicles": plan["vehicles"], "containers": containers}
	if not _chunks.has(c) and not _wanted.has(c):
		map.drop_plan(c)  # only read for this: keep memory flat
	return _spawn_data[c]


## A key waits in key_slots for the first opening of its container, or goes straight in if that has happened.
func _hide_key(cid: String, kid: String) -> void:
	if container_state.has(cid):
		container_state[cid]["items"].append(ItemDB.make_stack(kid, 1))
		return
	if not key_slots.has(cid):
		key_slots[cid] = []
	key_slots[cid].append(kid)


## Clients: vehicles the host discovered after we joined.
@rpc("authority", "reliable")
func _add_vehicles(states: Dictionary) -> void:
	for vid in states:
		if not vehicle_state.has(vid):
			vehicle_state[vid] = states[vid]


## Host, once a second: make the vehicles near players, free the parked empty ones far from everybody.
func _stream_vehicles() -> void:
	var spots: Array = []
	for e in entities.get_children():
		if e.is_in_group("players"):
			spots.append(Vector2(e.position.x, e.position.z))
	for vid in vehicle_state:
		var p := _vehicle_pos(vid)
		var here := Vector2(p.x, p.z)
		var nearest := INF
		for sp in spots:
			nearest = minf(nearest, here.distance_to(sp))
		var live := _vehicle_nodes.has(vid)
		if not live and nearest <= STREAM_IN:
			_stream_vehicle.rpc(vid, true)
		elif live and nearest > STREAM_OUT and _vehicle_idle(vid):
			_stream_vehicle.rpc(vid, false)


func _vehicle_idle(vid: String) -> bool:
	var st: Dictionary = vehicle_state[vid]
	for s in st["seats"]:
		if int(s) != 0:
			return false
	var v: Node3D = _vehicle_nodes.get(vid)
	return v == null or v._est_speed < 0.2


## Everyone: a vehicle comes into range (node made from its saved state) or leaves it (node freed).
@rpc("authority", "call_local", "reliable")
func _stream_vehicle(vid: String, on: bool) -> void:
	if not vehicle_state.has(vid):
		return
	if on:
		_make_vehicle(vid)
		return
	var v: Node3D = _vehicle_nodes.get(vid)
	if v == null:
		return
	if multiplayer.is_server():  # the host's copy is the truth for the save: keep its state in step before it goes
		var st: Dictionary = vehicle_state[vid]
		if v.position.distance_to(st["pos"]) > 0.05 or absf(angle_difference(v.rotation.y, float(st["rot"]))) > 0.02:
			st["touched"] = true  # pushed since it was parked
		st["pos"] = v.position
		st["rot"] = v.rotation.y
	_vehicle_nodes.erase(vid)
	v.queue_free()


func _make_vehicle(vid: String) -> void:
	if _vehicle_nodes.has(vid):
		return
	var st: Dictionary = vehicle_state[vid]
	var v := VEHICLE_SCRIPT.new()
	v.name = vid  # same node path on every peer, needed for replication
	v.id = vid
	v.type = str(st.get("type", "sedan"))
	v.fuel = st["fuel"]
	v.hp = float(st.get("hp", 100.0))
	v.keyed = bool(st.get("keyed", false))
	v.locked = bool(st.get("locked", false))
	v.flipped = bool(st.get("flipped", false))
	v.position = st["pos"]
	v.rotation.y = st["rot"]
	dynamic_root.add_child(v)
	var seats: Array = st.get("seats", [])
	for i in seats.size():
		if int(seats[i]) != 0:
			v.set_seat(i, int(seats[i]))
	_vehicle_nodes[vid] = v


func _new_seats(type: String) -> Array:
	var a: Array = []
	a.resize(int(VehicleDB.stats(type)["seats"]))
	a.fill(0)
	return a


## Id of the vehicle a peer sits in, "" if none.
func _vehicle_of(peer: int) -> String:
	for vid in vehicle_state:
		if (vehicle_state[vid]["seats"] as Array).has(peer):
			return vid
	return ""


func _vehicle_pos(vid: String) -> Vector3:
	var v: Node3D = _vehicle_nodes.get(vid)
	return v.position if v else (vehicle_state[vid]["pos"] as Vector3)


@rpc("any_peer", "call_local", "reliable")
func request_enter(vid: String, has_key: bool) -> void:
	if not multiplayer.is_server() or not vehicle_state.has(vid):
		return
	var who := _sender()
	if _vehicle_of(who) != "":
		return
	var pl := entities.get_node_or_null(str(who))
	var vpos := _vehicle_pos(vid)
	if pl == null or pl.dead or Vector2(pl.position.x - vpos.x, pl.position.z - vpos.z).length() > VEHICLE_ENTER_RANGE:
		return
	var vst: Dictionary = vehicle_state[vid]
	if bool(vst["flipped"]):
		return
	if bool(vst["locked"]):
		if not has_key:
			_toast.rpc_id(who, "The vehicle is locked")
			return
		_apply_lock.rpc(vid, true, false)  # the key opens it, and it stays open while somebody is inside
	var free: int = (vehicle_state[vid]["seats"] as Array).find(0)  # the driver seat first
	if free < 0:
		_toast.rpc_id(who, "No free seat")
		return
	_apply_seat.rpc(vid, free, who)


## Everyone: `peer` now holds `seat` of vehicle `vid` (0 frees it). The peer itself gets into the car.
@rpc("authority", "call_local", "reliable")
func _apply_seat(vid: String, seat: int, peer: int) -> void:
	if not vehicle_state.has(vid):
		return
	var st: Dictionary = vehicle_state[vid]
	var seats: Array = st["seats"]
	if seat < 0 or seat >= seats.size():
		return
	var moved: bool = int(seats[seat]) != peer
	seats[seat] = peer
	st["touched"] = true
	if seat == 0:
		st["driver"] = peer
	var v: Node3D = _vehicle_nodes.get(vid)
	if v:
		v.set_seat(seat, peer)
		if moved and not bool(v.stats.get("open", false)):
			Sfx.play("car_door", v.position)  # in or out; open seats have no door
		if seat == 0 and peer != 0 and multiplayer.is_server() and v.engine_ok():
			noise(v.position, VehicleSim.start_noise_radius(v.stats))  # starting the engine is heard
	if peer == 0 and multiplayer.is_server() and bool(st["keyed"]) and not bool(st["locked"]) and seats.count(0) == seats.size():
		_apply_lock.rpc(vid, true, true)  # the last one out locks it again
	if peer != 0 and peer == multiplayer.get_unique_id():
		var p := local_player()
		if p and v:
			p.enter_vehicle(v, seat)


## A rider asks to leave. The driver also reports where the car stopped and how much fuel and hp are left.
@rpc("any_peer", "call_local", "reliable")
func request_exit(vid: String, seat: int, pos: Vector3, rot: float, fuel: float, hp: float) -> void:
	if not multiplayer.is_server() or not vehicle_state.has(vid):
		return
	var seats: Array = vehicle_state[vid]["seats"]
	if seat < 0 or seat >= seats.size() or int(seats[seat]) != _sender():
		return
	if seat == 0:
		var here := _vehicle_pos(vid)
		if Vector2(pos.x - here.x, pos.z - here.z).length() > 5.0:
			pos = here  # a client cannot move the car by reporting a faraway stop
			var v: Node3D = _vehicle_nodes.get(vid)
			rot = v.rotation.y if v else rot
		_apply_park.rpc(vid, Vector3(pos.x, 0.0, pos.z), rot, clampf(fuel, 0.0, float(vehicle_state[vid]["fuel"])), clampf(hp, 0.0, float(vehicle_state[vid]["hp"])))
	_apply_seat.rpc(vid, seat, 0)


## Everyone: the car stands at this place with this much fuel and hp (both only get less while driving).
@rpc("authority", "call_local", "reliable")
func _apply_park(vid: String, pos: Vector3, rot: float, fuel: float, hp: float) -> void:
	if not vehicle_state.has(vid):
		return
	var st: Dictionary = vehicle_state[vid]
	st["pos"] = pos
	st["rot"] = rot
	st["fuel"] = fuel
	st["hp"] = hp
	st["touched"] = true
	var v: Node3D = _vehicle_nodes.get(vid)
	if v:
		v.position = pos
		v.rotation.y = rot
		v.fuel = fuel
		v.hp = hp


## Host, once a second: every running engine makes noise that zombies hear. Quiet at idle, loud at speed.
func _vehicle_noise_tick() -> void:
	for vid in _vehicle_nodes:
		var v: Node3D = _vehicle_nodes[vid]
		if v.driver != 0 and v.engine_ok():
			noise(v.position, VehicleSim.noise_radius(v._est_speed, v.stats, v.hp))


## The driver sounds the horn. It carries far, which makes it a lure as well as a warning.
@rpc("any_peer", "call_local", "reliable")
func request_horn(vid: String) -> void:
	if not multiplayer.is_server() or not vehicle_state.has(vid):
		return
	var seats: Array = vehicle_state[vid]["seats"]
	if seats.is_empty() or int(seats[0]) != _sender():
		return
	var now := Time.get_ticks_msec()
	if now - int(_horn_at.get(vid, -100000)) < int(VehicleSim.HORN_COOLDOWN * 1000.0):
		return
	_horn_at[vid] = now
	noise(_vehicle_pos(vid), VehicleSim.HORN_NOISE)
	_horn_fx.rpc(vid)


@rpc("authority", "call_local", "reliable")
func _horn_fx(vid: String) -> void:
	var v: Node3D = _vehicle_nodes.get(vid)
	if v:
		Sfx.play("horn", v.position, 6.0, 90.0)


## The driver hit something hard. Everyone in the car is hurt (the driver already took its own share), and the
## noise draws zombies.
@rpc("any_peer", "call_local", "reliable")
func request_crash(vid: String, impact: float) -> void:
	if not multiplayer.is_server() or not vehicle_state.has(vid):
		return
	var seats: Array = vehicle_state[vid]["seats"]
	if seats.is_empty() or int(seats[0]) != _sender():
		return
	impact = clampf(impact, 0.0, 30.0)
	noise(_vehicle_pos(vid), 25.0 + impact)
	_crash_fx.rpc(vid, impact)


@rpc("authority", "call_local", "reliable")
func _crash_fx(vid: String, impact: float) -> void:
	var v: Node3D = _vehicle_nodes.get(vid)
	if v == null:
		return
	Sfx.play("hit", v.position)
	var p := local_player()
	if p and p.riding == v:
		p.take_crash(impact * 0.6)  # passengers are hurt less than the driver


## The driver reports a roll-over. The car is parked where it lies, loses hp, and everyone is thrown out.
@rpc("any_peer", "call_local", "reliable")
func request_flip(vid: String, pos: Vector3, rot: float, fuel: float, hp: float) -> void:
	if not multiplayer.is_server() or not vehicle_state.has(vid):
		return
	var st: Dictionary = vehicle_state[vid]
	var seats: Array = st["seats"]
	if seats.is_empty() or int(seats[0]) != _sender() or bool(st["flipped"]):
		return
	var here := _vehicle_pos(vid)
	if Vector2(pos.x - here.x, pos.z - here.z).length() > 5.0:
		pos = here
	var max_hp: float = float(VehicleDB.stats(str(st["type"]))["hp"])
	var left := maxf(0.0, minf(hp, float(st["hp"])) - max_hp * VehicleSim.FLIP_HP_LOSS)
	_apply_park.rpc(vid, Vector3(pos.x, 0.0, pos.z), rot, clampf(fuel, 0.0, float(st["fuel"])), left)
	_apply_flip.rpc(vid, true)
	noise(_vehicle_pos(vid), 35.0)
	for i in seats.size():
		if int(seats[i]) != 0:
			_apply_seat.rpc(vid, i, 0)


@rpc("authority", "call_local", "reliable")
func _apply_flip(vid: String, flipped: bool) -> void:
	if not vehicle_state.has(vid):
		return
	vehicle_state[vid]["flipped"] = flipped
	vehicle_state[vid]["touched"] = true
	var v: Node3D = _vehicle_nodes.get(vid)
	if v == null:
		return
	v.flipped = flipped
	if flipped:
		var p := local_player()
		if p and (p.driving == v or p.riding == v):
			p.eject_from_vehicle()


## Someone turned a flipped vehicle back over (they did the work on their own device, the host checks the range).
@rpc("any_peer", "call_local", "reliable")
func request_right(vid: String) -> void:
	if not multiplayer.is_server() or not vehicle_state.has(vid) or not bool(vehicle_state[vid]["flipped"]):
		return
	var pl := entities.get_node_or_null(str(_sender()))
	var vpos := _vehicle_pos(vid)
	if pl == null or Vector2(pl.position.x - vpos.x, pl.position.z - vpos.z).length() > VEHICLE_ENTER_RANGE:
		return
	_apply_flip.rpc(vid, false)


## Someone repaired a vehicle with a repair kit. `amount` is capped here, the skill bonus is the client's claim.
@rpc("any_peer", "call_local", "reliable")
func request_repair(vid: String, amount: float) -> void:
	if not multiplayer.is_server() or not vehicle_state.has(vid):
		return
	var st: Dictionary = vehicle_state[vid]
	if int((st["seats"] as Array)[0]) != 0:
		return
	var pl := entities.get_node_or_null(str(_sender()))
	var vpos := _vehicle_pos(vid)
	if pl == null or Vector2(pl.position.x - vpos.x, pl.position.z - vpos.z).length() > VEHICLE_ENTER_RANGE:
		return
	var max_hp: float = float(VehicleDB.stats(str(st["type"]))["hp"])
	_apply_hp.rpc(vid, minf(max_hp, float(st["hp"]) + clampf(amount, 0.0, 100.0)))


@rpc("authority", "call_local", "reliable")
func _apply_hp(vid: String, hp: float) -> void:
	if vehicle_state.has(vid):
		vehicle_state[vid]["hp"] = hp
		vehicle_state[vid]["touched"] = true
	var v: Node3D = _vehicle_nodes.get(vid)
	if v:
		v.hp = hp


## Host: a zombie bites at `peer`. In a closed car that still holds, the car takes it instead and this is true.
func bite_car(peer: int, dmg: float) -> bool:
	var vid := _vehicle_of(peer)
	var v: Node3D = _vehicle_nodes.get(vid)
	if v == null or bool(v.stats.get("open", false)) or v.hp <= 0.0:
		return false
	_apply_hp.rpc(vid, maxf(0.0, v.hp - dmg))
	return true


const TAKE_RANGE := 6.0  # generous: the host's copy of where a player stands is a little behind


## Host: false only if `peer` has a body and it is clearly too far from `pos` to take anything there.
func _can_reach(peer: int, pos: Vector3, radius: float = TAKE_RANGE) -> bool:
	return entities.get_node_or_null(str(peer)) == null or _near_peer(peer, pos, radius)


## _can_reach for a container by its id. One whose place is not known is let be.
func _can_reach_container(peer: int, cid: String) -> bool:
	if cid.begins_with("s_"):
		var b: Dictionary = built.get(int(cid.substr(2)), {})
		return b.is_empty() or _can_reach(peer, b["pos"])
	if cid.begins_with("body_"):
		var body: Dictionary = corpses.get(int(cid.substr(5)), {})
		return body.is_empty() or _can_reach(peer, body["pos"])
	if cid.ends_with("_trunk"):
		var vid := cid.trim_suffix("_trunk")
		return not vehicle_state.has(vid) or _can_reach(peer, _vehicle_pos(vid), VEHICLE_ENTER_RANGE)
	if cid.begins_with("wreck_"):
		return _can_reach(peer, Extras.wreck_pos(cid), VEHICLE_ENTER_RANGE)
	if container_meta.has(cid):
		var at: Vector2 = container_meta[cid]["pos"]
		return _can_reach(peer, Vector3(at.x, 0.0, at.y))
	return true


func _near_peer(peer: int, pos: Vector3, radius: float) -> bool:
	var pl := entities.get_node_or_null(str(peer))
	return pl != null and Vector2(pl.position.x - pos.x, pl.position.z - pos.z).length() <= radius


## Everyone: this vehicle needs a key (or not) and is locked (or not).
@rpc("authority", "call_local", "reliable")
func _apply_lock(vid: String, keyed: bool, locked: bool) -> void:
	if not vehicle_state.has(vid):
		return
	vehicle_state[vid]["keyed"] = keyed
	vehicle_state[vid]["locked"] = locked
	vehicle_state[vid]["touched"] = true
	var v: Node3D = _vehicle_nodes.get(vid)
	if v:
		v.keyed = keyed
		v.locked = locked


## Somebody starts working on a locked vehicle's ignition: it is loud.
@rpc("any_peer", "call_local", "reliable")
func request_hotwire_noise(vid: String) -> void:
	if not multiplayer.is_server() or not vehicle_state.has(vid) or not bool(vehicle_state[vid]["locked"]):
		return
	if _near_peer(_sender(), _vehicle_pos(vid), VEHICLE_ENTER_RANGE):
		noise(_vehicle_pos(vid), VehicleSim.HOTWIRE_NOISE_START)


## The hotwire is done (the client did the work on its own device, the host checks range and that it was locked).
## The ignition is ruined: the key is useless from now on and anyone can drive it.
@rpc("any_peer", "call_local", "reliable")
func request_hotwire(vid: String) -> void:
	if not multiplayer.is_server() or not vehicle_state.has(vid) or not bool(vehicle_state[vid]["locked"]):
		return
	if not _near_peer(_sender(), _vehicle_pos(vid), VEHICLE_ENTER_RANGE):
		return
	_apply_lock.rpc(vid, false, false)
	noise(_vehicle_pos(vid), VehicleSim.HOTWIRE_NOISE_DONE)


## Someone poured a full can into a parked vehicle (they took the can out of their bag first).
@rpc("any_peer", "call_local", "reliable")
func request_refuel(vid: String) -> void:
	if not multiplayer.is_server() or not vehicle_state.has(vid):
		return
	var st: Dictionary = vehicle_state[vid]
	if int((st["seats"] as Array)[0]) != 0 or not _near_peer(_sender(), _vehicle_pos(vid), VEHICLE_ENTER_RANGE):
		return
	var max_fuel: float = float(VehicleDB.stats(str(st.get("type", "sedan")))["max_fuel"])
	_apply_fuel.rpc(vid, minf(max_fuel, float(st["fuel"]) + VehicleDB.CAN_LITRES))


## Someone siphons one can out of a parked vehicle. The host takes the fuel, the client then swaps its empty can.
@rpc("any_peer", "call_local", "reliable")
func request_siphon(vid: String) -> void:
	if not multiplayer.is_server() or not vehicle_state.has(vid):
		return
	var st: Dictionary = vehicle_state[vid]
	var who := _sender()
	if int((st["seats"] as Array)[0]) != 0 or not _near_peer(who, _vehicle_pos(vid), VEHICLE_ENTER_RANGE):
		return
	if float(st["fuel"]) < VehicleDB.CAN_LITRES:
		_toast.rpc_id(who, "Not enough fuel left to fill a can")
		return
	_apply_fuel.rpc(vid, float(st["fuel"]) - VehicleDB.CAN_LITRES)
	_fuel_can_swap.rpc_id(who, "fuel_can_empty", "fuel_can")


## Host to one client: trade one item of its bag for another (an empty can for a full one). Nothing happens
## if the bag has no `from` item, so a client cannot make fuel out of nothing.
@rpc("authority", "call_local", "reliable")
func _fuel_can_swap(from_id: String, to_id: String) -> void:
	var p := local_player()
	if p and p.inv.remove(from_id, 1):
		p.inv.add(to_id, 1)
		p.toast("You filled a fuel can")


# ---------------------------------------------------------------- fuel pumps

## Host: litres left in a pump. A pump rolls its litres once (seeded by the world and its id) and is saved.
func _pump_litres(cid: String) -> float:
	if not pump_state.has(cid):
		var rng := RandomNumberGenerator.new()
		rng.seed = absi(GameState.world_seed ^ cid.hash()) + 7
		pump_state[cid] = VehicleDB.pump_litres(rng.randf(), rng.randf())
	return float(pump_state[cid])


func _valid_pump(cid: String, peer: int) -> bool:
	var meta: Dictionary = container_meta.get(cid, {})
	if meta.is_empty() or str(meta["kind"]) != "pump":
		return false
	var p: Vector2 = meta["pos"]
	return _near_peer(peer, Vector3(p.x, 0.0, p.y), 6.0)


@rpc("any_peer", "call_local", "reliable")
func request_pump_info(cid: String) -> void:
	if not multiplayer.is_server() or not _valid_pump(cid, _sender()):
		return
	_pump_info.rpc_id(_sender(), cid, _pump_litres(cid))


@rpc("authority", "call_local", "reliable")
func _pump_info(cid: String, litres: float) -> void:
	_pump_seen[cid] = {"litres": litres, "asked": Time.get_ticks_msec()}


## Litres this client last heard for a pump, -1 if unknown. Asks the host again now and then, never every frame.
func pump_litres_known(cid: String) -> float:
	var e: Dictionary = _pump_seen.get(cid, {})
	if Time.get_ticks_msec() - int(e.get("asked", -100000)) > 3000:
		_pump_seen[cid] = {"litres": float(e.get("litres", -1.0)), "asked": Time.get_ticks_msec()}
		request_pump_info.rpc_id(1, cid)
	return float(e.get("litres", -1.0))


func pump_prompt(cid: String) -> String:
	var l := pump_litres_known(cid)
	if l < 0.0:
		return "Fuel pump"
	if l < 0.5:
		return "Fuel pump (dry)"
	return "Fuel pump (%d L left)" % int(l)


## The nearest parked vehicle with room in its tank within reach of a pump, or null.
func _pump_vehicle(cid: String) -> Node3D:
	var meta: Dictionary = container_meta.get(cid, {})
	if meta.is_empty():
		return null
	var p: Vector2 = meta["pos"]
	var best: Node3D = null
	var best_d := VehicleDB.PUMP_VEHICLE_RANGE
	for v in get_tree().get_nodes_in_group("vehicles"):
		var d := Vector2(v.position.x - p.x, v.position.z - p.y).length()
		if d < best_d and v.driver == 0 and not v.flipped and v.fuel < v.max_fuel - 0.5:
			best = v
			best_d = d
	return best


func pump_verb(cid: String, player: Node) -> String:
	if _pump_vehicle(cid) != null or player.inv.count_of("fuel_can_empty") > 0:
		return "FILL"
	return "PUMP"


## The USE button on a pump: fill the parked vehicle beside it, else fill an empty can from the bag.
func use_pump(cid: String, player: Node) -> void:
	var car := _pump_vehicle(cid)
	if car != null:
		player.show_emote("reach")
		player.open_thing(cid, PUMP_SECONDS)
		request_pump_vehicle.rpc_id(1, cid, car.id)
	elif player.inv.count_of("fuel_can_empty") > 0:
		player.show_emote("reach")
		player.open_thing(cid, PUMP_SECONDS)
		request_pump_can.rpc_id(1, cid)
	else:
		player.toast("Park a vehicle next to the pump, or bring an empty fuel can")


@rpc("any_peer", "call_local", "reliable")
func request_pump_vehicle(cid: String, vid: String) -> void:
	if not multiplayer.is_server() or not vehicle_state.has(vid) or not _valid_pump(cid, _sender()):
		return
	var who := _sender()
	var st: Dictionary = vehicle_state[vid]
	var p: Vector2 = container_meta[cid]["pos"]
	var vpos := _vehicle_pos(vid)
	if int((st["seats"] as Array)[0]) != 0 or bool(st["flipped"]) or Vector2(vpos.x - p.x, vpos.z - p.y).length() > VehicleDB.PUMP_VEHICLE_RANGE:
		return
	var left := _pump_litres(cid)
	var max_fuel: float = float(VehicleDB.stats(str(st.get("type", "sedan")))["max_fuel"])
	var amount := minf(left, max_fuel - float(st["fuel"]))
	if left < 0.5:
		_toast.rpc_id(who, "The pump is dry")
		return
	if amount < 0.5:
		_toast.rpc_id(who, "The tank is full")
		return
	pump_state[cid] = snappedf(left - amount, 0.1)
	_apply_fuel.rpc(vid, float(st["fuel"]) + amount)
	_pump_info.rpc_id(who, cid, float(pump_state[cid]))
	_toast.rpc_id(who, "Filled %d L (%d L left in the pump)" % [roundi(amount), int(pump_state[cid])])


@rpc("any_peer", "call_local", "reliable")
func request_pump_can(cid: String) -> void:
	if not multiplayer.is_server() or not _valid_pump(cid, _sender()):
		return
	var who := _sender()
	var left := _pump_litres(cid)
	if left < VehicleDB.CAN_LITRES:
		_toast.rpc_id(who, "The pump is dry" if left < 0.5 else "Not enough fuel left in the pump to fill a can (%d L)" % int(left))
		return
	pump_state[cid] = snappedf(left - VehicleDB.CAN_LITRES, 0.1)
	_pump_info.rpc_id(who, cid, float(pump_state[cid]))
	_fuel_can_swap.rpc_id(who, "fuel_can_empty", "fuel_can")


@rpc("authority", "call_local", "reliable")
func _apply_fuel(vid: String, fuel: float) -> void:
	if vehicle_state.has(vid):
		vehicle_state[vid]["fuel"] = fuel
		vehicle_state[vid]["touched"] = true
	var v: Node3D = _vehicle_nodes.get(vid)
	if v:
		v.fuel = fuel


# ---------------------------------------------------------------- player state, saving

@rpc("any_peer", "call_local", "reliable")
func report_state(data: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var uid := _uid_of(_sender())  # never an id from the message
	if uid != "" and not fallen.has(uid):  # a late report must not bring the dead back
		saved_players[uid] = data
		_reporters[_sender()] = uid
		var body := entities.get_node_or_null(str(_sender()))
		if body:
			seen_names[uid] = ChatRules.clean_name(body.display_name)


func _vec_to_arr(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


func _arr_to_vec(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


func _norm_stacks(arr: Array) -> Array:
	var out: Array = []
	for s in arr:
		if ItemDB.info(str(s["id"])).is_empty():
			continue  # an item this version does not have
		out.append({"id": str(s["id"]), "count": int(s["count"]), "dur": ItemDB.valid_dur(str(s["id"]), int(s["dur"])), "t": float(s.get("t", 0.0))})
	return out


## Container state from a save. The old format was a bare array of stacks.
func _norm_container(v) -> Dictionary:
	if v is Array:
		return {"items": _norm_stacks(v)}
	var d := {"items": _norm_stacks(v.get("items", []))}  # old saves also had taken_at, ignored
	if v.has("cap"):
		d["cap"] = float(v["cap"])
	if v.has("pos"):
		d["pos"] = [float(v["pos"][0]), float(v["pos"][1])]
		d["kind"] = str(v.get("kind", ""))
		d["table"] = str(v.get("table", ""))
		d["tags"] = (v.get("tags", []) as Array).map(func(t): return str(t))
	if v.has("stock"):
		d["stock"] = (v["stock"] as Array).map(func(s): return [str(s[0]), int(s[1])])
	if v.has("emptied"):
		d["emptied"] = float(v["emptied"])
	if v.has("fills"):
		d["fills"] = int(v["fills"])
	return d


func _save_data() -> Dictionary:
	var g := {}
	for gid in ground:
		var e: Dictionary = ground[gid]
		g[str(gid)] = {"id": e["id"], "count": e["count"], "dur": e["dur"], "pos": _vec_to_arr(e["pos"]), "t": e.get("t", 0.0)}
	var bl := {}
	for bid in built:
		var e: Dictionary = built[bid]
		bl[str(bid)] = {"type": e["type"], "pos": _vec_to_arr(e["pos"]), "rot": e["rot"], "hp": e["hp"],
			"extra": e["extra"]}
	var bodies := {}
	for cid in corpses:
		var body: Dictionary = corpses[cid]
		bodies[cid] = {"name": body["name"], "pos": _vec_to_arr(body["pos"]), "rot": body["rot"], "born": body["born"],
			"crawler": body.get("crawler", false)}
	for vid in _vehicle_nodes:  # a car being driven is only copied into its state on the way out
		var car: Node3D = _vehicle_nodes[vid]
		if car.driver != 0:
			vehicle_state[vid].merge({"pos": car.position, "rot": car.rotation.y, "fuel": car.fuel, "hp": car.hp}, true)
	var veh := {}
	for vid in vehicle_state:
		var st: Dictionary = vehicle_state[vid]
		if not st.get("touched", false):
			continue
		veh[vid] = {"type": st.get("type", "sedan"), "hp": st["hp"], "flipped": st["flipped"], "keyed": st["keyed"], "locked": st["locked"], "pos": _vec_to_arr(st["pos"]), "rot": st["rot"], "fuel": st["fuel"]}
	var out := {
		"game": Net.GAME_VERSION, "name": Net.player_name, "played": roundi(played),
		"version": SaveSystem.SAVE_VERSION, "map": GameState.map_name, "map_rev": map.rev, "map_hash": map.data_hash, "seed": GameState.world_seed, "day": GameState.day, "time": GameState.time,
		"weather": GameState.weather, "weather_until": GameState.weather_until, "beds": beds, "bag_owners": bag_owners,
		"doors": door_state, "barricades": door_barricade, "locks": door_locks, "broken_locks": broken_locks, "windows": window_broken, "window_bars": window_bars,
		"doors_gone": door_gone, "windows_gone": window_gone,
		"containers": container_state,
		"ground": g, "built": bl, "corpses": bodies, "vehicles": veh, "pumps": pump_state, "horde_at": horde.next_at, "key_slots": key_slots, "keys_hidden": keys_hidden.keys(), "stone_chunks": stone_chunks.keys().map(func(c: Vector2i): return [c.x, c.y]), "haunted_chunks": haunted_chunks.keys().map(func(c: Vector2i): return [c.x, c.y]), "seen_cars": seen_cars.keys(), "players": saved_players, "names": seen_names, "next_id": _next_id,
		"rules": Net.rules.duplicate(), "fallen": fallen, "last_bags": last_bags,
		"starts": {}, "colors": player_colors,
		"world_id": world_id, "rules_changed_by_admin": rules_by_admin, "recovery": recovery,
	}
	for uid in starts:
		out["starts"][uid] = _vec_to_arr(starts[uid])
	if spawn_point != Vector3.INF:
		out["spawn"] = _vec_to_arr(spawn_point)
	if Net.dedicated:
		out["rules_file"] = rules_file
	elif not Net.password.is_empty():  # a local host keeps the game closed on Continue; a server reads its config
		out["password"] = Net.password
	return out


func _load_save(data: Dictionary) -> void:
	# Every field added after 1.0 must have a default here, so that older saves keep loading (SaveSystem.SAVE_VERSION).
	world_id = str(data.get("world_id", ""))
	rules_by_admin = bool(data.get("rules_changed_by_admin", false))
	recovery = data.get("recovery", {})
	GameState.start_new(int(data["seed"]))
	GameState.day = int(data.get("day", 1))
	played = float(data.get("played", 0.0))
	GameState.time = float(data.get("time", GameState.START_TIME))
	var w := str(data.get("weather", "clear"))
	GameState.weather = w if GameState.WEATHERS.has(w) else "clear"  # saves from before 0.6 may say fog
	GameState.weather_until = float(data.get("weather_until", GameState.abs_hours() + 4.0))
	beds = {}
	for k in data.get("beds", {}):
		var b: Dictionary = data["beds"][k]
		beds[str(k)] = {"id": str(b["id"]), "x": float(b["x"]), "z": float(b["z"]), "floor": int(b.get("floor", 0))}
		if b.has("sx"):
			beds[str(k)].merge({"sx": float(b["sx"]), "sz": float(b["sz"])})
	starts = {}
	for k in data.get("starts", {}):
		starts[str(k)] = _arr_to_vec(data["starts"][k])
	spawn_point = _arr_to_vec(data["spawn"]) if data.has("spawn") else Vector3.INF
	last_bags = {}
	for k in data.get("last_bags", {}):
		last_bags[str(k)] = int(data["last_bags"][k])
	door_state = data.get("doors", {})
	door_locks = data.get("locks", {})
	broken_locks = data.get("broken_locks", {})
	door_barricade = {}
	for k in data.get("barricades", {}):
		door_barricade[k] = int(data["barricades"][k])
	door_gone = {}
	for k in data.get("doors_gone", {}):
		door_gone[k] = int(data["doors_gone"][k])
	window_gone = data.get("windows_gone", {})
	window_broken = data.get("windows", {})
	window_bars = {}
	for k in data.get("window_bars", {}):
		window_bars[k] = int(data["window_bars"][k])
	container_state = {}
	for k in data.get("containers", {}):
		container_state[k] = _norm_container(data["containers"][k])
		if str(k).begins_with("wreck_"):
			opened_trunks[str(k)] = true
	ground = {}
	for k in data.get("ground", {}):
		var e: Dictionary = data["ground"][k]
		if ItemDB.info(str(e["id"])).is_empty():
			continue  # an item this version does not have
		ground[int(k)] = {"id": str(e["id"]), "count": int(e["count"]), "dur": ItemDB.valid_dur(str(e["id"]), int(e["dur"])), "pos": _arr_to_vec(e["pos"]), "t": float(e.get("t", 0.0))}
	built = {}
	for k in data.get("built", {}):
		var e: Dictionary = data["built"][k]
		built[int(k)] = {"type": str(e["type"]), "pos": _arr_to_vec(e["pos"]), "rot": float(e["rot"]),
			"hp": int(e["hp"]), "extra": e.get("extra", {})}
	corpses = {}
	for k in data.get("corpses", {}):
		var e: Dictionary = data["corpses"][k]
		corpses[int(k)] = {"name": str(e["name"]), "pos": _arr_to_vec(e["pos"]), "rot": float(e["rot"]), "born": float(e["born"]),
			"crawler": bool(e.get("crawler", false))}
	bag_owners = take_bag_owners(built)  # saves from before 0.7 keep the owner on the object
	for k in data.get("bag_owners", {}):
		bag_owners[int(k)] = str(data["bag_owners"][k])
	stone_chunks = {}
	for c in data.get("stone_chunks", []):
		stone_chunks[Vector2i(int(c[0]), int(c[1]))] = true
	haunted_chunks = {}
	for c in data.get("haunted_chunks", []):
		haunted_chunks[Vector2i(int(c[0]), int(c[1]))] = true
	key_slots = {}
	for k in data.get("key_slots", {}):
		key_slots[str(k)] = (data["key_slots"][k] as Array).duplicate()
	horde.next_at = float(data.get("horde_at", -1.0))
	pump_state = {}
	for k in data.get("pumps", {}):
		pump_state[str(k)] = float(data["pumps"][k])
	vehicle_state = {}
	for k in data.get("vehicles", {}):
		var e: Dictionary = data["vehicles"][k]
		vehicle_state[k] = {"type": str(e.get("type", "sedan")), "seats": _new_seats(str(e.get("type", "sedan"))), "hp": float(e.get("hp", VehicleDB.stats(str(e.get("type", "sedan")))["hp"])), "flipped": bool(e.get("flipped", false)), "keyed": bool(e.get("keyed", false)), "locked": bool(e.get("locked", false)), "pos": _arr_to_vec(e["pos"]), "rot": float(e["rot"]), "fuel": float(e["fuel"]), "driver": 0, "touched": true}
	seen_cars = {}
	for vid in data.get("seen_cars", []):
		seen_cars[str(vid)] = true
	keys_hidden = {}
	for vid in data.get("keys_hidden", []):
		keys_hidden[str(vid)] = true
	_saved_cars = {}
	for vid in vehicle_state:
		_saved_cars[vid] = vehicle_state[vid]["pos"]
	_discovered = {}
	saved_players = data.get("players", {})
	seen_names = data.get("names", {})
	player_colors = {}
	for k in data.get("colors", {}):  # none in a save from before 0.26
		player_colors[str(k)] = int(data["colors"][k])
	for bid in bag_owners:  # packs dropped before 0.28 have no colour yet
		if built.has(bid) and player_colors.has(bag_owners[bid]):
			built[bid]["extra"]["color"] = player_colors[bag_owners[bid]]
	fallen = data.get("fallen", {})
	_next_id = int(data.get("next_id", 1))


## Removes owner ids from loot bags and returns them as bid -> uid.
static func take_bag_owners(objects: Dictionary) -> Dictionary:
	var owners := {}
	for bid in objects:
		var extra: Dictionary = objects[bid]["extra"]
		if extra.has("owner"):
			owners[bid] = str(extra["owner"])
			extra.erase("owner")
	return owners


## A solo character died. The save goes at once: the app may be closed before anyone presses a button.
func end_world() -> void:
	world_over = true
	SaveSystem.delete_world(GameState.world_seed)


func save_now() -> void:
	if multiplayer.is_server() and _world_ready and not world_over:
		var lp := local_player()  # its last report may be seconds old
		if lp != null and lp.created and not loading:
			lp.report_state()
		# Backed out of character creation: nobody has played this world, so the slot stays as it was.
		if saved_players.is_empty() and not Net.dedicated:
			return
		SaveSystem.save_world(_save_data())


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		var lp := local_player()
		if lp and not loading and not lp.dead:
			lp.hud.escape()
		return
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		var p := local_player()
		if p and not multiplayer.is_server():
			p.report_state()
			_flush_net()
		save_now()


# ---------------------------------------------------------------- game loop

## Rings where the drops land, around the local player.
func _build_splashes() -> void:
	_splashes = CPUParticles3D.new()
	_splashes.amount = 140
	_splashes.lifetime = 0.45
	_splashes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_splashes.emission_box_extents = Vector3(9, 0.0, 9)
	_splashes.gravity = Vector3.ZERO
	_splashes.local_coords = false
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.2))
	grow.add_point(Vector2(1.0, 1.0))
	_splashes.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(0.75, 0.84, 0.9, 0.7), Color(0.75, 0.84, 0.9, 0.0)])
	_splashes.color_ramp = fade
	var ring := TorusMesh.new()
	ring.inner_radius = 0.09
	ring.outer_radius = 0.105
	ring.rings = 6
	ring.ring_segments = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	ring.material = mat
	_splashes.mesh = ring
	_splashes.emitting = false
	add_child(_splashes)


## Only on a change: setting the amount restarts every drop, so none would fall far.
func _update_rain() -> void:
	var low: bool = Settings.low_graphics
	var now := GameState.weather + (" low" if low else "")
	if now == _rain_weather:
		return
	_rain_weather = now
	var wet: bool = GameState.is_wet_weather()
	if wet:
		var drops := 350 if GameState.weather == "rain" else 700
		_rain.amount = drops / 2 if low else drops
	_rain.emitting = wet
	_splashes.emitting = wet and not low

func _process(delta: float) -> void:
	_tick_lightning(delta)
	_update_lighting()
	if loading:
		_tick_loading(delta)
	if not _world_ready:
		return
	_chunk_timer -= delta
	if _chunk_timer <= 0.0:
		_chunk_timer = 0.5
		_update_chunks()
	elif not _leaving.is_empty():
		var c: Vector2i = _leaving.pop_back()
		if _chunks.has(c):
			_unload_chunk(c)
	elif not _next_grid.is_empty():
		_work_on_grid()
	elif not loading:
		_stream_one_chunk()
	_update_roofs(delta)
	_tick_openings(delta)
	_update_silhouettes(delta)
	var lp := local_player()
	if lp:
		_rain.global_position = lp.position + Vector3(0, 10, 0)
		_indoors = is_indoors(lp.position)
		_rain.visible = not _indoors  # no drops under a roof; the sound stays, quieter
		_splashes.global_position = lp.position + Vector3(0, 0.03, 0)
		_splashes.visible = not _indoors
	_update_rain()
	_fx_timer -= delta
	if _fx_timer <= 0.0:
		_fx_timer = 1.0
		_update_building_lights()
		if starts_dead or lp != null and lp.dead:  # the dead hear no music and no birds
			Sfx.stop_ambience()
		else:
			Sfx.set_ambience(GameState.is_wet_weather(), GameState.daylight(), _indoors)
	if not multiplayer.is_server():
		return
	if not loading:
		played += delta
	_tick_timer -= delta
	if _tick_timer <= 0.0:
		_tick_timer = 5.0
		_world_tick()
		_refill_containers()
	_autosave_timer -= delta
	if _autosave_timer <= 0.0:
		_autosave_timer = AUTOSAVE_SECONDS
		save_now()
	_discover_timer -= delta
	if _discover_timer <= 0.0:
		_discover_timer = 0.1
		_discover_tick()
	_stream_timer -= delta
	if _stream_timer <= 0.0:
		_stream_timer = 1.0
		_stream_vehicles()
	_vehicle_noise_timer -= delta
	if _vehicle_noise_timer <= 0.0:
		_vehicle_noise_timer = VEHICLE_NOISE_SECONDS
		_vehicle_noise_tick()
	_notice_timer -= delta
	if _notice_timer <= 0.0:
		_notice_timer = Senses.SENSE_EVERY
		_notice_tick()


# ---------------------------------------------------------------- death, respawn, beds

## A player died: the bag pays for it (death_penalty.gd). What is left becomes a loot bag where they fell,
## which only they can open for 3 game days, or stays with them when keep inventory is on. `state` is the
## character as it was (player.to_save()), before the client emptied its bag. It is kept as dead with the bag
## they will wake up with, so that leaving now changes nothing. A loot bag with nothing in it is not made.
@rpc("any_peer", "call_local", "reliable")
func request_death(pos: Vector3, state: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var uid := _uid_of(_sender())
	if uid == "":
		return
	var inv: Variant = state.get("inv")
	var bag: Dictionary = (inv as Dictionary).duplicate() if inv is Dictionary else {}
	if bag.get("stacks") is Array:
		bag["stacks"] = (bag["stacks"] as Array).slice(0, MAX_DEATH_STACKS)
	var result := PENALTY.apply(bag, death_rng)
	var kept := bool(Net.rules["keep_inventory"])
	var left: Array = result["bag"]["stacks"]
	result["left"] = not left.is_empty()
	var stored := state.duplicate(true)
	stored["dead"] = true
	stored["inv"] = result["bag"].duplicate(true) if kept else {}
	saved_players[uid] = stored
	var body := entities.get_node_or_null(str(_sender()))
	fallen[uid] = ChatRules.clean_name(body.display_name if body else "")
	last_bags.erase(uid)  # only the last death is marked
	if not kept:
		if not left.is_empty():
			last_bags[uid] = spawn_loot_bag(pos, uid, left)
		result["bag"] = {"stacks": [], "equipped": -1, "worn": {}}
	save_now()
	_my_bag.rpc_id(_sender(), int(last_bags.get(uid, 0)))
	_death_result.rpc_id(_sender(), result, kept)


## To the player who died: what was lost and damaged and, with keep inventory on, the bag they still have.
@rpc("authority", "call_local", "reliable")
func _death_result(result: Dictionary, kept: bool) -> void:
	var p := local_player()
	if p and p.dead:
		p.apply_death(result, kept)


## A player's weapon hit another. The host alone decides whether it counts.
@rpc("any_peer", "call_local", "reliable")
func request_player_hit(victim: int, amount: float) -> void:
	if not multiplayer.is_server() or not Net.rules["pvp"]:
		return
	var a := entities.get_node_or_null(str(_sender()))
	var v := entities.get_node_or_null(str(victim))
	if a == null or v == null or a == v or not a.is_in_group("players") or not v.is_in_group("players") or a.dead or v.dead \
			or not GEOM.same_level(a.position.y, v.position.y) or a.position.distance_to(v.position) > Combat.PVP_MAX_DIST:
		return
	v.take_damage.rpc_id(victim, Combat.pvp_damage(amount), false)


## Sleeping in a bed makes it the player's respawn point (one bed per player).
@rpc("any_peer", "call_local", "reliable")
func request_claim_bed(cid: String) -> void:
	if not multiplayer.is_server():
		return
	var meta: Dictionary = container_meta.get(cid, {})
	var who := _sender()
	if meta.is_empty() or str(meta["kind"]) != "bed" or not _near_peer(who, Vector3(meta["pos"].x, 0.0, meta["pos"].y), 6.0):
		return
	var uid := _uid_of(who)
	if uid == "":
		return
	# Where they stand is in the bed's room: one cannot use a bed through a wall.
	var stood: Vector3 = entities.get_node(str(who)).position
	beds[uid] = {"id": cid, "x": meta["pos"].x, "z": meta["pos"].y, "floor": int(meta.get("floor", 0)),
		"sx": stood.x, "sz": stood.z}
	_bed_state.rpc_id(who, true)
	# A world without respawn has nowhere to wake up: say nothing about it.
	_toast.rpc_id(who, "This bed is now your respawn point" if Net.rules["respawn"] else "You rest for a moment")


## Client: does the host hold a bed for me? Shown on the death screen.
@rpc("authority", "call_local", "reliable")
func _bed_state(has_bed: bool) -> void:
	has_bed_claim = has_bed


## To one player: which loot bag is the one of their last death, for the minimap.
@rpc("authority", "call_local", "reliable")
func _my_bag(bid: int) -> void:
	my_bag = bid


## Where a player wakes up after dying: beside their bed, or where they first started when they have none or it was
## built over (a built object within BED_BLOCK_RADIUS of it). Returns {pos, bed}.
func respawn_point(uid: String) -> Dictionary:
	var b: Dictionary = beds.get(uid, {})
	if not b.is_empty() and not _bed_there(str(b["id"])):
		beds.erase(uid)  # the map has no bed there any more
		b = {}
	if not b.is_empty():
		var at := Vector2(float(b["x"]), float(b["z"]))
		var y: float = int(b.get("floor", 0)) * GEOM.STOREY
		var blocked := false
		for bid in built:
			var bp: Vector3 = built[bid]["pos"]
			if built[bid]["type"] != "lootbag" and GEOM.same_level(bp.y, y) and Vector2(bp.x, bp.z).distance_to(at) < BED_BLOCK_RADIUS:
				blocked = true
				break
		if not blocked:
			# A bed claimed before the spot was kept: on the bed itself, never a step that may be past a wall.
			return {"pos": Vector3(float(b.get("sx", at.x)), y, float(b.get("sz", at.y))), "bed": true}
		beds.erase(uid)
	return {"pos": start_of(uid), "bed": false}


## False only for the id of a map container whose place holds no bed now.
func _bed_there(cid: String) -> bool:
	var spot: Variant = Settle.spot_of(cid)
	if spot == null:
		return true
	var c: Vector2i = MAP.chunk_of(spot)
	var there: bool = map.plan(c)["containers"].any(func(ct): return ct["id"] == cid and ct["kind"] == "bed")
	if not _chunks.has(c) and not _wanted.has(c):
		map.drop_plan(c)
	return there


@rpc("any_peer", "call_local", "reliable")
func request_respawn() -> void:
	if not multiplayer.is_server() or (Net.solo and not Net.rules["respawn"]):  # a hardcore solo world has ended
		return
	var who := _sender()
	var uid := _uid_of(who)
	if fallen.has(uid):
		if not Net.rules["respawn"]:
			return
		fallen.erase(uid)
	_wake(who, uid)


func _wake(peer: int, uid: String) -> void:
	var r := respawn_point(uid)
	if not bool(r["bed"]):
		_bed_state.rpc_id(peer, false)
	_respawn_at.rpc_id(peer, _apart(r["pos"], peer), r["bed"], start_of(uid))


@rpc("authority", "call_local", "reliable")
func _respawn_at(pos: Vector3, at_bed: bool, start: Vector3) -> void:
	var p := local_player()
	if p:
		p.finish_respawn(pos, at_bed, start)


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or not _world_ready:
		return
	_settle_chunks()
	if loading:
		return
	_spawn_timer -= delta
	if _spawn_timer > 0.0:
		return
	_spawn_timer = 2.0
	var players: Array = []
	for p in get_tree().get_nodes_in_group("players"):
		if not p.dead:
			players.append(p.position)
	if players.is_empty():
		return
	var zeds := get_tree().get_nodes_in_group("zombies")
	var mult := float(Rules.DIFFICULTY[Net.rules["difficulty"]]["zombies"])
	var limits := _area_limits(players, mult)
	var cap := 0
	for area in limits:
		cap += int(area["cap"])
	cap = mini(cap, GameState.ZOMBIE_LIMIT)
	var positions: Array = []
	for z in zeds:
		positions.append(z.position)
	if positions.size() >= cap:
		# Room is made by removing the sleeping zombie farthest from everyone, never a random one.
		var far := ZONES.farthest_sleeper(players, positions)
		if far >= 0:
			zeds[far].queue_free()
			positions.remove_at(far)
	var spots: Array = ZONES.plan(map, players, positions, cap, GameState.is_night(), _rng, 2,
		func(cell: Vector2i) -> bool: return _chunks.has(MAP.chunk_of(Vector3(cell.x, 0, cell.y))) and not is_solid_cell(cell), mult, limits)
	for pos in spots:
		_add_zombie(pos, _rng.randf() < ZONES.LURK_SHARE)


## Each separated player area gets its own cap; together they stay within the limit, shared evenly when over it.
func _area_limits(players: Array, mult: float) -> Array:
	var out: Array = []
	var total := 0
	for group in ZONES.areas(players):
		var cap := _zone_cap(group, GameState.zombie_cap(mult), mult)
		out.append({"players": group, "cap": cap})
		total += cap
	if total > GameState.ZOMBIE_LIMIT:
		for area in out:
			area["cap"] = mini(area["cap"], GameState.ZOMBIE_LIMIT / out.size())
	return out


## The cap near a high-value zone: never under the zone's own number, so that it is crowded from the first day.
func _zone_cap(at: Array, cap: int, mult: float) -> int:
	for zone in map.high_value:
		var near: Rect2 = zone["area"].grow(ZONES.VIEW_DIST)
		if at.any(func(p): return near.has_point(Vector2(p.x, p.z))):
			cap = maxi(cap, roundi(float(zone["zombies"]) * mult))
	return mini(cap, GameState.ZOMBIE_LIMIT)


## Kicked, banned or refused: back to the menu, which shows Net.notice.
func _on_rejected(_reason: String) -> void:
	_to_menu.call_deferred()


## Client: leaves the host and has the menu join it again, for a link that went stale in the background.
func rejoin() -> void:
	if _going:
		return
	_going = true
	remember_world()
	Net.rejoin = true
	process_mode = Node.PROCESS_MODE_DISABLED  # no more frames for this world: its link is gone
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()  # tells a host that still holds the old link
	_to_menu.call_deferred()


func _on_server_disconnected() -> void:
	if guard.was_away():
		rejoin()
		return
	if _going and Net.rejoin:
		return
	remember_world()
	Net.notice = "The host disconnected."
	_to_menu()


const LEAVE_WAIT := 2.0  # s a client waits for the host to take its last state before it goes anyway
var _going := false  # client: the last state is on its way
var _gone_ok := false  # client: the host has it


## A client sends its character as it is now and waits until the host has it, then goes. Nothing may change
## meanwhile: the body stops and the screen is gone, so nothing can be dropped after it was counted.
func leave_game() -> void:
	if _going:
		return
	remember_world()
	var lp := local_player()
	if not multiplayer.is_server() and lp != null and lp.created and not lp.dead and not loading:
		_going = true
		lp.set_physics_process(false)
		lp.hud.visible = false
		final_state.rpc_id(1, lp.to_save())
		var until := Time.get_ticks_msec() + int(LEAVE_WAIT * 1000.0)
		while not _gone_ok and Time.get_ticks_msec() < until and multiplayer.multiplayer_peer != null and is_inside_tree():
			await get_tree().process_frame
		if not is_inside_tree():
			return
	save_now()
	_to_menu()


@rpc("any_peer", "reliable")
func final_state(data: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	report_state(data)
	_final_ok.rpc_id(_sender())


@rpc("authority", "reliable")
func _final_ok() -> void:
	_gone_ok = true


## Puts what is queued on the wire now: the app may stop before the next frame.
func _flush_net() -> void:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet != null and enet.host != null:
		enet.host.flush()


func _to_menu() -> void:
	get_tree().paused = false
	Sfx.stop_ambience()
	Net.leave()
	GameState.stop()
	get_tree().change_scene_to_file("res://scenes/menu.tscn")
