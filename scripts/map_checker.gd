extends RefCounted
## Finds layout mistakes in a map that the loader cannot see. Returns readable problems, empty if clean.
## Run it with tools/check_map.gd. Checks, in order:
##   - water: not under roads or buildings (a bridge is a road over a gap in the water)
##   - buildings, roads and trees inside the map; buildings not overlapping each other, roads or trees
##     (large buildings are checked whole, not as their chunk pieces)
##   - free standing walls not through buildings, along the middle of roads or water, or too close to a building wall
##     or to each other (GEOM.too_close); they block the flood fill. Soil inside the map and off the roads.
##   - no two containers on one cell of a floor, none on a wall or in the way of a flight of stairs
##   - every room of every template can be walked into: most of the floor a player could stand on is reached from
##     outside, with walls and furniture at their real size (0.25 m steps)
##   - no wall on the cell at the foot or top of a flight, and none across the flight
##   - spawn points and vehicles on free ground, not inside a building footprint
##   - flood fill (1 m cells, 4 directions) from the spawn points: every spawn, door (outside and inside),
##     container, vehicle, room and side of a room door must be reachable. One grid per storey; the fill changes
##     storey only between the cell at the foot of a flight and the cell at its top.
##   - zones: no overlap, and each has reachable open ground.
##   - a map read on demand: map.json's hash matches the files. Its zones are marked per chunk in the region files, so
##     they cannot overlap, and the two zone rules do not apply.
## The cells are worked through in square sections, on worker threads, so the grids do not grow with the map: each
## section labels its own connected areas, and areas that meet across a border or by stairs are joined (union-find).

const MAP := preload("res://scripts/map_data.gd")
const GEOM := preload("res://scripts/building_geometry.gd")
const MapChecker := preload("res://scripts/map_checker.gd")
const CONTAINER := preload("res://scripts/container.gd")

const FINE := 4  # steps per meter of the walk test
const BODY := 0.35  # the player's radius
const WALL_HALF := 0.15  # half a wall's thickness

const SOLID := 1
const FOOTPRINT := 2
const WATER := 8
const ROAD := 16
const LAYERS := 3  # ground and two upper floors

const MAX_LINES := 400  # so a broken map does not print thousands of lines
const BUCKET := 32  # meters, for the lookups between buildings, roads and zones

# The order the rules are reported in.
enum { R_WATER, R_ROAD, R_SOIL, R_WALL, R_BUILDING, R_OVERLAP, R_NARROW_WALLS, R_BY_BUILDING, R_STAIR_END, R_STAIR_CUT,
	R_CONTAINER, R_WALK, R_TREE, R_VEHICLE, R_SPAWN, R_REACH_SPAWN, R_REACH_DOOR, R_REACH_CONTAINER, R_REACH_ROOM,
	R_REACH_VEHICLE, R_ZONE }
# What a probe asks about: is one of these cells reached.
enum { P_SPAWN, P_DOOR, P_CONTAINER, P_ROOM, P_ROOM_DOOR, P_VEHICLE, P_ZONE, P_LINK }

const AROUND: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


