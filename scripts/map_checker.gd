extends RefCounted
## Finds layout mistakes in a map that the loader cannot see. Returns readable problems, empty if clean.
## Run it with tools/check_map.gd. Checks, in order:
##   - water: not under roads or buildings (a bridge is a road over a gap in the water)
##   - buildings, roads and trees inside the map; buildings not overlapping each other, roads or trees
##     (large buildings are checked whole, not as their chunk pieces)
##   - free standing walls not through buildings, along the middle of roads or water, or too close to a building wall
##     or to each other (GEOM.too_close); they block the flood fill. Soil inside the map and off the roads.
##   - no two containers on one cell of a floor, none on a wall or in the way of a flight of stairs
##   - no wall on the cell at the foot or top of a flight, and none across the flight
##   - spawn points and vehicles on free ground, not inside a building footprint
##   - flood fill (1 m cells, 4 directions) from the spawn points: every spawn, door (outside and inside),
##     container, vehicle, room and side of a room door must be reachable. One grid per storey; the fill changes
##     storey only between the cell at the foot of a flight and the cell at its top.
##   - zones: no overlap, and each has reachable open ground.

const MAP := preload("res://scripts/map_data.gd")
const GEOM := preload("res://scripts/building_geometry.gd")

const SOLID := 1
const FOOTPRINT := 2
const SEEN := 4
const WATER := 8
const ROAD := 16
const LAYERS := 3  # ground and two upper floors

const MAX_LISTED := 40  # per rule, so a broken map does not print thousands of lines


