extends Node
## Every two to three days a horde walks across the part of the map where a player is. Host only. Its zombies are
## ordinary ones with somewhere to go (zombie.march), so noise draws them like any other.

const ZONES := preload("res://scripts/zone_spawner.gd")
const SIZE_MIN := 15
const SIZE_MAX := 30
const GAP_MIN := 48.0  # game hours between hordes
const GAP_MAX := 72.0
const FROM := 50.0  # m from the player it passes, where it appears: inside SLEEP_DIST, so that it walks
const PAST := 60.0  # m beyond that player, where it is headed
const SPREAD := 9.0  # m round the spot it appears at
const PER_TICK := 3  # made at a time, so that a phone does not hitch
const TICK := 0.5
const LIFE := 240.0  # s of walking before one gives up and roams like any other
const GIVE_UP := 60  # ticks spent looking for room

var next_at := -1.0  # absolute game hour of the next horde (saved), -1 before one is picked
var _left := 0  # still to be made
var _tries := 0
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _wait := 0.0


func _physics_process(delta: float) -> void:
	var world := get_parent()
	if not multiplayer.is_server() or not world._world_ready or world.loading:
		return
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = TICK
	_cull()
	if not Net.rules["hordes"] or not world.map.playground.is_empty():
		next_at = -1.0
		_left = 0
		return
	if next_at < 0.0:
		next_at = GameState.abs_hours() + randf_range(GAP_MIN, GAP_MAX)
	if _left > 0:
		_make_some()
	elif GameState.abs_hours() >= next_at:
		start()


## Sends one now, past a living player. False if there is nobody, or no room to appear.
func start() -> bool:
	var world := get_parent()
	var players := _players()
	if players.is_empty():
		return false
	var target: Vector3 = players.pick_random()
	var turn := randf() * TAU
	for i in 8:
		var way := Vector3(cos(turn + i * TAU / 8.0), 0.0, sin(turn + i * TAU / 8.0))
		var from := target - way * FROM
		from.y = 0.0
		if not _room(from):
			continue
		_from = from
		_to = target + way * PAST
		_to.y = 0.0
		_left = randi_range(SIZE_MIN, SIZE_MAX)
		_tries = 0
		next_at = GameState.abs_hours() + randf_range(GAP_MIN, GAP_MAX)
		world.tell_all("A horde is on the move. Keep quiet.")
		return true
	return false


func _make_some() -> void:
	var world := get_parent()
	_tries += 1
	if _tries > GIVE_UP:
		_left = 0
		return
	var made := 0
	for i in PER_TICK * 6:
		if made >= PER_TICK or _left <= 0 or _awake() >= GameState.ZOMBIE_LIMIT:
			break
		var off := Vector3(randf_range(-SPREAD, SPREAD), 0.0, randf_range(-SPREAD, SPREAD))
		if not _room(_from + off):
			continue
		var z: Node = world._add_zombie(_from + off)
		z.march = _to + off
		z.march_t = LIFE
		z.add_to_group("horde")
		made += 1
		_left -= 1


## Zombies near enough to some player to be up and about.
func _awake() -> int:
	var players := _players()
	return get_tree().get_nodes_in_group("zombies").filter(func(z): return not ZONES.asleep(players, z.position)).size()


## Loaded open ground out of every player's view.
func _room(at: Vector3) -> bool:
	var world := get_parent()
	var cell := Vector2i(floori(at.x), floori(at.z))
	if not world._chunks.has(world.MAP.chunk_of(at)) or world.is_solid_cell(cell) or world.building_at(at) != Rect2():
		return false
	return not _players().any(func(p): return p.distance_to(at) < ZONES.VIEW_DIST)


## One left far behind has crossed and gone; one that has arrived is an ordinary zombie again.
func _cull() -> void:
	var players := _players()
	for z in get_tree().get_nodes_in_group("horde"):
		if players.all(func(p): return p.distance_to(z.position) > ZONES.SLEEP_DIST):
			z.queue_free()
		elif z.march == Vector3.INF or z.march_t <= 0.0:
			z.march = Vector3.INF
			z.remove_from_group("horde")


func _players() -> Array:
	return get_tree().get_nodes_in_group("players").filter(func(p): return not p.dead).map(func(p): return p.position)