## `section` is the side of a section in chunks; the report does not depend on it. `room_share` is the least share of
## a room's free floor that must be reached.
static func check(map, section: int = 32, room_share: float = 0.5) -> Array[String]:
	var out: Array[String] = []
	if map.is_lazy() and map.files_hash() != map.data_hash:
		out.append("map.json: hash does not match the files")
	if not map.ok():
		out.append_array(map.errors)
		return out
	var data := _gather(map)  # reads every chunk, so map.errors now holds what is wrong with them
	if not map.ok():
		out.append_array(map.errors)
		out.sort()  # worker threads found them in no set order
		return out

	var world := Rect2i(map.world_rect())
	var buildings: Array = data["buildings"]
	var roads: Array = data["roads"]
	var containers: Array = data["containers"]
	var vehicles: Array = data["vehicles"]
	var trees: Array = data["trees"]
	var water: Array = data["water"]
	var walls: Array = data["walls"]
	var soil: Array = data["soil"]
	var cliffs: Array = data["cliffs"]
	var paddies: Array = data["paddy"]
	var rule := _Report.new()

	# Rules that need no grid.
	for i in water.size():
		if not world.encloses(water[i]):
			rule.add(Vector4i(R_WATER, i, 0, 0), "water %s sticks out of the map" % str(water[i]))
	for i in roads.size():
		if not world.encloses(roads[i]):
			rule.add(Vector4i(R_ROAD, i, 0, 0), "road %s sticks out of the map" % str(roads[i]))
	for i in soil.size():
		if not world.encloses(soil[i]):
			rule.add(Vector4i(R_SOIL, i, 0, 0), "soil %s sticks out of the map" % str(soil[i]))

	var rects: Array = buildings.map(func(b): return b["rect"])
	var near_buildings := _buckets(rects)
	for i in paddies.size():
		var r: Rect2i = paddies[i][0]
		if not world.encloses(r):
			rule.add(Vector4i(R_SOIL, i, 2, 0), "paddy %s sticks out of the map" % str(r))
		elif _touching(near_buildings, r).any(func(j): return r.intersects(rects[j])):
			rule.add(Vector4i(R_SOIL, i, 3, 0), "paddy %s lies under a building" % str(r))
	var near_roads := _buckets(roads)
	var lines := _wall_lines(walls)
	for i in buildings.size():
		var b: Dictionary = buildings[i]
		var a: Rect2i = b["rect"]
		if _sticks_out(world, b):
			rule.add(Vector4i(R_BUILDING, i, 0, 0), "building %s at %s sticks out of the map" % [b["id"], str(a.position)])
		for j in _touching(near_buildings, a):
			if j > i and a.intersects(rects[j]):
				rule.add(Vector4i(R_OVERLAP, i, 0, j), "buildings %s and %s overlap" % [b["id"], buildings[j]["id"]])
		if _touching(near_roads, a).any(func(j): return a.intersects(roads[j])):
			rule.add(Vector4i(R_OVERLAP, i, 1, 0), "building %s at %s lies on a road" % [b["id"], str(a.position)])
		if lines.is_empty():
			continue
		if _wall_through(lines, a):
			rule.add(Vector4i(R_BY_BUILDING, i, 0, 0), "a wall runs through building %s at %s" % [b["id"], str(a.position)])
		for s in GEOM.wall_segments(b):
			var close: Array = _walls_near(lines, s).filter(func(w): return GEOM.too_close(s, w))
			if not close.is_empty():
				rule.add(Vector4i(R_BY_BUILDING, i, 1, 0), "wall %s to %s: narrow space beside the wall of building %s at %s"
					% [close[0][0], close[0][1], b["id"], str(a.position)])
				break

	# Each pair once: along its own line and against the line 1 m after it.
	var pair := 0
	for key in lines:
		var here: Array = lines[key][0]
		for i in here.size():
			var s: Array = here[i]
			var along := 0 if key[0] else 1
			var others: Array = here.slice(i + 1, i + 2)  # joined spans: only the next one can be 1 m on
			others.append_array(_spans(lines, key[0], key[1] + 1, s[0][along] - 1, s[1][along] + 1))
			for w in others:
				if GEOM.too_close(s, w):
					rule.add(Vector4i(R_NARROW_WALLS, pair, 0, 0),
						"walls %s to %s and %s to %s: narrow space between them" % [s[0], s[1], w[0], w[1]])
					pair += 1

	for i in containers.size():
		var cell := _cell(containers[i]["pos"])
		if not world.has_point(cell):
			rule.add(Vector4i(R_CONTAINER, i, 0, 0), "container %s is outside the map" % containers[i]["id"])
	for i in trees.size():
		if not world.has_point(_cell(trees[i])):
			rule.add(Vector4i(R_TREE, i, 0, 0), "tree at %s is outside the map" % str(trees[i]))
	for i in vehicles.size():
		if not world.has_point(_ground(vehicles[i]["pos"])):
			rule.add(Vector4i(R_VEHICLE, i, 0, 0), "vehicle %s is outside the map" % vehicles[i]["id"])
	for i in map.spawn_points.size():
		var cell := _ground(map.spawn_points[i])
		if not world.has_point(cell):
			rule.add(Vector4i(R_SPAWN, i, 0, 0), "spawn point %s is outside the map" % str(cell))

	var zones: Array = [] if map.is_lazy() else map.zones
	var zone_rects: Array = []
	var zone_of: Array = []  # the zone of each of zone_rects
	for i in zones.size():
		for r in zones[i]["rects"]:
			zone_rects.append(r)
			zone_of.append(i)
	var near_zones := _buckets(zone_rects)
	for a in zone_rects.size():
		for b in _touching(near_zones, zone_rects[a]):
			var i: int = zone_of[a]
			var j: int = zone_of[b]
			if j > i and zone_rects[a].intersects(zone_rects[b]):
				rule.add(Vector4i(R_ZONE, i, 0, j), "zones '%s' and '%s' overlap" % [zones[i]["id"], zones[j]["id"]])

	_check_walk(rule, map, room_share)

	# The sections, each with the indices of what reaches its cells or the ring of one cell round them.
	var side := maxi(section, 1) * MAP.CHUNK
	var count := Vector2i((world.size.x + side - 1) / side, (world.size.y + side - 1) / side)
	var jobs: Array = []
	for z in count.y:
		for x in count.x:
			var core := Rect2i(world.position + Vector2i(x, z) * side, Vector2i(side, side)).intersection(world)
			jobs.append(_Section.new(data, world, core))
	for i in water.size():
		_deal(jobs, count, world, side, water[i], "water", i)
	for i in roads.size():
		_deal(jobs, count, world, side, roads[i], "roads", i)
	for i in soil.size():
		_deal(jobs, count, world, side, soil[i], "soil", i)
	for i in walls.size():
		var w: Array = walls[i]
		_deal(jobs, count, world, side, Rect2i(w[0], w[1] - w[0] + Vector2i.ONE), "walls", i)
	for i in cliffs.size():
		_deal(jobs, count, world, side, Rect2i(cliffs[i], Vector2i.ONE), "cliffs", i)
	for i in buildings.size():
		_deal(jobs, count, world, side, rects[i].grow(1), "buildings", i)  # walls lie on its east and south edges
	for i in containers.size():
		_deal(jobs, count, world, side, Rect2i(_cell(containers[i]["pos"]), Vector2i.ONE), "containers", i)
	for i in trees.size():
		_deal(jobs, count, world, side, Rect2i(_cell(trees[i]), Vector2i.ONE), "trees", i)
	for i in vehicles.size():
		_deal(jobs, count, world, side, Rect2i(_ground(vehicles[i]["pos"]), Vector2i.ONE), "vehicles", i)
	for i in map.spawn_points.size():
		_deal(jobs, count, world, side, Rect2i(_ground(map.spawn_points[i]), Vector2i.ONE), "spawns", i)
	for i in zone_rects.size():
		_deal(jobs, count, world, side, zone_rects[i], "zones", i)
	for job in jobs:
		job.spawn_points = map.spawn_points
		job.zone_rects = zone_rects
		job.zone_of = zone_of
	_parallel(func(i: int): jobs[i].run(), jobs.size())

	# Join the areas of all sections: across borders, then by stairs.
	var base := PackedInt32Array()  # the number of the first area of each section
	var total := 0
	for job in jobs:
		base.append(total)
		total += job.areas
		for m in job.messages:
			rule.add(m[0], m[1])
	var sets := PackedInt32Array()
	sets.resize(total)
	for i in total:
		sets[i] = i
	for z in count.y:
		for x in count.x:
			var i := z * count.x + x
			if x + 1 < count.x:
				_join(sets, jobs[i].east, base[i], jobs[i + 1].west, base[i + 1])
			if z + 1 < count.y:
				_join(sets, jobs[i].south, base[i], jobs[i + count.x].north, base[i + count.x])
	var links := {}  # probe key without the end -> the area at one end
	for i in jobs.size():
		for n in jobs[i].keys.size():
			var key: Vector4i = jobs[i].keys[n]
			if key.x != P_LINK:
				continue
			var flight := Vector3i(key.y, key.z, 0)
			var area: int = base[i] + jobs[i].found[n]
			if links.has(flight):
				_union(sets, area, links[flight])
			else:
				links[flight] = area

	# Reachability, from every valid spawn point.
	var valid := {}
	for job in jobs:
		valid.merge(job.spawns)
	var starts: Array = []  # indices into map.spawn_points
	for i in map.spawn_points.size():
		if valid.has(i):
			starts.append(i)
	var reached := {}  # probe key -> true
	if starts.is_empty():
		rule.add(Vector4i(R_SPAWN, map.spawn_points.size(), 0, 0), "no usable spawn point")
	else:
		var main := -1
		for i in jobs.size():
			var n: int = jobs[i].keys.find(Vector4i(P_SPAWN, starts[0], 0, 0))
			if n >= 0:
				main = _root(sets, base[i] + jobs[i].found[n])
				break
		for i in jobs.size():
			for n in jobs[i].keys.size():
				if _root(sets, base[i] + jobs[i].found[n]) == main:
					reached[jobs[i].keys[n]] = true
			for c in jobs[i].stair_containers:  # reported as standing there, not also as cut off
				reached[Vector4i(P_CONTAINER, c, 0, 0)] = true
		for i in starts:
			if not reached.has(Vector4i(P_SPAWN, i, 0, 0)):
				rule.add(Vector4i(R_REACH_SPAWN, i, 0, 0),
					"spawn point %s cannot reach the first spawn point" % str(_ground(map.spawn_points[i])))
		for i in buildings.size():
			_check_building_reached(rule, reached, world, buildings[i], i)
		for i in containers.size():
			if not reached.has(Vector4i(P_CONTAINER, i, 0, 0)):
				var ct: Dictionary = containers[i]
				rule.add(Vector4i(R_REACH_CONTAINER, i, 0, 0), "container %s at %s on floor %d cannot be reached"
					% [ct["id"], str(_cell(ct["pos"])), ct["floor"]])
		for i in vehicles.size():
			if not reached.has(Vector4i(P_VEHICLE, i, 0, 0)):
				rule.add(Vector4i(R_REACH_VEHICLE, i, 0, 0),
					"vehicle %s cannot be reached from the spawn points" % vehicles[i]["id"])
	# Zones: open ground the zombies can stand on.
	for i in zones.size():
		if not reached.has(Vector4i(P_ZONE, i, 0, 0)):
			rule.add(Vector4i(R_ZONE, i, 1, 0), "zone '%s' has no open ground reachable from the spawn points" % zones[i]["id"])
	out.append_array(rule.lines())
	return out


