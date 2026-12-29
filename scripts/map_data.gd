extends RefCounted
## A fixed map loaded from `maps/<name>/`: map.json, chunks/<x>_<z>.json and templates in buildings.json.
## Pure data, no nodes. Same files give the same world on every peer; `data_hash` proves it.
##
## map.json:    {name, format, chunk_min: [x, z], chunk_max: [x, z] (inclusive), spawn_points: [[x, z], ...]}
##   optional zones: [{id, rects: [[x, z, w, d]] world meters, density: zombies per chunk, day: x1.0, night: x1.0}]
##   (zones must not overlap; zombies spawn only inside a zone)
##   optional large: [{template, x, z}] buildings that may cross chunk borders. plan() cuts each into per-chunk
##   pieces; ids come from the list index, so they do not depend on the cut.
## buildings.json: {template_id: {kind, size: [w, d], door_x, partition: {x, gap_z} or null,
##                  rooms: [{rect: [x, z, w, d], type}], containers: [{pos: [x, z], kind, table}], tags: [String] (optional)}}
##                  optional walls: [[x0, z0, x1, z1]] interior wall lines (axis-aligned, integers; doorways are left as gaps between segments).
##                  Everything is relative to the building origin (its min corner). The door is in the +z wall.
##                  optional doors: [{side: "n"|"s"|"w"|"e", at}] more entrances; `at` is the middle of the 2 m gap,
##                  in meters from the building's min corner along that wall.
## chunks/<x>_<z>.json (read lazily, on a worker thread via request_plan): {roads: [[x, z, w, d]], water: [[x, z, w, d]] (not walkable; a bridge is a road across a gap in the water), buildings: [{template, x, z}], trees: [[x, z]],
##                       vehicles: [{x, z, rot, fuel}]}  world meters. A missing file is empty terrain.

const CHUNK := 32
const FORMAT := 1
const ITEM_DB := preload("res://scripts/loot_tables.gd")  # loot tables and tags that templates must name
const GEOM := preload("res://scripts/building_geometry.gd")
const DEFAULT_BASE := "res://maps"

var map_name := ""
var chunk_min := Vector2i.ZERO
var chunk_max := Vector2i.ZERO
var spawn_points: Array[Vector3] = []
var zones: Array[Dictionary] = []  # {id, rects: Array[Rect2i], density, day, night}
var templates := {}  # id -> Dictionary
var data_hash := ""
var errors: Array[String] = []

var _chunk_paths := {}  # Vector2i -> file path of a chunk that has data (parsed lazily)
var _large: Array = []  # {building (whole), containers} per valid "large" entry; read-only after loading
var _large_index := {}  # Vector2i -> indices into _large of what reaches that chunk; read-only after loading
var _plans := {}  # Vector2i -> plan, filled by plan() or by a worker thread
var _pending := {}  # Vector2i -> true while a worker thread builds that plan
var _mutex := Mutex.new()  # guards _plans, _pending and errors


static func chunk_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CHUNK), floori(p.z / CHUNK))


static func load_map(name: String, base: String = DEFAULT_BASE) -> RefCounted:
	var m = load("res://scripts/map_data.gd").new()
	m._load(name, base)
	return m


func ok() -> bool:
	return errors.is_empty()


func in_bounds(c: Vector2i) -> bool:
	return c.x >= chunk_min.x and c.x <= chunk_max.x and c.y >= chunk_min.y and c.y <= chunk_max.y


## World rectangle in meters, as Rect2 (x, z, w, d).
func world_rect() -> Rect2:
	return Rect2(chunk_min.x * CHUNK, chunk_min.y * CHUNK,
		(chunk_max.x - chunk_min.x + 1) * CHUNK, (chunk_max.y - chunk_min.y + 1) * CHUNK)


func chunk_count() -> int:
	return (chunk_max.x - chunk_min.x + 1) * (chunk_max.y - chunk_min.y + 1)


## Chunks that have something in them: a data file, or a part of a large building.
func data_chunks() -> Array:
	var out := _chunk_paths.keys()
	for c in _large_index:
		if not _chunk_paths.has(c):
			out.append(c)
	return out


