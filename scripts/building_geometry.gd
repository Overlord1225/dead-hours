extends RefCounted
## Wall layout of a building plan (see map_data.gd). One source of truth: the chunk builder makes walls
## from these segments and the map checker marks the same cells as blocked.
##
## Walls run along integer lines. A horizontal wall from (x0, z) to (x1, z) blocks cells (x0..x1-1, z);
## a vertical one from (x, z0) to (x, z1) blocks cells (x, z0..z1-1). The door gap is the two cells
## (door_x - 1, z1) and (door_x, z1) in the +z wall, and every extra door of b["doors"] ({pos, side}) cuts the
## same 2 m gap in its wall (pos is the middle of the gap). A partition gap is two cells starting at gap_z. b["walls"] (optional) adds more interior segments.
##
## Floor f is at height f * STOREY. A stair ({rect: Rect2i, dir, floor}) is a straight enclosed flight from `floor`
## to `floor + 1`; dir points uphill.

const STOREY := 2.8
## Types with no outer walls and no doors at ground level: the house on stilts over its silong, and the open pavilions
## (their posts and rails: scripts/open_decor.gd).
const OPEN_GROUND := ["bahay_kubo", "view_deck", "trail_shed", "carving_workshop", "sawmill_shed"]


static func wall_segments(b: Dictionary) -> Array:
	if b.has("segments"):
		return b["segments"]
	var r: Rect2i = b["rect"]
	var x0 := r.position.x
	var z0 := r.position.y
	var x1 := r.end.x
	var z1 := r.end.y
	var out: Array = []
	if b.get("look", "") in OPEN_GROUND:
		return b.get("walls", []).duplicate()
	out = outer_segments(r, b["doors"])
	var part: Dictionary = b["partition"]
	if not part.is_empty():
		var px: int = part["x"]
		var gz: int = part["gap_z"]
		out.append([Vector2i(px, z0), Vector2i(px, gz)])
		out.append([Vector2i(px, gz + 2), Vector2i(px, z1)])
	out.append_array(b.get("walls", []))
	return out


## The outer walls of a ground floor on `r`, with a gap for each of `doors`.
static func outer_segments(r: Rect2i, doors: Array) -> Array:
	var out: Array = []
	var ne := Vector2i(r.end.x, r.position.y)
	var sw := Vector2i(r.position.x, r.end.y)
	_outer_wall(out, doors, "n", r.position, ne)
	_outer_wall(out, doors, "w", r.position, sw)
	_outer_wall(out, doors, "e", ne, r.end)
	_outer_wall(out, doors, "s", sw, r.end)
	return out


## What is left of `segments` (each min end first) where no wall of `covered` runs along the same line.
static func trim_segments(segments: Array, covered: Array) -> Array:
	var out: Array = []
	for s in segments:
		var along := 0 if s[0].y == s[1].y else 1
		var left: Array = [s]
		for c in covered:
			if (c[0].y == c[1].y) != (along == 0) or c[0][1 - along] != s[0][1 - along]:
				continue
			var rest: Array = []
			for p in left:
				if c[1][along] <= p[0][along] or c[0][along] >= p[1][along]:
					rest.append(p)
					continue
				if c[0][along] > p[0][along]:
					var end: Vector2i = p[1]
					end[along] = c[0][along]
					rest.append([p[0], end])
				if c[1][along] < p[1][along]:
					var from: Vector2i = p[0]
					from[along] = c[1][along]
					rest.append([from, p[1]])
			left = rest
		out.append_array(left)
	return out


## Appends the outer wall from a to b (a is the min end) to `out`, leaving a gap for each door on `side`.
static func _outer_wall(out: Array, doors: Array, side: String, a: Vector2i, end: Vector2i) -> void:
	var along := Vector2i(1, 0) if a.y == end.y else Vector2i(0, 1)
	var gaps: Array = []  # door middles, as offsets from a
	for door in doors:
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


## True if two walls leave a space too narrow to walk (0.7 m, the width of the player): parallel on lines 1 m apart
## and side by side for some of their length, or on one line with a 1 m opening between them.
static func too_close(a: Array, b: Array) -> bool:
	var h: bool = a[0].y == a[1].y
	if h != (b[0].y == b[1].y):
		return false
	var along := 0 if h else 1
	var apart := absi(a[0][1 - along] - b[0][1 - along])
	var overlap := mini(maxi(a[0][along], a[1][along]), maxi(b[0][along], b[1][along])) \
		- maxi(mini(a[0][along], a[1][along]), mini(b[0][along], b[1][along]))  # negative: the opening
	return (apart == 1 and overlap > 0) or (apart == 0 and overlap == -1)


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


## The nearest floor to height y, 0 to 2.
static func floor_of(y: float) -> int:
	return clampi(roundi(y / STOREY), 0, 2)


## The ground towards the camera that something 1 m tall covers, for a view turned by `yaw`: (1, 1) at 45 degrees.
static func toward(yaw: float) -> Vector2:
	return Vector2(sin(yaw), cos(yaw)) * sqrt(2.0)


