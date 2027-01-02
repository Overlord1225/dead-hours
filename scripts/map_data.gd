extends RefCounted
## A fixed map loaded from `maps/<name>/`: map.json, chunks/<x>_<z>.json (or regions/<rx>_<rz>.json) and templates
## in buildings.json.
## Pure data, no nodes. Same files give the same world on every peer; `data_hash` proves it.
##
## map.json:    {name, format, chunk_min: [x, z], chunk_max: [x, z] (inclusive), spawn_points: [[x, z], ...]}
##   optional rev: int (0); a note of how often the map was rebuilt. Saves load on any revision: ids come from map
##   positions and settle.gd moves what no longer fits (after 1.0 follow the rules in save_system.gd: never move,
##   rescale or shrink a map, keep unchanged things at their exact x/z, patch region files instead of rebuilding)
##   optional places: [{name, x, z}] villages and districts named on the big map, the most important first
##   optional crates: [{x, z, items: [[item id, count]]}] filled storage crates that stand there in a new world
##   optional zones: [{id, rects: [[x, z, w, d]] world meters, density: zombies per chunk, day: x1.0, night: x1.0}]
##   (zones must not overlap; zombies spawn only inside a zone)
##   optional high_value: [{id, rect: [x, z, w, d], indoor: zombies waiting in each building,
##   zombies: the fewest the zombie cap allows near it,
##   things: [{k, x, z, d}]}] dangerous blocks with better loot (tools/high_value.py writes them, high_value.gd draws)
##   optional large: [{template, x, z}] buildings that may cross chunk borders. plan() cuts each into per-chunk
##   pieces; ids come from the list index, so they do not depend on the cut. Only where each stands is kept in
##   memory; the building is made again from its template each time a plan needs it.
## buildings.json: {template_id: {kind, size: [w, d], door_x, partition: {x, gap_z} or null,
##                  rooms: [{rect: [x, z, w, d], type}], containers: [{pos: [x, z], kind, table}], tags: [String] (optional)}}
##                  optional walls: [[x0, z0, x1, z1]] interior wall lines (axis-aligned, integers; doorways are left as gaps between segments).
##                  Everything is relative to the building origin (its min corner). The door is in the +z wall.
##                  door_x -1 means no +z door: doors must then be non-empty, and its first one is the front door.
##                  optional doors: [{side: "n"|"s"|"w"|"e", at}] more entrances; `at` is the middle of the 2 m gap,
##                  in meters from the building's min corner along that wall.
##                  optional floors: [{rooms, walls, containers, room_doors}] storeys 1 and 2 (at most 2), same shapes as
##                  the ground keys; their outer walls are automatic. partition is ground only.
##                  optional stairs: [{at: [x, z], dir: "n"|"s"|"e"|"w", floor: 0|1}] a flight from floor to floor + 1,
##                  3 m across and 5 m along dir (which points uphill), min corner at `at`. A long side lies on an outer
##                  wall or is at least 2 m from it, the two ends are at least 2 m from the outer walls; flights never share cells; every upper floor needs one up to it.
##                  No two parallel walls of a floor (flight, interior, partition or outer) may run 1 m apart, and no
##                  wall may end 1 m short of another wall on its own line: openings are 2 m.
##                  optional room_doors: [{at: [x, z], axis: "h"|"v", swing, hinge}] (ground and each floors entry) a door
##                  in an interior wall: `at` is the middle of a 2 m gap the walls leave; h is a wall along x, v along z.
##                  swing and hinge (optional, "n"|"s"|"w"|"e") are the side the leaf opens to and the end it hangs on.
## chunks/<x>_<z>.json (read lazily, on a worker thread via request_plan): {roads: [[x, z, w, d]], water: [[x, z, w, d]] (not walkable; a bridge is a road across a gap in the water), buildings: [{template, x, z}], trees: [[x, z]],
##                       vehicles: [{x, z, rot, fuel}],
##                       walls: [[x0, z0, x1, z1]] (free standing fences; whole meters, axis-aligned, x0 <= x1 and z0 <= z1,
##                       cut to the chunk by the GEOM.clip_segments rule),
##                       posts: [[x, z]] (optional gate posts, whole meters, in chunk (floor(x / 32), floor(z / 32)); only drawn),
##                       soil: [[x, z, w, d]] (tilled ground, whole meters; only drawn)}  world meters. A missing file is
##                       empty terrain.
##   Mountain maps (Hagdang Ulap) add these chunk keys, all optional, world meters:
##                       paddy: [[x, z, w, d, tone]] whole meters; tone 0 flooded, 1 green rice, 2 ripe, 3 old and dry.
##                         Painted; 0 to 2 are wet paddies (slow to drive, cannot be built on). Never under a building.
##                       trails: [[x, z, w, d]] and tracks: [[x, z, w, d]] whole meters; foot trails (3 m) and jeep
##                         tracks (4 m). Painted; they set the speed of vehicles.
##                       terraces: [[x0, z0, x1, z1]] a piece (at most 8 m) of a low stone wall at any angle, listed in the
##                         chunk of its middle. Walking from (x0, z0) to (x1, z1) on the map (north up) the high ground
##                         is on the left. It blocks people, the dead and vehicles. Leave a 1.5 m gap for steps.
##                       steps: [[x, z, nx, nz]] the middle of such a gap and the unit vector towards the high side;
##                         in the same chunk as the walls beside it. Keeps the gap open for path finding.
##                       contours: [[x0, z0, x1, z1, steep]] shading of a forest slope, high side as for terraces;
##                         steep 1 adds rocks and ferns. Only drawn.
##                       bridges: [{a: [x, z], b: [x, z], w, kind}] kind concrete, steel, hanging or log; a and b are on
##                         land at both ends; listed in the chunk of its middle. The water under it must be left out and
##                         a road, track or trail rect laid over the gap. Drawn; hanging and log get two posts at each
##                         end 1.5 m apart, which stop cars and jeeps.
##                       forest: 0 none, 1 family woodlot, 2 deep pine forest (the floor of the whole chunk).
## map.json may have theme: "mountain" (pine and broadleaf trees, concrete slab roads, no rubbish in the wild).
## Region storage, for big maps: map.json has "region": 16 and, instead of chunks/ and "large", the map has
## regions/<rx>_<rz>.json with rx = floor(cx / 16), rz = floor(cz / 16):
##   {chunks: {"<cx>_<cz>": <chunk dict as above>}, large: [{id, template, x, z}]}
##   A large building is listed in every region that holds a chunk it reaches, with the same `id` (a whole number),
##   which only tells apart the copies of one building that several regions list.
## Read on demand: a region map whose map.json has "hash" reads only map.json and buildings.json at load, and each
##   region file when something in it is first wanted. Its zones are [{id, density, day, night}] (no rects, at most
##   10) and each region file has "zones": 16 strings of 16 characters, row = chunk z, column = chunk x of the region,
##   each a digit (the index into map.json zones) or "." for none. A missing region file is empty land. "hash" is
##   SHA-256 over, for buildings.json then each region file sorted by name, the file name and the file's bytes, and
##   then map.json as written without "hash". It is the data_hash; map_checker.gd checks that it matches.

const CHUNK := 32
const FORMAT := 1
const ITEM_DB := preload("res://scripts/loot_tables.gd")  # loot tables and tags that templates must name
const GEOM := preload("res://scripts/building_geometry.gd")
const DEFAULT_BASE := "res://maps"
const MAX_UPPER := 2  # storeys above the ground floor
const STAIR_SIZE := Vector2i(3, 5)  # across, along
const BRIDGE_KINDS := ["concrete", "steel", "hanging", "log"]
const TERRACE_MAX := 12.0  # meters, the longest piece of terrace wall
const STAIR_MARGIN := 2  # meters from a flight to the outer walls
const REGION := 16  # chunks along each side of a region file
const REGION_CACHE := 32  # parsed region files kept in memory

var map_name := ""
var theme := ""  # map.json "theme"
var rev := 0  # map.json "rev": raised when a map is rebuilt
var chunk_min := Vector2i.ZERO
var chunk_max := Vector2i.ZERO
var crates: Array = []  # {at: Vector2, items: [[id, count]]}
var playground := {}  # map.json "playground": the playtest world (playground.gd), kept free of zombies and debris
var spawn_points: Array[Vector3] = []
var places: Array[Dictionary] = []  # {name, at: Vector2}, the most important first
var fuel: Array[Vector2] = []  # map.json "fuel": where the fuel stations are, marked on the map
var zones: Array[Dictionary] = []  # {id, rects: Array[Rect2i], density, day, night}
var templates := {}  # id -> Dictionary
var high_value: Array = []  # map.json "high_value", each with "area": Rect2
var data_hash := ""
var errors: Array[String] = []