static func check(map) -> Array[String]:
	var out: Array[String] = []
	if not map.ok():
		out.append_array(map.errors)
		return out
	var errs: Array[String] = map.validate_all()
	if not errs.is_empty():
		out.append_array(errs)
		return out

	var world: Rect2i = Rect2i(map.world_rect())
	var width := world.size.x
	var grid := PackedByteArray()  # LAYERS grids one after another, ground first
	grid.resize(width * world.size.y)
	var above := PackedByteArray()  # upper floors are solid except inside upper floor areas
	above.resize(grid.size() * (LAYERS - 1))
	above.fill(SOLID)
	grid.append_array(above)

	var chunks: Array = map.data_chunks()
	chunks.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))
	var buildings: Array = []
	var roads: Array = []
	var containers: Array = []
	var vehicles: Array = []
	var trees: Array = []
	var water: Array = []
	var walls: Array = []
	var soil: Array = []
	for c in chunks:
		var p: Dictionary = map.plan(c)
		buildings.append_array(p["buildings"].filter(func(b): return not b.has("large")))  # pieces: added whole below
		roads.append_array(p["roads"])
		containers.append_array(p["containers"])
		vehicles.append_array(p["vehicles"])
		trees.append_array(p["trees"])
		water.append_array(p["water"])
		walls.append_array(p["walls"])
		soil.append_array(p["soil"])
		map.drop_plan(c)
	buildings.append_array(map.large_buildings())

	var rule := _Report.new()

	for r in water:
		if not world.encloses(r):
			rule.add("water %s sticks out of the map" % str(r))
			continue
		for z in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				grid[(z - world.position.y) * width + x - world.position.x] |= SOLID | WATER
	for r in roads:
		if not world.encloses(r):
			rule.add("road %s sticks out of the map" % str(r))
		elif _any_flag(grid, world, r, WATER):
			rule.add("road %s lies in water" % str(r))
		for z in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				_mark(grid, world, Vector2i(x, z), ROAD)
	for r in soil:
		if not world.encloses(r):
			rule.add("soil %s sticks out of the map" % str(r))
		elif _any_flag(grid, world, r, ROAD):
			rule.add("soil %s lies on a road" % str(r))
	# A wall is on a road or in water only if both sides of it are: along the edge is fine, as for buildings.
	for w in walls:
		var side := Vector2i(0, 1) if w[0].y == w[1].y else Vector2i(1, 0)
		var on := 0
		for cell in GEOM.segment_cells(w[0], w[1]):
			on |= _flags(grid, world, cell) & _flags(grid, world, cell - side)
			_mark(grid, world, cell, SOLID)
		# `on` also has SOLID from the map edge and other walls; only these two bits are read.
		if on & ROAD:
			rule.add("wall %s to %s lies on a road" % [w[0], w[1]])
		if on & WATER:
			rule.add("wall %s to %s stands in water" % [w[0], w[1]])
	for b in buildings:
		var rect: Rect2i = b["rect"]
		# A large building's east or south wall on the map edge would lie in a chunk outside the map, never drawn.
		if not world.encloses(rect) or (b.has("large") and (rect.end.x == world.end.x or rect.end.y == world.end.y)):
			rule.add("building %s at %s sticks out of the map" % [b["id"], str(rect.position)])
			continue
		if _any_flag(grid, world, rect, WATER):
			rule.add("building %s at %s stands in water" % [b["id"], str(rect.position)])
		for z in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				grid[(z - world.position.y) * width + x - world.position.x] |= FOOTPRINT
		for cell in GEOM.wall_cells(b):
			_mark(grid, world, cell, SOLID)
	for i in buildings.size():
		var a: Rect2i = buildings[i]["rect"]
		for j in range(i + 1, buildings.size()):
			if a.intersects(buildings[j]["rect"]):
				rule.add("buildings %s and %s overlap" % [buildings[i]["id"], buildings[j]["id"]])
		for r in roads:
			if a.intersects(r):
				rule.add("building %s at %s lies on a road" % [buildings[i]["id"], str(a.position)])
				break

	var lines := _wall_lines(walls)
	# Each pair once: along its own line and against the line 1 m after it.
	for key in lines:
		var here: Array = lines[key]
		var next: Array = lines.get([key[0], key[1] + 1], [])
		for i in here.size():
			for w in here.slice(i + 1) + next:
				if GEOM.too_close(here[i], w):
					rule.add("walls %s to %s and %s to %s: narrow space between them" % [here[i][0], here[i][1], w[0], w[1]])
	for b in buildings:
		var rect: Rect2i = b["rect"]
		if _wall_through(lines, rect):
			rule.add("a wall runs through building %s at %s" % [b["id"], str(rect.position)])
		for s in GEOM.wall_segments(b):
			var close: Array = _walls_near(lines, s).filter(func(w): return GEOM.too_close(s, w))
			if not close.is_empty():
				rule.add("wall %s to %s: narrow space beside the wall of building %s at %s"
					% [close[0][0], close[0][1], b["id"], str(rect.position)])
				break

	for b in buildings:
		var rect: Rect2i = b["rect"]
		for u in b["upper"]:
			for z in range(rect.position.y, rect.end.y):
				for x in range(rect.position.x, rect.end.x):
					var cell := Vector2i(x, z)
					if world.has_point(cell):
						grid[_idx(world, cell, u["floor"])] &= ~SOLID
			for s in u["segments"]:
				for cell in GEOM.segment_cells(s[0], s[1]):
					_mark(grid, world, cell, SOLID, u["floor"])

	# Flights. Keys are Vector3i(cell x, cell z, floor).
	var in_flight := {}  # footprint cells, on both floors a flight joins
	var at_end := {}  # the cell at the foot and at the top -> "foot" or "top"
	var links := {}  # grid index -> grid indices on the other floor
	for b in buildings:
		for stair in b["stairs"]:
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
				continue  # the building sticks out of the map, reported above
			at_end[Vector3i(foot.x, foot.y, low)] = "foot"
			at_end[Vector3i(top.x, top.y, low + 1)] = "top"
			var i := _idx(world, foot, low)
			var j := _idx(world, top, low + 1)
			for pair in [[i, j], [j, i]]:
				if not links.has(pair[0]):
					links[pair[0]] = []
				links[pair[0]].append(pair[1])
	for key in at_end:
		if _flags(grid, world, Vector2i(key.x, key.y), key.z) & SOLID:
			rule.add("the cell at the %s of the stairs %s on floor %d is a wall"
				% [at_end[key], str(Vector2i(key.x, key.y)), key.z])

	# The flood jumps from foot to top, so a wall across the flight between them is looked for here.
	for b in buildings:
		for stair in b["stairs"]:
			var low := int(stair["floor"])
			var ends: Dictionary = GEOM.stair_ends(stair)
			for f in [low, low + 1]:
				var end := Vector2i(ends["bottom" if f == low else "top"].floor())
				if _flags(grid, world, end, f) & SOLID:
					continue  # reported above
				var segments: Array = GEOM.wall_segments(b) if f == 0 else b["upper"][f - 1]["segments"]
				if segments.any(func(seg): return _cuts(stair, f == low, seg[0], seg[1])):
					rule.add("a wall on floor %d runs across the stairs at %s" % [f, str(stair["rect"].position)])

	var used := {}
	for ct in containers:
		var cell := Vector2i(floori(ct["pos"].x), floori(ct["pos"].y))
		var f: int = ct["floor"]
		if not world.has_point(cell):
			rule.add("container %s is outside the map" % ct["id"])
			continue
		var key := Vector3i(cell.x, cell.y, f)
		if at_end.has(key):
			rule.add("container %s at %s on floor %d stands at the %s of the stairs" % [ct["id"], str(cell), f, at_end[key]])
		elif in_flight.has(key):
			rule.add("container %s at %s on floor %d stands inside the stairs" % [ct["id"], str(cell), f])
		elif _flags(grid, world, cell, f) & SOLID:
			rule.add("container %s at %s on floor %d sits on a wall" % [ct["id"], str(cell), f])
		if used.has(key):
			rule.add("containers %s and %s share the cell %s on floor %d" % [used[key], ct["id"], str(cell), f])
		used[key] = ct["id"]
	for ct in containers:
		_mark(grid, world, Vector2i(floori(ct["pos"].x), floori(ct["pos"].y)), SOLID, ct["floor"])
	# A blocked flight end is reported above; let the flood through so it is not also every room upstairs.
	for key in at_end:
		grid[_idx(world, Vector2i(key.x, key.y), key.z)] &= ~SOLID
	for t in trees:
		var cell := Vector2i(floori(t.x), floori(t.y))
		if not world.has_point(cell):
			rule.add("tree at %s is outside the map" % str(t))
		elif _flags(grid, world, cell) & (FOOTPRINT | WATER):
			rule.add("tree at %s stands inside a building or in water" % str(t))
		else:
			_mark(grid, world, cell, SOLID)
	for v in vehicles:
		var cell := Vector2i(floori(v["pos"].x), floori(v["pos"].z))
		if not world.has_point(cell):
			rule.add("vehicle %s is outside the map" % v["id"])
		elif _flags(grid, world, cell) & (SOLID | FOOTPRINT):
			rule.add("vehicle %s at %s is inside a building, wall or tree" % [v["id"], str(cell)])

	# Reachability, from every valid spawn point.
	var starts: Array = []
	for sp in map.spawn_points:
		var cell := Vector2i(floori(sp.x), floori(sp.z))
		if not world.has_point(cell):
			rule.add("spawn point %s is outside the map" % str(cell))
		elif _flags(grid, world, cell) & (SOLID | FOOTPRINT):
			rule.add("spawn point %s is inside a building, wall or tree" % str(cell))
		else:
			starts.append(cell)
	if starts.is_empty():
		rule.add("no usable spawn point")
	else:
		_flood(grid, world, starts, links)
		for cell in starts:
			if not _seen(grid, world, cell):
				rule.add("spawn point %s cannot reach the first spawn point" % str(cell))
		for b in buildings:
			for door in b["doors"]:
				var o := GEOM.door_outside(door)
				var i := GEOM.door_inside(door)
				if not world.has_point(o):
					rule.add("door of %s faces the map edge: the cell outside %s is not on the map" % [b["id"], str(o)])
				elif not _seen(grid, world, o):
					rule.add("door of %s: the cell outside %s cannot be reached from the spawn points" % [b["id"], str(o)])
				elif not _seen(grid, world, i):
					rule.add("door of %s: the cell inside %s cannot be reached through the door" % [b["id"], str(i)])
		for ct in containers:
			var cell := Vector2i(floori(ct["pos"].x), floori(ct["pos"].y))
			var f: int = ct["floor"]
			if in_flight.has(Vector3i(cell.x, cell.y, f)) or at_end.has(Vector3i(cell.x, cell.y, f)):
				continue  # already reported
			var reach := false
			for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if _seen(grid, world, cell + off, f):
					reach = true
					break
			if not reach:
				rule.add("container %s at %s on floor %d cannot be reached" % [ct["id"], str(cell), f])
		for b in buildings:
			var floors: Array = [{"floor": 0, "rooms": b["rooms"]}]
			floors.append_array(b["upper"])
			for u in floors:
				for room in u["rooms"]:
					if not _any_flag(grid, world, room["rect"].intersection(world), SEEN, u["floor"]):
						rule.add("%s of %s at %s on floor %d cannot be reached: no door or gap into it"
							% [room["type"], b["id"], str(room["rect"].position), u["floor"]])
			for door in b["room_doors"]:
				var along := Vector2i(1, 0) if door["axis"] == "h" else Vector2i(0, 1)
				var across := Vector2i(along.y, along.x)
				for side in [-across, across]:
					var near: Vector2i = door["pos"] + side
					if not (_seen(grid, world, near, door["floor"]) or _seen(grid, world, near - along, door["floor"])):
						rule.add("room door %s on floor %d: the cells on one side of it %s cannot be reached"
							% [door["id"], door["floor"], str(near)])
		for v in vehicles:
			if not _seen(grid, world, Vector2i(floori(v["pos"].x), floori(v["pos"].z))):
				rule.add("vehicle %s cannot be reached from the spawn points" % v["id"])
	# Zones: no overlaps, and open ground the zombies can stand on.
	for i in map.zones.size():
		var zi: Dictionary = map.zones[i]
		for j in range(i + 1, map.zones.size()):
			for ra in zi["rects"]:
				for rb in map.zones[j]["rects"]:
					if ra.intersects(rb):
						rule.add("zones '%s' and '%s' overlap" % [zi["id"], map.zones[j]["id"]])
		var open := false
		for r in zi["rects"]:
			if starts.is_empty():
				break
			for z in range(r.position.y, r.end.y):
				for x in range(r.position.x, r.end.x):
					var f := _flags(grid, world, Vector2i(x, z))
					if _seen(grid, world, Vector2i(x, z)) and (f & (SOLID | FOOTPRINT)) == 0:
						open = true
						break
				if open:
					break
			if open:
				break
		if not open:
			rule.add("zone '%s' has no open ground reachable from the spawn points" % zi["id"])
	return rule.lines()