## The room rule, once per template: every building of one is laid out the same.
static func _check_walk(rule: _Report, map, room_share: float) -> void:
	var ids: Array = map.templates.keys()
	ids.sort()
	var found: Array = []
	found.resize(ids.size())
	_parallel(func(i: int): found[i] = _closed_rooms(map, str(ids[i]), map.templates[ids[i]], room_share), ids.size())
	for i in ids.size():
		for n in found[i].size():
			rule.add(Vector4i(R_WALK, i, n, 0), found[i][n])


## The rooms of template `id` that a player cannot walk into. Points every 1 / FINE m from 1 m outside the walls
## are blocked within BODY of a wall or piece of furniture; the ground floor is flooded from outside, an upper
## floor from the tops of the flights that were reached below.
static func _closed_rooms(map, id: String, tpl: Dictionary, room_share: float) -> Array:
	var b: Dictionary = map._make_building(tpl, 0, 0, "b", "d")
	var containers: Array = map._make_containers(tpl, 0, 0, "", 0)
	var size: Vector2i = b["rect"].size
	var n := (size + Vector2i(2, 2)) * FINE + Vector2i.ONE
	var floors: Array = _floors(b)
	var out: Array = []
	var below := PackedByteArray()  # 2 where the floor below is reached
	for f in floors.size():
		var grid := PackedByteArray()  # 0 blocked, 1 free, 2 reached
		grid.resize(n.x * n.y)
		grid.fill(1)
		for s in (GEOM.wall_segments(b) if f == 0 else b["upper"][f - 1]["segments"]):
			var lo := Vector2(s[0]) - Vector2(WALL_HALF, WALL_HALF)
			_block(grid, n, Rect2(lo, Vector2(s[1] - s[0]) + Vector2(WALL_HALF, WALL_HALF) * 2.0))
		for ct in containers:
			if ct["floor"] != f:
				continue
			var pose: Dictionary = CONTAINER.pose(ct)
			var half: Vector2 = pose["size"] * 0.5
			_block(grid, n, Rect2(pose["pos"] - half, half * 2.0))
		var open: Array[int] = []
		if f == 0:
			for x in n.x:
				open.append_array([x, (n.y - 1) * n.x + x])
			for z in n.y:
				open.append_array([z * n.x, z * n.x + n.x - 1])
		else:
			for stair in b["stairs"]:
				if stair["floor"] == f - 1:
					var ends: Dictionary = GEOM.stair_ends(stair)
					if below[_point(n, ends["bottom"])] == 2:
						open.append(_point(n, ends["top"]))
		_walk(grid, n.x, open)
		for room in floors[f]["rooms"]:
			var r: Rect2i = room["rect"]
			var free := 0
			var reached := 0
			for z in range((r.position.y + 1) * FINE, (r.end.y + 1) * FINE + 1):
				for x in range((r.position.x + 1) * FINE, (r.end.x + 1) * FINE + 1):
					var at := grid[z * n.x + x]
					free += int(at != 0)
					reached += int(at == 2)
			if reached == 0 or reached < free * room_share:
				out.append("%s of template %s at %s on floor %d cannot be walked into: %d%% of it can be reached past the walls and furniture"
					% [room["type"], id, str(r.position), f, roundi(100.0 * reached / maxi(free, 1))])
		below = grid
	return out