var _dir := ""
var _chunk_paths := {}  # Vector2i -> file that holds the data of a chunk (parsed lazily): its own, or a region's
var _by_region := false
var _lazy := false  # region files are read on demand: _chunk_paths, _large and _large_index stay empty
var _regions := {}  # region file path -> its content (see _read_region), the least recently used first
var _zone_index := {}  # Vector2i -> the zones with a rect in that chunk; read-only after loading
var _large: Array[Vector4i] = []  # (index in _large_templates, x, z, id number) per valid "large" entry; read-only
var _large_templates: Array[String] = []  # every template id, for large entries; read-only after loading
var _large_index := {}  # Vector2i -> indices into _large of what reaches that chunk; read-only after loading
var _plans := {}  # Vector2i -> plan, filled by plan() or by a worker thread
var _pending := {}  # Vector2i -> true while a worker thread builds that plan
var _mutex := Mutex.new()  # guards _plans, _pending, _regions and errors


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


## Chunks that have something in them: a data file, or a part of a large building. Reads every region of a map that
## is read on demand, so it is for tools and tests.
func data_chunks() -> Array:
	var out: Array = []
	var reached := {}  # chunks with a part of a large building
	if _lazy:
		for r in _region_list():
			var region := _region(r)
			for key in region["chunks"]:
				out.append(_chunk_key(key))
			reached.merge(region["index"])
	else:
		out = _chunk_paths.keys()
		reached = _large_index
	var have := {}
	for c in out:
		have[c] = true
	for c in reached:
		if not have.has(c):
			out.append(c)
	return out


## Every large building whole, not cut into chunk pieces. Like data_chunks, reads every region.
func large_buildings() -> Array:
	if not _lazy:
		return _large.map(func(e): return _make_large(e))
	var listed := {}  # large id -> its entry, as first listed
	var out: Array = []
	for r in _region_list():
		for e in _region(r)["large"]:
			if not listed.has(e.w):
				listed[e.w] = e
				out.append(_make_large(e))
			elif listed[e.w] != e:
				_fail("region %d_%d: large %d differs from its entry in another region" % [r.x, r.y, e.w])
	return out


## A large building whole, from its entry in _large.
func _make_large(e: Vector4i) -> Dictionary:
	var b := _make_building(templates[_large_templates[e.x]], e.y, e.z, "b_%d_%d" % [e.y, e.z], "d_%d_%d" % [e.y, e.z])
	b["large"] = true
	return b


## Plan for one chunk, ready for the chunk builder:
## {cell, roads: [Rect2i], water: [Rect2i], trees: [Vector2], containers: [{id, pos: Vector2, kind, table, tags, floor}],
##  vehicles: [{id, pos: Vector3, rot, fuel}], walls: [[Vector2i, Vector2i]], posts: [Vector2i], soil: [Rect2i],
##  buildings: [{id, door_id, rect: Rect2i, full: Rect2i, kind, door_x,
##               doors: [{id, pos: Vector2i, side}] (the door_x one first),
##               partition: {x, gap_z} or {}, walls: [[Vector2i, Vector2i]], rooms: [{rect, type}],
##               storeys, stairs: [{rect: Rect2i, dir, floor}], upper: [{floor, rooms, segments}],
##               room_doors: [{id, pos: Vector2i, axis, floor}]}]}
## walls includes the ground walls of the flights. An upper floor's segments are all its walls (outer, interior
## and flights). doors holds the outer doors only.
## A piece of a large building also has large: true and segments (this chunk's share of the walls); its rect and
## rooms are clipped to the chunk and doors holds only those in it. full is the whole building (== rect if ordinary).
## Its upper floors are clipped the same way, room_doors holds those in the chunk, and stairs every flight (whole)
## that touches it.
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


## {roads, soil, water, trails, tracks: [Rect2i], paddy: [[Rect2i, tone]], forest: int} of a chunk without building its plan: the ground of a chunk is painted with its
## neighbours' edges.
func ground_rects(c: Vector2i) -> Dictionary:
	_mutex.lock()
	var cached: Variant = _plans.get(c)
	_mutex.unlock()
	if cached != null:
		return cached
	var out := {"roads": [], "soil": [], "water": [], "trails": [], "tracks": [], "paddy": [], "forest": 0}
	if in_bounds(c):
		var raw := _read_chunk(c)
		for key in ["roads", "soil", "water", "trails", "tracks"]:
			for r in _list(raw.get(key, [])):
				if _is_numbers(r, 4):
					out[key].append(Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3])))
		_add_mountain(out, raw)
	return out


static func _add_mountain(out: Dictionary, raw: Dictionary) -> void:
	for r in _list(raw.get("paddy", [])):
		if _is_numbers(r, 5):
			out["paddy"].append([Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3])), clampi(int(r[4]), 0, 3)])
	if _is_number(raw.get("forest", 0)):
		out["forest"] = clampi(int(raw.get("forest", 0)), 0, 2)


## The ground cells that the terrace walls block, without those at the steps.
static func terrace_cells(terraces: Array, steps: Array) -> Array:
	var cells := {}
	for t in terraces:
		var a: Vector2 = t[0]
		var b: Vector2 = t[1]
		var n := maxi(1, ceili(a.distance_to(b) / 0.2))
		for i in n + 1:
			cells[Vector2i(a.lerp(b, float(i) / n).floor())] = true
	for s in steps:
		for off: float in [-0.8, 0.0, 0.8]:
			cells.erase(Vector2i((s[0] + s[1] * off).floor()))
	return cells.keys()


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
	var out := {"cell": c, "roads": [], "water": [], "trees": [], "containers": [], "vehicles": [], "buildings": [],
		"walls": [], "posts": [], "soil": [], "trails": [], "tracks": [], "paddy": [], "terraces": [], "steps": [],
		"contours": [], "contours_near": [], "bridges": [], "forest": 0, "theme": theme,
		"clean": not playground.is_empty()}
	var raw: Dictionary = _read_chunk(c)
	for r in raw.get("roads", []):
		out["roads"].append(Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3])))
	for r in raw.get("water", []):
		out["water"].append(Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3])))
	for w in _list(raw.get("walls", [])):
		if _is_chunk_wall(w, c):  # else reported by _check_chunk
			out["walls"].append([Vector2i(int(w[0]), int(w[1])), Vector2i(int(w[2]), int(w[3]))])
	for post in _list(raw.get("posts", [])):
		if _is_chunk_post(post, c):  # else reported by _check_chunk
			out["posts"].append(Vector2i(int(post[0]), int(post[1])))
	for s in _list(raw.get("soil", [])):
		if _is_soil(s):
			out["soil"].append(Rect2i(int(s[0]), int(s[1]), int(s[2]), int(s[3])))
	for t in raw.get("trees", []):
		out["trees"].append(Vector2(float(t[0]), float(t[1])))
	for key in ["trails", "tracks"]:
		for r in _list(raw.get(key, [])):
			if _is_numbers(r, 4):
				out[key].append(Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3])))
	_add_mountain(out, raw)
	for t in _list(raw.get("terraces", [])):
		if _is_terrace(t, c):  # else reported by _check_chunk
			out["terraces"].append([Vector2(t[0], t[1]), Vector2(t[2], t[3])])
	for st in _list(raw.get("steps", [])):
		if _is_numbers(st, 4):
			out["steps"].append([Vector2(st[0], st[1]), Vector2(st[2], st[3]).normalized()])
	for t in _list(raw.get("contours", [])):
		if _is_numbers(t, 5):
			out["contours"].append([Vector2(t[0], t[1]), Vector2(t[2], t[3]), int(t[4])])
	if not out["contours"].is_empty():  # the lines go on into the chunks round this one: only their ends matter
		for x in [-1, 0, 1]:
			for z in [-1, 0, 1]:
				if x == 0 and z == 0:
					continue
				var next: Variant = _raw_chunk(c + Vector2i(x, z))
				if next is Dictionary:
					for t in _list(next.get("contours", [])):
						if _is_numbers(t, 5):
							out["contours_near"].append([Vector2(t[0], t[1]), Vector2(t[2], t[3])])
	for br in _list(raw.get("bridges", [])):
		if _is_bridge(br, c):
			out["bridges"].append({"a": Vector2(br["a"][0], br["a"][1]), "b": Vector2(br["b"][0], br["b"][1]),
				"w": float(br["w"]), "kind": str(br["kind"])})
	for b in raw.get("buildings", []):
		if not templates.has(b.get("template", "")):
			continue  # reported by _check_chunk
		var tpl: Dictionary = templates[b["template"]]
		var ox := int(b["x"])
		var oz := int(b["z"])
		out["buildings"].append(_make_building(tpl, ox, oz, "b_%d_%d" % [ox, oz], "d_%d_%d" % [ox, oz]))
		out["containers"].append_array(_make_containers(tpl, ox, oz))
	for v in raw.get("vehicles", []):
		var entry := {
			"id": "v_%d_%d" % [roundi(float(v["x"]) * 10.0), roundi(float(v["z"]) * 10.0)],
			"pos": Vector3(float(v["x"]), 0.0, float(v["z"])),
			"rot": float(v.get("rot", 0.0)), "fuel": float(v.get("fuel", 15.0)), "type": str(v.get("type", "sedan"))}
		if v.has("hp"):
			entry["hp"] = float(v["hp"])
		if v.has("locked"):
			entry["locked"] = bool(v["locked"])  # the author decides; without it a seeded share needs a key
		out["vehicles"].append(entry)
	var entries: Array = _large
	var index: Dictionary = _large_index
	if _lazy:
		var region := _region(_region_of(c))
		entries = region["large"]
		index = region["index"]
	for i in index.get(c, []):
		_add_piece(out, entries[i], c)
	_add_tent_things(out, c)
	_mark_high_value(out)
	return out


