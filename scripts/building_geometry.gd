extends RefCounted
## Wall layout of a building plan (see map_data.gd). One source of truth: the chunk builder makes walls
## from these segments and the map checker marks the same cells as blocked.
##
## Walls run along integer lines. A horizontal wall from (x0, z) to (x1, z) blocks cells (x0..x1-1, z);
## a vertical one from (x, z0) to (x, z1) blocks cells (x, z0..z1-1). The door gap is the two cells
## (door_x - 1, z1) and (door_x, z1) in the +z wall; a partition gap is two cells starting at gap_z. b["walls"] (optional) adds more interior segments.


static func wall_segments(b: Dictionary) -> Array:
	var r: Rect2i = b["rect"]
	var x0 := r.position.x
	var z0 := r.position.y
	var x1 := r.end.x
	var z1 := r.end.y
	var dx: int = b["door_x"]
	var out: Array = [
		[Vector2i(x0, z0), Vector2i(x1, z0)],
		[Vector2i(x0, z0), Vector2i(x0, z1)],
		[Vector2i(x1, z0), Vector2i(x1, z1)],
		[Vector2i(x0, z1), Vector2i(dx - 1, z1)],
		[Vector2i(dx + 1, z1), Vector2i(x1, z1)],
	]
	var part: Dictionary = b["partition"]
	if not part.is_empty():
		var px: int = part["x"]
		var gz: int = part["gap_z"]
		out.append([Vector2i(px, z0), Vector2i(px, gz)])
		out.append([Vector2i(px, gz + 2), Vector2i(px, z1)])
	out.append_array(b.get("walls", []))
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


## The cell just outside the door, and the cell just inside it.
static func door_outside(b: Dictionary) -> Vector2i:
	return Vector2i(b["door_x"], (b["rect"] as Rect2i).end.y + 1)


static func door_inside(b: Dictionary) -> Vector2i:
	return Vector2i(b["door_x"], (b["rect"] as Rect2i).end.y - 1)
