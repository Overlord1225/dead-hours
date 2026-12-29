extends RefCounted
## Wall layout of a building plan (see map_data.gd). One source of truth: the chunk builder makes walls
## from these segments and the map checker marks the same cells as blocked.
##
## Walls run along integer lines. A horizontal wall from (x0, z) to (x1, z) blocks cells (x0..x1-1, z);
## a vertical one from (x, z0) to (x, z1) blocks cells (x, z0..z1-1). The door gap is the two cells
## (door_x - 1, z1) and (door_x, z1) in the +z wall, and every extra door of b["doors"] ({pos, side}) cuts the
## same 2 m gap in its wall (pos is the middle of the gap). A partition gap is two cells starting at gap_z. b["walls"] (optional) adds more interior segments.


static func wall_segments(b: Dictionary) -> Array:
	if b.has("segments"):
		return b["segments"]
	var r: Rect2i = b["rect"]
	var x0 := r.position.x
	var z0 := r.position.y
	var x1 := r.end.x
	var z1 := r.end.y
	var out: Array = []
	_outer_wall(out, b, "n", Vector2i(x0, z0), Vector2i(x1, z0))
	_outer_wall(out, b, "w", Vector2i(x0, z0), Vector2i(x0, z1))
	_outer_wall(out, b, "e", Vector2i(x1, z0), Vector2i(x1, z1))
	_outer_wall(out, b, "s", Vector2i(x0, z1), Vector2i(x1, z1))
	var part: Dictionary = b["partition"]
	if not part.is_empty():
		var px: int = part["x"]
		var gz: int = part["gap_z"]
		out.append([Vector2i(px, z0), Vector2i(px, gz)])
		out.append([Vector2i(px, gz + 2), Vector2i(px, z1)])
	out.append_array(b.get("walls", []))
	return out


## Appends the outer wall from a to b (a is the min end) to `out`, leaving a gap for each door on `side`.
static func _outer_wall(out: Array, b: Dictionary, side: String, a: Vector2i, end: Vector2i) -> void:
	var along := Vector2i(1, 0) if a.y == end.y else Vector2i(0, 1)
	var gaps: Array = []  # door middles, as offsets from a
	for door in b["doors"]:
		if door["side"] == side:
			var off: Vector2i = door["pos"] - a
			gaps.append(off.x + off.y)
	gaps.sort()
	var from := 0
	for at in gaps:
		if at - 1 > from:
			out.append([a + along * from, a + along * (at - 1)])
		from = maxi(from, at + 1)
	var length := (end.x - a.x) + (end.y - a.y)
	if length > from:
		out.append([a + along * from, end])


## The share of `segments` in chunk `c` (`chunk` meters square). A horizontal wall on line z belongs to chunk row
## floori(z / chunk) and is cut to that chunk's x range; vertical walls likewise, so each meter lands in one chunk.
static func clip_segments(segments: Array, c: Vector2i, chunk: int) -> Array:
	var out: Array = []
	var lo := c * chunk
	var hi := lo + Vector2i(chunk, chunk)
	for s in segments:
		var a: Vector2i = s[0]
		var b: Vector2i = s[1]
		if a.y == b.y:
			var x0 := maxi(mini(a.x, b.x), lo.x)
			var x1 := mini(maxi(a.x, b.x), hi.x)
			if floori(float(a.y) / chunk) == c.y and x1 > x0:
				out.append([Vector2i(x0, a.y), Vector2i(x1, a.y)])
		else:
			var z0 := maxi(mini(a.y, b.y), lo.y)
			var z1 := mini(maxi(a.y, b.y), hi.y)
			if floori(float(a.x) / chunk) == c.x and z1 > z0:
				out.append([Vector2i(a.x, z0), Vector2i(a.x, z1)])
	return out


## Cells a wall segment blocks.
static func segment_cells(a: Vector2i, b: Vector2i) -> Array:
	var out: Array = []
	if a.y == b.y:
		for x in range(mini(a.x, b.x), maxi(a.x, b.x)):
			out.append(Vector2i(x, a.y))
	else:
		for z in range(mini(a.y, b.y), maxi(a.y, b.y)):
			out.append(Vector2i(a.x, z))
	return out


static func wall_cells(b: Dictionary) -> Array:
	var out: Array = []
	for s in wall_segments(b):
		out.append_array(segment_cells(s[0], s[1]))
	return out


## Unit step out of the building, per wall side.
const OUTWARD := {"n": Vector2i(0, -1), "s": Vector2i(0, 1), "w": Vector2i(-1, 0), "e": Vector2i(1, 0)}


## The two cells of a door gap.
static func door_cells(door: Dictionary) -> Array:
	var pos: Vector2i = door["pos"]
	var back := Vector2i(0, 1) if door["side"] in ["w", "e"] else Vector2i(1, 0)
	return [pos - back, pos]


## The cell just outside a door, and the cell just inside it.
static func door_outside(door: Dictionary) -> Vector2i:
	return door["pos"] + OUTWARD[door["side"]]


static func door_inside(door: Dictionary) -> Vector2i:
	return door["pos"] - OUTWARD[door["side"]]
