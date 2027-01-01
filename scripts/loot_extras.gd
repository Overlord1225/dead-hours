extends RefCounted
## Loot that is not in a building: what a dead zombie had on it, the jammed trunks of the wrecks at the roadsides, and
## stones lying along the roads. Everything follows from the world seed, so nothing new is sent over the network.

const Looks := preload("res://scripts/character_model.gd")

const BODY_SHARE := 0.35  # of bodies have anything on them
const SECOND_SHARE := 0.15  # of those, a second thing
const STUCK_SHARE := 0.4  # of wreck trunks need prying
const STONE_SHARE := 0.2  # of chunks with a road have a few stones on its shoulder
const STONES_MIN := 2
const STONES_MAX := 5


## The loot table of the body of the zombie of this name: what it wore says who it was.
static func body_table(zombie_name: String) -> String:
	var look: Dictionary = Looks.ZOMBIE_LOOKS[zombie_name.hash() % Looks.ZOMBIE_LOOKS.size()]
	var who := "body_" + str(look.get("local", ""))
	return who if preload("res://scripts/loot_tables.gd").LOOT.has(who) else "body"


## What is in the pockets: mostly nothing. `db` is the ItemDB autoload.
static func body_items(db: Node, zombie_name: String, world_seed: int, cid: String) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(world_seed ^ ("body:" + cid).hash()) + 7
	var out: Array = []
	if rng.randf() >= BODY_SHARE:
		return out
	var entries: Array = db.LOOT[body_table(zombie_name)]
	var total := 0
	for e in entries:
		total += int(e[1])
	for i in (2 if rng.randf() < SECOND_SHARE else 1):
		var pick := rng.randi_range(1, total)
		var acc := 0
		for e in entries:
			acc += int(e[1])
			if pick <= acc:
				db.add_to_stacks(out, str(e[0]), rng.randi_range(int(e[2]), int(e[3])), 0)
				break
	return out


## The container id of the trunk of the wreck standing at `at`.
static func wreck_id(at: Vector2) -> String:
	return "wreck_%d_%d" % [roundi(at.x * 10.0), roundi(at.y * 10.0)]


static func wreck_pos(cid: String) -> Vector3:
	var p := cid.split("_")
	return Vector3(int(p[1]) * 0.1, 0.0, int(p[2]) * 0.1)


static func stuck(world_seed: int, cid: String) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(world_seed ^ ("stuck:" + cid).hash()) + 3
	return rng.randf() < STUCK_SHARE


## {at: Vector2, count} of the stones of chunk `c`, or {}: on the shoulder of one of its roads, off the paving.
## `free` is called with a point and says whether something may lie there.
static func stones(world_seed: int, c: Vector2i, chunk_m: int, roads: Array, free: Callable) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(world_seed ^ ("stones:%d,%d" % [c.x, c.y]).hash()) + 11
	if roads.is_empty() or rng.randf() >= STONE_SHARE:
		return {}
	var area := Rect2(Vector2(c * chunk_m), Vector2(chunk_m, chunk_m))
	var on_road := func(p: Vector2) -> bool:
		return roads.any(func(r): return Rect2(r).has_point(p))
	for attempt in 12:
		var r := Rect2(roads[rng.randi() % roads.size()])
		var p := r.position + Vector2(rng.randf(), rng.randf()) * r.size
		var dir: Vector2 = [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN][rng.randi() % 4]
		for i in 30:
			if not on_road.call(p):
				break
			p += dir * 0.5
		p += dir * 0.3
		if area.has_point(p) and not on_road.call(p) and free.call(p):
			return {"at": p, "count": rng.randi_range(STONES_MIN, STONES_MAX)}
	return {}
