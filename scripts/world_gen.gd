extends RefCounted
## Deterministic town generator. Pure data: the same seed and cell give the same plan on every peer.
## Uses only a seeded RandomNumberGenerator, never the global one. All coordinates are integer meters
## so walls, doors and the zombie path grid line up.
##
## Layout: the town is a grid of CELL x CELL blocks. Roads run along the min-x and min-z edge of each
## cell (ROAD wide). The remaining lot holds a house, a store, or a park.

const CELL := 24
const TOWN_MIN := -4
const TOWN_MAX := 3
const ROAD := 6


static func in_town(c: Vector2i) -> bool:
	return c.x >= TOWN_MIN and c.x <= TOWN_MAX and c.y >= TOWN_MIN and c.y <= TOWN_MAX


static func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


static func _rng(world_seed: int, c: Vector2i) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = absi((world_seed * 31 + c.x * 73856093) ^ (c.y * 19349663)) + 1
	return r


## Parked cars along the roads: [{id, pos: Vector3, rot: float, fuel: float}]. Same on every peer.
static func vehicles(world_seed: int) -> Array:
	var out: Array = []
	for cx in range(TOWN_MIN, TOWN_MAX + 1):
		for cz in range(TOWN_MIN, TOWN_MAX + 1):
			var c := Vector2i(cx, cz)
			var rng := _rng(world_seed ^ 0x5EED, c)
			if rng.randf() < 0.4:
				out.append({
					"id": "v_%d_%d" % [cx, cz],
					"pos": Vector3(cx * CELL + 8.0 + rng.randf() * 14.0, 0.0, cz * CELL + 3.0),
					"rot": PI * 0.5,
					"fuel": 8.0 + rng.randf() * 22.0})
	return out


## Containers with an empty table are appliances (stove, sink) and have no loot.
static func _container_specs(room_type: String) -> Array:
	match room_type:
		"kitchen":
			return [["fridge", "kitchen"], ["stove", ""], ["sink", ""], ["cupboard", "kitchen"]]
		"bedroom":
			return [["wardrobe", "bedroom"], ["bed", "bed"]]
		"bathroom":
			return [["cabinet", "bathroom"], ["sink", ""]]
		"garage":
			return [["toolbox", "garage"], ["shelf", "garage"]]
		"store":
			return [["shelf", "store"], ["shelf", "store"], ["shelf", "store"], ["shelf", "store"]]
	return [["cupboard", "living"]]


## Plan for one cell:
## {cell, road, trees: [Vector2], containers: [{id, pos: Vector2, kind, table}],
##  buildings: [{rect: Rect2i, kind, door_x, partition: {x, gap_z} or {}, rooms: [{rect, type}]}]}
static func plan(world_seed: int, c: Vector2i) -> Dictionary:
	var rng := _rng(world_seed, c)
	var out := {"cell": c, "road": in_town(c), "buildings": [], "containers": [], "trees": []}
	var ox := c.x * CELL
	var oz := c.y * CELL

	if not in_town(c):
		for i in 5:
			out["trees"].append(Vector2(ox + rng.randf_range(1, CELL - 1), oz + rng.randf_range(1, CELL - 1)))
		return out

	var lot := Rect2i(ox + ROAD, oz + ROAD, CELL - ROAD, CELL - ROAD)  # 18 x 18
	var roll := rng.randf()
	if roll < 0.2:
		for i in 6:
			out["trees"].append(Vector2(
				lot.position.x + rng.randf_range(1, lot.size.x - 1),
				lot.position.y + rng.randf_range(1, lot.size.y - 1)))
		return out

	var large := roll > 0.8
	var w := rng.randi_range(12, 14) if large else rng.randi_range(8, 12)
	var d := rng.randi_range(10, 13) if large else rng.randi_range(6, 9)
	var bx := lot.position.x + 1 + rng.randi_range(0, lot.size.x - 2 - w)
	var bz := lot.position.y + 1 + rng.randi_range(0, lot.size.y - 2 - d)
	var rect := Rect2i(bx, bz, w, d)
	var b := {"rect": rect, "kind": "store" if large else "house",
		"door_x": bx + floori(w / 2.0), "partition": {}, "rooms": []}

	if large:
		b["rooms"].append({"rect": rect, "type": "store"})
	else:
		var types := ["kitchen", "bedroom", "living", "bathroom", "garage"]
		for i in range(types.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp: String = types[i]
			types[i] = types[j]
			types[j] = tmp
		if w >= 10:
			var s := rng.randi_range(4, w - 4)
			var gz := bz + 1 + rng.randi_range(0, d - 4)
			b["partition"] = {"x": bx + s, "gap_z": gz}
			b["rooms"].append({"rect": Rect2i(bx, bz, s, d), "type": types[0]})
			b["rooms"].append({"rect": Rect2i(bx + s, bz, w - s, d), "type": types[1]})
		else:
			b["rooms"].append({"rect": rect, "type": types[0]})

	var idx := 0
	for room in b["rooms"]:
		var rr: Rect2i = room["rect"]
		var specs := _container_specs(room["type"])
		for i in specs.size():
			var cx := rr.position.x + 1.5 + i * 2.0
			if cx > rr.end.x - 1.0:
				break
			out["containers"].append({
				"id": "c_%d_%d_%d" % [c.x, c.y, idx],
				"pos": Vector2(cx, rr.position.y + 1.0),
				"kind": specs[i][0],
				"table": specs[i][1]})
			idx += 1

	out["buildings"].append(b)
	return out
