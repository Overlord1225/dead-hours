extends RefCounted
## Where antibiotics are sure to be. Every pharmacy and ward room has at least one, and one home in three has one
## somewhere; homes get none by chance. From the world seed and the map alone, so nothing has to be saved. Containers
## never refill, so this counts once. With the "refill" rule on they do, and this counts again at each refill.

const CONTAINER := preload("res://scripts/container.gd")

const ITEM := "antibiotics"
const HOMES := ["house", "rowhouse", "apartment", "shack"]
const HOME_ONE_IN := 3
const TABLES := ["pharmacy", "ward"]  # their rooms always hold one
const NOT_SEARCHED := ["bed", "stove", "sink", "pump"]


## Adds to, or takes from, what container `cid` at `pos` was filled with.
static func apply(map, world_seed: int, cid: String, pos: Vector3, items: Array) -> void:
	var b := building(map, pos)
	if b.is_empty():
		return
	var home: bool = b["kind"] in HOMES
	if home:
		for i in range(items.size() - 1, -1, -1):
			if items[i]["id"] == ITEM:
				items.remove_at(i)
	if cid in sure(map, world_seed, b) and not items.any(func(s): return s["id"] == ITEM):
		items.append({"id": ITEM, "count": 1, "dur": 0, "t": 0.0})


## The whole building (map_data.gd plan) around `pos`, empty outdoors.
static func building(map, pos: Vector3) -> Dictionary:
	for b in map.plan(map.chunk_of(pos))["buildings"]:
		if Rect2(b["full"]).has_point(Vector2(pos.x, pos.z)):
			return b.get("whole", b)
	return {}


## The containers of building `b` that hold antibiotics for sure.
static func sure(map, world_seed: int, b: Dictionary) -> Array:
	var full := Rect2(b["full"])
	var home: bool = b["kind"] in HOMES
	var key := "%s:%s" % [ITEM, b["full"]]
	if home and absi(hash([world_seed, key])) % HOME_ONE_IN != 0:
		return []
	var groups := {}  # one pick from each: the home, or a pharmacy or ward room
	var lo: Vector2i = map.chunk_of(Vector3(full.position.x, 0.0, full.position.y))
	var hi: Vector2i = map.chunk_of(Vector3(full.end.x - 0.01, 0.0, full.end.y - 0.01))
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			for ct in map.plan(Vector2i(x, z))["containers"]:
				var table := str(ct["table"])
				if not full.has_point(ct["pos"]) or table == "" or ct["kind"] in NOT_SEARCHED or ct["kind"] in CONTAINER.FURNITURE \
						or not (home or table in TABLES):
					continue
				var group := [] if home else [table, ct["floor"], _room(b, int(ct["floor"]), ct["pos"])]
				if not groups.has(group):
					groups[group] = []
				groups[group].append(str(ct["id"]))
	var out: Array = []
	for group in groups:
		var ids: Array = groups[group]
		ids.sort()
		out.append(ids[absi(hash([world_seed, key, group])) % ids.size()])
	return out


static func _room(b: Dictionary, floor_no: int, at: Vector2) -> Rect2:
	var rooms: Array = b["rooms"] if floor_no == 0 else []
	for u in b["upper"]:
		if u["floor"] == floor_no:
			rooms = u["rooms"]
	for room in rooms:
		if Rect2(room["rect"]).has_point(at):
			return Rect2(room["rect"])
	return Rect2()