static func _point(n: Vector2i, at: Vector2) -> int:
	var p := Vector2i(((at + Vector2.ONE) * FINE).round()).clamp(Vector2i.ZERO, n - Vector2i.ONE)
	return p.y * n.x + p.x


## Blocks the points within BODY of `box`, in building meters.
static func _block(grid: PackedByteArray, n: Vector2i, box: Rect2) -> void:
	var lo := Vector2i(((box.position + Vector2.ONE - Vector2(BODY, BODY)) * FINE).floor()).clamp(Vector2i.ZERO, n - Vector2i.ONE)
	var hi := Vector2i(((box.end + Vector2.ONE + Vector2(BODY, BODY)) * FINE).ceil()).clamp(Vector2i.ZERO, n - Vector2i.ONE)
	for z in range(lo.y, hi.y + 1):
		var pz := float(z) / FINE - 1.0
		var dz := maxf(maxf(box.position.y - pz, pz - box.end.y), 0.0)
		for x in range(lo.x, hi.x + 1):
			var px := float(x) / FINE - 1.0
			var dx := maxf(maxf(box.position.x - px, px - box.end.x), 0.0)
			if dx * dx + dz * dz < BODY * BODY - 0.0001:
				grid[z * n.x + x] = 0


## Marks 2 on the free points connected to `open`. The border rows of the grid stop the steps up and down.
static func _walk(grid: PackedByteArray, wide: int, open: Array[int]) -> void:
	var todo: Array[int] = []
	for i in open:
		if grid[i] == 1:
			grid[i] = 2
			todo.append(i)
	while not todo.is_empty():
		var i: int = todo.pop_back()
		var x := i % wide
		for j in [i - 1 if x > 0 else -1, i + 1 if x < wide - 1 else -1, i - wide, i + wide]:
			if j >= 0 and j < grid.size() and grid[j] == 1:
				grid[j] = 2
				todo.append(j)


static func _check_building_reached(rule: _Report, reached: Dictionary, world: Rect2i, b: Dictionary, i: int) -> void:
	for d in b["doors"].size():
		var o := GEOM.door_outside(b["doors"][d])
		var order := Vector4i(R_REACH_DOOR, i, d, 0)
		if not world.has_point(o):
			rule.add(order, "door of %s faces the map edge: the cell outside %s is not on the map" % [b["id"], str(o)])
		elif not reached.has(Vector4i(P_DOOR, i, d, 0)):
			rule.add(order, "door of %s: the cell outside %s cannot be reached from the spawn points" % [b["id"], str(o)])
		elif not reached.has(Vector4i(P_DOOR, i, d, 1)):
			rule.add(order, "door of %s: the cell inside %s cannot be reached through the door"
				% [b["id"], str(GEOM.door_inside(b["doors"][d]))])
	var floors: Array = _floors(b)
	for f in floors.size():
		var u: Dictionary = floors[f]
		for n in u["rooms"].size():
			if not reached.has(Vector4i(P_ROOM, i, f, n)):
				var room: Dictionary = u["rooms"][n]
				rule.add(Vector4i(R_REACH_ROOM, i, 0, f * 1000 + n),
					"%s of %s at %s on floor %d cannot be reached: no door or gap into it"
					% [room["type"], b["id"], str(room["rect"].position), u["floor"]])
	for d in b["room_doors"].size():
		var door: Dictionary = b["room_doors"][d]
		var across := Vector2i(0, 1) if door["axis"] == "h" else Vector2i(1, 0)
		for s in 2:
			if not reached.has(Vector4i(P_ROOM_DOOR, i, d, s)):
				rule.add(Vector4i(R_REACH_ROOM, i, 1, d * 2 + s),
					"room door %s on floor %d: the cells on one side of it %s cannot be reached"
					% [door["id"], door["floor"], str(door["pos"] + across * (s * 2 - 1))])


## Everything on the map, in chunk order (x, then z), large buildings whole and last. Chunks are read on worker
## threads, a block of one region file at a time, so each file is parsed once.
static func _gather(map) -> Dictionary:
	var chunks: Array = map.data_chunks()
	chunks.sort()
	var blocks := {}  # region -> indices into chunks
	for i in chunks.size():
		var region := Vector2i((Vector2(chunks[i]) / MAP.REGION).floor())
		if not blocks.has(region):
			blocks[region] = []
		blocks[region].append(i)
	var groups: Array = blocks.values()
	var plans: Array = []
	plans.resize(chunks.size())
	_parallel(func(g: int):
		for i in groups[g]:
			plans[i] = map.plan(chunks[i])
			map.drop_plan(chunks[i]), groups.size())
	var out := {"buildings": [], "roads": [], "containers": [], "vehicles": [], "trees": [], "water": [], "walls": [],
		"soil": [], "cliffs": [], "paddy": []}
	for p in plans:
		out["cliffs"].append_array(load("res://scripts/map_data.gd").terrace_cells(p["terraces"], p["steps"]))
		out["paddy"].append_array(p["paddy"])
		out["buildings"].append_array(p["buildings"].filter(func(b): return not b.has("large")))  # pieces: added whole below
		for key in ["roads", "containers", "vehicles", "trees", "water", "walls", "soil"]:
			out[key].append_array(p[key])
	out["buildings"].append_array(map.large_buildings())
	return out


static func _parallel(task: Callable, count: int) -> void:
	if count > 0:
		WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(task, count))


static func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x), floori(p.y))


static func _ground(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x), floori(p.z))


## The ground floor and the upper floors of a building, as {floor, rooms}.
static func _floors(b: Dictionary) -> Array:
	var out: Array = [{"floor": 0, "rooms": b["rooms"]}]
	out.append_array(b["upper"])
	return out


## A large building's east or south wall on the map edge would lie in a chunk outside the map, never drawn.
static func _sticks_out(world: Rect2i, b: Dictionary) -> bool:
	var rect: Rect2i = b["rect"]
	return not world.encloses(rect) or (b.has("large") and (rect.end.x == world.end.x or rect.end.y == world.end.y))