## Every large building whole, not cut into chunk pieces.
func large_buildings() -> Array:
	return _large.map(func(e): return e["building"])


## Plan for one chunk, ready for the chunk builder:
## {cell, roads: [Rect2i], water: [Rect2i], trees: [Vector2], containers: [{id, pos: Vector2, kind, table, tags}],
##  vehicles: [{id, pos: Vector3, rot, fuel}],
##  buildings: [{id, door_id, rect: Rect2i, full: Rect2i, kind, door_x,
##               doors: [{id, pos: Vector2i, side}] (the door_x one first),
##               partition: {x, gap_z} or {}, walls: [[Vector2i, Vector2i]], rooms: [{rect, type}]}]}
## A piece of a large building also has large: true and segments (this chunk's share of the walls); its rect and
## rooms are clipped to the chunk and doors holds only those in it. full is the whole building (== rect if ordinary).
func plan(c: Vector2i) -> Dictionary:
	_mutex.lock()
	var cached: Variant = _plans.get(c)
	_mutex.unlock()
	if cached != null:
		return cached
	var out := _build_plan(c)
	_mutex.lock()
	_plans[c] = out
	_mutex.unlock()
	return out


## Starts building a chunk's plan on a worker thread, so reading and parsing it does not stall a frame.
func request_plan(c: Vector2i) -> void:
	_mutex.lock()
	var skip := _plans.has(c) or _pending.has(c)
	if not skip:
		_pending[c] = true
	_mutex.unlock()
	if skip:
		return
	WorkerThreadPool.add_task(func():
		var out := _build_plan(c)
		_mutex.lock()
		_plans[c] = out
		_pending.erase(c)
		_mutex.unlock())


func plan_ready(c: Vector2i) -> bool:
	_mutex.lock()
	var ready := _plans.has(c)
	_mutex.unlock()
	return ready


## Forget a plan that is no longer needed (the chunk was unloaded), to keep memory flat on a big map.
func drop_plan(c: Vector2i) -> void:
	_mutex.lock()
	_plans.erase(c)
	_mutex.unlock()


## Reads every chunk once and returns all problems found. For tools and tests.
func validate_all() -> Array[String]:
	for c in data_chunks():
		plan(c)
		drop_plan(c)
	_mutex.lock()
	var copy := errors.duplicate()
	_mutex.unlock()
	return copy


func _build_plan(c: Vector2i) -> Dictionary:
	var out := {"cell": c, "roads": [], "water": [], "trees": [], "containers": [], "vehicles": [], "buildings": []}
	var raw: Dictionary = _read_chunk(c)
	for r in raw.get("roads", []):
		out["roads"].append(Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3])))
	for r in raw.get("water", []):
		out["water"].append(Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3])))
	for t in raw.get("trees", []):
		out["trees"].append(Vector2(float(t[0]), float(t[1])))
	var idx := 0
	var n := 0
	for b in raw.get("buildings", []):
		if not templates.has(b.get("template", "")):
			continue  # reported by _check_chunk
		var tpl: Dictionary = templates[b["template"]]
		var ox := int(b["x"])
		var oz := int(b["z"])
		out["buildings"].append(_make_building(tpl, ox, oz, "b_%d_%d_%d" % [c.x, c.y, n], "d_%d_%d_%d" % [c.x, c.y, n]))
		var made := _make_containers(tpl, ox, oz, "c_%d_%d_" % [c.x, c.y], idx)
		out["containers"].append_array(made)
		idx += made.size()
		n += 1
	var vi := 0
	for v in raw.get("vehicles", []):
		var entry := {
			"id": "v_%d_%d_%d" % [c.x, c.y, vi],
			"pos": Vector3(float(v["x"]), 0.0, float(v["z"])),
			"rot": float(v.get("rot", 0.0)), "fuel": float(v.get("fuel", 15.0)), "type": str(v.get("type", "sedan"))}
		if v.has("hp"):
			entry["hp"] = float(v["hp"])
		if v.has("locked"):
			entry["locked"] = bool(v["locked"])  # the author decides; without it a seeded share needs a key
		out["vehicles"].append(entry)
		vi += 1
	for i in _large_index.get(c, []):
		_add_piece(out, _large[i], c)
	return out