## True if something `height` tall standing in `rect` can hide `at`. The camera looks from the side of `from` (see
## toward()), so only what is inside the square that starts at `at` with its diagonal that way, `height` times as
## long, can.
static func in_view(rect: Rect2, at: Vector2, height: float, from := Vector2.ONE) -> bool:
	var d := from * height
	var side := Vector2(d.y, -d.x) * 0.5
	var square := [at, at + d * 0.5 + side, at + d, at + d * 0.5 - side]
	var box := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for axis: Vector2 in [Vector2.RIGHT, Vector2.DOWN, d.normalized() + side.normalized(), d.normalized() - side.normalized()]:
		var a: Array = square.map(func(p): return axis.dot(p))
		var b: Array = box.map(func(p): return axis.dot(p))
		if minf(a.max(), b.max()) - maxf(a.min(), b.min()) <= 0.0001:  # a gap, or they only touch
			return false
	return true


## True if `rect`, `height` above the floor, stands between the camera and part of `lit`: `lit` slid towards the
## camera (see toward()) by up to `height` runs into it.
static func covers(rect: Rect2, lit: Rect2, height: float, from := Vector2.ONE) -> bool:
	var lo := 0.0
	var hi := height
	for i in 2:
		var near := rect.position[i] - lit.end[i]  # how far lit slides along this axis until it meets rect, and leaves
		var far := rect.end[i] - lit.position[i]
		if absf(from[i]) < 0.0001:
			if near >= 0.0 or far <= 0.0:
				return false
			continue
		lo = maxf(lo, minf(near / from[i], far / from[i]))
		hi = minf(hi, maxf(near / from[i], far / from[i]))
	return lo < hi


## True if two heights are close enough to be on the same floor (or near each other on a flight).
static func same_level(a: float, b: float) -> bool:
	return absf(a - b) < STOREY * 0.5


## The walls of a flight on both floors it joins, {floor: [[a, b]]}: both long sides on each, across the high
## end on the lower floor, and across the low end on the upper floor.
static func stair_walls(stair: Dictionary) -> Dictionary:
	var r: Rect2i = stair["rect"]
	var nw := r.position
	var ne := Vector2i(r.end.x, r.position.y)
	var sw := Vector2i(r.position.x, r.end.y)
	var se := r.end
	var sides: Array = [[nw, sw], [ne, se]]
	var ends := {"n": [nw, ne], "s": [sw, se], "w": [nw, sw], "e": [ne, se]}  # the edge on that side of the rect
	if stair["dir"] in ["w", "e"]:
		sides = [[nw, ne], [sw, se]]
	var low: String = {"n": "s", "s": "n", "w": "e", "e": "w"}[stair["dir"]]
	var f := int(stair["floor"])
	return {f: sides + [ends[stair["dir"]]], f + 1: sides + [ends[low]]}


## Where a flight is entered: the centre of the cell just beyond its low end ("bottom") and beyond its high end
## ("top"), on the centre line.
static func stair_ends(stair: Dictionary) -> Dictionary:
	var r := Rect2(stair["rect"])
	var mid := r.get_center()
	var up := Vector2(OUTWARD[stair["dir"]])
	var reach := up * (r.size * 0.5 + Vector2(0.5, 0.5))
	return {"bottom": mid - reach, "top": mid + reach}


## The height of the ground under `pos`: on a flight it follows the slope, elsewhere it is the floor `pos` is on.
static func height_at(stairs: Array, pos: Vector3) -> float:
	var s := flight_at(stairs, pos)
	return floor_of(pos.y) * STOREY if s.is_empty() else _slope_height(s, pos)


## The flight that `pos` is on, or {}.
static func flight_at(stairs: Array, pos: Vector3) -> Dictionary:
	for s in stairs:
		if Rect2(s["rect"]).has_point(Vector2(pos.x, pos.z)) \
				and absf(_slope_height(s, pos) - pos.y) <= STOREY * 0.6:  # else this flight is on another floor
			return s
	return {}


## The height of the slope of flight `s` at `pos`, which is inside its footprint.
static func _slope_height(s: Dictionary, pos: Vector3) -> float:
	var r := Rect2(s["rect"])
	var t := 0.0  # 0 at the low end, 1 at the high end
	match s["dir"]:
		"n": t = (r.end.y - pos.z) / r.size.y
		"s": t = (pos.z - r.position.y) / r.size.y
		"w": t = (r.end.x - pos.x) / r.size.x
		"e": t = (pos.x - r.position.x) / r.size.x
	return (int(s["floor"]) + t) * STOREY


## Non-overlapping rects that cover `floor_rect` except where `holes` (Rect2i) are.
static func slab_rects(floor_rect: Rect2i, holes: Array) -> Array:
	var out: Array = [floor_rect]
	for hole in holes:
		var next: Array = []
		for r in out:
			var cut: Rect2i = r.intersection(hole)
			if not cut.has_area():
				next.append(r)
				continue
			for part in [
					Rect2i(r.position.x, r.position.y, r.size.x, cut.position.y - r.position.y),
					Rect2i(r.position.x, cut.end.y, r.size.x, r.end.y - cut.end.y),
					Rect2i(r.position.x, cut.position.y, cut.position.x - r.position.x, cut.size.y),
					Rect2i(cut.end.x, cut.position.y, r.end.x - cut.end.x, cut.size.y)]:
				if part.has_area():
					next.append(part)
		out = next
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