## {bucket -> indices of the rects with cells in it}, so a pair test need not look at every rect.
static func _buckets(rects: Array) -> Dictionary:
	var out := {}
	for i in rects.size():
		for key in _bucket_keys(rects[i]):
			if not out.has(key):
				out[key] = []
			out[key].append(i)
	return out


static func _bucket_keys(r: Rect2i) -> Array:
	var out: Array = []
	for x in range(floori(float(r.position.x) / BUCKET), floori(float(r.end.x - 1) / BUCKET) + 1):
		for z in range(floori(float(r.position.y) / BUCKET), floori(float(r.end.y - 1) / BUCKET) + 1):
			out.append(Vector2i(x, z))
	return out


## The indices in `buckets` that may share a cell with `r`, ascending, each once.
static func _touching(buckets: Dictionary, r: Rect2i) -> Array:
	var seen := {}
	for key in _bucket_keys(r):
		for i in buckets.get(key, []):
			seen[i] = true
	var out := seen.keys()
	out.sort()
	return out


## Adds item `i` of `kind` to every section that has a cell of `r` in it or next to it.
static func _deal(jobs: Array, count: Vector2i, world: Rect2i, side: int, r: Rect2i, kind: String, i: int) -> void:
	var lo := r.position - Vector2i.ONE - world.position
	var hi := r.end - world.position  # the last cell, plus one
	for z in range(maxi(floori(float(lo.y) / side), 0), mini(floori(float(hi.y) / side), count.y - 1) + 1):
		for x in range(maxi(floori(float(lo.x) / side), 0), mini(floori(float(hi.x) / side), count.x - 1) + 1):
			var items: Dictionary = jobs[z * count.x + x].items
			if not items.has(kind):
				items[kind] = PackedInt32Array()
			items[kind].append(i)


static func _root(sets: PackedInt32Array, i: int) -> int:
	while sets[i] != i:
		sets[i] = sets[sets[i]]
		i = sets[i]
	return i


static func _union(sets: PackedInt32Array, a: int, b: int) -> void:
	sets[_root(sets, a)] = _root(sets, b)


## Joins the areas that face each other on a border: the edge cells of two sections, -1 where solid.
static func _join(sets: PackedInt32Array, a: PackedInt32Array, a_base: int, b: PackedInt32Array, b_base: int) -> void:
	var last := Vector2i(-1, -1)
	for i in a.size():
		if a[i] >= 0 and b[i] >= 0 and Vector2i(a[i], b[i]) != last:
			last = Vector2i(a[i], b[i])
			_union(sets, a_base + a[i], b_base + b[i])