class _Report:
	var _lines: Array[String] = []
	var _hidden := 0

	func add(line: String) -> void:
		if _lines.size() < 400:
			_lines.append(line)
		else:
			_hidden += 1

	func lines() -> Array[String]:
		var out := _lines.duplicate()
		if _hidden > 0:
			out.append("... and %d more problems" % _hidden)
		return out


## The free standing walls by line, {[along x, line]: [segment]}, with pieces that touch or overlap joined, so a cut
## at a chunk border does not count as a wall end.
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
		out[key] = joined.map(func(s): return [Vector2i(s.x, line), Vector2i(s.y, line)] if h else [Vector2i(line, s.x), Vector2i(line, s.y)])
	return out


## The walls on the line of segment `s` and on the lines 1 m beside it.
static func _walls_near(lines: Dictionary, s: Array) -> Array:
	var h: bool = s[0].y == s[1].y
	var line: int = s[0].y if h else s[0].x
	var out: Array = []
	for off in [-1, 0, 1]:
		out.append_array(lines.get([h, line + off], []))
	return out


## True if a wall runs inside `r`. Ending at it or running along its sides does not count.
static func _wall_through(lines: Dictionary, r: Rect2i) -> bool:
	for h in [true, false]:
		var along := 0 if h else 1
		for line in range(r.position[1 - along] + 1, r.end[1 - along]):
			for w in lines.get([h, line], []):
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


