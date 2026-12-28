extends RefCounted
## A fixed map loaded from `maps/<name>/`: map.json, chunks/<x>_<z>.json and templates in buildings.json.
## Pure data, no nodes. Same files give the same world on every peer; `data_hash` proves it.
##
## map.json:    {name, format, chunk_min: [x, z], chunk_max: [x, z] (inclusive), spawn_points: [[x, z], ...]}
## buildings.json: {template_id: {kind, size: [w, d], door_x, partition: {x, gap_z} or null,
##                  rooms: [{rect: [x, z, w, d], type}], containers: [{pos: [x, z], kind, table}]}}
##                  Everything is relative to the building origin (its min corner). The door is in the +z wall.
## chunks/<x>_<z>.json: {roads: [[x, z, w, d]], buildings: [{template, x, z}], trees: [[x, z]],
##                       vehicles: [{x, z, rot, fuel}]}  world meters. A missing file is empty terrain.

const CHUNK := 32
const FORMAT := 1
const DEFAULT_BASE := "res://maps"

var map_name := ""
var chunk_min := Vector2i.ZERO
var chunk_max := Vector2i.ZERO
var spawn_points: Array[Vector3] = []
var templates := {}  # id -> Dictionary
var data_hash := ""
var errors: Array[String] = []

var _chunk_raw := {}  # Vector2i -> Dictionary
var _plans := {}  # Vector2i -> cached plan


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


## Chunks that have a data file.
func data_chunks() -> Array:
	return _chunk_raw.keys()


## Plan for one chunk, ready for the chunk builder:
## {cell, roads: [Rect2i], trees: [Vector2], containers: [{id, pos: Vector2, kind, table}],
##  vehicles: [{id, pos: Vector3, rot, fuel}],
##  buildings: [{id, door_id, rect: Rect2i, kind, door_x, partition: {x, gap_z} or {}, rooms: [{rect, type}]}]}
func plan(c: Vector2i) -> Dictionary:
	if _plans.has(c):
		return _plans[c]
	var out := {"cell": c, "roads": [], "trees": [], "containers": [], "vehicles": [], "buildings": []}
	var raw: Dictionary = _chunk_raw.get(c, {})
	for r in raw.get("roads", []):
		out["roads"].append(Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3])))
	for t in raw.get("trees", []):
		out["trees"].append(Vector2(float(t[0]), float(t[1])))
	var idx := 0
	var n := 0
	for b in raw.get("buildings", []):
		var tpl: Dictionary = templates[b["template"]]
		var ox := int(b["x"])
		var oz := int(b["z"])
		var size: Array = tpl["size"]
		var part := {}
		if tpl.get("partition") != null:
			part = {"x": ox + int(tpl["partition"]["x"]), "gap_z": oz + int(tpl["partition"]["gap_z"])}
		var rooms: Array = []
		for room in tpl["rooms"]:
			var rr: Array = room["rect"]
			rooms.append({"rect": Rect2i(ox + int(rr[0]), oz + int(rr[1]), int(rr[2]), int(rr[3])), "type": room["type"]})
		out["buildings"].append({
			"id": "b_%d_%d_%d" % [c.x, c.y, n], "door_id": "d_%d_%d_%d" % [c.x, c.y, n],
			"rect": Rect2i(ox, oz, int(size[0]), int(size[1])), "kind": tpl["kind"],
			"door_x": ox + int(tpl["door_x"]), "partition": part, "rooms": rooms})
		for ct in tpl.get("containers", []):
			var cp: Array = ct["pos"]
			out["containers"].append({
				"id": "c_%d_%d_%d" % [c.x, c.y, idx],
				"pos": Vector2(ox + float(cp[0]), oz + float(cp[1])),
				"kind": ct["kind"], "table": ct.get("table", "")})
			idx += 1
		n += 1
	var vi := 0
	for v in raw.get("vehicles", []):
		out["vehicles"].append({
			"id": "v_%d_%d_%d" % [c.x, c.y, vi],
			"pos": Vector3(float(v["x"]), 0.0, float(v["z"])),
			"rot": float(v.get("rot", 0.0)), "fuel": float(v.get("fuel", 15.0))})
		vi += 1
	_plans[c] = out
	return out


## Every vehicle spawn on the map (used once when a new world starts).
func all_vehicles() -> Array:
	var out: Array = []
	for c in _chunk_raw:
		out.append_array(plan(c)["vehicles"])
	return out


func random_spawn() -> Vector3:
	if spawn_points.is_empty():
		return Vector3.ZERO
	return spawn_points[randi() % spawn_points.size()]


# ---------------------------------------------------------------- loading

func _fail(msg: String) -> void:
	errors.append(msg)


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
	var tpls = _read_json(dir + "/buildings.json")
	if tpls is Dictionary:
		for id in tpls:
			_check_template(str(id), tpls[id])
		templates = tpls
	elif tpls == null and errors.is_empty():
		templates = {}
	for c in range(chunk_min.x, chunk_max.x + 1):
		for z in range(chunk_min.y, chunk_max.y + 1):
			var raw = _read_json("%s/chunks/%d_%d.json" % [dir, c, z])
			if raw == null:
				continue
			if not raw is Dictionary:
				_fail("chunk %d_%d: expected an object" % [c, z])
				continue
			_check_chunk(Vector2i(c, z), raw)
			_chunk_raw[Vector2i(c, z)] = raw
	var sp = meta.get("spawn_points", [])
	if not sp is Array or sp.is_empty():
		_fail("map.json needs at least one spawn point")
	else:
		for p in sp:
			spawn_points.append(Vector3(float(p[0]), 0.0, float(p[1])))
	data_hash = _hash_ctx.finish().hex_encode()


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
	for room in t["rooms"]:
		var r: Array = room["rect"]
		if int(r[0]) < 0 or int(r[1]) < 0 or int(r[0]) + int(r[2]) > w or int(r[1]) + int(r[3]) > d:
			_fail("template %s: a room sticks out of the building" % id)
	for ct in t.get("containers", []):
		var p: Array = ct["pos"]
		if float(p[0]) < 0.0 or float(p[1]) < 0.0 or float(p[0]) > w or float(p[1]) > d:
			_fail("template %s: container '%s' is outside the building" % [id, ct.get("kind", "?")])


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