## The cells of one section. run() works only on its own members and reads the shared map data.
class _Section:
	var data: Dictionary
	var world: Rect2i
	var core: Rect2i  # the cells this section answers for
	var area: Rect2i  # the core and the ring of one cell round it, inside the map
	var items := {}  # kind -> indices into data[kind] (or spawn_points, zone_rects), ascending
	var spawn_points: Array
	var zone_rects: Array
	var zone_of: Array

	var messages: Array = []  # [order, line]
	var keys: Array = []  # probes that found an area: the key and, in `found`, the area
	var found := PackedInt32Array()
	var spawns := {}  # index -> true for each usable spawn point in the core
	var stair_containers := PackedInt32Array()  # containers standing on or at stairs
	var areas := 0
	var west := PackedInt32Array()  # the area of each edge cell of the core, floor after floor
	var east := PackedInt32Array()
	var north := PackedInt32Array()
	var south := PackedInt32Array()

	var _grid := PackedByteArray()  # LAYERS grids of `area` one after another, ground first
	var _starts := PackedInt32Array()  # open cells in a row, as runs: core cell index of the first, ascending
	var _ends := PackedInt32Array()  # and of the one after the last
	var _area_of := PackedInt32Array()  # the area of each run

	func _init(map_data: Dictionary, world_rect: Rect2i, core_rect: Rect2i) -> void:
		data = map_data
		world = world_rect
		core = core_rect
		area = core.grow(1).intersection(world)

	func run() -> void:
		var size := area.size.x * area.size.y
		_grid.resize(size)
		var above := PackedByteArray()  # upper floors are solid except inside upper floor areas
		above.resize(size * (LAYERS - 1))
		above.fill(SOLID)
		_grid.append_array(above)
		_mark_ground()
		var stairs := _mark_buildings()
		_fill(stairs)
		_label()
		_probe_all(stairs)
		_grid = PackedByteArray()
		_starts = PackedInt32Array()
		_ends = PackedInt32Array()
		_area_of = PackedInt32Array()

	func _of(kind: String) -> PackedInt32Array:
		return items.get(kind, PackedInt32Array())

	func _say(order: Vector4i, line: String) -> void:
		messages.append([order, line])

	func _idx(cell: Vector2i, f: int = 0) -> int:
		return (f * area.size.y + cell.y - area.position.y) * area.size.x + cell.x - area.position.x

	func _mark(cell: Vector2i, flag: int, f: int = 0) -> void:
		if area.has_point(cell):
			_grid[_idx(cell, f)] |= flag

	func _flags(cell: Vector2i, f: int = 0) -> int:
		return _grid[_idx(cell, f)] if area.has_point(cell) else SOLID

	func _mark_rect(r: Rect2i, flag: int) -> void:
		for z in range(maxi(r.position.y, area.position.y), mini(r.end.y, area.end.y)):
			for x in range(maxi(r.position.x, area.position.x), mini(r.end.x, area.end.x)):
				_grid[_idx(Vector2i(x, z))] |= flag

	## True if a ground cell of `r` in the core has `flag`.
	func _any_flag(r: Rect2i, flag: int) -> bool:
		for z in range(maxi(r.position.y, core.position.y), mini(r.end.y, core.end.y)):
			for x in range(maxi(r.position.x, core.position.x), mini(r.end.x, core.end.x)):
				if _grid[_idx(Vector2i(x, z))] & flag:
					return true
		return false

	## Water, roads, soil and free standing walls.
	func _mark_ground() -> void:
		for i in _of("cliffs"):
			_mark(data["cliffs"][i], SOLID)
		for i in _of("water"):
			var r: Rect2i = data["water"][i]
			if world.encloses(r):
				_mark_rect(r, SOLID | WATER)
		for i in _of("roads"):
			var r: Rect2i = data["roads"][i]
			if world.encloses(r) and _any_flag(r, WATER):
				_say(Vector4i(R_ROAD, i, 1, 0), "road %s lies in water" % str(r))
			_mark_rect(r, ROAD)
		for i in _of("soil"):
			var r: Rect2i = data["soil"][i]
			if world.encloses(r) and _any_flag(r, ROAD):
				_say(Vector4i(R_SOIL, i, 1, 0), "soil %s lies on a road" % str(r))
		# A wall is on a road or in water only if both sides of it are: along the edge is fine, as for buildings.
		for i in _of("walls"):
			var w: Array = data["walls"][i]
			var side := Vector2i(0, 1) if w[0].y == w[1].y else Vector2i(1, 0)
			var on := 0
			for cell in GEOM.segment_cells(w[0], w[1]):
				if core.has_point(cell):
					on |= _flags(cell) & _flags(cell - side)
				_mark(cell, SOLID)
			# `on` also has SOLID from the map edge and other walls; only these two bits are read.
			if on & ROAD:
				_say(Vector4i(R_WALL, i, 0, 0), "wall %s to %s lies on a road" % [w[0], w[1]])
			if on & WATER:
				_say(Vector4i(R_WALL, i, 1, 0), "wall %s to %s stands in water" % [w[0], w[1]])

	## Ground walls, then upper floors, then the flights. Returns the flights: {in_flight, at_end, links}.
	func _mark_buildings() -> Dictionary:
		var buildings: Array = data["buildings"]
		for i in _of("buildings"):
			var b: Dictionary = buildings[i]
			var rect: Rect2i = b["rect"]
			if MapChecker._sticks_out(world, b):
				continue  # reported already
			if _any_flag(rect, WATER):
				_say(Vector4i(R_BUILDING, i, 1, 0), "building %s at %s stands in water" % [b["id"], str(rect.position)])
			_mark_rect(rect, FOOTPRINT)
			for cell in GEOM.wall_cells(b):
				_mark(cell, SOLID)
		for i in _of("buildings"):
			var b: Dictionary = buildings[i]
			var rect: Rect2i = b["rect"].intersection(area)
			for u in b["upper"]:
				for z in range(rect.position.y, rect.end.y):
					for x in range(rect.position.x, rect.end.x):
						_grid[_idx(Vector2i(x, z), u["floor"])] &= ~SOLID
				for s in u["segments"]:
					for cell in GEOM.segment_cells(s[0], s[1]):
						_mark(cell, SOLID, u["floor"])
		# Flights. Keys are Vector3i(cell x, cell z, floor).
		var in_flight := {}  # footprint cells, on both floors a flight joins
		var at_end := {}  # the cell at the foot and at the top -> ["foot" or "top", order]
		var links: Array = []  # [probe key, cell, floor] for both ends of each flight
		for i in _of("buildings"):
			var stairs: Array = buildings[i]["stairs"]
			for n in stairs.size():
				var stair: Dictionary = stairs[n]
				var low := int(stair["floor"])
				var rect: Rect2i = stair["rect"]
				for f in [low, low + 1]:
					for z in range(rect.position.y, rect.end.y):
						for x in range(rect.position.x, rect.end.x):
							in_flight[Vector3i(x, z, f)] = true
				var ends: Dictionary = GEOM.stair_ends(stair)
				var foot := Vector2i(ends["bottom"].floor())
				var top := Vector2i(ends["top"].floor())
				if not (world.has_point(foot) and world.has_point(top)):
					continue  # the building sticks out of the map, reported already
				at_end[Vector3i(foot.x, foot.y, low)] = ["foot", Vector4i(R_STAIR_END, i, n, 0)]
				at_end[Vector3i(top.x, top.y, low + 1)] = ["top", Vector4i(R_STAIR_END, i, n, 1)]
				links.append([Vector4i(P_LINK, i, n, 0), foot, low])
				links.append([Vector4i(P_LINK, i, n, 1), top, low + 1])
		for key in at_end:
			var cell := Vector2i(key.x, key.y)
			if core.has_point(cell) and _flags(cell, key.z) & SOLID:
				_say(at_end[key][1], "the cell at the %s of the stairs %s on floor %d is a wall"
					% [at_end[key][0], str(cell), key.z])
		# The flood jumps from foot to top, so a wall across the flight between them is looked for here.
		for i in _of("buildings"):
			var b: Dictionary = buildings[i]
			var stairs: Array = b["stairs"]
			for n in stairs.size():
				var stair: Dictionary = stairs[n]
				var low := int(stair["floor"])
				var ends: Dictionary = GEOM.stair_ends(stair)
				for f in [low, low + 1]:
					var end := Vector2i(ends["bottom" if f == low else "top"].floor())
					if not core.has_point(end) or _flags(end, f) & SOLID:
						continue  # another section's, or reported above
					var segments: Array = GEOM.wall_segments(b) if f == 0 else b["upper"][f - 1]["segments"]
					if segments.any(func(seg): return MapChecker._cuts(stair, f == low, seg[0], seg[1])):
						_say(Vector4i(R_STAIR_CUT, i, n, f), "a wall on floor %d runs across the stairs at %s"
							% [f, str(stair["rect"].position)])
		return {"in_flight": in_flight, "at_end": at_end, "links": links}

	## Containers, trees, vehicles and spawn points.
	func _fill(stairs: Dictionary) -> void:
		var in_flight: Dictionary = stairs["in_flight"]
		var at_end: Dictionary = stairs["at_end"]
		var containers: Array = data["containers"]
		var used := {}
		for i in _of("containers"):
			var ct: Dictionary = containers[i]
			var cell := MapChecker._cell(ct["pos"])
			if not core.has_point(cell):
				continue
			var f: int = ct["floor"]
			var key := Vector3i(cell.x, cell.y, f)
			var order := Vector4i(R_CONTAINER, i, 1, 0)
			if at_end.has(key):
				_say(order, "container %s at %s on floor %d stands at the %s of the stairs"
					% [ct["id"], str(cell), f, at_end[key][0]])
			elif in_flight.has(key):
				_say(order, "container %s at %s on floor %d stands inside the stairs" % [ct["id"], str(cell), f])
			elif _flags(cell, f) & SOLID:
				_say(order, "container %s at %s on floor %d sits on a wall" % [ct["id"], str(cell), f])
			if at_end.has(key) or in_flight.has(key):
				stair_containers.append(i)
			if used.has(key):
				_say(Vector4i(R_CONTAINER, i, 2, 0), "containers %s and %s share the cell %s on floor %d"
					% [used[key], ct["id"], str(cell), f])
			used[key] = ct["id"]
		for i in _of("containers"):
			_mark(MapChecker._cell(containers[i]["pos"]), SOLID, containers[i]["floor"])
		# A blocked flight end is reported above; let the flood through so it is not also every room upstairs.
		for key in at_end:
			var cell := Vector2i(key.x, key.y)
			if area.has_point(cell):
				_grid[_idx(cell, key.z)] &= ~SOLID
		for i in _of("trees"):
			var t: Vector2 = data["trees"][i]
			var cell := MapChecker._cell(t)
			if not core.has_point(cell):
				continue
			if _flags(cell) & (FOOTPRINT | WATER):
				_say(Vector4i(R_TREE, i, 0, 0), "tree at %s stands inside a building or in water" % str(t))
			else:
				_mark(cell, SOLID)
		for i in _of("vehicles"):
			var v: Dictionary = data["vehicles"][i]
			var cell := MapChecker._ground(v["pos"])
			if core.has_point(cell) and _flags(cell) & (SOLID | FOOTPRINT):
				_say(Vector4i(R_VEHICLE, i, 0, 0),
					"vehicle %s at %s is inside a building, wall or tree" % [v["id"], str(cell)])
		for i in _of("spawns"):
			var cell := MapChecker._ground(spawn_points[i])
			if not core.has_point(cell):
				continue
			if _flags(cell) & (SOLID | FOOTPRINT):
				_say(Vector4i(R_SPAWN, i, 0, 0), "spawn point %s is inside a building, wall or tree" % str(cell))
			else:
				spawns[i] = true

	## Labels the connected areas of the core (4 directions, one floor each): runs of open cells along x, joined with
	## the runs they touch in the row before.
	func _label() -> void:
		var w := core.size.x
		var h := core.size.y
		var sets := PackedInt32Array()
		for f in LAYERS:
			var prev := _starts.size()  # the first run of the row before
			for z in h:
				var row := _starts.size()
				var base := _idx(Vector2i(core.position.x, core.position.y + z), f)
				var first := (f * h + z) * w
				var x := 0
				while x < w:
					if _grid[base + x] & SOLID:
						x += 1
						continue
					var from := x
					while x < w and not _grid[base + x] & SOLID:
						x += 1
					var run := _starts.size()
					_starts.append(first + from)
					_ends.append(first + x)
					sets.append(run)
					while prev < row and _ends[prev] <= first - w + from:
						prev += 1
					var p := prev
					while p < row and _starts[p] < first - w + x:
						MapChecker._union(sets, run, p)
						p += 1
				prev = row
		var number := {}  # root run -> area
		_area_of.resize(sets.size())
		for run in sets.size():
			var root := MapChecker._root(sets, run)
			if not number.has(root):
				number[root] = number.size()
			_area_of[run] = number[root]
		areas = number.size()
		for f in LAYERS:
			for z in h:
				west.append(_area_at(Vector2i(core.position.x, core.position.y + z), f))
				east.append(_area_at(Vector2i(core.end.x - 1, core.position.y + z), f))
			for x in w:
				north.append(_area_at(Vector2i(core.position.x + x, core.position.y), f))
				south.append(_area_at(Vector2i(core.position.x + x, core.end.y - 1), f))

	## The area of a cell of the core, or -1 if it is solid.
	func _area_at(cell: Vector2i, f: int) -> int:
		var i := (f * core.size.y + cell.y - core.position.y) * core.size.x + cell.x - core.position.x
		var run := _starts.bsearch(i, false) - 1
		return _area_of[run] if run >= 0 and i < _ends[run] else -1

	## Notes under `key` the areas that the cells of `r` in the core belong to. With `standing`, only cells outside
	## buildings count.
	func _probe(key: Vector4i, r: Rect2i, f: int, standing: bool = false) -> void:
		var part := r.intersection(core)
		if not part.has_area():
			return
		var seen := {}
		var w := core.size.x
		for z in range(part.position.y, part.end.y):
			var first := (f * core.size.y + z - core.position.y) * w
			var from := first + part.position.x - core.position.x
			var to := from + part.size.x
			var run := _starts.bsearch(from, false) - 1
			if run < 0 or _ends[run] <= from:
				run += 1
			while run < _starts.size() and _starts[run] < to:
				var a := _area_of[run]
				if not seen.has(a) and (not standing or _outside(z, maxi(_starts[run], from) - first, mini(_ends[run], to) - first)):
					seen[a] = true
					keys.append(key)
					found.append(a)
				run += 1

	## True if a ground cell of row `z`, from x `from` to `to` in the core, is not in a building.
	func _outside(z: int, from: int, to: int) -> bool:
		var base := _idx(Vector2i(core.position.x, z))
		for x in range(from, to):
			if not _grid[base + x] & FOOTPRINT:
				return true
		return false

	func _probe_all(stairs: Dictionary) -> void:
		for link in stairs["links"]:
			_probe(link[0], Rect2i(link[1], Vector2i.ONE), link[2])
		for i in _of("spawns"):
			if spawns.has(i):
				_probe(Vector4i(P_SPAWN, i, 0, 0), Rect2i(MapChecker._ground(spawn_points[i]), Vector2i.ONE), 0)
		for i in _of("buildings"):
			var b: Dictionary = data["buildings"][i]
			for d in b["doors"].size():
				_probe(Vector4i(P_DOOR, i, d, 0), Rect2i(GEOM.door_outside(b["doors"][d]), Vector2i.ONE), 0)
				_probe(Vector4i(P_DOOR, i, d, 1), Rect2i(GEOM.door_inside(b["doors"][d]), Vector2i.ONE), 0)
			var floors: Array = MapChecker._floors(b)
			for f in floors.size():
				var rooms: Array = floors[f]["rooms"]
				for n in rooms.size():
					_probe(Vector4i(P_ROOM, i, f, n), rooms[n]["rect"], floors[f]["floor"])
			for d in b["room_doors"].size():
				var door: Dictionary = b["room_doors"][d]
				var along := Vector2i(1, 0) if door["axis"] == "h" else Vector2i(0, 1)
				var across := Vector2i(along.y, along.x)
				for s in 2:  # the two cells on that side of the gap
					var near: Vector2i = door["pos"] + across * (s * 2 - 1)
					_probe(Vector4i(P_ROOM_DOOR, i, d, s), Rect2i(near - along, along + Vector2i.ONE), door["floor"])
		for i in _of("containers"):
			var ct: Dictionary = data["containers"][i]
			var cell := MapChecker._cell(ct["pos"])
			for off in AROUND:
				_probe(Vector4i(P_CONTAINER, i, 0, 0), Rect2i(cell + off, Vector2i.ONE), ct["floor"])
		for i in _of("vehicles"):
			_probe(Vector4i(P_VEHICLE, i, 0, 0), Rect2i(MapChecker._ground(data["vehicles"][i]["pos"]), Vector2i.ONE), 0)
		for i in _of("zones"):
			_probe(Vector4i(P_ZONE, zone_of[i], 0, 0), zone_rects[i], 0, true)