## In each tent of a high-value zone: a cot to sleep on and a medicine cabinet. Along x (d 0) or z (d 1), as the
## tent lies (high_value.gd).
func _add_tent_things(out: Dictionary, c: Vector2i) -> void:
	for zone in high_value:
		for thing in zone.get("things", []):
			if str(thing["k"]) != "tent":
				continue
			var turned := int(thing["d"]) == 1
			var at := Vector2(float(thing["x"]), float(thing["z"]))
			# [along, across, kind, loot table, the side its back is turned to]
			for one in [[-0.6, -0.95, "bed", "", ""], [-1.15, 1.05, "cabinet", "pharmacy", "e" if turned else "s"]]:
				var pos := at + (Vector2(one[1], one[0]) if turned else Vector2(one[0], one[1]))
				if chunk_of(Vector3(pos.x, 0.0, pos.y)) != c:
					continue
				out["containers"].append({"id": container_id(pos, 0), "pos": pos, "kind": one[2], "table": one[3],
					"tags": ["medical"], "turn": int(turned), "back": "", "face": one[4], "rug": 0, "slide": 0.0,
					"floor": 0, "camp": true})


## Marks the buildings of a high-value zone, and gives what can be searched there its better loot.
func _mark_high_value(out: Dictionary) -> void:
	for zone in high_value:
		var area: Rect2 = zone["area"]
		for b in out["buildings"]:
			if area.has_point(Rect2(b["full"]).get_center()):
				b["high_value"] = true
				b["indoor"] = int(zone["indoor"])
		for ct in out["containers"]:
			if area.has_point(ct["pos"]):
				ct["tags"] = ct["tags"] + ["high_value"]  # a copy: the list is the template's


## A whole building from a template, at (ox, oz).
func _make_building(tpl: Dictionary, ox: int, oz: int, id: String, door_id: String) -> Dictionary:
	var size: Array = tpl["size"]
	var part := {}
	if _is_partition(tpl.get("partition")):  # else none, or reported by _check_template
		part = {"x": ox + int(tpl["partition"]["x"]), "gap_z": oz + int(tpl["partition"]["gap_z"])}
	var rooms: Array = []
	for room in _list(tpl["rooms"]):
		if not _is_room(room):
			continue  # reported by _check_rooms
		var rr: Array = room["rect"]
		rooms.append({"rect": Rect2i(ox + int(rr[0]), oz + int(rr[1]), int(rr[2]), int(rr[3])), "type": room["type"]})
	var walls: Array = []
	for w in _list(tpl.get("walls", [])):
		if not _is_numbers(w, 4):
			continue  # reported by _check_walls
		walls.append([Vector2i(ox + int(w[0]), oz + int(w[1])), Vector2i(ox + int(w[2]), oz + int(w[3]))])
	var rect := Rect2i(ox, oz, int(size[0]), int(size[1]))
	var floors := _floors_of(tpl)
	var upper: Array = []
	for f in range(1, floors.size() + 1):
		upper.append(_make_floor(floors[f - 1], rect, f))
	var stairs: Array = []
	var flights := {}  # floor -> the walls of the flights on it
	for st in _list(tpl.get("stairs", [])):
		if not _is_stair(st) or int(st["floor"]) >= upper.size():
			continue  # reported by _check_stairs
		var flight := {"rect": _stair_rect(st, ox, oz), "dir": st["dir"], "floor": int(st["floor"])}
		stairs.append(flight)
		var around: Dictionary = GEOM.stair_walls(flight)
		for f in around:
			if not flights.has(f):
				flights[f] = []
			flights[f].append_array(around[f])
	var room_doors: Array = []
	for f in upper.size() + 1:
		var source: Dictionary = tpl if f == 0 else floors[f - 1]
		for door in _list(source.get("room_doors", [])):
			if _is_room_door(door):
				room_doors.append({"id": "%s_r%d_%d_%d" % [door_id, f, ox + int(door["at"][0]), oz + int(door["at"][1])],
					"pos": Vector2i(ox + int(door["at"][0]), oz + int(door["at"][1])), "axis": door["axis"], "floor": f,
					"swing": str(door.get("swing", "")), "hinge": str(door.get("hinge", ""))})
	var doors: Array = []  # the front door first: it takes the door_id
	if int(tpl["door_x"]) >= 0:
		doors.append({"id": door_id, "pos": Vector2i(ox + int(tpl["door_x"]), oz + int(size[1])), "side": "s"})
	var extras: Variant = tpl.get("doors", [])
	for extra in (extras if extras is Array else []):
		if not _is_door(extra):
			continue  # reported by _check_template
		var side := str(extra["side"])
		var at := int(extra["at"])
		var pos := Vector2i(ox + at, oz if side == "n" else oz + int(size[1]))
		if side == "w" or side == "e":
			pos = Vector2i(ox if side == "w" else ox + int(size[0]), oz + at)
		doors.append({"id": "%s_%s%d" % [door_id, side, at], "pos": pos, "side": side})
	var front := "" if doors.is_empty() else str(doors[0]["side"])
	if str(tpl.get("look", "")) in GEOM.OPEN_GROUND:
		doors = []  # door_x only tells which way the building faces
	# A flight beside an outer wall needs no second wall there: two in one place flicker, windows and boards too.
	for f in flights:
		var outer: Array = GEOM.outer_segments(rect, doors) if f == 0 else upper[f - 1]["segments"].slice(0, 4)
		if f == 0 and str(tpl.get("look", "")) in GEOM.OPEN_GROUND:
			outer = []
		(walls if f == 0 else upper[f - 1]["segments"]).append_array(GEOM.trim_segments(flights[f], outer))
	return {"id": id, "door_id": door_id, "rect": rect, "full": rect, "kind": tpl["kind"], "look": str(tpl.get("look", "")),
		"door_x": ox + int(tpl["door_x"]) if int(tpl["door_x"]) >= 0 else -1, "doors": doors, "front": front, "partition": part, "walls": walls, "rooms": rooms,
		"storeys": upper.size() + 1, "stairs": stairs, "upper": upper, "room_doors": room_doors}


## One upper floor of the building on `rect`: its rooms, and its outer and interior walls.
func _make_floor(entry: Dictionary, rect: Rect2i, f: int) -> Dictionary:
	var o := rect.position
	var rooms: Array = []
	for room in _list(entry.get("rooms", [])):
		if _is_room(room):
			var rr: Array = room["rect"]
			rooms.append({"rect": Rect2i(o.x + int(rr[0]), o.y + int(rr[1]), int(rr[2]), int(rr[3])), "type": room["type"]})
	var ne := Vector2i(rect.end.x, o.y)
	var sw := Vector2i(o.x, rect.end.y)
	var segments: Array = [[o, ne], [o, sw], [ne, rect.end], [sw, rect.end]]
	for w in _list(entry.get("walls", [])):
		if _is_numbers(w, 4):
			segments.append([o + Vector2i(int(w[0]), int(w[1])), o + Vector2i(int(w[2]), int(w[3]))])
	return {"floor": f, "rooms": rooms, "segments": segments}