## A whole building from a template, at (ox, oz).
func _make_building(tpl: Dictionary, ox: int, oz: int, id: String, door_id: String) -> Dictionary:
	var size: Array = tpl["size"]
	var part := {}
	if tpl.get("partition") != null:
		part = {"x": ox + int(tpl["partition"]["x"]), "gap_z": oz + int(tpl["partition"]["gap_z"])}
	var rooms: Array = []
	for room in tpl["rooms"]:
		var rr: Array = room["rect"]
		rooms.append({"rect": Rect2i(ox + int(rr[0]), oz + int(rr[1]), int(rr[2]), int(rr[3])), "type": room["type"]})
	var walls: Array = []
	for w in tpl.get("walls", []):
		walls.append([Vector2i(ox + int(w[0]), oz + int(w[1])), Vector2i(ox + int(w[2]), oz + int(w[3]))])
	var doors: Array = [{"id": door_id, "pos": Vector2i(ox + int(tpl["door_x"]), oz + int(size[1])), "side": "s"}]
	var extras: Variant = tpl.get("doors", [])
	for extra in (extras if extras is Array else []):
		if not _is_door(extra):
			continue  # reported by _check_template
		var side := str(extra["side"])
		var at := int(extra["at"])
		var pos := Vector2i(ox + at, oz if side == "n" else oz + int(size[1]))
		if side == "w" or side == "e":
			pos = Vector2i(ox if side == "w" else ox + int(size[0]), oz + at)
		doors.append({"id": "%s_%d" % [door_id, doors.size()], "pos": pos, "side": side})
	var rect := Rect2i(ox, oz, int(size[0]), int(size[1]))
	return {"id": id, "door_id": door_id, "rect": rect, "full": rect, "kind": tpl["kind"],
		"door_x": ox + int(tpl["door_x"]), "doors": doors, "partition": part, "walls": walls, "rooms": rooms}


## True if a template door has a side and a number for `at`, so a building can be made with it.
static func _is_door(door: Variant) -> bool:
	return door is Dictionary and str(door.get("side", "")) in ["n", "s", "w", "e"] and door.get("at", 0) is float


## The containers and pumps of a building at (ox, oz), with ids `prefix` + first, first + 1, ... in template order.
func _make_containers(tpl: Dictionary, ox: int, oz: int, prefix: String, first: int) -> Array:
	var out: Array = []
	for ct in tpl.get("containers", []):
		var cp: Array = ct["pos"]
		out.append({
			"id": prefix + str(first + out.size()),
			"pos": Vector2(ox + float(cp[0]), oz + float(cp[1])),
			"kind": ct["kind"], "table": ct.get("table", ""), "tags": tpl.get("tags", [])})
	for pp in tpl.get("pumps", []):
		out.append({
			"id": prefix + str(first + out.size()),
			"pos": Vector2(ox + float(pp[0]), oz + float(pp[1])),
			"kind": "pump", "table": "", "tags": []})
	return out


## Adds to plan `out` what chunk `c` holds of a large building: its share of the walls, floor, doors and containers.
func _add_piece(out: Dictionary, entry: Dictionary, c: Vector2i) -> void:
	for ct in entry["containers"]:
		if chunk_of(Vector3(ct["pos"].x, 0, ct["pos"].y)) == c:
			out["containers"].append(ct)
	var b: Dictionary = entry["building"]
	var area := Rect2i(c * CHUNK, Vector2i(CHUNK, CHUNK))
	var rect: Rect2i = b["rect"].intersection(area)
	var segments: Array = GEOM.clip_segments(GEOM.wall_segments(b), c, CHUNK)
	var doors: Array = b["doors"].filter(func(d): return chunk_of(Vector3(d["pos"].x, 0, d["pos"].y)) == c)
	if not rect.has_area() and segments.is_empty() and doors.is_empty():
		return  # only a container or pump of this building is here
	var rooms: Array = []
	for room in b["rooms"]:
		var part: Rect2i = room["rect"].intersection(area)
		if part.has_area():
			rooms.append({"rect": part, "type": room["type"]})
	var piece := b.duplicate()
	piece.merge({"rect": rect, "segments": segments, "doors": doors, "rooms": rooms}, true)
	out["buildings"].append(piece)