class _Report:
	var _found: Array = []  # [order, line]

	func add(order: Vector4i, line: String) -> void:
		_found.append([order, line])

	## The lines in rule order, each once.
	func lines() -> Array[String]:
		_found.sort()
		var out: Array[String] = []
		var seen := {}
		for f in _found:
			if not seen.has(f[1]):
				seen[f[1]] = true
				if out.size() < MAX_LINES:
					out.append(f[1])
		if seen.size() > out.size():
			out.append("... and %d more problems" % (seen.size() - out.size()))
		return out


## The free standing walls by line, {[along x, line]: [[segment], PackedInt32Array of their far ends]}, with pieces
## that touch or overlap joined, so a cut at a chunk border does not count as a wall end.
static func _wall_lines(walls: Array) -> Dictionary:
	var spans := {}  # [along x, line] -> [Vector2i(from, to)]
	for w in walls:
		var h: bool = w[0].y == w[1].y
		var key := [h, w[0].y if h else w[0].x]
		if not spans.has(key):
			spans[key] = []
		spans[key].append(Vector2i(w[0].x, w[1].x) if h else Vector2i(w[0].y, w[1].y))
	var out := {}
	for key in spans:
		spans[key].sort()
		var joined: Array = [spans[key][0]]
		for s in spans[key]:
			if s.x <= joined[-1].y:
				joined[-1] = Vector2i(joined[-1].x, maxi(joined[-1].y, s.y))
			else:
				joined.append(s)
		var h: bool = key[0]
		var line: int = key[1]
		var ends := PackedInt32Array()
		for s in joined:
			ends.append(s.y)
		out[key] = [joined.map(func(s): return [Vector2i(s.x, line), Vector2i(s.y, line)] if h else [Vector2i(line, s.x), Vector2i(line, s.y)]), ends]
	return out