static func _list(value: Variant) -> Array:
	return value if value is Array else []


## The upper floors of a template that a building can be made with.
static func _floors_of(tpl: Dictionary) -> Array:
	return _list(tpl.get("floors", [])).filter(func(f): return f is Dictionary).slice(0, MAX_UPPER)


static func _is_number(value: Variant) -> bool:
	return value is float or value is int  # JSON numbers are floats; tests build templates with ints


static func _is_numbers(value: Variant, count: int) -> bool:
	return value is Array and value.size() == count and value.all(_is_number)


static func _is_whole(value: Variant, count: int) -> bool:
	return _is_numbers(value, count) and value.all(func(v): return v == floorf(v))


## True if a chunk's "walls" entry is what GEOM.clip_segments leaves of it in chunk `c`: straight, min end first, on
## a line of this chunk and inside it.
static func _is_chunk_wall(w: Variant, c: Vector2i) -> bool:
	if not _is_whole(w, 4):
		return false
	var seg := [Vector2i(int(w[0]), int(w[1])), Vector2i(int(w[2]), int(w[3]))]
	return GEOM.clip_segments([seg], c, CHUNK) == [seg]


static func _is_chunk_post(p: Variant, c: Vector2i) -> bool:
	return _is_whole(p, 2) and Vector2i(floori(float(p[0]) / CHUNK), floori(float(p[1]) / CHUNK)) == c


static func _is_terrace(t: Variant, c: Vector2i) -> bool:
	if not _is_numbers(t, 4):
		return false
	var a := Vector2(t[0], t[1])
	var b := Vector2(t[2], t[3])
	var length := a.distance_to(b)
	return length > 0.0 and length <= TERRACE_MAX and Vector2i(((a + b) * 0.5 / CHUNK).floor()) == c


static func _is_bridge(br: Variant, c: Vector2i) -> bool:
	if not (br is Dictionary and _is_numbers(br.get("a"), 2) and _is_numbers(br.get("b"), 2) and _is_number(br.get("w"))
			and br.get("kind") in BRIDGE_KINDS):
		return false
	var a := Vector2(br["a"][0], br["a"][1])
	var b := Vector2(br["b"][0], br["b"][1])
	return br["w"] > 0 and a != b and Vector2i(((a + b) * 0.5 / CHUNK).floor()) == c


static func _is_soil(s: Variant) -> bool:
	return _is_whole(s, 4) and s[2] > 0 and s[3] > 0


static func _is_room(room: Variant) -> bool:
	return room is Dictionary and _is_numbers(room.get("rect"), 4) and room.get("type") is String


static func _is_stair(st: Variant) -> bool:
	return st is Dictionary and _is_whole(st.get("at"), 2) and st.get("dir") is String and st["dir"] in ["n", "s", "w", "e"] \
		and _is_number(st.get("floor")) and (st["floor"] == 0 or st["floor"] == 1)


static func _stair_rect(st: Dictionary, ox: int, oz: int) -> Rect2i:
	var size := STAIR_SIZE if st["dir"] in ["n", "s"] else Vector2i(STAIR_SIZE.y, STAIR_SIZE.x)
	return Rect2i(Vector2i(ox + int(st["at"][0]), oz + int(st["at"][1])), size)


static func _is_room_door(door: Variant) -> bool:
	return door is Dictionary and _is_whole(door.get("at"), 2) and door.get("axis") is String and door["axis"] in ["h", "v"]


static func _is_partition(part: Variant) -> bool:
	return part is Dictionary and _is_number(part.get("x")) and _is_number(part.get("gap_z"))


## True if a template door has a side and a number for `at`, so a building can be made with it.
static func _is_door(door: Variant) -> bool:
	return door is Dictionary and str(door.get("side", "")) in ["n", "s", "w", "e"] and door.get("at", 0) is float


## The id of a container or pump: where its template puts it (not how it is drawn), and its floor.
static func container_id(at: Vector2, floor_: int) -> String:
	return "c_%d_%d_%d" % [roundi(at.x * 10.0), roundi(at.y * 10.0), floor_]


## The containers and pumps of a building at (ox, oz): the ground containers, the pumps, then the containers of each
## upper floor.
func _make_containers(tpl: Dictionary, ox: int, oz: int) -> Array:
	var out: Array = []
	for ct in _list(tpl.get("containers", [])):
		if not _is_container(ct):
			continue  # reported by _check_containers
		var cp: Array = ct["pos"]
		out.append({
			"id": container_id(Vector2(ox + float(cp[0]), oz + float(cp[1])), 0),
			"pos": Vector2(ox + float(cp[0]), oz + float(cp[1])),
			"kind": ct["kind"], "table": ct.get("table", ""), "tags": tpl.get("tags", []), "turn": int(ct.get("turn", 0)), "back": str(ct.get("back", "")), "face": str(ct.get("face", "")), "rug": int(ct.get("rug", 0)), "slide": float(ct.get("slide", 0.0)), "floor": 0})
	for pp in _list(tpl.get("pumps", [])):
		if not _is_numbers(pp, 2):
			continue  # reported by _check_template
		out.append({
			"id": container_id(Vector2(ox + float(pp[0]), oz + float(pp[1])), 0),
			"pos": Vector2(ox + float(pp[0]), oz + float(pp[1])),
			"kind": "pump", "table": "", "tags": [], "floor": 0})
	var floors := _floors_of(tpl)
	for f in floors.size():
		for ct in _list(floors[f].get("containers", [])):
			if not _is_container(ct):
				continue  # reported by _check_containers
			out.append({
				"id": container_id(Vector2(ox + float(ct["pos"][0]), oz + float(ct["pos"][1])), f + 1),
				"pos": Vector2(ox + float(ct["pos"][0]), oz + float(ct["pos"][1])),
				"kind": ct["kind"], "table": ct.get("table", ""), "tags": tpl.get("tags", []), "turn": int(ct.get("turn", 0)), "back": str(ct.get("back", "")), "face": str(ct.get("face", "")), "rug": int(ct.get("rug", 0)), "slide": float(ct.get("slide", 0.0)), "floor": f + 1})
	_give_identity(tpl, out)
	return out


## A pharmacy, a hardware store and a school hold their own loot in every room, and a house is never without the
## basics (ITEM_DB.HOUSE_STOCK).
static func _give_identity(tpl: Dictionary, containers: Array) -> void:
	var kind := str(tpl.get("kind", ""))
	var tags: Array = tpl.get("tags", [])
	var swap := {}  # table in the template -> table this building uses instead
	if kind == "school":
		swap = {"office": "classroom"}
	elif "hardware" in tags:
		swap = {"warehouse": "hardware", "garage": "hardware", "office": "hardware"}
	elif kind == "store" and "medical" in tags:
		swap = {"warehouse": "pharmacy"}
	var searched: Array = []
	for ct in containers:
		ct["table"] = swap.get(ct["table"], ct["table"])
		if str(ct["table"]) != "" and str(ct["table"]) != "bed":
			searched.append(ct)
	if kind not in ["house", "rowhouse", "apartment", "shack"] or searched.is_empty():
		return
	var i := 0
	for want in ITEM_DB.HOUSE_STOCK:
		for n in int(want[1]):
			var ct: Dictionary = searched[i % searched.size()]
			ct["stock"] = ct.get("stock", []) + [[want[0], 1]]
			i += 1


static func _is_container(ct: Variant) -> bool:
	return ct is Dictionary and _is_numbers(ct.get("pos"), 2) and ct.get("kind") is String and ct.get("table", "") is String and _is_number(ct.get("slide", 0))