## Every vehicle spawn on the map (used once when a new world starts).
func all_vehicles() -> Array:
	var out: Array = []
	for c in data_chunks():
		out.append_array(plan(c)["vehicles"])
		drop_plan(c)
	return out


## Every vehicle spawn and every lootable container of the map, in one pass over the chunks (a new world uses it
## to put the vehicle keys into buildings). Containers: {id, pos: Vector2, kind, table}; only those with a loot table.
func scan_world() -> Dictionary:
	var vehicles: Array = []
	var containers: Array = []
	for c in data_chunks():
		var p := plan(c)
		vehicles.append_array(p["vehicles"])
		for ct in p["containers"]:
			if str(ct["table"]) != "" and str(ct["table"]) != "bed":
				containers.append({"id": ct["id"], "pos": ct["pos"], "kind": ct["kind"], "table": ct["table"]})
		drop_plan(c)
	return {"vehicles": vehicles, "containers": containers}


func _read_chunk(c: Vector2i) -> Dictionary:
	if not _chunk_paths.has(c):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(_chunk_paths[c]))
	if not parsed is Dictionary:
		_fail("chunk %d_%d: not a valid JSON object" % [c.x, c.y])
		return {}
	_check_chunk(c, parsed)
	return parsed


## The zone containing a world position, or {} (no zone, so no spawns there).
func zone_at(x: float, z: float) -> Dictionary:
	var cell := Vector2i(floori(x), floori(z))
	for zn in zones:
		for r in zn["rects"]:
			if r.has_point(cell):
				return zn
	return {}


func random_spawn() -> Vector3:
	if spawn_points.is_empty():
		return Vector3.ZERO
	return spawn_points[randi() % spawn_points.size()]


# ---------------------------------------------------------------- loading

func _fail(msg: String) -> void:
	_mutex.lock()
	errors.append(msg)
	_mutex.unlock()


func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var bytes := FileAccess.get_file_as_bytes(path)
	_hash_ctx.update(path.get_file().to_utf8_buffer())
	_hash_ctx.update(bytes)
	var parsed = JSON.parse_string(bytes.get_string_from_utf8())
	if parsed == null:
		_fail("%s: not valid JSON" % path)
	return parsed


var _hash_ctx := HashingContext.new()


func _load(name: String, base: String) -> void:
	map_name = name
	var dir := "%s/%s" % [base, name]
	_hash_ctx.start(HashingContext.HASH_SHA256)
	var meta = _read_json(dir + "/map.json")
	if not meta is Dictionary:
		if errors.is_empty():
			_fail("map '%s' not found (no %s/map.json)" % [name, dir])
		return
	if int(meta.get("format", 0)) != FORMAT:
		_fail("map format %s is not supported (need %d)" % [str(meta.get("format")), FORMAT])
		return
	var lo = meta.get("chunk_min")
	var hi = meta.get("chunk_max")
	if not (lo is Array and hi is Array and lo.size() == 2 and hi.size() == 2):
		_fail("map.json needs chunk_min and chunk_max as [x, z]")
		return
	chunk_min = Vector2i(int(lo[0]), int(lo[1]))
	chunk_max = Vector2i(int(hi[0]), int(hi[1]))
	if chunk_max.x < chunk_min.x or chunk_max.y < chunk_min.y:
		_fail("chunk_max is smaller than chunk_min")
		return
	_load_zones(meta.get("zones", []))
	var tpls = _read_json(dir + "/buildings.json")
	if tpls is Dictionary:
		for id in tpls:
			_check_template(str(id), tpls[id])
		templates = tpls
	elif tpls == null and errors.is_empty():
		templates = {}
	for c in range(chunk_min.x, chunk_max.x + 1):
		for z in range(chunk_min.y, chunk_max.y + 1):
			var path := "%s/chunks/%d_%d.json" % [dir, c, z]
			if FileAccess.file_exists(path):
				_hash_ctx.update(path.get_file().to_utf8_buffer())
				_hash_ctx.update(FileAccess.get_file_as_bytes(path))
				_chunk_paths[Vector2i(c, z)] = path
	_load_large(meta.get("large", []))
	var sp = meta.get("spawn_points", [])
	if not sp is Array or sp.is_empty():
		_fail("map.json needs at least one spawn point")
	else:
		for p in sp:
			spawn_points.append(Vector3(float(p[0]), 0.0, float(p[1])))
	data_hash = _hash_ctx.finish().hex_encode()


