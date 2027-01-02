extends RefCounted
## Zombie spawning by zone. Pure logic (no nodes), so tests can drive it with fake positions.
## A zone (map.json "zones") has a density in zombies per chunk (1024 m2) and day/night multipliers.
## A zombie is spawned near a player only if the zone there holds fewer zombies than its density asks for,
## the spot is outside every player's view distance, and the global cap allows it.

const VIEW_DIST := 26.0  # no spawn closer than this to any player (sight is 14 m)
const MAX_DIST := 46.0  # spawn ring outer radius around a player
const COUNT_RADIUS := 40.0  # zombies within this of the spot count toward the local population
const SLEEP_DIST := 60.0  # a zombie farther than this from every player sleeps
const CHUNK_AREA := 1024.0
const LURK_SHARE := 0.12  # of zombies lie as if dead until someone is near
const MORE := 1.5  # times the zombies the zone densities and the cap were first set for (playtest 0.26)
const INDOOR_CHANCE := 0.2 * MORE  # a building has a zombie waiting inside, before the difficulty's multiplier
const SPRINKLE := 3.0  # times more zombies spread over the ordinary zones (high-value zones already hold their own number)


## Zombies the zone wants within COUNT_RADIUS of a spot.
static func local_target(zone: Dictionary, night: bool) -> float:
	var mult: float = float(zone["night"] if night else zone["day"])
	if not str(zone.get("id", "")).begins_with("highvalue"):
		mult *= SPRINKLE
	return float(zone["density"]) * MORE * mult * PI * COUNT_RADIUS * COUNT_RADIUS / CHUNK_AREA


## Players grouped into separated areas (Array of Arrays): players whose surroundings touch share one area.
static func areas(players: Array) -> Array:
	var out: Array = []
	for p in players:
		var joined: Array = [p]
		for i in range(out.size() - 1, -1, -1):
			if _near_any(p, out[i], SLEEP_DIST * 2.0):
				joined.append_array(out[i])
				out.remove_at(i)
		out.append(joined)
	return out


## Up to max_new spawn positions (Vector3, y = 0).
## players, zombies: Array of Vector3. is_free(cell: Vector2i) -> bool says the cell is loaded and walkable.
static func plan(map, players: Array, zombies: Array, cap: int, night: bool, rng: RandomNumberGenerator,
		max_new: int, is_free: Callable, density_mult: float = 1.0, limits: Array = []) -> Array:
	var out: Array = []
	if players.is_empty():
		return out
	var count := zombies.size()
	for _i in max_new * 6:  # a few tries per spawn: many spots are roads, buildings or the wrong zone
		if out.size() >= max_new or count >= cap:
			break
		var target: Vector3 = players[rng.randi() % players.size()]
		var ang := rng.randf() * TAU
		var dist := rng.randf_range(VIEW_DIST + 1.0, MAX_DIST)
		var pos := target + Vector3(cos(ang) * dist, 0.0, sin(ang) * dist)
		if not map.in_bounds(Vector2i(floori(pos.x / 32.0), floori(pos.z / 32.0))):
			continue
		var zone: Dictionary = map.zone_at(pos.x, pos.z)
		if zone.is_empty() or not is_free.call(Vector2i(floori(pos.x), floori(pos.z))):
			continue
		if _near_any(pos, players, VIEW_DIST):
			continue
		var local := 0
		for z in zombies:
			if z.distance_to(pos) < COUNT_RADIUS:
				local += 1
		for z in out:
			if z.distance_to(pos) < COUNT_RADIUS:
				local += 1
		if float(local) >= local_target(zone, night) * density_mult:
			continue
		if _area_full(target, limits, zombies + out):
			continue
		out.append(pos)
		count += 1
	return out


## `limits`: Array of {"players": Array, "cap": int}, one per separated area. True if the target's area holds its share.
static func _area_full(target: Vector3, limits: Array, zombies: Array) -> bool:
	for area in limits:
		if not (area["players"] as Array).has(target):
			continue
		var awake := 0
		for z in zombies:
			if _near_any(z, area["players"], SLEEP_DIST):
				awake += 1
		return awake >= int(area["cap"])
	return false


## Where zombies wait inside the buildings that start in `chunk` (Vector3, y = 0): each building has `chance` of one,
## on a cell of one of its ground floor rooms. The same seed and building always roll the same.
## is_free(cell: Vector2i) -> bool, if given, says the cell may be stood on. A building without such a cell gets none.
static func indoor_spots(world_seed: int, buildings: Array, chunk: Vector2i, chance: float,
		is_free: Callable = Callable(), each: int = 1) -> Array:
	var out: Array = []
	var rng := RandomNumberGenerator.new()
	for b in buildings:
		var start: Vector2i = (b["full"] as Rect2i).position
		if Vector2i((Vector2(start) / 32.0).floor()) != chunk:
			continue
		rng.seed = hash([world_seed, start, "haunt"])
		if rng.randf() >= chance:
			continue
		var cells: Array = []
		for room in b["rooms"]:
			var r: Rect2i = room["rect"]
			for x in range(r.position.x, r.end.x):
				for y in range(r.position.y, r.end.y):
					if not is_free.is_valid() or is_free.call(Vector2i(x, y)):
						cells.append(Vector2i(x, y))
		for i in mini(each, cells.size()):
			var cell: Vector2i = cells[rng.randi() % cells.size()]
			out.append(Vector3(cell.x + 0.5, 0.0, cell.y + 0.5))
	return out


## Index of the sleeping zombie farthest from every player, or -1 if none sleeps.
## Used when the cap is reached: room is made by removing the one that matters least.
static func farthest_sleeper(players: Array, zombies: Array) -> int:
	var best := -1
	var best_d := SLEEP_DIST
	for i in zombies.size():
		var d := INF
		for p in players:
			d = minf(d, (zombies[i] as Vector3).distance_to(p))
		if d > best_d:
			best_d = d
			best = i
	return best


static func asleep(players: Array, pos: Vector3) -> bool:
	return not _near_any(pos, players, SLEEP_DIST)


static func _near_any(pos: Vector3, players: Array, dist: float) -> bool:
	for p in players:
		if (p as Vector3).distance_to(pos) < dist:
			return true
	return false