## Adds to plan `out` what chunk `c` holds of a large building: its share of the walls, floor, doors and containers.
func _add_piece(out: Dictionary, e: Vector4i, c: Vector2i) -> void:
	for ct in _make_containers(templates[_large_templates[e.x]], e.y, e.z):
		if chunk_of(Vector3(ct["pos"].x, 0, ct["pos"].y)) == c:
			out["containers"].append(ct)
	var b := _make_large(e)
	var area := Rect2i(c * CHUNK, Vector2i(CHUNK, CHUNK))
	var rect: Rect2i = b["rect"].intersection(area)
	var segments: Array = GEOM.clip_segments(GEOM.wall_segments(b), c, CHUNK)
	var doors: Array = b["doors"].filter(func(d): return chunk_of(Vector3(d["pos"].x, 0, d["pos"].y)) == c)
	var upper: Array = b["upper"].map(func(u): return {"floor": u["floor"], "rooms": _clip_rooms(u["rooms"], area),
		"segments": GEOM.clip_segments(u["segments"], c, CHUNK)})
	var room_doors: Array = b["room_doors"].filter(func(d): return chunk_of(Vector3(d["pos"].x, 0, d["pos"].y)) == c)
	if not rect.has_area() and segments.is_empty() and doors.is_empty() and room_doors.is_empty() \
			and upper.all(func(u): return u["segments"].is_empty()):
		return  # only a container or pump of this building is here
	var stairs: Array = b["stairs"].filter(func(s): return s["rect"].intersects(area))
	var piece := b.duplicate()
	piece.merge({"rect": rect, "segments": segments, "doors": doors, "rooms": _clip_rooms(b["rooms"], area),
		"upper": upper, "stairs": stairs, "room_doors": room_doors, "whole": b}, true)
	out["buildings"].append(piece)


static func _clip_rooms(rooms: Array, area: Rect2i) -> Array:
	var out: Array = []
	for room in rooms:
		var part: Rect2i = room["rect"].intersection(area)
		if part.has_area():
			out.append({"rect": part, "type": room["type"]})
	return out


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
	var key := "%d_%d" % [c.x, c.y]
	var parsed: Variant = _raw_chunk(c)
	if not parsed is Dictionary:
		_fail("chunk %s: not a valid JSON object" % key)
		return {}
	_check_chunk(c, parsed)
	return parsed


## The data of chunk `c` as it is in its file, unchecked; {} where there is none.
func _raw_chunk(c: Vector2i) -> Variant:
	var key := "%d_%d" % [c.x, c.y]
	if _lazy:
		return _region(_region_of(c))["chunks"].get(key, {})
	if not _chunk_paths.has(c):
		return {}
	if _by_region:
		return _region(_region_of(c))["chunks"].get(key)
	return JSON.parse_string(FileAccess.get_file_as_string(_chunk_paths[c]))


static func _region_of(c: Vector2i) -> Vector2i:
	return Vector2i((Vector2(c) / REGION).floor())


static func _chunk_key(key: Variant) -> Vector2i:
	var parts: PackedStringArray = str(key).split("_")
	return Vector2i(int(parts[0]), int(parts[parts.size() - 1]))


## Every region the map covers, in x then z order.
func _region_list() -> Array[Vector2i]:
	var lo := _region_of(chunk_min)
	var hi := _region_of(chunk_max)
	var out: Array[Vector2i] = []
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			out.append(Vector2i(x, z))
	return out


## The content of one region file, from the cache or read now. Threads share the cache; what it holds is only read.
## The mutex is not held while reading, so two threads may read the same file at once, which does no harm.
func _region(r: Vector2i) -> Dictionary:
	var path := "%s/regions/%d_%d.json" % [_dir, r.x, r.y]
	_mutex.lock()
	var cached: Variant = _regions.get(path)
	if cached != null:
		_regions.erase(path)  # back in as the newest
		_regions[path] = cached
	_mutex.unlock()
	if cached != null:
		return cached
	var out := _read_region(r, path)
	_mutex.lock()
	_regions[path] = out
	while _regions.size() > REGION_CACHE:
		_regions.erase(_regions.keys()[0])
	_mutex.unlock()
	return out


## {chunks: {"cx_cz": data}} and, for a map read on demand, also {large: [entry as in _large], index: {chunk ->
## indices into large}, zones: the rows of the zone grid, or none}. A broken file is reported and counts as empty.
func _read_region(r: Vector2i, path: String) -> Dictionary:
	var out := {"chunks": {}, "large": [], "index": {}, "zones": PackedStringArray()}
	if _lazy and not FileAccess.file_exists(path):
		return out  # empty land
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not _lazy:  # checked at load
		if not (parsed is Dictionary and parsed.get("chunks", {}) is Dictionary):
			_fail("%s: region file changed and can no longer be read" % path)
			return out
		out["chunks"] = parsed.get("chunks", {})
		return out
	var region := _checked_region(parsed, r)
	if region.is_empty():
		return out
	out["chunks"] = region["chunks"]
	var reach := {}
	for e in region["large"]:
		var made := _large_entry(e, "region %d_%d: large %d" % [r.x, r.y, int(e["id"])], int(e["id"]), reach)
		if not made.is_empty():
			_index_large(out["index"], made["chunks"], out["large"].size())
			out["large"].append(made["entry"])
	out["zones"] = _zone_grid(parsed.get("zones"), "region %d_%d" % [r.x, r.y])
	return out


## Checks the frame of a parsed region file and leaves out what does not belong in it. Returns {chunks: {"cx_cz":
## data}, large: [entries with a whole number id]}, or {} if it is not a region file at all.
func _checked_region(data: Variant, r: Vector2i) -> Dictionary:
	var name := "region %d_%d" % [r.x, r.y]
	if not (data is Dictionary and data.get("chunks", {}) is Dictionary and data.get("large", []) is Array):
		_fail("%s: needs an object of chunks and a list of large" % name)
		return {}
	var chunks := {}
	for key in data.get("chunks", {}):
		var c := _chunk_key(key)
		if str(key) != "%d_%d" % [c.x, c.y] or _region_of(c) != r:
			_fail("%s: chunk '%s' does not belong in this file" % [name, key])
		elif not in_bounds(c):
			_fail("%s: chunk '%s' is outside the map" % [name, key])
		else:
			chunks[key] = data["chunks"][key]
	var large: Array = []
	for e in data.get("large", []):
		var id: Variant = e.get("id") if e is Dictionary else null
		if _is_number(id) and id >= 0 and id == floorf(id):
			large.append(e)
		else:
			_fail("%s: a large entry needs a whole number id" % name)
	return {"chunks": chunks, "large": large}


## The rows of a region file's zone grid, or none if it is not sound.
func _zone_grid(raw: Variant, where: String) -> PackedStringArray:
	var out := PackedStringArray()
	if raw is Array and raw.size() == REGION:
		for row in raw:
			if not (row is String and row.length() == REGION):
				break
			var known := true
			for mark in row:
				known = known and (mark == "." or (mark >= "0" and mark <= "9" and int(mark) < zones.size()))
			if not known:
				break
			out.append(row)
	if out.size() == REGION:
		return out
	_fail("%s: zones must be %d rows of %d zone numbers or dots" % [where, REGION, REGION])
	return PackedStringArray()


## The zone containing a world position, or {} (no zone, so no spawns there). On a map read on demand it may read
## a region file.
func zone_at(x: float, z: float) -> Dictionary:
	var c := chunk_of(Vector3(x, 0, z))
	if _lazy:
		if not in_bounds(c):
			return {}
		var r := _region_of(c)
		var rows: PackedStringArray = _region(r)["zones"]
		if rows.is_empty():
			return {}
		var i := rows[c.y - r.y * REGION].unicode_at(c.x - r.x * REGION) - 48  # "0"; a dot is below it
		return zones[i] if i >= 0 and i < zones.size() else {}
	var cell := Vector2i(floori(x), floori(z))
	for zn in _zone_index.get(c, []):
		for r in zn["rects"]:
			if r.has_point(cell):
				return zn
	return {}


func random_spawn() -> Vector3:
	if spawn_points.is_empty():
		return Vector3.ZERO
	return spawn_points[randi() % spawn_points.size()]


# ---------------------------------------------------------------- loading

## Notes a problem once: a region read again must not list it twice.
func _fail(msg: String) -> void:
	_mutex.lock()
	if not errors.has(msg):
		errors.append(msg)
		if _lazy:
			push_error(msg)  # found during play, when nothing else looks at errors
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


## True for a map whose region files are read on demand.
func is_lazy() -> bool:
	return _lazy