func _load_zones(raw: Variant) -> void:
	if not raw is Array:
		_fail("map.json: zones must be a list")
		return
	var seen := {}
	var world := world_rect()
	for z in raw:
		var id := str(z.get("id", "")) if z is Dictionary else ""
		if id.is_empty():
			_fail("zone without an id")
			continue
		if seen.has(id):
			_fail("zone '%s' is listed twice" % id)
			continue
		seen[id] = true
		var rects: Array[Rect2i] = []
		for r in z.get("rects", []):
			if not (r is Array and r.size() == 4):
				_fail("zone '%s': a rect must be [x, z, w, d]" % id)
				continue
			var rect := Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3]))
			if rect.size.x <= 0 or rect.size.y <= 0 or not Rect2i(world).encloses(rect):
				_fail("zone '%s': rect %s is empty or outside the map" % [id, str(r)])
				continue
			rects.append(rect)
		if rects.is_empty():
			_fail("zone '%s' has no rects" % id)
			continue
		zones.append({"id": id, "rects": rects, "density": float(z.get("density", 1.0)),
			"day": float(z.get("day", 1.0)), "night": float(z.get("night", 1.0))})


## Builds the large buildings and notes which chunks each one reaches. A bad entry is reported and skipped; the
## others keep their index, so their ids do not move.
func _load_large(raw: Variant) -> void:
	if not raw is Array:
		_fail("map.json: large must be a list")
		return
	for i in raw.size():
		var e = raw[i]
		if not (e is Dictionary and e.get("template") is String and e.get("x") is float and e.get("z") is float):
			_fail("map.json: large %d needs a template, x and z" % i)
			continue
		if e["x"] != floorf(e["x"]) or e["z"] != floorf(e["z"]):
			_fail("map.json: large %d: x and z must be whole numbers" % i)
			continue
		if not templates.has(e["template"]):
			_fail("map.json: large %d: unknown template '%s'" % [i, e["template"]])
			continue
		var tpl = templates[e["template"]]
		if not (tpl is Dictionary and tpl.has_all(["kind", "size", "door_x", "rooms"])):
			continue  # reported by _check_template
		var rot: Variant = e.get("rot", 0.0)  # JSON numbers are floats
		if not (rot is float and rot == 0.0):
			_fail("map.json: large %d: building rotation is not supported yet" % i)
			continue
		var b := _make_building(tpl, int(e["x"]), int(e["z"]), "b_L%d" % i, "d_L%d" % i)
		b["large"] = true
		var containers := _make_containers(tpl, int(e["x"]), int(e["z"]), "c_L%d_" % i, 0)
		var reached := {}
		var lo := chunk_of(Vector3(b["rect"].position.x, 0, b["rect"].position.y))
		var hi := chunk_of(Vector3(b["rect"].end.x, 0, b["rect"].end.y))  # the end too: east and south walls lie on it
		for x in range(lo.x, hi.x + 1):
			for z in range(lo.y, hi.y + 1):
				reached[Vector2i(x, z)] = true
		for ct in containers:
			reached[chunk_of(Vector3(ct["pos"].x, 0, ct["pos"].y))] = true  # a pump stands outside the walls
		for c in reached:
			if not _large_index.has(c):
				_large_index[c] = []
			_large_index[c].append(_large.size())
		_large.append({"building": b, "containers": containers})


