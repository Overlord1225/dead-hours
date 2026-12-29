extends RefCounted
## Finds layout mistakes in a map that the loader cannot see. Returns readable problems, empty if clean.
## Run it with tools/check_map.gd. Checks, in order:
##   - water: not under roads or buildings (a bridge is a road over a gap in the water)
##   - buildings, roads and trees inside the map; buildings not overlapping each other, roads or trees
##     (large buildings are checked whole, not as their chunk pieces)
##   - no two containers on one cell, none on a wall (ground floor only; upper floors are not checked yet)
##   - spawn points and vehicles on free ground, not inside a building footprint
##   - flood fill (1 m cells, 4 directions) from the spawn points: every spawn, door (outside and inside),
##     container and vehicle must be reachable
##   - zones: no overlap, and each has reachable open ground.

const MAP := preload("res://scripts/map_data.gd")
const GEOM := preload("res://scripts/building_geometry.gd")

const SOLID := 1
const FOOTPRINT := 2
const SEEN := 4
const WATER := 8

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
	var grid := PackedByteArray()
	grid.resize(width * world.size.y)

	var chunks: Array = map.data_chunks()
	chunks.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))
	var buildings: Array = []
	var roads: Array = []
	var containers: Array = []
	var vehicles: Array = []
	var trees: Array = []
	var water: Array = []
	for c in chunks:
		var p: Dictionary = map.plan(c)
		buildings.append_array(p["buildings"].filter(func(b): return not b.has("large")))  # pieces: added whole below
		roads.append_array(p["roads"])
		containers.append_array(p["containers"].filter(func(ct): return ct["floor"] == 0))  # one ground grid
		vehicles.append_array(p["vehicles"])
		trees.append_array(p["trees"])
		water.append_array(p["water"])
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

	var used := {}
	for ct in containers:
		var cell := Vector2i(floori(ct["pos"].x), floori(ct["pos"].y))
		if not world.has_point(cell):
			rule.add("container %s is outside the map" % ct["id"])
			continue
		if _flags(grid, world, cell) & SOLID:
			rule.add("container %s at %s sits on a wall" % [ct["id"], str(cell)])
		if used.has(cell):
			rule.add("containers %s and %s share the cell %s" % [used[cell], ct["id"], str(cell)])
		used[cell] = ct["id"]
	for ct in containers:
		_mark(grid, world, Vector2i(floori(ct["pos"].x), floori(ct["pos"].y)), SOLID)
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
		_flood(grid, world, starts)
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
			var reach := false
			for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if _seen(grid, world, cell + off):
					reach = true
					break
			if not reach:
				rule.add("container %s at %s cannot be reached" % [ct["id"], str(cell)])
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


static func _any_flag(grid: PackedByteArray, world: Rect2i, r: Rect2i, flag: int) -> bool:
	for z in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if grid[(z - world.position.y) * world.size.x + x - world.position.x] & flag:
				return true
	return false


static func _idx(world: Rect2i, cell: Vector2i) -> int:
	return (cell.y - world.position.y) * world.size.x + cell.x - world.position.x


static func _mark(grid: PackedByteArray, world: Rect2i, cell: Vector2i, flag: int) -> void:
	if world.has_point(cell):
		grid[_idx(world, cell)] |= flag


static func _flags(grid: PackedByteArray, world: Rect2i, cell: Vector2i) -> int:
	return grid[_idx(world, cell)] if world.has_point(cell) else SOLID


static func _seen(grid: PackedByteArray, world: Rect2i, cell: Vector2i) -> bool:
	return world.has_point(cell) and (grid[_idx(world, cell)] & SEEN) != 0


## Marks every cell reachable from `starts` (4 directions) across cells that are not SOLID.
## Building interiors are walkable; only walls, containers and trees block.
static func _flood(grid: PackedByteArray, world: Rect2i, starts: Array) -> void:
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
		var z := i / w
		for n in [i - 1 if x > 0 else -1, i + 1 if x < w - 1 else -1, i - w if z > 0 else -1, i + w if z < h - 1 else -1]:
			if n >= 0 and (grid[n] & (SOLID | SEEN)) == 0:
				grid[n] |= SEEN
				queue.append(n)