## The hash that map.json of a map read on demand should carry, from the files as they are now.
func files_hash() -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	var names: Array = Array(DirAccess.get_files_at(_dir + "/regions")).filter(func(f): return f.ends_with(".json"))
	names.sort()
	for file in ["buildings.json"] + names:
		var path: String = _dir + ("/" if file == "buildings.json" else "/regions/") + file
		ctx.update(file.to_utf8_buffer())
		ctx.update(FileAccess.get_file_as_bytes(path))
	# Not parsed and written again: the Python writer and this one would not give the same bytes.
	var meta := FileAccess.get_file_as_string(_dir + "/map.json")
	ctx.update(meta.replace('"hash":"%s",' % data_hash, "").to_utf8_buffer())
	return ctx.finish().hex_encode()


func _load(name: String, base: String) -> void:
	map_name = name
	var dir := "%s/%s" % [base, name]
	_dir = dir
	_hash_ctx.start(HashingContext.HASH_SHA256)
	var meta = _read_json(dir + "/map.json")
	if not meta is Dictionary:
		if errors.is_empty():
			_fail("map '%s' not found (no %s/map.json)" % [name, dir])
		return
	if int(meta.get("format", 0)) != FORMAT:
		_fail("map format %s is not supported (need %d)" % [str(meta.get("format")), FORMAT])
		return
	rev = int(meta.get("rev", 0))
	theme = str(meta.get("theme", ""))
	if meta.get("playground") is Dictionary:
		playground = meta["playground"]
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
	var lazy: bool = meta.has("region") and meta.has("hash")
	_load_zones(meta.get("zones", []), lazy)
	var tpls = _read_json(dir + "/buildings.json")
	if tpls is Dictionary:
		_check_templates(tpls)
		templates = tpls
	elif tpls == null and errors.is_empty():
		templates = {}
	_large_templates.assign(templates.keys())
	if meta.has("region"):
		var size: Variant = meta["region"]
		if not (_is_number(size) and size == REGION):
			_fail("map.json: region must be %d" % REGION)
			return
		if not (meta.get("large", []) is Array and meta.get("large", []).is_empty()):
			_fail("map.json: a region map lists its large buildings in the region files, not in large")
		_by_region = true
		if not lazy:
			_load_regions(dir + "/regions")
	else:
		for c in range(chunk_min.x, chunk_max.x + 1):
			for z in range(chunk_min.y, chunk_max.y + 1):
				var path := "%s/chunks/%d_%d.json" % [dir, c, z]
				if FileAccess.file_exists(path):
					_hash_ctx.update(path.get_file().to_utf8_buffer())
					_hash_ctx.update(FileAccess.get_file_as_bytes(path))
					_chunk_paths[Vector2i(c, z)] = path
		_load_large(meta.get("large", []))
	for zone in _list(meta.get("high_value", [])):
		if zone is Dictionary and _list(zone.get("rect")).size() == 4 and _is_number(zone.get("zombies")):
			var r: Array = zone["rect"]
			zone["area"] = Rect2(r[0], r[1], r[2], r[3])
			high_value.append(zone)
		else:
			_fail("map.json: a high_value zone needs a rect as [x, z, w, d]")
	for p in _list(meta.get("fuel", [])):
		if p is Array and p.size() == 2:
			fuel.append(Vector2(p[0], p[1]))
	for p in _list(meta.get("places", [])):
		if p is Dictionary and p.get("name") is String and _is_number(p.get("x")) and _is_number(p.get("z")):
			places.append({"name": p["name"], "at": Vector2(p["x"], p["z"])})
		else:
			_fail("map.json: place %s needs a name, x and z" % str(p))
	for cr in _list(meta.get("crates", [])):
		if cr is Dictionary and _is_number(cr.get("x")) and _is_number(cr.get("z")) and _list(cr.get("items")).all(
				func(i): return i is Array and i.size() == 2 and i[0] is String and _is_number(i[1])):
			crates.append({"at": Vector2(cr["x"], cr["z"]), "items": _list(cr.get("items"))})
		else:
			_fail("map.json: crate %s needs x, z and items as [id, count]" % str(cr))
	var sp = meta.get("spawn_points", [])
	if not sp is Array or sp.is_empty():
		_fail("map.json needs at least one spawn point")
	else:
		for p in sp:
			spawn_points.append(Vector3(float(p[0]), 0.0, float(p[1])))
	data_hash = _hash_ctx.finish().hex_encode()
	if lazy:
		var stored: Variant = meta["hash"]
		if not (stored is String and stored.length() == 64 and stored.is_valid_hex_number()):
			_fail("map.json: hash must be 64 hex digits")
		data_hash = str(stored)
		_lazy = true  # last: from here on a problem is one found during play


func _load_zones(raw: Variant, lazy: bool = false) -> void:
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
		for r in [] if lazy else z.get("rects", []):
			if not (r is Array and r.size() == 4):
				_fail("zone '%s': a rect must be [x, z, w, d]" % id)
				continue
			var rect := Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3]))
			if rect.size.x <= 0 or rect.size.y <= 0 or not Rect2i(world).encloses(rect):
				_fail("zone '%s': rect %s is empty or outside the map" % [id, str(r)])
				continue
			rects.append(rect)
		if rects.is_empty() and not lazy:
			_fail("zone '%s' has no rects" % id)
			continue
		var zone := {"id": id, "rects": rects, "density": float(z.get("density", 1.0)),
			"day": float(z.get("day", 1.0)), "night": float(z.get("night", 1.0))}
		zones.append(zone)
		_index_zone(zone)
	if lazy and zones.size() > 10:
		_fail("map.json: at most 10 zones, a region marks each chunk with one digit")


## Notes the chunks a zone has a rect in, so zone_at need not look at every zone.
func _index_zone(zone: Dictionary) -> void:
	var done := {}
	for r in zone["rects"]:
		var lo := chunk_of(Vector3(r.position.x, 0, r.position.y))
		var hi := chunk_of(Vector3(r.end.x - 1, 0, r.end.y - 1))
		for x in range(lo.x, hi.x + 1):
			for z in range(lo.y, hi.y + 1):
				var c := Vector2i(x, z)
				if done.has(c):
					continue
				done[c] = true
				if not _zone_index.has(c):
					_zone_index[c] = []
				_zone_index[c].append(zone)


## Reads every region file once, in x then z order: notes which chunks have data and builds the large buildings.
## The parsed data is let go here; _region_chunks reads it again when a chunk is wanted.
func _load_regions(dir: String) -> void:
	var found: Array[Vector2i] = []
	if DirAccess.dir_exists_absolute(dir):
		for file in DirAccess.get_files_at(dir):
			if not file.ends_with(".json"):
				continue
			var parts := file.get_basename().split("_")
			var r := Vector2i(int(parts[0]), int(parts[parts.size() - 1]))
			if file != "%d_%d.json" % [r.x, r.y]:
				_fail("region file %s: the name must be <x>_<z>.json" % file)
				continue
			found.append(r)
	found.sort()  # Vector2i sorts by x, then y
	var reach := {}
	var listed := {}  # large id -> its entry, as first listed
	for r in found:
		var name := "region %d_%d" % [r.x, r.y]
		var path := "%s/%d_%d.json" % [dir, r.x, r.y]
		var data = _read_json(path)
		if data == null:
			continue  # reported by _read_json
		var region := _checked_region(data, r)
		if region.is_empty():
			continue
		for key in region["chunks"]:
			_chunk_paths[_chunk_key(key)] = path
		for e in region["large"]:
			var id := int(e["id"])
			if not listed.has(id):
				listed[id] = e
				_add_large(e, "%s: large %d" % [name, id], id, reach)
			elif listed[id] != e:
				_fail("%s: large %d differs from its entry in another region" % [name, id])


## Builds the large buildings of map.json. A bad entry is reported and skipped; the others keep their index, so
## their ids do not move.
func _load_large(raw: Variant) -> void:
	if not raw is Array:
		_fail("map.json: large must be a list")
		return
	var reach := {}
	for i in raw.size():
		_add_large(raw[i], "map.json: large %d" % i, i, reach)


## Notes one large building (its ids come from `number`) and which chunks it reaches. `where` names the entry
## in problems.
func _add_large(e: Variant, where: String, number: int, reach: Dictionary) -> void:
	var made := _large_entry(e, where, number, reach)
	if not made.is_empty():
		_index_large(_large_index, made["chunks"], _large.size())
		_large.append(made["entry"])


static func _index_large(index: Dictionary, chunks: Array, i: int) -> void:
	for c in chunks:
		if not index.has(c):
			index[c] = PackedInt32Array()
		var list: PackedInt32Array = index[c]
		list.append(i)
		index[c] = list