func _check_template(id: String, t: Variant) -> void:
	if not t is Dictionary:
		_fail("template %s: expected an object" % id)
		return
	for key in ["kind", "size", "door_x", "rooms"]:
		if not t.has(key):
			_fail("template %s: missing '%s'" % [id, key])
			return
	var size: Array = t["size"]
	var w := int(size[0])
	var d := int(size[1])
	var dx := int(t["door_x"])
	if dx < 1 or dx > w - 2:
		_fail("template %s: door_x %d leaves no wall beside the door" % [id, dx])
	var extras: Variant = t.get("doors", [])
	if not extras is Array:
		_fail("template %s: doors must be a list" % id)
		extras = []
	var taken := {"n": [], "s": [dx], "w": [], "e": []}  # where the doors on each wall are
	for door in extras:
		var side := str(door.get("side", "")) if door is Dictionary else ""
		if not side in ["n", "s", "w", "e"]:
			_fail("template %s: door %s needs a side of n, s, w or e" % [id, str(door)])
			continue
		if not _is_door(door):
			_fail("template %s: door %s needs a number for at" % [id, str(door)])
			continue
		var length := w if side in ["n", "s"] else d
		var at := int(door.get("at", 0))
		if at < 1 or at > length - 2:
			_fail("template %s: door %s leaves no wall beside it" % [id, str(door)])
		if taken[side].any(func(other): return absi(at - other) < 2):
			_fail("template %s: door %s overlaps another door on that wall" % [id, str(door)])
		taken[side].append(at)
	for room in t["rooms"]:
		var r: Array = room["rect"]
		if int(r[0]) < 0 or int(r[1]) < 0 or int(r[0]) + int(r[2]) > w or int(r[1]) + int(r[3]) > d:
			_fail("template %s: a room sticks out of the building" % id)
	for wl in t.get("walls", []):
		var a := int(wl[0])
		var b := int(wl[1])
		var e := int(wl[2])
		var f := int(wl[3])
		if (a != e) == (b != f):
			_fail("template %s: interior wall %s is not a straight line" % [id, str(wl)])
		elif a < 0 or b < 0 or e > w or f > d or a > e or b > f or (a == e and (a < 1 or a > w - 1)) or (b == f and (b < 1 or b > d - 1)):
			_fail("template %s: interior wall %s is not inside the building" % [id, str(wl)])
	if t.get("containers", []).is_empty():
		_fail("template %s: has no containers, so it can never hold loot" % id)
	for tag in t.get("tags", []):
		if not ITEM_DB.TAG_LOOT.has(str(tag)):
			_fail("template %s: unknown loot tag '%s'" % [id, str(tag)])
	for pp in t.get("pumps", []):
		if float(pp[0]) < 0.0 or float(pp[0]) > w or float(pp[1]) < d + 3.0 or float(pp[1]) > d + 14.0:
			_fail("template %s: pump %s must stand 3 to 14 m in front of the building (the door side)" % [id, str(pp)])
	for ct in t.get("containers", []):
		var p: Array = ct["pos"]
		if float(p[0]) < 0.0 or float(p[1]) < 0.0 or float(p[0]) > w or float(p[1]) > d:
			_fail("template %s: container '%s' is outside the building" % [id, ct.get("kind", "?")])
		var table := str(ct.get("table", ""))
		if table != "" and table != "bed" and not ITEM_DB.LOOT.has(table):
			_fail("template %s: container '%s' has unknown loot table '%s'" % [id, ct.get("kind", "?"), table])


func _check_chunk(c: Vector2i, raw: Dictionary) -> void:
	var lo := c * CHUNK
	var area := Rect2i(lo, Vector2i(CHUNK, CHUNK))
	for b in raw.get("buildings", []):
		if not templates.has(b.get("template", "")):
			_fail("chunk %d_%d: unknown template '%s'" % [c.x, c.y, str(b.get("template"))])
			continue
		if int(b.get("rot", 0)) != 0:
			_fail("chunk %d_%d: building rotation is not supported yet" % [c.x, c.y])
		var size: Array = templates[b["template"]]["size"]
		var r := Rect2i(int(b["x"]), int(b["z"]), int(size[0]), int(size[1]))
		if not area.encloses(r):
			_fail("chunk %d_%d: building '%s' at %d,%d crosses the chunk border" % [c.x, c.y, b["template"], r.position.x, r.position.y])