static func _any_flag(grid: PackedByteArray, world: Rect2i, r: Rect2i, flag: int, f: int = 0) -> bool:
	for z in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if grid[_idx(world, Vector2i(x, z), f)] & flag:
				return true
	return false


static func _idx(world: Rect2i, cell: Vector2i, f: int = 0) -> int:
	return (f * world.size.y + cell.y - world.position.y) * world.size.x + cell.x - world.position.x


static func _mark(grid: PackedByteArray, world: Rect2i, cell: Vector2i, flag: int, f: int = 0) -> void:
	if world.has_point(cell):
		grid[_idx(world, cell, f)] |= flag


static func _flags(grid: PackedByteArray, world: Rect2i, cell: Vector2i, f: int = 0) -> int:
	return grid[_idx(world, cell, f)] if world.has_point(cell) else SOLID


static func _seen(grid: PackedByteArray, world: Rect2i, cell: Vector2i, f: int = 0) -> bool:
	return world.has_point(cell) and (grid[_idx(world, cell, f)] & SEEN) != 0


## Marks every cell reachable from the ground cells `starts` (4 directions, plus `links` between floors) across
## cells that are not SOLID. Building interiors are walkable; only walls, containers and trees block.
static func _flood(grid: PackedByteArray, world: Rect2i, starts: Array, links: Dictionary) -> void:
	var w := world.size.x
	var h := world.size.y
	var queue := PackedInt32Array()
	var first: Vector2i = starts[0]
	var s := _idx(world, first)
	grid[s] |= SEEN
	queue.append(s)
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		var x := i % w
		var z := (i / w) % h
		var near: Array = [i - 1 if x > 0 else -1, i + 1 if x < w - 1 else -1, i - w if z > 0 else -1, i + w if z < h - 1 else -1]
		if links.has(i):
			near.append_array(links[i])
		for n in near:
			if n >= 0 and (grid[n] & (SOLID | SEEN)) == 0:
				grid[n] |= SEEN
				queue.append(n)