## {entry: as in _large, chunks: those it reaches} of a large building, or {} if it is bad (then reported). `reach`
## keeps, per template id, where its containers and pumps stand from its origin.
func _large_entry(e: Variant, where: String, number: int, reach: Dictionary) -> Dictionary:
	if not (e is Dictionary and e.get("template") is String and e.get("x") is float and e.get("z") is float):
		_fail("%s needs a template, x and z" % where)
		return {}
	if e["x"] != floorf(e["x"]) or e["z"] != floorf(e["z"]):
		_fail("%s: x and z must be whole numbers" % where)
		return {}
	if not templates.has(e["template"]):
		_fail("%s: unknown template '%s'" % [where, e["template"]])
		return {}
	var id: String = e["template"]
	var tpl = templates[id]
	if not (tpl is Dictionary and tpl.has_all(["kind", "size", "door_x", "rooms"])):
		return {}  # reported by _check_template
	var rot: Variant = e.get("rot", 0.0)  # JSON numbers are floats
	if not (rot is float and rot == 0.0):
		_fail("%s: building rotation is not supported yet" % where)
		return {}
	if not reach.has(id):
		reach[id] = _make_containers(tpl, 0, 0).map(func(ct): return ct["pos"])
	var origin := Vector2i(int(e["x"]), int(e["z"]))
	var reached := {}
	var lo := chunk_of(Vector3(origin.x, 0, origin.y))
	var hi := chunk_of(Vector3(origin.x + int(tpl["size"][0]), 0, origin.y + int(tpl["size"][1])))  # the end too: east and south walls lie on it
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			reached[Vector2i(x, z)] = true
	for pos in reach[id]:
		var p: Vector2 = Vector2(origin) + pos
		reached[chunk_of(Vector3(p.x, 0, p.y))] = true  # a pump stands outside the walls
	return {"entry": Vector4i(_large_templates.find(id), origin.x, origin.y, number), "chunks": reached.keys()}


## Checks every template, on worker threads: a big map has hundreds, and checking them is most of its load time.
func _check_templates(tpls: Dictionary) -> void:
	var ids := tpls.keys()
	if ids.is_empty():
		return
	var before := errors.size()
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(
		func(i: int): _check_template(str(ids[i]), tpls[ids[i]]), ids.size()))
	if errors.size() > before:
		errors.sort()  # the threads found them in no set order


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
	var no_front := dx == -1
	if not no_front and (dx < 1 or dx > w - 2):
		_fail("template %s: door_x %d leaves no wall beside the door" % [id, dx])
	var extras: Variant = t.get("doors", [])
	if not extras is Array:
		_fail("template %s: doors must be a list" % id)
		extras = []
	if no_front and extras.is_empty():
		_fail("template %s: door_x -1 needs a door in doors" % id)
	var taken := {"n": [], "s": [] if no_front else [dx], "w": [], "e": []}  # where the doors on each wall are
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
	if t.get("partition") != null and not _is_partition(t["partition"]):
		_fail("template %s: partition needs numbers for x and gap_z" % id)
	_check_rooms("template " + id, t["rooms"], w, d)
	_check_walls("template " + id, t.get("walls", []), w, d, str(t.get("look", "")) in GEOM.OPEN_GROUND)
	if _list(t.get("containers", [])).is_empty() and _floors_of(t).all(func(f): return _list(f.get("containers", [])).is_empty()):
		_fail("template %s: has no containers, so it can never hold loot" % id)
	for tag in t.get("tags", []):
		if not ITEM_DB.TAG_LOOT.has(str(tag)):
			_fail("template %s: unknown loot tag '%s'" % [id, str(tag)])
	var pumps: Variant = t.get("pumps", [])
	if not pumps is Array:
		_fail("template %s: pumps must be a list" % id)
	var front := "s"  # the wall of the front door
	if no_front and not extras.is_empty() and _is_door(extras[0]):
		front = str(extras[0]["side"])
	for pp in _list(pumps):
		if not _is_numbers(pp, 2):
			_fail("template %s: pump %s needs [x, z]" % [id, str(pp)])
		elif not _is_forecourt(pp, front, w, d):
			_fail("template %s: pump %s must stand 3 to 14 m in front of the building (the door side)" % [id, str(pp)])
	_check_containers("template " + id, t.get("containers", []), w, d)
	_check_floors(id, t, w, d)


## True if a pump stands 3 to 14 m out from the `front` wall of a w x d building, within its width.
static func _is_forecourt(pp: Array, front: String, w: int, d: int) -> bool:
	var x := float(pp[0])
	var z := float(pp[1])
	var along := x if front in ["n", "s"] else z
	var out: float = {"s": z - d, "n": -z, "e": x - w, "w": -x}[front]
	return along >= 0.0 and along <= (w if front in ["n", "s"] else d) and out >= 3.0 and out <= 14.0


func _check_rooms(where: String, rooms: Variant, w: int, d: int) -> void:
	if not rooms is Array:
		_fail("%s: rooms must be a list" % where)
		return
	for room in rooms:
		if not _is_room(room):
			_fail("%s: room %s needs a rect of [x, z, w, d] and a type" % [where, str(room)])
			continue
		var r: Array = room["rect"]
		if int(r[0]) < 0 or int(r[1]) < 0 or int(r[0]) + int(r[2]) > w or int(r[1]) + int(r[3]) > d:
			_fail("%s: a room sticks out of the building" % where)


## `edge`: an open pavilion names the walls it does have, which may lie on its outline.
func _check_walls(where: String, walls: Variant, w: int, d: int, edge: bool = false) -> void:
	if not walls is Array:
		_fail("%s: walls must be a list" % where)
		return
	for wl in walls:
		if not _is_numbers(wl, 4):
			_fail("%s: interior wall %s needs [x0, z0, x1, z1]" % [where, str(wl)])
			continue
		var a := int(wl[0])
		var b := int(wl[1])
		var e := int(wl[2])
		var f := int(wl[3])
		if (a != e) == (b != f):
			_fail("%s: interior wall %s is not a straight line" % [where, str(wl)])
		elif a < 0 or b < 0 or e > w or f > d or a > e or b > f or (not edge and ((a == e and (a < 1 or a > w - 1)) or (b == f and (b < 1 or b > d - 1)))):
			_fail("%s: interior wall %s is not inside the building" % [where, str(wl)])


func _check_containers(where: String, containers: Variant, w: int, d: int) -> void:
	if not containers is Array:
		_fail("%s: containers must be a list" % where)
		return
	for ct in containers:
		if not _is_container(ct):
			_fail("%s: container %s needs a pos of [x, z] and a kind" % [where, str(ct)])
			continue
		var p: Array = ct["pos"]
		if float(p[0]) < 0.0 or float(p[1]) < 0.0 or float(p[0]) > w or float(p[1]) > d:
			_fail("%s: container '%s' is outside the building" % [where, ct["kind"]])
		var table: String = ct.get("table", "")
		if table != "" and table != "bed" and not ITEM_DB.LOOT.has(table):
			_fail("%s: container '%s' has unknown loot table '%s'" % [where, ct["kind"], table])


## Upper floors, stairs and room doors.
func _check_floors(id: String, t: Dictionary, w: int, d: int) -> void:
	var raw: Variant = t.get("floors", [])
	if not raw is Array:
		_fail("template %s: floors must be a list" % id)
		raw = []
	if raw.size() > MAX_UPPER:
		_fail("template %s: %d upper floors, at most %d" % [id, raw.size(), MAX_UPPER])
	for i in raw.size():
		var where := "template %s floor %d" % [id, i + 1]
		if not raw[i] is Dictionary:
			_fail("%s: expected an object" % where)
			continue
		_check_rooms(where, raw[i].get("rooms", []), w, d)
		_check_walls(where, raw[i].get("walls", []), w, d)
		_check_containers(where, raw[i].get("containers", []), w, d)
	var floors := _floors_of(t)
	_check_stairs(id, t.get("stairs", []), floors.size(), w, d)
	_check_room_doors(id, t, floors, w, d)
	_check_narrow(id, t)