## The walls on one line that reach into `from`..`to` along it, ends included.
static func _spans(lines: Dictionary, h: bool, line: int, from: int, to: int) -> Array:
	var entry: Array = lines.get([h, line], [])
	var out: Array = []
	if entry.is_empty():
		return out
	var along := 0 if h else 1
	var segments: Array = entry[0]
	var i: int = entry[1].bsearch(from)  # they do not overlap, so their ends are in order
	while i < segments.size() and segments[i][0][along] <= to:
		out.append(segments[i])
		i += 1
	return out


## The walls on the line of segment `s` and on the lines 1 m beside it, near enough to be too close to it.
static func _walls_near(lines: Dictionary, s: Array) -> Array:
	var h: bool = s[0].y == s[1].y
	var along := 0 if h else 1
	var line: int = s[0][1 - along]
	var out: Array = []
	for off in [-1, 0, 1]:
		out.append_array(_spans(lines, h, line + off, mini(s[0][along], s[1][along]) - 1, maxi(s[0][along], s[1][along]) + 1))
	return out


## True if a wall runs inside `r`. Ending at it or running along its sides does not count.
static func _wall_through(lines: Dictionary, r: Rect2i) -> bool:
	for h in [true, false]:
		var along := 0 if h else 1
		for line in range(r.position[1 - along] + 1, r.end[1 - along]):
			for w in _spans(lines, h, line, r.position[along], r.end[along]):
				if mini(w[1][along], r.end[along]) > maxi(w[0][along], r.position[along]):
					return true
	return false


## True if the wall a-b crosses the way up a flight: across its inside, or across the end that is open on that
## floor (`lower`: the floor the flight starts on, open at its low end). The other end has the flight's own wall.
## Walls along the flight need no test: inside its 3 m they are 1 m from a side, which the loader rejects.
static func _cuts(stair: Dictionary, lower: bool, a: Vector2i, b: Vector2i) -> bool:
	var r: Rect2i = stair["rect"]
	if stair["dir"] in ["w", "e"]:  # swap the axes, so every flight runs along y
		r = Rect2i(r.position.y, r.position.x, r.size.y, r.size.x)
		a = Vector2i(a.y, a.x)
		b = Vector2i(b.y, b.x)
	if a.y != b.y or mini(maxi(a.x, b.x), r.end.x) <= maxi(mini(a.x, b.x), r.position.x):
		return false
	var low_end := r.end.y if stair["dir"] in ["n", "w"] else r.position.y
	var open := low_end if lower else r.position.y + r.end.y - low_end
	return a.y == open or (a.y > r.position.y and a.y < r.end.y)