func _check_stairs(id: String, stairs: Variant, upper: int, w: int, d: int) -> void:
	if not stairs is Array:
		_fail("template %s: stairs must be a list" % id)
		stairs = []
	var flights: Array = []  # footprints so far
	var reached := {}
	for st in stairs:
		if not _is_stair(st):
			_fail("template %s: stairs %s need at [x, z], a dir of n, s, w or e and a floor of 0 or 1" % [id, str(st)])
			continue
		if int(st["floor"]) >= upper:
			_fail("template %s: stairs %s go to a floor the building does not have" % [id, str(st)])
			continue
		reached[int(st["floor"]) + 1] = true
		var r := _stair_rect(st, 0, 0)
		if not _stair_clear(r, str(st["dir"]) in ["n", "s"], w, d):
			_fail("template %s: stairs %s are too close to an outer wall" % [id, str(st)])
		if flights.any(func(other): return r.intersects(other)):
			_fail("template %s: stairs %s share cells with other stairs" % [id, str(st)])
		flights.append(r)
	for f in range(1, upper + 1):
		if not reached.has(f):
			_fail("template %s: floor %d has no stairs up to it" % [id, f])


## A long side of a flight lies on an outer wall or keeps STAIR_MARGIN from it; its two ends keep the margin.
static func _stair_clear(r: Rect2i, along_z: bool, w: int, d: int) -> bool:
	var sides := [r.position.x, w - r.end.x] if along_z else [r.position.y, d - r.end.y]
	var ends := [r.position.y, d - r.end.y] if along_z else [r.position.x, w - r.end.x]
	return sides.all(func(g): return g == 0 or g >= STAIR_MARGIN) and ends.all(func(g): return g >= STAIR_MARGIN)


## Walls 0.3 m thick 1 m apart leave 0.7 m, the width of the player, who jams there. That is two walls on
## neighbouring lines, or a wall ending 1 m short of another wall on its own line.
func _check_narrow(id: String, t: Dictionary) -> void:
	var b := _make_building(t, 0, 0, "", "")
	var floors: Array = [GEOM.wall_segments(b)]
	floors.append_array(b["upper"].map(func(u): return u["segments"]))
	for f in floors.size():
		var lines := {}  # [along x, line] -> [[from, to]]
		var covered := {}  # [along x, start of a metre] with wall on it
		var points := {}  # every whole point a wall passes or ends at
		var ends: Array = []  # [end point, one metre on along that wall's line]
		for s in floors[f]:
			var a: Vector2i = s[0]
			var e: Vector2i = s[1]
			if a == e or (a.x != e.x and a.y != e.y):
				continue  # reported by _check_walls
			var h := a.y == e.y
			var step := (e - a).sign()
			for n in absi(e.x - a.x) + absi(e.y - a.y):
				var p := a + step * n
				covered[[h, p if h and step.x > 0 or not h and step.y > 0 else p + step]] = true
				points[p] = true
			points[e] = true
			ends.append_array([[a, a - step], [e, e + step]])
			var key := [h, a.y if h else a.x]
			if not lines.has(key):
				lines[key] = []
			lines[key].append([mini(a.x, e.x), maxi(a.x, e.x)] if h else [mini(a.y, e.y), maxi(a.y, e.y)])
		for key in lines:
			var next := [key[0], key[1] + 1]
			if lines.get(next, []).any(func(q): return lines[key].any(func(p): return mini(p[1], q[1]) > maxi(p[0], q[0]))):
				_fail("template %s: narrow space between the walls at %s %d and %d (storey %d)"
					% [id, "z" if key[0] else "x", key[1], next[1], f])
		var told := {}  # openings reported
		for end in ends:
			var from: Vector2i = end[0]
			var to: Vector2i = end[1]
			var metre := [from.y == to.y, from.min(to)]
			if points.has(to) and not covered.has(metre) and not told.has(metre):
				told[metre] = true
				_fail("template %s: narrow opening, 1 m from %s to %s (storey %d)" % [id, from, to, f])


## A room door needs an interior wall line with its gap open and a wall ending both sides of it: the same line going
## on, or one across it.
func _check_room_doors(id: String, t: Dictionary, floors: Array, w: int, d: int) -> void:
	var walls_of: Array = []  # per floor: the wall segments, made only if there is a door to check
	for f in floors.size() + 1:
		var source: Dictionary = t if f == 0 else floors[f - 1]
		var doors: Variant = source.get("room_doors", [])
		if not doors is Array:
			_fail("template %s: room_doors must be a list (floor %d)" % [id, f])
			continue
		var taken := {}  # gap cells of the doors so far
		for door in doors:
			if not _is_room_door(door):
				_fail("template %s: room door %s needs at [x, z] and an axis of h or v" % [id, str(door)])
				continue
			if walls_of.is_empty():
				var b := _make_building(t, 0, 0, "", "")
				walls_of.append(GEOM.wall_segments(b))
				walls_of.append_array(b["upper"].map(func(u): return u["segments"]))
			var h: bool = door["axis"] == "h"
			var at := Vector2i(int(door["at"][0]), int(door["at"][1]))
			var along := Vector2i(1, 0) if h else Vector2i(0, 1)
			var line := at.y if h else at.x  # the wall line the door is in
			var same := {}  # cells of walls that run along that line
			var across: Array = []  # the walls that cross its direction
			for s in walls_of[f]:
				if (s[0].y == s[1].y) != h:
					across.append(s)
				elif (s[0].y if h else s[0].x) == line:
					for cell in GEOM.segment_cells(s[0], s[1]):
						same[cell] = true
			var ends_at := func(p: Vector2i) -> bool:
				return across.any(func(s): return (s[0].x == p.x and s[0].y <= p.y and s[1].y >= p.y) if h \
					else (s[0].y == p.y and s[0].x <= p.x and s[1].x >= p.x))
			var gap := [at - along, at]
			if line < 1 or line > (d if h else w) - 1:
				_fail("template %s: room door %s is not in an interior wall (floor %d)" % [id, str(door), f])
			elif gap.any(func(cell): return same.has(cell) or taken.has(cell)):
				_fail("template %s: room door %s is on a wall or another door (floor %d)" % [id, str(door), f])
			elif not ((same.has(at - along * 2) or ends_at.call(at - along)) and (same.has(at + along) or ends_at.call(at + along))):
				_fail("template %s: room door %s needs wall on both sides of its gap (floor %d)" % [id, str(door), f])
			for cell in gap:
				taken[cell] = true


func _check_chunk(c: Vector2i, raw: Dictionary) -> void:
	var lo := c * CHUNK
	var area := Rect2i(lo, Vector2i(CHUNK, CHUNK))
	for key in ["walls", "posts", "soil"]:
		if not raw.get(key, []) is Array:
			_fail("chunk %d_%d: %s must be a list" % [c.x, c.y, key])
	for w in _list(raw.get("walls", [])):
		if not _is_chunk_wall(w, c):
			_fail("chunk %d_%d: wall %s must be a straight [x0, z0, x1, z1] in whole meters, min end first, inside the chunk"
				% [c.x, c.y, str(w)])
	for post in _list(raw.get("posts", [])):
		if not _is_chunk_post(post, c):
			_fail("chunk %d_%d: post %s must be [x, z] in whole meters, inside the chunk" % [c.x, c.y, str(post)])
	for s in _list(raw.get("soil", [])):
		if not _is_soil(s):
			_fail("chunk %d_%d: soil %s must be [x, z, w, d] in whole meters" % [c.x, c.y, str(s)])
	for key in ["trails", "tracks"]:
		for r in _list(raw.get(key, [])):
			if not _is_soil(r):
				_fail("chunk %d_%d: %s %s must be [x, z, w, d] in whole meters" % [c.x, c.y, key, str(r)])
	for r in _list(raw.get("paddy", [])):
		if not (_is_whole(r, 5) and r[2] > 0 and r[3] > 0 and r[4] >= 0 and r[4] <= 3):
			_fail("chunk %d_%d: paddy %s must be [x, z, w, d, tone 0 to 3] in whole meters" % [c.x, c.y, str(r)])
	for t in _list(raw.get("terraces", [])):
		if not _is_terrace(t, c):
			_fail("chunk %d_%d: terrace %s must be [x0, z0, x1, z1], at most %d m, its middle in the chunk"
				% [c.x, c.y, str(t), int(TERRACE_MAX)])
	for br in _list(raw.get("bridges", [])):
		if not _is_bridge(br, c):
			_fail("chunk %d_%d: bridge %s needs a, b, w and a known kind, its middle in the chunk" % [c.x, c.y, str(br)])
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
